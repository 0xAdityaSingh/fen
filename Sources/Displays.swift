import AppKit

/// The displays as Accessibility and the mouse count them: from the top left of the main one, downwards, in points. AppKit counts from the bottom left, upwards.
/// Points are the same size everywhere, whatever the display's pixels, so one place means one place on any of them.
struct Display: Equatable {
    let area: CGRect, usable: CGRect
    /// The same in AppKit's way, for windows.
    let frame: CGRect

    @MainActor static var all: () -> [Display] = { from(NSScreen.screens.map { ($0.frame, $0.visibleFrame) }) }
    /// The first is the main one, which everything is counted from.
    static func from(_ screens: [(frame: CGRect, visible: CGRect)]) -> [Display] {
        let top = screens.first?.frame.maxY ?? 0
        return screens.map { Display(area: flip($0.frame, top), usable: flip($0.visible, top), frame: $0.frame) }
    }
    static func flip(_ r: CGRect, _ top: CGFloat) -> CGRect { CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height) }
    /// The one a point is on, or the nearest: a display can go away with something still on it.
    static func at(_ p: CGPoint, in all: [Display]) -> Display? {
        func far(_ d: Display) -> CGFloat { hypot(max(d.area.minX - p.x, 0, p.x - d.area.maxX), max(d.area.minY - p.y, 0, p.y - d.area.maxY)) }
        return all.first { $0.area.contains(p) } ?? all.min { far($0) < far($1) }
    }
    /// Inside it, clear of the menu bar and Dock.
    func inside(_ p: CGPoint, by edge: CGFloat) -> CGPoint {
        let a = usable.insetBy(dx: edge, dy: edge)
        return a.isNull ? CGPoint(x: usable.midX, y: usable.midY) : CGPoint(x: min(max(p.x, a.minX), a.maxX), y: min(max(p.y, a.minY), a.maxY))
    }
}
