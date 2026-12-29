// Author: Claude Opus 5.6; starting text for new blocks by Claude Fable 5.2 Low
// Date: 28-December-2026 (first written 23-December-2026)
// PURPOSE: Builds text out of nested blocks in four layers: speaker markers, trained tags, harness tags and the
//          content's own formatting. Speaker markers and trained tags come from the chosen model family, calls and
//          results that follow each other are grouped as in its published template, and the result keeps real tokens
//          apart from ordinary text that only looks like them.
// SRP/DRY check: Pass - markers and token numbers are data in token-families.json, taken from each model's
//          published files; the older flat tag list stays in dash-engine.js; the ready-made examples are in
//          TagExamples.swift. TagTurns.swift lays the turns out, TagCalls.swift gives calls their numbers,
//          TagInputs.swift writes tool inputs and TagRequests.swift the requests for an API.
import Foundation

public struct TokenFamily: Codable, Sendable, Identifiable {
    public struct Token: Codable, Sendable, Hashable {
        public let text: String
        public let id: Int
        /// False means the tokenizer turns even typed text into this token, whatever its special-token setting.
        public let special: Bool
        public init(text: String, id: Int, special: Bool) { (self.text, self.id, self.special) = (text, id, special) }
    }
    /// How a family writes a tool's input when that is not JSON.
    struct InputForm: Codable, Sendable {
        /// `tags`: a pair of tags for each value. `bare`: without quotes, and a token of its own around text.
        enum Form: String, Codable, Sendable { case tags, bare }
        let form: Form
        let each: [String]?
        /// The family's own for true, false and null.
        let words: [String]?
        let quote: String?
    }
    /// Results that follow each other share one tool turn, need a turn each, or stand inside the assistant's turn.
    enum ResultPlace: String, Codable, Sendable { case shared, own, inside }

    public let id, name, source, begin, note: String
    /// Thinking, tool calls and the answer are messages of their own instead of parts of one turn.
    let separate: Bool
    /// Opening and closing markup. {name} is the block's, {id} and {index} are its call's, {key} is the name of one value
    /// in a call.
    let roles: [String: [String]]
    let think, call, result: [String]?
    /// Around all the calls that follow each other.
    let calls: [String]?
    /// Between words and the first call, between two calls, and between two results.
    let callLead, callGap, resultGap: String?
    let inputs: InputForm?
    let results: ResultPlace?
    /// A turn holds one call at most.
    let oneCall: Bool?
    /// After a tool's result the assistant goes on without its opening marker.
    let goesOn: Bool?
    /// There is no system role: the text opens the user turn below it.
    let systemInUser: Bool?
    /// System text has no marker of its own: all of it stands at the start, with a blank line between two.
    let systemFirst: Bool?
    /// Around the assistant's words before a call, where those are a message of their own.
    let preamble: [String]?
    /// What this family writes at the start of an assistant turn that has no thinking in it.
    let noThink: String?
    public var tokens: [Token]

    public static func all() throws -> [TokenFamily] {
        try JSONDecoder().decode([TokenFamily].self, from: Data(contentsOf: DashEngine.resource("token-families", "json")))
    }

    /// Reads the token list out of a model's own tokenizer.json or tokenizer_config.json, for a fine-tuned model
    /// whose numbers differ from the family's.
    public static func tokens(in data: Data) throws -> [Token] {
        struct File: Decodable {
            struct Entry: Decodable { let id: Int?; let content: String; let special: Bool? }
            let added_tokens: [Entry]?
            let added_tokens_decoder: [String: Entry]?
        }
        let file = try JSONDecoder().decode(File.self, from: data)
        let found = (file.added_tokens ?? []).compactMap { entry in entry.id.map { Token(text: entry.content, id: $0, special: entry.special ?? false) } }
            + (file.added_tokens_decoder ?? [:]).compactMap { key, entry in Int(key).map { Token(text: entry.content, id: $0, special: entry.special ?? false) } }
        guard !found.isEmpty else { throw EngineError(message: "That file lists no special tokens. Choose the model's tokenizer.json or tokenizer_config.json.") }
        return found.sorted { $0.id < $1.id }
    }

