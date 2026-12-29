import AppKit

/// Just enough to run checks without Xcode: scripts/test.sh compiles this with the app's own code.
@MainActor enum Kit {
    static var failed: [String] = [], checks = 0, name = ""
    static func test(_ n: String, _ body: () async throws -> Void) async {
        name = n
        let before = failed.count
        do { try await body() } catch { failed.append("\(n): threw \((error as? Screen.Problem)?.message ?? "\(error)")") }
        print(failed.count == before ? "  ok    \(n)" : "  FAIL  \(failed[before...].joined(separator: "\n        "))")
    }
    static func expect(_ ok: Bool, _ what: @autoclosure () -> String) { checks += 1; if !ok { failed.append("\(name): \(what())") } }
}

#if TESTS
/// A made-up app behind Fen's real click, key and steps code. It says which question or OK was asked for, and what really got done.
@MainActor final class Pretend {
    let screen = Screen(), stage = Screen.Stage(), guide: Guide
    init(guide: Guide? = nil) { self.guide = guide ?? Guide() }
    var asked: [(text: String, choices: [String])] = [], confirmed: [String] = [], done: [String] = []
    /// Instead of `answer`, someone real: the preview.
    var person: ((String, [String]) async -> String?)?
    var answer: ([String]) -> String? = { _ in nil }, approves = true, whileApproving: () -> Void = {}
    lazy var hands = make()
    /// A new job, for the preview.
    func renew() { hands.watcher.stop(); hands = make() }
    private func make() -> Hands { Run.$now.withValue(Run()) { Hands(screen: screen, front: nil, hiddenApps: { [] }, guide: guide, step: { _ in },
                           approve: { [unowned self] t, _ in confirmed.append(t); whileApproving(); return approves },
                           question: { [unowned self] q, c in asked.append((q, c)); return if let person { await person(q, c) } else { answer(c) } }).pretend() } }
    var lines: [String] = []

    func start(_ request: String, hand: Bool = true) async {
        if hand { guide.user = Hand(at: { .zero }, down: { false }, rested: { 60 }) } // not this Mac's real mouse
        stage.lines = { [unowned self] in lines }
        try? await screen.use(stage)
        _ = await hands.message(request)
    }
    func number(_ label: String) -> Int {
        lines.lazy.compactMap { $0.firstMatch(of: #/^\[(\d+)\] [a-z ]+ "(.*?)"/#) }.first { $0.2 == label }.flatMap { Int($0.1) } ?? -1
    }
    /// One tool call, as a model makes it. Gives back the trouble, if there was any.
    @discardableResult func click(_ n: Int) async -> String? { await go("click", ["item": n]) }
    @discardableResult func click(_ label: String) async -> String? { await click(number(label)) }
    /// By a place in a picture rather than a number.
    @discardableResult func click(at x: Int, what: String = "") async -> String? { await go("click_at", ["x": x, "y": 1, "what": what]) }
    @discardableResult func press(_ keys: String) async -> String? { await go("press", ["keys": keys]) }
    private func go(_ tool: String, _ args: [String: Any]) async -> String? {
        do { try await hands.act(tool, args, in: .current); _ = try await screen.read(getpid(), name: "Pretend", changes: true); return nil } catch { return (error as? Screen.Problem)?.message ?? "\(error)" }
    }
}

/// An inbox, and the message you open from it. The same shape as the task both models got wrong.
@MainActor final class Mail {
    let app: Pretend
    /// Where an item is, for the preview.
    var place: (Int) -> CGRect? = { _ in nil } { didSet { draw() } }
    var rows: [String]
    var open: Int? { didSet { draw() } }
    var ids: [Int] { didSet { draw() } }
    init(_ rows: [String], app given: Pretend? = nil) { let app = given ?? Pretend(); self.app = app; self.rows = rows; ids = rows.indices.map { $0 + 1 }; app.stage.press = { [unowned self] n in press(n) }; app.stage.key = { [unowned self] k in app.done.append("key \(k)" + (open.map { " on \(self.rows[$0])" } ?? "")) }; draw() }
    func draw() {
        app.stage.ids = open == nil ? Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($0 + 1, $1) }) : [:]
        if let open {
            app.lines = ["App: Mail", "Window: Mail", "heading: \(rows[open])", "[100] button \"Back\"", "[101] button \"Star\"", "[102] button \"Archive\"", "[103] button \"Delete\"", "[104] button \"Reply\""]
        } else { app.lines = ["App: Mail", "Window: Mail", "heading: Inbox"] + rows.enumerated().map { "[\($0 + 1)] row \"\($1)\"" } }
        app.stage.boxes = Dictionary(uniqueKeysWithValues: (open == nil ? Array(1...max(1, rows.count)) : Array(100...104)).compactMap { n in place(n).map { (n, $0) } })
    }
    private func press(_ n: Int) {
        switch n {
        case 100: open = nil
        case 101...104: app.done.append(["star", "archive", "delete", "reply"][n - 101] + " " + (open.map { rows[$0] } ?? "?")); if n == 102 || n == 103 { open = nil }
        default: if rows.indices.contains(n - 1) { open = n - 1 } else { app.done.append("pressed \(n), which isn't there") }
        }
        draw()
    }
}

extension Hands {
    /// What the job did, as the log puts it.
    var log: [String] { job?.log.did ?? [] }
    /// Not this Mac's real permissions, and a watcher that only moves when a test says so.
    func pretend(_ clock: Clock? = nil) -> Hands { may = { _ in true }; pace = (clock ?? Clock()).pace; return self }
}

/// Time that stands still until a test moves it.
@MainActor final class Clock {
    private(set) var now = 0.0
    private var waiting: [(at: Double, id: Int, go: CheckedContinuation<Void, Error>)] = [], ids = 0
    /// Everyone waiting for a moment to come.
    var sleepers: Int { waiting.count }
    var pace: Pace {
        Pace(now: { [self] in now }, sleep: { [self] s in
            ids += 1; let id = ids
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in if Task.isCancelled { c.resume(throwing: CancellationError()) } else { waiting.append((now + s, id, c)) } }
            } onCancel: { Task { @MainActor in if let n = self.waiting.firstIndex(where: { $0.id == id }) { self.waiting.remove(at: n).go.resume(throwing: CancellationError()) } } }
        })
    }
    /// Moves time on, stopping at each moment someone waits for, and lets them finish what they do then.
    func pass(_ seconds: Double) async {
        let end = now + seconds
        await quiet()
        while let next = waiting.filter({ $0.at <= end }).min(by: { $0.at < $1.at }) {
            now = max(now, next.at)
            waiting.remove(at: waiting.firstIndex { $0.id == next.id }!).go.resume()
            await quiet()
        }
        now = end
    }
    /// Until whoever was woken waits again, or is done. What they do in between takes no pretend time, only a few real milliseconds.
    func quiet() async { for _ in 0..<12 { try? await Task.sleep(for: .milliseconds(1)); await Task.yield() } }
}
#endif
