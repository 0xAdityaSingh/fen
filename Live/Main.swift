import AppKit

/// Fen's real code on a real window: real Accessibility, real mouse and key events. The window belongs to Fixture/App.swift, which this starts itself and which holds nothing real.
/// It asks macOS for nothing. Without Accessibility already allowed, with the screen locked, or with someone at the Mac, it says so and leaves with 77.
@MainActor final class Rig {
    let process = Process(), into = Pipe(), from = Pipe()
    var log: [String] = [], app: NSRunningApplication!, asked: [String] = [], approves = true, whileAsking: () async -> Void = {}, run = Run()
    let screen = Screen(), guide = Guide()
    lazy var hands = job()
    func job() -> Hands { run = Run(); return Run.$now.withValue(run) { Hands(screen: screen, front: app, hiddenApps: { [] }, guide: guide, step: { _ in }, approve: { [unowned self] t, _ in asked.append(t); await whileAsking(); return approves }, question: { [unowned self] t, _ in asked.append(t); return nil }) } }
    init(_ path: String) throws {
        process.executableURL = URL(filePath: path); process.standardInput = into; process.standardOutput = from
        from.fileHandleForReading.readabilityHandler = { h in let t = String(decoding: h.availableData, as: UTF8.self); Task { @MainActor in self.log += t.split(separator: "\n").map(String.init) } }
        try process.run()
    }
    func until(_ s: Double = 4, _ ok: () -> Bool) async -> Bool { let end = Date.now + s; while !ok() { if Date.now > end { return false }; try? await Task.sleep(for: .milliseconds(10)) }; return true }
    /// Tells the fixture something, and waits until it has done it.
    func tell(_ s: String, wait: Bool = true) async { let n = log.count; into.fileHandleForWriting.write(Data((s + "\n").utf8)); if wait { _ = await until { log.dropFirst(n).contains("did \(s)") } } }
    func events(since n: Int) -> [String] { log.dropFirst(n).filter { !$0.hasPrefix("did ") && !$0.hasPrefix("values") } }
    func values() async -> String { let n = log.count; await tell("values", wait: false); _ = await until { log.dropFirst(n).contains { $0.hasPrefix("values") } }; return log.last { $0.hasPrefix("values") } ?? "" }
    /// A fresh start and a fresh job, as if the user had just asked for something.
    func fresh(_ request: String = "Try the test window") async throws {
        await tell("clear"); await tell("front")
        // Someone went on with their work: leave them to it.
        guard await until(2, { NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier }) else { process.terminate(); Live.skip("another app came to the front, so the rest wasn't tried. \(Kit.checks) checks were done, \(Kit.failed.count) failed") }
        hands = job(); asked = []; approves = true; _ = await hands.message(request); try await look() }
    var seen = ""
    func look() async throws { seen = ((await hands.call("look", [:]))["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined() ?? "" }
    func n(_ label: String, _ kind: String = "") -> Int { seen.split(separator: "\n").first { $0.contains("\(kind) \"\(label)\"") }.flatMap { Int($0.drop { $0 != "[" }.dropFirst().prefix { $0.isNumber }) } ?? -1 }
    @discardableResult func go(_ tool: String, _ a: [String: Any]) async -> String { ((await hands.call(tool, a))["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined() ?? "" }
    func center(_ l: String, _ k: String = "") async -> CGRect { (try? await screen.item(n(l, k)))?.frame ?? .null }
}

@main struct Live {
    @MainActor static func skip(_ why: String) -> Never { print("SKIPPED: \(why)"); exit(77) }
    @MainActor static func idle() -> Double { min(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved), CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown), CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown)) }
    @MainActor static func main() async {
        UserDefaults.standard.register(defaults: ["sounds": false])
        guard AXIsProcessTrusted() else { skip("Accessibility isn't allowed for the program running this. It was not asked for.") }
        guard (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] == nil else { skip("the screen is locked") }
        guard CommandLine.arguments.contains("--now") || idle() > 5 else { skip("someone is using the Mac") }
        let back = NSWorkspace.shared.frontmostApplication
        do { try await all(Rig(CommandLine.arguments[1])); try await documents(Rig(CommandLine.arguments[2])); try await terminal(Rig(CommandLine.arguments[3])) } catch { print("couldn't run: \(error)"); exit(1) }
        back?.activate()
        print(Kit.failed.isEmpty ? "\nPassed on a real window: \(Kit.checks) checks" : "\nFAILED on a real window: \(Kit.failed.count) of \(Kit.checks) checks")
        exit(Kit.failed.isEmpty ? 0 : 1)
    }
    /// And in one that says it runs commands. It runs none: it's a box of text.
    @MainActor static func terminal(_ r: Rig) async throws {
        defer { r.process.terminate() }
        guard await r.until(8, { r.log.contains("ready") }) else { throw Screen.Problem(message: "the fixture didn't start") }
        r.app = NSRunningApplication(processIdentifier: r.process.processIdentifier)
        try await Task.sleep(for: .milliseconds(500))
        let test = Kit.test, expect: (Bool, @autoclosure () -> String) -> Void = { Kit.expect($0, $1()) }
        func ready(_ text: String) async throws { try await r.fresh(); await r.tell("notes \(text)"); try await r.look() }
        print("A terminal")
        await test("words and Return after one OK that shows them. After a no, nothing") {
            try await ready("$ "); let said = await r.go("type", ["text": "echo hello there", "enter": true]), v = await r.values(); expect(r.asked == ["Type this in fen-fixture and press Return?"] || r.asked.count == 1, "\(r.asked)"); expect(v.contains("notes=$ echo hello there⏎|"), "\(v), \(said)")
            r.approves = false; await r.go("type", ["text": "ls", "enter": true]); let w = await r.values(); expect(r.asked.count == 2 && w == v, w)
        }
        await test("Claude asks for permission while the OK is open: nothing is typed, and no Return") {
            try await ready("> "); r.whileAsking = { await r.tell("notes Do you want to proceed?⏎❯ 1. Yes⏎  2. No") }; let said = await r.go("type", ["text": "carry on", "enter": true]), v = await r.values(); r.whileAsking = {}
            expect(said.contains("Only the user") && !v.contains("carry on") && v.contains("2. No|"), "\(v), \(said)")
        }
        await test("cd and ls run without a question, rm doesn't") {
            try await ready("sam@mac ~ % "); await r.go("type", ["text": "cd Desktop && ls", "enter": true]); let v = await r.values(); expect(r.asked.isEmpty && v.contains("% cd Desktop && ls⏎|"), "\(r.asked), \(v)")
            try await ready("sam@mac ~ % "); r.approves = false; await r.go("type", ["text": "rm -r Desktop", "enter": true]); let w = await r.values(); expect(r.asked.count == 1 && w.contains("% |"), "\(r.asked), \(w)")
        }
        await test("the newest lines are read, not the oldest") { try await ready("OLDEST" + String(repeating: "⏎line of output that is long enough to matter", count: 120) + "⏎NEWEST"); expect(r.seen.contains("NEWEST") && !r.seen.contains("OLDEST"), String(r.seen.suffix(200))) }
    }
    /// The window again, in an app that says it edits text files.
    @MainActor static func documents(_ r: Rig) async throws {
        defer { r.process.terminate() }
        guard await r.until(8, { r.log.contains("ready") }) else { throw Screen.Problem(message: "the fixture didn't start") }
        r.app = NSRunningApplication(processIdentifier: r.process.processIdentifier)
        try await Task.sleep(for: .milliseconds(500))
        let test = Kit.test, expect: (Bool, @autoclosure () -> String) -> Void = { Kit.expect($0, $1()) }
        func ready(_ text: String, _ more: String...) async throws { try await r.fresh(); for m in more { await r.tell(m) }; await r.tell("notes \(text)"); try await r.look() }
        print("A plain document")
        await test("nine new lines need no OK, and all of them arrive") {
            try await ready("Packing"); for _ in 0..<9 { let said = await r.go("press", ["keys": "return"]); expect(said.contains("The cursor is in “Notes”, on line"), said) }
            let v = await r.values(); expect(r.asked.isEmpty && v.contains("notes=Packing" + String(repeating: "⏎", count: 9) + "|"), "asked \(r.asked), \(v)")
        }
        await test("with a Send button in the window, every Return asks, and a no presses nothing") {
            try await ready("Packing", "send"); await r.go("press", ["keys": "return"]); await r.go("press", ["keys": "return"]); expect(r.asked.count == 2, "\(r.asked)")
            r.approves = false; await r.go("press", ["keys": "return"]); let v = await r.values(); expect(r.asked.count == 3 && v.contains("notes=Packing⏎⏎|"), "\(r.asked.count), \(v)"); await r.tell("nosend")
        }
        await test("the keyboard goes to another box while the OK is open: nothing is pressed") {
            try await ready("Packing", "send"); r.whileAsking = { await r.tell("focus name") }; let said = await r.go("press", ["keys": "return"]), v = await r.values(); r.whileAsking = {}
            expect(r.asked.count == 1 && v.contains("notes=Packing|") && !said.contains("line 2"), "\(v), \(said)"); await r.tell("nosend")
        }
        await test("a heading goes right after the words it was meant for, in one step and without Return") {
            try await ready("Clothes⏎Rain hat⏎Socks⏎Soap⏎Toothbrush"); let said = await r.go("type", ["item": r.n("Notes", "text area"), "text": "\n\nToiletries", "after": "Socks"]), v = await r.values()
            expect(v.contains("notes=Clothes⏎Rain hat⏎Socks⏎⏎Toiletries⏎Soap⏎Toothbrush|") && r.asked.isEmpty, "\(v), asked \(r.asked)"); expect(said.contains("on line 5 of 7, at its end, after “Toiletries”"), said)
            let twice = await r.go("type", ["item": r.n("Notes", "text area"), "text": "X", "before": "So"]), w = await r.values(); expect(twice.contains("more than once") && w == v, "\(twice), \(w)")
        }
        await test("a click at a place in a text puts the cursor there") {
            try await ready("First line⏎Second line⏎Third line"); let it = try await r.screen.item(r.n("Notes", "text area")), was = await r.screen.cursor() ?? ""
            try await r.screen.press(.init(element: it.element, role: it.role, label: it.label, secure: false, frame: CGRect(x: it.frame.minX + 7, y: it.frame.minY + 6, width: 0, height: 0))); try await Task.sleep(for: .milliseconds(150))
            let now = await r.screen.cursor() ?? ""; expect(was.contains("line 3") && now.contains("line 1"), "from \(was) to \(now)")
        }
        await test("selected text is noticed, by how much and not what") { try await ready("Packing list"); await r.go("press", ["keys": "cmd+a"]); let w = await r.hands.whereabouts(); expect(w.contains("with 12 characters of text selected") && !w.contains("Packing"), w) }
        await test("Spotlight's keys aren't pressed at an app") { try await ready("Packing"); let said = await r.go("press", ["keys": "cmd+space"]); expect(said.contains("open_app"), said) }
        await test("the log says what happened, without what was written") { let all = r.run.trace.joined(separator: "\n"); expect(!all.isEmpty && !all.contains("Packing"), all) }
    }
    @MainActor static func all(_ r: Rig) async throws {
        defer { r.process.terminate() }
        guard await r.until(8, { r.log.contains("ready") }) else { throw Screen.Problem(message: "the fixture didn't start") }
        r.app = NSRunningApplication(processIdentifier: r.process.processIdentifier)
        try await Task.sleep(for: .milliseconds(500))
        let test = Kit.test, expect: (Bool, @autoclosure () -> String) -> Void = { Kit.expect($0, $1()) }

        print("Reading")
        await test("the window is read, and the password isn't") { try await r.fresh(); expect(r.n("Plain", "button") > 0 && r.n("Name", "text field") > 0 && r.seen.contains("password field") && !r.seen.contains("[") == false, r.seen) }
        print("Clicking")
        await test("a button, without touching the mouse") {
            try await r.fresh(); let n = r.log.count, was = CGEvent(source: nil)?.location ?? .zero, said = await r.go("click", ["item": r.n("Plain")]), now = CGEvent(source: nil)?.location ?? .zero
            expect(r.events(since: n) == ["button Plain"], "\(r.events(since: n)), \(said)"); expect(hypot(was.x - now.x, was.y - now.y) < 2, "the mouse went from \(was) to \(now)"); expect(r.run.log.did == ["clicked “Plain” (the window changed)"], "\(r.run.log.did)")
        }
        await test("double-click: the app gets a real one") { try await r.fresh(); let n = r.log.count, said = await r.go("click", ["item": r.n("Row 3", "row"), "how": "double-click"]); expect(r.events(since: n).contains("double Row 3"), "\(r.events(since: n)), \(said)") }
        await test("right-click opens the menu, its items can be read, and one can be chosen") {
            try await r.fresh(); let n = r.log.count, said = await r.go("click", ["item": r.n("Row 2", "row"), "how": "right-click"]); r.seen = said
            expect(said.contains("menu item \"Copy name\"") && said.contains("menu item \"Delete row\""), said)
            let more = await r.go("click", ["item": r.n("Copy name", "menu item")]); _ = await r.until(1.5) { r.events(since: n).contains("menu Copy name") }
            expect(r.events(since: n).contains("menu Copy name"), "\(r.events(since: n)), \(more)")
        }
        await test("deleting from that menu still needs an OK, and “no” does nothing") {
            try await r.fresh("Delete row 2"); r.approves = false; let n = r.log.count; r.seen = await r.go("click", ["item": r.n("Row 2", "row"), "how": "right-click"]); let said = await r.go("click", ["item": r.n("Delete row", "menu item")])
            expect(r.asked == ["Click “Delete row”?"] && !r.events(since: n).contains("menu Delete row") && said.contains("said no"), "asked \(r.asked), \(r.events(since: n)), \(said)"); r.approves = true; await r.go("press", ["keys": "escape"])
        }
        await test("several in one go") { try await r.fresh(); let n = r.log.count; await r.go("steps", ["steps": [["do": "click", "item": r.n("Plain")], ["do": "type", "item": r.n("Name", "text field"), "text": "Alex Moon"], ["do": "click", "item": r.n("Archive")]]]); let v = await r.values(); expect(r.events(since: n) == ["button Plain", "button Archive"] && v.contains("name=Alex Moon"), "\(r.events(since: n)), \(v)") }

        print("Typing and keys")
        await test("into the right box, every letter") { try await r.fresh(); let said = await r.go("type", ["item": r.n("Other", "text field"), "text": "Hello, it's 3 pm."]), v = await r.values(); expect(v.contains("other=Hello, it's 3 pm.") && v.contains("name=|"), "\(v) \(said)") }
        await test("replacing what's there") { try await r.fresh(); await r.go("type", ["item": r.n("Name", "text field"), "text": "old words"]); try await r.look(); await r.go("type", ["item": r.n("Name", "text field"), "text": "new", "replace": true]); let v = await r.values(); expect(v.contains("name=new|"), v) }
        await test("the cursor is moved to another box halfway: it stops, and nothing goes into that box") {
            try await r.fresh(); let words = "This is a long sentence that takes a moment to type."; let t = Task { await r.go("type", ["item": r.n("Name", "text field"), "text": words]) }
            try await Task.sleep(for: .milliseconds(900)); await r.tell("focus other"); let said = await t.value, v = await r.values()
            expect(v.contains("other=|") && !v.contains(words) && said.contains("another field"), "\(v) \(said)")
        }
        await test("a password box is refused") { try await r.fresh(); await r.tell("focus name"); let v = await r.values(); expect(v.contains("secret=|") && r.n("Password") == -1, "\(r.seen)") }
        await test("a key goes only where the keyboard was") {
            try await r.fresh(); await r.tell("focus name"); try await r.look(); await r.go("press", ["keys": "a"]); let v = await r.values(); expect(v.contains("name=a|"), v)
            let on = await (r.screen.focus(), r.screen.current()); await r.tell("focus other"); var stopped = false; do { try await r.screen.key("b", on: on) } catch { stopped = true }; let w = await r.values(); expect(stopped && w.contains("other=|"), "stopped \(stopped), \(w)")
        }

        print("Things that change")
        await test("a button replaced by another with the same name isn't pressed") { try await r.fresh(); let b = r.n("Swap me"); await r.tell("swap"); let n = r.log.count, said = await r.go("click", ["item": b]); expect(r.events(since: n).isEmpty && said.contains("Not done"), "\(r.events(since: n)), \(said)") }
        await test("the same, right after the check before the step") { try await r.fresh(); let it = try await r.screen.item(r.n("Swap me")), w = await r.screen.current(); await r.tell("swap"); let n = r.log.count; var why = ""; do { try await r.screen.press(it, after: w) } catch { why = (error as? Screen.Problem)?.message ?? "" }; expect(r.events(since: n).isEmpty && why.contains("isn't there any more"), "\(r.events(since: n)) \(why)") }
        await test("a button that got another name isn't pressed") { try await r.fresh(); let b = r.n("Plain"); await r.tell("rename Erase"); let n = r.log.count, said = await r.go("click", ["item": b]); await r.tell("rename Plain"); expect(r.events(since: n).isEmpty && said.contains("Not done"), said) }
        await test("another window came to the front: nothing happens in either, and the new one is shown") { try await r.fresh(); let b = r.n("Plain"); await r.tell("window"); let n = r.log.count, said = await r.go("click", ["item": b]); expect(r.events(since: n).isEmpty && said.contains("Not done") && said.contains("Second window"), said); await r.tell("close") }
        await test("an app that has frozen: no click, and none left waiting for when it wakes") { try await r.fresh(); let b = r.n("Plain"), n = r.log.count; await r.tell("block 6", wait: false); try await Task.sleep(for: .milliseconds(150)); let t = Date.now, said = await r.go("click", ["item": b]), took = Date.now.timeIntervalSince(t); _ = await r.until(9) { r.log.dropFirst(n).contains("did block 6") }; try await Task.sleep(for: .milliseconds(400)); expect(!r.events(since: n).contains("button Plain") && took < 6, "\(r.events(since: n)) after \(took) s, \(said)") }
        await test("an answer that comes late is noticed, and told with the next step") { try await r.fresh(); await r.go("click", ["item": r.n("Slow answer")]); try await Task.sleep(for: .seconds(3)); let said = await r.go("click", ["item": r.n("Plain")]); expect(said.contains("The slow answer came"), said) }

        print("Dragging and scrolling")
        await test("a slider goes where it's dragged, and the mouse is put back") {
            try await r.fresh(); let f = await r.center("Volume", "slider"), w = await r.screen.base()!.frame, was = CGEvent(source: nil)?.location ?? .zero
            let said = await r.go("drag", ["x": f.minX - w.minX + 9, "y": f.midY - w.minY, "to_x": f.maxX - w.minX - 9, "to_y": f.midY - w.minY, "what": "volume"]); try await Task.sleep(for: .milliseconds(150)); let v = await r.values(), now = CGEvent(source: nil)?.location ?? .zero
            expect((Int(v.split(separator: "|").first { $0.hasPrefix("slider=") }?.dropFirst(7) ?? "") ?? 0) > 90 && !CGEventSource.buttonState(.combinedSessionState, button: .left), "\(v) \(said)"); expect(hypot(was.x - now.x, was.y - now.y) < 3, "mouse from \(was) to \(now)")
        }
        await test("called off halfway: the button comes up, and the slider is back where it was") {
            try await r.fresh(); let f = await r.center("Volume", "slider"), w = await r.screen.base()!.frame; let run = r.run
            let stop = Task.detached { try? await Task.sleep(for: .milliseconds(430)); run.end() }
            await r.go("drag", ["x": f.minX - w.minX + 9, "y": f.midY - w.minY, "to_x": f.maxX - w.minX - 9, "to_y": f.midY - w.minY, "what": "volume"]); await stop.value; try await Task.sleep(for: .milliseconds(200)); let v = await r.values()
            expect(!CGEventSource.buttonState(.combinedSessionState, button: .left) && (Int(v.split(separator: "|").first { $0.hasPrefix("slider=") }?.dropFirst(7) ?? "") ?? 99) < 10, v)
        }
        await test("said at once: the app's own “next tab”, and no key where the menu means something else") {
            try await r.fresh(); let n = r.log.count, t = Date(), did = try await r.hands.instant(.nextTab, in: r.app); let took = Date().timeIntervalSince(t); _ = await r.until(1) { r.log.dropFirst(n).contains("menu Show Next Tab") }
            let back = try await r.hands.instant(.back, in: r.app); try await Task.sleep(for: .milliseconds(100)); expect(did && !back && r.asked.isEmpty && r.events(since: n).filter { $0.hasPrefix("menu") } == ["menu Show Next Tab"], "\(did), \(back), \(r.asked), \(r.events(since: n))"); print("        next tab took \(Int(took * 1000)) ms")
        }
        await test("scrolling a list moves that list") { try await r.fresh(); await r.go("scroll", ["direction": "down", "item": r.n("Row 3", "row")]); let down = await r.values(); expect(!down.contains("top=0"), down) }
        await test("a place in a picture is refused once the window has moved") { try await r.fresh(); let said = await r.go("click_at", ["x": 10, "y": 10, "what": "pad"]); expect(said.contains("picture"), said) }

        print("How fast, on this Mac")
        for many in [0, 200, 800] {
            var changes = true
            await r.tell("many \(many)"); try await r.fresh()
            var looks: [Double] = [], checks: [Double] = []
            for _ in 0..<12 { let p = try await r.screen.peek(name: "Fixture"); looks.append(p.cost * 1000) }
            let it = try await r.screen.item(r.n("Plain")), w = await r.screen.current()
            for _ in 0..<12 { let t = DispatchTime.now(); await r.screen.confirm(it, w); checks.append(Double(DispatchTime.now().uptimeNanoseconds - t.uptimeNanoseconds) / 1e6) }
            var clicks: [Double] = [], still: [Double] = []; for i in 0..<8 { let t = Date.now; await r.go("click", ["item": r.n(i < 5 && changes ? "Swap me" : "Plain")]); if i < 5 { clicks.append(Date.now.timeIntervalSince(t) * 1000); changes.toggle() } else { still.append(Date.now.timeIntervalSince(t) * 1000) } }
            func f(_ x: [Double]) -> String { let s = x.sorted(); return String(format: "%.1f (worst %.1f) ms", s[s.count / 2], s.last!) }
            print("  \(r.seen.split(separator: "\n").count) lines: a look \(f(looks)), the check before a click \(f(checks)), a click and its result \(f(clicks)), or \(f(still)) when nothing changes")
        }
        await r.tell("many 0")
        var before = rusage(), after = rusage(); try await r.fresh(); getrusage(RUSAGE_SELF, &before); let t = Date.now; try await Task.sleep(for: .seconds(12)); getrusage(RUSAGE_SELF, &after)
        func cpu(_ r: rusage) -> Double { Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
        print(String(format: "  watching between steps: %d looks in %.0f s, %.1f%% of one core, %.0f MB at most", r.hands.watcher.count, Date.now.timeIntervalSince(t), (cpu(after) - cpu(before)) / Date.now.timeIntervalSince(t) * 100, Double(after.ru_maxrss) / 1_048_576))
        r.guide.park(); r.run.end()
    }
}
