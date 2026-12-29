import SwiftUI

/// A window that shows Fen's pointer, words and questions at work on a made-up mail app drawn inside it.
/// It runs Fen's real click and question code against Tests/Kit.swift's pretend window, so nothing outside this window is read or clicked. No model, no network, no microphone.
@MainActor @Observable final class Show {
    static let size = CGSize(width: 940, height: 640)
    static let mailBox = CGRect(x: 40, y: 70, width: 620, height: 420)
    let me = Assistant()
    @ObservationIgnored let mail: Mail
    private(set) var title = ""
    private(set) var about = ""
    private(set) var result = ""
    private(set) var number = 0
    @ObservationIgnored private var job: Task<Void, Never>?
    /// The real mouse is only looked at, to notice when you move it. For the pretend drag, a made-up one.
    @ObservationIgnored private var madeUp: CGPoint?

    init() {
        mail = Mail(["Priya Nair · Lunch · 2 Nov", "Dana Holt · Contract draft · 3 Nov", "Dana Holt · Contract draft · 20 Nov", "Mia Chen · Photos · 9 Nov"], app: Pretend(guide: me.guide))
        me.guide.attach(layer: NSPanel(), body: nil, bubble: nil)
        mail.place = { n in
            let b = Self.mailBox
            return n >= 100 ? CGRect(x: b.minX + 20 + CGFloat(n - 100) * 96, y: b.minY + 120, width: 84, height: 30) : CGRect(x: b.minX + 16, y: b.minY + 56 + CGFloat(n - 1) * 46, width: b.width - 32, height: 38)
        }
        mail.app.person = { [me] q, c in await me.pose(asking: q, c) }
        home()
    }
    private func home() { me.guide.carry(to: CGPoint(x: 800, y: 400)); me.guide.drop() }
    private func reset(_ request: String) async {
        me.pose(.rest); me.guide.wipe(); mail.open = nil; mail.app.done = []; mail.app.asked = []; result = ""
        let real = Hand()
        mail.app.guide.user = Hand(at: { [weak self] in self?.madeUp ?? real.at() }, down: { false }, rested: { real.rested() })
        mail.app.renew(); await mail.app.start(request, hand: false)
        home()
    }
    let scenes = 10
    var draft = ""
    var talks: Bool { number == 6 }
    func say() {
        let t = draft.trimmingCharacters(in: .whitespaces); draft = ""
        if !t.isEmpty { me.typed(t) }
    }
    func go(_ n: Int) {
        job?.cancel()
        if me.busy { me.typed("stop") }
        number = (n + scenes) % scenes
        job = Task { await reset(""); try? await Task.sleep(for: .seconds(0.6)); if !Task.isCancelled { await play(number) } }
    }
    private func rest(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    private func play(_ n: Int) async {
        switch n {
        case 0:
            (title, about) = ("Fen's own pointer", "It opens a message and stars it. The orange arrow is Fen's. Yours stays where you left it.")
            await reset("Star the photos from Mia"); await rest(0.8)
            await mail.app.click(4); await rest(1); await mail.app.click("Star"); result = "Done: \(mail.app.done.last ?? "nothing")"
            await rest(0.6); me.guide.park(); me.pose(.reply, "I starred Mia’s photos.")
        case 1:
            (title, about) = ("Your hand comes first", "Keep moving your mouse now. Fen fades, says it's paused, and carries on half a second after you stop.")
            await reset("Look around")
            for i in 0..<12 where !Task.isCancelled { await mail.app.click(i % 2 == 0 ? 1 : 100); await rest(0.7) }
            me.guide.park(); result = "Finished."
        case 2:
            (title, about) = ("Two things fit, so it asks", "“Archive Dana Holt's contract draft”, but there are two. Pick one, or type “not the 3 November one” to see it ask again.")
            await reset("Archive Dana Holt's contract draft"); await rest(0.6)
            await mail.app.click(3); await rest(0.8)
            let trouble = await mail.app.click("Archive")
            guard !Task.isCancelled else { return }
            result = mail.app.done.last.map { "Done: \($0)" } ?? "Nothing was archived. Fen told the model: \(trouble ?? "")"
            me.guide.park(); me.pose(.reply, mail.app.done.isEmpty ? "I left both drafts alone." : "I archived the one you picked.")
        case 3:
            (title, about) = ("Words beside what they're about", "“What is this one?” The answer sits by the message. No arrow unless you ask for one.")
            await reset("What is this?"); await rest(0.4); note(.words, "This draft is the newer of the two."); me.pose(.reply, "", beside: true)
        case 4:
            (title, about) = ("“Point to it”", "The same, with an arrow, because you asked.")
            await reset("Point to it"); await rest(0.4); note(.arrow, "Mia’s photos are here."); me.pose(.reply, "", beside: true)
        case 7:
            (title, about) = ("It keeps watching", "The star takes three seconds to show. Fen says it's waiting, and notices when it comes. A pretend model would hear about it with its next step.")
            await reset("Star the photos from Mia"); await rest(0.4)
            let h = mail.app.hands; h.pace = Pace(); mail.open = 3; mail.rows[3] = "Mia Chen · Photos · 9 Nov"; mail.draw()
            try? await mail.app.screen.use(mail.app.stage); await h.shown()
            _ = try? await h.go("click", ["item": 101], in: .current); result = "Pressed Star. " + (h.log.last ?? "")
            await rest(3); guard !Task.isCancelled else { return }
            mail.rows[3] = "★ Mia Chen · Photos · 9 Nov"; mail.draw(); await rest(1.6); result = "Then: " + (h.log.last ?? "")
            await rest(1.5); me.guide.park(); h.watcher.stop(); mail.rows[3] = "Mia Chen · Photos · 9 Nov"
        case 6:
            (title, about) = ("Change your mind", "It's opening and starring every message. Press Return to correct it, or type wait, stop, or your own words. The model is a pretend one.")
            draft = "no, only the photos from Mia"
            await reset("")
            try? await me.rig(mail.app.stage) { [weak self] text, hands in hands.may = { _ in true }; return try await self?.pretendModel(text, hands) ?? "" }
            me.typed("Star every message")
            while !Task.isCancelled { result = mail.app.done.isEmpty ? "" : "Done so far: " + mail.app.done.joined(separator: ", "); await rest(0.1) }
        case 8:
            (title, about) = ("Words as they're written", "The answer shows while the model is still writing it. What it says before using a tool is taken away again. The model is a pretend one.")
            await reset("")
            try? await me.rig(mail.app.stage) { [weak self] _, _ in
                for w in ["Let ", "me ", "look."] { self?.me.live?.add(w); await self?.rest(0.12) }
                await self?.rest(0.5); self?.me.live?.drop(); await self?.rest(0.6)
                let said = "You have four messages. Two are contract drafts from Dana, and the one from 20 November is newer."
                for w in said.split(separator: " ") { self?.me.live?.add(w + " "); await self?.rest(0.13) }
                return said
            }
            me.typed("What's in my inbox?")
        case 9:
            (title, about) = ("Talk that isn't for Fen", "With Keep listening on, what doesn't sound meant for it goes nowhere. It shows for a moment, and a click says it was meant.")
            await reset(""); me.guide.carry(to: CGPoint(x: 700, y: 400)); me.guide.drop(); me.pose(.listening, listening: true); await rest(1.2); me.said("It was a beautiful morning in Paris, and nobody was about")
        default:
            (title, about) = ("Borrowing the real mouse", "Nothing but the real mouse can drag, so Fen says when it has it. This drag is made up: your mouse isn't touched.")
            await reset("Drag"); me.pose(.listening, listening: true); await rest(1.6); me.pose(.working, "Dragging", listening: true)
            madeUp = CGPoint(x: 120, y: 330); defer { madeUp = nil }
            _ = try? await me.guide.move(to: madeUp!) { _ in }
            me.guide.hold()
            for i in 0...90 where !Task.isCancelled { madeUp = CGPoint(x: 120 + CGFloat(i) * 5, y: 330); await rest(0.02) }
            me.guide.release(at: madeUp!); me.guide.tap(); await rest(0.8); me.guide.park()
        }
    }
    /// Knows one thing: star every message, or the ones whose sender or subject was named in the last correction.
    private func pretendModel(_ text: String, _ hands: Hands) async throws -> String {
        let last = text.matches(of: #/Then they said: “(.*?)”/#).last.map { Targets.words(String($0.1)) }
        let rows = mail.rows.indices.filter { i in last.map { !Targets.words(mail.rows[i]).isDisjoint(with: $0) } ?? true }
        for i in rows {
            if mail.open != nil { try await look(hands, 100); await rest(0.4) }
            await rest(0.7); try await look(hands, i + 1); await rest(0.9)
            if mail.app.done.contains("star \(mail.rows[i])") == false { try await look(hands, 101) }
        }
        return rows.isEmpty ? "Okay, I left the rest alone." : last == nil ? "I starred all four." : "Okay, only that one from here."
    }
    private func look(_ hands: Hands, _ item: Int) async throws { await me.look(); try await hands.act("click", ["item": item], in: .current) }
    private func note(_ kind: Mark.Kind, _ text: String) {
        let m = Mark(id: 0, kind: kind, text: text, box: mail.place(kind == .words ? 3 : 4)!)
        me.guide.draw([m]) { ([m], true) }
    }
}

struct Stage: View {
    let show: Show
    var body: some View {
        let g = show.me.guide
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(0x33415C), Color(0x5C4A6B)], startPoint: .top, endPoint: .bottom)
            TimelineView(.periodic(from: .now, by: 0.05)) { _ in app }
            // Fen's own views, exactly as the app draws them.
            Bubble(me: show.me).frame(width: Guide.bubbleSize.width, height: Guide.bubbleSize.height).offset(x: g.bubbleOrigin.x, y: g.bubbleOrigin.y)
            DotBody(me: show.me).frame(width: 130, height: 130).offset(x: g.dot.x - 65, y: g.dot.y - 65)
            GuideLayer(me: show.me).frame(width: Show.size.width, height: Show.size.height, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 5) {
                Text("\(show.number + 1) of \(show.scenes)   \(show.title)").font(.system(size: 17, weight: .semibold))
                Text(show.about).font(.system(size: 13)).foregroundStyle(.white.opacity(0.85))
                Text(show.result).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7)).lineLimit(2).frame(height: 30, alignment: .topLeading)
                if show.talks {
                    TextField("Correct it, or type stop", text: Bindable(show).draft).textFieldStyle(.roundedBorder).foregroundStyle(.black).frame(width: 420).onSubmit { show.say() }.environment(\.colorScheme, .light)
                }
                HStack { Button("Back") { show.go(show.number - 1) }; Button("Play again") { show.go(show.number) }; Button("Next") { show.go(show.number + 1) }.keyboardShortcut(show.talks ? nil : .defaultAction); Spacer(); Button("Close preview") { NSApp.terminate(nil) }.keyboardShortcut(.cancelAction) }
            }
            .foregroundStyle(.white).padding(.horizontal, 40).frame(width: Show.size.width).offset(y: show.talks ? 496 : 505)
        }
        .frame(width: Show.size.width, height: Show.size.height).clipped()
    }
    private var app: some View {
        let b = Show.mailBox, m = show.mail
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .windowBackgroundColor)).frame(width: b.width, height: b.height).offset(x: b.minX, y: b.minY)
            Text(m.open.map { m.rows[$0] } ?? "Inbox").font(.system(size: 15, weight: .semibold)).offset(x: b.minX + 20, y: b.minY + (m.open == nil ? 18 : 78))
            ForEach(m.open == nil ? Array(1...m.rows.count) : Array(100...104), id: \.self) { n in
                let r = m.place(n)!
                Text(n < 100 ? m.rows[n - 1] : ["Back", "Star", "Archive", "Delete", "Reply"][n - 100]).font(.system(size: 13)).padding(.horizontal, n < 100 ? 12 : 0)
                    .frame(width: r.width, height: r.height, alignment: n < 100 ? .leading : .center).background(.primary.opacity(0.08), in: .rect(cornerRadius: 7)).offset(x: r.minX, y: r.minY)
            }
            Text("Made-up mail").font(.system(size: 11)).foregroundStyle(.secondary).offset(x: b.maxX - 100, y: b.minY + 20)
        }
    }
}

