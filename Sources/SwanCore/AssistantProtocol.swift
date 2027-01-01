// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
//         Which session a call is from, and refusing what a tool does not take, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
//         Grey submit, and staying until each run is judged, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 26-December-2026, changed 1-January-2027
// PURPOSE: The conversation with an assistant such as Claude Code, Codex or Gemini, in the Model Context Protocol: one JSON
//          message a line. Understands the newest version (2026-07-28, where every request stands by itself) and the older
//          ones that begin with a greeting, because assistants still use both. Knows nothing about the Arena: which tools
//          there are is AssistantTools, and what one does is up to whoever is passed in as `call`.
// SRP/DRY check: Pass - getting a call to the open app is AssistantSocket; the helper mode that joins the two is below.
import Foundation

/// What a tool gave back: text for the assistant, or a sentence about what went wrong.
public struct ToolAnswer: Codable, Sendable, Equatable {
    public let text: String
    public let failed: Bool
    public init(_ text: String, failed: Bool = false) { (self.text, self.failed) = (text, failed) }
}

/// One use of a tool, on its way to the open app. The arguments stay JSON until the tool itself reads them.
public struct ToolCall: Codable, Sendable {
    public let tool: String
    public let arguments: Data
    /// Which assistant it is, such as "Claude Code". Nil when it did not say.
    public var by: String?
    /// Which connection it came over, so that two sessions of the same assistant are told apart. Each helper makes one up when it
    /// starts. Nil for a single call from a shell, which has no session, and for a helper from before there were any.
    public var session: String?
    /// The helper's process, by which the app can tell that a session is gone. Nil like the session, and for an older helper.
    public var process: Int32?
    public init(tool: String, arguments: Data, by: String? = nil, session: String? = nil, process: Int32? = nil) { (self.tool, self.arguments, self.by, self.session, self.process) = (tool, arguments, by, session, process) }

    var values: [String: Any] { (try? JSONSerialization.jsonObject(with: arguments)) as? [String: Any] ?? [:] }
    /// The same, with a list or an object that was written as a text opened, because models do both. A text that only begins like
    /// one stays as it is.
    private func opened(_ name: String) -> Any? {
        guard let text = values[name] as? String, let first = text.first(where: { !$0.isWhitespace }), "[{".contains(first) else { return values[name] }
        return (try? JSONSerialization.jsonObject(with: Data(text.utf8))) ?? text
    }
    /// Nil when it is missing or blank, because models send "" for something they mean to leave out.
    public func text(_ name: String) -> String? {
        guard let text = values[name] as? String, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return text
    }
    public func flag(_ name: String) -> Bool { values[name] as? Bool ?? (text(name)?.lowercased() == "true") }
    public func number(_ name: String) -> Int? { (values[name] as? NSNumber)?.intValue ?? text(name).flatMap { Int($0) } }
    /// Several texts. One text alone counts as a list of one, because models write that too.
    public func list(_ name: String) -> [String]? { opened(name) as? [String] ?? text(name).map { [$0] } }
    /// The text exactly as it came, blank or not.
    public func exact(_ name: String) -> String? { values[name] as? String }
    /// Names with a text each. Numbers and true or false become text, as tick boxes and number boxes take those.
    public func texts(_ name: String) -> [String: String]? {
        (opened(name) as? [String: Any])?.compactMapValues { value in
            if let text = value as? String { return text }
            guard let number = value as? NSNumber else { return nil }
            return CFGetTypeID(number) == CFBooleanGetTypeID() ? (number.boolValue ? "true" : "false") : number.stringValue
        }
    }
    /// How much, from 0 to 1, also when it was said in percent or as a text. Nil when it is missing.
    public func share(_ name: String) -> Double? { values[name].flatMap { $0 is NSNull ? nil : LibrarianQuestion.sureness($0) } }
    /// Several things, each with inputs of its own that are read the way a call's are. One alone counts as a list of one. What is
    /// no such thing at all comes out as one without inputs.
    public func items(_ name: String) -> [ToolCall]? {
        let value = opened(name)
        return (value as? [Any] ?? (value as? [String: Any]).map { [$0] })?.map { one in
            ToolCall(tool: tool, arguments: (one as? [String: Any]).flatMap { try? JSONSerialization.data(withJSONObject: $0) } ?? Data("{}".utf8), by: by, session: session)
        }
    }
    /// A chain of transforms: each a name, or a name with its setting.
    public var steps: [ChainStep] {
        (opened("steps") as? [Any] ?? []).compactMap { step in
            if let name = step as? String { return ChainStep(name) }
            guard let step = step as? [String: Any], let name = step["id"] as? String else { return nil }
            return ChainStep(name, param: step["param"] as? String ?? (step["param"] as? NSNumber)?.stringValue)
        }
    }
}

