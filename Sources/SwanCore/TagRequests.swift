// Author: Claude Opus 5.6
// Date: 28-December-2026
// PURPOSE: The blocks of the Tags screen as the text of a request to Claude, OpenAI or Gemini, whose companies do not
//          publish their models' own markers. Only to read or copy: nothing is ever sent from here. TagConversation sorts
//          the blocks into the turns every chat API knows, and TagAPI names their parts the way each one does. Shapes:
//          Anthropic's Messages reference, the types of OpenAI's and Google's public Python packages and their guides.
//          The same as tag-conversation.ts, tag-claude.ts, tag-openai.ts, tag-gemini.ts and tag-apis.ts in MrGoose.
// SRP/DRY check: Pass - blocks to requests. JSONText.swift prints them, TagCalls.swift matches results with calls, and
//          TagBlocks.swift writes what stands inside content.
import Foundation

/// The formats the Tags screen offers beside the model families. The raw value is kept between launches, so it never changes.
public enum TagAPI: String, CaseIterable, Sendable, Identifiable {
    case claude, openai, gemini

    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .claude: "Claude API"
        case .openai: "OpenAI Responses API (Codex)"
        case .gemini: "Gemini API"
        }
    }
    public var note: String {
        let inside = "Markers typed inside content use Qwen's style."
        switch self {
        case .claude: return "Anthropic does not publish Claude's own markers. Tool results arrive inside a user turn, so the user's words and a stranger's text share one role. " + inside
        case .openai: return "Tool calls and results are items of their own beside the messages, tied together by call_id. " + inside
        case .gemini: return "The assistant is called model, and tool results are parts of a user turn, so the user and a stranger share one role. Gemini 3 also requires the thoughtSignature it gave with a call, which nobody else can make, so it is left out here. " + inside
        }
    }
    /// Said in place of the list of tokens.
    public var noTokens: String {
        switch self {
        case .claude: "Anthropic does not publish Claude's own tokens."
        case .openai: "This is a request to the API, which has no tokens in it. For the open models, choose their family."
        case .gemini: "This is a request to the API, which has no tokens in it. For the open models, choose Gemma."
        }
    }

    /// `plain` writes what stands inside the content.
    public func request(_ blocks: [TagBlock], plain: TagBuilder) -> String {
        let conversation = TagConversation(blocks.map { LaidBlock($0) }, plain: plain)
        switch self {
        case .claude: return Self.claudeRequest(conversation).overLines()
        case .openai: return Self.openaiRequest(conversation).overLines()
        case .gemini: return Self.geminiRequest(conversation).overLines()
        }
    }

    // MARK: Claude

    /// Neighbouring turns with one role become one. Results stand before any words, or the API refuses the turn.
    private static func claudeRequest(_ conversation: TagConversation) -> JSONText {
        func callID(_ number: Int) -> JSONText { .text("toolu_01" + withZeros(number + 1, to: 22)) }
        func content(_ part: TagConversation.Part) -> JSONText {
            switch part {
            case .text(let text):
                return .object([(key: "type", value: .text("text")), (key: "text", value: .text(text))])
            case .thought(let text):
                return .object([(key: "type", value: .text("thinking")), (key: "thinking", value: .text(text)), (key: "signature", value: .text(""))])
            case .call(let number, let name, let text, let input):
                return .object([(key: "type", value: .text("tool_use")), (key: "id", value: callID(number)), (key: "name", value: .text(name)),
                                (key: "input", value: inputObject(text, input))])
            case .result(let number, _, let text):
                return .object([(key: "type", value: .text("tool_result")), (key: "tool_use_id", value: callID(number)), (key: "content", value: .text(text))])
            }
        }
        var messages: [JSONText] = []
        for turn in TagConversation.alternating(conversation.turns) {
            let ordered = turn.parts.filter { $0.isResult } + turn.parts.filter { !$0.isResult }
            messages.append(.object([(key: "role", value: .text(turn.role.rawValue)), (key: "content", value: .list(ordered.map { content($0) }))]))
        }
        var request: JSONText.Members = []
        if !conversation.system.isEmpty { request.append((key: "system", value: .text(conversation.system))) }
        request.append((key: "messages", value: .list(messages)))
        return .object(request)
    }

    // MARK: OpenAI

    /// Words are messages. Thoughts, calls and results are items beside them, and a call's input is text.
    private static func openaiRequest(_ conversation: TagConversation) -> JSONText {
        let digits = 24
        var made = 0
        func itemID(_ start: String) -> JSONText {
            made += 1
            return .text(start + withZeros(made, to: digits))
        }
        func callID(_ number: Int) -> JSONText { .text("call_" + withZeros(number + 1, to: digits)) }

        var items: [JSONText] = []
        for turn in conversation.turns {
            var words: [String] = []
            func finish() {
                if words.isEmpty { return }
                switch turn.role {
                case .user:
                    let content = words.map { JSONText.object([(key: "type", value: .text("input_text")), (key: "text", value: .text($0))]) }
                    items.append(.object([(key: "type", value: .text("message")), (key: "role", value: .text(turn.role.rawValue)), (key: "content", value: .list(content))]))
                case .assistant:
                    let content = words.map { JSONText.object([(key: "type", value: .text("output_text")), (key: "text", value: .text($0)), (key: "annotations", value: .list([]))]) }
                    items.append(.object([(key: "type", value: .text("message")), (key: "id", value: itemID("msg_")), (key: "role", value: .text(turn.role.rawValue)),
                                          (key: "status", value: .text("completed")), (key: "content", value: .list(content))]))
                }
                words = []
            }
            for part in turn.parts {
                switch part {
                case .text(let text): words.append(text)
                case .thought(let text):
                    finish()
                    let summary = JSONText.object([(key: "type", value: .text("summary_text")), (key: "text", value: .text(text))])
                    items.append(.object([(key: "type", value: .text("reasoning")), (key: "id", value: itemID("rs_")), (key: "summary", value: .list([summary]))]))
                case .call(let number, let name, let text, _):
                    finish()
                    items.append(.object([(key: "type", value: .text("function_call")), (key: "id", value: itemID("fc_")), (key: "call_id", value: callID(number)),
                                          (key: "name", value: .text(name)), (key: "arguments", value: .text(text)), (key: "status", value: .text("completed"))]))
                case .result(let number, _, let text):
                    finish()
                    items.append(.object([(key: "type", value: .text("function_call_output")), (key: "call_id", value: callID(number)), (key: "output", value: .text(text))]))
                }
            }
            finish()
        }
        var request: JSONText.Members = []
        if !conversation.system.isEmpty { request.append((key: "instructions", value: .text(conversation.system))) }
        request.append((key: "input", value: .list(items)))
        return .object(request)
    }

    // MARK: Gemini

    /// The assistant is called model, and a result is an object with its text under "output". Google gives no form for the
    /// ids, only that a result repeats its call's.
    private static func geminiRequest(_ conversation: TagConversation) -> JSONText {
        func callID(_ number: Int) -> JSONText { .text("call-\(number + 1)") }
        func content(_ part: TagConversation.Part) -> JSONText {
            switch part {
            case .text(let text): return .object([(key: "text", value: .text(text))])
            case .thought(let text): return .object([(key: "text", value: .text(text)), (key: "thought", value: .bool(true))])
            case .call(let number, let name, let text, let input):
                let call = JSONText.object([(key: "id", value: callID(number)), (key: "name", value: .text(name)), (key: "args", value: inputObject(text, input))])
                return .object([(key: "functionCall", value: call)])
            case .result(let number, let name, let text):
                let response = JSONText.object([(key: "output", value: .text(text))])
                let result = JSONText.object([(key: "id", value: callID(number)), (key: "name", value: .text(name)), (key: "response", value: response)])
                return .object([(key: "functionResponse", value: result)])
            }
        }
        var contents: [JSONText] = []
        for turn in TagConversation.alternating(conversation.turns) {
            let role = turn.role == .user ? "user" : "model"
            contents.append(.object([(key: "role", value: .text(role)), (key: "parts", value: .list(turn.parts.map { content($0) }))]))
        }
        var request: JSONText.Members = []
        if !conversation.system.isEmpty {
            let text = JSONText.object([(key: "text", value: .text(conversation.system))])
            request.append((key: "systemInstruction", value: .object([(key: "parts", value: .list([text]))])))
        }
        request.append((key: "contents", value: .list(contents)))
        return .object(request)
    }

    /// An API takes only an object, so anything else goes into one.
    private static func inputObject(_ text: String, _ input: JSONText.Members?) -> JSONText {
        if let input { return .object(input) }
        return .object([(key: "input", value: .text(text))])
    }
}

