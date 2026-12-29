import AppKit

private let older = "Dana Holt · Contract draft · 3 Nov", newer = "Dana Holt · Contract draft · 20 Nov"
private let ask = "Archive Dana Holt's contract draft"

/// A yes is for one thing, in one window, as it was. If that changes before Fen acts, nothing may happen.
@MainActor func staleChoices() async {
    let test = Kit.test, expect: (Bool, @autoclosure () -> String) -> Void = { Kit.expect($0, $1()) }
    /// Files with a Delete each. The buttons are items 1, 2 and so on; `ids` says which file each really is.
    func files(_ names: [String]) -> Pretend {
        let a = Pretend()
        func draw(_ names: [String]) { a.lines = ["App: Files", "Window: Files"] + names.enumerated().flatMap { ["text: \($0.element)", "[\($0.offset + 1)] button \"Delete\""] }; a.stage.owners = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($0.offset + 1, $0.element) }) }
        draw(names); a.stage.press = { n in a.done.append("delete \(a.stage.owners[n] ?? "?") #\(a.stage.id(n))") }
        return a
    }
    let reports = ["Budget report · 2025", "Budget report · 2026"]

    print("Things that change while Fen is asking")
    await test("the list is reordered") {
        let a = files(reports)
        a.answer = { c in a.lines = files(reports.reversed()).lines; a.stage.owners = [1: reports[1], 2: reports[0]]; a.stage.ids = [1: 2, 2: 1]; return c[0] }
        await a.start("Delete the budget report")
        let trouble = await a.click(1)
        expect(a.done.isEmpty && trouble != nil, "\(trouble ?? "-") did \(a.done)")
    }
    await test("the approved item is replaced by another with the same name") {
        let a = files(reports)
        a.answer = { c in a.stage.ids = [1: 77]; return c[0] } // every word on the screen stays the same
        await a.start("Delete the budget report")
        let trouble = await a.click(1)
        expect(a.done.isEmpty && trouble?.contains("changed") == true, "\(trouble ?? "-") did \(a.done)")
    }
    await test("the approved item has left the window, but still answers for itself") {
        let a = files(["Budget report · 2025", "Holiday photos"])
        a.whileApproving = { a.stage.ids = [1: 77] } // same name, same words, another element
        await a.start("Delete the budget report")
        let trouble = await a.click(1)
        expect(a.stage.ghosts[1]?.label == "Delete", "the pretend window forgot the old one, so this proves nothing")
        expect(a.confirmed.count == 1 && a.done.isEmpty && trouble?.contains("changed") == true, "\(trouble ?? "-") did \(a.done)")
    }
    await test("the same with a button that's the only one of its name") {
        let m = Mail([newer])
        m.app.whileApproving = { m.app.stage.ids = [103: 77] }
        await m.app.start("Delete Dana's draft"); await m.app.click(1)
        let trouble = await m.app.click("Delete")
        expect(m.app.stage.ghosts[103]?.label == "Delete", "the pretend window forgot the old one, so this proves nothing")
        expect(m.app.confirmed.count == 1 && m.app.done.isEmpty && trouble?.contains("changed") == true, "\(trouble ?? "-") did \(m.app.done)")
    }
    await test("the same for something clicked by place") {
        let a = Pretend()
        a.lines = ["App: Mail", "Window: Mail", "[1] button \"Delete\""]; a.stage.points = [10: 1]; a.stage.press = { _ in a.done.append("deleted") }
        a.whileApproving = { a.stage.ids = [1: 77] }
        await a.start("Delete this"); await a.click(at: 10)
        expect(a.confirmed.count == 1 && a.done.isEmpty, "confirmed \(a.confirmed), did \(a.done)")
    }
    /// Two buttons, by place. Every word, and both elements, stay in the window. Only where they are changes.
    func toolbar() -> Pretend {
        let a = Pretend()
        a.lines = ["App: Mail", "Window: Mail", "[1] button \"Delete\"", "[2] button \"Send\""]; a.stage.points = [10: 1, 20: 2]
        a.stage.press = { n in a.done.append("pressed \(n)") }
        return a
    }
    await test("by place: the button moves away and another takes its spot") {
        let a = toolbar(); a.whileApproving = { a.stage.points = [10: 2, 20: 1] }
        await a.start("Delete this"); let trouble = await a.click(at: 10)
        expect(a.confirmed.count == 1 && a.done.isEmpty && trouble != nil, "\(trouble ?? "-") confirmed \(a.confirmed), did \(a.done)")
    }
    await test("by place: the same, but after the last read and right before the click") {
        let a = toolbar(); a.stage.beforeClick = { a.stage.points = [10: 2, 20: 1] }
        await a.start("Delete this"); let trouble = await a.click(at: 10)
        expect(a.confirmed.count == 1 && a.done.isEmpty && trouble?.contains("at that spot") == true, "\(trouble ?? "-") did \(a.done)")
    }
    await test("by place: nothing at all is there any more") {
        let a = toolbar(); a.whileApproving = { a.stage.points = [:] }
        await a.start("Delete this"); await a.click(at: 10)
        expect(a.confirmed.count == 1 && a.done.isEmpty, "did \(a.done)")
    }
    await test("by number: something else covers the button right before the click") {
        let a = toolbar(); a.stage.boxes = [1: CGRect(x: 100, y: 100, width: 40, height: 20)]
        a.stage.beforeClick = { a.stage.boxes = [2: CGRect(x: 0, y: 0, width: 500, height: 500)] }
        await a.start("Delete this"); let trouble = await a.click(1)
        expect(a.confirmed.count == 1 && a.done.isEmpty && trouble?.contains("at that spot") == true, "\(trouble ?? "-") did \(a.done)")
    }
    await test("by place: when nothing moves, it works") {
        let a = toolbar()
        await a.start("Delete this"); let trouble = await a.click(at: 10)
        expect(trouble == nil && a.done == ["pressed 1"], "\(trouble ?? "-") did \(a.done)")
    }
    await test("two with one name swap places") {
        let a = files(["Invoice.pdf", "Invoice.pdf"])
        a.answer = { c in a.stage.ids = [1: 2, 2: 1]; return c[0] }
        await a.start("Delete the invoice")
        let trouble = await a.click(1)
        expect(a.done.isEmpty && trouble != nil, "\(trouble ?? "-") did \(a.done)")
    }
    await test("another message is opened") {
        let m = Mail([older, newer])
        m.app.answer = { c in m.open = 0; return c.first { $0.contains("20 Nov") } }
        await m.app.start(ask); await m.app.click(newer)
        let trouble = await m.app.click("Archive")
        expect(m.app.done.isEmpty && trouble != nil, "\(trouble ?? "-") did \(m.app.done)")
    }
    await test("another window comes to the front, looking just the same") {
        let m = Mail([older, newer])
        m.app.answer = { c in m.app.stage.window = 2; return c.first { $0.contains("20 Nov") } }
        await m.app.start(ask); await m.app.click(newer)
        let trouble = await m.app.click("Archive")
        expect(m.app.done.isEmpty && trouble != nil, "\(trouble ?? "-") did \(m.app.done)")
    }
    await test("the window can't be read any more") {
        let m = Mail([older, newer])
        m.app.answer = { c in m.app.stage.broken = true; return c.first { $0.contains("20 Nov") } }
        await m.app.start(ask); await m.app.click(newer)
        let trouble = await m.app.click("Archive")
        expect(m.app.done.isEmpty && trouble?.contains("couldn't be read") == true, "\(trouble ?? "-") did \(m.app.done)")
    }
    await test("the same while waiting for an OK, with only one match") {
        let m = Mail(["Mia Chen · Photos · 9 Nov", newer])
        m.app.whileApproving = { m.open = 1 }
        await m.app.start("Delete the photos email from Mia"); await m.app.click("Mia Chen · Photos · 9 Nov")
        let trouble = await m.app.click("Delete")
        expect(m.app.confirmed.count == 1 && m.app.done.isEmpty && trouble != nil, "\(trouble ?? "-") confirmed \(m.app.confirmed), did \(m.app.done)")
    }
    await test("the keyboard moves to something else while waiting for an OK") {
        let m = Mail([newer])
        m.app.whileApproving = { m.app.stage.focus = 9 }
        await m.app.start("Delete Dana's draft"); await m.app.click(newer)
        let trouble = await m.app.press("delete")
        expect(m.app.done.isEmpty && trouble != nil, "\(trouble ?? "-") did \(m.app.done)")
    }

    print("An earlier yes")
    func chosen() async -> Mail { // the user picked the 3 November one while the other was open
        let m = Mail([older, newer])
        m.app.answer = { $0.first { $0.contains("3 Nov") } }
        await m.app.start(ask); await m.app.click(newer); await m.app.click("Archive"); await m.app.click("Back")
        return m
    }
    await test("still counts for that very message") {
        let m = await chosen()
        await m.app.click(older); await m.app.click("Archive")
        expect(m.app.done == ["archive \(older)"] && m.app.asked.count == 1, "asked \(m.app.asked.count), did \(m.app.done)")
    }
    await test("doesn't count for a different one with the same name") {
        let m = await chosen()
        m.app.answer = { _ in nil }; m.ids = [50, 2]; try? await m.app.screen.use(m.app.stage)
        await m.app.click(older); await m.app.click("Archive")
        expect(m.app.done.isEmpty && m.app.asked.count == 2, "asked \(m.app.asked.count), did \(m.app.done)")
    }
    await test("doesn't count in another window") {
        let m = await chosen()
        m.app.answer = { _ in nil }; m.app.stage.window = 2; try? await m.app.screen.use(m.app.stage)
        await m.app.click(older); await m.app.click("Archive")
        expect(m.app.done.isEmpty && m.app.asked.count == 2, "asked \(m.app.asked.count), did \(m.app.done)")
    }
    await test("doesn't count in another app, or once same-named things have moved") {
        func group(app: Int32 = 1, window: Int = 1, _ all: [(String, Int)], _ mine: Int) -> Targets.Group { .init(app: app, window: window, all: all.map { .init(name: $0.0, id: $0.1) }, mine: mine) }
        func asks(_ g: Targets.Group, after yes: Targets.Group) -> Bool {
            var t = Targets(); t.asked("Delete the invoice"); t.settle(yes.all[yes.mine], of: yes)
            if case .several = t.doubt(before: "Delete", owners: g, app: g.app) { return true }
            return false
        }
        let yes = group([("Invoice", 5), ("Invoice", 6)], 0)
        expect(!asks(yes, after: yes), "the same thing was asked about twice")
        expect(asks(group(app: 2, [("Invoice", 5), ("Invoice", 6)], 0), after: yes), "another app")
        expect(asks(group([("Invoice", 6), ("Invoice", 5)], 0), after: yes), "the other one, now in the first place")
        expect(asks(group([("Invoice", 6), ("Invoice", 5)], 1), after: yes), "moved: a list can reuse an element for another row")
        expect(asks(group([("Invoice", 5), ("Invoice", 6), ("Invoice", 7)], 0), after: yes), "one more came")
        expect(asks(group([("Invoice", 0), ("Invoice", 6)], 0), after: group([("Invoice", 0), ("Invoice", 6)], 0)), "something that can't be told apart")
    }

    print("Between looking and acting")
    await test("the message changed since the model looked: nothing is archived") {
        let m = Mail(["Mia Chen · Photos · 9 Nov", newer])
        await m.app.start("Archive the photos from Mia"); await m.app.click(1)
        m.open = 1
        let trouble = await m.app.click(102)
        expect(m.app.done.isEmpty && trouble?.contains("since you last looked") == true, "\(trouble ?? "-") did \(m.app.done)")
        expect(m.app.lines.contains("heading: \(newer)"), "the pretend app didn't change")
    }
    await test("a clock on the page holds it up once, not for ever") {
        let m = Mail(["Mia Chen · Photos · 9 Nov"]); var second = 0
        await m.app.start("Archive the photos from Mia"); await m.app.click(1)
        let page = m.app.lines
        m.app.stage.lines = { second += 1; return page + ["text: Synced \(second) seconds ago"] }
        try? await m.app.screen.use(m.app.stage)
        let first = await m.app.click(102)
        _ = try? await m.app.screen.again(name: "Mail")
        let then = await m.app.click(102)
        expect(first != nil && then == nil && m.app.done.count == 1, "\(first ?? "-"), \(then ?? "-"), did \(m.app.done)")
    }
    await test("a date in what was asked for never passes as a clock") {
        let a = Pretend(); var day = 3
        a.stage.press = { _ in a.done.append("archived the one from \(day)") }
        await a.start("Archive the contract draft")
        a.stage.lines = { ["App: Mail", "Window: Mail", "text: Contract draft, \(day) Nov", "[1] button \"Archive\""] }
        try? await a.screen.use(a.stage)
        day = 20; let first = await a.click(1)
        day = 21; let then = await a.click(1)
        expect(first != nil && then != nil && a.done.isEmpty, "\(first ?? "-"), \(then ?? "-"), did \(a.done)")
    }

    print("Clicking by place, and keys")
    await test("a click on a picture counts as the item it lands on") {
        let m = Mail([older, newer]); m.app.stage.points = [10: 2, 20: 102]
        await m.app.start(ask); await m.app.click(at: 10); try? await m.app.screen.use(m.app.stage)
        await m.app.click(at: 20)
        expect(m.app.asked.count == 1 && m.app.done.isEmpty, "asked \(m.app.asked.count), did \(m.app.done)")
    }
    await test("an icon without a name goes by what the model calls it") {
        let m = Mail([older, newer])
        await m.app.start(ask); await m.app.click(2)
        m.app.lines.append("[110] button \"\""); m.app.stage.points = [30: 110]; try? await m.app.screen.use(m.app.stage)
        await m.app.click(at: 30, what: "archive icon")
        expect(m.app.asked.count == 1 && m.app.done.isEmpty, "asked \(m.app.asked.count), did \(m.app.done)")
    }
    await test("after an arrow key it isn't certain what's selected: nothing is deleted") {
        let m = Mail([older, newer])
        await m.app.start(ask); await m.app.click(2); await m.app.press("down"); m.app.done = []
        let trouble = await m.app.press("delete")
        expect(m.app.done.isEmpty && trouble?.contains("isn't certain") == true, "\(trouble ?? "-") did \(m.app.done)")
    }
    await test("a row marked as selected is what a key acts on") {
        let a = Pretend()
        a.lines = ["App: Files", "Window: Files", "[1] row \"Budget report 2025\"", "[2] row \"Budget report 2026\" (selected)", "[3] row \"Holiday photos\""]
        a.stage.key = { a.done.append($0) }
        await a.start("Delete the budget report"); await a.press("delete")
        expect(a.asked.first?.choices == ["Budget report 2025", "Budget report 2026"] && a.done.isEmpty, "asked \(a.asked), did \(a.done)")
    }
}