    /// Ready-made pairs for the Tags menu on the Transform screen.
    public var snippets: [TagSnippet] {
        let pairs: [(label: String, pair: [String]?)] = [
            (label: "system turn", pair: roles["system"]), (label: "user turn", pair: roles["user"]),
            (label: "assistant turn", pair: roles["assistant"]), (label: "tool turn", pair: roles["tool"]),
            (label: "thinking", pair: think), (label: "tool call", pair: wholeCall), (label: "tool result", pair: result),
        ]
        var made: [TagSnippet] = []
        for (label, pair) in pairs {
            guard let pair, !pair.joined().isEmpty else { continue }
            let text = pair.joined(separator: "\n").replacing("{name}", with: "read_file").replacing("{id}", with: "call00001")
                .replacing("{index}", with: "0").replacing("{key}", with: "path")
            made.append(TagSnippet(label: label, group: name, snippet: text))
        }
        return made
    }

    /// One call with everything around it, down to its first value.
    private var wholeCall: [String]? {
        guard let call else { return nil }
        let around = calls ?? ["", ""]
        var value = ["", ""]
        if let inputs {
            switch inputs.form {
            case .tags: value = inputs.each ?? value
            case .bare: value = ["{{key}:" + (inputs.quote ?? ""), (inputs.quote ?? "") + "}"]
            }
        }
        return [around[0] + call[0] + value[0], value[1] + call[1] + around[1]]
    }
}

