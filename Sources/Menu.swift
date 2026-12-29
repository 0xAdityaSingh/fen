import ServiceManagement
import SwiftUI

/// The menu bar panel: one quiet page, with details a click away.
struct MenuPanel: View {
    enum Page: Equatable { case main, models, provider(Provider), looks, access }

    @Bindable var me: Assistant
    @State var page = Page.main
    @State private var draft = ""
    @State private var open = false     // Fen holds still while the panel is closed
    @State private var canUse = AXIsProcessTrusted()
    @State private var canPicture = CGPreflightScreenCaptureAccess()
    @AppStorage("sight") private var sight = Sight.asked.rawValue
    @AppStorage("sightBudget") private var sightBudget = 6
    @AppStorage("watchesPictures") private var watchesPictures = false
    @AppStorage("onlyByName") private var onlyByName = false
    @AppStorage("speaks") private var speaks = false
    @AppStorage("pointerSpeed") private var pointerSpeed = "normal"
    @AppStorage("sendsWindow") private var sendsWindow = false
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    @FocusState private var asking: Bool
    @Environment(\.dismiss) private var dismiss

    /// Every page is the same size. The menu's window doesn't follow its content, so a taller page would push
    /// its own header, and the way back, out of sight. Long pages scroll under a header that stays.
    static let size = CGSize(width: 320, height: 488)

