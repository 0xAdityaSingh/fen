import Foundation

/// A model's words as they come in. What it says before using a tool is only thinking aloud, so that's dropped again.
@MainActor final class Saying {
    private(set) var text = ""
    private let on: (String?) -> Void
    /// Told what there is to show, or nil when there's nothing.
    init(_ on: @escaping (String?) -> Void) { self.on = on }
    func add(_ more: String) { guard !more.isEmpty else { return }; text += more; on(Self.shown(text)) }
    func drop() { if !text.isEmpty { text = ""; on(nil) } }

    /// The part that's fit to show. An answer about an item starts with its number, like “[12]”, and goes beside that item, so it isn't shown here.
    static func shown(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        if t.hasPrefix("["), !t.contains("]"), t.count < 16 { return nil } // could still become one
        let (number, _, words) = Assistant.about(t)
        return number == nil && !words.isEmpty ? words : nil
    }
}

/// Puts an answer that arrives in pieces back together, so the rest of Fen sees just what it would have got in one go.
struct Pieces {
    enum Kind { case chat, responses }
    let kind: Kind
    private var message: [String: Any] = [:], whole: [String: Any]?, calls: [[String: Any]] = [], ended = false
    init(_ k: Kind) { kind = k }

    enum News: Equatable { case words(String), tool }
    /// One line of a server's stream. Anything it doesn't know is skipped: services add their own.
    mutating func take(_ line: String) throws -> News? {
        guard line.hasPrefix("data:") else { return nil }
        let data = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if data == "[DONE]" { ended = true; return nil }
        guard let m = try? JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any] else { return nil }
        if let e = m["error"] as? [String: Any] { throw Claude.Failure(message: "It stopped halfway: \((e["message"] as? String ?? "no reason given").prefix(160))") }
        switch kind {
        case .responses:
            switch m["type"] as? String {
            case "response.output_text.delta": return (m["delta"] as? String).map { .words($0) }
            case "response.output_item.added": return (m["item"] as? [String: Any])?["type"] as? String == "function_call" ? .tool : nil
            case "response.completed", "response.incomplete": whole = m["response"] as? [String: Any]; ended = true; return nil
            case "response.failed": throw Claude.Failure(message: "It stopped halfway: \((((m["response"] as? [String: Any])?["error"] as? [String: Any])?["message"] as? String ?? "no reason given").prefix(160))")
            default: return nil
            }
        case .chat:
            guard let choice = (m["choices"] as? [[String: Any]])?.first else { return nil }
            if choice["finish_reason"] is String { ended = true }
            guard let d = choice["delta"] as? [String: Any] else { return nil }
            var news: News?
            for (k, v) in d where k != "tool_calls" { message[k] = Self.join(message[k], v, whole: k == "role") }
            if let s = d["content"] as? String, !s.isEmpty { news = .words(s) }
            for part in d["tool_calls"] as? [[String: Any]] ?? [] {
                // Told apart by place. Without one, a new id starts a new call.
                let id = part["id"] as? String, at = part["index"] as? Int ?? (id != nil && !id!.isEmpty && !calls.contains { $0["id"] as? String == id } ? calls.count : max(0, calls.count - 1))
                while calls.count <= at { calls.append([:]) }
                for (k, v) in part where k != "index" { calls[at][k] = Self.join(calls[at][k], v, whole: ["id", "type"].contains(k)) }
                news = .tool
            }
            return news
        }
    }
    /// Text is added on, groups are filled in, and lists grow. Whatever a service tucks in stays in.
    private static func join(_ a: Any?, _ b: Any, whole: Bool) -> Any {
        if b is NSNull { return a ?? b }
        if whole { return (b as? String)?.isEmpty == true ? a ?? b : b }
        if let a = a as? String, let b = b as? String { return a + b }
        if let a = a as? [String: Any], let b = b as? [String: Any] { return a.merging(b) { join($0, $1, whole: false) } }
        if let a = a as? [Any], let b = b as? [Any] { return a + b }
        return b
    }
    /// The answer as it would have come in one go. Nil if it broke off: half an answer, or half a tool call, is never used.
    var result: [String: Any]? {
        guard ended else { return nil }
        if kind == .responses { return whole }
        var m = message
        if !calls.isEmpty { m["tool_calls"] = calls }
        if m["role"] == nil { m["role"] = "assistant" }
        return ["choices": [["message": m]]]
    }
}

/// The same for Claude Code's messages.
enum ClaudeWords {
    enum News: Equatable { case words(String), tool, start }
    static func read(_ m: [String: Any]) -> News? {
        guard m["type"] as? String == "stream_event", m["parent_tool_use_id"] is NSNull? || m["parent_tool_use_id"] == nil, let e = m["event"] as? [String: Any] else { return nil }
        switch e["type"] as? String {
        case "message_start": return .start
        case "content_block_start": return (e["content_block"] as? [String: Any])?["type"] as? String == "tool_use" ? .tool : nil
        case "content_block_delta": let d = e["delta"] as? [String: Any]; return d?["type"] as? String == "text_delta" ? (d?["text"] as? String).map { .words($0) } : nil
        default: return nil
        }
    }
}
