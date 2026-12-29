import SwiftUI

/// Draws a view into a picture, in a window that's never shown.
@MainActor func picture<V: View>(_ view: V, _ size: CGSize, after seconds: Double = 0.15, dark: Bool? = nil) -> NSBitmapImageRep {
    if let dark { NSApplication.shared.appearance = NSAppearance(named: dark ? .darkAqua : .aqua) }
    let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height)); host.frame = CGRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false); window.contentView = host
    RunLoop.main.run(until: .now + seconds)
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: rep)
    return rep
}
extension NSBitmapImageRep {
    func at(_ x: CGFloat, _ y: CGFloat) -> NSColor { let k = CGFloat(pixelsWide) / size.width; return colorAt(x: Int(x * k), y: Int(y * k))?.usingColorSpace(.sRGB) ?? .clear }
    /// The box around everything that isn't see-through.
    var drawn: CGRect {
        let k = CGFloat(pixelsWide) / size.width; var box = CGRect.null
        for y in stride(from: 0, to: pixelsHigh, by: 2) { for x in stride(from: 0, to: pixelsWide, by: 2) where (colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.6 { box = box.union(CGRect(x: CGFloat(x) / k, y: CGFloat(y) / k, width: 1, height: 1)) } }
        return box
    }
}
private func near(_ a: CGPoint, _ b: CGPoint, _ d: CGFloat = 1) -> Bool { hypot(a.x - b.x, a.y - b.y) <= d }

@MainActor func pointer() async {
    let test = Kit.test, expect: (Bool, @autoclosure () -> String) -> Void = { Kit.expect($0, $1()) }
    let box = CGRect(x: 300, y: 200, width: 80, height: 30), middle = CGPoint(x: 340, y: 215)
    /// One button, and a pretend hand on a pretend mouse. The notes say where Fen's pointer was, and how it looked, when the button was really pressed.
    func one(_ label: String = "Star") async -> Pretend {
        let a = Pretend()
        a.lines = ["App: Mail", "Window: Mail", "[1] button \"\(label)\"", "[2] text field \"Name\" = \"\""]; a.stage.boxes = [1: box]
        a.stage.press = { _ in a.done.append("pressed, \(a.guide.showing), \(near(a.guide.pointer, middle) ? "on it" : "off by \(a.guide.pointer)"), \(a.guide.taps) taps") }
        await a.start("Star this")
        return a
    }
    print("Fen's pointer says what Fen does")
    await test("it's on the button when the button is pressed, and the ripple comes only after") {
        let a = await one(); let trouble = await a.click(1)
        expect(trouble == nil && a.done == ["pressed, here, on it, 0 taps"], "\(trouble ?? "-") did \(a.done)")
        expect(a.guide.taps == 1 && a.guide.tapped.map { near($0, middle) } == true, "taps \(a.guide.taps), at \(String(describing: a.guide.tapped))")
    }
    await test("a button that can't be pressed gets no ripple") {
        let a = await one(); a.stage.refuses = true; let trouble = await a.click(1)
        expect(trouble != nil && a.done.isEmpty && a.guide.taps == 0 && a.guide.tapped == nil, "\(trouble ?? "-") taps \(a.guide.taps)")
    }
    await test("no pointer for something that can't be seen, but it still gets done") {
        let a = await one(); a.stage.visible = false; let trouble = await a.click(1)
        expect(trouble == nil && a.done.count == 1 && a.guide.showing == .away && a.guide.tapped == nil, "\(trouble ?? "-") did \(a.done), \(a.guide.showing)")
    }
    await test("it goes when Fen stops") {
        let a = await one(); await a.click(1); a.guide.park()
        expect(a.guide.showing == .away && !a.guide.helping, "\(a.guide.showing)")
    }
    await test("moving it leaves the real mouse alone") {
        // Only Screen.swift may send mouse events, and only from its click and its drag.
        let here = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources")
        for f in ["Guide.swift", "Pointer.swift"] { let code = try String(contentsOf: here.appending(path: f), encoding: .utf8); expect(!code.contains("mouseEventSource") && !code.contains("CGWarpMouse"), "\(f) moves the mouse") }
    }

    print("The user's own hand")
    await test("while the user moves the mouse it shows paused and presses nothing, then carries on") {
        let a = await one(); var using = true, seen: [Showing] = []
        a.guide.user = Hand(at: { CGPoint(x: 9, y: 9) }, down: { false }, rested: { using ? 0 : 60 })
        let hand = Task { try? await Task.sleep(for: .milliseconds(250)); seen.append(a.guide.showing); expect(a.done.isEmpty, "pressed while the user had the mouse"); using = false }
        let trouble = await a.click(1); await hand.value
        expect(seen == [.paused] && trouble == nil && a.done == ["pressed, here, on it, 0 taps"], "\(trouble ?? "-") seen \(seen), did \(a.done)")
    }
    await test("the same when they take it halfway there") {
        let a = await one(); var looks = 0
        a.guide.user = Hand(at: { .zero }, down: { looks += 1; return (4...8).contains(looks) }, rested: { 60 })
        var paused = false; let watch = Task { while !Task.isCancelled { if a.guide.showing == .paused { paused = true }; try? await Task.sleep(for: .milliseconds(5)) } }
        let trouble = await a.click(1); watch.cancel()
        expect(paused && trouble == nil && a.done == ["pressed, here, on it, 0 taps"], "\(trouble ?? "-") paused \(paused), did \(a.done)")
    }
    await test("if the window changed while they had the mouse, nothing is pressed") {
        let a = await one("Archive"); var using = true
        a.guide.user = Hand(at: { .zero }, down: { using }, rested: { 60 })
        let hand = Task { try? await Task.sleep(for: .milliseconds(150)); a.lines[1] = "Window: Something else"; using = false }
        let trouble = await a.click(1); await hand.value
        expect(trouble?.contains("changed") == true && a.done.isEmpty, "\(trouble ?? "-") did \(a.done)")
    }
    await test("if they never let go, it gives up") {
        let a = await one(); a.guide.patience = 0.2; a.guide.user = Hand(at: { .zero }, down: { true }, rested: { 0 })
        let trouble = await a.click(1)
        expect(trouble?.contains("using the mouse") == true && a.done.isEmpty, "\(trouble ?? "-") did \(a.done)")
    }
    await test("stopping while it's paused presses nothing") {
        let a = await one(); a.guide.user = Hand(at: { .zero }, down: { true }, rested: { 0 })
        let job = Task { await a.click(1) }
        try await Task.sleep(for: .milliseconds(120)); job.cancel(); _ = await job.value; a.guide.park()
        expect(a.done.isEmpty && a.guide.showing == .away, "did \(a.done), \(a.guide.showing)")
    }
    await test("a mouse left alone doesn't hold Fen up, wherever it is") {
        let a = await one(); a.guide.user = Hand(at: { CGPoint(x: 700, y: 700) }, down: { false }, rested: { 3 })
        let began = Date.now; await a.click(1)
        expect(a.done.count == 1 && Date.now.timeIntervalSince(began) < 0.4, "took \(Date.now.timeIntervalSince(began)) s")
    }
    await test("a drag borrows the real mouse, says so, and gives it back") {
        let a = await one()
        a.stage.input = { if case .down = $0 { a.done.append("dragged, \(a.guide.showing)") } }
        do { try await a.hands.act("drag", ["x": 20, "y": 30, "to_x": 200, "to_y": 30, "what": "volume"], in: .current) } catch { expect(false, "\(error)") }
        expect(a.done == ["dragged, holding"] && a.guide.showing == .here && near(a.guide.pointer, CGPoint(x: 200, y: 30)), "did \(a.done), \(a.guide.showing) at \(a.guide.pointer)")
        expect(Showing.holding.says == "Using your mouse" && Showing.paused.says == "Paused while you use the mouse" && Showing.here.says == nil, "the words")
    }

    print("How it looks")
    let area = CGSize(width: 400, height: 300)
    func mark(_ s: Showing, _ p: CGPoint = CGPoint(x: 150, y: 120)) -> NSBitmapImageRep { picture(PointerMark(at: p, showing: s, tint: Color(red: 1, green: 0.4, blue: 0), area: area, taps: 0), area) }
    await test("the tip is exactly where it points, in Fen's color") {
        let r = mark(.here), body = r.at(153, 130), box = r.drawn
        expect(body.redComponent > 0.85 && body.blueComponent < 0.3 && body.alphaComponent > 0.95, "\(body)")
        expect(abs(box.minX - 150) <= 2.5 && abs(box.minY - 120) <= 3 && box.width < 20 && box.height < 28, "drawn at \(box)")
    }
    await test("nothing at all when it's away") { expect(mark(.away).drawn.isNull, "\(mark(.away).drawn)") }
    await test("paused looks different: faded, with words") {
        let r = mark(.paused)
        expect(r.at(153, 130).alphaComponent < 0.6 && r.drawn.width > 100, "\(r.at(153, 130)), \(r.drawn)")
    }
    await test("while it holds the real mouse there's a ring and words, not a second arrow") {
        let r = mark(.holding)
        expect(r.at(153, 130).alphaComponent < 0.1 && r.drawn.width > 60, "\(r.at(153, 130)), \(r.drawn)")
    }
    await test("the words stay on the screen in every corner") {
        for p in [CGPoint(x: 2, y: 2), CGPoint(x: 398, y: 2), CGPoint(x: 2, y: 298), CGPoint(x: 398, y: 298), CGPoint(x: 200, y: 150)] {
            let l = PointerMark.label(for: "Paused while you use the mouse", at: p, in: area)
            expect(CGRect(origin: .zero, size: area).contains(l) && !l.contains(p), "\(p): \(l)")
        }
    }
}

@MainActor func callouts() async {
    let test = Kit.test, expect: (Bool, @autoclosure () -> String) -> Void = { Kit.expect($0, $1()) }
    print("Words on the screen")
    await test("an answer writes itself, start to end, in two seconds at most") {
        expect(Written.shown(40, after: 0) == 0 && Written.shown(40, after: 0.25) == 15 && Written.shown(40, after: 5) == 40, "short")
        expect(Written.shown(900, after: 1) == 450 && Written.shown(900, after: 2) == 900, "long")
    }
    for dark in [true, false] {
        await test("its card is \(dark ? "black on a dark" : "white on a light") Mac") {
            let r = picture(Written(text: "You have three unread emails.", pen: .orange).padding(30), CGSize(width: 380, height: 120), after: 1.1, dark: dark), b = r.drawn, c = r.at(b.minX + 7, b.midY)
            expect(!b.isNull && b.width > 180 && (dark ? c.brightnessComponent < 0.2 : c.brightnessComponent > 0.9), "\(b), \(c)")
        }
    }
    await test("the card grows with the words") {
        let v = Written(text: "Your flight lands at six forty on Friday.", pen: .orange).padding(20), size = CGSize(width: 420, height: 120)
        let early = picture(v, size, after: 0.15).drawn.width, late = picture(v, size, after: 1.2).drawn.width
        expect(early > 10 && late > early + 80, "from \(early) to \(late)")
    }
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    await test("a note goes beside its item, never over it, and never off the screen") {
        for b in [CGRect(x: 20, y: 300, width: 30, height: 30), CGRect(x: 1400, y: 20, width: 30, height: 30), CGRect(x: 700, y: 860, width: 60, height: 30), CGRect(x: 300, y: 400, width: 700, height: 24), CGRect(x: 2, y: 2, width: 20, height: 20)] {
            let put = Mark.layout([Mark(id: 0, kind: .words, text: "This is Quick Selection. Drag it over the blossoms.", box: b)], on: screen).words[0]
            expect(put.map { screen.contains($0) && !$0.intersects(b) } == true, "\(b): \(String(describing: put))")
        }
    }
    await test("beside a wide row, a note uses the room next to the window instead of covering its neighbors") {
        let row = CGRect(x: 60, y: 300, width: 600, height: 38), put = Mark.layout([Mark(id: 0, kind: .words, text: "The newer of the two.", box: row)], on: screen).words[0]!
        expect(put.minX >= row.maxX, "\(put)")
    }
    await test("an answer beside its item isn't shown a second time next to Fen") {
        let me = Assistant(), size = Guide.bubbleSize
        me.pose(.reply, "Here it is."); let normal = picture(Bubble(me: me), size, after: 1).drawn
        me.pose(.reply, "Here it is.", beside: true); let beside = picture(Bubble(me: me), size, after: 1).drawn
        expect(!normal.isNull && beside.isNull, "normally \(normal), beside \(beside)")
        me.pose(.reply, "Here it is.", listening: true); let both = picture(Bubble(me: me), size, after: 1).drawn
        me.pose(.reply, "Here it is.", listening: true, beside: true); let bar = picture(Bubble(me: me), size, after: 1).drawn
        expect(!bar.isNull && bar.height < both.height, "with the bar \(both), beside \(bar)")
    }
    await test("an arrow only when the answer asks for one") {
        expect(Assistant.about("[12] Here.") == (12, false, "Here."), "plain"); expect(Assistant.about("[point 12] Here.") == (12, true, "Here."), "point"); expect(Assistant.about("Done.") == (nil, false, "Done."), "none")
    }
}
