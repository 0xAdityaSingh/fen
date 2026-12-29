import AppKit
import Security
import SwiftUI

// MARK: - Connections

enum Provider: String, CaseIterable, Identifiable {
    case claude, chatgpt, openai, gemini, openrouter, ollama
    var id: String { rawValue }
    var name: String { switch self { case .claude: "Claude"; case .chatgpt: "ChatGPT"; case .openai: "OpenAI API"; case .gemini: "Gemini"; case .openrouter: "OpenRouter"; case .ollama: "Ollama" } }
    /// Who bills, or where it runs.
    var about: String {
        switch self { case .claude: "Your Claude plan"; case .chatgpt: "Your ChatGPT plan"; case .openai: "API key, pay as you go"; case .gemini: "API key from Google"; case .openrouter: "One key, many models"; case .ollama: "Runs on this Mac" }
    }
    var icon: String { switch self { case .claude: "asterisk"; case .chatgpt: "bubble.left.and.bubble.right.fill"; case .openai: "key.fill"; case .gemini: "sparkle"; case .openrouter: "arrow.triangle.branch"; case .ollama: "desktopcomputer" } }
    var tint: Color { switch self { case .claude: Color(0xD0704F); case .chatgpt: Color(0x10967A); case .openai: Color(0x3C3F45); case .gemini: Color(0x3B7DED); case .openrouter: Color(0x6B62E0); case .ollama: Color(0x7A828E) } }
    var needsKey: Bool { [.openai, .gemini, .openrouter].contains(self) }
    var base: String {
        switch self {
        case .claude, .chatgpt: ""
        case .openai: "https://api.openai.com/v1"
        case .gemini: "https://generativelanguage.googleapis.com/v1beta/openai"
        case .openrouter: "https://openrouter.ai/api/v1"
        case .ollama: "http://127.0.0.1:11434/v1"
        }
    }
    var site: URL {
        let page = switch self {
        case .claude: "https://claude.com/product/claude-code"
        case .chatgpt: "https://developers.openai.com/codex/cli"
        case .openai: "https://platform.openai.com/api-keys"
        case .gemini: "https://aistudio.google.com/apikey"
        case .openrouter: "https://openrouter.ai/settings/keys"
        case .ollama: "https://ollama.com/search?c=tools"
        }
        return URL(string: page)!
    }
}

/// API keys live in the login Keychain and nowhere else.
enum Vault {
    private static func query(_ p: Provider) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "Dot", kSecAttrAccount as String: p.rawValue]
    }
    static func read(_ p: Provider) -> String? {
        var out: CFTypeRef?
        let q = query(p).merging([kSecReturnData as String: true]) { $1 }
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? (out as? Data).flatMap { String(data: $0, encoding: .utf8) } : nil
    }
    static func save(_ key: String, for p: Provider) -> Bool {
        SecItemDelete(query(p) as CFDictionary)
        return SecItemAdd(query(p).merging([kSecValueData as String: Data(key.utf8), kSecAttrLabel as String: "Fen – \(p.name) API key"]) { $1 } as CFDictionary, nil) == errSecSuccess
    }
    static func delete(_ p: Provider) { SecItemDelete(query(p) as CFDictionary) }
}

/// Which services the user has connected, and which model Fen thinks with.
@MainActor @Observable final class Connections {
    private(set) var connected: Set<Provider> = []
    private(set) var models: [Provider: [String]] = [:]
    private(set) var provider: Provider
    private(set) var picks: [String: String]
    private(set) var names: [String: String]    // what a service calls its models
    private(set) var notes: [String: String] = [:]  // and says about them
    private(set) var levels: [String: [String]] = [:]  // how hard each one can be asked to think, as its service lists it
    private(set) var efforts: [String: String]  // what the user chose; nothing means the service decides
    let chatgpt = ChatGPT()
    @ObservationIgnored var onChange: () -> Void = {}

    /// Where Claude starts out: quick, and easy on a plan. The rest of the list comes from Claude Code.
    private static let first = "sonnet"

