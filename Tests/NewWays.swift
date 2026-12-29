import SwiftUI

private let test = { @MainActor (n: String, b: () async throws -> Void) async in await Kit.test(n, b) }
@MainActor private func expect(_ ok: Bool, _ what: @autoclosure () -> String) { Kit.expect(ok, what()) }

/// Right-click, double-click, scrolling, typing and keys: the same checks as a click, right up to the event.
@MainActor func inputs() async {
    func page() async -> Pretend {
        let a = Pretend(); a.lines = ["App: Files", "Window: Files", "[1] row \"Report.pdf\"", "[2] button \"Delete\"", "[3] text field \"Name\" = \"\"", "[4] text field \"Other\" = \"\""]
        a.stage.press = { n in a.done.append("\(a.stage.how.rawValue) \(n)") }; a.stage.typed = { n, c in a.done.append("\(c)>\(n)") }; a.stage.key = { a.done.append("key \($0)") }
        await a.start("Rename the report"); return a
    }
    func go(_ a: Pretend, _ t: String, _ args: [String: Any]) async -> String { do { try await a.hands.act(t, args, in: .current); return "" } catch { return (error as? Screen.Problem)?.message ?? "\(error)" } }
    print("Every way in")
    await test("right-click and double-click reach the item, and the log says which it was") {
        let a = await page(); _ = await go(a, "click", ["item": 1, "how": "right-click"]); _ = await go(a, "click", ["item": 1, "how": "double-click"]); expect(a.done == ["right-click 1", "double-click 1"], "\(a.done)")
        expect(a.hands.log.suffix(2) == ["right-clicked “Report.pdf”", "double-clicked “Report.pdf”"], "\(a.hands.log)")
        let bad = await go(a, "click", ["item": 1, "how": "sideways"]); expect(a.done.count == 2 && bad.contains("Say how"), bad)
    }
    await test("a double click on Delete needs an OK like a click. A right-click only opens its menu") {
        let a = await page(); a.approves = false; _ = await go(a, "click", ["item": 2, "how": "double-click"]); expect(a.confirmed == ["Double-click “Delete”?"] && a.done.isEmpty, "\(a.confirmed), \(a.done)"); _ = await go(a, "click", ["item": 2, "how": "right-click"]); expect(a.confirmed.count == 1 && a.done == ["right-click 2"], "\(a.done)")
    }
    await test("too slow to check, or unreadable: nothing is done, whichever way") {
        for how in ["click", "right-click", "double-click"] { for slow in [true, false] { let a = await page(); a.stage.beforeClick = { if slow { a.stage.rushed = true } else { a.stage.broken = true } }; let said = await go(a, "click", ["item": 1, "how": how]); expect(a.done.isEmpty && said.contains("too slow to check"), "\(how): \(a.done) \(said)") } }
    }
    await test("another window at the last moment stops every way") {
        for (t, args) in [("click", ["item": 1]), ("click", ["item": 1, "how": "double-click"]), ("press", ["keys": "down"]), ("scroll", ["direction": "down"]), ("drag", ["x": 1, "y": 1, "to_x": 9, "to_y": 9, "what": "it"])] as [(String, [String: Any])] {
            let a = await page(); var inputs = 0; a.stage.input = { if case .back = $0 { return }; inputs += 1 }; var looks = 0
            a.guide.user = Hand(at: { .zero }, down: { looks += 1; return false }, rested: { 60 }); a.stage.beforeClick = { a.stage.window = 2 }
            if t != "click" { let w = await a.screen.glimpse(); a.stage.window = 2; do { switch t { case "press": try await a.screen.key("down", on: (0, w.window)); case "scroll": try await a.screen.scroll(.down, at: nil, times: 1, after: w.window); default: try await a.screen.drag(.zero, CGPoint(x: 9, y: 9), after: w.window) } } catch { a.confirmed.append("stopped") } } else { if await go(a, t, args) != "" { a.confirmed.append("stopped") } }
            expect(a.done.isEmpty && inputs == 0 && a.confirmed == ["stopped"], "\(t): \(a.done), \(inputs) inputs, \(a.confirmed)")
        }
    }
    await test("typing stops at the letter where the cursor went elsewhere") {
        let a = await page(); a.stage.typed = { n, c in a.done.append("\(c)>\(n)"); if a.done.count == 3 { a.stage.typingInto = 4 } }; let said = await go(a, "type", ["item": 3, "text": "hello"]); expect(a.done == ["h>3", "e>3", "l>3"] && said.contains("another field"), "\(a.done) \(said)")
    }
    await test("a key isn't pressed once the keyboard is on something else") { let a = await page(); a.stage.focus = 3; let w = await a.screen.glimpse().window; a.stage.focus = 4; var stopped = false; do { try await a.screen.key("a", on: (3, w)) } catch { stopped = true }; expect(stopped && a.done.isEmpty, "\(a.done)") }
    await test("scrolling goes all four ways, and stops halfway when another window comes") {
        for (way, want) in [("up", (1, 0)), ("down", (-1, 0)), ("left", (0, 1)), ("right", (0, -1))] { let a = await page(); var got: [(Int32, Int32)] = []; a.stage.input = { if case .scroll(let y, let x) = $0 { got.append((y, x)) } }; _ = await go(a, "scroll", ["direction": way]); expect(got.count == 8 && got.allSatisfy { $0.0.signum() == want.0 && $0.1.signum() == want.1 }, "\(way): \(got)") }
        let a = await page(); var n = 0; a.stage.input = { if case .scroll = $0 { n += 1; if n == 3 { a.stage.window = 2 } } }; let said = await go(a, "scroll", ["direction": "down"]); expect(n == 4 && said.contains("stopped scrolling"), "\(n), \(said)")
        let b = await page(); let bad = await go(b, "scroll", ["direction": "round"]); expect(bad.contains("which way"), bad)
    }
    await test("a drag doesn't begin if what's at either end has changed") { for x in [10, 90] { let a = await page(); a.stage.points = [10: 1, 90: 3]; let e = await a.screen.ends(CGPoint(x: 10, y: 1), CGPoint(x: 90, y: 1)); var inputs = 0; a.stage.input = { _ in inputs += 1 }; a.stage.points[x] = 2; var said = ""; do { try await a.screen.drag(CGPoint(x: 10, y: 1), CGPoint(x: 90, y: 1), expecting: e) } catch { said = (error as? Screen.Problem)?.message ?? "" }; expect(inputs == 0 && said.contains("one end"), "\(inputs) \(said)") } }
    await test("a place in a picture means nothing once the window has moved") { let a = await page(); a.stage.points = [10: 1]; a.stage.shifted = true; let said = await a.click(at: 10) ?? ""; expect(a.done.isEmpty && said.contains("moved since that picture"), said) }
    await test("a click that needs the real mouse says it has it, and only then") {
        for needs in [true, false] { let a = await page(); a.stage.needsMouse = needs; a.stage.boxes = [1: CGRect(x: 50, y: 50, width: 60, height: 20)]; try? await a.screen.use(a.stage); var showing: Showing?; a.stage.press = { _ in showing = a.guide.showing }; _ = await go(a, "click", ["item": 1]); expect(showing == (needs ? .holding : .here) && a.guide.showing == .here, "\(String(describing: showing)), then \(a.guide.showing)") }
    }
}