@main struct PreviewApp {
    @MainActor static func main() {
        UserDefaults.standard.register(defaults: ["sounds": false])
        let app = NSApplication.shared, show = Show()
        app.setActivationPolicy(.regular)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: Show.size), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Fen preview (nothing here is real)"
        window.contentView = NSHostingView(rootView: Stage(show: show)); window.isReleasedWhenClosed = false; window.center()
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; window.level = .floating // easy to find, whichever desktop you're on
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in MainActor.assumeIsolated { NSApp.terminate(nil) } }
        if let at = CommandLine.arguments.firstIndex(of: "--pictures") { return pictures(show, window, into: CommandLine.arguments[at + 1]) }
        window.makeKeyAndOrderFront(nil); app.activate()
        show.go(0)
        Task { try? await Task.sleep(for: .seconds(3 * 3600)); NSApp.terminate(nil) } // never left behind
        app.run()
    }
    /// For checking without showing anything: a picture of each scene, from a window that's never put on the screen.
    @MainActor static func pictures(_ show: Show, _ window: NSWindow, into folder: String) {
        for (n, t) in [(0, 2.0), (0, 5.5), (2, 3.6), (3, 3.2), (4, 3.2), (5, 3.6), (6, 4.2), (6, 9.0), (7, 3.6), (7, 8.0), (8, 4.0), (8, 8.0), (9, 3.0)] {
            show.go(n); RunLoop.main.run(until: .now + min(t, 4.2))
            if t > 5, n == 6 { show.say(); RunLoop.main.run(until: .now + t - 4.2) } else if t > 4.2 { RunLoop.main.run(until: .now + t - 4.2) }
            let v = window.contentView!, r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r)
            try! r.representation(using: .png, properties: [:])!.write(to: URL(filePath: "\(folder)/\(n)-\(t).png"))
        }
        exit(0)
    }
}