    var body: some View {
        VStack(spacing: 0) {
            switch page {
            case .main: main.padding(14)
            case .models: sub("Model", back: .main) { models }
            case .provider(let p): sub(p.name, back: .models) { ProviderPage(me: me, provider: p) { go(.models) } }
            case .looks: sub("Appearance", back: .main) { looks }
            case .access: sub("Access", back: .main) { access }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            open = true
            canUse = AXIsProcessTrusted()
            canPicture = CGPreflightScreenCaptureAccess()
            atLogin = SMAppService.mainApp.status == .enabled
            Task { await me.brains.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in open = false }
    }
    private func go(_ p: Page) { withAnimation(.easeOut(duration: 0.16)) { page = p } }

    // MARK: Main

    private var main: some View {
        VStack(spacing: 0) {
        HStack(spacing: 11) {
            Dot(size: 58, look: me.look, phase: me.phase, level: open ? me.levels.last ?? 0 : 0, alive: open, pokable: true, work: me.work, sad: me.upset)
            VStack(alignment: .leading, spacing: 1) {
                Text(me.look.displayName).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Text(status).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button { me.toggle(); dismiss() } label: {
                Label(me.listening ? "Stop" : "Talk", systemImage: me.listening ? "stop.fill" : "mic.fill").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(nsColor: .windowBackgroundColor)).padding(.horizontal, 12).frame(height: 28)
                    .background(.primary.opacity(0.88), in: .rect(cornerRadius: 8, style: .continuous)).contentShape(.rect)
            }
            .buttonStyle(.plain).help(me.keys.rawValue)
        }
        .padding(.horizontal, 2)
        Spacer(minLength: 0)
        HStack(spacing: 8) {
            TextField(me.phase == .question ? "Type your answer" : me.busy ? "Correct it, or type stop" : "Ask \(me.look.displayName) anything", text: $draft).textFieldStyle(.plain).font(.system(size: 13)).focused($asking).onSubmit(send)
            Button(action: send) { Image(systemName: "arrow.up.circle.fill").font(.system(size: 17)).foregroundStyle(draft.isEmpty ? .tertiary : .primary) }
                .buttonStyle(.plain).disabled(draft.isEmpty).accessibilityLabel("Send")
        }
        .padding(.leading, 11).padding(.trailing, 7).frame(height: 34).modifier(Field())
        .onAppear { asking = true }
        .onChange(of: draft.isEmpty) { _, empty in
            if !empty { me.warmUp() }
        }
        .onDisappear {
            if !me.listening, !me.busy { Claude.cool() }
        }
        Spacer(minLength: 0)
        Card {
            Row("Model", icon: "cpu", value: me.brains.summary, attention: !me.brains.connected.contains(me.brains.provider)) { go(.models) }
            Line()
            Row("Appearance", icon: "paintpalette", dot: me.look) { go(.looks) }
            Line()
            Row("Access", icon: "hand.raised", value: canUse ? (canPicture ? "On" : "Pictures off") : "Needs you", attention: !canUse) { go(.access) }
        }
        Spacer(minLength: 0)
        Card {
            Switch("Keep listening", icon: "waveform", isOn: .init(get: { me.handsFree }, set: { me.setHandsFree($0) }))
                .help("Listen until you stop, quit \(me.look.displayName), or your Mac locks. What doesn’t sound meant for it is sent nowhere.")
            Line()
            Switch("Keep on screen", icon: "macwindow.on.rectangle", isOn: $me.shown)
            Line()
            Switch("Sounds", icon: "speaker.wave.2", isOn: $me.sounds)
            Line()
            Switch("Open at login", icon: "power", isOn: .init(get: { atLogin }, set: { on in
                // macOS keeps this one, so show what it says rather than what was asked.
                do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() } catch { NSLog("Fen: open at login: %@", "\(error)") }
                atLogin = SMAppService.mainApp.status == .enabled
                if on, !atLogin { SMAppService.openSystemSettingsLoginItems() }
            }))
        }
        Spacer(minLength: 0)
        HStack {
            Menu {
                Picker("Keys", selection: $me.keys) { ForEach(Keys.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.inline).labelsHidden()
            } label: { HStack(spacing: 4) { Text("\(me.keys.rawValue) to talk"); Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)) }.contentShape(.rect) }
            .menuStyle(.button).buttonStyle(.plain).foregroundStyle(.secondary).fixedSize().help("Choose the keys that call \(me.look.displayName)")
            if let v = me.updates.fresh {
                Spacer()
                Button { NSWorkspace.shared.open(Updates.page); dismiss() } label: { Label("Get Fen \(v)", systemImage: "arrow.down.circle.fill").foregroundStyle(me.look.color).contentShape(.rect) }.buttonStyle(.plain)
            }
            Spacer()
            Button { NSApp.terminate(nil) } label: { Text("Quit").padding(.horizontal, 8).frame(height: 24).contentShape(.rect) }
                .buttonStyle(.plain).foregroundStyle(.secondary).keyboardShortcut("q").padding(.trailing, -8)
        }
        .font(.system(size: 11.5)).padding(.horizontal, 4)
        }
    }
    private var status: String {
        switch me.phase {
        case .listening: me.handsFree ? "Listening continuously" : "Listening"
        case .working: "Working"
        case .ask: "Waiting for your OK"
        case .question: "Has a question for you"
        default: me.listening ? "Listening" : me.brains.connected.contains(me.brains.provider) ? "Ready" : "Connect a model to start"
        }
    }
    private func send() {
        let t = draft.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        draft = ""
        me.typed(t)
        dismiss()
    }
    private func sub(_ title: String, back: Page, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title).font(.system(size: 13, weight: .semibold))
                HStack {
                    Button { go(back) } label: {
                        Label("Back", systemImage: "chevron.left").labelStyle(.titleAndIcon).font(.system(size: 12.5, weight: .medium)).padding(.horizontal, 7).frame(height: 28).contentShape(.rect)
                    }
                    .buttonStyle(Hover(corner: 7)).keyboardShortcut(.cancelAction)
                    Spacer()
                }
            }
            .padding(.horizontal, 8).frame(height: 44)
            Rectangle().fill(.primary.opacity(0.07)).frame(height: 0.5)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) { content() }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    // MARK: Models

    @ViewBuilder private var models: some View {
        let on = Provider.allCases.filter(me.brains.connected.contains), off = Provider.allCases.filter { !on.contains($0) }
        ForEach(on) { service($0) }
        if !off.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(on.isEmpty ? "Choose a service" : "Add a service").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary).padding(.horizontal, 4)
                Card {
                    ForEach(Array(off.enumerated()), id: \.element) { i, p in
                        if i > 0 { Line(inset: 46) }
                        Button { go(.provider(p)) } label: {
                            HStack(spacing: 10) {
                                Tile(p)
                                VStack(alignment: .leading, spacing: 0.5) {
                                    Text(p.name).font(.system(size: 13))
                                    Text(p.about).font(.system(size: 11)).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                Text("Connect").font(.system(size: 11.5, weight: .medium)).padding(.horizontal, 9).frame(height: 21)
                                    .background(.primary.opacity(0.08), in: .rect(cornerRadius: 6, style: .continuous))
                            }
                            .padding(.leading, 11).padding(.trailing, 10).frame(height: 43).contentShape(.rect)
                        }
                        .buttonStyle(Hover())
                    }
                }
            }
        }
        Note("What you say and what Fen looks at goes to the model you pick. With Ollama, it stays on this Mac.")
    }
    /// A connected service and its models: one click to switch.
    private func service(_ p: Provider) -> some View {
        let all = me.brains.models[p] ?? [], pick = me.brains.pick(p)
        // Long lists show the chosen one and a few more; the rest are a page away.
        let short = all.count <= 5 ? all : Array(((pick.map { [$0] } ?? []) + all.filter { $0 != pick }).prefix(4))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Tile(p, size: 18)
                Text(p.name).font(.system(size: 12.5, weight: .semibold))
                Text(p.about).font(.system(size: 11.5)).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if p.needsKey || p == .chatgpt {
                    Menu {
                        Button(p.needsKey ? "Disconnect and Delete Key" : "Disconnect", role: .destructive) { withAnimation { me.brains.disconnect(p) } }
                    } label: { Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("\(p.name) options")
                }
            }
            .padding(.horizontal, 4)
            Card {
                ForEach(Array(short.enumerated()), id: \.element) { i, m in
                    if i > 0 { Line(inset: 12) }
                    ModelRow(me: me, provider: p, model: m)
                    if me.brains.provider == p, m == pick { EffortRow(me: me) }
                }
                if short.isEmpty { HStack { ProgressView().controlSize(.small); Text("Loading models").font(.system(size: 12)).foregroundStyle(.secondary) }.frame(maxWidth: .infinity).frame(height: 34) }
                if all.count > short.count {
                    Line(inset: 12)
                    Button { go(.provider(p)) } label: {
                        HStack { Text("All \(all.count) models"); Spacer(); Image(systemName: "chevron.right").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.tertiary) }
                            .font(.system(size: 12.5)).foregroundStyle(.secondary).padding(.horizontal, 12).frame(height: 32).contentShape(.rect)
                    }
                    .buttonStyle(Hover())
                }
            }
        }
        .task(id: p) { if me.brains.models[p] == nil { try? await me.brains.load(p) } }
    }

    // MARK: Appearance

    @ViewBuilder private var looks: some View {
        HStack(spacing: 14) {
            Dot(size: 74, look: me.look, alive: open, pokable: true)
            VStack(alignment: .leading, spacing: 5) {
                TextField("Name", text: $me.look.name).textFieldStyle(.plain).font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 10).frame(height: 32).modifier(Field())
                    .onChange(of: me.look.name) { _, new in if new.count > 20 { me.look.name = String(new.prefix(20)) } }
                Text(me.look.character.animal).font(.system(size: 12)).foregroundStyle(.secondary).padding(.leading, 10)
            }
        }
        HStack {
            Text("Pointer").font(.system(size: 12)).foregroundStyle(.secondary)
            Picker("Pointer speed", selection: $pointerSpeed) { ForEach(Guide.Speed.allCases, id: \.rawValue) { Text($0.rawValue.capitalized).tag($0.rawValue) } }.pickerStyle(.segmented).labelsHidden().controlSize(.small)
        }
        .padding(.horizontal, 4)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(Look.Character.allCases, id: \.self) { c in
                let on = me.look.character == c
                Button { withAnimation(.easeOut(duration: 0.15)) { me.look.character = c } } label: {
                    VStack(spacing: 1) {
                        Dot(size: 48, look: Look(character: c))
                        Text(c.rawValue.capitalized).font(.system(size: 11.5, weight: on ? .semibold : .regular)).foregroundStyle(on ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity).frame(height: 74).background(.primary.opacity(on ? 0.09 : 0.04), in: .rect(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? me.look.color : .primary.opacity(0.06), lineWidth: on ? 1.5 : 0.5)).contentShape(.rect)
                }
                .buttonStyle(.plain).help(c.animal).accessibilityLabel("\(c.rawValue), \(c.animal)").accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    // MARK: Access

    @ViewBuilder private var access: some View {
        Card {
            permission("See and use apps", "To read windows, click and type", canUse) { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
            Line(inset: 12)
            permission("Look at pictures", "For images, charts and designs", canPicture) { CGRequestScreenCaptureAccess() }
        }
        Card {
            HStack {
                Text("Send pictures").font(.system(size: 13)); Spacer(minLength: 8)
                Picker("Send pictures", selection: $sight) { ForEach(Sight.allCases, id: \.rawValue) { Text($0.name).tag($0.rawValue) } }.labelsHidden().fixedSize()
            }
            .padding(.horizontal, 12).frame(height: 42)
            if sight == Sight.auto.rawValue {
                Line()
                HStack {
                    Text("At most, for one task").font(.system(size: 13)); Spacer(minLength: 8)
                    Picker("Most pictures for one task", selection: $sightBudget) { ForEach(Sight.budgets, id: \.self) { Text("\($0)").tag($0) } }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                .padding(.horizontal, 12).frame(height: 42)
            }
        }
        .disabled(!canPicture)
        Note(sight == Sight.auto.rawValue ? "Your model gets a picture of the window Fen works in when a click changes nothing it can read, when only the picture changed, or when an app says little in words. Never between tasks, and never video. Each one takes a moment, and uses some of your plan or credit."
             : sight == Sight.never.rawValue ? "Your model never gets a picture, even if it asks." : "Your model gets a picture of the window only when it asks for one during a task.")
        Card { Switch("Notice changes in pictures", icon: "photo", isOn: sight == Sight.auto.rawValue ? .constant(true) : $watchesPictures).disabled(!canPicture || sight == Sight.auto.rawValue) }
        Note("While a job is on, Fen compares small grey copies of the window it works in, on this Mac, to notice what shows no words. They’re never kept or sent. It tells your model only that something changed.")
        Card {
            Switch("Only when I say “\(me.look.displayName)”", icon: "person.wave.2", isOn: $onlyByName)
            Line()
            Switch("Speak answers", icon: "speaker.wave.2.bubble", isOn: $speaks)
        }
        Note("Keep listening leaves the microphone on until you stop, quit, or your Mac locks or sleeps. Fen transcribes on this Mac. What doesn’t sound meant for it is shown for a moment and sent nowhere, but it can’t tell voices apart. Answers are spoken by your Mac, and stop when you talk.")
        Card { Switch("Send the window with each request", icon: "bolt", isOn: $sendsWindow) }
        Note("Faster when you ask about what’s in front of you. Your model then gets the words in that window every time, even when they’re not needed. Never pictures, password boxes or hidden apps.")
        if let app = me.front, let id = app.bundleIdentifier, let name = app.localizedName {
            let blocked = Guard.isPrivate(app)
            Card {
                Switch("May look at \(name)", icon: "eye", isOn: .init(get: { !blocked && !me.hiddenApps.contains(id) },
                                                                      set: { if $0 { me.hiddenApps.remove(id) } else { me.hiddenApps.insert(id) } })).disabled(blocked)
            }
        }
        Note((canPicture ? "" : "After turning on pictures, quit and reopen Fen. ") + "Password managers are always off limits, and password fields are never read.")
        Card { Switch("Check for updates", icon: "arrow.down.circle", isOn: .init(get: { me.updates.on }, set: { me.updates.on = $0 })) }
        Note("You have Fen \(Updates.mine). About once a day, Fen asks GitHub for the newest version number. Nothing about you is sent.")
        Button("Show the welcome guide") { dismiss(); me.beginTour() }.buttonStyle(.link).font(.system(size: 12)).padding(.horizontal, 4)
    }
    private func permission(_ title: String, _ about: String, _ on: Bool, _ ask: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium))
                Text(about).font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if on { Text("On").font(.system(size: 11.5)).foregroundStyle(.secondary) } else { Button("Turn on", action: ask).controlSize(.small) }
        }
        .padding(.horizontal, 12).frame(height: 46)
    }
}