@MainActor func displays() async {
    print("Displays")
    // A laptop, a display to its left that starts higher, and one above. AppKit counts upwards from the laptop's bottom left.
    let laptop = (CGRect(x: 0, y: 0, width: 1470, height: 956), CGRect(x: 0, y: 70, width: 1470, height: 853)), left = (CGRect(x: -1920, y: 200, width: 1920, height: 1080), CGRect(x: -1920, y: 200, width: 1920, height: 1055)), above = (CGRect(x: 100, y: 956, width: 2560, height: 1440), CGRect(x: 100, y: 956, width: 2560, height: 1415))
    let all = Display.from([laptop, left, above].map { (frame: $0.0, visible: $0.1) }), before = Display.all; defer { Display.all = before }
    await test("places are right on displays to the left and above, whatever their pixels") {
        expect(all[0].area == CGRect(x: 0, y: 0, width: 1470, height: 956) && all[1].area == CGRect(x: -1920, y: -324, width: 1920, height: 1080) && all[2].area == CGRect(x: 100, y: -1440, width: 2560, height: 1440), "\(all.map(\.area))")
        expect(all[0].usable.minY == 33 && all[1].usable.minY == -299, "\(all.map(\.usable))"); for d in all { expect(Display.flip(d.area, 956) == d.frame, "\(d.frame)") }
        expect(Display.at(CGPoint(x: -10, y: 700), in: all) == all[1] && Display.at(CGPoint(x: 700, y: -5), in: all) == all[2] && Display.at(CGPoint(x: 1600, y: 900), in: all) == all[0] && Display.at(.zero, in: []) == nil, "which display")
    }
    await test("the pointer crosses to another display, and its layer goes along") {
        Display.all = { all }; let g = Guide(); g.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); g.carry(to: CGPoint(x: 700, y: 500)); g.drop(); _ = try await g.move(to: CGPoint(x: -900, y: 100)) { _ in }
        expect(g.pointer == CGPoint(x: -900, y: 100) && g.origin == all[1].area.origin && g.screen == all[1].area, "\(g.pointer), \(g.origin), \(g.screen)"); g.park()
    }
    await test("a display is unplugged in the middle of something: Fen and its pointer come back into view") {
        Display.all = { all }; let g = Guide(); g.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); _ = try await g.move(to: CGPoint(x: -900, y: 100)) { _ in }; Display.all = { [all[0]] }; g.recheck()
        expect(all[0].usable.contains(g.pointer) && all[0].usable.contains(g.dot) && g.origin == .zero && g.showing == .here, "\(g.pointer), \(g.dot), \(g.origin)"); g.park()
        g.recheck(); expect(all[0].usable.contains(g.dot), "\(g.dot)"); Display.all = { [] }; g.recheck()
    }
    await test("the pointer's speed changes how it moves, not where it ends") { for s in Guide.Speed.allCases { expect((0.05...1.5).contains(s.time(0)) && (0.05...1.5).contains(s.time(9000)), "\(s)") }; expect(Guide.Speed.normal.time(900) >= 0.3 && Guide.Speed.fast.time(900) < 0.2 && Guide.Speed.slow.time(900) > 1.5 * Guide.Speed.normal.time(900), "speeds") }

    print("Notes")
    Display.all = { [all[0]] }
    func guide(_ marks: [Mark]) async -> Guide { let g = Guide(); g.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); g.draw(marks) { (marks, true) }; for _ in 0..<300 where g.drawn.count < marks.count || g.pen != nil { try? await Task.sleep(for: .milliseconds(10)) }; return g }
    let a = Mark(id: 0, kind: .words, text: "First", box: CGRect(x: 200, y: 200, width: 60, height: 20)), b = Mark(id: 1, kind: .words, text: "Second", box: CGRect(x: 200, y: 400, width: 60, height: 20))
    await test("each note can be closed by itself, and stays closed while its window is followed") { let g = await guide([a, b]); g.close(0); try await Task.sleep(for: .milliseconds(600)); expect(g.marks.map(\.id) == [1], "\(g.marks.map(\.id))"); g.close(7); g.close(1); expect(g.marks.isEmpty, "still \(g.marks.count)") }
    await test("its X shows with the mouse on it, takes only its own clicks, and stays on the screen's side of the note") {
        let g = await guide([a]), at = Mark.layout([a], on: g.screen).words[0]!; var m = CGPoint(x: at.midX, y: at.midY); g.user = Hand(at: { m }, down: { false }, rested: { 60 }); g.touch(); expect(g.over == 0, "not shown"); m = CGPoint(x: 900, y: 800); g.touch(); expect(g.over == nil, "still shown"); expect(!Mark.cross(at).contains(CGPoint(x: at.midX, y: at.midY)), "the X covers the words"); g.wipe()
    }
    await test("Fen moves out from under a note") { let g = Guide(); g.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); let at = Mark.layout([a], on: all[0].area).words[0]!; g.carry(to: CGPoint(x: at.midX, y: at.midY)); g.drop(); try await Task.sleep(for: .milliseconds(700)); g.draw([a]) { ([a], true) }; for _ in 0..<300 where g.drawn.isEmpty || g.pen != nil { try? await Task.sleep(for: .milliseconds(10)) }; try await Task.sleep(for: .milliseconds(1200)); expect(!at.insetBy(dx: -28, dy: -28).contains(g.dot) && all[0].usable.contains(g.dot), "\(g.dot) under \(at)"); g.wipe() }
}

