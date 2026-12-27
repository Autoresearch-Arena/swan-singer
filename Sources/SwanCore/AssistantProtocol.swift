// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 26-December-2026, changed 27-December-2026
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
    public init(tool: String, arguments: Data, by: String? = nil) { (self.tool, self.arguments, self.by) = (tool, arguments, by) }

    private var values: [String: Any] { (try? JSONSerialization.jsonObject(with: arguments)) as? [String: Any] ?? [:] }
    /// Nil when it is missing or blank, because models send "" for something they mean to leave out.
    public func text(_ name: String) -> String? {
        guard let text = values[name] as? String, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return text
    }
    public func flag(_ name: String) -> Bool { values[name] as? Bool ?? false }
    public func number(_ name: String) -> Int? { (values[name] as? NSNumber)?.intValue ?? text(name).flatMap { Int($0) } }
    /// Several texts. One text alone counts as a list of one, and a list written as a text is read too, because models do both. A
    /// text that only begins like a list stays as it is.
    public func list(_ name: String) -> [String]? {
        if let list = values[name] as? [String] { return list }
        guard let text = text(name) else { return nil }
        guard text.first(where: { !$0.isWhitespace }) == "[", let list = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String] else { return [text] }
        return list
    }
    /// The text exactly as it came, blank or not.
    public func exact(_ name: String) -> String? { values[name] as? String }
    /// Names with a text each. Numbers and true or false become text, as tick boxes and number boxes take those.
    public func texts(_ name: String) -> [String: String]? {
        (values[name] as? [String: Any])?.compactMapValues { value in
            if let text = value as? String { return text }
            guard let number = value as? NSNumber else { return nil }
            return CFGetTypeID(number) == CFBooleanGetTypeID() ? (number.boolValue ? "true" : "false") : number.stringValue
        }
    }
    /// How much, from 0 to 1, also when it was said in percent or as a text. Nil when it is missing.
    public func share(_ name: String) -> Double? { values[name].flatMap { $0 is NSNull ? nil : LibrarianQuestion.sureness($0) } }
    /// Several things, each with inputs of its own that are read the way a call's are. One alone counts as a list of one, and a
    /// list written as a text is read too, because models do both. What is no such thing at all comes out as one without inputs.
    public func items(_ name: String) -> [ToolCall]? {
        var value = values[name]
        if let text = value as? String { value = try? JSONSerialization.jsonObject(with: Data(text.utf8)) }
        return (value as? [Any] ?? (value as? [String: Any]).map { [$0] })?.map { one in
            ToolCall(tool: tool, arguments: (one as? [String: Any]).flatMap { try? JSONSerialization.data(withJSONObject: $0) } ?? Data("{}".utf8), by: by)
        }
    }
    /// A chain of transforms: each a name, or a name with its setting.
    public var steps: [ChainStep] {
        (values["steps"] as? [Any] ?? []).compactMap { step in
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
            return result(["protocolVersion": withGreeting.contains(wanted) ? wanted : withGreeting[0], "capabilities": ["tools": [:] as [String: Any]],
                           "serverInfo": server, "instructions": AssistantTools.instructions])
        case "server/discover":
            return result(lasting.merging(["supportedVersions": known, "capabilities": ["tools": [:] as [String: Any]],
                                           "_meta": ["io.modelcontextprotocol/serverInfo": server], "instructions": AssistantTools.instructions]) { $1 })
        case "ping": return result([:])
        case "tools/list": return result(lasting.merging(["tools": AssistantTools.all.map(\.listed)]) { $1 })
        case "tools/call":
            guard let name = params["name"] as? String, AssistantTools.all.contains(where: { $0.name == name }) else {
                return problem(-32602, "There is no tool called \(params["name"] as? String ?? "that").")
            }
            let arguments = params["arguments"] as? [String: Any] ?? [:]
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
/// the app anew at each call, so the app can be closed and opened again in the middle of a session.
public enum AssistantHelper {
    public static func run(version: String, socket: URL = AssistantSocket.file) {
        let calls = DispatchGroup(), writing = NSLock()
        @Sendable func reply(_ line: String, _ asker: String?) {
            func ask(_ call: ToolCall) -> ToolAnswer {
                var call = call
                call.by = asker
                return AssistantSocket.ask(call, at: socket)
            }
            guard let answer = AssistantProtocol.answer(line, version: version, call: ask) else { return }
            writing.withLock { FileHandle.standardOutput.write(Data((answer + "\n").utf8)) }
        }
        // Older versions say who they are only once, in the greeting.
        var asker: String?
        while let line = readLine() {
            if line.isEmpty { continue }
            asker = AssistantProtocol.asker(in: line) ?? asker
            let by = asker
            // A tool can take a while, and the assistant may ask something else meanwhile.
            if line.contains("tools/call") { DispatchQueue.global().async(group: calls) { reply(line, by) } } else { reply(line, by) }
        }
        // No more questions will come. An answer still on its way is waited for, unless nobody is left to read it.
        while calls.wait(timeout: .now() + 0.5) == .timedOut { if isDeserted(1) { return } }
    }

    /// Whether the other end of a pipe or socket has been closed.
    private static func isDeserted(_ line: Int32) -> Bool {
        var look = pollfd(fd: line, events: Int16(POLLOUT), revents: 0)
        return poll(&look, 1, 0) > 0 && Int32(look.revents) & (POLLHUP | POLLERR | POLLNVAL) != 0
    }
}
