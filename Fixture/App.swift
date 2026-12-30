import AppKit

/// A small app that exists only to be clicked by Fen's tests. It says on its output exactly what reached it, and does what it's told on its input.
/// Nothing in it is real, and nothing else on the Mac is touched by it.
final class Pad: NSView {
    var note: (String) -> Void = { _ in }
    override var acceptsFirstResponder: Bool { true }
    override func draw(_: NSRect) { NSColor.systemTeal.withAlphaComponent(0.35).setFill(); bounds.fill() }
    private func at(_ e: NSEvent) -> String { let p = convert(e.locationInWindow, from: nil); return "\(Int(p.x)),\(Int(bounds.height - p.y))" }
    override func mouseDown(with e: NSEvent) { note("pad down \(e.clickCount) at \(at(e))") }
    override func mouseUp(with e: NSEvent) { note("pad up \(e.clickCount) at \(at(e))") }
    override func mouseDragged(with e: NSEvent) { note("pad drag") }
    override func rightMouseDown(with e: NSEvent) { note("pad right at \(at(e))") }
    override func keyDown(with e: NSEvent) { note("pad key \(e.keyCode)") }
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .image }
    override func accessibilityLabel() -> String? { "Pad" }
}
final class Row: NSTableCellView {}
@main final class Fixture: NSObject, NSApplicationDelegate, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    var window: NSWindow!, second: NSWindow?, status = NSTextField(labelWithString: "Ready"), rows = (1...40).map { "Row \($0)" }, table = NSTableView(), name = NSTextField(), other = NSTextField(), secret = NSSecureTextField(), notes = NSTextView(), slider = NSSlider(), extra = NSStackView()
    var buttons: [String: NSButton] = [:], timer: Timer?
    func say(_ s: String) { print(s); fflush(stdout) }
    func note(_ s: String) { say(s); status.stringValue = s }
    func button(_ t: String) -> NSButton { let b = NSButton(title: t, target: self, action: #selector(press)); buttons[t] = b; return b }
    @objc func press(_ b: NSButton) { note("button \(b.title)"); if b.title == "Slow answer" { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.status.stringValue = "The slow answer came" } } }
    @objc func menu(_ i: NSMenuItem) { note("menu \(i.title)") }
    @objc func double(_: Any?) { note("double \(rows[max(0, table.clickedRow >= 0 ? table.clickedRow : table.selectedRow)])") }
    @objc func slid(_ s: NSSlider) { note("slider \(Int(s.doubleValue))") }
    func applicationDidFinishLaunching(_: Notification) {
        let main = NSMenu(), item = NSMenuItem(); main.addItem(item); let sub = NSMenu(); item.submenu = sub; sub.addItem(NSMenuItem(title: "Quit fixture", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
        let edit = NSMenuItem(); main.addItem(edit); let e = NSMenu(title: "Edit"); edit.submenu = e; e.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")); for (t, k) in [("Show Next Tab", "}"), ("Shift Left", "[")] { let i = NSMenuItem(title: t, action: #selector(menu), keyEquivalent: k); i.target = self; e.addItem(i) }; NSApp.mainMenu = main
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 620), styleMask: [.titled, .closable], backing: .buffered, defer: false); window.title = "Fen fixture (a test, nothing real)"; window.isReleasedWhenClosed = false
        let pad = Pad(); pad.note = { [weak self] in self?.note($0) }; pad.translatesAutoresizingMaskIntoConstraints = false; pad.heightAnchor.constraint(equalToConstant: 90).isActive = true
        let context = NSMenu(); for t in ["Copy name", "Rename", "Delete row"] { let i = NSMenuItem(title: t, action: #selector(menu), keyEquivalent: ""); i.target = self; context.addItem(i) }
        table.menu = context; table.addTableColumn(NSTableColumn(identifier: .init("c"))); table.headerView = nil; table.dataSource = self; table.delegate = self; table.doubleAction = #selector(double); table.target = self
        let scroll = NSScrollView(); scroll.documentView = table; scroll.hasVerticalScroller = true; scroll.translatesAutoresizingMaskIntoConstraints = false; scroll.heightAnchor.constraint(equalToConstant: 150).isActive = true
        for (f, l) in [(name, "Name"), (other, "Other"), (secret, "Password")] { f.placeholderString = l; f.setAccessibilityLabel(l); f.delegate = self }
        notes.setAccessibilityLabel("Notes"); notes.isRichText = false; let ns = NSScrollView(); ns.documentView = notes; ns.translatesAutoresizingMaskIntoConstraints = false; ns.heightAnchor.constraint(equalToConstant: 50).isActive = true; notes.frame = NSRect(x: 0, y: 0, width: 560, height: 50)
        slider.minValue = 0; slider.maxValue = 100; slider.target = self; slider.action = #selector(slid); slider.setAccessibilityLabel("Volume")
        let bar = NSStackView(views: ["Plain", "Slow answer", "Archive", "Swap me"].map(button)), fields = NSStackView(views: [name, other, secret]); fields.distribution = .fillEqually
        extra.orientation = .vertical
        let all = NSStackView(views: [bar, status, fields, ns, slider, pad, scroll, extra]); all.orientation = .vertical; all.alignment = .leading; all.edgeInsets = NSEdgeInsets(top: 12, left: 14, bottom: 12, right: 14); all.translatesAutoresizingMaskIntoConstraints = false
        window.contentView!.addSubview(all); NSLayoutConstraint.activate([all.topAnchor.constraint(equalTo: window.contentView!.topAnchor), all.leadingAnchor.constraint(equalTo: window.contentView!.leadingAnchor), all.trailingAnchor.constraint(equalTo: window.contentView!.trailingAnchor)] + [pad, scroll, ns, slider, fields].map { $0.widthAnchor.constraint(equalToConstant: 610) })
        window.center(); window.level = .floating; window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        FileHandle.standardInput.readabilityHandler = { h in let d = h.availableData; if d.isEmpty { exit(0) }; for l in String(decoding: d, as: UTF8.self).split(separator: "\n") { DispatchQueue.main.async { self.run(String(l)) } } }
        Timer.scheduledTimer(withTimeInterval: 240, repeats: false) { _ in exit(0) } // never left behind
        say("ready")
    }
    /// What a test can make happen, with the timing it wants.
    func run(_ line: String) {
        let w = line.split(separator: " ", maxSplits: 1).map(String.init), a = w.count > 1 ? w[1] : ""
        switch w[0] {
        case "swap": let old = buttons["Swap me"]!, new = button("Swap me"), s = old.superview as! NSStackView, n = s.arrangedSubviews.firstIndex(of: old)!; s.removeArrangedSubview(old); old.removeFromSuperview(); s.insertArrangedSubview(new, at: n) // the same name, another button
        case "rename": buttons["Plain"]!.title = a
        case "focus": window.makeFirstResponder(a == "other" ? other : a == "none" ? nil : name)
        case "block": Thread.sleep(forTimeInterval: Double(a) ?? 1)
        case "window": second = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 160), styleMask: [.titled], backing: .buffered, defer: false); second!.title = "Second window"; second!.level = .floating; second!.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; second!.isReleasedWhenClosed = false; second!.contentView!.addSubview(NSButton(title: "Plain", target: self, action: #selector(press))); second!.center(); second!.makeKeyAndOrderFront(nil)
        case "notes": notes.string = a.replacingOccurrences(of: "⏎", with: "\n"); window.makeFirstResponder(notes); notes.setSelectedRange(NSRange(location: notes.string.utf16.count, length: 0))
        case "send": let b = button("Send"); extra.addArrangedSubview(b)
        case "nosend": extra.arrangedSubviews.forEach { $0.removeFromSuperview() }
        case "close": second?.close(); second = nil; window.makeKeyAndOrderFront(nil)
        case "move": let p = a.split(separator: ",").compactMap { Double($0) }; window.setFrameOrigin(NSPoint(x: p[0], y: p[1]))
        case "many": extra.arrangedSubviews.forEach { $0.removeFromSuperview() }; for i in 0..<(Int(a) ?? 0) { let b = NSButton(title: "Item \(i)", target: self, action: #selector(press)); extra.addSubview(b); b.frame = NSRect(x: (i % 12) * 50, y: 0, width: 48, height: 16) }
        case "clear": [name, other, secret].forEach { $0.stringValue = "" }; notes.string = ""; status.stringValue = "Ready"; slider.doubleValue = 0; table.deselectAll(nil); table.scrollRowToVisible(0)
        case "values": say("values name=\(name.stringValue)|other=\(other.stringValue)|secret=\(secret.stringValue)|notes=\(notes.string.replacingOccurrences(of: "\n", with: "⏎"))|slider=\(Int(slider.doubleValue))|top=\(table.rows(in: table.visibleRect).location)")
        case "front": NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil)
        case "quit": exit(0)
        default: say("? \(line)") ; return
        }
        say("did \(line)")
    }
    func numberOfRows(in _: NSTableView) -> Int { rows.count }
    func tableView(_: NSTableView, viewFor _: NSTableColumn?, row r: Int) -> NSView? { let c = Row(), t = NSTextField(labelWithString: rows[r]); t.frame = NSRect(x: 4, y: 0, width: 300, height: 18); c.addSubview(t); c.textField = t; return c }
    static func main() { let a = NSApplication.shared, d = Fixture(); a.delegate = d; a.setActivationPolicy(.regular); withExtendedLifetime(d) { a.run() } }
}