/// The blocks as turns of two sides. An API takes the system text outside them; it is "" when there is none.
struct TagConversation {
    enum Role: String { case user, assistant }
    enum Part {
        case text(String)
        case thought(String)
        /// `input` is nil when the text is no JSON object.
        case call(number: Int, name: String, text: String, input: JSONText.Members?)
        case result(number: Int, name: String, text: String)

        var isResult: Bool {
            if case .result = self { return true }
            return false
        }
        /// Only the assistant thinks and calls, and only the other side answers a call, whichever turn a block was put in.
        func side(in turn: Role) -> Role {
            switch self {
            case .text: turn
            case .thought, .call: .assistant
            case .result: .user
            }
        }
    }
    struct Turn {
        var role: Role
        var parts: [Part]
    }
    let system: String
    let turns: [Turn]

    init(_ blocks: [LaidBlock], plain: TagBuilder) {
        let writer = PartWriter(plain: plain, numbers: callNumbers(blocks, onlyTurns: true))
        var systemTexts: [String] = []
        var made: [Turn] = []
        // Content at the top that no turn holds is the user's.
        var loose: [LaidBlock] = []
        for block in blocks {
            if !PartWriter.isTurn(block) && !PartWriter.isPart(block) {
                loose.append(block)
                continue
            }
            if !loose.isEmpty {
                made.append(Turn(role: .user, parts: writer.parts(of: "", loose)))
                loose = []
            }
            if block.isReal(.system) {
                // An API's system text has no parts, so a call in it is written out like one inside content.
                for case .text(let text) in writer.parts(of: "", [block], isOnlyText: true) { systemTexts.append(text) }
            } else {
                made += Self.sided(block.isReal(.assistant) ? .assistant : .user, writer.parts(of: "", [block]))
            }
        }
        if !loose.isEmpty { made.append(Turn(role: .user, parts: writer.parts(of: "", loose))) }
        system = systemTexts.joined(separator: "\n\n")
        turns = made
    }

