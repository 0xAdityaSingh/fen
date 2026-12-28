import AppKit
import SwiftUI

/// Where Fen is, and how it moves: parked, carried by the user, or holding their mouse while it works.
/// Points are global, from the top left of the main screen, as Accessibility and CGEvent use them.
@MainActor @Observable final class Guide {
    private(set) var helping = false        // holding the mouse
    private(set) var carried = false        // the user is holding Fen
    private(set) var mouse = CGPoint.zero
    private(set) var dot = CGPoint.zero
    private(set) var lean = 0.0
    private(set) var pulling = false
    private(set) var target: CGRect?        // outlined, in Fen's color
    private(set) var taps = 0
    struct Key: Identifiable, Equatable { let id: Int; let text: String }
    private(set) var caret: CGRect?         // where it's typing
    private(set) var strokes = 0
    private(set) var keys: [Key] = []       // letters on their way into the text
    private(set) var origin = CGPoint.zero  // top left of the screen the layer covers
    private(set) var onLeft = true      // which part of the screen Fen is in, so its bubble opens inwards
    private(set) var low = true

    @ObservationIgnored private var layer: NSPanel?
    @ObservationIgnored private var body: NSPanel?
    @ObservationIgnored private var bubble: NSPanel?
    @ObservationIgnored private var heading = CGVector.zero
    @ObservationIgnored private var speed = CGVector.zero
    @ObservationIgnored private var spot = CGPoint.zero     // where it's parked
    @ObservationIgnored private var life: Task<Void, Never>?

    static let bodySize = CGSize(width: 130, height: 130), bubbleSize = CGSize(width: 400, height: 430)

    func attach(layer: NSPanel, body: NSPanel?, bubble: NSPanel?) {
        self.layer = layer; self.body = body; self.bubble = bubble
        let kept = UserDefaults.standard.array(forKey: "spot") as? [Double] ?? []
        let area = NSScreen.screens.first.map(Self.usable) ?? .zero
        dot = clamp(kept.count == 2 ? CGPoint(x: kept[0], y: kept[1]) : CGPoint(x: area.midX, y: area.maxY - 38))
        spot = dot
        arrange()
        touch()
    }