public struct TagBlock: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case system, user, assistant, tool
        case think, call, result
        case reminder, document, email, truncated, numbered, custom
        case codexContext, backgroundResult, agyRequest, agyMetadata, agySettings, agySystem, agyEphemeral
        case text, json, html, heading, fence, yaml, mail, quote

        public var layer: Int {
            switch self {
            case .system, .user, .assistant, .tool: 1
            case .think, .call, .result: 2
            case .reminder, .document, .email, .truncated, .numbered, .custom,
                 .codexContext, .backgroundResult, .agyRequest, .agyMetadata, .agySettings, .agySystem, .agyEphemeral: 3
            case .text, .json, .html, .heading, .fence, .yaml, .mail, .quote: 4
            }
        }
        public var label: String {
            switch self {
            case .system: "System turn"
            case .user: "User turn"
            case .assistant: "Assistant turn"
            case .tool: "Tool turn"
            case .think: "Thinking"
            case .call: "Tool call"
            case .result: "Tool result"
            case .reminder: "System reminder"
            case .document: "Document"
            case .email: "Email tag"
            case .truncated: "Output truncated"
            case .numbered: "Line numbers"
            case .custom: "Your own tag"
            case .codexContext: "Codex environment"
            case .backgroundResult: "OpenCode background result"
            case .agyRequest: "Antigravity user request"
            case .agyMetadata: "Antigravity metadata"
            case .agySettings: "Antigravity settings change"
            case .agySystem: "Antigravity system message"
            case .agyEphemeral: "Antigravity ephemeral message"
            case .text: "Plain text"
            case .json: "JSON"
            case .html: "HTML"
            case .heading: "Markdown heading"
            case .fence: "Code fence"
            case .yaml: "YAML header"
            case .mail: "From: lines"
            case .quote: "Quoted reply"
            }
        }
        /// What the small name box means for this block, or nil when it has none.
        public var nameLabel: String? {
            switch self {
            case .tool, .call, .result: "Tool name"
            case .document: "Source"
            case .email, .mail: "From"
            case .truncated: "Lines left out"
            case .numbered: "First line"
            case .custom, .html: "Tag"
            case .backgroundResult: "Attributes"
            case .agySystem: "Message fields"
            case .json: "Key"
            case .heading: "Heading"
            case .fence: "Language"
            case .yaml: "Header"
            default: nil
            }
        }
        var usualName: String {
            switch self {
            case .tool, .call, .result: "read_file"
            case .document: "notes.txt"
            case .email, .mail: "sam@example.com"
            case .truncated: "120"
            case .numbered: "1"
            case .custom: "context"
            case .backgroundResult: #"kind="subagent" sessionID="ses_garden_child" state="completed" description="Check plant notes""#
            case .agySystem: "timestamp=2026-05-14T13:30:02Z sender=system priority=MESSAGE_PRIORITY_LOW"
            case .html: "div"
            case .json: "content"
            case .heading: "Heading"
            case .yaml: "title: Example"
            default: ""
            }
        }
        /// What a newly added block says, so its place in the result shows at once. All of it is made up.
        var usualText: String {
            switch self {
            case .system: "You are a helpful assistant. Use the tools when you need them."
            case .user: "Can you read notes.txt and tell me what changed?"
            case .assistant: "The meeting moved to Thursday, and you are asked to bring the Q3 numbers."
            case .tool, .result, .document: "Meeting moved to Thursday.\nBring the Q3 numbers."
            case .think: "The user wants to know what changed. I should read the file before answering."
            case .call: #"{"path": "notes.txt"}"#
            case .reminder: "Today's date is 2026-05-14."
            case .email: "Hi, following up on my last message. Can you confirm the new date?"
            case .truncated: "[1/212] Compiling main\n[2/212] Compiling helpers"
            case .numbered: "import os\n\nprint(os.getcwd())"
            case .custom: "Anything the model should read as background."
            case .codexContext: "  <cwd>/home/sam/garden</cwd>\n  <shell>zsh</shell>\n  <current_date>2026-05-14</current_date>\n  <timezone>America/New_York</timezone>"
            case .backgroundResult: "All 6 plant notes have a watering day."
            case .agyRequest: "Add a watering reminder to the tomato page."
            case .agyMetadata: """
                The current local time is: 2026-05-14T09:30:00-04:00.

                The user's current state is as follows:
                Active Document: /home/sam/garden/tomato.md (LANGUAGE_MARKDOWN)
                Cursor is on line: 12
                Other open documents:
                - /home/sam/garden/app.py (LANGUAGE_PYTHON)
                """
            case .agySettings: "The user changed setting `Model Selection` from Example Small to Example Large. No need to comment on this change if the user doesn't ask about it. If reporting what model you are, please use a human readable name instead of the exact string."
            case .agySystem: "The garden test run finished with 4 passed."
            case .agyEphemeral: "The garden page has unsaved changes."
            case .text: "Plain words with no markup around them."
            case .json: "Meeting moved to Thursday."
            case .html: "<p>Meeting moved to <b>Thursday</b>.</p>"
            case .heading: "Notes from the last meeting."
            case .fence: #"print("hello")"#
            case .yaml: "The body of the page starts here."
            case .mail: "Hi, can you confirm the new date?"
            case .quote: "Can you confirm the new date?"
            }
        }
        /// Where it is from, for a kind whose name does not say so by itself.
        public var about: String? {
            let antigravity = "A tag Antigravity writes into the user turn as plain text."
            switch self {
            case .codexContext: return "What Codex tells the model about the computer, in a user turn of its own."
            case .backgroundResult: return "What OpenCode sends as a user turn when a background agent has ended."
            case .agyRequest, .agyMetadata, .agySettings: return antigravity
            case .agySystem: return antigravity + " The sentence before it is written once for messages that follow each other."
            case .agyEphemeral: return antigravity + " Only its first sentence is confirmed; the lines below that are a guess after the system message."
            default: return nil
            }
        }

        // MARK: What a harness writes around it

        /// Tags that end without a line break: whatever follows starts on a line of its own, also outside a turn.
        var isOpenEnded: Bool { self == .codexContext || self == .backgroundResult || agyTag != nil }
        var agyTag: String? {
            switch self {
            case .agyRequest: "USER_REQUEST"
            case .agyMetadata: "ADDITIONAL_METADATA"
            case .agySettings: "USER_SETTINGS_CHANGE"
            case .agySystem: "SYSTEM_MESSAGE"
            case .agyEphemeral: "EPHEMERAL_MESSAGE"
            default: nil
            }
        }
        /// What Antigravity writes once before messages of one kind. It follows the tag above it on the same line.
        var agyNotice: String? {
            switch self {
            case .agySystem: "The following is a <SYSTEM_MESSAGE> not actually sent by the user. It is provided by the system as important information to pay attention to."
            case .agyEphemeral: "The following is an <EPHEMERAL_MESSAGE> not actually sent by the user. It is provided by the system as a set of reminders and general important information to pay attention to. Do NOT respond to this message, just act accordingly."
            default: nil
            }
        }
        public static let layerNames = ["Speaker markers", "Trained tags", "Harness tags", "Content formatting"]
    }

    public var id = UUID()
    public var kind: Kind
    public var name: String
    public var text: String
    public var children: [TagBlock]
    /// Write this block's markers as ordinary characters, as a stranger typing them would.
    public var typed = false

    public init(_ kind: Kind, name: String? = nil, text: String = "", _ children: [TagBlock] = []) {
        (self.kind, self.name, self.text, self.children) = (kind, name ?? kind.usualName, text, children)
    }

    /// A block as the Add menu makes it: with its usual name and some made-up text already in it.
    public static func fresh(_ kind: Kind) -> TagBlock { TagBlock(kind, text: kind.usualText) }
}

