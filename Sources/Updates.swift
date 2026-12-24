import SwiftUI

/// Asks GitHub for the newest version number, about once a day. Nothing about the user is sent, and nothing is installed.
@MainActor @Observable final class Updates {
    nonisolated private static let home = "0xAdityaSingh/fen/releases/latest"
    static let page = URL(string: "https://github.com/" + home)!
    nonisolated private static let api = URL(string: "https://api.github.com/repos/" + home)!
    static let mine = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"

    private(set) var latest = UserDefaults.standard.string(forKey: "latest")
    var on = UserDefaults.standard.object(forKey: "updates") as? Bool ?? true { didSet { UserDefaults.standard.set(on, forKey: "updates") } }
    /// The version worth telling the user about, if there is one.
    var fresh: String? { on ? latest.flatMap { Self.newer($0, than: Self.mine) ? $0 : nil } : nil }

    func watch(_ tell: @escaping (String) -> Void) {
        Task {
            try? await Task.sleep(for: .seconds(20)) // let everything else start first
            while true {
                let d = UserDefaults.standard, last = d.object(forKey: "checked") as? Date ?? .distantPast
                if on, Date.now.timeIntervalSince(last) > 86400 || last > .now, let found = await Self.ask() {
                    d.set(Date.now, forKey: "checked"); d.set(found, forKey: "latest")
                    latest = found
                    if let fresh, d.string(forKey: "skipped") != fresh { tell(fresh) }
                }
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }
    func skip(_ version: String) { UserDefaults.standard.set(version, forKey: "skipped") }

    nonisolated static func ask() async -> String? {
        var r = URLRequest(url: api, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, reply) = try? await URLSession(configuration: .ephemeral).data(for: r), (reply as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return version(data)
    }
    /// Only a plain version number is taken from the answer, since it ends up on screen.
    nonisolated static func version(_ data: Data) -> String? {
        guard let tag = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["tag_name"] as? String else { return nil }
        let v = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return v.count < 16 && v.first?.isNumber == true && v.allSatisfy { $0 == "." || ("0"..."9").contains($0) } ? v : nil
    }
    nonisolated static func newer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }

    nonisolated static func check() {
        Guard.must(newer("0.9.1", than: "0.9") && newer("0.10", than: "0.9.1") && newer("1.0", than: "0.9.9") && !newer("0.9.1", than: "0.9.1") && !newer("0.9", than: "0.9.1"), "newer")
        func read(_ s: String) -> String? { version(Data(#"{"tag_name":"\#(s)"}"#.utf8)) }
        Guard.must(read("v0.9.2") == "0.9.2" && read("1.0") == "1.0" && read("v1.0 <b>") == nil && read("") == nil && version(Data("no".utf8)) == nil, "version")
    }
}

/// The news, in Fen's own bubble.
struct News: View {
    let me: Assistant, version: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("There’s a new version of me").font(.system(size: 16, weight: .semibold))
            Text("Fen \(version) is ready, and you have \(Updates.mine). Download it, quit me, then drag it into Applications like the first time. I’ll remember everything.")
                .font(.system(size: 13)).foregroundStyle(.white.opacity(0.72)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Spacer()
                Button { me.updates.skip(version); me.news = nil } label: { Text("Skip this one").font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.65)).padding(.horizontal, 8).frame(height: 30).contentShape(.rect) }
                Button { me.news = nil; NSWorkspace.shared.open(Updates.page) } label: {
                    Text("Show me").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Color(0x141416)).padding(.horizontal, 15).frame(height: 30).background(.white, in: .capsule).contentShape(.capsule)
                }
            }
            .buttonStyle(.plain).padding(.top, 7)
        }
        .padding(16).frame(width: 330)
    }
}