    static func here() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }
    private static func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - r.maxY, width: r.width, height: r.height) }
    private static func area(_ s: NSScreen) -> CGRect { flip(s.frame) }
    private static func usable(_ s: NSScreen) -> CGRect { flip(s.visibleFrame) }
    private static func screen(at p: CGPoint) -> NSScreen? { NSScreen.screens.first { area($0).contains(p) } ?? NSScreen.screens.first }
    /// Fully on screen, clear of the menu bar and Dock.
    private func clamp(_ p: CGPoint) -> CGPoint {
        guard let s = Self.screen(at: p) else { return p }
        let a = Self.usable(s).insetBy(dx: 34, dy: 34)
        return CGPoint(x: min(max(p.x, a.minX), a.maxX), y: min(max(p.y, a.minY), a.maxY))
    }
    /// Keeps the windows with Fen.
    private func arrange() {
        body?.setFrame(Self.flip(CGRect(x: dot.x - Self.bodySize.width / 2, y: dot.y - Self.bodySize.height / 2, width: Self.bodySize.width, height: Self.bodySize.height)), display: false)
        guard let s = Self.screen(at: dot) else { return }
        let a = Self.area(s), left = dot.x < a.midX + 60, down = dot.y > a.midY
        if left != onLeft { onLeft = left }
        if down != low { low = down }
        let size = Self.bubbleSize
        bubble?.setFrame(Self.flip(CGRect(x: left ? dot.x + 30 : dot.x - 30 - size.width, y: down ? dot.y + 32 - size.height : dot.y - 32, width: size.width, height: size.height)), display: false)
    }
    /// Displays came or went.
    func recheck() { guard !helping else { return }; spot = clamp(spot); dot = spot; arrange() }
    /// Clicks pass straight through Fen while it works, so it can never be in its own way.
    func ghost(_ on: Bool) { ghosted = on; touch() }
    @ObservationIgnored private var ghosted = false
    @ObservationIgnored private var feeling: Task<Void, Never>?
    @ObservationIgnored var onFeel: (() -> Void)?
    /// The bubble as drawn, within its window. Empty when there isn't one.
    @ObservationIgnored var bubbleBox = CGRect.zero { didSet { touch() } }

    /// Whether the mouse is on the bubble.
    var underMouse: Bool { bubble?.ignoresMouseEvents == false }
    /// Where the visible bubble sits on screen, or `.zero` when hidden.
    var bubbleRect: CGRect { Self.bubbleRect(bubbleBox, dot: dot, onLeft: onLeft, low: low) }
    static func bubbleRect(_ box: CGRect, dot: CGPoint, onLeft: Bool, low: Bool) -> CGRect {
        guard !box.isEmpty else { return .zero }
        let size = Self.bubbleSize
        let corner = CGPoint(x: onLeft ? dot.x + 30 : dot.x - 30 - size.width, y: low ? dot.y + 32 - size.height : dot.y - 32)
        return box.offsetBy(dx: corner.x, dy: corner.y)
    }
    /// Whether `m` is on Fen, on its bubble, or crossing the gap between them.
    static func keepsHover(_ m: CGPoint, dot: CGPoint, bubble: CGRect) -> Bool {
        if hypot(m.x - dot.x, m.y - dot.y) < 40 { return true }
        guard !bubble.isEmpty else { return false }
        let pad = bubble.insetBy(dx: -12, dy: -14)
        if pad.contains(m) { return true }
        let x0 = bubble.minX >= dot.x ? dot.x : bubble.maxX
        let x1 = bubble.minX >= dot.x ? bubble.minX : dot.x
        let y0 = min(dot.y - 34, pad.minY), y1 = max(dot.y + 34, pad.maxY)
        return CGRect(x: x0, y: y0, width: max(0, x1 - x0), height: y1 - y0).contains(m)
    }
    /// Only what can be seen catches clicks. Both windows are mostly empty, and AppKit would let that
    /// emptiness block whatever is underneath, so they're solid only while the mouse is on Fen or its bubble.
    func touch(_ point: CGPoint? = nil) {
        let m = point ?? Self.here()
        let onDot = !ghosted && pen == nil && (carried || hypot(m.x - dot.x, m.y - dot.y) < 29)
        let onBubble = !ghosted && !carried && bubbleRect.contains(m)
        if body?.ignoresMouseEvents != !onDot { body?.ignoresMouseEvents = !onDot }
        if bubble?.ignoresMouseEvents != !onBubble { bubble?.ignoresMouseEvents = !onBubble }
        // Mouse events may stop arriving while it's over us, so keep an eye on it until it leaves.
        if onDot || onBubble, feeling == nil {
            feeling = Task {
                try? await Task.sleep(for: .milliseconds(30))
                feeling = nil
                if let onFeel { onFeel() } else { touch() }
            }
        }
    }

    /// The user picks Fen up.
    func carry(to p: CGPoint) {
        guard !helping else { return }
        spot = p
        if !carried { withAnimation(.spring(duration: 0.25, bounce: 0.4)) { carried = true } }
        wake()
    }
    func drop() {
        withAnimation(.spring(duration: 0.3, bounce: 0.5)) { carried = false }
        touch()
        spot = clamp(spot)
        wake()
    }

    private func cover(_ p: CGPoint) {
        guard let s = Self.screen(at: p) else { return }
        // ponytail: one layer, on the screen being worked on. The halo and outline don't span two displays at once.
        origin = Self.area(s).origin
        layer?.setFrame(s.frame, display: false)
        layer?.orderFrontRegardless()
    }

    // MARK: Drawings

    private(set) var marks: [Mark] = []
    private(set) var marksShown = true      // hidden while their window is
    @ObservationIgnored private var following: Task<Void, Never>?
    var screen: CGRect { Self.screen(at: origin).map(Self.area) ?? .zero }
    static func screenArea(at p: CGPoint) -> CGRect { screen(at: p).map(area) ?? .zero }

    private(set) var drawn: Set<Int> = []   // the pieces Fen has got to
    private(set) var pen: CGPoint?          // where it's drawing
    @ObservationIgnored private var hand: Task<Void, Never>?

    /// Replaces what's drawn. `follow` says where it all is by now, or nil once the window has gone.
    func draw(_ new: [Mark], follow: @escaping () async -> (marks: [Mark], shown: Bool)?) {
        following?.cancel(); hand?.cancel()
        func bring() { if let b = marks.first(where: { !$0.box.isNull })?.box { cover(CGPoint(x: b.midX, y: b.midY)) } }
        // What's only reworded or nudged changes where it is. Fen goes to the rest.
        let kept = new.filter { n in drawn.contains(n.id) && marks.contains { $0.id == n.id && $0.kind == n.kind && $0.points.count == n.points.count && hypot($0.box.midX - n.box.midX, $0.box.midY - n.box.midY) < 60 } }.map(\.id)
        withAnimation(.spring(duration: 0.35, bounce: 0.25)) { marks = new; marksShown = true; drawn = Set(kept) }
        bring()
        let fresh = new.filter { !kept.contains($0.id) && !$0.box.isNull }
        if fresh.isEmpty || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { withAnimation(.easeOut(duration: 0.2)) { drawn = Set(new.map(\.id)) }; pen = nil } else { hand = Task { await visit(fresh) } }
        following = Task {
            var missed = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                let now = await follow()
                guard !Task.isCancelled else { return }
                guard let now else { missed += 1; if missed > 8 { return wipe() }; continue } // a busy app may not answer for a moment
                missed = 0
                if now.marks != marks { marks = now.marks; if !helping, target == nil { bring() } }
                if now.shown != marksShown { withAnimation(.easeOut(duration: 0.15)) { marksShown = now.shown } }
            }
        }
    }
    /// Fen goes to each piece and draws it, then back to where it was. A lot of pieces go faster.
    private func visit(_ pieces: [Mark]) async {
        let haste = min(1, 5 / Double(pieces.count)), (words, tails) = Mark.layout(marks, on: screen)
        defer { if !Task.isCancelled { pen = nil; wake() } }
        for m in pieces {
            let path = m.path(from: tails[m.id])
            pen = path.first ?? words[m.id].map { CGPoint(x: $0.midX, y: $0.maxY) } ?? CGPoint(x: m.box.midX, y: m.box.maxY)
            wake()
            guard (try? await Task.sleep(for: .seconds(0.34 * haste))) != nil else { return }
            taps += 1
            Sound.click.play()
            _ = withAnimation(.spring(duration: 0.35, bounce: 0.35)) { drawn.insert(m.id) }
            let time = m.time, began = Date.now
            while !path.isEmpty, Date.now.timeIntervalSince(began) < time {
                pen = Mark.along(path, Date.now.timeIntervalSince(began) / time)
                guard (try? await Task.sleep(for: .milliseconds(12))) != nil else { return }
            }
            guard (try? await Task.sleep(for: .seconds(0.16 * haste))) != nil else { return }
        }
    }
    func wipe() {
        following?.cancel(); hand?.cancel()
        if pen != nil { pen = nil; wake() }
        drawn = []
        guard !marks.isEmpty else { return }
        withAnimation(.easeOut(duration: 0.2)) { marks = [] }
        if !helping, target == nil { hideLayer() }
    }

    /// Outline something without touching the mouse, so a question can show what it's about.
    func outline(_ box: CGRect?) {
        if let box { cover(CGPoint(x: box.midX, y: box.midY)) }
        withAnimation(.spring(duration: 0.35, bounce: 0.3)) { target = box }
        if box == nil, !helping { hideLayer() }
    }

    /// Pull the mouse to a point. Throws if the user takes it back.
    func pull(to end: CGPoint, box: CGRect?) async throws {
        cover(end)
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !helping {
            help()
            // On its way to take hold.
            if !calm { try await Task.sleep(for: .milliseconds(Int(min(420, 180 + hypot(dot.x - mouse.x, dot.y - mouse.y) / 4)))) }
        }
        outline(box)
        let start = Self.here(), dx = end.x - start.x, dy = end.y - start.y, far = hypot(dx, dy)
        guard far > 4 else { return }
        heading = CGVector(dx: dx / far, dy: dy / far)
        withAnimation(.easeOut(duration: 0.15)) { pulling = true }
        defer { withAnimation(.easeOut(duration: 0.2)) { pulling = false } }
        // A gentle arc, like a hand would make.
        let bow = min(far * 0.13, 70) * (dx < 0 ? 1 : -1)
        let mid = CGPoint(x: start.x + dx / 2 - heading.dy * bow, y: start.y + dy / 2 + heading.dx * bow)
        let time = calm ? 0.02 : min(0.95, 0.38 + far / 2400), began = Date.now
        var sent = [start]
        while true {
            try Task.checkCancellation()
            // Its own moves arrive a little late, so compare with the last few.
            let now = Self.here()
            if sent.suffix(8).allSatisfy({ hypot($0.x - now.x, $0.y - now.y) > 14 }) {
                throw Screen.Problem(message: "The user took the mouse back. Stop here and say you’ve stopped.")
            }
            let t = min(1, Date.now.timeIntervalSince(began) / time)
            let e = t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
            let p = CGPoint(x: (1 - e) * (1 - e) * start.x + 2 * (1 - e) * e * mid.x + e * e * end.x,
                            y: (1 - e) * (1 - e) * start.y + 2 * (1 - e) * e * mid.y + e * e * end.y)
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
            sent.append(p)
            if t >= 1 { break }
            try await Task.sleep(for: .milliseconds(8))
        }
        try await Task.sleep(for: .milliseconds(calm ? 20 : 110))
    }
    func tap() { taps += 1; Sound.click.play() }

    /// One key press: Fen sits by the text cursor and the letter pops out of it.
    func typed(_ piece: String, at box: CGRect) {
        cover(CGPoint(x: box.midX, y: box.midY))
        if !helping { help() }
        if caret == nil { withAnimation(.easeOut(duration: 0.2)) { caret = box } } else { withAnimation(.linear(duration: 0.05)) { caret = box } }
        guard !piece.isEmpty else { return }
        strokes += 1
        let letter = piece.trimmingCharacters(in: .whitespacesAndNewlines)
        // A steady sprinkle, not a snowstorm.
        if !letter.isEmpty, strokes % 3 == 1 { keys = keys.suffix(2) + [Key(id: strokes, text: String(letter.prefix(1)))] }
    }
    func stopTyping() {
        guard caret != nil else { return }
        withAnimation(.easeOut(duration: 0.25)) { caret = nil }
        keys = []
    }

    private func help() {
        mouse = Self.here()
        withAnimation(.spring(duration: 0.3, bounce: 0.3)) { helping = true }
        ghost(true)
        wake()
    }
    /// Let go of the mouse and stay right here.
    func park() {
        stopTyping()
        ghost(false)
        guard helping else { return }
        withAnimation(.easeOut(duration: 0.25)) { helping = false }
        spot = clamp(dot)
        if target == nil { hideLayer() }
        wake()
    }
    private func hideLayer() {
        Task { try? await Task.sleep(for: .milliseconds(400)); if !helping, target == nil, marks.isEmpty { layer?.orderOut(nil) } }
    }

    /// Moves Fen on a spring, so it swings and settles instead of sliding. Runs only while there's somewhere to go.
    private func wake() {
        guard life == nil else { return }
        life = Task {
            defer { life = nil }
            var last = Date.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(8))
                let now = Date.now, dt = min(0.03, now.timeIntervalSince(last))
                last = now
                var moved = CGVector.zero
                if helping {
                    let m = Self.here()
                    moved = CGVector(dx: m.x - mouse.x, dy: m.y - mouse.y)
                    if m != mouse { mouse = m }
                }
                let goal = !helping ? pen.map { CGPoint(x: $0.x + 26, y: $0.y + 34) } ?? spot : caret.map { CGPoint(x: $0.maxX + 28, y: $0.maxY + 24) }
                    ?? (pulling ? CGPoint(x: mouse.x + heading.dx * 47, y: mouse.y + heading.dy * 47) : CGPoint(x: mouse.x + 34, y: mouse.y + 36))
                var next: CGPoint
                if pulling {
                    // It's the one doing the pulling, so it moves with the mouse and works its way in front, never trailing.
                    let ease = min(1, dt * 16)
                    next = CGPoint(x: dot.x + moved.dx, y: dot.y + moved.dy)
                    next = CGPoint(x: next.x + (goal.x - next.x) * ease, y: next.y + (goal.y - next.y) * ease)
                    speed = CGVector(dx: (next.x - dot.x) / max(dt, 0.004), dy: (next.y - dot.y) / max(dt, 0.004))
                } else {
                    let k = carried ? 900.0 : 300.0, c = carried ? 48.0 : 24.0
                    speed.dx += ((goal.x - dot.x) * k - speed.dx * c) * dt
                    speed.dy += ((goal.y - dot.y) * k - speed.dy * c) * dt
                    next = CGPoint(x: dot.x + speed.dx * dt, y: dot.y + speed.dy * dt)
                }
                if hypot(next.x - dot.x, next.y - dot.y) > 0.02 { dot = next; arrange() }
                let tilt = max(-24, min(24, speed.dx * 0.03))
                if abs(tilt - lean) > 0.2 { lean += (tilt - lean) * min(1, dt * 18) }
                if !helping, !carried, pen == nil, hypot(goal.x - dot.x, goal.y - dot.y) < 0.6, hypot(speed.dx, speed.dy) < 6 {
                    dot = spot; lean = 0; speed = .zero
                    arrange()
                    touch()
                    UserDefaults.standard.set([Double(spot.x), Double(spot.y)], forKey: "spot")
                    return
                }
            }
        }
    }

    static func check() {
        let dot = CGPoint(x: 500, y: 500)
        Guard.must(bubbleRect(.zero, dot: dot, onLeft: true, low: true) == .zero, "empty bubble rect")
        Guard.must(keepsHover(CGPoint(x: dot.x + 39, y: dot.y), dot: dot, bubble: .zero), "near dot without bubble")
        Guard.must(!keepsHover(CGPoint(x: dot.x + 41, y: dot.y), dot: dot, bubble: .zero), "outside dot without bubble")

        let bw: CGFloat = 215, bh: CGFloat = 32, inset: CGFloat = 12
        for onLeft in [true, false] {
            for low in [true, false] {
                let bx = onLeft ? inset : Self.bubbleSize.width - inset - bw
                let by = low ? Self.bubbleSize.height - inset - bh : inset
                let box = CGRect(x: bx, y: by, width: bw, height: bh)
                let rect = bubbleRect(box, dot: dot, onLeft: onLeft, low: low)
                let side = "(\(onLeft), \(low))"
                if onLeft { Guard.must(rect.minX == dot.x + 42, "minX \(side)") }
                else { Guard.must(rect.maxX == dot.x - 42, "maxX \(side)") }
                if low { Guard.must(rect.maxY == dot.y + 20, "maxY \(side)") }
                else { Guard.must(rect.minY == dot.y - 20, "minY \(side)") }

                let target = CGPoint(x: onLeft ? rect.maxX - 40 : rect.minX + 40, y: rect.midY)
                for sy in [-32.0, 0.0, 32.0] {
                    let start = CGPoint(x: dot.x, y: dot.y + sy)
                    for step in 0...40 {
                        let t = CGFloat(step) / 40
                        let p = CGPoint(x: start.x + (target.x - start.x) * t, y: start.y + (target.y - start.y) * t)
                        Guard.must(keepsHover(p, dot: dot, bubble: rect), "path \(side) sy=\(sy) t=\(t) p=\(p)")
                    }
                }
                let gap = CGPoint(x: onLeft ? dot.x + 41 : dot.x - 41, y: rect.midY)
                Guard.must(keepsHover(gap, dot: dot, bubble: rect), "gap \(side)")

                let awayX = onLeft ? dot.x - 45 : dot.x + 45
                let pastX = onLeft ? rect.maxX + 20 : rect.minX - 20
                for bad in [
                    CGPoint(x: awayX, y: dot.y),
                    CGPoint(x: dot.x, y: dot.y - 45),
                    CGPoint(x: dot.x, y: dot.y + 45),
                    CGPoint(x: rect.midX, y: rect.minY - 25),
                    CGPoint(x: rect.midX, y: rect.maxY + 25),
                    CGPoint(x: pastX, y: rect.midY),
                ] {
                    Guard.must(!keepsHover(bad, dot: dot, bubble: rect), "outside \(side) p=\(bad)")
                }
            }
        }
    }
}