    init() {
        let d = UserDefaults.standard
        provider = d.string(forKey: "provider").flatMap(Provider.init) ?? .claude
        picks = d.dictionary(forKey: "models") as? [String: String] ?? [:]
        names = d.dictionary(forKey: "names") as? [String: String] ?? [:]
        efforts = d.dictionary(forKey: "efforts") as? [String: String] ?? [:]
        // Remembered so the menu needn't open the Keychain just to draw itself.
        connected = Set((d.stringArray(forKey: "connected") ?? []).compactMap(Provider.init))
    }
    var model: String? { pick(provider) }
    func pick(_ p: Provider) -> String? { picks[p.rawValue] ?? (p == .claude ? Self.first : nil) }
    var summary: String { connected.contains(provider) ? model.map { title($0, provider) + (effort.map { " · " + Self.level($0) } ?? "") } ?? "Choose a model" : "Not connected" }

    var effort: String? { model.flatMap { efforts[Self.slot(provider, $0)] } }
    private static func slot(_ p: Provider, _ model: String) -> String { p.rawValue + "/" + model }
    /// Services reached with a key, and Ollama, don't list theirs, so they get the three levels their shared format has.
    func levels(_ p: Provider, _ model: String) -> [String] { [.claude, .chatgpt].contains(p) ? levels[Self.slot(p, model)] ?? [] : Array(Self.scale[1...3]) }
    func think(_ level: String?, _ p: Provider, _ model: String) {
        efforts[Self.slot(p, model)] = level
        save()
        // A ChatGPT conversation holds on to its last level, so going back to automatic needs a new one.
        if p == .chatgpt, level == nil { chatgpt.forget() }
    }
    /// Lightest first. Anything else a service lists is a way of working rather than a level, such as handing the job to helpers, which Fen doesn't allow.
    nonisolated private static let scale = ["minimal", "low", "medium", "high", "xhigh", "max"]
    nonisolated static func known(_ all: [String]) -> [String] { scale.filter(all.contains) }
    nonisolated static func level(_ s: String) -> String { s == "xhigh" ? "Extra high" : s.capitalized }
    func title(_ model: String, _ p: Provider) -> String { [.claude, .chatgpt].contains(p) ? names[model] ?? Self.pretty(model) : Self.pretty(model) }
    /// "google/gemini-3.1-flash-lite" → "Gemini 3.1 Flash Lite"
    nonisolated static func pretty(_ id: String) -> String {
        let words = (id.split(separator: "/").last ?? "").split(whereSeparator: { "-:_".contains($0) }).map { $0.first?.isLetter == true && $0.count > 2 ? $0.prefix(1).uppercased() + $0.dropFirst() : String($0) }
        let s = words.joined(separator: " ")
        return s.hasPrefix("Gpt ") ? "GPT-" + s.dropFirst(4) : s
    }
    func use(_ p: Provider, _ model: String) {
        guard provider != p || picks[p.rawValue] != model else { return }
        provider = p
        picks[p.rawValue] = model
        save()
        onChange()
    }
    private func save() {
        let d = UserDefaults.standard
        d.set(provider.rawValue, forKey: "provider")
        d.set(picks, forKey: "models")
        d.set(connected.filter { $0.needsKey || $0 == .chatgpt }.map(\.rawValue), forKey: "connected")
        d.set(names, forKey: "names")
        d.set(efforts, forKey: "efforts")
    }
    private func mark(_ p: Provider, _ on: Bool) {
        if on { connected.insert(p) } else { connected.remove(p) }
        save()
    }

