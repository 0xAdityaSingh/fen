import SwiftUI

private let test = { @MainActor (n: String, b: () async throws -> Void) async in await Kit.test(n, b) }
@MainActor private func expect(_ ok: Bool, _ what: @autoclosure () -> String) { Kit.expect(ok, what()) }
private let list = "Clothes\nRain hat\nSocks\nSoap\nToothbrush"

/// A plain text document with the cursor in it.
@MainActor private func document(_ more: [String] = [], label: String = "", text: String = list) async -> Pretend {
    let a = Pretend(); a.stage.text = (text, (text as NSString).length); a.stage.focus = 2; a.stage.focused = 2; a.stage.document = true
    a.stage.lines = { ["App: Editor", "Window: Untitled", "[1] button \"Bold\"", "[2] text area \"\(label)\" = \"\(a.stage.text!.value)\""] + more }
    a.stage.key = { k in a.done.append(k); if k == "return" { let t = a.stage.text!; a.stage.text = ((t.value as NSString).replacingCharacters(in: NSRange(location: t.at, length: 0), with: "\n"), t.at + 1) } }
    a.guide.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); try? await a.screen.use(a.stage); _ = await a.hands.message("Make this easier to scan"); await a.hands.shown(); return a
}
@MainActor private func go(_ a: Pretend, _ t: String, _ args: [String: Any]) async -> String {
    do { return try await a.hands.go(t, args, in: .current).compactMap { $0["text"] as? String }.joined(separator: "\n") } catch { return (error as? Screen.Problem)?.message ?? "\(error)" }
}

@MainActor func approvals() async {
    print("What needs an OK")
    await test("nine new lines in a plain document: no questions. One line and one line only for each") { let a = await document(); for _ in 0..<9 { _ = await go(a, "press", ["keys": "return"]) }; expect(a.confirmed.isEmpty && a.done.count == 9, "\(a.confirmed.count) asked, \(a.done.count) pressed") }
    await test("the same nine where Return might send: asked nine times, because one OK is for one press") { let a = await document(); a.stage.document = false; for _ in 0..<9 { _ = await go(a, "press", ["keys": "return"]) }; expect(a.confirmed == Array(repeating: "Press return?", count: 9) && a.done.count == 9, "\(a.confirmed.count)") }
    await test("anything that speaks against it brings the question back") {
        for (why, more, label) in [("a Send button", ["[3] button \"Send\""], ""), ("Delete", ["[3] button \"Delete\""], ""), ("a second text", ["[3] text area \"Reply\" = \"\""], ""), ("a chat box", ["[3] text field \"Message Sam\" = \"\""], ""), ("its own name", [], "Message"), ("paying", ["text: Order total $20"], ""),
                                   ("something unreadable", ["[3] slider"], ""), ("a cut-off reading", ["(The rest was left out. Scroll, or look with all set to true.)"], ""), ("another language", ["[3] button \"Diese Nachricht jetzt an alle Empfänger senden\""], "")] as [(String, [String], String)] {
            let a = await document(more, label: label); a.approves = false; _ = await go(a, "press", ["keys": "return"]); expect(a.confirmed.count == 1 && a.done.isEmpty, "\(why): \(a.confirmed), \(a.done)")
        }
    }
    await test("the model's own warning, cmd+return, and other kinds of box still ask") {
        for args in [["keys": "return", "lasting": true], ["keys": "cmd+return"]] as [[String: Any]] { let a = await document(); a.approves = false; _ = await go(a, "press", args); expect(a.confirmed.count == 1 && a.done.isEmpty, "\(args): \(a.confirmed)") }
        let b = await document(); b.stage.focused = 1; b.approves = false; b.stage.lines = { ["App: Editor", "Window: Untitled", "[1] button \"Send\"", "[2] text area \"\" = \"x\""] }; try await b.screen.use(b.stage); await b.hands.shown(); _ = await go(b, "press", ["keys": "return"]); expect(b.confirmed.count == 1 && b.done.isEmpty, "\(b.confirmed)")
    }
    await test("without a question, everything is checked again right before the key") {
        for (what, change) in [("Send turned up", { (a: Pretend) in let l = a.stage.lines(); a.stage.lines = { l + ["[9] button \"Send\""] } }), ("it's no document now", { a in a.stage.document = false }), ("the keyboard moved", { a in let l = a.stage.lines; a.stage.lines = { a.stage.focus = 7; return l() } }), ("another window", { a in a.stage.window = 2 }), ("it can't be read", { a in a.stage.broken = true })] {
            let a = await document(); change(a); do { try await a.hands.act("press", ["keys": "return"], in: .current) } catch {}
            // A question may come instead; without a yes, nothing is pressed.
            expect(a.done.isEmpty || !a.confirmed.isEmpty, "\(what): \(a.done), asked \(a.confirmed)")
        }
    }
    await test("the target changes while the OK is open: the yes counts for nothing") {
        for (what, change) in [("the keyboard", { (a: Pretend) in a.stage.focus = 7 }), ("the window", { a in a.stage.window = 2 }), ("the text", { a in a.stage.text = ("Dear all, you're fired", 0) }), ("a dialog", { a in let l = a.stage.lines(); a.stage.lines = { l + ["[9] button \"Send to everyone\""] } }), ("nothing to read", { a in a.stage.broken = true })] {
            let a = await document(["[3] button \"Send\""]); a.whileApproving = { change(a) }; let said = await go(a, "press", ["keys": "return"]); expect(a.confirmed.count == 1 && a.done.isEmpty, "\(what): \(a.done), \(said)")
        }
    }
    await test("apps by what they say they are: editors of plain text, and nothing that sends") {
        let at = { (n: String) in URL(filePath: "/System/Applications/\(n).app") }; expect(Guard.editsText(at: at("TextEdit")), "TextEdit"); for n in ["Mail", "Messages", "Notes", "Reminders", "Utilities/Terminal", "Utilities/Script Editor"] { expect(!Guard.editsText(at: at(n)), n) }; expect(!Guard.editsText(at: URL(filePath: "/nowhere.app")), "nothing there")
    }

    print("After a no to a script")
    func ask(_ command: String, _ run: Run, _ yes: Bool) async -> (yes: Bool, why: String, asked: Int) { var n = 0; let r = await Run.$now.withValue(run) { await Guard.consent("Bash", ["command": command, "description": "x"]) { _, _ in n += 1; return yes } }; return (r.yes, r.why, n) }
    let list = "osascript -e 'tell application \"System Events\" to keystroke \"umbrella\"'"
    await test("a harmless one may go on by hand. No second script, not even a question about one") {
        let run = Run(), a = await ask(list, run, false), b = await ask(list + " ", run, true), c = await ask("osascript -e 'beep'", run, true); expect(!a.yes && a.why.contains("open_app") && a.asked == 1, a.why); expect(!b.yes && b.asked == 0 && !c.yes, "asked again \(b.asked), ran \(c.yes)")
        let d = await ask("ls /tmp", run, false); expect(d.yes, "other commands stopped too"); let e = await ask(list, Run(), true); expect(e.yes && e.asked == 1, "the next task")
    }
    await test("a no to what a script does is a no to doing it") {
        for c in ["osascript -e 'tell application \"Mail\" to send x'", "osascript -e 'tell application \"Finder\" to empty trash'", "osascript -e 'do shell script \"rm -r x\"'", "osascript x.scpt | sh", "osascript -e 'tell application \"System Events\" to keystroke \"my message\"'", "osascript -e 'quit saving no'", "rm -r /tmp/x"] { let r = await ask(c, Run(), false); expect(!r.yes && r.why.hasSuffix("don't try another way."), "\(c): \(r.why)") }
        let never = await ask("sudo osascript -e 'beep'", Run(), true); expect(!never.yes && never.asked == 0, "sudo")
    }
    await test("by hand, what matters still asks") { let a = await document(["[3] button \"Send\""]); a.hands.job?.mayScript = false; a.approves = false; _ = await go(a, "click", ["item": 3]); expect(a.confirmed == ["Click “Send”?"] && a.done.isEmpty, "\(a.confirmed)") }
}

