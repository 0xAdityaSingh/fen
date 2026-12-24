import AVFoundation
import Speech
import SwiftUI

/// Getting started, one thing at a time, in Fen's own bubble. Steps that are already done are skipped.
enum Tour: Int { case hello, brain, eyes, ears, go

    static var canHear: Bool { SFSpeechRecognizer.authorizationStatus() == .authorized && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    static var refused: Bool {
        [.denied, .restricted].contains(SFSpeechRecognizer.authorizationStatus()) || [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .audio))
    }
    var done: Bool { switch self { case .eyes: AXIsProcessTrusted(); case .ears: Self.canHear; default: false } }
    var next: Tour? {
        var t = Tour(rawValue: rawValue + 1)
        while let now = t, now.done { t = Tour(rawValue: now.rawValue + 1) }
        return t
    }
}

struct Welcome: View {
    let me: Assistant, step: Tour
    @State private var service: Provider?
    @State private var asked = false
    private var brains: Connections { me.brains }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch step {
            case .hello:
                talk("Hi, I’m \(me.look.displayName).", "I live on your Mac. Tell me what you want, and I’ll open, click, type and find things for you. Let’s get me ready. It takes a minute or two.")
                buttons("Not now", { me.endTour() }, "Let’s go") { me.nextStep() }
            case .brain:
                if let service { connect(service) } else { choose }
            case .eyes:
                talk("Let me use your apps", asked ? "Find Fen in the list that macOS opened, and switch it on. I’ll notice when it’s done." :
                    "This lets me read the window you’re in, click and type. I never read password fields, and I ask before I send, buy or delete.")
                buttons("Later", { me.nextStep() }, asked ? "Ask again" : "Turn on") {
                    asked = true
                    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                }
            case .ears:
                talk("Let me hear you", Tour.refused ? "It’s switched off for me right now. Turn on Fen under Microphone and under Speech Recognition." :
                    "Your voice is turned into text on this Mac, and I listen only after you call me.")
                buttons("I’ll type instead", { me.nextStep() }, Tour.refused ? "Open Settings" : "Allow", listen)
            case .go:
                talk("Try me", Tour.canHear ? "Press Control and Space, then say “Open my Downloads.” Press them again when you’re done talking." :
                    "Click my face in the menu bar and type “Open my Downloads.”")
                buttons(nil, {}, "Finish") { me.endTour() }
            }
        }
        .padding(16).frame(width: 330)
        .task(id: step) {
            // Permissions and sign-ins happen in other windows, so keep an eye out.
            while !Task.isCancelled, step != .hello, step != .go {
                if step.done { Sound.done.play(); me.nextStep(); return }
                if step == .brain { await brains.refresh() }
                try? await Task.sleep(for: .seconds(step == .brain ? 3 : 1))
            }
        }
    }

    private func talk(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 16, weight: .semibold))
            Text(text).font(.system(size: 13)).foregroundStyle(.white.opacity(0.72)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func buttons(_ quiet: String?, _ skip: @escaping () -> Void, _ main: String?, _ act: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            ForEach(0..<5, id: \.self) { i in Capsule().fill(i == step.rawValue ? me.look.color : .white.opacity(0.2)).frame(width: i == step.rawValue ? 14 : 5, height: 5) }
            Spacer(minLength: 6)
            if let quiet {
                Button(action: skip) { Text(quiet).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.65)).padding(.horizontal, 8).frame(height: 30).contentShape(.rect) }.buttonStyle(.plain)
            }
            if let main { Button(action: act) { Text(main).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Color(0x141416)).padding(.horizontal, 15).frame(height: 30).background(.white, in: .capsule).contentShape(.capsule) }.buttonStyle(.plain) }
        }
        .padding(.top, 2)
        .accessibilityElement(children: .contain)
    }

    // MARK: Choosing a model

    private var choose: some View {
        VStack(alignment: .leading, spacing: 11) {
            talk("Which AI should I use?", "What you ask, and what I read to do it, goes to the one you pick.")
            Card {
                ForEach(Array(Provider.allCases.enumerated()), id: \.element) { i, p in
                    let ready = brains.connected.contains(p)
                    if i > 0 { Line(inset: 44) }
                    Button { ready ? use(p) : (service = p) } label: {
                        HStack(spacing: 10) {
                            Tile(p, size: 23)
                            Text(p.name).font(.system(size: 13)) + Text("  " + (p == .ollama ? "on this Mac" : p.needsKey ? "API key" : "with your plan")).font(.system(size: 11)).foregroundStyle(.secondary)
                            Spacer(minLength: 4)
                            Text(ready ? "Use" : "Connect").font(.system(size: 11.5, weight: .medium)).foregroundStyle(ready ? Color(0x141416) : .white)
                                .padding(.horizontal, 9).frame(height: 21).background(ready ? .white : .white.opacity(0.12), in: .capsule)
                        }
                        .lineLimit(1).padding(.horizontal, 10).frame(height: 36).contentShape(.rect)
                    }
                    .buttonStyle(Hover())
                }
            }
            buttons("Later", { me.nextStep() }, nil) {}
        }
    }
    private func connect(_ p: Provider) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { service = nil } label: { Label("Back", systemImage: "chevron.left").font(.system(size: 12.5, weight: .medium)).contentShape(.rect) }.buttonStyle(.plain).foregroundStyle(.white.opacity(0.7))
            if !brains.connected.contains(p) { ProviderPage(me: me, provider: p) {} }
        }
        .onChange(of: brains.connected.contains(p)) { _, on in if on { use(p) } }
    }
    private func use(_ p: Provider) {
        if let model = brains.pick(p) ?? brains.models[p]?.first { brains.use(p, model) }
        Sound.done.play()
        me.nextStep()
    }

    // MARK: Hearing

    private func listen() {
        if Tour.refused {
            let page = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized ? "Privacy_SpeechRecognition" : "Privacy_Microphone"
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)")!)
            return
        }
        // Answered on another thread; the watcher above sees the result.
        SFSpeechRecognizer.requestAuthorization { _ in AVCaptureDevice.requestAccess(for: .audio) { _ in } }
    }
}