/// Words as the model writes them, through the same code that talks to the real programs and services.
@MainActor func streaming() async {
    let here = URL(filePath: #filePath).deletingLastPathComponent()
    func hands(_ p: Pretend, _ answer: @escaping () async -> String?) -> Hands { Hands(screen: p.screen, front: nil, hiddenApps: { [] }, guide: p.guide, step: { _ in }, approve: { _, _ in false }, question: { _, _ in await answer() }).pretend() }
    print("Words as they're written")
    await test("what's shown: no half numbers, nothing that goes beside an item") { for (s, w) in [("", nil), ("[", nil), ("[1", nil), ("[point 1", nil), ("[12] It's here", nil), ("Hello", "Hello"), ("[sic] is a word", "[sic] is a word"), ("  Hi", "Hi")] as [(String, String?)] { expect(Saying.shown(s) == w, "\(s): \(Saying.shown(s) ?? "nil")") } }
    await test("pieces make the same answer as in one go, with everything a service tucks in") {
        var p = Pieces(.chat); var news: [Pieces.News] = []
        for l in [": ping", "data: {\"choices\":[{\"delta\":{\"role\":\"assistant\",\"content\":\"Hi \"}}]}", "", "data: {\"choices\":[{\"delta\":{\"role\":\"assistant\",\"content\":\"there\",\"reasoning_details\":[{\"a\":1}]}}]}", "data: {\"choices\":[{\"delta\":{\"tool_calls\":[{\"index\":1,\"id\":\"b\",\"function\":{\"name\":\"two\",\"arguments\":\"{}\"}},{\"index\":0,\"id\":\"a\",\"function\":{\"name\":\"one\",\"arguments\":\"{\\\"x\\\":\"},\"sig\":\"S\"}]}}]}", "data: {\"choices\":[{\"delta\":{\"reasoning_details\":[{\"b\":2}],\"tool_calls\":[{\"index\":0,\"function\":{\"arguments\":\"1}\"}}]}}]}", "data: not json", "data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"tool_calls\"}]}", "data: [DONE]"] { if let n = try p.take(l) { news.append(n) } }
        let m = ((p.result?["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any]) ?? [:], c = m["tool_calls"] as? [[String: Any]] ?? []
        expect(news == [.words("Hi "), .words("there"), .tool, .tool] && m["role"] as? String == "assistant" && m["content"] as? String == "Hi there" && (m["reasoning_details"] as? [Any])?.count == 2, "\(news) \(m)")
        expect(c.map { $0["id"] as? String } == ["a", "b"] && (c.first?["function"] as? [String: Any])?["arguments"] as? String == "{\"x\":1}" && c.first?["sig"] as? String == "S", "\(c)")
    }
    await test("half an answer is never used, and an error halfway is one") {
        var p = Pieces(.chat); _ = try p.take("data: {\"choices\":[{\"delta\":{\"tool_calls\":[{\"index\":0,\"id\":\"a\",\"function\":{\"name\":\"click\",\"arguments\":\"{\\\"item\\\": 1\"}}]}}]}"); expect(p.result == nil, "used half a tool call"); var threw = false; do { _ = try p.take("data: {\"error\":{\"message\":\"overloaded\"}}") } catch { threw = true }; expect(threw, "the error was missed")
    }
    // A pretend service on this Mac.
    let server = Process(), out = Pipe(); server.executableURL = URL(filePath: "/usr/bin/env"); server.arguments = ["python3", here.appending(path: "fake-api.py").path]; server.standardOutput = out; server.standardError = FileHandle.nullDevice; try? server.run(); defer { server.terminate() }
    let port = await Task.detached { String(decoding: out.fileHandleForReading.availableData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }.value
    func api(_ model: String, _ provider: Provider = .ollama, run: Run = Run(), answer: @escaping () async -> String? = { "blue" }) async -> (said: String, shown: [String?], at: [Double]) {
        var shown: [String?] = [], at: [Double] = []; let p = Pretend(), t = Date.now, words = Saying { shown.append($0); at.append(Date.now.timeIntervalSince(t)) }
        let a = Agent(provider: provider, model: model, name: "Fen", memory: Memory(), onStep: { _ in }, approve: { _, _ in false }, hands: hands(p, answer), words: words, base: "http://127.0.0.1:\(port)", key: "none")
        do { return (try await Run.$now.withValue(run) { try await a.run("hello") }, shown, at) } catch { return ("ERROR " + ((error as? Claude.Failure)?.message ?? "\(type(of: error))"), shown, at) }
    }
    await test("an API service: the words come one by one, before the answer is done") { let r = await api("words"); expect(r.said == "One two three" && r.shown == ["One", "One two", "One two three"], "\(r)") }
    await test("what it says before using a tool is dropped, the tool runs once, and hidden extras go back") { let r = await api("tool"); expect(r.said == "Kept it" && r.shown == ["Let me ask.", nil, "Kept", "Kept it"], "\(r)") }
    await test("OpenAI's own way of streaming") { let r = await api("any", .openai); expect(r.said == "Hello there" && r.shown == ["Hello", "Hello there"], "\(r)") }
    await test("a service that answers in one go still works, and so does Gemini, which is asked to") { let r = await api("plain"), g = await api("words", .gemini); expect(r.said == "all at once" && r.shown.isEmpty && g.said == "all at once" && g.shown.isEmpty, "\(r), \(g)") }
    await test("an account that may not stream gets the answer in one go") { let r = await api("nostream"); expect(r.said == "all at once" && r.shown.isEmpty, "\(r)") }
    await test("cut off, or refused: a plain message, not half an answer") { let r = await api("cut"), q = await api("refuse"); expect(r.said.contains("broke off") && q.said.contains("reached a limit"), "\(r.said), \(q.said)") }
    await test("stopped in the middle of the words: it ends soon, and says nothing more") { let run = Run(), t = Date.now; Task { try? await Task.sleep(for: .milliseconds(400)); run.end() }; let r = await api("slow", run: run); expect(r.said.hasPrefix("ERROR") && Date.now.timeIntervalSince(t) < 1.6, "\(r) after \(Date.now.timeIntervalSince(t))") }

    await test("Claude Code: words in pieces, thinking aloud dropped, and the tool's answer gets there") {
        let box = FileManager.default.temporaryDirectory.appending(path: "fen-claude-\(UUID().uuidString)"), fake = box.appending(path: "claude"); defer { try? FileManager.default.removeItem(at: box); Claude.testPath = nil }
        try FileManager.default.createDirectory(at: box, withIntermediateDirectories: true); try FileManager.default.copyItem(at: here.appending(path: "fake-claude.py"), to: fake); Claude.testPath = fake.path
        for streams in [false, true] {
            if streams { await Claude.ask(fake.path); expect(Claude.streams, "its help wasn't understood") }
            var shown: [String?] = []; let p = Pretend(), c = Claude(name: "Fen", model: "none", session: nil, onSession: { _ in }, onStep: { _ in }, approve: { _, _ in false }, hands: hands(p) { "the blue one" }, words: Saying { shown.append($0) })
            let said = try await Run.$now.withValue(Run()) { try await c.run("hello") }
            expect(said == "You said: The user answered: “the blue one”", said); expect(streams ? shown.first == "Let me" && shown.contains(nil) && shown.last == said : shown.isEmpty, "\(shown)")
        }
    }
    await test("ChatGPT's program: the same, without its muttering") {
        let box = FileManager.default.temporaryDirectory.appending(path: "fen-codex-\(UUID().uuidString)"), fake = box.appending(path: "codex"); defer { try? FileManager.default.removeItem(at: box); ChatGPT.testPath = nil }
        try FileManager.default.createDirectory(at: box, withIntermediateDirectories: true); try FileManager.default.copyItem(at: here.appending(path: "fake-codex.py"), to: fake); ChatGPT.testPath = fake.path
        let g = ChatGPT(), p = Pretend(); var shown: [String?] = []; let first = Run(); let one = Task { try? await Run.$now.withValue(first) { try await g.run("a", with: Agent(provider: .chatgpt, model: "none", name: "Fen", memory: Memory(), onStep: { _ in }, approve: { _, _ in false }, hands: hands(p) { first.end(); return nil })) } }; _ = await one.value
        let said = try await Run.$now.withValue(Run()) { try await g.run("b", with: Agent(provider: .chatgpt, model: "none", name: "Fen", memory: Memory(), onStep: { _ in }, approve: { _, _ in false }, hands: hands(p) { nil }, words: Saying { shown.append($0) })) }; g.stop()
        expect(said == "answer from turn2" && shown.last == said && shown.count > 2 && !shown.contains { $0?.contains("MUTTER") == true || $0?.contains("LATE") == true }, "\(said), \(shown)")
    }
    func wait(_ ok: () -> Bool) async { for _ in 0..<400 where !ok() { try? await Task.sleep(for: .milliseconds(5)) } }
    await test("Fen shows them while it works, and a correction takes them away for good") {
        let me = Assistant(), m = Mail(["Mia Chen · Photos · 9 Nov"]), gate = Hold(); var goes = 0, old: Saying?; me.letGo = 0.02; me.guide.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); m.app.stage.lines = { m.app.lines }
        try await me.rig(m.app.stage) { _, _ in goes += 1; if goes == 1 { old = me.live; me.live?.add("The first ans"); await gate.wait(); return "The first answer." }; me.live?.add("Now "); me.live?.add("this"); return "Now this." }
        me.typed("Tell me"); await wait { me.writing != nil }; expect(me.writing == "The first ans" && me.busy, me.writing ?? "nothing"); let card = me.card
        me.typed("no, the other thing"); old?.add("wer, LATE"); expect(me.writing == nil, me.writing ?? ""); await wait { !me.busy }; old?.add(" MORE"); gate.go(); try await Task.sleep(for: .milliseconds(60)); expect(me.caption == "Now this." && me.writing == nil && me.card == card, "\(me.caption), \(me.writing ?? "-"), card \(card) then \(me.card)")
    }
    await test("the card shows the words so far, and stays the same card when they're all there") {
        let me = Assistant(), m = Mail(["Mia"]), gate = Hold(); me.guide.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); m.app.stage.lines = { m.app.lines }; try await me.rig(m.app.stage) { _, _ in me.live?.add("You have three unread"); await gate.wait(); return "You have three unread emails." }
        me.typed("Any mail?"); await wait { me.writing != nil }; let card = me.card, r = picture(Bubble(me: me), Guide.bubbleSize, after: 0.6); expect(!r.drawn.isNull && r.drawn.width > 120, "\(r.drawn)"); gate.go(); await wait { !me.busy }; expect(me.card == card && me.caption == "You have three unread emails.", "card \(card) then \(me.card)")
    }
}

@MainActor func speech() async {
    print("Was that for Fen?")
    let yes = ["Open my Downloads", "Okay, now close this window", "Fen, what do you think", "What's on my screen", "Can you find the invoice from Acme", "Please reply to Dana", "How much is still unpaid", "Read me the last message", "Play the next song", "Scroll down a bit", "I need the report from last week", "Is there anything from Mia", "Let's archive this one", "make the text bigger please", "Hey, turn on dark mode", "Remind me what this is", "Summarize this page", "Where is the save button", "Translate this to French", "phen can we go"]
    let no = ["and then the weather turned cold", "I told her to open the door", "Yeah no that's fine with me", "He said close the window yesterday", "It was a beautiful morning in Paris", "The president spoke for an hour", "Dinner's at eight tonight", "Oh my god that's hilarious", "They want to send it back", "Breaking news from the capital", "I think we should leave early", "Lovely to see you all again", "Three points ahead with two minutes left", "Mum called about Sunday", "This video is sponsored by", "Right, see you tomorrow then", "She will play the piano", "That's what I'm talking about", "Subscribe for more like this", "Good evening and welcome"]
    let hit = yes.filter { Directed.judge($0, name: "Fen", since: 100, byName: false) == .yes }, wrong = no.filter { Directed.judge($0, name: "Fen", since: 100, byName: false) == .yes }
    await test("made-up phrases: at least 9 in 10 meant for it get through, at most 1 in 10 of the rest") { expect(hit.count >= 18 && wrong.count <= 2, "missed \(yes.filter { !hit.contains($0) }), let through \(wrong)") }
    print("        \(hit.count) of \(yes.count) meant for it, \(wrong.count) of \(no.count) not: \(wrong)")
    await test("right after an answer people just go on. By name only is stricter. Another language isn't judged") {
        expect(Directed.judge("the second one then", name: "Fen", since: 5, byName: false) == .yes && Directed.judge("Open Mail", name: "Fen", since: 5, byName: true) == .unsure && Directed.judge("Open Mail Fen", name: "Fen", since: 90, byName: true) == .yes, "rules"); expect(Directed.judge("ouvre mes téléchargements", name: "Fen", since: 90, english: false, byName: false) == .yes, "French")
    }
    func desk() async throws -> (Assistant, () -> [String]) { let me = Assistant(), m = Mail(["Mia"]); var heard: [String] = []; me.guide.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); m.app.stage.lines = { m.app.lines }; try await me.rig(m.app.stage) { t, _ in heard.append(t); return "Okay, done." }; me.pose(.listening, listening: true); return (me, { heard }) }
    func idle(_ me: Assistant) async { for _ in 0..<300 where me.busy { try? await Task.sleep(for: .milliseconds(5)) } }
    await test("with the microphone always on, talk in the room goes nowhere until a click says it was meant") {
        let (me, heard) = try await desk(); me.said("It was a beautiful morning in Paris"); try await Task.sleep(for: .milliseconds(50)); expect(heard().isEmpty && me.doubt != nil && !me.busy, "\(heard())"); me.meant(); await idle(me); expect(heard() == ["It was a beautiful morning in Paris"] && me.doubt == nil, "\(heard())"); me.end()
    }
    await test("a request, a stop and an answer to a question still get through") {
        let (me, heard) = try await desk(); me.said("Open the last message"); await idle(me); expect(heard().count == 1, "\(heard())")
        let q = Task { await me.pose(asking: "Which one?", ["A", "B"]) }; try await Task.sleep(for: .milliseconds(30)); me.said("the blue one over there"); let a = await q.value; expect(a == "the blue one over there", a ?? "nothing"); me.pose(.listening, listening: true); me.said("stop"); expect(!me.listening, "still listening")
    }
    await test("a TV can't keep it going: one short follow-up counts, then it wants to be spoken to") {
        let (me, heard) = try await desk(); me.said("Open the last message"); await idle(me); me.pose(.listening, listening: true)
        me.said("The weather turned cold and nobody in the village went out"); expect(me.doubt != nil && heard().count == 1, "long: \(heard())"); me.said("the other one"); await idle(me); expect(heard().count == 2, "the follow-up: \(heard())"); me.pose(.listening, listening: true)
        for t in ["Dinner's at eight", "Lovely to see you", "Three points ahead"] { me.said(t); await idle(me) }; expect(heard().count == 2, "\(heard())"); me.said("Fen, close it"); await idle(me); expect(heard().count == 3, "\(heard())"); me.end()
    }
    await test("in an ordinary Talk session nothing is held back") { let (me, heard) = try await desk(); me.pose(.listening); me.said("It was a beautiful morning in Paris"); await idle(me); expect(heard().count == 1, "\(heard())") }

    print("Speaking")
    UserDefaults.standard.setVolatileDomain(["speaks": true], forName: UserDefaults.argumentDomain); defer { UserDefaults.standard.setVolatileDomain([:], forName: UserDefaults.argumentDomain) }
    await test("the answer is said once, and stops for typing, stop, a new request and a locked screen") {
        for (what, how) in [("typing", { (m: Assistant) in m.typed("Star it") }), ("ending", { m in m.end() }), ("the screen", { m in m.away() }), ("closing the card", { m in m.dismissReply() })] {
            let (me, _) = try await desk(); var said: [String] = [], cut = 0; me.mouth.out = { said.append($0) }; me.mouth.quiet = { cut += 1 }; me.typed("Hello"); await idle(me); for _ in 0..<100 where said.isEmpty { try? await Task.sleep(for: .milliseconds(5)) }; expect(said == ["Okay, done."] && me.mouth.isSpeaking, "\(said)"); how(me); expect(cut == 1, "\(what): cut \(cut) times"); me.end()
        }
    }
    await test("it doesn't answer its own voice, but anyone else can cut in") {
        let (me, heard) = try await desk(); var cut = 0, now = Date.now; me.mouth.out = { _ in }; me.mouth.quiet = { cut += 1 }; me.mouth.clock = { now }; me.mouth.say("You have three unread emails from Dana")
        me.said("you have three unread emails"); expect(heard().isEmpty && cut == 0, "it heard itself: \(heard())"); expect(me.mouth.isEcho("three on red emails from Dana"), "misheard itself"); for t in ["stop", "wait hold on", "open the first one", "no the other", "archive three unread emails from Dana", "reply to Dana"] { expect(!me.mouth.isEcho(t), t) }
        me.said("open the first one"); expect(cut == 1, "kept talking"); await idle(me); expect(heard() == ["open the first one"], "\(heard())"); me.mouth.say("Three emails"); me.mouth.done(); expect(me.mouth.isEcho("three emails"), "the echo's tail"); now += 3; expect(!me.mouth.isEcho("three emails"), "still an echo later"); me.end()
    }
    await test("off means silent") { UserDefaults.standard.setVolatileDomain(["speaks": false], forName: UserDefaults.argumentDomain); let m = Mouth(); var n = 0; m.out = { _ in n += 1 }; m.say("Hello"); expect(n == 0 && !m.isSpeaking, "\(n)") }
}