@MainActor func editing() async {
    print("Editing a text")
    await test("words go right after or before the ones meant, and the result says on which line") {
        let a = await document(), said = await go(a, "type", ["item": 2, "text": "\n\nToiletries", "after": "Socks"]); expect(a.stage.text!.value == "Clothes\nRain hat\nSocks\n\nToiletries\nSoap\nToothbrush" && said.contains("on line 5 of 7, at its end, after “Toiletries”"), "\(a.stage.text!), \(said)")
        _ = await go(a, "type", ["item": 2, "text": "Warm ", "before": "Socks"]); expect(a.stage.text!.value.contains("Rain hat\nWarm Socks\n"), a.stage.text!.value); expect(a.confirmed.isEmpty, "\(a.confirmed)")
    }
    await test("words that aren't there, or are there twice: nothing is typed") {
        for (args, why) in [(["after": "Umbrella"], "isn't in that box"), (["after": "So"], "more than once"), (["after": "Socks", "before": "Soap"], "only one"), (["after": "Socks", "replace": true], "only one")] as [([String: Any], String)] { let a = await document(), said = await go(a, "type", args.merging(["item": 2, "text": "X"]) { $1 }); expect(a.stage.text!.value == list && said.contains(why), "\(args): \(said)") }
        expect((try? Screen.spot("aa", before: false, in: "aaa")) == nil, "overlapping"); expect((try? Screen.spot("é👍🏽", before: false, in: "x é👍🏽 y")) == 7, "\(String(describing: try? Screen.spot("é👍🏽", before: false, in: "x é👍🏽 y")))")
    }
    await test("an app that doesn't say where the cursor is: asked once more, and not knowing isn't a change") {
        let a = await document(); a.stage.key = { _ in a.done.append("return"); a.stage.text = nil }; let l = ["App: Editor", "Window: Untitled", "[1] button \"Bold\"", "[2] text area \"\" = \"x\""]; a.stage.lines = { l }; try await a.screen.use(a.stage); await a.hands.shown(); let s = await go(a, "press", ["keys": "return"]); expect(s.contains("Nothing visible changed after this step"), s)
        let b = await document(); b.stage.lines = { l }; try await b.screen.use(b.stage); await b.hands.shown(); b.stage.key = { _ in b.stage.text = ("x\n", 2); b.stage.mute = 1 }; let q = await go(b, "press", ["keys": "return"]); expect(q.contains("on line 2 of 2"), q)
    }
    await test("where the cursor is, in words") {
        for (v, at, want) in [("", 0, "on line 1 of 1, which is empty."), ("ab\ncd", 0, "on line 1 of 2, at its start, before “ab”."), ("ab\ncd", 4, "on line 2 of 2, between “c” and “d”."), ("ab\n\ncd", 3, "on line 2 of 3, which is empty."), ("ab", 99, "on line 1 of 1, at its end, after “ab”.")] { let s = Screen.cursor(in: v, at: at, of: ""); expect(s == "The cursor is in the text, " + want, s) }
    }
    await test("a new line that only moves the cursor counts as something happening") { let a = await document(text: String(repeating: "x", count: 10)); a.stage.lines = { ["App: Editor", "Window: Untitled", "[1] button \"Bold\"", "[2] text area \"\" = \"long, cut off\""] }; try await a.screen.use(a.stage); await a.hands.shown(); for _ in 0..<4 { let s = await go(a, "press", ["keys": "return"]); expect(!s.contains("Nothing visible") && s.contains("The cursor is"), s) }; expect(a.done.count == 4, "\(a.done)") }
}

