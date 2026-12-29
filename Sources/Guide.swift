import AppKit
import SwiftUI

/// Where Fen is, and how it moves: parked, carried by the user, or beside its own pointer while it works.
/// Points are global, from the top left of the main screen, as Accessibility and CGEvent use them.
@MainActor @Observable final class Guide {
    private(set) var helping = false        // working, beside its pointer
    private(set) var showing = Showing.away // its pointer
    private(set) var awaiting = false       // it pressed something, and nothing has changed yet
    private(set) var carried = false        // the user is holding Fen
    private(set) var pointer = CGPoint.zero // where that points
    private(set) var dot = CGPoint.zero
    private(set) var lean = 0.0
    private(set) var target: CGRect?        // outlined, in Fen's color
    private(set) var taps = 0
    private(set) var tapped: CGPoint?       // where it last clicked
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
    @ObservationIgnored private var speed = CGVector.zero
    @ObservationIgnored private var spot = CGPoint.zero     // where it's parked
    @ObservationIgnored private var home: CGPoint?          // where the user keeps it, while it's away for work
    @ObservationIgnored private var life: Task<Void, Never>?

    nonisolated static let bodySize = CGSize(width: 130, height: 130), bubbleSize = CGSize(width: 400, height: 430)

    func attach(layer: NSPanel, body: NSPanel?, bubble: NSPanel?) {
        self.layer = layer; self.body = body; self.bubble = bubble
        let kept = UserDefaults.standard.array(forKey: "spot") as? [Double] ?? []
        let area = Display.all().first?.usable ?? .zero
        dot = clamp(kept.count == 2 ? CGPoint(x: kept[0], y: kept[1]) : CGPoint(x: area.midX, y: area.maxY - 38))
        spot = dot
        arrange()
        touch()
    }

    private static func flip(_ r: CGRect) -> CGRect { Display.flip(r, Display.all().first?.frame.maxY ?? 0) }
    private static func area(_ s: Display) -> CGRect { s.area }
    private static func usable(_ s: Display) -> CGRect { s.usable }
    private static func screen(at p: CGPoint) -> Display? { Display.at(p, in: Display.all()) }
    /// Fully on screen, clear of the menu bar and Dock.
    private func clamp(_ p: CGPoint) -> CGPoint { Self.screen(at: p)?.inside(p, by: 34) ?? p }
    /// The listening bar hangs under Fen, with the answer below it, or over Fen's head in the lower half of the screen.
    var barUnder = false {
        didSet { if barUnder != oldValue { arrange(); touch(); wake() } }
    }
    static let headroom: CGFloat = 76, reach: CGFloat = 84 // Fen's own height, and from its middle to the bottom of the bar
    private(set) var middle = bubbleSize.width / 2 // where Fen's middle is across the bubble's window
    /// Where it stays. Near the bottom it moves up while there's a bar to hold.
    private var perch: CGPoint {
        guard barUnder, let s = Self.screen(at: spot) else { return spot }
        return CGPoint(x: spot.x, y: min(spot.y, Self.usable(s).maxY - Self.reach))
    }
    @ObservationIgnored private(set) var bubbleOrigin = CGPoint.zero

