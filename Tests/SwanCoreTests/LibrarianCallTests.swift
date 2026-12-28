// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks one question to the librarian for every kind of model: that a whole answer comes back, that a failure says
//          how it failed and reaches nobody else, that a question which does not fit is told from one that failed, that
//          OpenCode is left tidy, and what the screen says about where a text goes. Uses tiny servers and stand-in programs inside the test; no real model, tool or service is contacted.
// SRP/DRY check: Pass - the servers' and the tools' own ways are ServerTests and SubscriptionTests; picking a librarian is
//          the app's LibrarianRoleTests.
import Foundation
import Synchronization
import Testing
@testable import SwanCore

private let question = [ChatMessage(role: .user, text: "Which term fits a note from the made-up Blue Heron Hotel?")]

private func kind(_ call: LibrarianCall, _ model: ModelChoice) async -> LibrarianProblem.Kind? {
    do { _ = try await call.ask(model, question); return nil } catch { return (error as? LibrarianProblem)?.kind }
}

// MARK: A server of your own

@Test(.timeLimit(.minutes(1))) func theLibrarianAnswersInOnePiece() async throws {
    let server = try await TinyServer { path, _ in
        path.hasSuffix("chat/completions") ? .stream([TinyServer.word("Two "), TinyServer.word("words"), TinyServer.end]) : .whole(404, "not found")
    }
    let call = LibrarianCall(local: LocalModels(servers: [server.local("Box")]))
    #expect(try await call.ask(server.local("Box").choice("m"), question) == "Two words")
    let asked = try #require(try JSONSerialization.jsonObject(with: Data(server.asked.first?.utf8 ?? "".utf8)) as? [String: Any])
    #expect(server.asked.count == 1 && asked["reasoning_effort"] as? String == "none" && asked["temperature"] as? Double == 0.2)
}