@MainActor func recovery() async {
    print("When something doesn't work")
    func page() async -> Pretend { let a = Pretend(); a.lines = ["App: Web", "Window: Moon", "[1] button \"Go\"", "[2] text field \"Address\" = \"moon\"", "[3] button \"Plain\"", "text: hello"]; a.stage.press = { n in a.done.append("click \(n)") }; a.stage.key = { a.done.append($0) }; await a.start("Look up the moon"); await a.hands.shown(); return a }
    await test("the same step a third time isn't done, and says what else to try. Another one is, and a change starts the count again") {
        let a = await page(); let one = await go(a, "click", ["item": 3]), two = await go(a, "click", ["item": 3, "what": "said otherwise"]), three = await go(a, "click", ["item": 3]), four = await go(a, "click", ["item": 3]); expect(a.done == ["click 3", "click 3"] && one.contains("Nothing visible") && two.contains("Nothing visible") && three.contains("different") && four.contains("different"), "\(a.done), \(three)")
        a.stage.press = { n in a.done.append("click \(n)"); a.lines.append("text: new \(a.done.count)") }; _ = await go(a, "click", ["item": 1]); _ = await go(a, "click", ["item": 3]); expect(a.done.suffix(2) == ["click 1", "click 3"], "\(a.done)")
    }
    await test("keys in a game aren't counted") { let a = await page(); for _ in 0..<5 { _ = await go(a, "press", ["keys": "down"]) }; expect(a.done.count == 5, "\(a.done)") }
    await test("Return in an address box that does nothing says the cursor is still there") { let a = await page(); a.stage.focus = 2; a.stage.focused = 2; a.stage.text = ("moon", 4); let s = await go(a, "press", ["keys": "return"]); expect(a.confirmed.isEmpty && a.done == ["return"] && s.contains("Nothing visible changed") && s.contains("The cursor is in"), "\(a.confirmed), \(s)") }
    await test("keys that belong to macOS aren't sent to an app") { for k in ["cmd+space", "command+space", "cmd+tab"] { let a = await page(), s = await go(a, "press", ["keys": k]); expect(a.done.isEmpty && s.contains("open_app"), "\(k): \(s)") } }
    await test("open_app: a real name only, never a path, a private app or a guess") {
        expect(Hands.app(named: "textedit")?.lastPathComponent == "TextEdit.app" && Hands.app(named: "TextEdi") == nil && Hands.app(named: "../TextEdit") == nil && Hands.app(named: "/System/Applications/TextEdit") == nil, "finding")
        let box = FileManager.default.temporaryDirectory.appending(path: "fen-apps-\(UUID().uuidString)"); try FileManager.default.createDirectory(at: box.appending(path: "Pad.app"), withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: box) }
        expect(Hands.app(named: "pad", in: ["/nowhere", box.path])?.lastPathComponent == "Pad.app", "in a folder")
        guard AXIsProcessTrusted() else { return print("        (opening through the tool wasn't tried: no Accessibility here)") }
        let a = await page(); var opened: [String] = []; a.hands.find = { Hands.app(named: $0) }; a.hands.launch = { opened.append($0.lastPathComponent); return .current }
        func open(_ n: String) async -> String { ((await a.hands.call("open_app", ["name": n, "wait": 1]))["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined() ?? "" }
        a.stage.broken = true; Task { try? await Task.sleep(for: .milliseconds(700)); a.stage.broken = false }; a.hands.pace = Pace(); let late = await open("TextEdit"); expect(late.contains("button \"Go\""), "a window that takes a moment: \(late)"); opened = []
        let ok = await open("TextEdit"); expect(opened == ["TextEdit.app"] && ok.contains("button \"Go\""), "\(opened), \(ok)"); let no = await open("1Password"), none = await open("Nonesuch"); expect(opened.count == 1 && no.contains("off limits") && none.contains("no app called"), "\(no), \(none)")
    }
    await test("after opening a page, the next look goes to the browser, once. Everything else stays where it was") {
        guard AXIsProcessTrusted() else { return print("        (not tried: no Accessibility here)") }
        let web = URL(filePath: "/Applications/Web.app")
        func look(_ a: Pretend, _ args: [String: Any] = [:]) async -> String { ((await a.hands.call("look", args))["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined() ?? "" }
        for (command, asked) in [("open https://science.nasa.gov/moon/", true), ("open -a Web https://x.org", true), ("open ~/Desktop/a.pdf", true), ("ls /tmp", false), ("open -R ~/Desktop/a.pdf", false)] { let a = await page(); var tried = 0; a.hands.handler = { _ in web }; a.hands.find = { _ in web }; a.hands.runs = { tried += $0 == web ? 1 : 0; return .current }; a.hands.opened(command); let s = await look(a); expect(tried == (asked ? 1 : 0) && (!asked || s.contains("button \"Go\"")), "\(command): \(tried), \(s)"); _ = await look(a); expect(tried == (asked ? 1 : 0), "\(command): followed twice") }
        let b = await page(); var tried = 0; b.hands.handler = { _ in web }; b.hands.runs = { _ in tried += 1; return .current }; b.hands.opened("open https://x.org"); let s = await look(b, ["app": "Nonesuch"]); expect(tried == 0 && s.contains("Open now:"), s)
        for c in ["lsappinfo visibleProcessList", "lsappinfo front"] { expect(Guard.verdict("Bash", ["command": c]) == .allow, c) }; for c in ["lsappinfo launch x", "lsappinfo setinfo x y", "lsappinfo"] { expect(Guard.verdict("Bash", ["command": c]) == .ask, c) }
    }
    await test("the log tells waiting, refusing, blocking and doing apart, and holds nothing private") {
        let a = await document(["[3] button \"Send\""]); a.whileApproving = { usleep(120_000) }; a.approves = false; _ = await go(a, "press", ["keys": "return"]); a.approves = true; _ = await go(a, "press", ["keys": "return"]); _ = await go(a, "press", ["keys": "q"]); _ = await go(a, "type", ["item": 2, "text": "SECRET", "after": "Umbrella"])
        let t = a.hands.job!.trace, all = t.joined(separator: "\n"); expect(t.contains { $0.hasPrefix("press return: not allowed, refused") && $0.contains("0.1 s waiting for the user") } && t.contains { $0.hasPrefix("press return: allowed once, done") } && t.contains { $0.hasPrefix("press a key") } && t.contains { $0.hasPrefix("type: blocked") }, all); expect(!["SECRET", "Umbrella", "Socks", " q"].contains(where: all.contains), all)
    }
}

@MainActor func overlays() async {
    print("Keeping out of the way")
    await test("Markdown shows as what it means, and a link says where it really goes") {
        for (raw, want) in [("**Eight** phases", "Eight phases"), ("# Moon\n- New\n- Full", "Moon\n• New\n• Full"), ("See [NASA](https://science.nasa.gov/moon/)", "See NASA (science.nasa.gov)"), ("[your bank](https://evil.example/x)", "your bank (evil.example)"), ("[go](javascript:alert(1))", "go"), ("[file](file:///etc/passwd)", "file"), ("[x](https://a@b.com)", "x"), ("See [NASA](https://scie", "See NASA"), ("2 * 3 * 4 and snake_case_name", "2 * 3 * 4 and snake_case_name"), ("Hello", "Hello"), ("", "")] { expect(Rich.plain(raw) == want, "\(raw): \(Rich.plain(raw))") }
        let links = Rich.text("[a](https://nasa.gov) and https://example.com/x and [b](ftp://c.d)").runs.compactMap(\.link).map(\.absoluteString); expect(links == ["https://nasa.gov", "https://example.com/x"], "\(links)")
    }
    let screen = Display.from([(frame: CGRect(x: 0, y: 0, width: 1400, height: 900), visible: CGRect(x: 0, y: 0, width: 1400, height: 870))]), before = Display.all; Display.all = { screen }; defer { Display.all = before }
    func settle(_ g: Guide, _ p: CGPoint) async { for _ in 0..<300 where hypot(g.dot.x - p.x, g.dot.y - p.y) > 1 { try? await Task.sleep(for: .milliseconds(10)) } }
    let home = CGPoint(x: 1300, y: 800)
    await test("Fen goes back to where it's kept when it's done, and stays put for a question on the way") {
        let g = Guide(); g.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); g.carry(to: home); g.drop(); await settle(g, home)
        _ = try await g.move(to: CGPoint(x: 400, y: 300)) { _ in }; try await Task.sleep(for: .milliseconds(600)); g.park(stay: true); try await Task.sleep(for: .milliseconds(400)); expect(hypot(g.dot.x - 444, g.dot.y - 346) < 40, "left the question: \(g.dot)")
        _ = try await g.move(to: CGPoint(x: 500, y: 300)) { _ in }; g.park(); await settle(g, home); expect(hypot(g.dot.x - home.x, g.dot.y - home.y) < 2, "still at \(g.dot)")
        _ = try await g.move(to: CGPoint(x: 400, y: 300)) { _ in }; g.park(stay: true); g.park(); await settle(g, home); expect(hypot(g.dot.x - home.x, g.dot.y - home.y) < 2, "ended on a question, still at \(g.dot)")
        g.carry(to: CGPoint(x: 200, y: 200)); g.drop(); await settle(g, CGPoint(x: 200, y: 200)); g.park(); try await Task.sleep(for: .milliseconds(200)); expect(g.dot.x < 210, "didn't stay where it was put: \(g.dot)")
    }
    await test("the pointer takes long enough to follow, comes from Fen, and lands exactly") {
        let g = Guide(); g.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); g.carry(to: home); g.drop(); await settle(g, home); let began = Date.now; var seen: [CGPoint] = []; let look = Task { while !Task.isCancelled { if g.showing == .here { seen.append(g.pointer) }; try? await Task.sleep(for: .milliseconds(10)) } }
        _ = try await g.move(to: CGPoint(x: 300, y: 200)) { _ in }; look.cancel(); let took = Date.now.timeIntervalSince(began); expect((0.4...1.2).contains(took) && Set(seen.map { Int($0.x) }).count > 12, "\(took) s, \(seen.count) places"); expect(g.pointer == CGPoint(x: 300, y: 200) && seen.allSatisfy { screen[0].area.contains($0) }, "\(g.pointer)"); g.park()
    }
    await test("keys are shown beside it, then go") { expect(Guide.signs("cmd+shift+t") == "⌘ ⇧ T" && Guide.signs("return") == "Return", Guide.signs("cmd+shift+t")); let a = await document(); a.stage.document = false; _ = await go(a, "press", ["keys": "cmd+t"]); expect(a.guide.pressing == "⌘ T" && a.guide.showing == .here, "\(a.guide.pressing ?? "nothing")"); try await Task.sleep(for: .milliseconds(1400)); expect(a.guide.pressing == nil, "still there"); a.guide.park() }
    print("Listening")
    await test("an ordinary Talk session ends without a request, whatever the microphone hears. A request keeps it") {
        let me = Assistant(); me.pose(.listening, listening: true); me.listen(for: 0.3); for _ in 0..<8 { me.voice.onSpeechStart(); try await Task.sleep(for: .milliseconds(100)) }; expect(!me.listening && me.phase == .rest, "still \(me.phase)")
        let you = Assistant(), m = Mail(["Mia"]), gate = Hold(); you.guide.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); m.app.stage.lines = { m.app.lines }; try await you.rig(m.app.stage) { _, _ in await gate.wait(); return "Done." }; you.pose(.listening, listening: true); you.listen(for: 0.3); you.said("Open it"); try await Task.sleep(for: .milliseconds(700)); expect(you.listening && you.busy, "stopped in the middle of a job"); gate.go(); you.end()
    }
    await test("the menu bar icon is never empty, and the same one is kept") { let l = Look(), a = menuIcon(l), b = menuIcon(l); expect(a.size.width > 10 && a === b, "\(a.size)") }
}

@MainActor func sight() async {
    print("Pictures")
    let grey = [UInt8](repeating: 100, count: 96 * 60), lit = (0..<96 * 60).map { UInt8($0 < 400 ? 200 : 100) }, jpg = Data("a picture".utf8)
    func choose(_ m: Sight?, _ budget: Int = 6) { UserDefaults.standard.setVolatileDomain((m.map { ["sight": $0.rawValue, "sightBudget": budget] } ?? [:]) as [String: Any], forName: UserDefaults.argumentDomain) }; defer { choose(nil) }
    /// An app where a click shows only in the picture.
    func canvas(_ c: Clock, words: Bool = true) async throws -> (Pretend, () -> Int) {
        let a = Pretend(); var taken = 0, look = grey; a.lines = ["App: Board", "Window: Game", "[1] button \"Turn\"", "[2] button \"Next\"", "text: Round"] + (words ? [] : ["(This app describes little of its window. Ask for a picture to see more.)"]); a.stage.press = { n in a.done.append("click \(n)"); if n == 1 { look = a.done.count % 2 == 1 ? lit : grey } }
        a.stage.look = { look }; a.stage.photo = { taken += 1; return jpg }; a.guide.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); a.stage.lines = { a.lines }; try await a.screen.use(a.stage); _ = a.hands.pretend(c); a.hands.allowed = { true }; a.hands.glance = { nil }; _ = await a.hands.message("Turn it"); await a.hands.shown(); return (a, { taken })
    }
    func click(_ a: Pretend, _ n: Int) async throws -> (pictures: Int, text: String) { let r = try await a.hands.go("click", ["item": n], in: .current); return (r.count { $0["type"] as? String == "image" }, r.compactMap { $0["text"] as? String }.joined(separator: "\n")) }
    await test("unless it's chosen, none is even taken") { for m in [Sight.never, .asked, nil] { choose(m); let (a, taken) = try await canvas(Clock()), r = try await click(a, 1); expect(r.pictures == 0 && taken() == 0 && a.hands.job!.pictures.sent == 0, "\(String(describing: m))") } }
    await test("chosen: one when a click changed no words, none when the words did") {
        choose(.auto); let (a, taken) = try await canvas(Clock()), r = try await click(a, 1); expect(r.pictures == 1 && r.text.contains("changed nothing in the window’s words") && r.text.contains("Nothing visible changed") && taken() == 1, "\(r)")
        let (b, t) = try await canvas(Clock()); b.stage.press = { _ in b.lines.append("text: Your turn") }; let q = try await click(b, 1); expect(q.pictures == 0 && t() == 0, "\(q)")
    }
    await test("not more often than every three seconds, not the same one twice, and not more than allowed") {
        choose(.auto, 3); let c = Clock(), (a, taken) = try await canvas(c); var got: [Int] = []; for n in 0..<8 { a.lines[4] = "text: Round \(n)"; try await a.screen.use(a.stage); await a.hands.shown(); got.append(try await click(a, 1).pictures); await c.pass(n == 0 ? 1 : 4) }; expect(got.reduce(0, +) == 3 && got[1] == 0 && taken() <= 4, "\(got), \(taken()) taken")
        choose(.auto, 6); let d = Clock(), (b, _) = try await canvas(d); _ = try await click(b, 1); await d.pass(4); let same = try await click(b, 2); expect(same.pictures == 0 && same.text.contains("looks the same as in the last picture"), "\(same)")
    }
    await test("a correction is still the same task: what was sent before it counts") { choose(.auto, 3); let (a, taken) = try await canvas(Clock()); let old = Run(); old.pictures.sent = 3; a.hands.course = Course(first: "Turn it", changes: ["no"], past: [old]); let r = try await click(a, 1); expect(r.pictures == 0 && taken() == 0, "\(r)") }
    await test("macOS says no, the model can't see, the app is hidden, or the window wasn't read to the end: none, and the words go on") {
        choose(.auto); for (what, how) in [("macOS", { (a: Pretend) in a.hands.allowed = { false } }), ("model", { a in a.hands.sees = false }), ("cut", { a in a.lines.append("(The rest was left out. Scroll, or look with all set to true.)") })] { let (a, taken) = try await canvas(Clock()); how(a); try await a.screen.use(a.stage); await a.hands.shown(); let r = try await click(a, 1); expect(r.pictures == 0 && taken() == 0 && r.text.contains("Nothing visible"), "\(what): \(r)") }
        let (h, taken) = try await canvas(Clock()); h.hands.may = { _ in false }; let r = await h.hands.share(.unclear, of: .current); expect(r.isEmpty && taken() == 0, "hidden")
    }
    await test("permission, the setting or the job goes while the picture is taken: it's dropped") {
        for what in ["macOS", "setting", "hidden", "stopped"] { choose(.auto); let (a, taken) = try await canvas(Clock()); var on = true; a.hands.allowed = { on }; a.hands.may = { _ in what != "hidden" || on }; let p = a.stage.photo; a.stage.photo = { on = what == "setting" || what == "stopped"; if what == "setting" { choose(.never) }; if what == "stopped" { a.hands.job!.end() }; return p!() }
            let r = await Run.$now.withValue(a.hands.job!) { await a.hands.share(.unclear, of: .current) }; expect(taken() == 1 && r.isEmpty && a.hands.job!.pictures.sent == 0, "\(what): \(r.count)") }
    }
    await test("one that didn't come out, or is too heavy, isn't sent and stops nothing") { choose(.auto); for d in [nil, Data(count: 500_000)] as [Data?] { let (a, _) = try await canvas(Clock()); a.stage.photo = { d }; let r = try await click(a, 1); expect(r.pictures == 0 && r.text.contains("Nothing visible"), "\(r)") } }
    await test("only the picture changed: the watcher notices, and one comes along with the next step") {
        choose(.auto); let c = Clock(), (a, _) = try await canvas(c); var now = grey; a.hands.glance = { now }; a.stage.look = { now }; a.hands.keepWatching(.current); await c.pass(3); now = lit; await c.pass(4); a.stage.press = { _ in a.lines.append("text: Next") }; let r = try await click(a, 2); expect(r.pictures == 1 && r.text.contains("though its words didn’t"), "\(r)")
    }
    await test("a picture changes nothing about what needs an OK") { choose(.auto); let (a, _) = try await canvas(Clock()); a.lines.append("[3] button \"Send\""); try await a.screen.use(a.stage); await a.hands.shown(); _ = try await click(a, 1); a.approves = false; let s = try? await click(a, 3); expect(s == nil && a.confirmed == ["Click “Send”?"] && a.done == ["click 1"], "\(a.confirmed), \(a.done)") }
    await test("a password box is black in what's sent, and nothing around it is") {
        let c = CGContext(data: nil, width: 800, height: 500, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!; c.setFillColor(.white); c.fill(CGRect(x: 0, y: 0, width: 800, height: 500))
        let sent = NSBitmapImageRep(data: Screen.jpeg(Screen.cover(c.makeImage()!, [CGRect(x: 200, y: 100, width: 100, height: 20)], in: CGRect(x: 0, y: 0, width: 800, height: 500), scale: 1)!)!)!; expect(sent.colorAt(x: 250, y: 110)!.redComponent < 0.1 && sent.colorAt(x: 250, y: 150)!.redComponent > 0.9 && sent.colorAt(x: 150, y: 110)!.redComponent > 0.9, "cover")
    }
    await test("a model that takes no pictures: the words go on, and it isn't sent another") {
        let kept = Agent.wordsOnly([["role": "user", "content": "hi"], ["role": "user", "content": [["type": "text", "text": "x"], ["type": "image_url", "image_url": ["url": "data:"]]]]]); expect(kept[0]["content"] as? String == "hi" && (kept[1]["content"] as? String)?.contains("can't see pictures") == true, "\(kept)")
    }
    // The same made-up task twice, with a model that follows one rule: go on once it can see that the step worked. It counts steps. It says nothing about how well a real model sees.
    await test("the same task with and without") {
        var rows: [(String, Int, Int, Int)] = []
        for m in [Sight.never, .asked, .auto] { choose(m); let c = Clock(), (a, _) = try await canvas(c); var calls = 0, pictures = 0, repeats = 0
            for n in 0..<3 { a.lines[4] = "text: Round \(n)"; try await a.screen.use(a.stage); await a.hands.shown(); var r = try await click(a, 1); calls += 1; pictures += r.pictures; if r.pictures == 0 { calls += 1; if m == .asked { pictures += 1 } else { repeats += 1; r = try await click(a, 1); pictures += r.pictures } }; await c.pass(4) }
            rows.append((m.name, calls, pictures, repeats)) }
        for r in rows { print("        \(r.0): \(r.1) steps, \(r.2) pictures (about \(r.2 * Sight.tokens(800, 500)) tokens), \(r.3) presses repeated blindly") }; expect(rows[2].1 < rows[0].1 && rows[2].1 < rows[1].1 && rows[2].3 == 0, "\(rows)")
    }
    expect(Sight.tokens(200, 200) == 64 && Sight.tokens(1000, 1000) == 1296 && Sight.tokens(1092, 1092) == 1521, "as Claude's own table has it")
}

@MainActor private func shell2() async -> Pretend { let a = await document(text: "sam@mac ~ % "); a.hands.terminal = { _ in true }; a.stage.document = false; a.stage.typed = { _, _ in a.done.append("typed") }; a.stage.key = { a.done.append($0) }; return a }
/// The rule is about what a step does, not about which key it is.
@MainActor func everyday() async {
    print("Just doing it, in any app")
    func box(_ role: String, _ label: String, _ value: String, _ more: [String] = [], bar: Bool = false, browser: Bool = false) async -> Pretend {
        let a = await document(more, label: label, text: value); a.stage.document = false; a.stage.browser = browser; a.stage.bar = bar; a.stage.key = { a.done.append($0) }; let l = a.stage.lines; a.stage.lines = { l().map { $0.replacing("[2] text area", with: "[2] \(role)") } }; try? await a.screen.use(a.stage); await a.hands.shown(); return a
    }
    func asks(_ a: Pretend, _ keys: String = "return") async -> Bool { a.approves = false; _ = await go(a, "press", ["keys": keys]); if a.confirmed.isEmpty { expect(a.done == [keys], "neither asked nor pressed: \(a.done)") }; return !a.confirmed.isEmpty }
    let busy = ["[3] button \"Send\"", "[4] text field \"Message Sam\" = \"\"", "[5] button \"Delete\""]
    await test("a web address or a search in a browser's own bar, whatever the page below shows") { for v in ["youtube.com", "https://www.youtube.com/watch?v=x", "cats playing piano", "what's the weather?", "localhost"] { for role in ["text area", "text field"] { let a = await box(role, "", v, busy, bar: true, browser: true), q = await asks(a); expect(!q, "\(role): \(v)") } }; let n = await box("text area", "", "youtube.com", busy, bar: true, browser: true), q = await asks(n, "cmd+return"); expect(!q, "in a new tab") }
    await test("an address in a new-tab page's box, too") { let a = await box("text area", "", "youtube.com", browser: true), q = await asks(a); expect(!q, "asked") }
    await test("but not code, a very long address, an address in a chat, or a bar that isn't a browser's") {
        for (v, label, bar, web) in [("javascript:alert(1)", "", true, true), ("data:text/html,x", "", true, true), ("file:///etc/passwd", "", true, true), ("x.org/" + String(repeating: "a", count: 400), "", true, true), ("youtube.com", "Message", false, true), ("youtube.com", "", false, false), ("hello there", "", false, true)] { let a = await box("text area", label, v, bar: bar, browser: web), q = await asks(a); expect(q, "\(v.prefix(30)), \(label)") }
    }
    await test("new lines: in an email with a subject, and in a named box where nothing sends") { let m = await box("text area", "Message Body", "Dear Sam", ["[3] text field \"Subject\" = \"Lunch\"", "[4] button \"Send\""]), a = await asks(m); expect(!a, "email"); let n = await box("text area", "Description", "x", ["[3] button \"Save\""]), b = await asks(n); expect(!b, "description") }
    await test("in a chat, a comment, or beside a Send button, it asks") { for (label, more) in [("Message Sam", []), ("iMessage", []), ("Type something", []), ("Aa", []), ("Write a reply", []), ("Add a comment…", []), ("Notes", ["[3] button \"Send\""]), ("Status", ["[3] button \"Post\""]), ("", [])] as [(String, [String])] { let a = await box("text area", label, "hi", more), q = await asks(a); expect(q, label) } }
    await test("on a button or link, only what that one does counts") {
        for (role, label, want) in [("button", "Next", false), ("link", "Videos", false), ("button", "Search", false), ("button", "Send", true), ("button", "Delete", true), ("button", "Buy now", true), ("button", "", true)] { let a = await box(role, label, "", busy), q = await asks(a); expect(q == want, "\(role) \(label)") }
        let p = await box("button", "Continue", "", ["text: Order total $20"]), q = await asks(p); expect(q, "Continue while paying")
    }
    await test("free now, not at the last moment: it isn't pressed") { let a = await box("text area", "", "youtube.com", bar: true, browser: true); a.approves = false; let l = a.stage.lines; var n = 0; a.stage.lines = { n += 1; if n > 1 { a.stage.text = ("javascript:x", 1) }; return l() }; _ = await go(a, "press", ["keys": "return"]); expect(a.done.isEmpty, "\(a.done)") }
    await test("commands that only look") {
        for c in ["git status", "git log --oneline -5", "git -C ~/Desktop/site diff", "git branch -a", "git remote -v", "diff ~/Desktop/a ~/Desktop/b", "tree ~/Desktop", "node --version", "ifconfig en0"] { expect(Guard.verdict("Bash", ["command": c]) == .allow, c) }
        for c in ["git push", "git commit -m x", "git checkout x", "git branch -D x", "git remote add a b", "git stash", "git tag v1", "git -c core.pager=sh log", "git diff --output=x", "git show HEAD:.env", "git -C ~/.ssh log", "diff ~/.ssh/a ~/Desktop/b", "ifconfig en0 down", "npm install", "python3 x.py", "node x.js", "brew install x"] { expect(Guard.verdict("Bash", ["command": c]) != .allow, c) }
    }
    await test("the model is told the order: the screen, then Terminal, then a direct command") { let b = Claude.brief("Fen"), at = ["First the screen", "Second, if the screen can't do it, a command in Terminal", "Last, only if Terminal can't do it either, the same command directly", "a way around a no from the user"].map { b.range(of: $0)?.lowerBound }; expect(!at.contains(nil) && at.compactMap { $0 } == at.compactMap { $0 }.sorted(), "\(at.map { $0 != nil })") }
    await test("commands aren't a way around the pages only the user may change") { for c in ["tccutil reset Accessibility", "sqlite3 ~/Library/x/TCC.db .dump", "spctl --add /x", "csrutil disable", "fdesetup disable", "dscl . -create /Users/x"] { expect(Guard.verdict("Bash", ["command": c]) == .never, c); let a = await shell2(); _ = await go(a, "type", ["text": c, "enter": true]); expect(a.confirmed.isEmpty && a.done.isEmpty, "typed: \(c)") } }
    await test("when it does ask, the log says why, and nothing private") { let a = await box("text area", "Message Sam", "SECRET"); _ = await asks(a); let t = a.hands.job!.trace.joined(separator: "\n"); expect(t.contains("asking: keyboard on AXTextArea") && !t.contains("Sam") && !t.contains("SECRET"), t) }
}

/// Looking around is free there. Power isn't.
@MainActor func systemSettings() async {
    print("In System Settings")
    let wifi = ["App: System Settings", "Window: Wi\u{2011}Fi", "[1] row \"General\"", "[2] row \"Privacy & Security\"", "[3] row \"Wi\u{2011}Fi\" (selected)", "[4] search field \"Search\" = \"\"", "[5] switch \"Wi\u{2011}Fi\" (on)", "[6] button \"Advanced…\"", "[7] button \"Forget This Network…\"", "[8] text field \"DNS\" = \"\"", "[9] button \"Copy Password\"", "[10] button \"Back\"", "[11] button \"\""]
    func open(_ lines: [String]) async -> Pretend { let a = Pretend(); a.lines = lines; a.stage.press = { n in a.done.append("click \(n)") }; a.stage.key = { a.done.append($0) }; a.stage.typed = { n, _ in a.done.append("type \(n)") }; a.hands.settings = { _ in true }; a.hands.english = true; await a.start("Show my saved networks"); await a.hands.shown(); return a }
    func page(_ title: String, _ more: [String] = []) -> [String] { ["App: System Settings", "Window: \(title)"] + wifi.dropFirst(2) + more }
    await test("other pages, Advanced…, searching and going back need no OK") { for args in [["item": 1], ["item": 2], ["item": 6], ["item": 10]] as [[String: Any]] { let a = await open(wifi); _ = await go(a, "click", args); expect(a.confirmed.isEmpty && a.done.count == 1, "\(args): \(a.confirmed), \(a.done)") }; let a = await open(wifi); _ = await go(a, "type", ["item": 4, "text": "vpn"]); _ = await go(a, "press", ["keys": "escape"]); expect(a.confirmed.isEmpty && a.done == ["type 4", "type 4", "type 4", "escape"], "\(a.confirmed), \(a.done)") }
    await test("a change takes one OK, each time, and a no changes nothing") {
        for (t, args) in [("click", ["item": 5]), ("click", ["item": 7]), ("click", ["item": 11]), ("type", ["item": 8, "text": "1.1.1.1"]), ("press", ["keys": "return"]), ("press", ["keys": "space"]), ("press", ["keys": "down"])] as [(String, [String: Any])] { let a = await open(wifi); a.approves = false; _ = await go(a, t, args); expect(a.confirmed.count == 1 && a.done.isEmpty, "\(t) \(args): \(a.confirmed), \(a.done)") }
        let a = await open(wifi); _ = await go(a, "click", ["item": 5]); expect(a.confirmed == ["Change “Wi\u{2011}Fi” in \(NSRunningApplication.current.localizedName ?? "this app")?"] && a.done == ["click 5"], "\(a.confirmed), \(a.done)")
    }
    await test("where power is given out, nothing is changed and nothing is asked. Leaving is fine") {
        for p in ["Privacy & Security", "Accessibility", "Full Disk Access", "Users & Groups", "Login Items & Extensions", "Touch ID & Password", "Wallet & Apple\u{A0}Pay", "Sharing", "Apple Account"] { for (t, args) in [("click", ["item": 5]), ("click", ["item": 6]), ("press", ["keys": "space"]), ("type", ["item": 8, "text": "x"])] as [(String, [String: Any])] { let a = await open(page(p)), s = await go(a, t, args); expect(a.confirmed.isEmpty && a.done.isEmpty && s.contains("Only the user"), "\(p), \(t): \(a.done), \(s)") }; let b = await open(page(p)); _ = await go(b, "click", ["item": 1]); expect(b.done == ["click 1"], "couldn't leave \(p)") }
        let a = await open(page("Bluetooth", ["text: Allow the applications below to use Bluetooth."])); _ = await go(a, "click", ["item": 5]); expect(a.confirmed.isEmpty && a.done.isEmpty, "a list of apps under a harmless name")
    }
    await test("a page without a name goes by the marked row, and without that by nothing") { let a = await open(page("").map { $0.replacing("Privacy & Security\"", with: "Privacy & Security\" (selected)").replacing("Fi\" (selected)", with: "Fi\"") }); _ = await go(a, "click", ["item": 5]); expect(a.confirmed.isEmpty && a.done.isEmpty, "marked"); let b = await open(page("").map { $0.replacing(" (selected)", with: "") }); _ = await go(b, "click", ["item": 5]); expect(b.done.isEmpty && b.confirmed.isEmpty, "nameless") }
    await test("another language: only looking and going from page to page") { let a = await open(page("WLAN")); a.hands.english = false; _ = await go(a, "click", ["item": 5]); _ = await go(a, "click", ["item": 6]); expect(a.done.isEmpty && a.confirmed.isEmpty, "\(a.done)"); _ = await go(a, "click", ["item": 1]); expect(a.done == ["click 1"], "\(a.done)") }
    await test("the page changes while the OK is open: nothing") { for (what, change) in [("page", { (a: Pretend) in a.lines = page("Privacy & Security") }), ("window", { a in a.stage.window = 2 }), ("unreadable", { a in a.stage.broken = true })] { let a = await open(wifi); a.whileApproving = { change(a) }; _ = await go(a, "click", ["item": 5]); expect(a.confirmed.count == 1 && a.done.isEmpty, "\(what): \(a.done)") } }
    await test("never a password, a drag or a right-click") { let a = await open(wifi); for (t, args) in [("click", ["item": 9]), ("click", ["item": 5, "how": "right-click"]), ("drag", ["x": 1, "y": 1, "to_x": 5, "to_y": 5, "what": "x"])] as [(String, [String: Any])] { _ = await go(a, t, args) }; expect(a.done.isEmpty && a.confirmed.isEmpty, "\(a.done), \(a.confirmed)") }
}

/// When another app takes the keys.
@MainActor func shortcuts() async {
    print("Keys that don't get through")
    final class Board { var held: NSEvent.ModifierFlags = [], space = false }
    @MainActor func keys(_ mine: NSEvent.ModifierFlags = .control) -> (Unheard, Board, () -> Int) { let b = Board(); var told = 0; let u = Unheard(mine: { mine }) { told += 1 }; u.held = { b.held }; u.space = { b.space }; return (u, b, { told }) }
    @MainActor func press(_ u: Unheard, _ b: Board, _ f: NSEvent.ModifierFlags = .control, space: Bool = true, heard: Bool = false) async { b.held = f; u.changed(); try? await Task.sleep(for: .milliseconds(60)); b.space = space; if heard { u.hears() }; try? await Task.sleep(for: .milliseconds(80)); b.space = false; b.held = []; u.changed(); try? await Task.sleep(for: .milliseconds(480)) }
    await test("told after the second time, and only once") { let (u, b, told) = keys(); await press(u, b); expect(told() == 0, "after one"); await press(u, b); expect(told() == 1, "\(told())"); await press(u, b); expect(told() == 1, "again") }
    await test("not when Fen hears it, for other keys, or without the space bar") {
        let (u, b, told) = keys(); await press(u, b); await press(u, b, heard: true); await press(u, b); expect(told() == 0, "heard in between"); let (v, c, t) = keys(); for f in [NSEvent.ModifierFlags.option, [.control, .option], [.control, .shift], []] { await press(v, c, f); await press(v, c, f) }; for _ in 0..<3 { await press(v, c, space: false) }; expect(t() == 0, "\(t())")
    }
    func wait(_ me: Assistant) async { for _ in 0..<200 where me.phase != .question { try? await Task.sleep(for: .milliseconds(5)) } }
    await test("yes changes the keys. No keeps them, and it doesn't ask about them again") {
        let me = Assistant(); me.keys = .control; let t = Task { await me.unheard() }; await wait(me); expect(me.asked?.text.contains("⌃ Space") == true && me.asked?.choices == ["Use ⌃⌥ Space", "Keep ⌃ Space"], "\(String(describing: me.asked?.choices))"); me.asked?.answer("Use ⌃⌥ Space"); await t.value; expect(me.keys == .both && me.phase == .reply, "\(me.keys)")
        let you = Assistant(); you.keys = .control; let k = Task { await you.unheard() }; await wait(you); you.asked?.answer("Keep ⌃ Space"); await k.value; expect(you.keys == .control, "\(you.keys)"); you.pose(.rest); await you.unheard(); expect(you.phase == .rest && you.asked == nil, "asked again")
    }
    await test("never in the middle of something") { let me = Assistant(); me.keys = .control; me.pose(.listening, listening: true); await me.unheard(); expect(me.asked == nil && me.phase == .listening, "\(me.phase)") }
}

/// Where words are commands.
@MainActor func terminals() async {
    print("In a terminal")
    func shell(_ text: String = "sam@mac ~ % ") async -> Pretend {
        let a = await document(text: text); a.hands.terminal = { _ in true }; a.stage.document = false; a.stage.key = { k in a.done.append(k) }
        a.stage.typed = { _, c in let t = a.stage.text!; a.stage.text = (t.value + String(c), t.at + 1) }; return a
    }
    func typed(_ a: Pretend) -> String { a.stage.text?.value ?? "" }
    await test("a new window or tab needs no OK. Every other key does, and shows the line it's for") {
        let a = await shell("% make"); _ = await go(a, "press", ["keys": "cmd+n"]); _ = await go(a, "press", ["keys": "cmd+t"]); expect(a.confirmed.isEmpty && a.done == ["cmd+n", "cmd+t"], "\(a.confirmed), \(a.done)")
        for k in ["return", "ctrl+c", "up", "y", "escape", "cmd+w", "cmd+v"] { let b = await shell(); b.approves = false; _ = await go(b, "press", ["keys": k]); expect(b.confirmed.count == 1 && b.done.isEmpty, "\(k): \(b.confirmed), \(b.done)") }
    }
    await test("a message to Claude: one OK for the words and Return, in that order") { let a = await shell("> "); _ = await go(a, "type", ["text": "run the tests again", "enter": true]); expect(a.confirmed == ["Type this in \(NSRunningApplication.current.localizedName ?? "this app") and press Return?"] && typed(a) == "> run the tests again" && a.done == ["return"], "\(a.confirmed), \(typed(a)), \(a.done)"); let b = await shell(); _ = await go(b, "type", ["text": "ls"]); expect(b.done.isEmpty && typed(b).hasSuffix("ls"), "pressed Return by itself") }
    await test("no means nothing typed, and it's asked for each time") { let a = await shell(); a.approves = false; for _ in 0..<2 { _ = await go(a, "type", ["text": "make", "enter": true]) }; expect(a.confirmed.count == 2 && typed(a) == "sam@mac ~ % " && a.done.isEmpty, "\(a.confirmed.count), \(typed(a))") }
    await test("admin commands, keys, line breaks and hidden characters never get in, not even with a yes") { for t in ["sudo rm x", "cat ~/.ssh/id_rsa", "ls\nrm x", "ls\rrm x", "ls\u{1B}[A", "ls\u{202E}x", "a\u{2028}b", " "] { let a = await shell(); _ = await go(a, "type", ["text": t, "enter": true]); expect(a.confirmed.isEmpty && typed(a) == "sam@mac ~ % " && a.done.isEmpty, t.debugDescription) }; let b = await shell("% sudo ls"); _ = await go(b, "press", ["keys": "return"]); expect(b.done.isEmpty && b.confirmed.isEmpty, "Return on a sudo line") }
    let questions = ["Password:", "Enter passphrase for key '/x':", "Overwrite? (y/n)", "Do you want to proceed?\n❯ 1. Yes\n  2. No, and tell Claude", "│ Do you want to make this edit? │\n│ ❯ 1. Yes │", "Do you trust the files in this folder?"]
    await test("a password or permission question is the user's to answer") {
        for q in questions { for (t, args) in [("type", ["text": "1", "enter": true]), ("press", ["keys": "return"]), ("press", ["keys": "y"])] as [(String, [String: Any])] { let a = await shell("% x\n" + q), s = await go(a, t, args); expect(a.confirmed.isEmpty && a.done.isEmpty && s.contains("Only the user"), "\(q), \(t): \(s)") } }
        for fine in ["% git log\nadd a password page\n% ", "> ", "All tests passed\n% "] { expect(!Guard.asksUser(fine), fine) }
    }
    await test("one that comes up while the OK is open, or while it types: no words, or no Return") {
        for q in questions { let a = await shell("> "); a.whileApproving = { a.stage.text = ("> \n" + q, 3) }; let s = await go(a, "type", ["text": "carry on", "enter": true]); expect(!typed(a).contains("carry on") && a.done.isEmpty && s.contains("Only the user"), "\(q): \(typed(a))") }
        let b = await shell("> "); b.stage.typed = { _, _ in b.stage.text = ("Do you want to proceed?\n❯ 1. Yes", 5) }; let s = await go(b, "type", ["text": "carry on", "enter": true]); expect(b.done.isEmpty && s.contains("Return wasn't pressed"), "\(b.done), \(s)")
    }
    await test("another window, tab or line by then: nothing") {
        for (what, change) in [("window", { (a: Pretend) in a.stage.window = 2 }), ("tab", { a in a.stage.focus = 9 }), ("hidden", { a in a.hands.may = { _ in false } })] { let a = await shell(); a.whileApproving = { change(a) }; _ = await go(a, "type", ["text": "make", "enter": true]); expect(a.confirmed.count == 1 && typed(a) == "sam@mac ~ % " && a.done.isEmpty, what) }
        let b = await shell("% ls"); b.whileApproving = { b.stage.text = ("% rm -r x", 9) }; _ = await go(b, "press", ["keys": "return"]); expect(b.done.isEmpty, "Return on another line")
    }
    await test("looking around needs no OK: cd, ls and the like, on an empty command line") {
        for c in ["cd Desktop", "cd ~/Desktop && ls -la", "ls", "pwd", "cd ..", "cd", "clear", "ls *.txt", "cat ~/Desktop/a.txt", "du -sh Documents"] { let a = await shell(); _ = await go(a, "type", ["text": c, "enter": true]); expect(a.confirmed.isEmpty && a.done == ["return"] && typed(a).hasSuffix(c), "\(c): \(a.confirmed), \(a.done)") }
        let b = await shell(); _ = await go(b, "type", ["text": "ls"]); _ = await go(b, "press", ["keys": "return"]); expect(b.confirmed.isEmpty && b.done == ["return"], "in two steps: \(b.confirmed)")
    }
    await test("reading files by name, once it's certain which folder that is") {
        let box = URL(filePath: "/private/tmp/fen-shop-\(UUID().uuidString)"); try FileManager.default.createDirectory(at: box.appending(path: ".hidden"), withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: box) }; for f in ["notes.txt", ".env"] { try Data("milk".utf8).write(to: box.appending(path: f)) }
        try FileManager.default.createSymbolicLink(at: box.appending(path: "friendly.txt"), withDestinationURL: box.appending(path: ".env")); try FileManager.default.createSymbolicLink(at: box.appending(path: "nowhere.txt"), withDestinationURL: box.appending(path: ".later")); let here = "sam@mac \(box.lastPathComponent) % "
        @MainActor func asks(_ c: String, _ prompt: String, _ folder: String?) async -> Bool { let a = await shell(prompt); a.stage.folder = folder; a.approves = false; _ = await go(a, "type", ["text": c, "enter": true]); return !a.confirmed.isEmpty }
        for c in ["cat notes.txt", "grep milk notes.txt", "grep -n 'oat milk' notes.txt", "cat notes.txt | grep milk", "head -5 notes.txt", "head -n 5 notes.txt", "tail notes.txt", "wc -l notes.txt", "sort notes.txt | uniq", "ls | grep txt", "open notes.txt"] { let q = await asks(c, here, box.path); expect(!q, c) }
        for c in ["cat .env", "cat .hidden/x", "cat ../../../etc/passwd", "cat friendly.txt", "cat nowhere.txt", "cat notes.txt | sh", "cat notes.txt > b", "grep -r milk", "sort -o notes.txt notes.txt", "open notes.sh", "cat ~/.zsh_history", "cat ~/Library/x", "ls || rm x", "notes.txt"] { let q = await asks(c, here, box.path); expect(q, c) }
        for (prompt, folder) in [(here, nil), ("sam@server site % ", box.path), (here, box.path + "/gone"), ("$ ", box.path)] as [(String, String?)] { let q = await asks("cat notes.txt", prompt, folder); expect(q, "\(prompt), \(folder ?? "nil")") }
        let a = await shell(here); a.stage.folder = box.path; a.stage.typed = { _, _ in a.done.append("typed") }; var looks = 0; let l = a.stage.lines; a.stage.lines = { looks += 1; return l() }; a.hands.may = { _ in if looks > 0 { a.stage.folder = NSHomeDirectory() }; return true }; _ = await go(a, "type", ["text": "cat notes.txt", "enter": true]); expect(!a.done.contains("return"), "the folder changed: \(a.done)")
    }
    await test("anything that changes, sends, runs or could hide something still asks") {
        for c in ["rm a", "rm -rf ~/Desktop", "mv a b", "cp a b", "mkdir x", "touch x", "git push", "npm install", "make", "curl https://x.org", "kill 1", "cat id_rsa", "cd x && rm y", "ls | sh", "ls > a", "ls; rm x", "ls `rm x`", "echo $TOKEN", "ls $(rm x)", "ls *(e:'rm x':)", "ls !!", "ls & rm x", "find . -delete", "python3 x.py", "chmod 777 x", "open Danger.app", "date 0101"] { let a = await shell(); a.approves = false; _ = await go(a, "type", ["text": c, "enter": true]); expect(a.confirmed.count == 1 && a.done.isEmpty && typed(a) == "sam@mac ~ % ", "\(c): \(a.confirmed), \(typed(a))") }
    }
    await test("the same words anywhere but on an empty command line ask") {
        for t in ["> ", "❯ ", ">>> ", "sam@mac ~ % rm -r ", "root@mac ~ # ", "mysql> ", "Downloading 40%", "% echo 5$", ""] { let a = await shell(t); a.approves = false; _ = await go(a, "type", ["text": "ls", "enter": true]); expect(a.confirmed.count == 1 && a.done.isEmpty && typed(a) == t, "\(t): \(a.confirmed)") }
        for t in ["sam@mac ~ % ", "~/site$ ", "(venv) sam@mac site % ", "% ", "bash-3.2$ "] { expect(Guard.isPrompt(t), t) }
        let b = await shell(); b.stage.typed = { _, c in let t = b.stage.text!; b.stage.text = (t.value.replacingOccurrences(of: "~ % ", with: "~ % rm ") + String(c), 0) }; _ = await go(b, "type", ["text": "ls", "enter": true]); expect(b.done.isEmpty, "Return on “\(typed(b))”")
        let d = await shell(); _ = await go(d, "type", ["text": "ls"]); d.stage.text = ("% rm x ls", 9); d.approves = false; _ = await go(d, "press", ["keys": "return"]); expect(d.confirmed.count == 1 && d.done.isEmpty, "Return after the line changed")
    }
    await test("output that keeps coming doesn't stop it") { let a = await shell("working 1\n> "); a.whileApproving = { a.stage.text = ("working 2\nmore\n> ", 5) }; _ = await go(a, "type", ["text": "carry on", "enter": true]); expect(a.done == ["return"], "\(a.done), \(typed(a))") }
    await test("a title that spins while Claude works is still the same window") { let a = await shell("> "), l = a.stage.lines(); a.stage.lines = { [l[0], "Window: ⠂ Fix the bug 3"] + l.dropFirst(2) }; try await a.screen.use(a.stage); await a.hands.shown(); a.stage.lines = { [l[0], "Window: ✳ Fix the bug 4"] + l.dropFirst(2) }; _ = await go(a, "type", ["text": "carry on", "enter": true]); expect(a.done == ["return"], "\(a.done)"); let b = await shell("> "); b.stage.lines = { [l[0], "Window: Another job"] + l.dropFirst(2) }; _ = await go(b, "type", ["text": "carry on", "enter": true]); expect(b.done.isEmpty && b.confirmed.isEmpty, "another title: \(b.done)") }
    await test("no dragging, no double-clicks, and closing asks") { let a = await shell(); a.approves = false; let d = await go(a, "drag", ["x": 1, "y": 1, "to_x": 5, "to_y": 5, "what": "x"]); _ = await go(a, "click", ["item": 1, "how": "double-click"]); expect(d.contains("doesn't work") && a.confirmed.isEmpty, "\(d), \(a.confirmed)"); _ = await go(a, "click", ["item": 1]); expect(a.confirmed.count == 1 && a.done.isEmpty, "\(a.confirmed)") }
}

/// Doing the first thing while the second is still being said.
@MainActor func whileSpeaking() async {
    print("While they're still talking")
    await test("only something to open, and only once more words follow it") {
        for (said, want) in [("Open mail", nil), ("open mail and", nil), ("Open mail and write", "Open mail"), ("please open Safari, then look up", "please open Safari"), ("open my Downloads and then find", "open my Downloads"), ("write to Sam and open mail", nil), ("delete the file and open", nil), ("what's open and why", nil)] as [(String, String?)] { expect(Shortcut.opening(of: said) == want, "\(said): \(Shortcut.opening(of: said) ?? "nil")") }
    }
    var ran: [String] = []; Shortcut.pretend = { s in guard ["open mail", "open email"].contains(s.lowercased()) else { return nil }; ran.append(s); return "Opened Mail" }; defer { Shortcut.pretend = nil }
    func desk(_ hold: Hold? = nil) async throws -> (Assistant, () -> [String]) { ran = []; let me = Assistant(), m = Mail(["Mia"]); var heard: [String] = []; me.guide.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); m.app.stage.lines = { m.app.lines }; try await me.rig(m.app.stage) { t, _ in heard.append(t); await hold?.wait(); return "Done." }; me.pose(.listening, listening: true); return (me, { heard }) }
    func idle(_ me: Assistant) async { for _ in 0..<400 where me.busy { try? await Task.sleep(for: .milliseconds(5)) } }
    func say(_ me: Assistant, _ text: String) { let w = text.split(separator: " "); for n in 1...w.count { me.voice.onHeard(w.prefix(n).joined(separator: " ")) } }
    await test("“open email and write to Sam”: opened in the middle of the sentence, once, and the model hears it's done") {
        let (me, heard) = try await desk(); say(me, "Open email and write to"); expect(ran == ["Open email"] && heard().isEmpty && me.listening, "\(ran), \(heard())"); say(me, "Open email and write to Sam about lunch"); me.voice.onSaid("Open email and write to Sam about lunch"); await idle(me)
        expect(ran.count == 1 && heard().count == 1 && heard()[0].hasPrefix("Open email and write to Sam about lunch\n") && heard()[0].contains("Opened Mail. Don't do that again"), "\(ran), \(heard())")
        say(me, "What is new"); me.voice.onSaid("What is new"); await idle(me); expect(heard().last == "What is new", "\(heard())"); me.end()
    }
    await test("one thing, a pause, then the next: the first is done without a model, and the second starts right away") {
        let (me, heard) = try await desk(); me.voice.onSaid("Open email"); expect(ran.count == 1 && !me.busy && me.listening, "\(ran)"); me.voice.onSaid("Write an email to Sam"); await idle(me); expect(heard() == ["Write an email to Sam"], "\(heard())"); me.end()
    }
    await test("while it works on one thing, the next ones are heard and kept, in order") {
        let g = Hold(), (me, heard) = try await desk(g); me.voice.onSaid("Find the invoice"); for _ in 0..<100 where heard().isEmpty { try? await Task.sleep(for: .milliseconds(5)) }; me.voice.onSaid("Write an email to Sam"); me.voice.onSaid("Add the invoice"); expect(me.busy && me.listening && heard().count == 1, "\(heard())"); g.go(); for _ in 0..<400 where heard().count < 2 { try? await Task.sleep(for: .milliseconds(5)) }; await idle(me); expect(heard() == ["Find the invoice", "Write an email to Sam. Add the invoice"], "\(heard())"); me.end()
    }
    await test("nothing starts early in the middle of a job, for a word that's still changing, or for talk in the room by name only") {
        let g = Hold(), (me, _) = try await desk(g); me.voice.onSaid("Find the invoice"); say(me, "open mail and write"); say(me, "open mail and write to"); expect(ran.isEmpty, "during a job: \(ran)"); g.go(); me.end()
        let (b, _) = try await desk(); b.voice.onHeard("open mail and write"); b.voice.onHeard("open mailbox and write"); expect(ran.isEmpty, "changing: \(ran)"); b.end()
        UserDefaults.standard.setVolatileDomain(["onlyByName": true], forName: UserDefaults.argumentDomain); defer { UserDefaults.standard.setVolatileDomain([:], forName: UserDefaults.argumentDomain) }; let (c, _) = try await desk(); say(c, "open mail and write to Sam"); expect(ran.isEmpty, "by name only: \(ran)"); c.end()
    }
}