    /// Checks the ones that need no key.
    func refresh() async {
        async let claude = Self.claudeSignedIn(), local = try? Self.list(.ollama, key: nil)
        mark(.claude, await claude)
        if connected.contains(.claude), models[.claude] == nil { await loadClaude() }
        let found = await local
        models[.ollama] = found ?? []
        mark(.ollama, found?.isEmpty == false)
        // Only ever on because the user chose it; off again if they signed out of Codex.
        if connected.contains(.chatgpt), await !ChatGPT.ready() { mark(.chatgpt, false) }
    }
    /// Asks Claude Code what it can use. That sends nothing to a model.
    private func loadClaude() async {
        guard let path = Claude.path else { return }
        await Claude.ask(path)
        let ask = #"{"type":"control_request","request_id":"models","request":{"subtype":"initialize"}}"# + "\n"
        let r = await Shell.run(path, ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--setting-sources", "", "--strict-mcp-config", "--tools", ""], seconds: 20, errors: false, input: ask, most: 1_000_000)
        let found = Self.claudeModels(r.output)
        for m in found { names[m.id] = m.name; notes[m.id] = m.about; levels[Self.slot(.claude, m.id)] = m.levels }
        models[.claude] = found.isEmpty ? [Self.first] : found.map(\.id)
        save()
    }
    /// The current ones first, then older ones. "default" is one of the others under another name.
    nonisolated static func claudeModels(_ lines: String) -> [(id: String, name: String, about: String, levels: [String])] {
        let all = lines.split(separator: "\n").compactMap { ((try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any])?["response"] as? [String: Any] }.compactMap { ($0["response"] as? [String: Any])?["models"] as? [[String: Any]] }.first ?? []
        let old = { (m: [String: Any]) in m["overflow"] as? Bool == true }
        return (all.filter { !old($0) } + all.filter(old)).compactMap { m in
            guard let id = m["value"] as? String, id != "default" else { return nil }
            return (id, m["displayName"] as? String ?? pretty(id), m["description"] as? String ?? "", known(m["supportedEffortLevels"] as? [String] ?? []))
        }
    }
    private nonisolated static func claudeSignedIn() async -> Bool {
        guard let path = Claude.path else { return false }
        let r = await Shell.run(path, ["auth", "status"], seconds: 15)
        return ((try? JSONSerialization.jsonObject(with: Data(r.output.utf8))) as? [String: Any])?["loggedIn"] as? Bool == true
    }
    /// Signing in happens in the browser, and opening that closes the menu, so it's run from here and Fen reports back.
    private(set) var signingIn = false
    private(set) var signInProblem = ""
    @ObservationIgnored private var signInTask: Task<Void, Never>?
    @ObservationIgnored var say: (String) -> Void = { _ in }
    func signInToChatGPT() {
        signInTask?.cancel()
        signingIn = true
        signInProblem = ""
        signInTask = Task {
            do {
                try await connectChatGPT()
                guard !Task.isCancelled else { return }
                say("ChatGPT is connected. I’m using \(summary) now.")
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                signInProblem = (error as? Claude.Failure)?.message ?? "Sign-in didn’t work"
                say(signInProblem)
            }
            signingIn = false
        }
    }
    func cancelSignIn() { signInTask?.cancel(); signingIn = false }

    func connectChatGPT() async throws {
        try await chatgpt.signIn()
        try await loadChatGPT()
        guard let first = models[.chatgpt]?.first else { throw Claude.Failure(message: "Your ChatGPT plan has no models Fen can use") }
        mark(.chatgpt, true)
        use(.chatgpt, pick(.chatgpt).flatMap { models[.chatgpt]?.contains($0) == true ? $0 : nil } ?? first)
    }
    private func loadChatGPT() async throws {
        let all = try await chatgpt.models()
        for m in all { names[m.id] = m.name; levels[Self.slot(.chatgpt, m.id)] = Self.known(m.levels) }
        models[.chatgpt] = all.map(\.id)
        save()
    }
    /// The key is tried before it's kept.
    func connect(_ p: Provider, key: String) async throws {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !key.contains(where: \.isWhitespace) else { throw Claude.Failure(message: "That doesn’t look like a key") }
        // OpenRouter lists its models to anyone, so ask it about the key itself.
        if p == .openrouter { _ = try await API.get(p.base + "/key", key: key, name: p.name) }
        let found = try await Self.list(p, key: key)
        guard Vault.save(key, for: p) else { throw Claude.Failure(message: "The Keychain wouldn’t save that key") }
        models[p] = found
        mark(p, true)
        if picks[p.rawValue].map(found.contains) != true, let first = found.first(where: Self.everyday) ?? found.first { use(p, first) } else if let m = picks[p.rawValue] { use(p, m) }
    }
    func disconnect(_ p: Provider) {
        if p.needsKey { Vault.delete(p) }
        if p == .chatgpt { chatgpt.stop() }
        models[p] = nil
        picks[p.rawValue] = nil
        if provider == p { provider = .claude }
        mark(p, false)
        onChange()
    }
    func load(_ p: Provider) async throws {
        guard connected.contains(p) else { return }
        if p == .claude { return await loadClaude() }
        if p == .chatgpt { return try await loadChatGPT() }
        models[p] = try await Self.list(p, key: p.needsKey ? Vault.read(p) : nil)
    }
    /// A sensible first pick; the user can change it.
    private static func everyday(_ m: String) -> Bool { !["pro", "nano", "lite", "preview", "exp", "mini"].contains { m.lowercased().contains($0) } }

    nonisolated static func list(_ p: Provider, key: String?) async throws -> [String] {
        let json = try await API.get(p.base + "/models", key: key, name: p.name)
        return sift(json["data"] as? [[String: Any]] ?? [], p)
    }
    /// Only models that chat and use tools, newest first.
    nonisolated static func sift(_ all: [[String: Any]], _ p: Provider) -> [String] {
        let other = ["audio", "realtime", "image", "transcribe", "tts", "embed", "moderation", "instruct", "search", "live", "veo", "imagen", "aqa", "robotics", "sora", "whisper", "deep-research"]
        let kept = all.filter { m in
            guard let id = (m["id"] as? String)?.lowercased() else { return false }
            switch p {
            case .openai: return (id.hasPrefix("gpt-") || id.hasPrefix("chatgpt-") || (id.hasPrefix("o") && id.dropFirst().first?.isNumber == true)) && !other.contains(where: id.contains)
            case .gemini: return id.contains("gemini") && !other.contains(where: id.contains)
            case .openrouter: return (m["supported_parameters"] as? [String])?.contains("tools") == true
            default: return !id.contains("embed")
            }
        }
        return kept.enumerated().sorted { a, b in
            let x = (a.element["created"] as? NSNumber)?.doubleValue ?? 0, y = (b.element["created"] as? NSNumber)?.doubleValue ?? 0
            return x == y ? a.offset < b.offset : x > y
        }.compactMap { ($0.element["id"] as? String).map { $0.hasPrefix("models/") ? String($0.dropFirst(7)) : $0 } }
    }
}

// MARK: - Talking to a service

/// Plain HTTPS. A key goes only to the service it belongs to: redirects are refused.
enum API {
    private final class Stay: NSObject, URLSessionTaskDelegate {
        func urlSession(_: URLSession, task: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest) async -> URLRequest? { nil }
    }
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 180
        return URLSession(configuration: c, delegate: Stay(), delegateQueue: nil)
    }()
    static func get(_ url: String, key: String?, name: String) async throws -> [String: Any] { try await send(URLRequest(url: URL(string: url)!, timeoutInterval: 20), key: key, name: name) }
    static func post(_ url: String, _ body: [String: Any], key: String?, name: String) async throws -> [String: Any] {
        var r = URLRequest(url: URL(string: url)!)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(r, key: key, name: name)
    }
    /// The same, but told about the words as they come. A service that answers in one go anyway is read in one go.
    static func stream(_ url: String, _ body: [String: Any], key: String?, name: String, _ kind: Pieces.Kind, _ on: @MainActor (Pieces.News) -> Void) async throws -> [String: Any] {
        var r = URLRequest(url: URL(string: url)!)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let key { r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        r.httpBody = try JSONSerialization.data(withJSONObject: body.merging(["stream": true]) { $1 })
        let bytes: URLSession.AsyncBytes, response: URLResponse
        do { (bytes, response) = try await session.bytes(for: r) } catch is CancellationError { throw CancellationError() } catch { try Task.checkCancellation(); throw unreachable(r, name) }
        let http = response as? HTTPURLResponse
        guard (200..<300).contains(http?.statusCode ?? 0), http?.value(forHTTPHeaderField: "Content-Type")?.contains("event-stream") == true else {
            var data = Data()
            for try await b in bytes { data.append(b); if data.count > 20_000_000 { break } }
            // Some accounts may use a model but not stream it. Nothing was answered yet, so asking again in one go is safe.
            if http?.statusCode == 400, String(decoding: data, as: UTF8.self).lowercased().contains("stream") { return try await post(url, body, key: key, name: name) }
            return try read(data, response, key: key, name: name)
        }
        var pieces = Pieces(kind)
        do { for try await line in bytes.lines { try Run.check(); if let n = try pieces.take(line) { await on(n) } } } catch let e as Claude.Failure { throw e } catch { try Run.check(); throw Claude.Failure(message: "The connection to \(name) broke off. Try again") }
        guard let whole = pieces.result else { throw Claude.Failure(message: "\(name) broke off halfway. Try again") }
        return whole
    }
    private static func unreachable(_ r: URLRequest, _ name: String) -> Claude.Failure { Claude.Failure(message: r.url?.host() == "127.0.0.1" ? "\(name) isn’t running" : "Couldn’t reach \(name). Check your connection") }
    private static func send(_ request: URLRequest, key: String?, name: String) async throws -> [String: Any] {
        var r = request
        if let key { r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: r) } catch is CancellationError { throw CancellationError() } catch {
            try Task.checkCancellation()
            throw unreachable(r, name)
        }
        return try read(data, response, key: key, name: name)
    }
    private static func read(_ data: Data, _ response: URLResponse, key: String?, name: String) throws -> [String: Any] {
        let raw = try? JSONSerialization.jsonObject(with: data)
        // Gemini wraps some errors in a list.
        let json = raw as? [String: Any] ?? (raw as? [[String: Any]])?.first
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            var why = ((json?["error"] as? [String: Any])?["message"] as? String ?? json?["error"] as? String ?? "").prefix(160).description
            if let key { why = why.replacingOccurrences(of: key, with: "…") }
            let message = switch code {
            case 401, 403: "\(name) didn’t accept the key"
            case 402: "Your \(name) account is out of credit"
            case 429: "\(name) says you’ve reached a limit. \(why)"
            default: why.isEmpty ? "\(name) had a problem (\(code))" : "\(name): \(why)"
            }
            throw Claude.Failure(message: message)
        }
        guard let json else { throw Claude.Failure(message: "\(name) sent something I couldn’t read") }
        return json
    }
}

