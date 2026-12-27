// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks one question to the librarian for every kind of model: that a whole answer comes back, that a failure says
//          how it failed and reaches nobody else, that OpenCode is left tidy, and what the screen says about where a text
//          goes. Uses tiny servers and stand-in programs inside the test; no real model, tool or service is contacted.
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
    #expect(await kind(LibrarianCall(local: LocalModels(servers: []), folders: []), choice) == .unreached)

    let slow = try call("exec sleep 30")
    let asking = Task { try await slow.ask(choice, question) }
    try await Task.sleep(for: .milliseconds(200))
    asking.cancel()
    await #expect(throws: CancellationError.self) { try await asking.value }
}

@Test func whatIsAddedForABareQuestion() {
    func bare(_ kind: SubscriptionTool.Kind) -> [String] { SubscriptionTool(kind: kind, program: URL(filePath: "/nowhere")).bare.arguments }
    #expect(bare(.codex).contains("features.shell_tool=false") && bare(.codex).contains(#"model_reasoning_effort="low""#))
    #expect(bare(.claude) == ["--settings", #"{"disableAllHooks":true}"#])
    #expect(bare(.gemini) == ["--extensions", "none", "--allowed-mcp-server-names", "none"])
}

// MARK: OpenCode

/// OpenCode as far as one question needs it. Everything it is asked is written down as "path body".
private final class TinyOpenCode: Sendable {
    let client: OpenCodeClient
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
        client = OpenCodeClient(file: file)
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
    // One that was saved before the app knew where OpenCode's models run still opens, and is not said to stay at home.
    let old = try JSONDecoder().decode(ModelChoice.self, from: Data(#"{"route":{"openCode":{"provider":"p"}},"model":"m","name":"M","source":"Maker","costsMoney":false}"#.utf8))
    #expect(old.atHome == nil && !old.staysHome && old.whereItGoes == "Goes to Maker, through OpenCode")
}
