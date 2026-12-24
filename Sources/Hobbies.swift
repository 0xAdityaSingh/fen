import SwiftUI

/// What it does when nobody needs it. Movements are worked out from the clock, so the face and the thing it's holding agree.
enum Hobby: CaseIterable {
    case knit, read, tea, music, bubbles, butterfly

    static var now: Double { Date.now.timeIntervalSinceReferenceDate }
    /// 0 with the mug down, 1 while drinking.
    static func sip(_ t: Double) -> Double { let p = t.truncatingRemainder(dividingBy: 6.5); return p < 3.6 ? 0 : p < 4.3 ? ease((p - 3.6) / 0.7) : p < 5.4 ? 1 : p < 6 ? ease((6 - p) / 0.6) : 0 }
    /// Flies about, and now and then rests on its head.
    static func flight(_ t: Double) -> (at: CGPoint, resting: Bool) {
        let p = t.truncatingRemainder(dividingBy: 11), away = p < 7 ? 1.0 : p < 7.8 ? 1 - ease((p - 7) / 0.8) : p < 10.2 ? 0 : ease((p - 10.2) / 0.8)
        let free = CGPoint(x: sin(t * 1.1) * 38, y: -20 + sin(t * 1.9) * 20)
        return (CGPoint(x: 4 + (free.x - 4) * away, y: -23 + (free.y + 23) * away), away == 0)
    }
    private static func ease(_ v: Double) -> Double { let k = max(0, min(1, v)); return k * k * (3 - 2 * k) }
}

