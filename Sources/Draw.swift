import SwiftUI

/// Something Fen draws on the screen. A few simple pieces, so the model can put together whatever a request needs.
struct Mark: Identifiable, Equatable {
    enum Kind: String, CaseIterable { case words, box, circle, arrow, line, card }
    /// A row on a card. With `done`, it gets a tick or an empty circle.
    struct Row: Equatable { var text: String, done: Bool? }
    let id: Int
    var kind: Kind, text = "", rows: [Row] = []
    var box = CGRect.null   // what it's about, or where it goes. Global points, from the top left of the main screen.
    var points: [CGPoint] = []  // for a line, or an arrow with a path of its own
    var color: Color?

    static let colors: [String: Color] = ["red": Color(0xF0574A), "green": Color(0x3FB871), "blue": Color(0x4C93F0), "yellow": Color(0xF2C230)]
    func moved(_ dx: CGFloat, _ dy: CGFloat) -> Mark { var m = self; m.box = box.offsetBy(dx: dx, dy: dy); m.points = points.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }; return m }

    static let font = NSFont.systemFont(ofSize: 14.5), widest: CGFloat = 260
    private static func size(_ s: String, _ width: CGFloat = widest) -> CGSize {
        let r = (s as NSString).boundingRect(with: CGSize(width: width, height: 400), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font])
        return CGSize(width: ceil(r.width) + 1, height: ceil(r.height))
    }
    /// How much room its words take.
    var room: CGSize {
        if kind == .card {
            let tall = rows.map { Self.size($0.text, 230) }, title = text.isEmpty ? .zero : Self.size(text, 232)
            return CGSize(width: max(title.width, (tall.map(\.width).max() ?? 0) + (rows.contains { $0.done != nil } ? 22 : 0)) + 28, height: tall.reduce(0) { $0 + $1.height + 7 } + (text.isEmpty ? 0 : title.height + 9) + 17)
        }
        guard !text.isEmpty else { return .zero }
        let s = Self.size(text)
        return CGSize(width: s.width + 22, height: s.height + 12)
    }
    /// Where the words go, so they stay on the screen, off what they're about, and off each other.
    /// An arrow's words sit at its far end, so its start is chosen here too.
    static func layout(_ marks: [Mark], on screen: CGRect) -> (words: [Int: CGRect], tails: [Int: CGPoint]) {
        var out: [Int: CGRect] = [:], tails: [Int: CGPoint] = [:]
        let area = screen.insetBy(dx: 8, dy: 8)
        // Cards take their place first, and the rest keep clear of them.
        for m in marks.filter({ $0.kind == .card }) + marks.filter({ $0.kind != .card }) where !m.box.isNull && (m.room != .zero || m.kind == .arrow) {
            let r = m.room, b = m.box, gap: CGFloat = m.kind == .circle ? 16 : 10
            func at(_ x: CGFloat, _ y: CGFloat) -> CGRect { CGRect(x: min(max(x, area.minX), area.maxX - r.width), y: min(max(y, area.minY), area.maxY - r.height), width: r.width, height: r.height) }
            let above = at(b.midX - r.width / 2, b.minY - gap - r.height), below = at(b.midX - r.width / 2, b.maxY + gap)
            let right = at(b.maxX + gap, b.midY - r.height / 2), left = at(b.minX - gap - r.width, b.midY - r.height / 2)
            let others = marks.filter { $0.id != m.id && $0.kind != .card && $0.box.width > 1 }.map(\.box)
            func free(_ t: CGRect) -> Bool { !out.values.contains { $0.intersects(t) } }
            if m.kind == .arrow, m.points.isEmpty {
                // Near first, on the side with more room, then further off.
                let side: CGFloat = b.midX < screen.midX ? 1 : -1, down: CGFloat = b.midY < screen.midY ? 1 : -1
                var starts: [CGPoint] = []
                for far: CGFloat in [0, 1, 2, 3] {
                    for s in [side, -side] { starts.append(CGPoint(x: b.midX + s * (b.width / 2 + 60 - far * 8), y: b.midY + down * (b.height / 2 + 58 + far * 38))) }
                }
                func words(_ p: CGPoint) -> CGRect { at(p.x - r.width / 2, down > 0 ? p.y + 4 : p.y - r.height - 4) }
                let start = starts.first { p in free(words(p)) && !others.contains { $0.intersects(words(p)) } } ?? starts.first { free(words($0)) } ?? starts[0]
                tails[m.id] = start
                if r != .zero { out[m.id] = words(start) }
                continue
            }
            let tries: [CGRect]
            if m.kind == .card { tries = [at(b.minX, b.minY)] }
            else if m.kind == .arrow, let p = m.points.first { tries = [at(p.x - r.width / 2, p.y + 6), at(p.x - r.width / 2, p.y - r.height - 6), at(p.x + 8, p.y - r.height / 2), at(p.x - r.width - 8, p.y - r.height / 2)] }
            else if b.width < 1, b.height < 1 { tries = [at(b.midX - r.width / 2, b.midY - r.height / 2), above, below, right, left] } // a point: right there
            else if m.kind == .words { tries = [right, left, below, above] } // beside it, clear of what's above and below
            else { tries = m.kind == .circle ? [right, left, above, below] : [above, below, right, left] } // a ring is mostly round something written, with more of it above
            out[m.id] = tries.first { t in free(t) && (b.width < 1 || !t.intersects(b)) && !others.contains { $0.intersects(t) } } ?? tries.first(where: free) ?? tries[0]
        }
        return (out, tails)
    }
    /// A card goes beside the window if there's room, or else in its top right corner.
    static func corner(_ size: CGSize, of window: CGRect, on screen: CGRect) -> CGRect {
        let beside = window.maxX + size.width + 28 < screen.maxX
        return CGRect(x: beside ? window.maxX + 14 : window.maxX - size.width - 18, y: window.minY + 54, width: size.width, height: size.height)
    }

    /// The X of a note: on its top left corner.
    static func cross(_ words: CGRect) -> CGRect { CGRect(x: words.minX - 9, y: words.minY - 9, width: 20, height: 20) }
    /// How long its lines take to draw.
    var time: Double {
        if points.count > 1 { return min(1.6, 0.35 + Self.length(points) / 700) }
        return [.box, .circle, .arrow].contains(kind) ? 0.42 : 0
    }
    /// The way the pen goes, so Fen can go with it.
    func path(from tail: CGPoint?) -> [CGPoint] {
        if points.count > 1 { return points }
        switch kind {
        case .arrow: return tail.map { [$0, CGPoint(x: box.midX, y: box.midY)] } ?? []
        case .circle:
            let w = box.width / 2 + max(8, box.width * 0.12), h = box.height / 2 + max(8, box.height * 0.12)
            return (0...24).map { (n: Int) -> CGPoint in let a = Double(n) / 24 * 2 * .pi; return CGPoint(x: box.midX + cos(a) * w, y: box.midY + sin(a) * h) }
        case .box: return [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.minX, y: box.minY)]
        default: return []
        }
    }
    static func length(_ p: [CGPoint]) -> Double {
        var all = 0.0
        for (a, b) in zip(p, p.dropFirst()) { all += Double(hypot(b.x - a.x, b.y - a.y)) }
        return all
    }
    /// The point some of the way along, from 0 to 1.
    static func along(_ p: [CGPoint], _ k: Double) -> CGPoint {
        var left = length(p) * max(0, min(1, k))
        for (a, b) in zip(p, p.dropFirst()) {
            let d = hypot(b.x - a.x, b.y - a.y)
            if left <= d, d > 0 { return CGPoint(x: a.x + (b.x - a.x) * left / d, y: a.y + (b.y - a.y) * left / d) }
            left -= d
        }
        return p.last ?? .zero
    }

    static func check() {
        let bend = [CGPoint.zero, CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 30)]
        Guard.must(along(bend, 0) == .zero && along(bend, 0.25) == CGPoint(x: 10, y: 0) && along(bend, 0.5) == CGPoint(x: 10, y: 10) && along(bend, 1) == bend[2], "along a line")
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        for kind in [Kind.box, .arrow] {
            let put = layout((0..<4).map { Mark(id: $0, kind: kind, text: "A fairly long label \($0)", box: CGRect(x: 300 + $0 * 44, y: 300, width: 36, height: 30)) }, on: screen).words
            Guard.must(put.count == 4, "every label is placed")
            for a in put { for b in put where a.key != b.key { Guard.must(!a.value.intersects(b.value), "\(kind) labels \(a.key) and \(b.key) overlap") } }
        }
        let edge = layout([Mark(id: 0, kind: .words, text: "In the corner", box: CGRect(x: 1438, y: 1, width: 0, height: 0))], on: screen).words[0]!
        Guard.must(screen.contains(edge), "a label left the screen")
        Guard.must(layout([Mark(id: 0, kind: .circle, box: CGRect(x: 9, y: 9, width: 9, height: 9))], on: screen).words.isEmpty, "no words, no label")
        Guard.must(corner(CGSize(width: 200, height: 90), of: CGRect(x: 0, y: 0, width: 800, height: 600), on: screen).minX > 800 && corner(CGSize(width: 200, height: 90), of: screen, on: screen).maxX < 1440, "card corner")
        let moved = Mark(id: 0, kind: .line, box: CGRect(x: 0, y: 0, width: 9, height: 9), points: [.zero, CGPoint(x: 9, y: 9)]).moved(5, 6)
        Guard.must(moved.points == [CGPoint(x: 5, y: 6), CGPoint(x: 14, y: 15)] && moved.box.minX == 5, "moving a line")
    }
}

