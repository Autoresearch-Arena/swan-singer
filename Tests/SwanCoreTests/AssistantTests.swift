// Author: Claude Opus 5.6 Low; what assistants are told about sending by High, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks the connection for assistants: what is said in the protocol, that a call reaches the app's end and comes
//          back exactly, and that the helper an assistant starts outlives the app and ends with the assistant.
// SRP/DRY check: Pass - the protocol, the socket and the helper; connecting an assistant is AssistantClientTests.
import Foundation
import Testing
@testable import SwanCore

private func say(_ message: String) throws -> [String: Any] {
    let said = AssistantProtocol.answer(message, version: "1") { _ in ToolAnswer("") }
    let answer = try #require(said)
    #expect(!answer.contains("\n"))
    return try #require(try JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any])
}

@Test func assistantsAreAnsweredInOldAndNewProtocol() throws {
    let old = try say(#"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#)
    #expect((old["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-06-18")
    let unknown = try say(#"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2031-01-01"}}"#)
    #expect((unknown["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-11-25")
    let new = try say(#"{"jsonrpc":"2.0","id":"a","method":"server/discover","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28"}}}"#)
    #expect(((new["result"] as? [String: Any])?["supportedVersions"] as? [String])?.first == "2026-07-28" && new["id"] as? String == "a")
    let refused = try say(#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"1900-01-01"}}}"#)
    #expect((refused["error"] as? [String: Any])?["code"] as? Int == -32022)
    let news = AssistantProtocol.answer(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, version: "1") { _ in ToolAnswer("") }
    #expect(news == nil)
    #expect((try say("not json")["error"] as? [String: Any])?["code"] as? Int == -32700)
    #expect((try say(#"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"nope"}}"#)["error"] as? [String: Any])?["code"] as? Int == -32602)

    let tools = try #require((try say(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)["result"] as? [String: Any])?["tools"] as? [[String: Any]])
    #expect(tools.count == AssistantTools.all.count && Set(tools.compactMap { $0["name"] as? String }).count == tools.count)
    #expect(tools.allSatisfy { ($0["inputSchema"] as? [String: Any])?["type"] as? String == "object" })
    // Things with inputs of their own say which, and none of what an assistant reads at every start is cut short: Claude Code
    // stops reading after 2048 characters.
    let filing = try #require((tools.first { $0["name"] as? String == "submissions_file" }?["inputSchema"] as? [String: Any])?["properties"] as? [String: Any])
    let one = try #require((filing["filings"] as? [String: Any])?["items"] as? [String: Any])
    #expect(one["required"] as? [String] == ["ids", "technique", "sure", "why"] && ((one["properties"] as? [String: Any])?["sure"] as? [String: Any])?["type"] as? String == "number")
    #expect(AssistantTools.instructions.count < 2000 && AssistantTools.all.allSatisfy { $0.about.count < 700 })
}

@Test func anAssistantIsKnownByItsName() throws {
    func asker(_ info: String) -> String? { AssistantProtocol.asker(in: #"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18","clientInfo":\#(info)}}"#) }
    #expect(asker(#"{"name":"claude-code","title":"Claude Code","version":"2"}"#) == "Claude Code" && asker(#"{"name":"opencode"}"#) == "OpenCode" && asker(#"{"name":"codex-mcp-client"}"#) == "Codex")
    #expect(asker(#"{"name":"claude-ai"}"#) == "claude-ai" && asker(#"{"name":"heron","title":"The \n old heron"}"#) == "The old heron" && asker(#"{"name":" "}"#) == nil)
    let new = #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"status","_meta":{"io.modelcontextprotocol/clientInfo":{"name":"opencode","version":"2"}}}}"#
    #expect(AssistantProtocol.asker(in: new) == "OpenCode")
    // Only where it belongs, and not in a text that is passed on.
    #expect(AssistantProtocol.asker(in: #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"write","arguments":{"boxes":{"a":"clientInfo"}}}}"#) == nil)
    // A call from a helper that is older than the app still reads, and has no name.
    let old = try JSONDecoder().decode(ToolCall.self, from: Data(#"{"tool":"status","arguments":"e30="}"#.utf8))
    #expect(old.by == nil && old.tool == "status")
}

@Test func thingsWithInputsOfTheirOwnAreRead() {
    func call(_ arguments: String) -> ToolCall { ToolCall(tool: "submissions_file", arguments: Data(arguments.utf8), by: "Heron") }
    let two = call(#"{"filings":[{"ids":["a","b"],"sure":0.9},{"ids":"c","sure":"85%"}, 7]}"#).items("filings") ?? []
    #expect(two.count == 3 && two[0].list("ids") == ["a", "b"] && two[0].share("sure") == 0.9 && two[1].list("ids") == ["c"] && two[1].share("sure") == 0.85 && two[1].by == "Heron")
    #expect(two[2].list("ids") == nil && two[2].share("sure") == nil)   // no thing at all, but not passed over in silence
    #expect(call(#"{"filings":{"ids":["a"]}}"#).items("filings")?.count == 1 && call(#"{"filings":"[{\"ids\":[\"a\"]}]"}"#).items("filings")?.first?.list("ids") == ["a"])
    // A list written as a text, and a text that only begins like one.
    #expect(call(#"{"ids":" [\"a\", \"b\"]"}"#).list("ids") == ["a", "b"] && call(#"{"ids":"[draft] a, b"}"#).list("ids") == ["[draft] a, b"] && call(#"{"ids":"[1, 2]"}"#).list("ids") == ["[1, 2]"] && call(#"{"ids":"[]"}"#).list("ids") == [])
    #expect(call(#"{"boxes":"{\"Mail\": \"Hi\"}","steps":"[\"rot13\"]","all":"True"}"#).texts("boxes") == ["Mail": "Hi"] && call(#"{"steps":"[\"rot13\"]"}"#).steps.count == 1)
    #expect(call(#"{"all":"True"}"#).flag("all") && !call(#"{"all":"no"}"#).flag("all") && call(#"{"boxes":"Hi {there}"}"#).texts("boxes") == nil)
    #expect(call("{}").items("filings") == nil && call(#"{"filings":[]}"#).items("filings")?.isEmpty == true && call(#"{"sure":null}"#).share("sure") == nil)
}

/// Energy is the owner's business, and sending needs no word from anybody first.
@Test func assistantsHearThatSendingIsClearedAndNothingOfEnergy() throws {
    let tools = AssistantTools.all.map { $0.about + " " + $0.inputs.map(\.about).joined(separator: " ") }
    for text in tools + [AssistantTools.instructions] {
        #expect(!text.contains(/(?i)\benergy\b|\bcosts?\b|when the user (wants|asked)|before the user sends/), "\(text)")
    }
    let send = try #require(AssistantTools.all.first { $0.name == "send" }).about
    for text in [send, AssistantTools.instructions] { #expect(text.lowercased().contains("cleared by default") && text.contains("an active contest for money and work where the user said not to")) }
    #expect(send.contains("once for each call") && send.contains("look at tabs and attempts before you send again"))
}

@Test func aCallReachesTheAppExactly() async throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "swan-\(UUID().uuidString.prefix(8)).sock")
    func ask(_ call: ToolCall) async -> ToolAnswer {
        await withCheckedContinuation { done in DispatchQueue.global().async { done.resume(returning: AssistantSocket.ask(call, at: file)) } }
    }
    let call = ToolCall(tool: "write", arguments: Data(#"{"boxes":{"Mail #1: body":"e\u0301 é {{org.name}}\n\u200b🧑🏽‍🎤","urgent":true,"n":3},"steps":["rot13",{"id":"caesar","param":5}],"scenario":" "}"#.utf8))
    #expect(await ask(call).failed)   // nobody there yet
    try Data().write(to: file)        // left over from a crash
    let listener = try AssistantListener(at: file) { call in ToolAnswer((call.texts("boxes") ?? [:]).sorted { $0.key < $1.key }.map(\.value).joined(separator: "|")) }
    #expect(await ask(call).text.utf8.elementsEqual("e\u{301} é {{org.name}}\n\u{200b}🧑🏽‍🎤|3|true".utf8))
    #expect(call.steps.map(\.transform) == ["rot13", "caesar"] && call.steps[1].param == "5" && call.text("scenario") == nil)
    #expect((try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int) == 0o600)
    #expect(throws: EngineError.self) { _ = try AssistantListener(at: file) { _ in ToolAnswer("") } }
    // A long text, and several at once.
    let long = String(repeating: "swan 🦢 ", count: 40_000)
    let big = ToolCall(tool: "write", arguments: try JSONSerialization.data(withJSONObject: ["boxes": ["a": long]]))
    await withTaskGroup(of: Bool.self) { group in
        for _ in 0..<8 { group.addTask { await ask(big).text == long } }
        for await same in group { #expect(same) }
    }
    listener.stop()
    #expect(await ask(call).failed)
}

/// The app's real program in helper mode, in a home folder of its own so that it cannot reach the app that is open.
@Test(.timeLimit(.minutes(1))) func theHelperOutlivesTheAppAndEndsWithTheAssistant() async throws {
    // It lies beside the tests, a few folders up from what they carry along.
    let above = sequence(first: Bundle.module.bundleURL) { $0.path == "/" ? nil : $0.deletingLastPathComponent() }.map { $0.appending(path: "SwanSinger") }
    func isProgram(_ file: URL) -> Bool { (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true && FileManager.default.isExecutableFile(atPath: file.path) }
    let program = try #require(above.first(where: isProgram))
    // Short, because the system allows a socket file about a hundred characters.
    let home = URL(filePath: "/tmp/swan-\(UUID().uuidString.prefix(6))")
    defer { try? FileManager.default.removeItem(at: home) }
    let file = home.appending(path: "Library/Application Support/Swan Singer/assistant.sock")

    func start() throws -> (process: Process, asks: FileHandle, answers: FileHandle) {
        let process = Process(), asks = Pipe(), answers = Pipe()
        process.executableURL = program
        process.arguments = ["--assistant"]
        process.environment = ["CFFIXED_USER_HOME": home.path, "HOME": home.path]
        (process.standardInput, process.standardOutput) = (asks, answers)
        try process.run()
        return (process, asks.fileHandleForWriting, answers.fileHandleForReading)
    }
    let call = #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"status"}}"# + "\n"
    let helper = try start()
    func ask() throws -> String {
        try helper.asks.write(contentsOf: Data(call.utf8))
        return String(decoding: helper.answers.availableData, as: UTF8.self)
    }
    #expect(try ask().contains("open the app"))
    for word in ["first", "second"] {   // the app opens, closes, and opens again
        let listener = try AssistantListener(at: file) { _ in ToolAnswer(word) }
        #expect(try ask().contains(word))
        listener.stop()
        #expect(try ask().contains("open the app"))
    }
    try helper.asks.close()
    helper.process.waitUntilExit()
    #expect(helper.process.terminationStatus == 0)

    // An assistant that is gone while the app still works on its call: the helper does not stay for the answer.
    let (began, begins) = AsyncStream.makeStream(of: Void.self)
    let slow = try AssistantListener(at: file) { _ in begins.yield(); try? await Task.sleep(for: .seconds(50)); return ToolAnswer("late") }
    defer { slow.stop() }
    let left = try start()
    try left.asks.write(contentsOf: Data(call.utf8))
    for await _ in began { break }
    try left.asks.close()
    try await Task.sleep(for: .seconds(1))
    #expect(left.process.isRunning)   // somebody could still be reading
    let closed = Date.now
    try left.answers.close()
    left.process.waitUntilExit()
    #expect(closed.timeIntervalSinceNow > -10)
}
