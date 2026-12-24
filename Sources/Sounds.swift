import AppKit

/// Fen's little noises, worked out from the same recipes as the film's (video/source/score.py), so there are no sound files.
@MainActor enum Sound {
    case listen, rest, click, ask, done, oops

    static var on = UserDefaults.standard.object(forKey: "sounds") as? Bool ?? true { didSet { UserDefaults.standard.set(on, forKey: "sounds") } }
    private static var made: [Sound: NSSound] = [:]

    func play() {
        guard Self.on else { return }
        let s = Self.made[self] ?? NSSound(data: wav)
        Self.made[self] = s
        s?.stop() // from the start again, if it's still ringing
        s?.play()
    }

    private static let rate = 44100.0
    /// A round pop that drops a little in pitch.
    private static func pop(_ f: Double, _ t: Double) -> Double { t < 0 ? 0 : sin(2 * .pi * f * (t + 0.027 * (1 - exp(-t / 0.03)))) * exp(-t / 0.035) * min(t / 0.002, 1) }
    private static func tap(_ t: Double) -> Double { t < 0 ? 0 : 0.35 * .random(in: -1...1) * exp(-t / 0.003) + 0.6 * sin(2 * .pi * 1150 * t) * exp(-t / 0.008) }

    /// What it sounds like `t` seconds in, from -1 to 1.
    private func wave(_ t: Double) -> Double {
        switch self {
        case .listen: 0.40 * Self.pop(420, t) + 0.40 * Self.pop(630, t - 0.08)
        case .rest: 0.30 * Self.pop(560, t) + 0.30 * Self.pop(375, t - 0.08)
        case .click: 0.28 * Self.tap(t) + 0.16 * Self.tap(t - 0.08)
        case .ask: 0.48 * Self.pop(380, t) + 0.48 * Self.pop(570, t - 0.10)
        case .done: 0.38 * Self.pop(640, t) + 0.34 * Self.pop(860, t - 0.09)
        case .oops: 0.40 * Self.pop(330, t) + 0.40 * Self.pop(247, t - 0.13)
        }
    }
    var wav: Data {
        let n = Int(Self.rate * 0.4)
        var d = Data()
        func add<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d += Data("RIFF".utf8); add(UInt32(36 + n * 2)); d += Data("WAVEfmt ".utf8); add(UInt32(16)); add(UInt16(1)); add(UInt16(1))
        add(UInt32(Self.rate)); add(UInt32(Self.rate) * 2); add(UInt16(2)); add(UInt16(16)); d += Data("data".utf8); add(UInt32(n * 2))
        for i in 0..<n { add(Int16(max(-1, min(1, wave(Double(i) / Self.rate))) * 32000)) }
        return d
    }
}
