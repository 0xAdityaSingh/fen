import AppKit

private let older = "Dana Holt · Contract draft · 3 Nov", newer = "Dana Holt · Contract draft · 20 Nov", signed = "Dana Holt · Contract draft (signed) · 21 Nov"
private let inbox = ["Priya Nair · Lunch · 2 Nov", older, "Dana Holm · Contract draft (signed) · 24 Nov", newer, signed, "Mia Chen · Photos · 9 Nov"]
private let request = "Star the signed contract from Dana Holt and archive her unsigned draft of it."

/// The bug: Dana has two drafts. Models opened one and archived it without asking.
@MainActor func ambiguousTargets() async {
    let test = Kit.test, expect: (Bool, @autoclosure () -> String) -> Void = { Kit.expect($0, $1()) }
    print("More than one thing fits")
    await test("two matching drafts: asks which before archiving, and guesses nothing") {
        let m = Mail(inbox)
        await m.app.start(request)
        // Exactly what the models did.
        await m.app.click(signed); await m.app.click("Star"); await m.app.click("Back"); await m.app.click(newer)
        let trouble = await m.app.click("Archive")
        expect(m.app.asked.count == 1, "asked \(m.app.asked.count) times")
        expect(Set(m.app.asked.first?.choices ?? []) == [older, newer], "offered \(m.app.asked.first?.choices ?? [])")
        expect(m.app.done == ["star \(signed)"], "did \(m.app.done)")
        expect(trouble != nil, "the model wasn't told that nothing was archived")
    }
    await test("the user picks the one that's open: it goes ahead, and asks only once") {
        let m = Mail(inbox)
        m.app.answer = { $0.first { $0.contains("20 Nov") } }
        await m.app.start("Archive Dana Holt's unsigned contract draft")
        await m.app.click(newer)
        let trouble = await m.app.click("Archive")
        expect(trouble == nil && m.app.done == ["archive \(newer)"] && m.app.asked.count == 1, "\(trouble ?? "-") did \(m.app.done), asked \(m.app.asked.count)")
    }
    await test("the user picks the other one: this one is left alone, and the other can then be archived") {
        let m = Mail(inbox)
        m.app.answer = { $0.first { $0.contains("3 Nov") } }
        await m.app.start("Archive Dana Holt's unsigned contract draft")
        await m.app.click(newer)
        let trouble = await m.app.click("Archive")
        expect(m.app.done.isEmpty && trouble?.contains("3 Nov") == true, "\(trouble ?? "-") did \(m.app.done)")
        await m.app.click("Back"); await m.app.click(older)
        let second = await m.app.click("Archive")
        expect(second == nil && m.app.done == ["archive \(older)"] && m.app.asked.count == 1, "\(second ?? "-") did \(m.app.done), asked \(m.app.asked.count)")
    }
    for button in ["Delete", "Reply"] {
        await test("two matching drafts, \(button.lowercased()): asks which first") {
            let m = Mail(inbox)
            await m.app.start("\(button) Dana Holt's unsigned contract draft")
            await m.app.click(newer); await m.app.click(button)
            expect(m.app.asked.count == 1 && m.app.done.isEmpty, "asked \(m.app.asked.count), did \(m.app.done)")
        }
    }
    await test("the Delete key asks too") {
        let m = Mail(inbox)
        await m.app.start("Delete Dana Holt's unsigned contract draft")
        await m.app.click(newer); await m.app.press("delete")
        expect(m.app.asked.count == 1 && m.app.done.isEmpty, "asked \(m.app.asked.count), did \(m.app.done)")
    }
    await test("a shortcut the app's menu calls Archive asks too") {
        let m = Mail(inbox)
        m.app.stage.menu = ["ctrl+cmd+a": "Archive", "cmd+ctrl+a": "Archive"]
        await m.app.start("Archive Dana Holt's unsigned contract draft")
        await m.app.click(newer); await m.app.press("cmd+ctrl+a")
        expect(m.app.asked.count == 1 && m.app.done.isEmpty, "asked \(m.app.asked.count), did \(m.app.done)")
    }
    await test("several steps in one go stop at the doubtful one") {
        let m = Mail(inbox)
        await m.app.start(request)
        await m.app.click(newer)
        let said = try await m.app.hands.steps([["do": "click", "item": 102], ["do": "click", "item": 101]], in: .current, wait: nil).compactMap { $0["text"] as? String }.joined()
        expect(m.app.asked.count == 1 && m.app.done.isEmpty && said.contains("Step 1 didn't work"), "asked \(m.app.asked.count), did \(m.app.done), said \(said.prefix(160))")
    }
    await test("two people called Sam: asks before sending") {
        let a = Pretend()
        a.lines = ["App: Chat", "Window: Chat", "[1] row \"Sam Reed (Finance)\"", "[2] row \"Sam Reid (Design)\"", "[3] row \"Samira Reddy\"", "[4] button \"Send\""]
        a.stage.press = { n in a.done.append("press \(n)") }
        await a.start("Tell Sam the meeting moved to 3 pm")
        await a.click(2); await a.click("Send")
        expect(a.asked.count == 1 && Set(a.asked[0].choices) == ["Sam Reed (Finance)", "Sam Reid (Design)"] && a.done == ["press 2"], "asked \(a.asked), did \(a.done)")
    }

    print("Only one thing fits")
    await test("one draft: archives it without a question") {
        let m = Mail(inbox.filter { $0 != older })
        await m.app.start(request)
        await m.app.click(signed); await m.app.click("Star"); await m.app.click("Back"); await m.app.click(newer)
        let trouble = await m.app.click("Archive")
        expect(trouble == nil && m.app.asked.isEmpty && m.app.done == ["star \(signed)", "archive \(newer)"], "\(trouble ?? "-") asked \(m.app.asked), did \(m.app.done)")
    }
    for said in ["Archive Dana Holt's contract draft from 20 November", "Archive the latest contract draft from Dana Holt", "Archive both unsigned drafts from Dana Holt"] {
        await test("the user already said which: “\(said)”") {
            let m = Mail(inbox)
            await m.app.start(said)
            await m.app.click(newer)
            let trouble = await m.app.click("Archive")
            expect(trouble == nil && m.app.asked.isEmpty && m.app.done == ["archive \(newer)"], "\(trouble ?? "-") asked \(m.app.asked), did \(m.app.done)")
        }
    }
    await test("Sam in design is one person") {
        let a = Pretend()
        a.lines = ["App: Chat", "Window: Chat", "[1] row \"Sam Reed (Finance)\"", "[2] row \"Sam Reid (Design)\"", "[4] button \"Send\""]
        a.stage.press = { n in a.done.append("press \(n)") }
        await a.start("Tell Sam in design the meeting moved to 3 pm")
        await a.click(2); await a.click("Send")
        expect(a.asked.isEmpty && a.done == ["press 2", "press 4"], "asked \(a.asked), did \(a.done)")
    }
    await test("harmless actions never ask, even with two matches") {
        let m = Mail(inbox)
        await m.app.start("Star Dana Holt's unsigned contract draft")
        await m.app.click(newer); await m.app.click("Star")
        expect(m.app.asked.isEmpty && m.app.done == ["star \(newer)"], "asked \(m.app.asked), did \(m.app.done)")
    }

    print("Nothing fits")
    await test("no message from that person: checks before archiving someone else's") {
        let m = Mail(inbox)
        await m.app.start("Archive the email from Zoe")
        await m.app.click("Mia Chen · Photos · 9 Nov")
        let trouble = await m.app.click("Archive")
        expect(m.app.asked.count == 1 && m.app.done.isEmpty && trouble != nil, "\(trouble ?? "-") asked \(m.app.asked), did \(m.app.done)")
    }
    await test("an item that isn't there does nothing") {
        let m = Mail(inbox)
        await m.app.start("Archive the email from Zoe")
        let trouble = await m.app.click(77)
        expect(trouble?.contains("no item 77") == true && m.app.done.isEmpty, "\(trouble ?? "-") did \(m.app.done)")
    }

    print("Buttons in rows, answers in words, and other shapes")
    func files(_ request: String, _ names: [String], answer: String? = nil, click n: Int) async -> Pretend {
        let a = Pretend()
        a.lines = ["App: Files", "Window: Files"] + names.enumerated().flatMap { ["text: \($1)", "[\($0 + 1)] button \"Delete\""] }
        a.stage.owners = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($0 + 1, $1) })
        a.stage.press = { n in a.done.append("delete \(names[n - 1])") }
        a.answer = { _ in answer }
        await a.start(request); await a.click(n)
        return a
    }
    await test("a Delete in every row: asks when two rows fit") {
        let a = await files("Delete the budget report", ["Budget report · 2025", "Budget report · 2026", "Holiday photos"], click: 1)
        expect(a.asked.count == 1 && a.asked[0].choices == ["Budget report · 2025", "Budget report · 2026"] && a.done.isEmpty, "asked \(a.asked), did \(a.done)")
    }
    await test("a Delete in every row: no question when one fits, and the usual OK is still asked for") {
        let a = await files("Delete the holiday photos", ["Budget report · 2025", "Budget report · 2026", "Holiday photos"], click: 3)
        expect(a.asked.isEmpty && a.confirmed == ["Click “Delete”?"] && a.done == ["delete Holiday photos"], "asked \(a.asked), confirmed \(a.confirmed), did \(a.done)")
    }
    await test("saying which one doesn't skip the OK before deleting") {
        let a = Pretend(), names = ["Budget report · 2025", "Budget report · 2026"]
        a.lines = ["[1] button \"Delete\"", "[2] button \"Delete\""]; a.stage.owners = [1: names[0], 2: names[1]]; a.approves = false
        a.stage.press = { _ in a.done.append("deleted") }; a.answer = { $0[0] }
        await a.start("Delete the budget report"); await a.click(1)
        expect(a.asked.count == 1 && a.confirmed.count == 1 && a.done.isEmpty, "asked \(a.asked.count), confirmed \(a.confirmed), did \(a.done)")
    }
    await test("two with the very same name are told apart by place") {
        let a = await files("Delete the invoice", ["Invoice.pdf", "Invoice.pdf"], click: 2)
        expect(a.asked.first?.choices == ["Invoice.pdf (number 1 of 2)", "Invoice.pdf (number 2 of 2)"] && a.done.isEmpty, "asked \(a.asked), did \(a.done)")
    }
    await test("the wrong person's draft: the better match is offered") {
        let m = Mail(["Dana Holm · Contract draft · 4 Nov", "Dana Holt · Contract draft · 3 Nov"])
        await m.app.start("Archive Dana Holt's draft")
        await m.app.click("Dana Holm · Contract draft · 4 Nov"); await m.app.click("Archive")
        expect(m.app.asked.count == 1 && m.app.done.isEmpty, "asked \(m.app.asked), did \(m.app.done)")
    }
    await test("“the latest” about one thing doesn't settle another") {
        let m = Mail(inbox)
        await m.app.start("Star the latest message from Leo and archive Dana Holt's unsigned draft")
        await m.app.click(newer); await m.app.click("Archive")
        expect(m.app.asked.count == 1 && m.app.done.isEmpty, "asked \(m.app.asked), did \(m.app.done)")
    }
    await test("a link clicked on the way doesn't hide what was opened") {
        let m = Mail(inbox)
        await m.app.start("Archive the email from Mia")
        m.app.lines.append("[90] link \"Inbox\""); m.app.stage.press = { [press = m.app.stage.press] n in if n != 90 { press(n) } }
        await m.app.click("Inbox"); await m.app.click("Mia Chen · Photos · 9 Nov")
        let trouble = await m.app.click("Archive")
        expect(trouble == nil && m.app.asked.isEmpty && m.app.done == ["archive Mia Chen · Photos · 9 Nov"], "\(trouble ?? "-") asked \(m.app.asked), did \(m.app.done)")
    }
    await test("if the model asked first, Fen doesn't ask again") {
        let m = Mail(inbox)
        m.app.answer = { _ in "the 20 November one" }
        await m.app.start("Archive Dana Holt's unsigned contract draft")
        _ = await m.app.hands.call("ask_user", ["question": "Which draft: 3 Nov or 20 Nov?"])
        await m.app.click(newer)
        let trouble = await m.app.click("Archive")
        expect(trouble == nil && m.app.asked.count == 1 && m.app.done == ["archive \(newer)"], "\(trouble ?? "-") asked \(m.app.asked.count), did \(m.app.done)")
    }
    await test("what counts as worth asking about") {
        for l in ["Archive", "Delete", "Send", "Move to Trash", "Reply all"] { expect(Targets.matters(role: "AXButton", label: l), l) }
        for l in ["Star", "Back", "Undo Send", "Search", "Move…", "How to send a rocket to space"] { expect(!Targets.matters(role: "AXButton", label: l), l) }
        expect(!Targets.matters(role: "AXRow", label: "Delete your old files"), "a row is a thing, not an action")
    }

    // What this can't tell yet. If one of these starts asking, that's better: move it up and update ROADMAP.md.
    print("Known limits, so they're not a surprise")
    await test("limit: already open when the user spoke, so its rivals were never seen") {
        let m = Mail(inbox); m.open = 3
                await m.app.start("Archive Dana Holt's draft"); await m.app.click(102)
        expect(m.app.asked.isEmpty, "now asks")
    }
    await test("limit: a nickname isn't recognized, so it asks when it needn't") {
        let m = Mail(["Robert Hale · Rent · 2 Nov", "Mia Chen · Photos · 9 Nov"])
        await m.app.start("Archive the email from Bob"); await m.app.click(1); await m.app.click("Archive")
        expect(m.app.asked.count == 1, "no longer asks")
    }
}