// MARK: - One service

struct ProviderPage: View {
    let me: Assistant
    let provider: Provider
    var done: () -> Void
    @State private var key = ""
    @State private var search = ""
    @State private var problem = ""
    @State private var work: Task<Void, Never>?
    @State private var installed = false
    @FocusState private var typing: Bool
    private var brains: Connections { me.brains }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if brains.connected.contains(provider) { picker } else {
                VStack(spacing: 7) {
                    Tile(provider, size: 40)
                    Text(headline).font(.system(size: 13, weight: .medium)).multilineTextAlignment(.center)
                    Text(explanation).font(.system(size: 11.5)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(1.5).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 10).padding(.vertical, 4)
                switch provider {
                case .claude: plan(steps: "Claude Code", install: "curl -fsSL https://claude.ai/install.sh | bash", signIn: claudeSignIn)
                case .chatgpt: plan(steps: "Codex", install: "brew install --cask codex", signIn: chatGPTSignIn)
                case .ollama: local
                default: keyForm
                }
            }
            if !trouble.isEmpty { Text(trouble).font(.system(size: 12)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4) }
        }
        .task {
            // Notice an install or a sign-in finishing in another window.
            while !Task.isCancelled, !brains.connected.contains(provider), !provider.needsKey {
                installed = provider == .chatgpt ? ChatGPT.path != nil : Claude.path != nil
                try? await Task.sleep(for: .seconds(2))
                if provider == .claude, installed { await brains.refresh() }
            }
        }
        .onDisappear { work?.cancel() }
    }
    private var headline: String {
        switch provider { case .claude: "Use your Claude plan"; case .chatgpt: "Use your ChatGPT plan"; case .ollama: "Use a model on this Mac"; default: "Connect with an API key" }
    }
    private var explanation: String {
        switch provider {
        case .claude: "Fen reaches it through Claude Code, Anthropic’s own app. No API key needed."
        case .chatgpt: "Fen reaches it through Codex, OpenAI’s own app. No API key needed, and Fen never sees your password."
        case .ollama: "Fen uses Ollama when it’s running and has a model that can use tools. Nothing leaves this Mac."
        default: "Saved in your Mac’s Keychain and sent only to \([.openai: "OpenAI", .gemini: "Google"][provider] ?? provider.name), which bills you for use."
        }
    }
    private func attempt(_ job: @escaping () async throws -> Void) {
        problem = ""
        work?.cancel()
        work = Task {
            do { try await job(); if brains.connected.contains(provider) { done() } }
            catch is CancellationError {}
            catch { if !Task.isCancelled { problem = (error as? Claude.Failure)?.message ?? "That didn’t work" } }
            if !Task.isCancelled { work = nil }
        }
    }

    // A plan, reached through the company's own program
    private var waiting: Bool { provider == .chatgpt && brains.signingIn }
    private var trouble: String { problem.isEmpty && provider == .chatgpt ? brains.signInProblem : problem }
    private func plan(steps app: String, install: String, signIn: @escaping () -> Void) -> some View {
        Card {
            step(1, "Install \(app)", done: installed) { Button("Install…") { terminal(install, name: "Install \(app)") }.help(install) }
            Line(inset: 12)
            step(2, waiting ? "Finish in your browser" : "Sign in", done: false) {
                if waiting { ProgressView().controlSize(.small); Button("Cancel") { brains.cancelSignIn() } } else { Button("Sign in…", action: signIn).disabled(!installed) }
            }
        }
    }
    private func step(_ n: Int, _ title: String, done: Bool, @ViewBuilder _ action: () -> some View) -> some View {
        HStack(spacing: 9) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(n).circle").font(.system(size: 15)).foregroundStyle(done ? .primary : .secondary)
            Text(title).font(.system(size: 13))
            Spacer(minLength: 8)
            if done { Text("Done").font(.system(size: 11.5)).foregroundStyle(.secondary) } else { action().controlSize(.small) }
        }
        .padding(.horizontal, 12).frame(height: 42)
    }
    private func chatGPTSignIn() { brains.signInToChatGPT() }
    private func claudeSignIn() { if let path = Claude.path { terminal("\"\(path)\" auth login", name: "Sign in to Claude") } }
    /// Shows the user exactly what runs, in their own Terminal, which opens .command files itself.
    private func terminal(_ command: String, name: String) {
        let brew = command.hasPrefix("brew ") && !["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].contains(where: FileManager.default.isExecutableFile)
        if brew { NSWorkspace.shared.open(provider.site); return }
        let file = FileManager.default.temporaryDirectory.appending(path: name + ".command")
        do {
            try "#!/bin/sh\nexport PATH=\"/opt/homebrew/bin:/usr/local/bin:$PATH\"\nclear\necho '\(command.replacingOccurrences(of: "'", with: ""))'\necho\n\(command)\necho\necho 'You can close this window and go back to Fen.'\n".write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
            NSWorkspace.shared.open(file)
        } catch { problem = "I couldn’t open Terminal. Run this there yourself: \(command)" }
    }

    // On this Mac
    private var local: some View {
        HStack {
            Link("Find a model", destination: provider.site).font(.system(size: 12))
            Spacer()
            Button("Check again") { attempt { await brains.refresh(); if !brains.connected.contains(.ollama) { throw Claude.Failure(message: "Ollama isn’t running, or has no models yet") } } }.disabled(work != nil)
        }
        .padding(.horizontal, 2)
    }

    // A key
    @ViewBuilder private var keyForm: some View {
        SecureField("Paste your key", text: $key).textFieldStyle(.plain).font(.system(size: 13)).focused($typing).onSubmit(connect)
            .padding(.horizontal, 11).frame(height: 34).modifier(Field()).onAppear { typing = true }
        HStack {
            Link("Get a key", destination: provider.site).font(.system(size: 12))
            Spacer()
            if work != nil { ProgressView().controlSize(.small) }
            Button("Connect", action: connect).keyboardShortcut(.defaultAction).disabled(key.isEmpty || work != nil)
        }
        .padding(.horizontal, 2)
        if provider == .openai { Note("Have a ChatGPT plan? Connect ChatGPT instead. A plan doesn’t cover API keys.") }
    }
    private func connect() {
        guard !key.isEmpty, work == nil else { return }
        let k = key
        attempt { try await brains.connect(provider, key: k); key = "" }
    }

    // Every model
    @ViewBuilder private var picker: some View {
        let all = brains.models[provider] ?? [], shown = search.isEmpty ? all : all.filter { $0.localizedCaseInsensitiveContains(search) || brains.title($0, provider).localizedCaseInsensitiveContains(search) }
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
            TextField("Search \(all.count) models", text: $search).textFieldStyle(.plain).font(.system(size: 13)).focused($typing).onAppear { typing = true }
        }
        .padding(.horizontal, 10).frame(height: 32).modifier(Field())
        if shown.isEmpty { Note("No model matches “\(search)”.") } else {
            Card {
                ScrollView { LazyVStack(spacing: 0) { ForEach(shown, id: \.self) { ModelRow(me: me, provider: provider, model: $0) } } }
                    .frame(height: min(272, CGFloat(shown.count) * 34)).scrollBounceBehavior(.basedOnSize)
                if brains.provider == provider { EffortRow(me: me) }
            }
        }
    }
}

