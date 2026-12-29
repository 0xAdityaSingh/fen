import AppKit

/// The user's ChatGPT plan, through OpenAI's own Codex program (`codex app-server`, JSON lines over a pipe).
/// Codex signs in by itself: Fen never sees the login. Its own tools are switched off, so the only things it
/// can use are Fen's, under Fen's rules. Approach informed by Freefall (MIT).
@MainActor final class ChatGPT {
    static var testPath: String?
    static var openPage: (URL) -> Void = { NSWorkspace.shared.open($0) }
    static var path: String? { testPath ?? Shell.find("codex", also: ["/Applications/Codex.app/Contents/Resources/codex"]) }

    private var startup: Task<Void, Error>?
    private var stopping: Task<Void, Never>?
    private var turns = 0
    private var active: (thread: String, turn: String)?
    /// Asks Codex to stop the turn that's going, if there is one. Once, whoever asks first.
    private func interrupt() {
        guard let a = active else { return }
        active = nil
        stopping = Task { _ = try? await ask("turn/interrupt", ["threadId": a.thread, "turnId": a.turn], seconds: 5) }
    }
    private var process: Process?
    private var input: FileHandle?
    private var number = 0
    private var waiting: [Int: CheckedContinuation<[String: Any], Error>] = [:]
    private var events: AsyncStream<[String: Any]>.Continuation?
    private var signedIn: CheckedContinuation<Void, Error>?
    private var thread: (id: String, model: String)?

    // MARK: Running Codex

    private static func broken(_ m: String) -> Claude.Failure { .init(message: m) }

    private func start() async throws {
        warm()
        try await startup?.value
        try Task.checkCancellation()
    }

    /// Prepare the local server during speech or typing. Only a request opens a conversation.
    func warm() {
        guard startup == nil, process?.isRunning != true else { return }
        stop()
        startup = Task {
            do {
                try await launch()
                startup = nil
            } catch {
                if !Task.isCancelled { stop() }
                throw error
            }
        }
    }