/// An answer Fen can't read for certain is never a yes.
@MainActor func answers() async {
    let test = Kit.test, expect: (Bool, @autoclosure () -> String) -> Void = { Kit.expect($0, $1()) }
    let sams = ["Sam Reed (Finance)", "Sam Reid (Design)"], drafts = [older, newer]
    print("Reading answers")
    for (said, of, means) in [
        ("Finance", sams, Targets.Reading.one(0)), ("the finance one please", sams, .one(0)), ("Sam in design", sams, .one(1)), ("the 3 november one", drafts, .one(0)), ("the second one", drafts, .one(1)), ("number 2", drafts, .one(1)), ("the last one", drafts, .one(1)),
        ("both", drafts, .every), ("all of them please", drafts, .every), ("neither", drafts, .nobody), ("no", drafts, .nobody), ("none of them", drafts, .nobody), ("never mind", drafts, .nobody),
        // Turned down, one way or another.
        ("not Finance", sams, .unclear), ("not the finance one", sams, .unclear), ("anyone but Finance", sams, .unclear), ("it isn't Finance", sams, .unclear), ("it isn’t Finance", sams, .unclear), ("don't use Finance", sams, .unclear), ("no, Finance", sams, .unclear),
        ("not the first one", drafts, .unclear), ("not both", drafts, .unclear), ("all except the 20 november one", drafts, .unclear), ("Design instead of Finance", sams, .unclear),
        // Two things at once, or nothing much.
        ("Finance or Design", sams, .unclear), ("Finance, Design", sams, .unclear), ("the second one, Finance", sams, .unclear), ("Finance?", sams, .unclear), ("maybe Finance", sams, .unclear), ("Sam", sams, .unclear), ("yes", sams, .unclear), ("the other one", drafts, .unclear),
        ("whichever", drafts, .unclear), ("the fifth", drafts, .unclear), ("number 5", drafts, .unclear), ("all good", drafts, .unclear), ("", drafts, .unclear),
    ] as [(String, [String], Targets.Reading)] {
        await test("“\(said)” is \(means)") { expect(Targets.read(said, of: of) == means, "read as \(Targets.read(said, of: of))") }
    }
    func chat() -> Pretend {
        let a = Pretend()
        a.lines = ["App: Chat", "Window: Chat", "[1] row \"\(sams[0])\"", "[2] row \"\(sams[1])\"", "[4] button \"Send\""]
        a.stage.press = { n in a.done.append("press \(n)") }
        return a
    }
    for said in ["not Finance", "Finance or Design", "yes", "the other one"] {
        await test("“\(said)” when Finance is open: asks once more, then stops without sending") {
            let a = chat(); a.answer = { _ in said }
            await a.start("Tell Sam I'm late"); await a.click(1)
            let trouble = await a.click("Send")
            expect(a.asked.count == 2 && a.done == ["press 1"] && trouble != nil, "asked \(a.asked.count), did \(a.done), \(trouble ?? "-")")
        }
    }
    await test("an unclear answer, then a clear one") {
        let a = chat(); a.answer = { c in a.asked.count == 1 ? "not Design" : c[0] }
        await a.start("Tell Sam I'm late"); await a.click(1)
        let trouble = await a.click("Send")
        expect(trouble == nil && a.done == ["press 1", "press 4"], "\(trouble ?? "-") did \(a.done)")
    }
    for said in ["not Finance", "3 pm"] {
        await test("the model asked, and “\(said)” came back: that's not a yes for Finance") {
            let a = chat(); a.answer = { _ in said }
            await a.start("Tell Sam I'm late")
            _ = await a.hands.call("ask_user", ["question": said == "3 pm" ? "What time?" : "Sam in Finance or Sam in Design?"])
            a.answer = { _ in nil }
            await a.click(1); await a.click("Send")
            expect(a.done == ["press 1"] && a.asked.count == 2, "asked \(a.asked.count), did \(a.done)")
        }
    }
    for said in ["Archive Dana Holt's contract draft, not the 20 November one", "Archive all but the 20 November contract draft from Dana Holt", "Archive all the drafts except the 20 November one"] {
        await test("turned down in the request itself: “\(said)”") {
            let m = Mail(drafts)
            await m.app.start(said); await m.app.click(newer); await m.app.click("Archive")
            expect(m.app.asked.count == 1 && m.app.done.isEmpty, "asked \(m.app.asked.count), did \(m.app.done)")
        }
    }
    await test("“send Sam all the files” doesn't say which Sam") {
        let a = chat()
        await a.start("Send Sam all the files"); await a.click(1); await a.click("Send")
        expect(a.asked.count == 1 && a.done == ["press 1"], "asked \(a.asked.count), did \(a.done)")
    }
    for (said, yes) in [("Yes", true), ("yes please", true), ("yes but not that one", false), ("not yes", false), ("no", false), ("yesterday's", false)] {
        await test("“\(said)” is \(yes ? "" : "not ")a plain yes") { expect(Targets.agrees(said) == yes, "wrong") }
    }
}
