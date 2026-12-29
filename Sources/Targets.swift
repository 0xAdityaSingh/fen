import Foundation

/// Notices when more than one thing on the screen fits what the user asked for, so Fen asks which instead of guessing.
/// It goes by words alone: what the user said, against what the things in the window are called. It only steps in
/// before something that's a nuisance to get wrong, such as archiving, deleting or sending. When in doubt it asks,
/// and an answer it can't read for certain never counts as a yes. What it can't see is listed in ROADMAP.md.
struct Targets {
    /// Something that could be meant. `id` is the element itself, so two with one name are never mixed up.
    struct Thing: Hashable { let name: String, id: Int }
    /// Things side by side in one window, and the one about to be used.
    struct Group: Equatable {
        var app: Int32, window: Int, all: [Thing], mine: Int
        var names: [String] { Targets.told(all.map(\.name)) }
    }
    enum Doubt: Equatable {
        case none
        /// More than one fits, in the order they're on the screen. `of` is everything beside them.
        case several(Group, of: Group)
        /// The user already said it's another one of these.
        case other(Group, Int, of: Group)
        /// The user named someone or something, and this isn't it.
        case stranger(Group)
        /// The selection may have moved since the last click, so there's no telling what this would act on.
        case lost
    }
    enum Reading: Equatable { case one(Int), every, nobody, unclear }

    /// What the user said yes to: this very thing, in this window of this app.
    private struct Yes { let group: Group
        func covers(_ g: Group) -> Bool {
            let mine = group.all[group.mine]
            // The very same element with the same name. Another one that took its place needs a new yes, even under the same name.
            guard g.app == group.app, g.window == group.window, mine.id != 0, g.all[g.mine] == mine else { return false }
            // If others share its name, a list may reuse one element for another of them, so nothing may have moved, come or gone.
            return g.all.count { $0.name == mine.name } == 1 && group.all.count { $0.name == mine.name } == 1 || g.all == group.all
        }
    }
    private var request = "", changes: [String] = [], answers: [(question: String, answer: String)] = [], yes: [Yes] = []
    private var picked: Group?, kind = "", moved = false

    /// What the user asked for.
    mutating func asked(_ text: String) { request = text }
    /// What they said since, to correct it. In order, so the last one counts most.
    mutating func corrected(_ texts: [String]) { changes = texts }
    /// What they answered when the model asked something of its own.
    mutating func heard(_ answer: String, to question: String) { answers.append((question, answer)) }
    /// The user means this one of them.
    mutating func settle(_ thing: Thing, of g: Group) {
        guard let n = g.all.firstIndex(of: thing) else { return }
        var g = g; g.mine = n
        yes.append(Yes(group: g))
    }
    /// Whether a line in the window has to do with what the user asked for or what was chosen.
    func concerns(_ line: String) -> Bool { !Self.words(line).isDisjoint(with: Self.words(request).union(picked.map { Self.words($0.all[$0.mine].name) } ?? [])) }
    /// A key that isn't typing can move the selection.
    mutating func wander() { moved = true }

    /// An item was opened or selected. The ones beside it are remembered, because they may be gone from view by the time it matters.
    mutating func pick(_ g: Group, kind new: String) {
        guard ["row", "link", "checkbox", "option", "button"].contains(new), !g.all[g.mine].name.isEmpty else { return }
        // A button or link on an open message is about that message, so it only counts as a new choice if it has rivals of its own.
        if new == "button" || (new == "link" && picked != nil && kind != "link"), rivals(g).isEmpty { return }
        picked = g; kind = new; moved = false
    }