/// Everything drawn, on the see-through layer that covers the screen.
struct Marks: View {
    let marks: [Mark], drawn: Set<Int>, tint: Color, screen: CGRect
    var over: Int? = nil, close: (Int) -> Void = { _ in }
    private func at(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - screen.minX, y: p.y - screen.minY) }

    var body: some View {
        let (words, tails) = Mark.layout(marks, on: screen)
        // Every line first, so none of them crosses the words.
        ForEach(marks) { m in
            if !m.box.isNull, drawn.contains(m.id) { Sketch(mark: m.moved(-screen.minX, -screen.minY), from: at(tails[m.id] ?? .zero), tint: m.color ?? tint).allowsHitTesting(false).accessibilityHidden(true) }
        }
        ForEach(marks) { m in
            if drawn.contains(m.id), let w = words[m.id] { Words(mark: m, tint: tint).frame(width: w.width, height: w.height).position(at(CGPoint(x: w.midX, y: w.midY))).transition(.scale(scale: 0.7).combined(with: .opacity)).allowsHitTesting(false) }
        }
        if let over, let w = words[over], drawn.contains(over) {
            let x = Mark.cross(w)
            Button { close(over) } label: { Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold)).foregroundStyle(.white).frame(width: x.width, height: x.height).background(Color(0x141416), in: .circle).overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 1)).contentShape(.circle) }
                .buttonStyle(.plain).accessibilityLabel("Close this note").position(at(CGPoint(x: x.midX, y: x.midY))).transition(.opacity)
        }
    }
}