// MARK: - Fen's own agent, for every service but Claude

/// What has been said so far, in the service's own format.
@MainActor final class Memory { var items: [[String: Any]] = [] }

/// The same tools and the same rules as with Claude, over the two formats everyone else speaks.
@MainActor struct Agent {
    let provider: Provider, model: String, name: String
    var effort: String? = nil
    let memory: Memory
    let onStep: (String) -> Void
    let approve: (_ title: String, _ detail: String) async -> Bool
    let hands: Hands
    var words: Saying? = nil                 // told what the model says while it says it
    var base: String? = nil // for tests
    var key: String? = nil

    var instructions: String { Claude.brief(name) + "\nYou have no web search. If the user needs one, open a search page in their browser." }

    /// OpenAI's newer models use tools properly only through Responses; the others speak Chat Completions.
    private var responses: Bool { provider == .openai }

    static let tools: [(name: String, about: String, schema: [String: Any])] = {
        func object(_ p: [String: String], _ need: [String]) -> [String: Any] {
            ["type": "object", "properties": p.mapValues { ["type": "string", "description": $0] }, "required": need]
        }
        return [
            ("run_command", "Run one zsh command on the user's Mac and get its output.", object(["command": "The command, with full paths", "description": "What it does, in a few plain words"], ["command", "description"])),
            ("read_file", "Read a text file.", object(["path": "Full path"], ["path"])),
            ("write_file", "Create a text file, or replace all of one.", object(["path": "Full path", "content": "The whole text"], ["path", "content"])),
            ("edit_file", "Replace one exact piece of text in a file.", object(["path": "Full path", "old": "Text to find; must appear once", "new": "Text to put there"], ["path", "old", "new"])),
        ] + Hands.tools.map { ($0["name"] as! String, $0["description"] as! String, $0["inputSchema"] as! [String: Any]) }
    }()