    /// `owners`: when several buttons have the same name, such as a Delete in every row, what each one belongs to.
    func doubt(before action: String, owners: Group? = nil, app: Int32 = 0, called: String = "") -> Doubt {
        // The row a button is in says most. If that raises nothing, what was opened before it still can.
        if let owners { let d = judge(action, owners, called); if d != .none, !d.isStranger || picked == nil { return d } }
        guard let picked, picked.app == app else { return .none } // chosen in another app: nothing to go by here
        return moved && owners == nil ? .lost : judge(action, picked, called)
    }
    private func judge(_ action: String, _ g: Group, _ app: String) -> Doubt {
        guard g.all.indices.contains(g.mine), !yes.contains(where: { $0.covers(g) }) else { return .none }
        if !changes.isEmpty, let d = corrected(g) { return d }
        let verb = Self.words(action), mine = Self.words(g.all[g.mine].name), (said, refused) = Self.heard(request)
        let fits = rivals(g)
        var some = g; some.all = g.all.indices.filter { $0 == g.mine || fits.contains($0) }.map { g.all[$0] }; some.mine = fits.count { $0 < g.mine }
        // “Not the 20 November one”: never that one without a clear yes.
        let only = mine.subtracting(some.all.indices.filter { $0 != some.mine }.reduce(into: Set<String>()) { $0.formUnion(Self.words(some.all[$1].name)) })
        if !(fits.isEmpty ? mine : only).isDisjoint(with: refused.subtracting(said)) { return fits.isEmpty ? .stranger(g) : .several(some, of: g) }
        guard !fits.isEmpty else {
            // A name that fits nothing about this one. Without a name, such as “archive the old ones”, there's no telling.
            return !Self.called(request).subtracting(Self.words(app)).subtracting(verb).isEmpty && said.isDisjoint(with: mine) ? .stranger(g) : .none
        }
        // The model may have asked already. That counts only if its question was about these, and the answer is plain.
        if let last = answers.last(where: { a in some.all.indices.count { i in !Self.own(some, i).isDisjoint(with: Self.words(a.question)) } > 1 }) {
            switch Self.read(last.answer, of: some.names, ordered: false) {
            case .one(some.mine), .every: return .none
            case .one(let n): return .other(some, n, of: g)
            case .nobody, .unclear: return .several(some, of: g)
            }
        }
        // “Both drafts”, “the latest from Dana”: the user has said how to choose, about these.
        return Self.clauses(request).contains { Self.chooses(Self.split($0).yes, mine, verb: verb, known: !said.isDisjoint(with: mine)) } ? .none : .several(some, of: g)
    }

    /// Whether a correction says which one. The last that has to do with any of these counts. If it's about them but not plain, that's a doubt, never a yes.
    private func corrected(_ g: Group) -> Doubt? {
        for text in changes.reversed() {
            let about = g.all.indices.filter { !Self.own(g, $0).isDisjoint(with: Self.words(text)) }, vague = !Set(text.lowercased().split { !$0.isLetter }.map(String.init)).isDisjoint(with: ["other", "not", "wrong"])
            guard !about.isEmpty || vague else { continue }
            var some = g
            let near = Set(about + [g.mine] + rivals(g))
            some.all = g.all.indices.filter(near.contains).map { g.all[$0] }; some.mine = g.all.indices.filter { near.contains($0) && $0 < g.mine }.count
            switch Self.read(Course.lead(text), of: some.names, ordered: false) {
            case .one(some.mine), .every: return Doubt.none
            case .one(let n): return .other(some, n, of: g)
            case .nobody, .unclear: return some.all.count > 1 ? .several(some, of: g) : .stranger(g)
            }
        }
        return nil
    }
    /// The others that fit the request just as well, or better.
    private func rivals(_ g: Group) -> [Int] {
        let m = Self.words(g.all[g.mine].name), said = Self.heard(request).said
        return g.all.indices.filter { i in
            guard i != g.mine, !g.all[i].name.isEmpty else { return false }
            let t = Self.words(g.all[i].name), more = t.subtracting(m), less = m.subtracting(t)
            if more.contains(where: { said.contains("un" + $0) }) { return false } // “unsigned” isn't the signed one
            if !more.isDisjoint(with: said), less.isDisjoint(with: said) { return true } // it fits better
            guard more.isDisjoint(with: said), less.isDisjoint(with: said) else { return false } // the user's words tell them apart
            return !said.isDisjoint(with: m) || Self.shape(m) == Self.shape(t)
        }
    }

    // MARK: Answers

    /// What an answer means, given the names it's about. Anything negated, mixed or vague is unclear, and unclear is never a yes.
    /// `ordered`: whether “the first one” can count, which is only when Fen showed these names in this order.
    static func read(_ answer: String, of names: [String], ordered: Bool = true) -> Reading {
        if let n = names.firstIndex(of: answer) { return .one(n) }
        let plain = answer.lowercased().replacing("’", with: "'").split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init), w = Set(plain)
        let filler: Set = ["the", "one", "ones", "of", "them", "these", "those", "please", "yes", "thanks", "to", "do", "just", "it"]
        let rest = w.subtracting(filler)
        if !rest.isEmpty, rest.isSubset(of: ["no", "none", "neither", "nothing", "cancel", "stop", "nope", "never", "mind", "nevermind"]) { return .nobody }
        if !w.isDisjoint(with: unsure) || plain.contains(where: { $0.hasSuffix("n't") }) || answer.contains("?") { return .unclear }
        if !rest.isEmpty, rest.isSubset(of: ["both", "all", "every", "everything", "each", "two", "three", "four"]), !rest.isDisjoint(with: ["both", "all", "every", "everything", "each"]) { return .every }
        guard w.isDisjoint(with: ["both", "all", "every", "everything", "each"]) else { return .unclear }