/// Lines appear as if drawn by hand, from one end to the other.
private struct Sketch: View {
    let mark: Mark, from: CGPoint, tint: Color
    private var box: CGRect { mark.box }
    @State private var done = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm

    private var path: Path {
        switch mark.kind {
        case .box: Path(roundedRect: box.insetBy(dx: -4, dy: -4), cornerRadius: min(10, box.height / 2 + 2), style: .continuous)
        case .circle: Path(ellipseIn: box.insetBy(dx: -max(8, box.width * 0.12), dy: -max(8, box.height * 0.12)))
        case .line: Path { $0.addLines(mark.points) }
        case .arrow where mark.points.count > 1:
            Path { p in p.addLines(mark.points); head(&p, at: mark.points.last!, from: mark.points[mark.points.count - 2]) }
        case .arrow:
            Path { p in
                // Stops just short of what it points at.
                let c = CGPoint(x: box.midX, y: box.midY), dx = from.x - c.x, dy = from.y - c.y, far = max(1, hypot(dx, dy))
                let edge = min(box.width / 2 / max(0.01, abs(dx / far)), box.height / 2 / max(0.01, abs(dy / far))) + 7
                let tip = CGPoint(x: c.x + dx / far * edge, y: c.y + dy / far * edge), bend = CGPoint(x: (from.x + tip.x) / 2 + dy / far * 14, y: (from.y + tip.y) / 2 - dx / far * 14)
                p.move(to: from); p.addQuadCurve(to: tip, control: bend)
                head(&p, at: tip, from: bend)
            }
        case .words, .card: Path()
        }
    }
    private func head(_ p: inout Path, at tip: CGPoint, from: CGPoint) {
        let a = atan2(tip.y - from.y, tip.x - from.x)
        p.move(to: CGPoint(x: tip.x - 12 * cos(a - 0.5), y: tip.y - 12 * sin(a - 0.5))); p.addLine(to: tip); p.addLine(to: CGPoint(x: tip.x - 12 * cos(a + 0.5), y: tip.y - 12 * sin(a + 0.5)))
    }
    var body: some View {
        let style = StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
        ZStack {
            path.trim(from: 0, to: done).stroke(.black.opacity(0.28), style: .init(lineWidth: 6, lineCap: .round, lineJoin: .round)) // so it shows on any background
            path.trim(from: 0, to: done).stroke(tint, style: style)
        }
        .onAppear { withAnimation(calm ? nil : .linear(duration: mark.time)) { done = 1 } }
    }
}

private struct Words: View {
    let mark: Mark, tint: Color
    var body: some View {
        // Colored words need the dark to be read.
        let dark = Written.dark || mark.kind == .words && mark.color != nil, ink = dark ? Color.white : Written.ink
        if mark.kind != .card, mark.kind != .words || mark.color == nil {
            Written(text: mark.text, pen: tint, size: 14.5, room: CGSize(width: 11, height: 6), corner: 13).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else { Group {
            if mark.kind == .card {
                VStack(alignment: .leading, spacing: 7) {
                    if !mark.text.isEmpty { Text(mark.text).foregroundStyle(ink.opacity(0.62)).padding(.bottom, 2) }
                    ForEach(Array(mark.rows.enumerated()), id: \.offset) { _, l in
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            if let done = l.done { Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 13, weight: .semibold)).foregroundStyle(done ? tint : ink.opacity(0.4)).frame(width: 15) }
                            Text(l.text).foregroundStyle(ink.opacity(l.done == true ? 0.55 : 1)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else { Text(mark.text).multilineTextAlignment(.center).contentTransition(.numericText()).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .font(Font(Mark.font as CTFont)).foregroundStyle(mark.kind == .words ? mark.color ?? ink : ink)
        .background { Written.card(mark.kind == .card ? 16 : 13, dark: dark) } }
    }
}
