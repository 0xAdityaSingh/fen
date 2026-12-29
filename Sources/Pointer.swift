import SwiftUI

/// The user's own mouse, as Fen sees it. Tests put a pretend one here.
struct Hand {
    var at: () -> CGPoint = { CGEvent(source: nil)?.location ?? .zero }
    var down: () -> Bool = { CGEventSource.buttonState(.combinedSessionState, button: .left) }
    /// Seconds since the mouse last moved, whoever moved it.
    var rested: () -> Double = { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved) }
}

/// Fen's own pointer. It's a picture on a layer that clicks pass through: macOS has one real pointer, and an app can't add another that other apps feel.
/// So it shows what Fen does, and never does it. Fen presses most things without any mouse. For the rest it borrows the user's, and then this says so.
enum Showing: Equatable {
    case away
    /// Going to something, or resting where Fen last acted.
    case here
    /// The user is using the mouse, so Fen is waiting.
    case paused
    /// Fen has the real mouse, for a drag.
    case holding
    var says: String? { switch self { case .paused: "Paused while you use the mouse"; case .holding: "Using your mouse"; case .away, .here: nil } }
}

struct Arrow: Shape {
    static let size = CGSize(width: 15, height: 23)
    /// The tip is the top left corner, so that's the spot it means.
    func path(in r: CGRect) -> Path {
        Path { p in
            p.addLines([(0, 0), (0, 19.5), (4.7, 15.2), (7.8, 22.4), (11, 21), (7.9, 13.9), (14.2, 13.9)].map { CGPoint(x: r.minX + $0.0, y: r.minY + $0.1) })
            p.closeSubpath()
        }
    }
}

/// The pointer as drawn. `at` is its tip, within `area`.
struct PointerMark: View {
    let at: CGPoint, showing: Showing, tint: Color, area: CGSize, taps: Int
    var awaiting = false, pressing: String? = nil

    var body: some View {
        if showing != .away {
            ZStack(alignment: .topLeading) {
                Color.clear
                // The real pointer is always on top, so while Fen holds it, a ring around it shows who has it.
                if showing == .holding { Circle().strokeBorder(tint, lineWidth: 3).frame(width: 38, height: 38).offset(x: at.x - 14, y: at.y - 10) } else {
                    Arrow().fill(tint).overlay(Arrow().stroke(.white, style: .init(lineWidth: 1.8, lineJoin: .round)))
                        .frame(width: Arrow.size.width, height: Arrow.size.height)
                        .shadow(color: .black.opacity(0.35), radius: 2.5, y: 1.5)
                        .keyframeAnimator(initialValue: 1.0, trigger: taps) { v, s in v.scaleEffect(s, anchor: .topLeading) } keyframes: { _ in
                            CubicKeyframe(0.78, duration: 0.07); SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                        }
                        .opacity(showing == .paused ? 0.45 : 1).offset(x: at.x, y: at.y)
                }
                if let words = showing.says ?? pressing ?? (awaiting ? "Waiting for a response" : nil) {
                    let spot = Self.label(for: words, at: at, in: area)
                    Text(words).font(Font(Self.font as CTFont)).foregroundStyle(Written.ink).frame(width: spot.width, height: spot.height)
                        .background { Written.card(spot.height / 2) }.offset(x: spot.minX, y: spot.minY).transition(.opacity)
                }
            }
            .transition(.opacity)
        }
    }
    static let font = NSFont.systemFont(ofSize: 12, weight: .medium)
    /// Up and to the right, clear of Fen, who sits below. Near an edge it goes to the other side.
    static func label(for words: String, at p: CGPoint, in area: CGSize) -> CGRect {
        let w = ceil((words as NSString).size(withAttributes: [.font: font]).width) + 22, h: CGFloat = 24
        let x = p.x + 22 + w > area.width - 6 ? p.x - 12 - w : p.x + 22, y = p.y - 34 < 6 ? p.y + 28 : p.y - 34
        return CGRect(x: min(max(x, 6), max(6, area.width - w - 6)), y: min(max(y, 6), max(6, area.height - h - 6)), width: w, height: h)
    }
}