/// Fen itself, in its own little window that travels with it.
struct DotBody: View {
    let me: Assistant
    @State private var grab: CGSize?
    private var g: Guide { me.guide }

    var body: some View {
        let side = g.strokes.isMultiple(of: 2) ? 7.0 : -7.0, press = g.caret == nil ? 0.0 : 1.0
        let steady = g.pulling || g.caret != nil || g.carried || g.pen != nil
        let waiting = me.waiting && !steady
        Dot(size: 64, look: me.look, phase: steady || waiting ? .rest : me.phase, level: me.listening ? me.levels.last ?? 0 : 0, alive: !steady && !me.dark && !me.alone, gaze: me.gaze, asleep: me.dozing && !steady, effort: g.pulling || g.caret != nil || g.pen != nil, work: me.work, sad: me.upset, hobby: steady || me.alone ? nil : waiting ? .knit : me.hobby)
            .rotationEffect(.degrees(g.lean), anchor: g.carried ? .top : .center)
            .scaleEffect(g.carried ? 1.12 : 1)
            .keyframeAnimator(initialValue: 1.0, trigger: g.taps) { v, s in v.scaleEffect(x: 2 - s, y: s, anchor: .bottom) } keyframes: { _ in
                CubicKeyframe(0.74, duration: 0.09); SpringKeyframe(1, duration: 0.4, spring: .bouncy)
            }
            // Each key is a little tap, one side then the other.
            .keyframeAnimator(initialValue: 0.0, trigger: g.strokes) { v, s in
                v.scaleEffect(x: 1 + s * 0.12, y: 1 - s * 0.17, anchor: .bottom).rotationEffect(.degrees(s * side), anchor: .bottom)
            } keyframes: { _ in
                CubicKeyframe(press, duration: 0.035); CubicKeyframe(0, duration: 0.09)
            }
            // Its shadow stays on the ground, in a layer of its own: a real one is redrawn on every frame, all day long.
            .background {
                // A round fade, flattened, so it has no edge.
                Circle().fill(RadialGradient(colors: [.black.opacity(g.carried ? 0.18 : 0.34), .black.opacity(g.carried ? 0.07 : 0.14), .clear], center: .center, startRadius: 0, endRadius: 27))
                    .frame(width: 54, height: 54).scaleEffect(x: 1, y: 0.27).offset(y: g.carried ? 38 : 27)
            }
            .contentShape(.circle)
            .onTapGesture { me.toggle() }
            // The window moves along, so measure from the real mouse rather than from the gesture.
            .simultaneousGesture(DragGesture(minimumDistance: 4)
                .onChanged { _ in
                    let m = CGEvent(source: nil)?.location ?? .zero, off = grab ?? CGSize(width: g.dot.x - m.x, height: g.dot.y - m.y)
                    grab = off
                    g.carry(to: CGPoint(x: m.x + off.width, y: m.y + off.height))
                }
                .onEnded { _ in grab = nil; g.drop() })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel(me.listening ? "Stop listening" : "Talk to \(me.look.displayName)").accessibilityAction { me.toggle() }
    }
}

