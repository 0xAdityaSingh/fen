import AppKit

/// Little things that need no thinking: scroll, change tab, go back, zoom. Done at once, in the app in front, without a model.
/// Only when they're all that was said. “Scroll down to the prices” still goes to the model.
enum Instant: Equatable {
    case scroll(Screen.Way, Int), end(top: Bool), nextTab, lastTab, newTab, back, forward, zoomIn, zoomOut

    static func of(_ text: String, name: String = "Fen") -> Instant? {
        var w = text.lowercased().split { !$0.isLetter && $0 != "'" }.map(String.init)
        let me = name.lowercased().split { !$0.isLetter }.map(String.init)
        while let f = w.first, ["hey", "ok", "okay", "please", "now", "and", "just"].contains(f) || me.contains(f) || ["can you", "could you"].contains(w.prefix(2).joined(separator: " ")) { w.removeFirst(["can", "could"].contains(f) ? 2 : 1) }
        while let l = w.last, ["please", "now", "again"].contains(l) || (w.count > 1 && me.contains(l)) { w.removeLast() }
        var times = 1
        for (end, n) in [("a little bit", 1), ("a little", 1), ("a bit", 1), ("some more", 1), ("more", 1), ("a lot", 4), ("twice", 2)] where (" " + w.joined(separator: " ")).hasSuffix(" " + end) { w.removeLast(end.split(separator: " ").count); times = n; break }
        switch w.joined(separator: " ") {
        case "scroll down", "page down", "scroll", "keep scrolling": return .scroll(.down, times)
        case "scroll up", "page up", "scroll back up": return .scroll(.up, times)
        case "scroll left": return .scroll(.left, times)
        case "scroll right": return .scroll(.right, times)
        case "scroll to the top", "scroll to top", "go to the top", "back to the top", "scroll all the way up": return .end(top: true)
        case "scroll to the bottom", "scroll to bottom", "go to the bottom", "scroll all the way down": return .end(top: false)
        case "next tab", "go to the next tab", "switch to the next tab": return .nextTab
        case "previous tab", "last tab", "go to the previous tab", "switch to the previous tab": return .lastTab
        case "new tab", "open a new tab", "open new tab": return .newTab
        case "go back", "go back a page", "back": return .back
        case "go forward", "forward": return .forward
        case "zoom in": return .zoomIn
        case "zoom out": return .zoomOut
        default: return nil
        }
    }
    /// The keys, and what the app's own menu has to call them. Command-[ goes back in a browser, but moves the text in an editor. With =, the whole name: “Send Backward” isn't “Back”.
    var keys: [(keys: String, means: [String])] {
        switch self {
        case .scroll: []
        case .end(let top): [(top ? "home" : "end", [])]
        case .nextTab: ["cmd+shift+]", "ctrl+tab", "cmd+opt+right"].map { ($0, ["next tab"]) }
        case .lastTab: ["cmd+shift+[", "ctrl+shift+tab", "cmd+opt+left"].map { ($0, ["previous tab", "last tab"]) }
        case .newTab: [("cmd+t", ["new tab"])]
        case .back: ["cmd+[", "cmd+left"].map { ($0, ["=back", "=go back"]) }
        case .forward: ["cmd+]", "cmd+right"].map { ($0, ["=forward", "=go forward"]) }
        case .zoomIn: [("cmd+=", ["zoom in", "bigger", "larger"]), ("cmd+shift+=", ["zoom in", "bigger", "larger"])]
        case .zoomOut: [("cmd+-", ["zoom out", "smaller"])]
        }
    }
    var done: String {
        switch self {
        case .scroll(let way, _): "Scrolled \(way.rawValue)"
        case .end(let top): top ? "At the top" : "At the bottom"
        case .nextTab: "Next tab"; case .lastTab: "Previous tab"; case .newTab: "New tab"
        case .back: "Went back"; case .forward: "Went forward"; case .zoomIn: "Zoomed in"; case .zoomOut: "Zoomed out"
        }
    }

    /// What can be said to a job that's going on.
    enum Steer { case skip, drop, pause, resume }
    static func steer(_ text: String) -> Steer? {
        switch text.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).joined(separator: " ") {
        case "skip", "skip that", "skip it", "skip this", "skip this one", "skip that one": .skip
        case "skip the next one", "skip the next thing", "forget the next one", "forget the next thing", "drop the next one": .drop
        case "pause", "pause that", "pause for a second", "pause for a moment": .pause
        case "resume", "continue", "go on", "carry on", "keep going": .resume
        default: nil
        }
    }
    static func check() {
        Guard.must(of("Scroll down.") == .scroll(.down, 1) && of("Hey Fen, scroll down a lot please") == .scroll(.down, 4) && of("next tab") == .nextTab && of("Scroll up a bit") == .scroll(.up, 1), "instant")
        for s in ["scroll down to the prices", "next", "go back to Sam's email", "open a new tab and search for shoes", "back up my files", "", "fen", "please", "a lot"] { Guard.must(of(s) == nil, "not instant: " + s) }
    }
}

extension Hands {
    /// The window in front, looked at quickly, so the usual checks know what they're about.
    private func quick(_ app: NSRunningApplication) async throws {
        try Run.check()
        aim(at: app)
        _ = try await screen.read(app.processIdentifier, name: app.localizedName ?? "this app", changes: true, within: 0.08)
    }
    /// Does it, or says no by giving back false, and then the model gets the request as usual.
    func instant(_ i: Instant, in app: NSRunningApplication) async throws -> Bool {
        guard may(app) else { return false }
        if case .scroll(let way, let times) = i { try await quick(app); try await act("scroll", ["direction": way.rawValue, "times": times], in: app); return true }
        // Terminals and System Settings have rules of their own, for the model to work out.
        guard !terminal(app), !settings(app), !Guard.isHandsOff(app.localizedName ?? "") else { return false }
        try await quick(app)
        for k in i.keys {
            if !k.means.isEmpty { let m = await screen.meaning(k.keys).lowercased(); guard k.means.contains(where: { $0.hasPrefix("=") ? m == $0.dropFirst() : m.contains($0) }) else { continue } }
            try await act("press", ["keys": k.keys], in: app)
            return true
        }
        return false
    }
}