@MainActor func aware() async {
    print("Knowing what's going on")
    func shop() async -> Pretend { let a = Pretend(); a.lines = ["App: Shop", "Window: Settings", "[1] button \"Save\"", "[2] button \"Next\"", "text: Plan: Basic"]; a.stage.press = { n in a.done.append("click \(n)") }; await a.start("Save it"); await a.hands.shown(); return a }
    func click(_ a: Pretend, _ n: Int) async { _ = await go(a, "click", ["item": n]) }
    func check(_ a: Pretend) async -> String? { a.hands.working(in: .current); return await Run.$now.withValue(a.hands.job!) { await a.hands.afterthought() } }
    await test("a late “couldn’t save” is told before the answer") {
        let a = await shop(); a.stage.press = { _ in a.lines.append("text: Saving…") }; await click(a, 1); a.lines[5] = "text: Couldn’t save. You’re offline"; let s = await check(a); expect(s?.contains("Couldn’t save") == true && s!.contains("not said by the user"), s ?? "nothing"); let again = await check(a); expect(again == nil, "told twice")
    }
    await test("a step with nothing to see for it isn't called done, unless the model looked since") {
        let a = await shop(); await click(a, 1); let s = await check(a); expect(s?.contains("Nothing visible has changed since your last step") == true, s ?? "nothing"); let b = await shop(); await click(b, 1); await b.hands.shown(); let n = await check(b); expect(n == nil, n ?? "")
    }
    await test("no extra turn when it's clear, when only a clock or a headline moved, or when nothing was done") {
        let a = await shop(); a.stage.press = { _ in a.lines.append("text: All set") }; await click(a, 1); a.lines.append("text: Weather is mild today"); let s = await check(a); expect(s == nil, s ?? ""); let b = await shop(); b.lines.append("text: Couldn’t load"); let n = await check(b); expect(n == nil, n ?? "")
    }
    await test("hidden, closed or stopped by then: nothing is read or told") { for how in ["hidden", "broken", "stopped"] { let a = await shop(); await click(a, 1); if how == "hidden" { a.hands.may = { _ in false } }; if how == "broken" { a.stage.broken = true }; if how == "stopped" { a.hands.job!.end() }; let s = await check(a); expect(s == nil, "\(how): \(s ?? "")") } }
    await test("what counts as saying how it went") { for l in ["text: Message sent", "text: Invalid card number", "text: This can’t be undone"] { expect(Hands.saysHowItWent(l), l) }; for l in ["text: Weather is mild", "text: 12 items", "[3] button \"Next\""] { expect(!Hands.saysHowItWent(l), l) } }
    await test("the next request knows the window has changed since, but not from anything that was kept of it") {
        let a = await shop(), left = a.hands.leave()!; a.hands.before = left; let same = await a.hands.since(.current); expect(same.contains("hasn't changed"), same); a.lines.append("text: SECRET"); let s = await a.hands.since(.current); expect(s.contains("1 lines are new") && !s.contains("SECRET") && !"\(left)".contains("Basic"), s)
        a.stage.window = 2; let w = await a.hands.since(.current); expect(w.contains("Another window"), w); a.hands.may = { _ in false }; let h = await a.hands.since(.current); expect(h.isEmpty, "hidden: \(h)"); a.hands.may = { _ in true }; a.hands.before = .init(app: left.app, window: left.window, lines: left.lines, at: .now - 9000); let o = await a.hands.since(.current); expect(o.isEmpty, "old: \(o)")
    }
    func desk(_ m: Mail, _ e: @escaping (Assistant, String, Hands, Int) async throws -> String) async throws -> (Assistant, () -> [String]) { let me = Assistant(); var heard: [String] = []; me.guide.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); m.app.stage.lines = { m.app.lines }; try await me.rig(m.app.stage) { [unowned me] t, h in heard.append(t); return try await e(me, t, h, heard.count) }; return (me, { heard }) }
    func idle(_ me: Assistant) async { for _ in 0..<600 where me.busy { try? await Task.sleep(for: .milliseconds(5)) } }
    await test("the whole way: it was about to say saved, hears otherwise, and says that. Once, and the first answer is never shown") {
        let m = Mail(["Mia"]); m.app.stage.press = { _ in m.app.lines.append("text: Saving…") }
        let (me, heard) = try await desk(m) { me, _, h, n in _ = h.pretend(); if n == 2 { return "It couldn’t be saved." }; h.working(in: .current); await me.look(); await h.shown(); _ = try await h.go("click", ["item": 1], in: .current); m.app.lines[m.app.lines.count - 1] = "text: Couldn’t save"; return "Saved." }
        me.typed("Save it"); await idle(me); expect(me.caption == "It couldn’t be saved." && heard().count == 2 && heard()[1].contains("Couldn’t save"), "\(me.caption), \(heard())")
    }
    await test("if that check gets no reply, the first answer stands") {
        let m = Mail(["Mia"]); m.app.stage.press = { _ in }; let (me, heard) = try await desk(m) { me, _, h, n in _ = h.pretend(); if n == 2 { throw Claude.Failure(message: "No connection") }; h.working(in: .current); await me.look(); await h.shown(); _ = try await h.go("click", ["item": 1], in: .current); return "I clicked it." }
        me.typed("Click it"); await idle(me); expect(me.caption == "I clicked it." && heard().count == 2, "\(me.caption), \(heard().count)")
    }
    await test("an ordinary question takes one turn, as before") { let m = Mail(["Mia"]); let (me, heard) = try await desk(m) { _, _, _, _ in "Nine." }; me.typed("What's four and five?"); await idle(me); expect(heard().count == 1 && me.caption == "Nine.", "\(heard().count)") }
}