struct GuideLayer: View {
    let me: Assistant
    private var g: Guide { me.guide }
    private func at(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - g.origin.x, y: p.y - g.origin.y) }

    var body: some View {
        let tint = me.look.color, m = at(g.mouse), d = at(g.dot)
        ZStack(alignment: .topLeading) {
            Color.clear
            if g.marksShown { Marks(marks: g.marks, drawn: g.drawn, tint: tint, screen: g.screen) }
            if let box = g.target {
                let r = min(12, box.height / 2 + 4)
                RoundedRectangle(cornerRadius: r, style: .continuous).fill(tint.opacity(g.caret == nil ? 0.12 : 0.04))
                    .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(tint, lineWidth: 2.5))
                    .frame(width: box.width + 10, height: box.height + 10)
                    .position(at(CGPoint(x: box.midX, y: box.midY)))
                    .transition(.scale(scale: 1.25).combined(with: .opacity))
            }
            if g.helping {
                // Holding on.
                Path { $0.move(to: m); $0.addLine(to: d) }
                    .stroke(tint, style: .init(lineWidth: 5, lineCap: .round)).opacity(g.pulling ? 1 : 0)
                Circle().fill(tint.opacity(0.26)).overlay(Circle().strokeBorder(tint, lineWidth: 2.5))
                    .frame(width: 46, height: 46)
                    .keyframeAnimator(initialValue: 1.0, trigger: g.taps) { v, s in v.scaleEffect(s) } keyframes: { _ in
                        CubicKeyframe(0.62, duration: 0.09); SpringKeyframe(1, duration: 0.35, spring: .bouncy)
                    }
                    .opacity(g.caret == nil ? 1 : 0.25).position(m).transition(.scale.combined(with: .opacity))
                if g.taps > 0 { Ripple(tint: tint).id(g.taps).position(m) }
                if let c = g.caret {
                    Capsule().fill(tint).frame(width: 3, height: c.height + 4).shadow(color: tint.opacity(0.7), radius: 5)
                        .position(at(CGPoint(x: c.midX + 1, y: c.midY))).transition(.opacity)
                }
                ForEach(g.keys) { Letter(text: $0.text, color: tint).position(d) }
            }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Hops from Fen's head to the cursor. It travels with Fen, so it never covers what's been written.
private struct Letter: View {
    var text: String, color: Color
    @State private var there = false
    var body: some View {
        Text(text).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(color)
            .scaleEffect(there ? 0.6 : 1).opacity(there ? 0 : 1).offset(x: there ? -20 : 4, y: there ? -40 : -34)
            .onAppear { withAnimation(.easeOut(duration: 0.2)) { there = true } }
    }
}

private struct Ripple: View {
    var tint: Color
    @State private var gone = false
    var body: some View {
        Circle().stroke(tint, lineWidth: gone ? 1 : 5).frame(width: 46, height: 46).scaleEffect(gone ? 2.4 : 0.7).opacity(gone ? 0 : 0.9)
            .onAppear { withAnimation(.easeOut(duration: 0.55)) { gone = true } }
    }
}