        // Words that only one of them has.
        let heard = words(answer), sets = names.map { words($0.replacing(place, with: "")) }
        let byName = Set(sets.indices.filter { i in !sets[i].subtracting(sets.indices.filter { $0 != i }.reduce(into: Set<String>()) { $0.formUnion(sets[$1]) }).isDisjoint(with: heard) })
        var byPlace: Set<Int> = []
        if ordered {
            for (i, o) in ["first", "second", "third", "fourth"].enumerated() where w.contains(o) { byPlace.insert(i) }
            if w.contains("last") { byPlace.insert(names.count - 1) }
            for m in answer.lowercased().matches(of: #/\b(?:number|option)\s+(\d{1,2})\b/#) { byPlace.insert(Int(m.1)! - 1) }
        }
        guard byPlace.allSatisfy(names.indices.contains) else { return .unclear }
        let all = byName.union(byPlace)
        return all.count == 1 ? .one(all.first!) : .unclear
    }
    /// Only a plain yes.
    static func agrees(_ answer: String?) -> Bool {
        let w = Set((answer ?? "").lowercased().split { !$0.isLetter && $0 != "'" && $0 != "’" }.map(String.init))
        return !w.isDisjoint(with: ["yes", "yeah", "yep", "sure", "ok", "okay"]) && w.isSubset(of: ["yes", "yeah", "yep", "sure", "ok", "okay", "please", "go", "ahead", "do", "it", "that", "one", "that's"])
    }
    private static let unsure: Set = ["not", "no", "nope", "never", "none", "neither", "nor", "except", "without", "isnt", "dont", "wrong", "instead", "rather", "than", "or", "either", "any", "whichever", "whatever", "maybe", "perhaps", "probably", "think", "guess", "unless", "other", "but", "cannot", "cancel", "stop", "nothing"]

    /// Whether doing this to the wrong thing would be a nuisance. Wider than what needs an OK: archiving doesn't, but it still shouldn't be a guess.
    /// `what` is the model's word for something without a name, such as an icon.
    static func matters(role: String, label: String, what: String = "") -> Bool {
        let name = label.isEmpty ? what : label
        guard label.isEmpty ? !["AXRow", "AXTextField", "AXTextArea", "AXSearchField", "AXComboBox"].contains(role) : ["AXButton", "AXMenuItem", "AXLink", "AXMenuButton", "AXPopUpButton"].contains(role), !name.hasSuffix("…") else { return false }
        let w = name.lowercased().split { !$0.isLetter }.map(String.init)
        guard let first = w.first, !["undo", "redo"].contains(first) else { return false }
        return w.count > 4 ? weighty.contains(first) : !weighty.isDisjoint(with: w)
    }
    private static let weighty: Set = ["archive", "delete", "erase", "trash", "remove", "discard", "send", "post", "reply", "forward", "submit", "publish", "transfer", "pay", "buy", "purchase", "move", "block", "unsubscribe", "share", "spam", "junk", "call"]

    // MARK: Words