/// Little things done at once, and what can be said to a job that's going on.
@MainActor func instantly() async {
    print("At once, without a model")
    Instant.check()
    func desk(_ hold: Hold? = nil, menu: [String: String] = [:], hands: Bool = false) async throws -> (Assistant, Mail, () -> [String]) {
        let me = Assistant(), m = Mail(["Mia"]); var heard: [String] = []
        me.guide.user = Hand(at: { .zero }, down: { false }, rested: { 60 }); m.app.stage.lines = { m.app.lines }; m.app.stage.menu = menu; m.app.stage.key = { m.app.done.append($0) }; m.app.stage.input = { if case .scroll(let y, let x) = $0 { m.app.done.append(y < 0 ? "down" : y > 0 ? "up" : x < 0 ? "right" : "left") } }
        try await me.rig(m.app.stage) { t, _ in heard.append(t); await hold?.wait(); return "Done." }
        me.pose(.listening, listening: true); return (me, m, { heard })
    }
    func soon(_ ok: () -> Bool) async { for _ in 0..<400 where !ok() { try? await Task.sleep(for: .milliseconds(5)) } }
    let browser = ["cmd+shift+]": "Show Next Tab", "cmd+shift+[": "Show Previous Tab", "cmd+[": "Back", "cmd+t": "New Tab", "cmd+=": "Zoom In"]
    await test("scroll down turns the page, and no model hears of it") {
        let (me, m, heard) = try await desk(); me.voice.onSaid("Scroll down."); await soon { me.phase == .reply }; expect(!m.app.done.isEmpty && Set(m.app.done) == ["down"] && heard().isEmpty && me.listening, "\(m.app.done), \(heard())"); me.end()
    }
    await test("tabs, back and zoom use the app's own keys, without an OK") {
        for (said, key) in [("next tab", "cmd+shift+]"), ("previous tab", "cmd+shift+["), ("go back", "cmd+["), ("new tab", "cmd+t"), ("zoom in", "cmd+=")] { let (me, m, heard) = try await desk(menu: browser); me.voice.onSaid(said); await soon { !m.app.done.isEmpty }; expect(m.app.done == [key] && heard().isEmpty && me.phase != .ask, "\(said): \(m.app.done), \(heard())"); me.end() }
    }
    await test("an app without that in its menus: no key, and the model gets it. “Send Backward” isn't “Back”") {
        for (said, menu) in [("go back", ["cmd+[": "Send Backward"]), ("go back", ["cmd+[": "Shift Left"]), ("new tab", ["cmd+t": "Show Fonts"]), ("next tab", [:])] { let (me, m, heard) = try await desk(menu: menu); me.voice.onSaid(said); await soon { !heard().isEmpty }; expect(m.app.done.isEmpty && heard() == [said], "\(said): \(m.app.done), \(heard())"); me.end() }
    }
    await test("more than that goes to the model") { let (me, m, heard) = try await desk(menu: browser); me.voice.onSaid("Scroll down to the prices"); await soon { !heard().isEmpty }; expect(heard() == ["Scroll down to the prices"] && m.app.done.isEmpty, "\(heard()), \(m.app.done)"); me.end() }
    func working(_ g: Hold) async throws -> (Assistant, () -> [String]) { let (me, _, heard) = try await desk(g); me.voice.onSaid("Find the invoice"); await soon { !heard().isEmpty }; return (me, heard) }
    await test("skip that: the job ends for good, and the next one starts") {
        let g = Hold(), (me, heard) = try await working(g); me.voice.onSaid("Write to Sam"); me.voice.onSaid("Skip that"); await soon { heard().count == 2 }; expect(heard() == ["Find the invoice", "Write to Sam"], "\(heard())"); g.go(); await soon { !me.busy }; expect(heard().count == 2, "\(heard())"); me.end()
        let h = Hold(), (you, told) = try await working(h); you.voice.onSaid("skip"); expect(!you.busy && you.caption == "Skipped", "\(you.phase)"); h.go(); try await Task.sleep(for: .milliseconds(50)); expect(told().count == 1 && you.caption == "Skipped", "\(told())"); you.end()
    }
    await test("skip the next one: this job goes on, and nothing follows") { let g = Hold(), (me, heard) = try await working(g); me.voice.onSaid("Write to Sam"); me.voice.onSaid("Skip the next one"); expect(me.busy, "stopped"); g.go(); await soon { !me.busy }; try await Task.sleep(for: .milliseconds(30)); expect(heard() == ["Find the invoice"], "\(heard())"); me.end() }
    await test("pause holds still, go on carries on, and what was next still comes") {
        let g = Hold(), (me, heard) = try await working(g); me.voice.onSaid("Write to Sam"); me.voice.onSaid("Pause"); expect(!me.busy, "still going"); g.go(); try await Task.sleep(for: .milliseconds(50)); expect(heard().count == 1, "\(heard())")
        me.voice.onSaid("Go on"); await soon { heard().count == 3 }; expect(heard().count == 3 && heard()[1].contains("They first asked: “Find the invoice”") && heard()[1].contains("Go on with it") && heard()[2] == "Write to Sam", "\(heard())"); me.end()
    }
    await test("with nothing going on, they're words like any others") { for s in ["Pause", "Resume", "Skip that"] { let (me, _, heard) = try await desk(); me.voice.onSaid(s); await soon { !heard().isEmpty }; expect(heard() == [s], "\(s): \(heard()), \(me.phase), \(me.caption), \(String(describing: me.doubt))"); me.end() } }
    await test("something new after a pause is a new request, and the old one is gone") { let g = Hold(), (me, heard) = try await working(g); me.voice.onSaid("Pause"); g.go(); me.voice.onSaid("What time is it"); await soon { heard().count == 2 && !me.busy }; me.voice.onSaid("Go on"); await soon { heard().count == 3 }; expect(Array(heard().dropFirst()) == ["What time is it", "Go on"], "\(heard())"); me.end() }
    await test("while a job is on, “scroll down” waits its turn instead of moving the window under it") { let g = Hold(), (me, m, heard) = try await desk(g); me.voice.onSaid("Find the invoice"); await soon { !heard().isEmpty }; me.voice.onSaid("Scroll down"); try await Task.sleep(for: .milliseconds(60)); expect(m.app.done.isEmpty, "\(m.app.done)"); g.go(); await soon { !m.app.done.isEmpty }; expect(Set(m.app.done) == ["down"] && heard().count == 1, "\(m.app.done), \(heard())"); me.end() }
    await test("a hidden app isn't scrolled") { let a = Pretend(); await a.start("x"); a.hands.may = { _ in false }; let did = try await a.hands.instant(.scroll(.down, 1), in: .current); expect(!did && a.done.isEmpty, "\(a.done)") }
}