    /// Keeps the windows with Fen.
    private func arrange() {
        body?.setFrame(Self.flip(CGRect(x: dot.x - Self.bodySize.width / 2, y: dot.y - Self.bodySize.height / 2, width: Self.bodySize.width, height: Self.bodySize.height)), display: false)
        guard let s = Self.screen(at: dot) else { return }
        let a = Self.area(s), left = dot.x < a.midX + 60, down = dot.y > a.midY
        if left != onLeft { onLeft = left }
        if down != low { low = down }
        let size = Self.bubbleSize
        if barUnder {
            bubbleOrigin = CGPoint(x: min(max(dot.x - size.width / 2, a.minX), a.maxX - size.width), y: down ? dot.y + Self.reach - size.height : dot.y + 24)
            if abs(middle - (dot.x - bubbleOrigin.x)) > 0.5 { middle = dot.x - bubbleOrigin.x }
        } else {
            bubbleOrigin = CGPoint(x: left ? dot.x + 30 : dot.x - 30 - size.width, y: down ? dot.y + 32 - size.height : dot.y - 32)
        }
        bubble?.setFrame(Self.flip(CGRect(origin: bubbleOrigin, size: size)), display: false)
    }
    /// Displays came or went.
    func recheck() {
        spot = clamp(spot); home = home.map(clamp)
        if helping {
            // In the middle of something: stay with it if it's still on a display, or come back to one.
            pointer = clamp(pointer); dot = clamp(dot)
            cover(pointer)
        } else {
            dot = perch
            if let b = marks.first(where: { !$0.box.isNull })?.box { cover(CGPoint(x: b.midX, y: b.midY)) }
        }
        arrange()
    }
    /// Clicks pass straight through Fen while it works, so it can never be in its own way.
    func ghost(_ on: Bool) { ghosted = on; touch() }
    @ObservationIgnored private var ghosted = false
    @ObservationIgnored private var feeling: Task<Void, Never>?
    /// The bubble as drawn, within its window. Empty when there isn't one.
    @ObservationIgnored var bubbleBox = CGRect.zero { didSet { touch() } }
    @ObservationIgnored var barBox = CGRect.zero { didSet { touch() } }

    /// Whether the mouse is on the bubble.
    var underMouse: Bool { bubble?.ignoresMouseEvents == false }
    /// Only what can be seen catches clicks. Both windows are mostly empty, and AppKit would let that
    /// emptiness block whatever is underneath, so they're solid only while the mouse is on Fen or its bubble.
    func touch() {
        let m = user.at()
        let onDot = !ghosted && pen == nil && (carried || hypot(m.x - dot.x, m.y - dot.y) < 29)
        let onBubble = !ghosted && !carried && [bubbleBox, barBox].contains { $0.offsetBy(dx: bubbleOrigin.x, dy: bubbleOrigin.y).contains(m) }
        if body?.ignoresMouseEvents != !onDot { body?.ignoresMouseEvents = !onDot }
        if bubble?.ignoresMouseEvents != !onBubble { bubble?.ignoresMouseEvents = !onBubble }
        // A note shows its X while the mouse is on it. Only the X itself ever takes a click: the rest of the layer lets everything through.
        let on = helping || !marksShown ? nil : notes.first { drawn.contains($0.key) && $0.value.insetBy(dx: -10, dy: -10).contains(m) }?.key
        if on != over { withAnimation(.easeOut(duration: 0.12)) { over = on } }
        let onX = on.flatMap { notes[$0] }.map { Mark.cross($0).contains(m) } ?? false
        if layer?.ignoresMouseEvents != !onX { layer?.ignoresMouseEvents = !onX }
        // Mouse events may stop arriving while it's over us, so keep an eye on it until it leaves.
        if onDot || onBubble || on != nil, feeling == nil {
            feeling = Task { try? await Task.sleep(for: .milliseconds(60)); feeling = nil; touch() }
        }
    }

