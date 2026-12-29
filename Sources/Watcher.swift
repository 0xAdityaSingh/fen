import Foundation

/// The time, and waiting. Tests bring a clock of their own.
struct Pace {
    var now: () -> Double = { Date.now.timeIntervalSinceReferenceDate }
    var sleep: (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
}

/// Keeps an eye on the one window a job is working in while the model thinks, so what happens meanwhile isn't missed.
/// What it sees is advice: it can say that something flashed by, that a page answered late, or what's only a clock.
/// It never acts, never talks to the model, and is never what a click is decided on. For that the window is read again.
@MainActor final class Watcher {
    enum Ending: Equatable { case stopped, enough, gone, heavy, refused }
    /// Per step: at most this many reads, for this long, and this often.
    static let reads = 40, seconds = 30.0, soonest = 0.4, latest = 2.0

    /// Said something and took it back, such as “Saved”. Without numbers: there's nothing left to click.
    private(set) var flashes: [String] = []
    /// Plain text that keeps counting by itself, without its numbers.
    private(set) var ticks: Set<String> = []
    /// What else happened, in Fen's own words. The only thing in it from outside is a window's title, in quotes.
    private(set) var news: [String] = []
    private(set) var ending: Ending?
    /// Small grey copies compared so far. They're made and compared on this Mac, and dropped at once.
    private(set) var glances = 0
    private(set) var count = 0
    private var task: Task<Void, Never>?, turn = 0

    /// `may`: whether Fen may still read this app. Asked before every read, and again before anything read is kept.
    func watch(from base: Screen.Glimpse, for run: Run?, pace: Pace, may: @escaping () -> Bool, concerns: @escaping (String) -> Bool, peek: @escaping () async throws -> Screen.Peek, glance: (() async -> [UInt8]?)? = nil, elsewhere: @escaping () -> Bool = { false }, changed: @escaping () -> Void, ended: @escaping () -> Void = {}) {
        stop()
        turn += 1; count = 0; ending = nil; glances = 0
        let mine = turn
        /// Still wanted. A read can take a moment, and by then the job may be over or another watch may have begun.
        @MainActor func on() -> Bool { mine == turn && !Task.isCancelled && run?.isOn != false }
        let job = Task { [weak self] in
            guard let self else { return }
            var last = base, gap = Self.soonest, misses = 0, slow = 0, told = false, counted: [String: Int] = [:]
            var base = base, moves = 0, away = false, picture: [UInt8]?, sameWords = true
            let began = pace.now()
            @MainActor func end(_ e: Ending) { if mine == turn { ending = e; if e == .refused { flashes = []; news = [] }; ended() } }
            while count < Self.reads, pace.now() - began < Self.seconds {
                do { try await pace.sleep(gap) } catch { return end(.stopped) }
                guard on() else { return end(.stopped) }
                guard may() else { return end(.refused) }
                guard let seen = try? await peek() else {
                    // Between two pages there may be nothing to read for a moment.
                    count += 1; misses += 1
                    if misses > 1 { return end(.gone) }
                    continue
                }
                guard on() else { return end(.stopped) }
                guard may() else { return end(.refused) }
                count += 1; misses = 0
                guard seen.view.app == base.app else { return end(.gone) }
                if !away, elsewhere() { away = true; tell("The user has switched to another app.") }
                if seen.view.window != last.window {
                    // Another window of the same app. It's the one that counts now, and nothing in it is compared with the old one.
                    moves += 1
                    if moves > 3 { return end(.gone) }
                    tell("Another window came to the front: “\(Self.short(seen.view.lines.dropFirst().first?.replacing("Window: ", with: "", maxReplacements: 1) ?? "", 80))”.")
                    base = seen.view; last = seen.view; picture = nil; gap = Self.soonest
                    if !told { told = true; changed() }
                    continue
                }
                if seen.cost > 0.5 { slow += 1; if slow > 1 { return end(.heavy) } }
                gap = min(Self.latest, max(gap * 1.15, seen.cost * 4))
                if seen.rushed { continue } // half a window looks like things went missing
                for t in Screen.ticking(last, seen.view) where !concerns(t.line) { counted[t.gist, default: 0] += 1; if counted[t.gist]! > 1 { ticks.insert(t.gist) } }
                let was = Set(base.lines.map(Screen.bare)), now = Set(seen.view.lines.map(Screen.bare)), gists = Set(seen.view.lines.map { Screen.gist(Screen.bare($0)) })
                for l in last.lines.map(Screen.bare) where !was.contains(l) && !now.contains(l) && !gists.contains(Screen.gist(l)) && !flashes.contains(l) && flashes.count < 3 { flashes.append(l) }
                if !told, Screen.moved(from: base, to: seen.view, ticks: ticks.union(counted.keys)) { told = true; gap = Self.soonest; changed() }
                sameWords = seen.view.lines == last.lines
                last = seen.view
                // Some things show only as a picture. Every other look, and only while that stays cheap.
                if let glance, count % 2 == 0, seen.cost < 0.25 {
                    let now = await glance()
                    guard on() else { return end(.stopped) }
                    guard may() else { return end(.refused) }
                    guard let now else { continue } // not allowed, or no picture this time: words are still watched
                    glances += 1
                    if let was = picture, sameWords, Screen.differs(was, now) {
                        tell(Self.drawn)
                        if !told { told = true; changed() }
                    }
                    picture = now
                }
            }
            end(.enough)
        }
        task = job
        run?.whenOver { job.cancel() }
    }
    func stop() { if task != nil, ending == nil { ending = .stopped }; turn += 1; task?.cancel(); task = nil }
    static let drawn = "What the window shows as a picture changed, though its words didn’t. Look with picture if that matters."
    private func tell(_ s: String) { if !news.contains(s), news.count < 4 { news.append(s) } }
    static func short(_ s: String, _ most: Int) -> String { String(s.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(most)) }
    func add(_ lines: [String]) { for l in lines where !flashes.contains(l) && flashes.count < 3 { flashes.append(l) } }
    /// Handed over once.
    func take() -> (flashes: [String], news: [String]) { defer { flashes = []; news = [] }; return (flashes, news) }
}
