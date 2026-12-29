import AVFoundation

/// Says answers aloud, on this Mac, if the user turns it on. Quiet at once when they start talking, type, stop it or ask for something else.
@MainActor final class Mouth: NSObject, AVSpeechSynthesizerDelegate {
    static var on: Bool {
        get { UserDefaults.standard.bool(forKey: "speaks") }
        set { UserDefaults.standard.set(newValue, forKey: "speaks") }
    }
    private lazy var voice: AVSpeechSynthesizer = { let v = AVSpeechSynthesizer(); v.delegate = self; return v }()
    /// What's being said, or was a moment ago. The microphone hears it too.
    private(set) var saying: String?
    private var until = Date.distantPast
    /// Tests listen here instead.
    var out: ((String) -> Void)?, quiet: (() -> Void)?, clock: () -> Date = { .now }

    func say(_ text: String) {
        hush()
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.on, !t.isEmpty else { return }
        saying = t; until = .distantFuture
        if let out { return out(t) }
        voice.speak(AVSpeechUtterance(string: t))
    }
    func hush() {
        guard until == .distantFuture else { return }
        done()
        if let quiet { quiet() } else { voice.stopSpeaking(at: .immediate) }
    }
    var isSpeaking: Bool { until == .distantFuture }
    /// The microphone lags a little behind.
    func done() { until = clock().addingTimeInterval(1.5) }
    nonisolated func speechSynthesizer(_: AVSpeechSynthesizer, didFinish _: AVSpeechUtterance) { Task { @MainActor in if isSpeaking { done() } } }

    /// Whether what was heard is only Fen's own voice coming back. It's misheard here and there, so most of the words is enough.
    func isEcho(_ heard: String) -> Bool {
        guard let saying, clock() < until else { return false }
        let own = Set(Self.words(saying)), w = Self.words(heard)
        guard !w.isEmpty else { return true }
        // An order Fen isn't saying itself is somebody else's, even about the same things.
        if !own.contains(w[0]), ["wait", "quiet", "no"].contains(w[0]) || Directed.does.contains(w[0]) { return false }
        let same = Double(w.filter(own.contains).count) / Double(w.count)
        return same >= 0.6 || (same >= 0.5 && w.count == 2)
    }
    private static func words(_ s: String) -> [String] { s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
}

/// With Keep listening on, the microphone hears everything: a video, a phone call, someone else in the room.
/// This judges from the words alone whether something was said to Fen. It doesn't know voices, so it can be wrong both ways.
enum Directed {
    enum Verdict: Equatable { case yes, unsure }
    /// Only with Fen's name in front. Off unless the user wants it.
    static var byName: Bool {
        get { UserDefaults.standard.bool(forKey: "onlyByName") }
        set { UserDefaults.standard.set(newValue, forKey: "onlyByName") }
    }
    /// `since`: seconds since Fen last answered or asked something. Right after that, people just go on.
    static func judge(_ text: String, name: String, since: Double, english: Bool = true, byName: Bool = byName) -> Verdict {
        let w = text.lowercased().replacing("’", with: "'").split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
        guard !w.isEmpty else { return .unsure }
        let me = name.lowercased().split { !$0.isLetter }.map(String.init)
        // Speech recognition hears short names its own way.
        let called = !me.isEmpty && (w.prefix(3) + w.suffix(1)).contains { x in x == me[0] || (me[0] == "fen" && ["fenn", "phen", "finn"].contains(x)) }
        if called { return .yes }
        if byName { return .unsure }
        if !english || (since < 12 && w.count <= 8) { return .yes } // the words below are English
        let start = w.drop { ["okay", "ok", "hey", "so", "and", "now", "please", "just", "um", "uh", "alright", "great", "thanks"].contains($0) }
        guard let first = start.first else { return .unsure }
        let two = start.prefix(2).joined(separator: " ")
        if asks.contains(two) || (w.last == "please" && w.count > 1) { return .yes }
        // “Open the door, he said”: a story, or talk about someone, isn't an order.
        if w.contains(where: ["he", "she", "they", "we", "said", "says", "told", "yesterday"].contains) { return .unsure }
        return does.contains(first) ? .yes : .unsure
    }
    private static let asks: Set = ["can you", "could you", "would you", "will you", "what's", "what is", "what are", "what does", "what was", "where is", "where's", "where are", "where do", "how do", "how much", "how many", "how long", "when is", "when's", "who is", "who's", "which one", "is there", "are there", "do i", "i want", "i need", "i'd like", "let's", "take me", "tell me", "show me", "give me", "read me", "help me", "remind me"]
    static let does: Set = ["open", "close", "find", "show", "tell", "write", "draft", "send", "reply", "forward", "archive", "delete", "remove", "play", "pause", "resume", "skip", "search", "google", "go", "click", "scroll", "type", "press", "make", "set", "turn", "create", "add", "move", "copy", "paste", "save", "download", "read", "summarize", "translate", "draw", "explain", "check", "start", "stop", "book", "call", "put", "rename", "fill", "select", "sort", "quit", "point", "clear", "undo", "redo", "mute", "unmute", "zoom", "star", "compare", "calculate", "what's", "where's"]
}
