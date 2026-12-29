import AppKit

/// Holds a pretend model or tool back until the test says go, so nothing here depends on luck.
@MainActor private final class Gate {
    private var open = false, waiting: [CheckedContinuation<Void, Never>] = []
    func go() { open = true; waiting.forEach { $0.resume() }; waiting = [] }
    func wait() async { if !open { await withCheckedContinuation { waiting.append($0) } } }
}
/// Fen itself, with a pretend mail app and a pretend model. `plays` is one script for each go, in order.
@MainActor private final class Desk {
    static weak var now: Desk?
    let clock = Clock()
    typealias Play = (String, Hands) async throws -> String
    let me = Assistant(), mail: Mail
    var plays: [Play] = [], heard: [String] = [], inputs: [Input] = [], events: [String] = []
    init(_ rows: [String]) { mail = Mail(rows) }
    func ready(_ p: Play...) async throws {
        plays = p; Desk.now = self
        mail.app.stage.lines = { [unowned self] in mail.app.lines }
        mail.app.stage.input = { [unowned self] in inputs.append($0) }
        me.guide.user = Hand(at: { .zero }, down: { false }, rested: { 60 })
        try await me.rig(mail.app.stage) { [unowned self] text, hands in
            _ = hands.pretend(clock); await me.look(); heard.append(text); let n = heard.count; events.append("go \(n)")
            defer { events.append("over \(n)") }
            return n <= plays.count ? try await plays[n - 1](text, hands) : "done"
        }
    }
    var did: [String] { mail.app.done }
    func number(_ l: String) -> Int { mail.app.number(l) }
    /// Waits for something that's on its way. Two seconds is far more than it ever takes.
    func until(_ what: String, _ ok: () -> Bool) async { let end = Date.now + 2; while !ok() { if Date.now > end { return Kit.expect(false, "never: \(what)") }; try? await Task.sleep(for: .milliseconds(5)) } }
    func settled() async { await until("finished") { !me.busy }; try? await Task.sleep(for: .milliseconds(40)) }
    var ups: Int { inputs.count { if case .up = $0 { true } else { false } } }
    var downs: Int { inputs.count { if case .down = $0 { true } else { false } } }
}