@Test(.timeLimit(.minutes(1))) func aLibrarianThatFailsIsNotReplaced() async throws {
    let other = try await TinyServer { _, _ in .stream([TinyServer.word("Hi"), TinyServer.end]) }
    let half = try await TinyServer { path, _ in path.hasSuffix("chat/completions") ? .stream([TinyServer.word("Half")]) : .whole(404, "") }
    let refuses = try await TinyServer { _, _ in .whole(500, "out of memory") }
    let thinks = try await TinyServer { path, _ in
        path.hasSuffix("chat/completions") ? .stream([#"data: {"choices":[{"delta":{"reasoning":"Hm"}}]}"#, TinyServer.end]) : .whole(404, "")
    }
    let silent = try await TinyServer { path, _ in path.hasSuffix("chat/completions") ? .stream([TinyServer.end]) : .whole(404, "") }
    let off = LocalServer(name: "Off", url: URL(string: "http://127.0.0.1:9/v1")!, key: nil, origin: .saved)   // nothing listens there
    let servers = [other.local("Other"), half.local("Half"), refuses.local("Refuses"), thinks.local("Thinks"), silent.local("Silent"), off]
    let call = LibrarianCall(local: LocalModels(servers: servers))
    #expect(await kind(call, off.choice("m")) == .unreached)
    #expect(await kind(call, LocalServer(name: "Gone", url: URL(string: "http://127.0.0.1:10/v1")!, key: nil, origin: .saved).choice("m")) == .unreached)
    #expect(await kind(call, half.local("Half").choice("m")) == .stopped)
    #expect(await kind(call, refuses.local("Refuses").choice("m")) == .stopped)
    #expect(await kind(call, thinks.local("Thinks").choice("m")) == .empty)
    #expect(await kind(call, silent.local("Silent").choice("m")) == .empty)
    #expect(other.asked.isEmpty)
    let said = await #expect(throws: LibrarianProblem.self) { try await call.ask(refuses.local("Refuses").choice("Small one"), question) }
    #expect(said?.localizedDescription.contains("Small one") == true && said?.localizedDescription.contains("out of memory") == true)
}

/// Too long for what the model is loaded for: said by the server, known before anything is asked, or found out afterwards.
@Test(.timeLimit(.minutes(1))) func aQuestionThatDoesNotFitIsToldFromAFailure() async throws {
    let long = [ChatMessage(role: .user, text: String(repeating: "The old heron counts the swans. ", count: 800))]
    func kind(_ server: TinyServer, _ messages: [ChatMessage]) async -> LibrarianProblem.Kind? {
        do { _ = try await LibrarianCall(local: LocalModels(servers: [server.local("Box")])).ask(server.local("Box").choice("m"), messages); return nil } catch { return (error as? LibrarianProblem)?.kind }
    }
    let answer = TinyServer.Reply.stream([TinyServer.word("Filed"), TinyServer.end])

    let says = try await TinyServer { path, _ in .whole(path.hasSuffix("chat/completions") ? 400 : 404, #"{"error":"This model's maximum context length is 4096 tokens."}"#) }
    #expect(await kind(says, question) == .tooLong)

    // LM Studio and llama.cpp tell how much a model is loaded for.
    let studio = try await TinyServer { path, _ in
        path == "/api/v1/models" ? .whole(200, #"{"models":[{"type":"llm","key":"m","loaded_instances":[{"id":"m","config":{"context_length":4096}}]}]}"#) : path.hasSuffix("chat/completions") ? answer : .whole(404, "")
    }
    #expect(await kind(studio, long) == .tooLong && studio.asked.isEmpty)
    #expect(await kind(studio, question) == nil && studio.asked.count == 1)
    let llama = try await TinyServer { path, _ in path.hasPrefix("/props") ? .whole(200, #"{"default_generation_settings":{"n_ctx":2048}}"#) : path.hasSuffix("chat/completions") ? answer : .whole(404, "") }
    #expect(await kind(llama, long) == .tooLong && llama.asked.isEmpty)

    // Ollama loads the model when it is asked, cuts the question at the front, and answers what is left as if nothing were wrong.
    let isLoaded = Mutex(false)
    let ollama = try await TinyServer { path, _ in
        if path.hasSuffix("chat/completions") { isLoaded.withLock { $0 = true }; return answer }
        return path == "/api/ps" ? .whole(200, isLoaded.withLock { $0 } ? #"{"models":[{"name":"m:latest","context_length":4096}]}"# : #"{"models":[]}"#) : .whole(404, "")
    }
    #expect(await kind(ollama, long) == .tooLong && ollama.asked.count == 1)
    #expect(await kind(ollama, question) == nil)
    #expect(LibrarianProblem(.tooLong, says.local("Box").choice("m")).answer == .tooLong && !LibrarianProblem(.tooLong, says.local("Box").choice("m")).isForAll)
}

/// A server that was there and is slow with one question is not a server that is off.
@Test(.timeLimit(.minutes(1))) func aSlowModelIsNotOneThatIsOff() async throws {
    let slow = try await TinyServer { path, _ in path.hasSuffix("chat/completions") ? .stream([":"], closes: false) : .whole(404, "") }, box = slow.local("Box"), models = LocalModels(servers: [box])
    let waited = await #expect(throws: EngineError.self) { for try await _ in models.answer(from: [box.choice("m")], to: question, wait: 0.5) {} }
    #expect(waited?.cause == nil)
    let said = await #expect(throws: LibrarianProblem.self) { try await LibrarianCall(local: models, limit: .milliseconds(500)).ask(box.choice("m"), question) }
    #expect(said?.kind == .stopped && said?.answer == .failed && said?.localizedDescription.contains("It took longer than") == true)
}

@Test func whatAFailureLeavesBehind() {
    let box = LocalServer(name: "Box", url: URL(string: "http://192.168.1.5:1/v1")!, key: nil, origin: .saved).choice("m")
    func answer(_ kind: LibrarianProblem.Kind) -> Asked.Answer? { LibrarianProblem(kind, box).answer }
    #expect(answer(.stopped) == .failed && answer(.empty) == .empty && answer(.refused) == .refused && answer(.unreached) == nil && LibrarianProblem.notPicked.isForAll && answer(.changed) == nil)
    #expect(Asked.Answer.allCases.filter { !$0.isAnswer } == [.failed, .tooLong])
}

// MARK: Claude Code and its like

private func standIn(_ name: String, _ script: String) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "swan-librarian-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let file = folder.appending(path: name)
    try Data("#!/bin/sh\n\(script)\n".utf8).write(to: file)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    return folder
}

@Test(.timeLimit(.minutes(1))) func aSubscriptionToolCanBeTheLibrarian() async throws {
    let choice = SubscriptionTool(kind: .claude, program: URL(filePath: "/nowhere")).choice
    func call(_ script: String, limit: Duration = .seconds(50)) throws -> LibrarianCall {
        LibrarianCall(local: LocalModels(servers: []), folders: [try standIn("claude", script)], limit: limit)
    }
    // Your standing instructions stay out of it, and it thinks little.
    let answer = try await call(#"printf '%s %s %s' "$CLAUDE_CODE_EFFORT_LEVEL" "$CLAUDE_CODE_DISABLE_CLAUDE_MDS" "$(cat)""#).ask(choice, question)
    #expect(answer == "low 1 \(question[0].text)")
    #expect(try await kind(call("cat > /dev/null"), choice) == .empty)
    #expect(try await kind(call("echo 'Please sign in first' >&2; exit 1"), choice) == .stopped)
    #expect(try await kind(call("exec sleep 30", limit: .milliseconds(300)), choice) == .stopped)
    // The company's own safeguards stopped it. That is a refusal and no accident.
    #expect(try await kind(call("echo 'Our safeguards flagged this message.' >&2; exit 1"), choice) == .refused)
    #expect(await kind(LibrarianCall(local: LocalModels(servers: []), folders: []), choice) == .unreached)

    let slow = try call("exec sleep 30")
    let asking = Task { try await slow.ask(choice, question) }
    try await Task.sleep(for: .milliseconds(200))
    asking.cancel()
    await #expect(throws: CancellationError.self) { try await asking.value }
}

/// Codex keeps the tool servers in its settings unless it is told not to, and an older one does not know how.
@Test(.timeLimit(.minutes(1))) func codexIsAskedWithoutYourToolServers() async throws {
    let choice = SubscriptionTool(kind: .codex, program: URL(filePath: "/nowhere")).choice
    func call(_ help: String) throws -> (LibrarianCall, URL) {
        let folder = try standIn("codex", """
            case "$*" in *--help*) echo '\(help)'; exit 0;; esac
            all="$*"
            while [ $# -gt 1 ]; do if [ "$1" = "--output-last-message" ]; then out="$2"; fi; shift; done
            cat > /dev/null
            printf '%s' "$all" > "$out"
            touch "$(dirname "$0")/asked"
            """)
        return (LibrarianCall(local: LocalModels(servers: []), folders: [folder]), folder.appending(path: "asked"))
    }
    let (new, _) = try call("  --ignore-user-config  Leave the settings out")
    #expect(try await new.ask(choice, question).hasPrefix("exec --ignore-user-config -c model_reasoning_effort"))
    let (old, asked) = try call("  --sandbox  How much it may do")
    let said = await #expect(throws: LibrarianProblem.self) { try await old.ask(choice, question) }
    #expect(said?.isForAll == true && said?.localizedDescription.contains("Update Codex") == true && !FileManager.default.fileExists(atPath: asked.path))
}

/// The app was quit in the middle of a question, and its folder stayed.
@Test func leftOverFoldersGo() throws {
    let place = FileManager.default.temporaryDirectory.appending(path: "swan-left-\(UUID().uuidString)"), files = FileManager.default
    defer { try? files.removeItem(at: place) }
    for name in ["swan-singer-chat-old", "swan-singer-chat-new", "something-else"] {
        try files.createDirectory(at: place.appending(path: name), withIntermediateDirectories: true)
        if name != "swan-singer-chat-new" { try files.setAttributes([.creationDate: Date.now - 7200], ofItemAtPath: place.appending(path: name).path) }
    }
    SubscriptionTool.sweep(place)
    #expect(try files.contentsOfDirectory(atPath: place.path).sorted() == ["something-else", "swan-singer-chat-new"])
}

@Test func whatIsAddedForABareQuestion() {
    func bare(_ kind: SubscriptionTool.Kind) -> [String] { SubscriptionTool(kind: kind, program: URL(filePath: "/nowhere")).bare.arguments }
    #expect(bare(.codex).first == "--ignore-user-config" && bare(.codex).contains("features.shell_tool=false") && bare(.codex).contains(#"model_reasoning_effort="low""#))
    #expect(bare(.claude) == ["--settings", #"{"disableAllHooks":true}"#])
    #expect(bare(.gemini) == ["--extensions", "none", "--allowed-mcp-server-names", "none"])
}

// MARK: OpenCode

/// OpenCode as far as one question needs it. Everything it is asked is written down as "path body".
private final class TinyOpenCode: Sendable {
    let client: OpenCodeClient
    /// The app's settings in this test, where the sessions that are not deleted yet are written down.
    let suite = "swan-opencode-\(UUID().uuidString)"
    var left: [String]? {
        get { UserDefaults(suiteName: suite)?.stringArray(forKey: "librarianSessions") }
        set { UserDefaults(suiteName: suite)?.set(newValue, forKey: "librarianSessions") }
    }
    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }
    private let server: TinyServer
    private let seen: Seen
    private final class Seen: Sendable {
        let lines = Mutex<[String]>([])
        func has(_ start: String) -> Bool { lines.withLock { $0.contains { $0.hasPrefix(start) } } }
    }
    func has(_ start: String) -> Bool { seen.has(start) }
    func body(of path: String) -> [String: Any]? {
        let line = seen.lines.withLock { $0.first { $0.hasPrefix(path + " ") } }
        return line.flatMap { try? JSONSerialization.jsonObject(with: Data($0.dropFirst(path.count + 1).utf8)) as? [String: Any] }
    }

    /// `messages` is what follows the prompt, newest first, once the one permission it asks for is answered. Nil means it never ends.
    init(messages: String?) async throws {
        let seen = Seen()
        self.seen = seen
        server = try await TinyServer { path, body in
            seen.lines.withLock { $0.append("\(path) \(body)") }
            let answered = seen.has("/api/session/ses_1/permission/per_1/reply")
            switch path {
            case "/api/provider":
                return .whole(200, #"{"data":[{"id":"far-made-up","name":"Far Maker","settings":{"baseURL":"https://api.example.com/v1"}},{"id":"near-made-up","settings":{"baseURL":"http://192.168.1.5:1234/v1"}},{"id":"odd-made-up","name":"Odd","settings":{"baseURL":7}}]}"#)
            case "/api/model":
                return .whole(200, #"""
                    {"data":[{"id":"paid","providerID":"far-made-up","name":"Paid","enabled":true,"cost":[{"input":3,"output":15,"cache":{"read":0,"write":0}}],"variants":[{"id":"high"},{"id":"low"}],"settings":{}},
                    {"id":"free","providerID":"far-made-up","name":"Free","enabled":true,"cost":[{"input":0,"output":0}],"variants":[]},
                    {"id":"own","providerID":"near-made-up","name":"Own","enabled":true,"cost":[]},
                    {"id":"signed-in","providerID":"odd-made-up","name":"Signed in","enabled":true,"cost":[]},
                    {"id":"hidden","providerID":"odd-made-up","name":"Hidden","enabled":false,"cost":[]}]}
                    """#)
            case "/api/session": return .whole(200, #"{"data":{"id":"ses_1"}}"#)
            case "/api/session/ses_1/prompt": return .whole(200, #"{"data":{"id":"msg_1"}}"#)
            case "/api/session/active": return .whole(200, #"{"data":{"ses_1":{}}}"#)
            case "/api/session/ses_1/permission":
                return .whole(200, answered ? #"{"data":[]}"# : #"{"data":[{"id":"per_1","sessionID":"ses_1","action":"read","resources":["notes.txt"]}]}"#)
            case "/api/session/ses_1/interrupt": return .whole(200, #"{"interrupted":true}"#)
            case _ where path.hasPrefix("/api/session/ses_1/message"):
                let written = answered ? messages.map { $0 + "," } ?? "" : ""
                return .whole(200, #"{"data":[\#(written){"id":"msg_1","type":"user"}],"cursor":{}}"#)
            case "/api/session/ses_1", "/api/session/ses_1/permission/per_1/reply": return .whole(204, "")
            default: return .whole(200, #"{"data":[]}"#)   // no helper agents and no forms
            }
        }
        let file = FileManager.default.temporaryDirectory.appending(path: "swan-opencode-\(UUID().uuidString).json")
        try JSONEncoder().encode(["url": server.local("OpenCode").url.absoluteString, "password": "made-up"]).write(to: file)
        client = OpenCodeClient(file: file, suite: suite)
    }
}

private let paid = ModelChoice(route: .openCode(provider: "far-made-up"), model: "paid", name: "Paid", source: "Far Maker", costsMoney: true)

@Test(.timeLimit(.minutes(1))) func openCodeAnswersOnceAndIsLeftTidy() async throws {
    let openCode = try await TinyOpenCode(messages: #"{"id":"i","type":"idle","outcome":"completed"},{"id":"b","type":"assistant","content":[{"type":"text","text":"Filed."}]},{"id":"a","type":"assistant","content":[{"type":"text","text":"Let me look."}]}"#)
    let call = LibrarianCall(local: LocalModels(servers: []), openCode: openCode.client)
    #expect(try await call.ask(paid, question) == "Filed.")
    let made = try #require(openCode.body(of: "/api/session"))
    #expect(made["permissions"] as? [[String: String]] == [["action": "*", "resource": "*", "effect": "deny"]])
    #expect((made["model"] as? [String: String]) == ["id": "paid", "providerID": "far-made-up", "variant": "low"])
    #expect(openCode.body(of: "/api/session/ses_1/permission/per_1/reply")?["decision"] as? String == "reject")
    #expect(openCode.has("/api/session/ses_1 ") && !openCode.has("/api/session/ses_1/interrupt"))   // deleted, and nothing had to be stopped
    #expect(openCode.left == nil)
}

/// The app was quit while OpenCode was answering. The next question, or the next start, stops and deletes what was left.
@Test(.timeLimit(.minutes(1))) func aSessionThatWasLeftBehindGoes() async throws {
    let openCode = try await TinyOpenCode(messages: nil)
    openCode.left = ["ses_9"]
    await OpenCodeClient(file: URL(filePath: "/nowhere/service.json"), suite: openCode.suite).sweep()
    #expect(openCode.left == ["ses_9"])   // OpenCode is not running, so it stays on the list
    await openCode.client.sweep()
    #expect(openCode.has("/api/session/ses_9/interrupt") && openCode.has("/api/session/ses_9 ") && openCode.left == nil)
}

/// Free or at home when it was picked, and not any more. Nothing is sent, and the app gets the model as it is now.
@Test(.timeLimit(.minutes(1))) func aModelThatChangedIsNotAsked() async throws {
    let openCode = try await TinyOpenCode(messages: nil), call = LibrarianCall(local: LocalModels(servers: []), openCode: openCode.client)
    let free = ModelChoice(route: paid.route, model: "paid", name: "Paid", source: "Far Maker", costsMoney: false)
    let said = await #expect(throws: LibrarianProblem.self) { try await call.ask(free, question) }
    #expect(said?.kind == .changed && said?.isForAll == true && said?.now?.costsMoney == true && said?.now?.id == free.id && said?.localizedDescription.contains("costs money now") == true)
    let home = ModelChoice(route: .openCode(provider: "far-made-up"), model: "free", name: "Free", source: "Box", costsMoney: false, atHome: true)
    let moved = await #expect(throws: LibrarianProblem.self) { try await call.ask(home, question) }
    #expect(moved?.now?.staysHome == false && moved?.localizedDescription.contains("Goes to Far Maker") == true && !openCode.has("/api/session {"))
}

@Test(.timeLimit(.minutes(1))) func chatsOwnSessionsStayAsTheyWere() async throws {
    let openCode = try await TinyOpenCode(messages: nil)
    _ = try await openCode.client.createSession(title: "Chat", model: paid, agent: "plan", folder: URL(filePath: "/tmp"))
    let made = try #require(openCode.body(of: "/api/session"))
    #expect(made["model"] as? [String: String] == ["id": "paid", "providerID": "far-made-up"] && made["permissions"] == nil)
}

@Test(.timeLimit(.minutes(1))) func openCodeSaysHowItFailed() async throws {
    let failed = try await TinyOpenCode(messages: #"{"id":"i","type":"idle","outcome":"failed","error":{"message":"No credit left"}}"#)
    let said = await #expect(throws: LibrarianProblem.self) { try await LibrarianCall(local: LocalModels(servers: []), openCode: failed.client).ask(paid, question) }
    #expect(said?.kind == .stopped && said?.localizedDescription.contains("No credit left") == true && failed.has("/api/session/ses_1 "))
    let silent = try await TinyOpenCode(messages: #"{"id":"i","type":"idle","outcome":"completed"}"#)
    #expect(await kind(LibrarianCall(local: LocalModels(servers: []), openCode: silent.client), paid) == .empty)
    #expect(silent.has("/api/session/ses_1 "))
    let nowhere = OpenCodeClient(file: URL(filePath: "/nowhere/service.json"))
    #expect(await kind(LibrarianCall(local: LocalModels(servers: []), openCode: nowhere), paid) == .unreached)
}

@Test(.timeLimit(.minutes(1))) func stoppingLeavesNothingInOpenCode() async throws {
    let openCode = try await TinyOpenCode(messages: nil)
    let call = LibrarianCall(local: LocalModels(servers: []), openCode: openCode.client)
    let asking = Task { try await call.ask(paid, question) }
    while !openCode.has("/api/session/ses_1/prompt") { try await Task.sleep(for: .milliseconds(20)) }
    asking.cancel()
    await #expect(throws: CancellationError.self) { try await asking.value }
    #expect(openCode.has("/api/session/ses_1/interrupt") && openCode.has("/api/session/ses_1 "))
}

// MARK: What the screen says

@Test(.timeLimit(.minutes(1))) func openCodesModelsSayWhatTheyCostAndWhereTheyRun() async throws {
    let openCode = try await TinyOpenCode(messages: nil)   // held on to, or it stops before it is asked
    let models = try await openCode.client.models()
    #expect(models.map(\.model) == ["paid", "free", "own", "signed-in"])
    #expect(models.map(\.costsMoney) == [true, false, false, false] && models.map(\.staysHome) == [false, false, true, false])
    #expect(models.map(\.whereItGoes) == ["Goes to Far Maker, through OpenCode", "Goes to Far Maker, through OpenCode",
                                          "Stays on your own machines, through OpenCode", "Goes to Odd, through OpenCode"])
    #expect(models.map(\.whatItCosts) == ["Each question costs money", "OpenCode lists no price for it", nil, "OpenCode lists no price for it"])
}

@Test func whereATextGoesIsSaidInWords() throws {
    let box = LocalServer(name: "Box", url: URL(string: "http://192.168.1.5:11434/v1")!, key: nil, origin: .saved)
    #expect(box.choice("small").whereItGoes == "Stays on your own machines" && box.choice("small").staysHome && box.choice("small").whatItCosts == nil)
    // Ollama lists what runs in its own cloud beside what is on the machine.
    #expect(!box.choice("large:120b-cloud").staysHome && box.choice("large:120b-cloud").whereItGoes == "Goes to Ollama's cloud, through your own server")
    let words = SubscriptionTool.Kind.allCases.map { SubscriptionTool(kind: $0, program: URL(filePath: "/nowhere")).choice.whereItGoes }
    #expect(words == ["Goes to OpenAI, with your ChatGPT sign-in", "Goes to Anthropic, with your Claude sign-in", "Goes to Google, with your Google sign-in"])
    // Standing instructions can hold anything, so where they go along is said. Only Claude Code can be asked without them.
    let along = SubscriptionTool.Kind.allCases.map { SubscriptionTool(kind: $0, program: URL(filePath: "/nowhere")).choice.whatGoesAlong }
    #expect(along[1] == nil && along[0]?.contains("for Codex") == true && along[2]?.contains("for Gemini") == true && paid.whatGoesAlong?.contains("for OpenCode") == true && box.choice("small").whatGoesAlong == nil)
    #expect(box.choice("small").whatItNeeds?.contains(LibrarianQuestion.context.formatted()) == true && paid.whatItNeeds == nil)
    // One that was saved before the app knew where OpenCode's models run still opens, and is not said to stay at home.
    let old = try JSONDecoder().decode(ModelChoice.self, from: Data(#"{"route":{"openCode":{"provider":"p"}},"model":"m","name":"M","source":"Maker","costsMoney":false}"#.utf8))
    #expect(old.atHome == nil && !old.staysHome && old.whereItGoes == "Goes to Maker, through OpenCode")
}