/// How hard the chosen model thinks.
private struct EffortRow: View {
    let me: Assistant
    var body: some View {
        let b = me.brains, p = b.provider
        if let m = b.model, b.models[p] != nil {
            let all = b.levels(p, m)
            Line(inset: 12)
            HStack(spacing: 8) {
                Text("Effort").font(.system(size: 13))
                Text(all.isEmpty ? "" : "Higher is slower").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 8)
                if all.isEmpty { Text("Not offered by this model").font(.system(size: 11)).foregroundStyle(.secondary) } else {
                    Picker("Effort", selection: Binding(get: { b.effort }, set: { b.think($0, p, m) })) {
                        Text("Automatic").tag(String?.none)
                        ForEach(all, id: \.self) { Text(Connections.level($0)).tag(Optional($0)) }
                    }
                    .labelsHidden().pickerStyle(.menu).controlSize(.small).fixedSize()
                }
            }
            .padding(.horizontal, 12).frame(height: 36)
        }
    }
}
private struct ModelRow: View {
    let me: Assistant
    let provider: Provider, model: String
    var body: some View {
        let on = me.brains.provider == provider && me.brains.model == model
        Button { me.brains.use(provider, model) } label: {
            HStack(spacing: 8) {
                Text(me.brains.title(model, provider)).font(.system(size: 13, weight: on ? .medium : .regular)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                Text(hint).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(me.look.color).opacity(on ? 1 : 0)
            }
            .padding(.horizontal, 12).frame(height: 34).background(.primary.opacity(on ? 0.045 : 0)).contentShape(.rect)
        }
        .buttonStyle(Hover()).help(model).accessibilityAddTraits(on ? .isSelected : [])
    }
    private var hint: String {
        switch provider {
        case .claude: me.brains.notes[model] ?? ""
        case .openrouter: model.split(separator: "/").first.map(String.init) ?? ""
        default: ""
        }
    }
}

struct Tile: View {
    var provider: Provider, size: CGFloat
    init(_ p: Provider, size: CGFloat = 25) { provider = p; self.size = size }
    var body: some View {
        Image(systemName: provider.icon).font(.system(size: size * 0.46, weight: .semibold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(provider.tint.gradient, in: .rect(cornerRadius: size * 0.26, style: .continuous)).accessibilityHidden(true)
    }
}

// MARK: - Pieces

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }.background(.primary.opacity(0.05)).clipShape(.rect(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.primary.opacity(0.07), lineWidth: 0.5))
    }
}
private struct Field: ViewModifier {
    func body(content: Content) -> some View {
        content.background(.primary.opacity(0.05), in: .rect(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.primary.opacity(0.1), lineWidth: 0.5))
    }
}
struct Line: View {
    var inset: CGFloat = 39
    var body: some View { Rectangle().fill(.primary.opacity(0.08)).frame(height: 0.5).padding(.leading, inset) }
}
private struct Note: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.system(size: 11.5)).foregroundStyle(.secondary).lineSpacing(1.5).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4) }
}
struct Hover: ButtonStyle {
    var corner: CGFloat = 0
    @State private var over = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(.primary.opacity(configuration.isPressed ? 0.1 : over ? 0.05 : 0), in: .rect(cornerRadius: corner, style: .continuous)).onHover { over = $0 }
    }
}
private struct Row: View {
    var title: String, icon: String, value: String, look: Look?, attention: Bool, action: () -> Void
    init(_ title: String, icon: String, value: String = "", dot look: Look? = nil, attention: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.value = value; self.look = look; self.attention = attention; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon).font(.system(size: 12.5)).foregroundStyle(.secondary).frame(width: 18)
                Text(title).font(.system(size: 13))
                Spacer(minLength: 10)
                if attention { Circle().fill(.orange).frame(width: 6, height: 6) }
                if let look { Dot(size: 22, look: look) }
                Text(value).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.right").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12).frame(height: 42).contentShape(.rect)
        }
        .buttonStyle(Hover())
    }
}
private struct Switch: View {
    var title: String, icon: String
    @Binding var isOn: Bool
    init(_ title: String, icon: String, isOn: Binding<Bool>) { self.title = title; self.icon = icon; _isOn = isOn }
    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 9) {
                Image(systemName: icon).font(.system(size: 12.5)).foregroundStyle(.secondary).frame(width: 18)
                Text(title).font(.system(size: 13)).lineLimit(1)
                Spacer(minLength: 8)
            }
        }
        .toggleStyle(.switch).controlSize(.mini).padding(.horizontal, 12).frame(height: 42)
    }
}