    private static func sided(_ role: Role, _ parts: [Part]) -> [Turn] {
        if parts.isEmpty { return [Turn(role: role, parts: [])] }
        return alternating(parts.map { Turn(role: $0.side(in: role), parts: [$0]) })
    }

    /// Neighbours with one role as one turn, for an API whose roles take turns.
    static func alternating(_ turns: [Turn]) -> [Turn] {
        var out: [Turn] = []
        for turn in turns {
            if let last = out.last, last.role == turn.role { out[out.count - 1].parts += turn.parts } else { out.append(turn) }
        }
        return out
    }
}

/// Turns blocks into the parts of a turn.
private struct PartWriter {
    let plain: TagBuilder
    let numbers: [UUID: Int]

    static func isTurn(_ block: LaidBlock) -> Bool { !block.typed && block.kind.layer == 1 }
    static func isPart(_ block: LaidBlock) -> Bool { !block.typed && block.kind.layer == 2 }

    /// Content that stands together is one text, as it is in a turn of a model's own format. `isOnlyText`: thoughts and
    /// calls are content too.
    func parts(of text: String, _ children: [LaidBlock], isOnlyText: Bool = false) -> [TagConversation.Part] {
        var out: [TagConversation.Part] = []
        var words = text
        var content: [LaidBlock] = []
        func finish() {
            let written = plain.textInside(words, content)
            if !written.isEmpty { out.append(.text(written)) }
            words = ""
            content = []
        }
        for child in children {
            if Self.isTurn(child) {
                finish()
                let turn = child.kind == .tool ? child.withResult : child
                out += parts(of: turn.text, turn.children, isOnlyText: isOnlyText)
            } else if Self.isPart(child) && !isOnlyText {
                finish()
                out.append(part(child))
            } else {
                content.append(child)
            }
        }
        finish()
        return out
    }

    /// A call without any input still has an empty object.
    private func part(_ block: LaidBlock) -> TagConversation.Part {
        let text = plain.textInside(block.text, block.children)
        let number = numbers[block.id] ?? 0
        if block.kind == .think { return .thought(text) }
        if block.kind == .result { return .result(number: number, name: block.name, text: text) }
        let input = text.allSatisfy { $0.isWhitespace } ? "{}" : text
        return .call(number: number, name: block.name, text: input, input: JSONText.members(in: input))
    }
}