public enum AssistantProtocol {
    static let newest = "2026-07-28"
    static let withGreeting = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    private static let versionKey = "io.modelcontextprotocol/protocolVersion"

    /// The assistant that wrote a line, when it says so: in its greeting, or in the newest version with every request. For the
    /// ones this app knows, the name you know them by.
    static func asker(in line: String) -> String? {
        guard line.contains("clientInfo"), let message = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any], let params = message["params"] as? [String: Any],
              let info = (params["clientInfo"] ?? (params["_meta"] as? [String: Any])?["io.modelcontextprotocol/clientInfo"]) as? [String: Any], let name = info["name"] as? String else { return nil }
        // Not just "claude", because the Claude app is another one.
        if let known = AssistantClient.Kind.allCases.first(where: { name.lowercased().hasPrefix($0 == .claude ? "claude-code" : $0.rawValue) }) { return known.title }
        let own = (info["title"] as? String ?? name).split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(40)
        return own.isEmpty ? nil : String(own)
    }

    /// The answer to one line, or nil when none is due. `call` runs a tool and may take its time.
    public static func answer(_ line: String, version: String, call: (ToolCall) -> ToolAnswer) -> String? {
        guard let message = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any] else {
            return text(["id": NSNull(), "error": ["code": -32700, "message": "That line is not a JSON message."]])
        }
        // Without an id it is news, such as "initialized" or "cancelled", and gets no answer.
        guard let id = message["id"], let method = message["method"] as? String else { return nil }
        func result(_ value: [String: Any]) -> String? { text(["id": id, "result": value]) }
        func problem(_ code: Int, _ words: String, _ data: [String: Any]? = nil) -> String? {
            var error: [String: Any] = ["code": code, "message": words]
            error["data"] = data
            return text(["id": id, "error": error])
        }
        let params = message["params"] as? [String: Any] ?? [:]
        let known = [newest] + withGreeting
        let asked = (params["_meta"] as? [String: Any])?[versionKey] as? String
        if let asked, !known.contains(asked) {
            return problem(-32022, "Unsupported protocol version", ["supported": known, "requested": asked])
        }
        let server = ["name": "swan-singer", "title": "Swan Singer", "version": version]
        // The newest version wants these two on lists; older ones ignore them. The list changes only with the app itself.
        let lasting: [String: Any] = ["resultType": "complete", "ttlMs": 300_000, "cacheScope": "public"]

        switch method {
        case "initialize":
            let wanted = params["protocolVersion"] as? String ?? ""
            return result(["protocolVersion": withGreeting.contains(wanted) ? wanted : withGreeting[0], "capabilities": ["tools": ["listChanged": true]],
                           "serverInfo": server, "instructions": AssistantTools.instructions])
        case "server/discover":
            return result(lasting.merging(["supportedVersions": known, "capabilities": ["tools": [:] as [String: Any]],
                                           "_meta": ["io.modelcontextprotocol/serverInfo": server], "instructions": AssistantTools.instructions]) { $1 })
        case "ping": return result([:])
        case "tools/list": return result(lasting.merging(["tools": AssistantTools.all.map(\.listed)]) { $1 })
        case "tools/call":
            let arguments = params["arguments"] as? [String: Any] ?? [:], name = params["name"] as? String ?? "that"
            // An earlier name, and an input that the tool does not have, are refused with the right name.
            if let refusal = AssistantTools.refusal(name, arguments.keys) { return problem(-32602, refusal) }
            let answer = call(ToolCall(tool: name, arguments: (try? JSONSerialization.data(withJSONObject: arguments)) ?? Data("{}".utf8)))
            return result(["resultType": "complete", "content": [["type": "text", "text": answer.text]], "isError": answer.failed])
        default: return problem(-32601, "Swan Singer does not know \(method).")
        }
    }

    private static func text(_ message: [String: Any]) -> String? {
        (try? JSONSerialization.data(withJSONObject: message.merging(["jsonrpc": "2.0"]) { $1 }, options: [.sortedKeys, .withoutEscapingSlashes]))
            .map { String(decoding: $0, as: UTF8.self) }
    }
}

