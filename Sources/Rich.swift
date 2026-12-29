import SwiftUI

/// Answers are asked to be plain words, but models slip in Markdown. This shows what it means instead of the marks.
enum Rich {
    static func text(_ raw: String) -> AttributedString {
        let lines = raw.split(separator: "\n", omittingEmptySubsequences: false).filter { !$0.hasPrefix("```") }.map { l in
            l.replacing(#/^\s{0,3}#{1,6}\s+/#, with: "").replacing(#/^(\s*)[-*]\s+/#) { "\($0.1)• " }
        }
        // While it's still being written, half a link would show its address.
        let whole = lines.joined(separator: "\n").replacing(#/\[([^\]\n]+)\]\([^)\s]*$/#) { "\($0.1)" }
        var t = (try? AttributedString(markdown: whole, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(whole)
        let plain = String(t.characters)
        for m in (try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue))?.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) ?? [] {
            if let r = Range(m.range, in: t), t[r].link == nil, plain[Range(m.range, in: plain)!].hasPrefix("http") { t[r].link = m.url }
        }
        for run in t.runs.reversed() {
            guard let url = run.link else { continue }
            // Only web pages, and always with where it really goes: the words of a link can say anything.
            guard let host = host(url) else { t[run.range].link = nil; continue }
            t[run.range].underlineStyle = .single
            if !String(t[run.range].characters).lowercased().contains(host) { t.insert(AttributedString(" (\(host))"), at: run.range.upperBound) }
        }
        return t
    }
    static func plain(_ raw: String) -> String { String(text(raw).characters) }
    private static func host(_ url: URL) -> String? {
        guard ["http", "https"].contains(url.scheme?.lowercased()), url.user() == nil, let h = url.host()?.lowercased(), !h.isEmpty else { return nil }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
}