    private func launch() async throws {
        try Task.checkCancellation()
        guard let path = Self.path else { throw Self.broken("Codex isn’t installed. Open Model in my menu to set it up") }
        // Read in full: a list cut short would look like an old version, or hide something that should be off.
        // Everything Codex could do on its own is turned off first. If that can't be done, it doesn't run.
        let listed = await Shell.run(path, ["features", "list"], seconds: 20, errors: false, most: 1_000_000)
        try Task.checkCancellation()
        let has = Set(listed.output.split(separator: "\n").compactMap { $0.split(separator: " ").first.map(String.init) })
        guard listed.code == 0, has.contains("shell_tool") else { throw Self.broken("This version of Codex is too old. Update it and try again") }
        let off = ["shell_tool", "unified_exec", "apps", "plugins", "browser_use", "browser_use_external", "computer_use", "in_app_browser", "image_generation", "view_image", "multi_agent",
                   "multi_agent_v2", "memories", "hooks", "goals", "sleep_tool", "tool_suggest", "skill_mcp_dependency_install", "request_permissions_tool"].filter(has.contains).flatMap { ["--disable", $0] }
        let servers = await Shell.run(path, off + ["mcp", "list", "--json"], seconds: 20, errors: false, most: 1_000_000)
        try Task.checkCancellation()
        guard servers.code == 0, let list = try? JSONSerialization.jsonObject(with: Data(servers.output.utf8)) as? [[String: Any]] else { throw Self.broken("I couldn’t check Codex’s settings, so I didn’t start it") }
        let names = list.map { $0["name"] as? String ?? "" }
        guard names.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") } }) else { throw Self.broken("Codex has a tool server I can’t switch off") }

        let p = Process(), inPipe = Pipe(), outPipe = Pipe()
        p.executableURL = URL(filePath: path)
        p.arguments = ["app-server"] + off + names.flatMap { ["-c", "mcp_servers.\($0).enabled=false"] }
        p.environment = Shell.environment(beside: path)
        p.currentDirectoryURL = try Self.emptyFolder()
        p.standardInput = inPipe
        p.standardOutput = outPipe
        p.standardError = FileHandle.nullDevice
        try p.run()
        process = p
        input = inPipe.fileHandleForWriting
        Task { [weak self] in
            for try await line in outPipe.fileHandleForReading.bytes.lines {
                guard let self, self.process === p else { return }
                if let m = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] { self.receive(m) }
            }
            if let self, self.process === p { self.stop() }
        }
        _ = try await ask("initialize", ["clientInfo": ["name": "dot_mac", "title": "Fen", "version": "0.1"], "capabilities": ["experimentalApi": true]])
        try Task.checkCancellation()
        try send(["method": "initialized"])
    }
    func stop() {
        startup?.cancel()
        startup = nil
        let gone = Self.broken("ChatGPT stopped unexpectedly. Try again")
        if process?.isRunning == true { process?.terminate() }
        process = nil; input = nil; thread = nil; active = nil
        waiting.values.forEach { $0.resume(throwing: gone) }
        waiting = [:]
        events?.finish(); events = nil
        signedIn?.resume(throwing: gone); signedIn = nil
    }
    /// The next request starts a new conversation.
    func forget() { thread = nil }

    private static func emptyFolder() throws -> URL {
        let u = URL.applicationSupportDirectory.appending(path: "Dot/ChatGPT")
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    private func send(_ m: [String: Any]) throws {
        guard let input else { throw Self.broken("ChatGPT isn’t running") }
        try input.write(contentsOf: JSONSerialization.data(withJSONObject: m) + Data("\n".utf8))
    }
    private func ask(_ method: String, _ params: [String: Any], seconds: Double = 30) async throws -> [String: Any] {
        number += 1
        let id = number
        let late = Task { try await Task.sleep(for: .seconds(seconds)); waiting.removeValue(forKey: id)?.resume(throwing: Self.broken("ChatGPT took too long to answer")) }
        defer { late.cancel() }
        return try await withCheckedThrowingContinuation { c in
            waiting[id] = c
            do { try send(["method": method, "id": id, "params": params]) } catch { waiting.removeValue(forKey: id)?.resume(throwing: error) }
        }
    }
    private func receive(_ m: [String: Any]) {
        guard let method = m["method"] as? String else {
            guard let id = (m["id"] as? NSNumber)?.intValue, let c = waiting.removeValue(forKey: id) else { return }
            if let e = m["error"] as? [String: Any] { c.resume(throwing: Self.broken(Self.plain(e))) } else { c.resume(returning: m["result"] as? [String: Any] ?? [:]) }
            return
        }
        if method == "account/login/completed" {
            let p = m["params"] as? [String: Any] ?? [:]
            if p["success"] as? Bool == true { signedIn?.resume() } else { signedIn?.resume(throwing: Self.broken("Sign-in didn’t finish")) }
            signedIn = nil
        } else if let events { events.yield(m) } else if m["id"] != nil { refuse(m) }
    }
    private func refuse(_ m: [String: Any]) {
        guard let id = m["id"] else { return }
        let method = m["method"] as? String ?? ""
        try? send(method.hasSuffix("requestApproval") ? ["id": id, "result": ["decision": "cancel"]] : ["id": id, "error": ["code": -32601, "message": "not supported by Fen"]])
    }
    /// The readable part of an error; Codex sometimes passes raw JSON along.
    private static func plain(_ e: [String: Any]) -> String {
        if e["codexErrorInfo"] as? String == "usageLimitExceeded" { return "You’ve reached your ChatGPT plan’s limit for now" }
        if e["codexErrorInfo"] as? String == "unauthorized" { return "ChatGPT needs you to sign in again, in my menu" }
        var text = e["message"] as? String ?? "ChatGPT had a problem"
        if let i = text.firstIndex(of: "{"), let j = try? JSONSerialization.jsonObject(with: Data(text[i...].utf8)) as? [String: Any], let inner = (j["error"] as? [String: Any] ?? j)["message"] as? String { text = inner }
        return "ChatGPT: " + text.prefix(160)
    }

    // MARK: Account

    /// Signed in with a ChatGPT plan, not an API key.
    static func ready() async -> Bool {
        guard let path else { return false }
        let r = await Shell.run(path, ["login", "status"], seconds: 15)
        return r.code == 0 && r.output.localizedCaseInsensitiveContains("chatgpt")
    }
    private func account() async throws -> Bool {
        let a = try await ask("account/read", ["refreshToken": false])["account"] as? [String: Any]
        return a?["type"] as? String == "chatgpt"
    }
    /// Uses the existing sign-in, or opens OpenAI's own page in the browser.
    func signIn() async throws {
        try await start()
        if try await account() { return }
        let r = try await ask("account/login/start", ["type": "chatgpt"])
        guard let s = r["authUrl"] as? String, let url = URL(string: s), url.scheme == "https", let host = url.host(),
              ["chatgpt.com", "openai.com"].contains(where: { host == $0 || host.hasSuffix("." + $0) }) else { throw Self.broken("Codex gave a sign-in page I don’t recognize") }
        Self.openPage(url)
        let login = r["loginId"] as? String ?? ""
        let late = Task { try await Task.sleep(for: .seconds(300)); signedIn?.resume(throwing: Self.broken("Sign-in took too long. Try again")); signedIn = nil }
        defer { late.cancel() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { signedIn = $0 }
        } onCancel: {
            Task { @MainActor in
                signedIn?.resume(throwing: CancellationError()); signedIn = nil
                _ = try? await ask("account/login/cancel", ["loginId": login], seconds: 5)
            }
        }
    }
    func models() async throws -> [(id: String, name: String, levels: [String])] {
        try await start()
        let all = try await ask("model/list", ["limit": 50, "includeHidden": false])["data"] as? [[String: Any]] ?? []
        let sorted = all.filter { $0["isDefault"] as? Bool == true } + all.filter { $0["isDefault"] as? Bool != true }
        return sorted.compactMap { m in (m["model"] ?? m["id"]).flatMap { $0 as? String }.map { ($0, m["displayName"] as? String ?? $0, (m["supportedReasoningEfforts"] as? [[String: Any]] ?? []).compactMap { $0["reasoningEffort"] as? String }) } }
    }

    // MARK: A request

    /// What a turn may contain. Anything else means Codex used a tool of its own, and the turn is stopped.
    private static let expected: Set<String> = ["userMessage", "agentMessage", "reasoning", "plan", "dynamicToolCall", "contextCompaction"]

    func run(_ text: String, with agent: Agent) async throws -> String {
        try await start()
        if thread?.model != agent.model { thread = nil }
        if thread == nil {
            let r = try await ask("thread/start", [
                "model": agent.model, "baseInstructions": agent.instructions, "cwd": try Self.emptyFolder().path, "sandbox": "read-only", "approvalPolicy": "never", "ephemeral": true, "serviceName": "dot",
                "config": ["web_search": "disabled"],
                "dynamicTools": Agent.tools.map { ["type": "function", "name": $0.name, "description": $0.about, "inputSchema": $0.schema] as [String: Any] },
            ])
            guard let id = (r["thread"] as? [String: Any])?["id"] as? String else { throw Self.broken("ChatGPT didn’t start a conversation") }
            thread = (id, agent.model)
        }
        guard let id = thread?.id else { throw Self.broken("ChatGPT didn’t start a conversation") }
        // A turn that was stopped has to be over first: one conversation takes one turn at a time.
        interrupt()
        await stopping?.value
        try Run.check()
        let (stream, feed) = AsyncStream<[String: Any]>.makeStream()
        turns += 1
        let mine = turns
        events = feed
        defer { if turns == mine { events = nil } } // unless a newer one listens by now
        let message = await agent.hands.message(text)
        try Task.checkCancellation()
        let turn = (try await ask("turn/start", ["threadId": id, "input": [["type": "text", "text": message, "text_elements": [Any]()] as [String: Any]]].merging(agent.effort.map { ["effort": $0] } ?? [:]) { $1 })["turn"] as? [String: Any])?["id"] as? String ?? ""
        var finished = false
        active = (id, turn)
        defer { if active?.turn == turn { if finished { active = nil } else { interrupt() } } }

        var said = "", seen: Set<String> = [], aside: Set<String> = [], speaking = ""
        agent.words?.drop()
        for await m in stream {
            try Run.check()
            let p = m["params"] as? [String: Any] ?? [:]
            if let from = p["threadId"] as? String, from != id { refuse(m); continue }
            // A step still arriving from a turn that was stopped.
            if let t = p["turnId"] as? String, !turn.isEmpty, t != turn { refuse(m); continue }
            switch m["method"] as? String ?? "" {
            case "item/agentMessage/delta":
                // Each message on its own, and not what it mutters on the way.
                guard let id = p["itemId"] as? String, !aside.contains(id), let more = p["delta"] as? String else { continue }
                if id != speaking { agent.words?.drop(); speaking = id }
                agent.words?.add(more)
            case "item/tool/call":
                agent.words?.drop()
                guard let call = p["callId"] as? String, let tool = p["tool"] as? String, Agent.tools.contains(where: { $0.name == tool }) else { refuse(m); throw Self.broken("ChatGPT tried a tool I don’t allow, so I stopped") }
                // The same call can be delivered twice; it runs once.
                let fresh = seen.insert(call).inserted
                let out: (text: String, pictures: [String]) = fresh ? await agent.use(tool, p["arguments"] as? [String: Any] ?? [:]) : ("Already done.", [])
                try Run.check()
                try send(["id": m["id"] ?? 0, "result": ["success": true, "contentItems": [["type": "inputText", "text": out.text]] + out.pictures.map { ["type": "inputImage", "imageUrl": "data:image/jpeg;base64," + $0] }] as [String: Any]])
            case "item/started":
                let item = p["item"] as? [String: Any], kind = item?["type"] as? String ?? ""
                if item?["phase"] as? String == "commentary", let id = item?["id"] as? String { aside.insert(id) }
                guard Self.expected.contains(kind) else { throw Self.broken("ChatGPT tried something I don’t allow, so I stopped") }
            case "item/completed":
                if let item = p["item"] as? [String: Any], item["type"] as? String == "agentMessage", item["phase"] as? String != "commentary", let t = item["text"] as? String { said = t }
            case "error":
                if p["willRetry"] as? Bool != true { throw Self.broken(Self.plain(p["error"] as? [String: Any] ?? [:])) }
            case "turn/completed":
                finished = true
                let t = p["turn"] as? [String: Any] ?? [:]
                if t["status"] as? String == "failed" { throw Self.broken(Self.plain(t["error"] as? [String: Any] ?? [:])) }
                let s = said.trimmingCharacters(in: .whitespacesAndNewlines)
                return s.isEmpty ? "Done" : s
            default: if m["id"] != nil { refuse(m) }
            }
        }
        try Task.checkCancellation()
        throw Self.broken("ChatGPT stopped unexpectedly. Try again")
    }
}