    func run(_ text: String) async throws -> String {
        let key = key ?? (provider.needsKey ? Vault.read(provider) : nil)
        if provider.needsKey, key == nil { throw Claude.Failure(message: "Connect \(provider.name) again in my menu") }
        // Kept only once a step is complete, so an interrupted one never leaves a tool call without its answer.
        var items = memory.items + [user(await hands.message(text))]
        hands.sees = !Self.blind.contains(provider.rawValue + model)
        for _ in 0..<40 {
            try Task.checkCancellation()
            // Discard stale screen data once. Later turns would strip it again on every step.
            items = Self.slim(items)
            let json: [String: Any]
            let url = (base ?? provider.base) + (responses ? "/responses" : "/chat/completions")
            words?.drop()
            do {
                // Gemini signs its tool calls, and a signature that came in pieces isn't worth the risk: it answers in one go.
                json = if let words, provider != .gemini {
                    try await API.stream(url, body(items), key: key, name: provider.name, responses ? .responses : .chat) { switch $0 { case .words(let w): words.add(w); case .tool: words.drop() } }
                } else { try await API.post(url, body(items), key: key, name: provider.name) }
            } catch let e as Claude.Failure where hands.sees && Self.pictures(in: items) && ["image", "vision", "multimodal", "modalit"].contains(where: e.message.lowercased().contains) {
                // Not every model can see. Nothing was answered, so ask again with words only, and don't send this one another.
                Self.blind.insert(provider.rawValue + model); hands.sees = false
                Run.now?.note("picture: this model takes none, going on with words")
                items = Self.wordsOnly(items)
                continue
            } catch let e as Claude.Failure where effort != nil && ["reasoning", "effort", "thinking"].contains(where: e.message.lowercased().contains) {
                throw Claude.Failure(message: "This model can’t use that effort level. Set Effort to Automatic in my menu, under Model")
            }
            let (new, calls, said) = try parse(json)
            try Task.checkCancellation()
            items += new
            if calls.isEmpty {
                memory.items = items
                return said.isEmpty ? "Done" : said
            }
            var pictures: [String] = []
            for call in calls {
                let out = await use(call.name, call.args)
                try Task.checkCancellation()
                items.append(responses ? ["type": "function_call_output", "call_id": call.id, "output": out.text] : ["role": "tool", "tool_call_id": call.id, "content": out.text])
                pictures += out.pictures
            }
            if !pictures.isEmpty { items.append(user("The picture from that step:", pictures)) }
            memory.items = items
        }
        throw Claude.Failure(message: "That took too many steps, so I stopped")
    }