@MainActor func corrections() async {
    let test = Kit.test, expect: (Bool, @autoclosure () -> String) -> Void = { Kit.expect($0, $1()) }
    let older = "Dana Holt · Contract draft · 3 Nov", newer = "Dana Holt · Contract draft · 20 Nov", rows = ["Mia Chen · Photos · 9 Nov", "Leo Park · Rent · 2 Nov"]
    /// As a model does it: look, then click.
    func click(_ h: Hands, _ n: Int) async throws { await Desk.now?.me.look(); try await h.act("click", ["item": n], in: .current) }

    print("Changing your mind while Fen works")
    await test("a reply that comes late, after a correction, does nothing and says nothing") {
        let d = Desk(rows), slow = Gate(); d.me.letGo = 0.05 // this model doesn't stop when it's told to
        try await d.ready({ _, h in try await click(h, 1); await slow.wait(); try? await click(h, 102); return "OLD ANSWER" }, { _, h in try await click(h, 101); return "Starred it." })
        d.me.typed("Archive the photos from Mia"); await d.until("opened") { d.mail.open == 0 }
        d.me.typed("no, star it instead"); await d.settled()
        slow.go(); await d.until("the first go is over") { d.events.contains("over 1") }; try? await Task.sleep(for: .milliseconds(60))
        expect(d.did == ["star \(rows[0])"], "did \(d.did)"); expect(d.me.caption == "Starred it.", "says \(d.me.caption)"); expect(d.heard.count == 2, "\(d.heard.count) goes")
    }
    await test("a tool call that arrives for the old go is refused, wherever it comes from") {
        let d = Desk(rows); var old: Hands?
        try await d.ready({ _, h in old = h; try await click(h, 1); try await Task.sleep(for: .seconds(5)); return "" }, { _, _ in "Okay." })
        d.me.typed("Archive the photos"); await d.until("opened") { d.mail.open == 0 }
        d.me.typed("actually leave it"); await d.settled()
        let said = await Task.detached { await old!.call("click", ["item": 102])["isError"] as? Bool }.value
        await Task.detached { try? await old!.act("click", ["item": 102], in: .current) }.value
        expect(said == true && d.did.isEmpty, "said \(String(describing: said)), did \(d.did)")
    }
    await test("the rest of several steps is dropped, and the new go hears what was done and what was said, once") {
        let d = Desk(rows); d.mail.open = 0; let press = d.mail.app.stage.press
        d.mail.app.stage.press = { n in press(n); if n == 101 { d.me.typed("no, don't archive it") } }
        try await d.ready({ _, h in _ = try await h.steps([["do": "click", "item": 101], ["do": "click", "item": 102], ["do": "click", "item": 104]], in: .current, wait: nil); return "" }, { _, _ in "Left it there." })
        d.me.typed("Star and archive the photos, then reply"); await d.settled()
        expect(d.did == ["star \(rows[0])"], "did \(d.did)"); expect(d.events == ["go 1", "over 1", "go 2", "over 2"], "\(d.events)")
        let m = d.heard.last ?? ""
        expect(m.contains("first asked: “Star and archive the photos, then reply”") && m.components(separatedBy: "no, don't archive it").count == 2 && m.contains("Done: clicked “Star”") && !m.contains("clicked “Archive”") && m.contains("Look again"), m)
    }
    await test("something already done stays done, and the new go is told") {
        let d = Desk(rows); d.mail.open = 0; let press = d.mail.app.stage.press
        d.mail.app.stage.press = { n in press(n); if n == 102 { d.me.typed("wait, not that") } }
        try await d.ready({ _, h in try await click(h, 102); return "Archived." }, { _, _ in "It was already archived." })
        d.me.typed("Archive the photos"); await d.settled()
        expect(d.did == ["archive \(rows[0])"] && d.heard.last?.contains("Done: clicked “Archive”") == true, "did \(d.did)")
    }
    await test("stop: nothing more happens, and no new go starts") {
        let d = Desk(rows); d.mail.open = 0; let press = d.mail.app.stage.press
        d.mail.app.stage.press = { n in press(n); d.me.typed("stop") }
        try await d.ready({ _, h in _ = try? await h.steps([["do": "click", "item": 101], ["do": "click", "item": 102]], in: .current, wait: nil); try? await click(h, 102); return "OLD" })
        d.me.typed("Star and archive the photos"); await d.until("over") { d.events.contains("over 1") }; await d.settled()
        expect(d.did == ["star \(rows[0])"] && d.heard.count == 1 && d.me.caption == "Stopped" && d.me.guide.showing == .away, "did \(d.did), \(d.heard.count) goes, says \(d.me.caption), \(d.me.guide.showing)")
    }
    for said in ["stop", "no, star it instead"] {
        await test("“\(said)” at the very last moment, with everything decided and nothing pressed yet") {
            let d = Desk(rows); d.mail.open = 0; var once = true
            d.mail.app.stage.beforeClick = { if once { once = false; d.me.typed(said) } }
            try await d.ready({ _, h in try? await click(h, 102); return "OLD" }, { _, h in try await click(h, 101); return "Starred." })
            d.me.typed("Archive the photos"); await d.until("over") { d.events.contains("over 1") }; await d.settled()
            expect(d.did == (said == "stop" ? [] : ["star \(rows[0])"]), "did \(d.did)")
        }
    }
    await test("three corrections in a row: only the last go acts, and it hears all three in order") {
        let d = Desk(rows); d.mail.open = 0; let hold = Gate()
        let stale: Desk.Play = { _, h in await hold.wait(); try? await click(h, 103); return "OLD" }
        d.me.letGo = 0.02
        try await d.ready(stale, stale, stale, { _, h in try await click(h, 101); return "Starred." })
        d.me.typed("Delete the photos"); await d.until("1") { d.heard.count == 1 }
        d.me.typed("no, archive them"); await d.until("2") { d.heard.count == 2 }
        d.me.typed("actually reply"); await d.until("3") { d.heard.count == 3 }
        d.me.typed("no, just star them"); await d.settled(); hold.go(); await d.until("all over") { d.events.count { $0.hasPrefix("over") } == 4 }
        let m = d.heard.last ?? "", at = ["no, archive them", "actually reply", "no, just star them"].map { m.range(of: $0)?.lowerBound }
        expect(d.did == ["star \(rows[0])"] && d.mail.app.confirmed.isEmpty && d.me.pending == nil, "did \(d.did)"); expect(d.heard.count == 4 && at.allSatisfy { $0 != nil } && at[0]! < at[1]! && at[1]! < at[2]!, m)
    }
    await test("corrections faster than a go can start still end in one") {
        let d = Desk(rows); d.mail.open = 0
        try await d.ready({ _, h in try await click(h, 101); return "a" }, { _, h in try await click(h, 101); return "b" })
        d.me.typed("Archive"); d.me.typed("no, delete"); d.me.typed("no, star it"); await d.settled()
        expect(d.did == ["star \(rows[0])"] && d.heard.count == 1 && d.heard[0].contains("no, delete") && d.heard[0].contains("no, star it"), "did \(d.did), heard \(d.heard)")
    }

    print("While Fen is asking")
    await test("an answer to a question is an answer, not a correction") {
        let d = Desk(rows); var got: String?
        try await d.ready({ _, h in got = ((await h.call("ask_user", ["question": "Which room?"])["content"] as? [[String: Any]])?.first?["text"] as? String); return "Booked." })
        d.me.typed("Book a room"); await d.until("asked") { d.me.phase == .question }
        d.me.typed("not the small one, the blue one"); await d.settled()
        expect(got?.contains("the blue one") == true && d.heard.count == 1 && d.me.caption == "Booked.", "\(got ?? "-"), \(d.heard.count) goes")
    }
    await test("stop during a question: it closes, and a late answer goes nowhere") {
        let d = Desk([older, newer]); var late: ((String?) -> Void)?
        try await d.ready({ _, h in try await click(h, 2); try? await click(h, 102); try? await click(h, 102); return "OLD" })
        d.me.typed("Archive Dana Holt's contract draft"); await d.until("asked") { d.me.phase == .question }
        late = d.me.asked?.answer; d.me.typed("stop"); late?(newer); await d.until("over") { d.events.contains("over 1") }; await d.settled()
        expect(d.did.isEmpty && d.me.asked == nil && d.heard.count == 1 && d.me.caption == "Stopped", "did \(d.did), says \(d.me.caption)")
    }
    await test("a correction during a question ends it too") {
        let d = Desk([older, newer])
        try await d.ready({ _, h in try await click(h, 2); try? await click(h, 102); return "OLD" }, { _, h in try await click(h, 101); return "Starred." })
        d.me.typed("Archive Dana Holt's contract draft"); await d.until("asked") { d.me.phase == .question }
        let late = d.me.asked?.answer
        d.me.correct("just star it"); late?(newer); await d.settled()
        expect(d.did == ["star \(newer)"] && d.me.asked == nil, "did \(d.did)")
    }
    await test("an OK asked for before a correction can't be given afterwards, and has to be asked for again") {
        let d = Desk(rows); d.mail.open = 0
        try await d.ready({ _, h in try? await click(h, 103); return "OLD" }, { _, h in try await click(h, 103); return "Deleted." })
        d.me.typed("Delete the photos"); await d.until("asked for an OK") { d.me.phase == .ask }
        let stale = d.me.pending
        d.me.typed("the photos one, yes, but reply first"); await d.until("asked again") { d.me.phase == .ask && d.heard.count == 2 }
        stale?.answer(true); try? await Task.sleep(for: .milliseconds(60))
        expect(d.did.isEmpty && d.me.pending != nil, "the old OK worked: did \(d.did)")
        d.me.pending?.answer(true); await d.settled()
        expect(d.did == ["delete \(rows[0])"], "did \(d.did)")
    }
    await test("typing “yes” doesn't give an OK. Only the button does") {
        let d = Desk(rows); d.mail.open = 0
        try await d.ready({ _, h in try? await click(h, 103); return "Fine." })
        d.me.typed("Delete the photos"); await d.until("asked for an OK") { d.me.phase == .ask }
        d.me.typed("yes"); expect(d.did.isEmpty && d.me.pending?.spoken == true && d.heard.count == 1, "did \(d.did)")
        d.me.typed("no"); await d.settled(); expect(d.did.isEmpty && d.heard.count == 1, "did \(d.did), \(d.heard.count) goes")
    }

    print("What Fen is holding")
    let from = CGPoint(x: 100, y: 100), to = CGPoint(x: 500, y: 100)
    await test("a drag that's called off goes back to where it began, and lets go there") {
        let d = Desk(rows); var stoppedAt = 0
        try await d.ready({ _, h in try await h.act("drag", ["x": 100, "y": 100, "to_x": 500, "to_y": 100, "what": "volume"], in: .current); return "OLD" }, { _, _ in d.events.append("ups \(d.ups)"); return "Okay." })
        let note = d.mail.app.stage.input
        d.mail.app.stage.input = { i in note(i); if case .drag = i, d.inputs.count == 7 { stoppedAt = d.inputs.count; d.me.typed("actually leave the volume") } }
        d.me.typed("Turn it up"); await d.settled()
        let after = d.inputs.dropFirst(stoppedAt).filter { if case .back = $0 { false } else { true } }
        expect(d.downs == 1 && d.ups == 1 && Array(after) == [.drag(from), .up(from)], "after: \(after)")
        expect(d.events.contains("ups 1"), "the new go began with the button still down: \(d.events)"); expect(d.heard.last?.contains("Nothing was finished") == true, d.heard.last ?? "")
        expect(d.me.guide.showing == .away, "\(d.me.guide.showing)")
    }
    await test("a drag that's left alone lets go where it should") {
        let d = Desk(rows)
        try await d.ready({ _, h in try await h.act("drag", ["x": 100, "y": 100, "to_x": 500, "to_y": 100, "what": "volume"], in: .current); return "Louder." })
        d.me.typed("Turn it up"); await d.settled()
        expect(d.downs == 1 && d.inputs.last { if case .up = $0 { true } else { false } } == .up(to), "\(d.inputs.suffix(3))")
    }
    await test("a key that's down comes up, and the next one is never pressed") {
        let d = Desk(rows); d.mail.open = 0
        try await d.ready({ _, h in _ = try? await h.steps([["do": "press", "keys": "cmd+b"], ["do": "press", "keys": "cmd+i"]], in: .current, wait: nil); return "OLD" })
        let note = d.mail.app.stage.input
        d.mail.app.stage.input = { i in note(i); if case .key(_, true, _) = i { d.me.typed("stop") } }
        d.me.typed("Make it bold and italic"); await d.until("over") { d.events.contains("over 1") }; await d.settled()
        let downs = d.inputs.compactMap { i -> Bool? in if case .key(_, let down, _) = i { down } else { nil } }
        expect(downs == [true, false], "\(d.inputs)")
    }

    print("Wait, next, and out loud")
    await test("“wait” holds still and asks, and what comes next is the correction") {
        let d = Desk(rows); let slow = Gate(); d.me.letGo = 0.02
        try await d.ready({ _, h in await slow.wait(); try? await click(h, 1); return "OLD" }, { _, _ in "Okay." })
        d.me.typed("Archive the photos"); await d.until("1") { d.heard.count == 1 }
        d.me.typed("wait"); expect(!d.me.busy && d.me.caption.contains("What should I do instead?"), "says \(d.me.caption)")
        slow.go(); d.me.typed("Leo's rent instead"); await d.settled()
        expect(d.did.isEmpty && d.mail.open == nil && d.heard.count == 2 && d.heard[1].contains("first asked: “Archive the photos”") && d.heard[1].contains("Leo's rent instead"), d.heard.last ?? "")
        d.me.typed("What's the time?"); await d.settled(); expect(d.heard.last == "What's the time?", "the old request came back: \(d.heard.last ?? "")")
    }
    await test("“then …” waits its turn, and goes in by itself, once") {
        let d = Desk(rows); let slow = Gate()
        try await d.ready({ _, _ in await slow.wait(); return "First." }, { _, _ in "Second." })
        d.me.typed("Star the photos"); await d.until("1") { d.heard.count == 1 }
        d.me.typed("then archive the rent"); expect(d.heard.count == 1, "started early"); slow.go()
        await d.until("2") { d.heard.count == 2 }; await d.settled()
        expect(d.heard == ["Star the photos", "then archive the rent"], "\(d.heard)")
    }
    await test("out loud, only words that plainly correct it do. Others wait, as before") {
        let d = Desk(rows); let slow = Gate(); d.me.letGo = 0.02
        try await d.ready({ _, _ in await slow.wait(); return "OLD" }, { _, _ in "Okay." })
        d.me.said("Star the photos"); await d.until("1") { d.heard.count == 1 }
        d.me.said("and now the weather for tomorrow"); try? await Task.sleep(for: .milliseconds(40)); expect(d.heard.count == 1, "a stray voice changed course")
        d.me.said("no, the other one"); await d.until("2") { d.heard.count >= 2 }; slow.go(); await d.until("3") { d.heard.count == 3 }; await d.settled()
        expect(d.heard[1].contains("no, the other one") && !d.heard[1].contains("weather") && d.heard[2] == "and now the weather for tomorrow", "\(d.heard)")
    }
    await test("an ordinary request goes in just as it was typed") {
        let d = Desk(rows); try await d.ready({ _, _ in "Hi." }, { _, _ in "Hi." })
        d.me.typed("no milk on the list?"); await d.settled(); d.me.typed("Star the photos"); await d.settled()
        expect(d.heard == ["no milk on the list?", "Star the photos"], "\(d.heard)")
    }
    await test("telling them apart") {
        for t in ["no, the other one", "Not that one", "wait, I meant Leo", "actually star it", "don’t archive it", "star it instead", "I meant the 3 November one"] { expect(Course.corrects(t), t) }
        for t in ["and the weather", "north of here", "nobody knows", "star the photos", "no"] { expect(!Course.corrects(t), t) }
        for t in ["then archive it", "after that, reply", "also star it"] { expect(Course.adds(t), t) }
        for (t, l) in [("no, the other one", "the other one"), ("Wait, I meant Finance", "Finance"), ("no, no, not that one", "not that one"), ("no", "no"), ("Nora's draft", "Nora's draft")] { expect(Course.lead(t) == l, "\(t): \(Course.lead(t))") }
    }

    print("A correction and which one is meant")
    for (said, asks, does) in [("no, the 3 November one", 0, [String]()), ("no, the other one", 1, []), ("not that one", 1, []), ("no, the 20 November one", 0, ["archive \(newer)"]), ("quickly please", 1, [])] {
        await test("“\(said)”, and the new go still opens the 20 November one") {
            let d = Desk([older, newer]); let slow = Gate(); d.me.letGo = 0.02
            try await d.ready({ _, _ in await slow.wait(); return "OLD" }, { _, h in try await click(h, 2); try? await click(h, 102); return "Okay." })
            d.me.typed("Archive Dana Holt's contract draft"); await d.until("1") { d.heard.count == 1 }
            d.me.typed(said); var questions = 0
            await d.until("over") { if let q = d.me.asked { questions += 1; q.answer("none of them") }; return d.events.contains("over 2") }; slow.go(); await d.settled()
            expect(d.did == does && min(questions, 1) == asks, "asked \(questions), did \(d.did)")
        }
    }
    await test("said in two sentences, and the wrong one is opened: it asks") {
        let m = Mail([older, newer])
        await m.app.start("Dana Holt sent a draft on 3 November. Archive it."); await m.app.click(2); await m.app.click("Archive")
        expect(m.app.asked.count == 1 && m.app.done.isEmpty, "asked \(m.app.asked.count), did \(m.app.done)")
    }

    print("Files, and ChatGPT's own program")
    await test("a file isn't written once the go has ended, even with an OK") {
        let file = FileManager.default.temporaryDirectory.appending(path: "fen-test-\(UUID().uuidString).command"), run = Run(), p = Pretend()
        let agent = Agent(provider: .openai, model: "none", name: "Fen", memory: Memory(), onStep: { _ in }, approve: { _, _ in run.end(); return true }, hands: p.hands)
        try "old".write(to: file, atomically: true, encoding: .utf8); defer { try? FileManager.default.removeItem(at: file) } // replacing one needs an OK
        let said = await Run.$now.withValue(run) { await agent.use("write_file", ["path": file.path, "content": "x"]) }
        expect(said.text == "Stopped." && (try? String(contentsOf: file, encoding: .utf8)) == "old", said.text)
    }
    await test("the stopped turn is over before the next begins, and its late words are ignored") {
        let box = FileManager.default.temporaryDirectory.appending(path: "fen-codex-\(UUID().uuidString)"), fake = box.appending(path: "codex"), p = Pretend(); defer { try? FileManager.default.removeItem(at: box); ChatGPT.testPath = nil }
        try FileManager.default.createDirectory(at: box, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "fake-codex.py"), to: fake)
        ChatGPT.testPath = fake.path; let gpt = ChatGPT(); var asked = false, first = Run(), old: CheckedContinuation<String?, Never>?
        @MainActor func agent() -> Agent { Agent(provider: .chatgpt, model: "none", name: "Fen", memory: Memory(), onStep: { _ in }, approve: { _, _ in false },
                                      hands: Hands(screen: p.screen, front: nil, hiddenApps: { [] }, guide: p.guide, step: { _ in }, approve: { _, _ in false }, question: { _, _ in asked = true; return await withCheckedContinuation { old = $0 } })) }
        first = Run(); let one = Task { await Run.$now.withValue(first) { try? await gpt.run("one", with: agent()) } }
        for _ in 0..<400 where !asked { try? await Task.sleep(for: .milliseconds(10)) }
        expect(asked, "the first turn never asked"); first.end(); one.cancel(); old?.resume(returning: "yes")
        let two = try await Run.$now.withValue(Run()) { try await gpt.run("two", with: agent()) }
        let r = await one.value, log = (try? String(contentsOf: box.appending(path: "log"), encoding: .utf8)) ?? ""; gpt.stop()
        expect(r == nil && two == "answer from turn2", "first \(r ?? "nothing"), second \(two)"); expect(log == "start turn1\ninterrupted turn1\nstart turn2\n", log)
    }
}