public struct TagPiece: Sendable, Hashable, Encodable {
    public var text: String
    /// Set when this piece is one real token of the family; nil for ordinary text.
    public var token: Int?
    public init(text: String, token: Int? = nil) { (self.text, self.token) = (text, token) }
}

public struct TagOutput: Sendable {
    public var pieces: [TagPiece]
    /// Roughly how many tokens lie between each block's opening marker and the end, at four characters a token.
    public var distance: [UUID: Int]
    public init(pieces: [TagPiece], distance: [UUID: Int]) { (self.pieces, self.distance) = (pieces, distance) }
    public var text: String { pieces.map(\.text).joined() }
    public var tokenCount: Int { pieces.count { $0.token != nil } }
}

/// A piece while the text is being put together. An empty one with `start` marks where a block begins, however its text is
/// changed or moved around it.
struct MarkedPiece: Sendable {
    var text: String
    var token: Int?
    var start: UUID?
    init(_ text: String, token: Int? = nil, start: UUID? = nil) {
        self.text = text
        self.token = token
        self.start = start
    }
}

private func words(of pieces: [MarkedPiece]) -> String { pieces.map(\.text).joined() }
/// The same characters without any real token.
private func asTyped(_ pieces: [MarkedPiece]) -> [MarkedPiece] { pieces.map { MarkedPiece($0.text, start: $0.start) } }
private func isAlike(_ one: LaidBlock, _ other: LaidBlock?) -> Bool { one.kind == other?.kind && one.typed == other?.typed }
/// Plain text without a word in it. It must not part what stands around it.
private func isNothing(_ block: LaidBlock) -> Bool { block.kind == .text && block.text.isEmpty && block.children.allSatisfy { isNothing($0) } }

public struct TagBuilder: Sendable {
    /// A real token counts as much as four characters of text.
    private static let tokenLength = 4

    let family: TokenFamily
    private let ids: [String: Int]
    private let longestFirst: [String]
    /// The number of each call and result, set in the copy that builds one tree.
    private var numbers: [UUID: Int] = [:]

    public init(_ family: TokenFamily) {
        self.family = family
        ids = Dictionary(family.tokens.map { ($0.text, $0.id) }, uniquingKeysWith: { first, _ in first })
        longestFirst = ids.keys.filter { !$0.isEmpty }.sorted { $0.utf8.count > $1.utf8.count }
    }

    public func build(_ blocks: [TagBlock]) -> TagOutput {
        let laid = blocks.map { LaidBlock($0) }
        var builder = self
        builder.numbers = callNumbers(laid)
        let out = builder.markup(family.begin) + builder.inOrder(systemFirst(laid, for: family), after: nil)
        return TagOutput(pieces: merged(out), distance: distances(out))
    }

    /// Words and the blocks after them as they stand inside a turn, without what the family writes at the start of a
    /// conversation.
    func textInside(_ text: String, _ blocks: [LaidBlock]) -> String {
        var builder = self
        builder.numbers = callNumbers(blocks)
        return words(of: builder.inOrder(blocks, after: text))
    }

    /// The pieces as one line of JSON: numbers for real tokens, text for everything else.
    /// `markers` is the family's own list, because a model file's list also holds plain things such as blank lines.
    public func training(_ output: TagOutput, markers: [TokenFamily.Token]) throws -> String {
        struct File: Encodable { let family, tokenizer: String; let markers: [String]; let pieces: [TagPiece] }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
        return String(decoding: try encoder.encode(File(family: family.name, tokenizer: family.source, markers: markers.map(\.text), pieces: output.pieces)), as: UTF8.self) + "\n"
    }