    /// The user picks Fen up.
    func carry(to p: CGPoint) {
        guard !helping else { return }
        spot = p; home = nil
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
    private(set) var over: Int?             // the note the mouse is on
    /// Where the words of each note are.
    private var notes: [Int: CGRect] { marks.isEmpty ? [:] : Mark.layout(marks, on: screen).words }
    /// The user has read this one.
    func close(_ id: Int) {
        guard marks.contains(where: { $0.id == id }) else { return }
        closed.insert(id)
        let left = marks.filter { !closed.contains($0.id) }
        if left.isEmpty { return wipe() }
        withAnimation(.easeOut(duration: 0.15)) { marks = left; over = nil }
    }
    @ObservationIgnored private var closed: Set<Int> = []
    /// Moves out from under a note, if there's room to.
    private func dodge() {
        let taken = notes.values.map { $0.insetBy(dx: -36, dy: -36) }, start = spot
        guard !carried, taken.contains(where: { $0.contains(start) }) else { return }
        let tries = taken.flatMap { r in [CGPoint(x: start.x, y: r.maxY + 2), CGPoint(x: start.x, y: r.minY - 2), CGPoint(x: r.maxX + 2, y: start.y), CGPoint(x: r.minX - 2, y: start.y)] }
        if let free = tries.filter({ p in clamp(p) == p && !taken.contains { $0.contains(p) } }).min(by: { hypot($0.x - start.x, $0.y - start.y) < hypot($1.x - start.x, $1.y - start.y) }) { spot = free }
    }
    @ObservationIgnored private var following: Task<Void, Never>?
    var screen: CGRect { Self.screen(at: CGPoint(x: origin.x + 1, y: origin.y + 1)).map(Self.area) ?? .zero }
    static func screenArea(at p: CGPoint) -> CGRect { screen(at: p).map(area) ?? .zero }

    private(set) var drawn: Set<Int> = []   // the pieces Fen has got to
    private(set) var pen: CGPoint?          // where it's drawing
    @ObservationIgnored private var hand: Task<Void, Never>?

    /// Replaces what's drawn. `follow` says where it all is by now, or nil once the window has gone.
    func draw(_ new: [Mark], follow: @escaping () async -> (marks: [Mark], shown: Bool)?) {
        following?.cancel(); hand?.cancel()
        closed = []
        func bring() { if let b = marks.first(where: { !$0.box.isNull })?.box { cover(CGPoint(x: b.midX, y: b.midY)) } }
        // What's only reworded or nudged changes where it is. Fen goes to the rest.
        let kept = new.filter { n in drawn.contains(n.id) && marks.contains { $0.id == n.id && $0.kind == n.kind && $0.points.count == n.points.count && hypot($0.box.midX - n.box.midX, $0.box.midY - n.box.midY) < 60 } }.map(\.id)
        withAnimation(.spring(duration: 0.35, bounce: 0.25)) { marks = new; marksShown = true; drawn = Set(kept) }
        bring()
        dodge()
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
                let there = now.marks.filter { !closed.contains($0.id) }
                if there != marks { marks = there; if !helping, target == nil { bring() } }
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

    /// Fen's pointer goes to a point, as good as at once, with Fen hopping after it. The real mouse stays where the user has it.
    /// The user's own hand comes first: while they use the mouse, this waits. Returns whether it had to.
    func move(to end: CGPoint, paused: (Bool) -> Void) async throws -> Bool {
        cover(end)
        awaits(false)
        if !helping { help() }
        if showing == .away { pointer = dot; show(.here) } // it comes from Fen
        var waited = false
        let start = pointer, far = hypot(end.x - start.x, end.y - start.y)
        // Slow enough to follow with your eyes, on a slight curve, like a hand.
        let time = far < 4 || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : Self.speed.time(far), bend = min(40, far * 0.08)
        var gone = 0.0, last = Date.now
        while true {
            let busy = Date.now
            while inUse() {
                if showing != .paused { show(.paused); waited = true; paused(true) }
                guard Date.now.timeIntervalSince(busy) < patience else { throw Screen.Problem(message: "The user is using the mouse. Stop, and say you'll carry on when they're done.") }
                try await Task.sleep(for: .milliseconds(50))
                last = .now
            }
            if showing == .paused { show(.here); paused(false) }
            try Run.check()
            gone += Date.now.timeIntervalSince(last); last = .now
            let k = time > 0 ? min(1, gone / time) : 1, e = k * k * (3 - 2 * k), arc = sin(.pi * e) * bend
            pointer = CGPoint(x: start.x + (end.x - start.x) * e + (far > 0 ? (end.y - start.y) / far * arc : 0), y: start.y + (end.y - start.y) * e - (far > 0 ? (end.x - start.x) / far * arc : 0))
            if k >= 1 { break }
            try await Task.sleep(for: .milliseconds(8))
        }
        pointer = end
        // A moment on the spot, so it's clear what's about to be pressed.
        if time > 0 { try await Task.sleep(for: .seconds(Self.speed == .fast ? 0.02 : 0.1)); try Run.check() }
        return waited
    }
    private func show(_ s: Showing) { if s != showing { withAnimation(.easeOut(duration: 0.12)) { showing = s } } }
    /// What comes next can't be seen, so the pointer would only mislead.
    func hidePointer() { show(.away) }
    /// Fen takes the real mouse for a moment, or gives it back.
    func hold() { show(.holding) }
    func release(at p: CGPoint) {
        show(.here)
        pointer = p
        left = user.at()
    }
    @ObservationIgnored var user = Hand()
    @ObservationIgnored var patience = 120.0    // seconds to wait for the user's hand
    /// Where Fen last left the real mouse. Anywhere else, and the user has moved it since.
    @ObservationIgnored private var left: CGPoint?
    private func inUse() -> Bool {
        if user.down() { return true }
        let now = user.at()
        if let left, hypot(now.x - left.x, now.y - left.y) < 4 { return false }
        return user.rested() < 0.5
    }
    private(set) var pressing: String?      // a shortcut, shown by the pointer while it's pressed
    @ObservationIgnored private var fading: Task<Void, Never>?
    /// Keys can't be seen, so they're written beside the pointer for a moment.
    func presses(_ keys: String) {
        if !helping { help() }
        if showing == .away { pointer = dot; show(.here) }
        cover(pointer)
        withAnimation(.easeOut(duration: 0.12)) { pressing = Self.signs(keys) }
        fading?.cancel()
        fading = Task { try? await Task.sleep(for: .seconds(1)); if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { pressing = nil } } }
    }
    static func signs(_ keys: String) -> String {
        keys.split(separator: "+").map { k in ["cmd": "⌘", "shift": "⇧", "opt": "⌥", "ctrl": "⌃", "return": "Return", "enter": "Return", "up": "↑", "down": "↓", "left": "←", "right": "→", "esc": "Esc", "escape": "Esc", "delete": "⌫", "tab": "Tab", "space": "Space"][String(k)] ?? String(k).uppercased() }.joined(separator: " ")
    }
    func awaits(_ on: Bool) { if on != awaiting { withAnimation(.easeOut(duration: 0.15)) { awaiting = on } } }
    /// Something was really pressed. Only then does it show.
    func tap() {
        if showing != .away { tapped = pointer }
        left = user.at() // some presses borrow the mouse and put it back
        taps += 1
        Sound.click.play()
    }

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
        tapped = nil
        if home == nil { home = spot }
        withAnimation(.spring(duration: 0.3, bounce: 0.3)) { helping = true }
        ghost(true)
        wake()
    }
    /// How fast the pointer goes. It changes nothing about what's done, only how easy it is to follow.
    enum Speed: String, CaseIterable { case slow, normal, fast
        /// Seconds from here to there.
        func time(_ far: CGFloat) -> Double { let normal = 0.3 + min(0.35, far / 4000); return switch self { case .slow: normal * 2; case .normal: normal; case .fast: 0.12 } }
    }
    static var speed: Speed {
        get { UserDefaults.standard.string(forKey: "pointerSpeed").flatMap(Speed.init) ?? .normal }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "pointerSpeed") }
    }
    /// Put the pointer away. Fen stays right here if there's a question about this place, or goes back to where the user keeps it, off what it worked on.
    func park(stay: Bool = false) {
        stopTyping()
        fading?.cancel(); pressing = nil
        ghost(false)
        show(.away)
        awaits(false)
        guard helping || (!stay && home != nil) else { return }
        withAnimation(.easeOut(duration: 0.25)) { helping = false }
        if stay { spot = clamp(dot) } else { spot = clamp(home ?? spot); home = nil; dodge() }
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
                if showing == .holding { let m = user.at(); if m != pointer { pointer = m } } // what the real mouse is doing, not what was planned
                let goal = !helping ? pen.map { CGPoint(x: $0.x + 26, y: $0.y + 34) } ?? (carried ? spot : perch) : caret.map { CGPoint(x: $0.maxX + 28, y: $0.maxY + 24) }
                    ?? CGPoint(x: pointer.x + 44, y: pointer.y + 46)
                let k = carried ? 900.0 : 300.0, c = carried ? 48.0 : 24.0
                speed.dx += ((goal.x - dot.x) * k - speed.dx * c) * dt
                speed.dy += ((goal.y - dot.y) * k - speed.dy * c) * dt
                let next = CGPoint(x: dot.x + speed.dx * dt, y: dot.y + speed.dy * dt)
                if hypot(next.x - dot.x, next.y - dot.y) > 0.02 { dot = next; arrange() }
                let tilt = max(-24, min(24, speed.dx * 0.03))
                if abs(tilt - lean) > 0.2 { lean += (tilt - lean) * min(1, dt * 18) }
                if !helping, !carried, pen == nil, hypot(goal.x - dot.x, goal.y - dot.y) < 0.6, hypot(speed.dx, speed.dy) < 6 {
                    dot = goal; lean = 0; speed = .zero
                    arrange()
                    touch()
                    #if !TESTS
                    let keep = home ?? spot
                    UserDefaults.standard.set([Double(keep.x), Double(keep.y)], forKey: "spot")
                    #endif
                    return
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
        let steady = g.caret != nil || g.carried || g.pen != nil
        let waiting = me.waiting && !steady
        Dot(size: 64, look: me.look, phase: steady || waiting ? .rest : me.phase, level: me.listening ? me.levels.last ?? 0 : 0, alive: !steady && !me.dark && !me.alone, gaze: me.gaze, asleep: me.dozing && !steady, effort: g.caret != nil || g.pen != nil, work: me.work, sad: me.upset, hobby: steady || me.alone ? nil : waiting ? .knit : me.hobby)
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
        let tint = me.look.color, d = at(g.dot)
        ZStack(alignment: .topLeading) {
            Color.clear
            if g.marksShown { Marks(marks: g.marks, drawn: g.drawn, tint: tint, screen: g.screen, over: g.over) { g.close($0) } }
            Group {
                if let box = g.target {
                let r = min(12, box.height / 2 + 4)
                RoundedRectangle(cornerRadius: r, style: .continuous).fill(tint.opacity(g.caret == nil ? 0.12 : 0.04))
                    .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(tint, lineWidth: 2.5))
                    .frame(width: box.width + 10, height: box.height + 10)
                    .position(at(CGPoint(x: box.midX, y: box.midY)))
                    .transition(.scale(scale: 1.25).combined(with: .opacity))
            }
            if g.helping {
                if let p = g.tapped { Ripple(tint: tint).id(g.taps).position(at(p)) }
                if g.caret == nil { PointerMark(at: at(g.pointer), showing: g.showing, tint: tint, area: g.screen.size, taps: g.taps, awaiting: g.awaiting, pressing: g.pressing) }
                if let c = g.caret {
                    Capsule().fill(tint).frame(width: 3, height: c.height + 4).shadow(color: tint.opacity(0.7), radius: 5)
                        .position(at(CGPoint(x: c.midX + 1, y: c.midY))).transition(.opacity)
                }
                ForEach(g.keys) { Letter(text: $0.text, color: tint).position(d) }
            }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
        .ignoresSafeArea()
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
        Circle().stroke(tint, lineWidth: gone ? 1 : 3).frame(width: 26, height: 26).scaleEffect(gone ? 1.8 : 0.5).opacity(gone ? 0 : 0.9)
            .onAppear { withAnimation(.easeOut(duration: 0.35)) { gone = true } }
    }
}