    /// The items of one kind in a window as Fen reads it, and which one `number` is.
    static func beside(_ number: Int, on page: [String]) -> (kind: String, all: [(number: Int, name: String)], mine: Int)? {
        let all = page.compactMap { l in l.wholeMatch(of: #/\[(\d+)\] ([a-z ]+) "(.*)"( = ".*")?( \([a-z]+\))*/#).map { (number: Int($0.1)!, kind: String($0.2), name: String($0.3)) } }
        guard let it = all.first(where: { $0.number == number }) else { return nil }
        let peers = all.filter { $0.kind == it.kind && !$0.name.isEmpty }
        return peers.firstIndex { $0.number == number }.map { (it.kind, peers.map { ($0.number, $0.name) }, $0) }
    }
    /// Two with the very same name can only be told apart by where they are.
    static func told(_ names: [String]) -> [String] {
        names.enumerated().map { i, n in
            let same = names.count { $0 == n }
            return same < 2 ? n : "\(n) (number \(names[...i].count { $0 == n }) of \(same))"
        }
    }
    private static var place: Regex<Substring> { #/ \(number \d+ of \d+\)$/# }
    /// What only this one of them is called.
    private static func own(_ g: Group, _ i: Int) -> Set<String> { words(g.all[i].name).subtracting(g.all.indices.filter { $0 != i }.reduce(into: Set<String>()) { $0.formUnion(words(g.all[$1].name)) }) }
    /// Without dates, times and numbers. Two drafts of one thing differ only there.
    private static func shape(_ w: Set<String>) -> Set<String> { w.filter { !$0.allSatisfy(\.isNumber) && !months.contains($0) && !days.contains($0) && !["am", "pm", "today", "yesterday", "unread"].contains($0) } }

    static func words(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map { stem(String($0)) }).subtracting(small)
    }
    private static func stem(_ w: String) -> String {
        if let m = w.wholeMatch(of: #/(\d+)(st|nd|rd|th)/#) { return String(m.1) }
        if long.contains(w) { return String(w.prefix(3)) }
        return w.count > 3 && w.hasSuffix("s") && !w.hasSuffix("ss") ? String(w.dropLast()) : w
    }
    private static let long: Set = ["january", "february", "march", "april", "june", "july", "august", "september", "october", "november", "december", "sept"]
    private static let months: Set = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    private static let days: Set = ["mon", "tue", "wed", "thu", "fri", "sat", "sun", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
    private static let small: Set = Set("a an the to of in on at by for from with and or but then so if is are was be it its this that these my your his her their our me you him them i we s t re please can could just email mail message file one not no".split(separator: " ").map(String.init))

    private static func clauses(_ text: String) -> [String] {
        text.replacing(#/(?i)[.,;!?\n]+|\b(and then|and|then)\b/#, with: "\n").split(separator: "\n").map(String.init)
    }
    /// A clause's plain part, and what comes after a “not” or “except”.
    private static func split(_ clause: String) -> (yes: String, no: String) {
        guard let m = clause.firstMatch(of: #/(?i)\b(not|except|excluding|without|never|other than|instead of|rather than|don['’]?t|isn['’]?t|(?<all>all|everything|anything) but)\b/#) else { return (clause, "") }
        return (String(clause[..<m.range.lowerBound]) + (m.all.map { " " + $0 } ?? ""), String(clause[m.range.upperBound...]))
    }
    private static func heard(_ text: String) -> (said: Set<String>, refused: Set<String>) {
        let parts = clauses(text).map(split)
        return (words(parts.map(\.yes).joined(separator: " . ")), words(parts.map(\.no).joined(separator: " . ")))
    }
    /// “The latest draft”, “both drafts from Dana”. Only when it's these things being counted or ranked: “send Sam all the files” doesn't say which Sam.
    private static func chooses(_ clause: String, _ mine: Set<String>, verb: Set<String>, known: Bool) -> Bool {
        let w = clause.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init), plain: Set = ["email", "emails", "message", "messages", "mail", "file", "files", "one", "ones", "item", "items", "them", "those", "these"]
        let links: Set = ["from", "by", "about", "called", "named", "with", "of", "in"]
        return w.indices.contains { i in
            let one = w[i]
            guard ["both", "all", "every", "each", "any", "everything", "first", "second", "third", "last", "top", "bottom", "recent", "two", "three", "couple"].contains(one)
                    || (one.count > 5 && one.hasSuffix("est") && !["request", "interest", "invest", "forest", "suggest", "protest", "harvest", "contest", "digest", "honest", "budapest"].contains(one)) else { return false }
            let next = w[(i + 1)...].drop { ["the", "of", "my", "her", "his", "their", "your", "two", "three"].contains($0) || $0.hasPrefix("un") }
            if one == "everything" || next.first.map(plain.contains) == true || next.first.map(links.contains) == true {
                let after = one == "everything" || links.contains(next.first ?? "") ? next : next.dropFirst()
                if let link = after.first, links.contains(link) { return !words(after.dropFirst().joined(separator: " ")).isDisjoint(with: mine) }
                return after.isEmpty && !known && !words(clause).isDisjoint(with: verb) // “archive everything”
            }
            return next.prefix(2).contains { mine.contains(stem($0)) }
        }
    }
    /// Names in the middle of a sentence. Speech recognition writes them with a capital too.
    private static func called(_ text: String) -> Set<String> {
        Set(text.split(whereSeparator: { ".!?\n".contains($0) }).flatMap { s in
            s.split { !$0.isLetter }.dropFirst().filter { $0.count > 2 && $0.first!.isUppercase && !$0.allSatisfy(\.isUppercase) }.flatMap { words(String($0)) }
        }).subtracting(months).subtracting(days)
    }
}
private extension Targets.Doubt { var isStranger: Bool { if case .stranger = self { true } else { false } } }