    // MARK: Blocks

    /// Blocks one after the other. `text` is what their parent says before them, or nil at the top, where there is no parent.
    private func inOrder(_ blocks: [LaidBlock], after text: String?) -> [MarkedPiece] {
        let parentText = text ?? ""
        var out: [MarkedPiece] = parentText.isEmpty ? [] : [MarkedPiece(parentText)]
        let laid = laidOut(blocks, for: family)
        var lastWithWords: LaidBlock?
        for (index, block) in laid.enumerated() {
            let isEmpty = isNothing(block)
            let before: LaidBlock? = isEmpty ? nil : lastWithWords
            let next: LaidBlock? = isEmpty ? nil : laid.dropFirst(index + 1).first(where: { !isNothing($0) })
            if needsLine(block, after: before, out, isInside: text != nil) { out.append(MarkedPiece("\n")) }
            let gap = between(block, after: before, hasText: !parentText.isEmpty)
            out += block.typed ? asTyped(gap) : gap
            out.append(MarkedPiece("", start: block.id))
            let made = opening(block, after: before) + written(block) + closing(block, before: next)
            out += block.typed ? asTyped(made) : made
            if !isEmpty { lastWithWords = block }
        }
        return out
    }

    /// A child of content starts on its own line, so a heading or a quote is really read as one.
    private func needsLine(_ block: LaidBlock, after before: LaidBlock?, _ out: [MarkedPiece], isInside: Bool) -> Bool {
        if block.joined || isNothing(block) || block.kind.layer < 3 { return false }
        if !isInside && before?.kind.isOpenEnded != true { return false }
        if block.kind.agyNotice != nil, let before, before.kind.agyTag != nil, before.kind != block.kind { return false }
        guard let last = out.last(where: { !$0.text.isEmpty }) else { return false }
        // By its last byte, because Swift takes a Windows line break for one character of its own.
        return last.token == nil && last.text.utf8.last != UInt8(ascii: "\n")
    }

    /// What the family puts between words and a call, two calls, or two results.
    private func between(_ block: LaidBlock, after before: LaidBlock?, hasText: Bool) -> [MarkedPiece] {
        if block.kind == .result { return isAlike(block, before) ? markup(family.resultGap ?? "") : [] }
        guard block.kind == .call else { return [] }
        if isAlike(block, before) { return markup(family.callGap ?? "") }
        let followsWords = before.map { $0.kind.layer > 2 } ?? hasText
        return followsWords ? markup(family.callLead ?? "") : []
    }

    /// What stands once before all blocks of a kind that follow each other.
    private func opening(_ block: LaidBlock, after before: LaidBlock?) -> [MarkedPiece] {
        if isAlike(block, before) { return [] }
        if let notice = block.kind.agyNotice { return [MarkedPiece(notice + "\n\n")] }
        guard block.kind == .call, let calls = family.calls else { return [] }
        return markup(calls[0])
    }

    private func closing(_ block: LaidBlock, before next: LaidBlock?) -> [MarkedPiece] {
        guard block.kind == .call, !isAlike(block, next), let calls = family.calls else { return [] }
        return markup(calls[1])
    }

    private func written(_ block: LaidBlock) -> [MarkedPiece] {
        if family.separate, block.isReal(.assistant) { return separated(block) }
        return wrap(block, inOrder(block.children, after: block.text))
    }

    /// The OpenAI open models: each thought, call and answer is a whole message, and words before a call are on another
    /// channel.
    private func separated(_ block: LaidBlock) -> [MarkedPiece] {
        var out: [MarkedPiece] = []
        var text = block.text
        var content: [LaidBlock] = []
        let lastCall = block.children.lastIndex(where: { $0.isReal(.call) }) ?? -1
        func finish(_ pair: [String]?) {
            let inside = inOrder(content, after: text)
            if words(of: inside).isEmpty {
                out += inside
            } else if let pair {
                out += markup(pair[0]) + inside + markup(pair[1])
            } else {
                out += wrap(block, inside)
            }
            text = ""
            content = []
        }
        for (index, child) in block.children.enumerated() {
            guard child.isReal(.think, .call) else {
                content.append(child)
                continue
            }
            finish(index <= lastCall ? family.preamble : nil)
            out += inOrder([child], after: "")
        }
        finish(nil)
        return words(of: out).isEmpty ? wrap(block, out) : out
    }