    /// Models that turned a picture down, until Fen is opened again.
    private static var blind: Set<String> = []
    private static func pictures(in items: [[String: Any]]) -> Bool { items.contains { $0["role"] as? String == "user" && $0["content"] is [[String: Any]] } }
    static func wordsOnly(_ items: [[String: Any]]) -> [[String: Any]] {
        items.map { i in guard i["role"] as? String == "user", i["content"] is [[String: Any]] else { return i }; var i = i; i["content"] = "(There was a picture here, but you can't see pictures. Carry on with the words.)"; return i }
    }

    // MARK: Formats

    private func user(_ text: String, _ pictures: [String] = []) -> [String: Any] {
        if pictures.isEmpty { return ["role": "user", "content": text] }
        let urls = pictures.map { "data:image/jpeg;base64," + $0 }
        return ["role": "user", "content": responses
            ? [["type": "input_text", "text": text]] + urls.map { ["type": "input_image", "image_url": $0] as [String: Any] }
            : [["type": "text", "text": text]] + urls.map { ["type": "image_url", "image_url": ["url": $0]] as [String: Any] }]
    }
    private func body(_ items: [[String: Any]]) -> [String: Any] {
        let brief = instructions
        if responses {
            // Nothing is stored on their side, so its private reasoning travels back and forth, encrypted.
            return (effort.map { ["reasoning": ["effort": $0]] } ?? [:]).merging(["model": model, "instructions": brief, "input": items, "store": false, "include": ["reasoning.encrypted_content"],
                    "tools": Self.tools.map { ["type": "function", "name": $0.name, "description": $0.about, "parameters": $0.schema, "strict": false] as [String: Any] }]) { $1 }
        }
        return (effort.map { ["reasoning_effort": $0] } ?? [:]).merging(["model": model, "messages": [["role": "system", "content": brief]] + items,
                "tools": Self.tools.map { ["type": "function", "function": ["name": $0.name, "description": $0.about, "parameters": $0.schema] as [String: Any]] as [String: Any] }]) { $1 }
    }
    private func parse(_ json: [String: Any]) throws -> (items: [[String: Any]], calls: [(id: String, name: String, args: [String: Any])], said: String) {
        func args(_ raw: Any?) -> [String: Any] {
            raw as? [String: Any] ?? (raw as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] } ?? [:]
        }
        if responses {
            guard let out = json["output"] as? [[String: Any]] else { throw Claude.Failure(message: "\(provider.name) sent an empty answer") }
            let calls = out.filter { $0["type"] as? String == "function_call" }.map { ($0["call_id"] as? String ?? "", $0["name"] as? String ?? "", args($0["arguments"])) }
            let said = out.filter { $0["type"] as? String == "message" }.flatMap { $0["content"] as? [[String: Any]] ?? [] }.compactMap { ($0["text"] ?? $0["refusal"]) as? String }
            return (out, calls, said.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        guard let message = (json["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any] else { throw Claude.Failure(message: "\(provider.name) sent an empty answer") }
        let calls = (message["tool_calls"] as? [[String: Any]] ?? []).map { c in
            let f = c["function"] as? [String: Any] ?? [:]
            return (c["id"] as? String ?? "", f["name"] as? String ?? "", args(f["arguments"]))
        }
        // Sent back untouched: some services tuck things in here that they need to see again.
        return ([message], calls, (message["content"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
    }
    /// Old screens cost the most and matter the least: keep the latest picture, and only the start of long older results.
    nonisolated static func slim(_ items: [[String: Any]]) -> [[String: Any]] {
        let lastPicture = items.lastIndex { $0["content"] is [[String: Any]] && $0["role"] as? String == "user" }
        let request = items.lastIndex { $0["content"] is String && $0["role"] as? String == "user" }
        return items.enumerated().map { i, item in
            var item = item
            // Windows sent along with earlier requests are out of date.
            if i != request, item["role"] as? String == "user", let s = item["content"] as? String, let at = s.range(of: Hands.mark) { item["content"] = String(s[..<at.lowerBound]) }
            if i != lastPicture, item["role"] as? String == "user", item["content"] is [[String: Any]] { item["content"] = "(an older picture, removed)" }
            guard i < items.count - 8 else { return item }
            for k in ["content", "output"] where item["role"] as? String == "tool" || item["type"] as? String == "function_call_output" {
                if let s = item[k] as? String, let end = s.index(s.startIndex, offsetBy: 700, limitedBy: s.endIndex), end < s.endIndex {
                    item[k] = s[..<end] + "… (shortened)"
                }
            }
            return item
        }
    }

    // MARK: Tools

    func use(_ tool: String, _ args: [String: Any]) async -> (text: String, pictures: [String]) {
        if Hands.tools.contains(where: { $0["name"] as? String == tool }) {
            let parts = await hands.call(tool, args)["content"] as? [[String: Any]] ?? []
            return (parts.compactMap { $0["text"] as? String }.joined(separator: "\n"), parts.compactMap { $0["data"] as? String })
        }
        let path = ((args["path"] as? String ?? "") as NSString).expandingTildeInPath, command = args["command"] as? String ?? ""
        let known = ["run_command": "Bash", "read_file": "Read", "write_file": "Write", "edit_file": "Edit"]
        guard let kind = known[tool] else { return ("There's no tool called \(tool).", []) }
        guard !(kind == "Bash" ? command : path).isEmpty else { return ("Something is missing from that call.", []) }
        // Same names and the same rules as Claude's own tools.
        var input: [String: Any] = kind == "Bash" ? ["command": command, "description": args["description"] ?? "Run a command"] : ["file_path": path]
        if let c = args["content"] as? String { input["content"] = c }
        if let o = args["old"] as? String, let n = args["new"] as? String { input["old_string"] = o; input["new_string"] = n }
        let title = Claude.title(kind, input)
        let (yes, why) = await Guard.consent(kind, input, approve)
        guard yes else { return (why, []) }
        if kind == "Bash" { hands.opened(command) }
        guard Run.live else { return ("Stopped.", []) }
        onStep(title)
        if kind != "Read" { Run.now?.starts("“\(Hands.clean(title).prefix(80))”") }
        defer { if Run.live { Run.now?.done() } } // stopped halfway, nobody can say how far it got
        do {
            switch kind {
            case "Bash":
                let r = await Shell.run("/bin/zsh", ["-f", "-c", command], seconds: 60)
                return ((r.output.isEmpty ? "(no output)" : r.output) + (r.code == 0 ? "" : "\n(exit code \(r.code))"), [])
            case "Read":
                let s = try String(contentsOfFile: path, encoding: .utf8)
                return (s.count > 30000 ? s.prefix(30000) + "… (cut)" : s, [])
            case "Write":
                try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
                try (args["content"] as? String ?? "").write(toFile: path, atomically: true, encoding: .utf8)
                return ("Saved.", [])
            default:
                guard let old = args["old"] as? String, let new = args["new"] as? String, !old.isEmpty else { return ("Say what to replace.", []) }
                let s = try String(contentsOfFile: path, encoding: .utf8)
                guard s.components(separatedBy: old).count == 2 else { return ("That text must appear exactly once.", []) }
                try s.replacingOccurrences(of: old, with: new).write(toFile: path, atomically: true, encoding: .utf8)
                return ("Changed.", [])
            }
        } catch { return ("That didn't work: \(error.localizedDescription)", []) }
    }
}

/// Runs one program with a time limit. Fen's own settings and keys aren't passed on.
enum Shell {
    /// Looked up each time, because the user may install it while Fen is running.
    static func find(_ tool: String, also: [String] = []) -> String? {
        let home = NSHomeDirectory(), node = home + "/.nvm/versions/node"
        let versions = ((try? FileManager.default.contentsOfDirectory(atPath: node)) ?? []).sorted { $0.compare($1, options: .numeric) == .orderedDescending }.map { "\(node)/\($0)/bin/" }
        let places = ["/opt/homebrew/bin/", "/usr/local/bin/"] + ["/.local/bin/", "/.claude/local/", "/.npm-global/bin/", "/.bun/bin/", "/.volta/bin/", "/.cargo/bin/"].map { home + $0 } + versions
        return (places.map { $0 + tool } + also).first { FileManager.default.isExecutableFile(atPath: $0) }
    }
    static func environment(beside path: String = "") -> [String: String] {
        // Some programs need the one installed next to them, such as node.
        let own = path.isEmpty ? "" : (path as NSString).deletingLastPathComponent + ":"
        return ["HOME": NSHomeDirectory(), "USER": NSUserName(), "LANG": "en_US.UTF-8", "TMPDIR": NSTemporaryDirectory(), "PATH": own + "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"]
    }
    static func run(_ path: String, _ args: [String], seconds: Double, errors: Bool = true, input: String = "", most: Int = 12000) async -> (output: String, code: Int32) {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(filePath: path)
        p.arguments = args
        p.environment = environment(beside: path)
        let home = URL.applicationSupportDirectory.appending(path: "Dot")
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        p.currentDirectoryURL = home
        let feed = Pipe()
        p.standardInput = input.isEmpty ? FileHandle.nullDevice : feed
        p.standardOutput = pipe
        p.standardError = errors ? pipe : FileHandle.nullDevice
        // Told by the system when it ends. waitUntilExit can wait forever when called from another thread than run().
        let (ended, end) = AsyncStream<Void>.makeStream()
        p.terminationHandler = { _ in end.finish() }
        return await withTaskCancellationHandler {
            do { try p.run() } catch { return ("It couldn't be started.", 127) }
            if !input.isEmpty { try? feed.fileHandleForWriting.write(contentsOf: Data(input.utf8)); try? feed.fileHandleForWriting.close() }
            let limit = Task { try await Task.sleep(for: .seconds(seconds)); p.terminate() }
            let data = await Task.detached { pipe.fileHandleForReading.readDataToEndOfFile() }.value
            for await _ in ended {}
            while p.isRunning { usleep(1000) } // the handler can fire a moment before the status is ready
            limit.cancel()
            let s = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return (s.count > most ? s.prefix(most) + "… (cut)" : s, p.terminationStatus)
        } onCancel: { if p.isRunning { p.terminate() } }
    }
}
