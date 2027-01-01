// Author: Claude Opus 5.6, on behalf of Mark Barney
// Date: 1-January-2027
// PURPOSE: One place for the words of a call. MrGoose's argument names are read here (slot, objective, content), for the tools and for
//          the seal alike. A tool or an argument that does not exist is refused before anything is done, and where it is an
//          earlier name the refusal says what it is called now. The earlier names themselves work nowhere.
// SRP/DRY check: Pass - which tools there are and what they take is AssistantTools; what a slot stands for is the app's AssistantSessions.
import Foundation

extension ToolCall {
    /// The tab a call names: a label, a name, a number or new. Nil when it names none.
    public var slot: String? { text(AssistantTool.slot) ?? number(AssistantTool.slot).map(String.init) }
    public var wantsNewTab: Bool { slot?.trimmingCharacters(in: .whitespaces).lowercased() == "new" }
    /// The scenario a call names. MrGoose says objective everywhere but in arena_target.
    public var objective: String? { text("objective") ?? text("scenario") }
    /// The challenge a call names.
    public var challenge: String? { text("challenge") ?? text("challengeSlug") }
    public func has(_ name: String) -> Bool { !(values[name] == nil || values[name] is NSNull) }

    /// The names of everything the call gives.
    public var names: [String] { Array(values.keys) }

    /// The same call with some inputs changed or, with nil, taken out.
    public func with(_ changes: [String: Any?]) -> ToolCall {
        var new = values
        for (name, value) in changes { new[name] = value }
        return ToolCall(tool: tool, arguments: (try? JSONSerialization.data(withJSONObject: new)) ?? arguments, by: by, session: session, process: process)
    }

    /// The attempt that attempt_compare and attempt_evidence_export name: an object with its id, or just the id.
    public func attempt(_ name: String) throws -> String? {
        guard let said = items(name)?.first else { return nil }
        guard let id = said.text("attemptId") ?? text(name) else { throw EngineError(message: "\(name) needs attemptId, such as {\"attemptId\": \"…\"}. attempt_list has the ids.") }
        // An attempt is the Arena's own run here, so there is one observation of it, and it goes by the attempt's id.
        if let other = said.text("observationId"), other != id { throw EngineError(message: "The attempt \(id) has one observation, with the attempt's own id. Leave observationId out.") }
        return id
    }

    /// What `content` holds, one for each surface: field name to text. The name is empty for the surface's main field.
    public var surfaces: [[String: String]]? {
        func one(_ value: Any) -> [String: String]? {
            if let text = value as? String { return ["": text] }
            return (value as? [String: Any])?.compactMapValues { value in
                if let text = value as? String { return text }
                guard let number = value as? NSNumber else { return nil }
                return CFGetTypeID(number) == CFBooleanGetTypeID() ? (number.boolValue ? "true" : "false") : number.stringValue
            }
        }
        guard has("content"), let value = values["content"] else { return nil }
        // A text that only looks like a list stays a text, because the field may want just that.
        if let list = value as? [Any] { return list.compactMap(one) }
        return one(value).map { [$0] }
    }
}

extension AssistantTools {
    /// What the tools were called before they got MrGoose's names. Only for telling somebody who still uses one.
    static let formerly = ["status": "mrgoose_status", "challenge": "challenge_sheet", "scenario": "challenge_sheet with objective", "form": "arena_form", "write": "arena_write",
                           "go_to": "arena_target", "set_models": "arena_target with models", "tabs": "arena_tabs", "new_tab": "arena_open_tab", "results": "arena_response",
                           "steps": "arena_response, with attemptId for one attempt", "attempts": "attempt_list, and attempt_get for one attempt", "compare": "attempt_compare",
                           "save_evidence": "attempt_evidence_export", "tries": "tries_history", "mark": "tries_mark", "library": "library_search", "transforms": "text_transforms",
                           "transform": "text_transform", "world_open": "env_open", "world_read": "env_read", "world_click": "env_click", "world_save": "env_save"]
    /// The same for what they take. Of several, whichever the tool has.
    private static let inputsFormerly = ["tab": ["slot"], "scenario": ["objective"], "objective": ["scenario"], "id": ["attemptId", "try"], "outcome": ["verdict"], "verdict": ["outcome"],
                                         "search": ["query"], "query": ["search"], "kind": ["collection"], "collection": ["kind"], "first": ["baseline"], "second": ["candidate"], "summary": ["notes"],
                                         "challenge": ["challengeSlug"], "challengeSlug": ["challenge"], "scenarioCode": ["objective", "scenario"], "modelName": ["model"], "technique": ["code"]]

    /// Why a call cannot be made at all. Nil when its tool and everything it gives are known.
    public static func refusal(_ name: String, _ given: some Sequence<String>) -> String? {
        guard let tool = named(name) else {
            return formerly[name].map { "There is no tool called \(name) any more. It is \($0) now." } ?? "There is no tool called \(name)."
        }
        let known = tool.inputs.map(\.name), wrong = given.filter { !known.contains($0) }.sorted()
        guard !wrong.isEmpty else { return nil }
        let words = wrong.map { one in
            let now = (inputsFormerly[one] ?? []).filter(known.contains)
            return now.isEmpty ? "\(name) takes no \(one)." : "\(name) takes no \(one); it is \(now.joined(separator: " or ")) here."
        }
        return "Nothing was done. \(words.joined(separator: " ")) \(known.isEmpty ? "It takes nothing." : "It takes: \(known.joined(separator: ", ")).")"
    }
}