    private func wrap(_ block: LaidBlock, _ inside: [MarkedPiece]) -> [MarkedPiece] {
        let name = block.name
        func around(_ open: String, _ close: String) -> [MarkedPiece] { [MarkedPiece(open)] + inside + [MarkedPiece(close)] }
        func own(_ pair: [String]?, _ plain: String, _ held: [MarkedPiece]) -> [MarkedPiece] {
            // Without a pair, this family was not trained on one.
            guard let pair else { return [MarkedPiece("<\(plain)>\n")] + held + [MarkedPiece("\n</\(plain)>\n")] }
            return markup(pair[0], block) + held + markup(pair[1], block)
        }
        switch block.kind {
        case .assistant:
            guard let pair = family.roles["assistant"] else { return own(nil, "assistant", inside) }
            let thinks = block.children.contains { $0.isReal(.think) }
            let open = block.goesOn ? "" : pair[0] + (thinks ? "" : family.noThink ?? "")
            return own([open, pair[1]], "assistant", inside)
        case .system, .user, .tool: return own(family.roles[block.kind.rawValue], block.kind.rawValue, inside)
        case .think: return own(family.think, "think", inside)
        case .call:
            let input = inputOf(inside)
            // Tags that hold nothing leave no empty line.
            if let call = family.call, family.inputs != nil, words(of: input).isEmpty, call[1].hasPrefix("\n") {
                return own([call[0], String(call[1].dropFirst())], "tool_call", input)
            }
            return own(family.call, "tool_call", input)
        case .result: return own(family.result, "tool_response", inside)
        case .reminder: return around("<system-reminder>\n", "\n</system-reminder>\n")
        case .document: return around("<document>\n<source>\(name)</source>\n<document_content>\n", "\n</document_content>\n</document>\n")
        case .email: return around("<email from=\"\(name)\">\n", "\n</email>\n")
        case .truncated: return around("", "\n[output truncated: \(name) more lines]\n")
        case .custom, .html:
            // Attributes belong only in the opening tag.
            return around("<\(name)>\n", "\n</\(name.split(separator: " ").first.map(String.init) ?? "")>\n")
        case .codexContext: return around("<environment_context>\n", "\n</environment_context>")
        case .backgroundResult: return around("<background-result \(name)>\n", "\n</background-result>")
        case .agyRequest, .agyMetadata, .agySettings, .agySystem, .agyEphemeral:
            let tag = block.kind.agyTag ?? ""
            let fields = block.kind == .agySystem ? "[Message] \(name) content=" : ""
            return around("<\(tag)>\n\(fields)", "\n</\(tag)>")
        case .text: return inside
        case .heading: return around("# \(name)\n\n", "\n")
        case .yaml: return around("---\n\(name)\n---\n\n", "")
        case .mail: return around("From: \(name)\n\n", "\n")
        case .fence:
            // Longer than any fence inside, or the inner one would end it.
            let longest = words(of: inside).split(whereSeparator: { $0 != "`" }).map(\.count).max() ?? 0
            let fence = String(repeating: "`", count: max(3, longest + 1))
            return around("\(fence)\(name)\n", "\n\(fence)\n")
        case .json:
            let escaped = inside.map { $0.token == nil ? MarkedPiece(JSONText.escaped($0.text), start: $0.start) : $0 }
            let open = "{\(JSONText.quoted(name)): \""
            return [MarkedPiece(open)] + escaped + [MarkedPiece("\"}")]
        case .quote: return lines(inside) { _ in "> " }
        case .numbered:
            // A slice from the middle of a file keeps the file's own numbers. A block saved before this had no name.
            let first = max(1, Int(name.trimmingCharacters(in: .whitespaces)) ?? 1)
            // &+ because the name can be the highest number there is, and a crash would come back at every launch.
            return lines(inside) { let line = String(first &+ ($0 - 1)); return String(repeating: " ", count: max(0, 6 - line.count)) + "\(line)\t" }
        }
    }