/// The thing it's busy with, drawn a dozen times a second: like stop-motion, and easy on the battery.
struct Prop: View {
    var hobby: Hobby, color: Color, size: CGFloat
    @State private var began = Hobby.now
    @Environment(\.accessibilityReduceMotion) private var calm
    private let cream = Color(0xF4EEE2), wood = Color(0xC79A63), ink = Color(0x2B2C33)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12, paused: calm)) { time in
            Canvas { c, box in
                c.translateBy(x: box.width / 2, y: box.height / 2)
                c.scaleBy(x: size / 64, y: size / 64)
                let t = time.date.timeIntervalSinceReferenceDate
                switch hobby {
                case .knit: knit(c, t)
                case .read: read(c, t)
                case .tea: tea(c, t)
                case .music: notes(c, t)
                case .bubbles: bubbles(c, t)
                case .butterfly: butterfly(c, t)
                }
            }
        }
        .frame(width: size * 2, height: size * 2).allowsHitTesting(false).accessibilityHidden(true)
    }
    private func line(_ from: CGPoint, _ to: CGPoint) -> Path { Path { $0.move(to: from); $0.addLine(to: to) } }

    private func knit(_ c: GraphicsContext, _ t: Double) {
        var c = c
        c.translateBy(x: 0, y: 7)
        // The scarf gets longer, a stripe at a time.
        let rows = min(7, 2 + Int((t - began) / 5))
        for i in 0..<rows { c.fill(Path(roundedRect: CGRect(x: -9, y: 20 + Double(i) * 3.4, width: 18, height: 3.9), cornerRadius: 1.2), with: .color(i % 3 == 2 ? cream : color)) }
        let ball = CGPoint(x: 29, y: 29), a = t * 1.2
        c.stroke(Path { $0.move(to: CGPoint(x: 8, y: 21)); $0.addCurve(to: ball, control1: CGPoint(x: 22, y: 14 + sin(t * 3) * 2), control2: CGPoint(x: 18, y: 36)) }, with: .color(color), lineWidth: 1.3)
        c.fill(Path(ellipseIn: CGRect(x: ball.x - 7, y: ball.y - 7, width: 14, height: 14)), with: .color(color))
        for k in 0..<3 { c.stroke(Path { $0.addArc(center: ball, radius: 2 + Double(k) * 1.9, startAngle: .radians(a + Double(k)), endAngle: .radians(a + Double(k) + 2.2), clockwise: false) }, with: .color(cream.opacity(0.75)), lineWidth: 0.9) }
        for side in [-1.0, 1.0] {
            let w = sin(t * 7 + (side > 0 ? 1.6 : 0)) * 2.6, end = CGPoint(x: side * 19, y: 14 + w)
            c.stroke(line(CGPoint(x: -side * 7, y: 23 - w * 0.4), end), with: .color(wood), style: .init(lineWidth: 2.2, lineCap: .round))
            c.fill(Path(ellipseIn: CGRect(x: end.x - 2.2, y: end.y - 2.2, width: 4.4, height: 4.4)), with: .color(ink))
        }
    }
    private func read(_ c: GraphicsContext, _ t: Double) {
        func page(_ w: Double, lift: Double = 0) -> Path { Path { $0.move(to: CGPoint(x: 0, y: 18)); $0.addQuadCurve(to: CGPoint(x: w, y: 15 - lift), control: CGPoint(x: w * 0.5, y: 13 - lift)); $0.addLine(to: CGPoint(x: w, y: 32 - lift)); $0.addQuadCurve(to: CGPoint(x: 0, y: 35), control: CGPoint(x: w * 0.5, y: 30 - lift)); $0.closeSubpath() } }
        for s in [-1.0, 1.0] {
            var b = c; b.translateBy(x: 0, y: 1.8); b.fill(page(s * 23), with: .color(color))
            c.fill(page(s * 21), with: .color(cream))
            for k in 0..<3 { c.stroke(line(CGPoint(x: s * 4, y: 20.5 + Double(k) * 4), CGPoint(x: s * (k == 2 ? 12 : 17), y: 18.8 + Double(k) * 4)), with: .color(ink.opacity(0.28)), lineWidth: 1.1) }
        }
        let p = t.truncatingRemainder(dividingBy: 5)
        if p < 0.7 { let k = cos(p / 0.7 * .pi); c.fill(page(21 * k, lift: sin(p / 0.7 * .pi) * 6), with: .color(cream)); c.stroke(page(21 * k, lift: sin(p / 0.7 * .pi) * 6), with: .color(ink.opacity(0.15)), lineWidth: 0.6) }
        c.stroke(line(CGPoint(x: 0, y: 18), CGPoint(x: 0, y: 35)), with: .color(ink.opacity(0.3)), lineWidth: 0.9)
    }
    private func tea(_ c: GraphicsContext, _ t: Double) {
        let up = Hobby.sip(t)
        var m = c
        m.translateBy(x: 2, y: 28 - up * 10); m.rotate(by: .degrees(-16 * up))
        if up < 0.3 { for k in 0..<2 { let x = Double(k) * 6 - 3; m.stroke(Path { p in for i in 0...8 { let y = -10 - Double(i) * 1.4, q = CGPoint(x: x + sin(Double(i) * 0.8 + t * 3 + Double(k)) * 1.5, y: y); if i == 0 { p.move(to: q) } else { p.addLine(to: q) } } }, with: .color(.white.opacity(0.75)), style: .init(lineWidth: 1.6, lineCap: .round)) } }
        m.stroke(Path(ellipseIn: CGRect(x: 6, y: -4.5, width: 9, height: 9)), with: .color(cream), lineWidth: 2.4)
        m.fill(Path(roundedRect: CGRect(x: -10, y: -8, width: 20, height: 17), cornerSize: .init(width: 4.5, height: 4.5)), with: .color(cream))
        m.stroke(Path(roundedRect: CGRect(x: -10, y: -8, width: 20, height: 17), cornerSize: .init(width: 4.5, height: 4.5)), with: .color(ink.opacity(0.18)), lineWidth: 0.8)
        m.fill(Path(CGRect(x: -10, y: -1, width: 20, height: 4)), with: .color(color))
    }
    private func notes(_ c: GraphicsContext, _ t: Double) {
        for k in 0..<3 {
            let p = (t / 2.6 + Double(k) / 3).truncatingRemainder(dividingBy: 1), side: Double = k % 2 == 0 ? 1 : -1
            var n = c; n.opacity = min(1, p * 5) * (1 - p)
            n.draw(Text(k == 1 ? "♫" : "♪").font(.system(size: 15, weight: .bold)).foregroundStyle(color), at: CGPoint(x: side * (30 + sin(p * 7) * 4 + p * 6), y: 4 - p * 46))
        }
    }
    private func bubbles(_ c: GraphicsContext, _ t: Double) {
        for k in 0..<5 {
            let p = (t / 4.2 + Double(k) * 0.2).truncatingRemainder(dividingBy: 1), r = (2.5 + Double((k * 7) % 5)) * min(1, p * 5)
            let at = CGPoint(x: 15 + min(1, p * 2.5) * 15 + p * Double(k) * 3 + sin(p * 9 + Double(k)) * 2.5, y: 21 - p * 70), box = CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)
            var b = c; b.opacity = p > 0.92 ? 0 : 1 // pop
            b.fill(Path(ellipseIn: box), with: .color(.white.opacity(0.28))); b.stroke(Path(ellipseIn: box), with: .color(color.opacity(0.85)), lineWidth: 1.1)
            b.fill(Path(ellipseIn: CGRect(x: at.x - r * 0.55, y: at.y - r * 0.6, width: r * 0.5, height: r * 0.4)), with: .color(.white))
        }
    }
    private func butterfly(_ c: GraphicsContext, _ t: Double) {
        let f = Hobby.flight(t), open = f.resting ? 0.55 + 0.35 * sin(t * 2.4) : 0.35 + 0.65 * abs(sin(t * 13))
        var b = c
        b.translateBy(x: f.at.x, y: f.at.y); b.rotate(by: .degrees(f.resting ? 0 : cos(t * 1.1) * 18))
        for s in [-1.0, 1.0] {
            b.fill(Path(ellipseIn: CGRect(x: s > 0 ? 0 : -9 * open, y: -7, width: 9 * open, height: 8)), with: .color(Color(0x6FA8DC)))
            b.fill(Path(ellipseIn: CGRect(x: s > 0 ? 0 : -6.5 * open, y: -0.5, width: 6.5 * open, height: 6)), with: .color(Color(0xA9CDEB)))
        }
        b.stroke(line(CGPoint(x: 0, y: -5), CGPoint(x: 0, y: 4)), with: .color(ink), style: .init(lineWidth: 1.7, lineCap: .round))
    }
}

/// Worn, so these move with the head.
struct Headphones: View {
    var color: Color, size: CGFloat
    var body: some View {
        Canvas { c, box in
            c.translateBy(x: box.width / 2, y: box.height / 2)
            c.scaleBy(x: size / 64, y: size / 64)
            c.stroke(Path { $0.move(to: CGPoint(x: -27, y: 4)); $0.addCurve(to: CGPoint(x: 27, y: 4), control1: CGPoint(x: -25, y: -27), control2: CGPoint(x: 25, y: -27)) }, with: .color(Color(0x2B2C33)), style: .init(lineWidth: 3.2, lineCap: .round))
            for s in [-1.0, 1.0] {
                c.fill(Path(roundedRect: CGRect(x: s * 28 - 4.5, y: -3, width: 9, height: 16), cornerRadius: 4.5), with: .color(Color(0x2B2C33)))
                c.fill(Path(roundedRect: CGRect(x: s * 30 - 2.5, y: 0, width: 5, height: 10), cornerRadius: 2.5), with: .color(color))
            }
        }
        .frame(width: size * 1.3, height: size * 1.3)
    }
}