/// The app's own program without a window, started by the assistant. It reads questions and writes answers until the
/// assistant closes the line. It lists the tools itself, so an assistant can start before the app is open, and it looks for
/// the app anew at each call, so the app can be closed and opened again in the middle of a session. When the app was updated it
/// starts itself anew on the same line and says that its list of tools changed, so a session that is open gets the new ones.
public enum AssistantHelper {
    private static let renewed = "SWANSINGER_RENEWED"
    /// The session's id goes along when the helper starts itself anew, so an update of the app does not cost a session its tab.
    private static let sessionKey = "SWANSINGER_SESSION"

    public static func run(version: String, socket: URL = AssistantSocket.file) {
        let session = ProcessInfo.processInfo.environment[sessionKey] ?? UUID().uuidString
        unsetenv(sessionKey)
        let calls = DispatchGroup(), writing = NSLock(), underWay = Counter()
        @Sendable func write(_ line: String) { writing.withLock { FileHandle.standardOutput.write(Data((line + "\n").utf8)) } }
        @Sendable func reply(_ line: String, _ asker: String?) {
            func ask(_ call: ToolCall) -> ToolAnswer {
                var call = call
                (call.by, call.session, call.process) = (asker, session, getpid())
                return AssistantSocket.ask(call, at: socket)
            }
            if let answer = AssistantProtocol.answer(line, version: version, call: ask) { write(answer) }
        }
        // Older versions say who they are only once, in the greeting. Those also want to be told when the tools change.
        var asker: String?, isGreeted = false
        if let before = ProcessInfo.processInfo.environment[renewed] {
            unsetenv(renewed)
            isGreeted = before.hasPrefix("greeted ")
            let name = isGreeted ? String(before.dropFirst(8)) : before
            asker = name.isEmpty ? nil : name
            // The newest version has no greeting and asks for the list anew by itself.
            if isGreeted { write(#"{"jsonrpc":"2.0","method":"notifications/tools/list_changed"}"#) }
        }
        let program = Bundle.main.executablePath ?? CommandLine.arguments[0], first = stamp(of: program)
        var seen = first, input = Lines()
        while let line = input.next(idle: {
            // Only between questions, and once the new program has been the same for two looks, as it is still being copied before that.
            let now = stamp(of: program)
            defer { seen = now }
            guard underWay.isZero, let now, now != first, now == seen, FileManager.default.isExecutableFile(atPath: program) else { return }
            setenv(renewed, (isGreeted ? "greeted " : "") + (asker ?? ""), 1)
            setenv(sessionKey, session, 1)
            var words = ([program] + CommandLine.arguments.dropFirst()).map { strdup($0) } + [nil]
            execv(program, &words)
            for name in [renewed, sessionKey] { unsetenv(name) }   // it did not start, so this one goes on
        }) {
            if line.isEmpty { continue }
            asker = AssistantProtocol.asker(in: line) ?? asker
            if line.contains("\"initialize\"") { isGreeted = true }
            let by = asker
            // A tool can take a while, and the assistant may ask something else meanwhile.
            if line.contains("tools/call") {
                underWay.add(1)
                DispatchQueue.global().async(group: calls) { reply(line, by); underWay.add(-1) }
            } else { reply(line, by) }
        }
        // No more questions will come. An answer still on its way is waited for, unless nobody is left to read it.
        while calls.wait(timeout: .now() + 0.5) == .timedOut { if isDeserted(1) { return } }
    }

    /// What the program says to --help.
    public static let help = """
    Swan Singer, the Mac app for Gray Swan Arena. Its tools work from a shell while the app is open:

      SwanSinger --tool                       lists every tool with its inputs
      SwanSinger --tool arena_tabs            uses one that needs no input
      SwanSinger --tool send '{"slot":"A3"}'  uses one with inputs, as one JSON object

    Each call stands by itself, so name the tab with slot in every one that works in a tab: an agents' tab by its label, such as A3, or one of
    the user's own by its number. arena_open_tab opens one and says its label.

    Usual order: mrgoose_status, challenge_sheet, arena_write, arena_form, send, arena_response until every run has its verdict, close_tab. The app submits a
    run once the model has answered, and it counts when arena_response shows its verdict; submit does it by hand. An assistant that keeps a connection starts SwanSinger --assistant.
    """

    /// One tool, from a shell: `--tool send '{"slot":"A3"}'`. For an assistant that has no connection, or an older one. Prints the
    /// answer and gives 0, or 1 when it did not work. Without a name it lists the tools.
    public static func once(_ words: [String], socket: URL = AssistantSocket.file) -> Int32 {
        guard let name = words.first else {
            for tool in AssistantTools.all { print("\(tool.name)(\(tool.inputs.map(\.name).joined(separator: ", "))): \(tool.about)\n") }
            return 0
        }
        func fail(_ said: String) -> Int32 { FileHandle.standardError.write(Data((said + "\n").utf8)); return 1 }
        if AssistantTools.named(name) == nil { return fail("\(AssistantTools.refusal(name, []) ?? "") --tool alone lists them.") }
        let given = Data((words.count > 1 ? words[1] : "{}").utf8)
        guard let inputs = (try? JSONSerialization.jsonObject(with: given)) as? [String: Any] else { return fail("The inputs have to be one JSON object, such as '{\"slot\":\"A3\"}'.") }
        if let refusal = AssistantTools.refusal(name, inputs.keys) { return fail(refusal) }
        let answer = AssistantSocket.ask(ToolCall(tool: name, arguments: given, by: "A shell"), at: socket)
        if answer.failed { return fail(answer.text) }
        print(answer.text)
        return 0
    }

    /// When the program was written and which file it is. An update changes both.
    private static func stamp(of program: String) -> [Int]? {
        var about = stat()
        return stat(program, &about) == 0 ? [Int(about.st_ino), about.st_mtimespec.tv_sec, about.st_mtimespec.tv_nsec, Int(about.st_size)] : nil
    }

    /// How many calls are being worked on.
    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func add(_ more: Int) { lock.withLock { count += more } }
        var isZero: Bool { lock.withLock { count == 0 } }
    }

    /// Lines from the assistant. Its own reader, because the system's cannot say whether half a line is waiting, and starting anew
    /// then would lose it.
    private struct Lines {
        private var waiting = Data()

        /// Nil when the other end closed. `idle` is called every two seconds while nothing at all is waiting.
        mutating func next(idle: () -> Void) -> String? {
            while true {
                if let end = waiting.firstIndex(of: 10) {
                    defer { waiting = Data(waiting[(end + 1)...]) }
                    return String(decoding: waiting[..<end], as: UTF8.self)
                }
                var look = pollfd(fd: 0, events: Int16(POLLIN), revents: 0)
                let found = poll(&look, 1, 2000)
                if found < 0, errno == EINTR { continue }
                guard found != 0 else {
                    if waiting.isEmpty { idle() }
                    continue
                }
                var part = [UInt8](repeating: 0, count: 65_536)
                let count = read(0, &part, part.count)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else {
                    defer { waiting = Data() }
                    return waiting.isEmpty ? nil : String(decoding: waiting, as: UTF8.self)
                }
                waiting.append(contentsOf: part[..<count])
            }
        }
    }

    /// Whether the other end of a pipe or socket has been closed.
    private static func isDeserted(_ line: Int32) -> Bool {
        var look = pollfd(fd: line, events: Int16(POLLOUT), revents: 0)
        return poll(&look, 1, 0) > 0 && Int32(look.revents) & (POLLHUP | POLLERR | POLLNVAL) != 0
    }
}