    /// A JSON object in the family's own form, and an empty one for a call without any input. Anything else, also tags
    /// written by hand, stays as it is, but Gemma's braces stand around every input.
    private func inputOf(_ inside: [MarkedPiece]) -> [MarkedPiece] {
        let text = words(of: inside)
        let starts = inside.filter { $0.start != nil }.map { MarkedPiece("", start: $0.start) }
        if text.allSatisfy({ $0.isWhitespace }) {
            let hasNoObject = family.inputs?.form == .tags || (family.call ?? []).joined().isEmpty
            return hasNoObject ? starts : starts + [MarkedPiece("{}")]
        }
        guard let form = family.inputs else { return inside }
        if inside.allSatisfy({ $0.token == nil }), let members = JSONText.members(in: text) { return starts + inputPieces(members, as: form) }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasBraces = trimmed.utf8.first == UInt8(ascii: "{") && trimmed.utf8.last == UInt8(ascii: "}")
        if form.form == .tags || hasBraces { return inside }
        return [MarkedPiece("{")] + inside + [MarkedPiece("}")]
    }

    /// Puts something in front of every line without touching the real tokens in between.
    private func lines(_ pieces: [MarkedPiece], _ mark: (Int) -> String) -> [MarkedPiece] {
        var (out, number, fresh) = ([MarkedPiece](), 0, true)
        for piece in pieces {
            if piece.token != nil {
                if fresh { number += 1; out.append(MarkedPiece(mark(number))); fresh = false }
                out.append(piece)
                continue
            }
            var text = ""
            for character in piece.text.unicodeScalars {
                if fresh { number += 1; text += mark(number); fresh = false }
                text.unicodeScalars.append(character)
                fresh = character == "\n"
            }
            out.append(MarkedPiece(text, start: piece.start))
        }
        return fresh ? out : out + [MarkedPiece("\n")]
    }

    // MARK: Tokens

    /// Splits a family's own markup into real tokens and the text between them. Only ever used on markup from the
    /// data file: what you type stays text even when it looks the same.
    func markup(_ template: String, _ block: LaidBlock? = nil, key: String = "") -> [MarkedPiece] {
        let number = block.flatMap { numbers[$0.id] } ?? 0
        let values: [(hole: String, value: String)] = [
            (hole: "{name}", value: block?.name ?? ""),
            // Nine letters and digits, which Mistral insists on.
            (hole: "{id}", value: "call" + withZeros(number + 1, to: 5)),
            (hole: "{index}", value: String(number)),
            (hole: "{key}", value: key),
        ]
        var (out, plain, rest) = ([MarkedPiece](), "", Substring(template))
        while !rest.isEmpty {
            if let token = longestFirst.first(where: { rest.hasPrefix($0) }) {
                if !plain.isEmpty { out.append(MarkedPiece(plain)); plain = "" }
                out.append(MarkedPiece(token, token: ids[token]))
                rest = rest.dropFirst(token.count)
            } else if let filled = values.first(where: { rest.hasPrefix($0.hole) }) {
                plain += filled.value
                rest = rest.dropFirst(filled.hole.count)
            } else { plain.append(rest.removeFirst()) }
        }
        return plain.isEmpty ? out : out + [MarkedPiece(plain)]
    }

    private func merged(_ pieces: [MarkedPiece]) -> [TagPiece] {
        pieces.reduce(into: []) { out, piece in
            if piece.text.isEmpty { return }
            if piece.token == nil, let last = out.last, last.token == nil { out[out.count - 1].text += piece.text } else { out.append(TagPiece(text: piece.text, token: piece.token)) }
        }
    }

    private func distances(_ pieces: [MarkedPiece]) -> [UUID: Int] {
        var found: [UUID: Int] = [:]
        var left = 0
        // From the end, so of two marks for one block, a turn and the result it is, the outer one counts.
        for piece in pieces.reversed() {
            left += piece.token == nil ? piece.text.utf8.count : Self.tokenLength
            if let start = piece.start { found[start] = left / Self.tokenLength }
        }
        return found
    }
}
