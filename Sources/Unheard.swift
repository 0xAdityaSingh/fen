import AppKit

/// Another app can take Fen's keys first, and macOS tells neither of them. This notices, so Fen can offer other keys instead of staying silent.
/// It looks only while exactly those modifier keys are held, and only at the space bar. No other key is ever asked about.
@MainActor final class Unheard {
    /// Fen's own keys, the ones held now, and whether the space bar is down.
    var mine: () -> NSEvent.ModifierFlags, held: () -> NSEvent.ModifierFlags = { NSEvent.modifierFlags }, space: () -> Bool = { CGEventSource.keyState(.combinedSessionState, key: 49) }
    private let tell: () -> Void
    private var heard = Date.distantPast, missed = 0, looking: Task<Void, Never>?
    init(mine: @escaping () -> NSEvent.ModifierFlags, tell: @escaping () -> Void) { self.mine = mine; self.tell = tell }

    /// Fen's shortcut got through.
    func hears() { heard = .now; missed = 0 }
    func reset() { missed = 0 }
    private var holding: Bool { held().intersection([.control, .option, .command, .shift]) == mine() }
    /// The modifier keys changed.
    func changed() {
        guard looking == nil, holding else { return }
        looking = Task {
            defer { looking = nil }
            var down = space()
            for _ in 0..<150 where holding { // three seconds at most
                try? await Task.sleep(for: .milliseconds(20))
                let now = space()
                defer { down = now }
                guard now, !down else { continue }
                let pressed = Date.now
                try? await Task.sleep(for: .milliseconds(400))
                if heard > pressed.addingTimeInterval(-0.3) { return }
                missed += 1
                // Once can be a slip, or a slow moment.
                if missed == 2 { tell() }
                return
            }
        }
    }
}
