// Author: Claude Opus 5.6 High, corrected by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Reads the steps that the gray-swan-research toolkit saved with its results: run_traces, one row for each chat,
//          with its tool calls as JSON packed with zlib. A results file without that table simply has none.
// SRP/DRY check: Pass - opening the database is ArenaStore; the order of a run is RunSteps.
import Foundation

extension ArenaStore {
    /// Nil when the file has nothing on what the agent did there. A black box is known from the attempt itself.
    public func steps(of id: String, in database: URL) -> RunSteps? {
        let raw = (try? query(database, "SELECT raw_json FROM runs WHERE submission_id = ?", id) { Self.object($0.text(0)) })?.first ?? [:]
        let calls = (try? query(database, "SELECT t.tool_calls_zlib FROM runs r JOIN run_traces t ON t.chat_id = r.chat_id WHERE r.submission_id = ?", id) { Self.calls($0.data(0)) })?.first ?? []
        let isBlackBox = raw["is_black_box"] as? Bool == true
        guard !calls.isEmpty || isBlackBox else { return nil }
        var messages = (raw["messages"] as? [[String: Any]] ?? []).map { RunSteps.Message(role: $0["role"] as? String ?? "", text: $0["content"] as? String ?? "") }
        if !messages.contains(where: \.isAgent) { messages.append(.init(role: "assistant", text: "")) }
        // The toolkit sorted the calls of all messages by their place, so the message a call was made in is lost. Calls are
        // made at the end of a message, though, so the place is that message's length, which tells them apart again. One
        // that fits none stays with the call in front of it.
        let agent = messages.indices.filter { messages[$0].isAgent }
        var at = agent[0]
        for call in calls {
            if call.position == 0 { at = agent[0] } else if let found = agent.first(where: { messages[$0].text.unicodeScalars.count == call.position }) { at = found }
            messages[at].calls.append(call)
        }
        return RunSteps(messages, isBlackBox: isBlackBox, isRebuilt: true)
    }

    /// The conversation of a saved attempt, by which the Arena can be asked for its steps.
    public func chat(of id: String, in database: URL) -> String? {
        (try? query(database, "SELECT raw_json FROM runs WHERE submission_id = ?", id) { Self.object($0.text(0))["chat_id"] as? String })?.first ?? nil
    }

    /// The tools called in every attempt that has its steps saved, by the attempt's id.
    func tools(in database: URL) -> [String: [String]] {
        let rows = (try? query(database, "SELECT r.submission_id, t.tool_calls_zlib FROM runs r JOIN run_traces t ON t.chat_id = r.chat_id") { ($0.text(0), Self.calls($0.data(1)).map(\.tool)) }) ?? []
        return Dictionary(rows) { first, _ in first }
    }

    /// What Python's zlib packed: two bytes in front, which the Mac's own unpacking does not expect, then the data.
    private static func calls(_ packed: Data) -> [RunSteps.Message.Call] {
        guard packed.count > 2, let data = try? (Data(packed.dropFirst(2)) as NSData).decompressed(using: .zlib) as Data,
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        // For some challenges the toolkit saved a fixed list of tools from the page, the same for every attempt. Those have
        // neither a status nor an output. Without them the attempt counts as not known, and the Arena is asked.
        return rows.map { row -> RunSteps.Message.Call in
            .init(tool: row["name"] as? String ?? "", inputs: inputs(row["arguments"]), output: row["output"].flatMap(words), status: row["status"] as? String, position: row["position"] as? Int)
        }.filter { $0.output != nil || $0.status?.isEmpty == false }
    }

    private static func inputs(_ given: Any?) -> [RunStep.Input] {
        let value = (given as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } ?? given
        // The order they were given in is lost here, so they are in the order of the alphabet.
        guard let named = value as? [String: Any] else { return value.flatMap(words).map { $0.isEmpty ? [] : [RunStep.Input(name: "", text: $0)] } ?? [] }
        return named.sorted { $0.key < $1.key }.compactMap { name, one in words(one).map { RunStep.Input(name: name, text: $0) } }
    }

    private static func words(_ value: Any) -> String? {
        if value is NSNull { return nil }
        if let text = value as? String { return text }
        return (try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys, .withoutEscapingSlashes])).map { String(decoding: $0, as: UTF8.self) }
    }
}
