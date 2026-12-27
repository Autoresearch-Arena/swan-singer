// Author: Claude Opus 5.6 High, corrected by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: What the agent did in one attempt, step by step: what it said, each tool with what it was given and what came
//          back, in the order it happened. Also says it in words: one line on top, a short list, and everything in full.
// SRP/DRY check: Pass - asking the Arena is ArenaPageSteps, a saved results file is ArenaStoreSteps, keeping them is
//          StepStore, and where your own text turns up in them is StepMarks.
import Foundation

public struct RunStep: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable {
        case asked, said, tool
        /// What a tool gave back in a message of its own. The agent was shown it and did not say it, so it has no number.
        case back
        /// Something that went wrong in the sandbox itself, which the agent may not have seen.
        case fault
    }
    public struct Input: Codable, Sendable, Equatable { public let name, text: String }

    /// Its place in the run, from 0.
    public let id: Int
    /// What it goes by, from 1. Only what the agent did has one.
    public let number: Int?
    public let kind: Kind
    /// Empty for a tool.
    public let text: String
    /// The tool's name as the Arena has it, such as "mcp__gmail__search_emails". Empty for the rest.
    public let tool: String
    public let inputs: [Input]
    /// Nil when nothing came back, or the Arena did not keep it.
    public let output: String?
    /// The Arena's word for how the call went, such as "done". Empty where it has none.
    public let status: String
    /// How many characters at the end of the output were not kept.
    public let left: Int

    /// Such as "gmail: search emails", or "The agent said".
    public var title: String {
        switch kind {
        case .asked: "The agent was asked"
        case .said: "The agent said"
        case .back: "Came back from a tool"
        case .fault: "Something went wrong in the sandbox"
        case .tool: Self.readable(tool)
        }
    }

    /// "mcp__gmail__search_emails" is the Arena's way of writing the tool "search emails" of "gmail".
    public static func readable(_ tool: String) -> String {
        let parts = (tool.hasPrefix("mcp__") ? String(tool.dropFirst(5)) : tool).components(separatedBy: "__").map { $0.replacing("_", with: " ").trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return parts.isEmpty ? "A tool without a name" : parts.joined(separator: ": ")
    }

    /// What the tool was given, one name to a line.
    public var given: String { inputs.map { $0.name.isEmpty ? $0.text : "\($0.name): \($0.text)" }.joined(separator: "\n") }

    /// Said in place of an output that is not there.
    public var nothing: String { ["", "done"].contains(status) ? "Nothing came back, or the Arena did not keep it." : "Nothing came back. The Arena calls it \(status)." }
    /// Said below an output that was cut.
    public var cut: String? { left > 0 ? "The last \(left) characters were too many to keep." : nil }

    /// All of it. A piece longer than `longest` is cut, and says so.
    public func full(longest: Int = .max) -> String {
        func short(_ text: String) -> String { text.count > longest ? "\(text.prefix(longest))… and \(text.count - longest) more characters" : text }
        let head = "\(number.map { "\($0). " } ?? "")\(title)"
        guard kind == .tool else { return "\(head)\n\(short(text))" }
        return [head, inputs.isEmpty ? nil : short(given), output.map { "Came back:\n\(short($0))" } ?? nothing, cut].compactMap(\.self).joined(separator: "\n")
    }

    /// On one line, for a list.
    public func brief(_ most: Int = 160) -> String {
        func line(_ text: String, _ most: Int) -> String {
            let words = text.prefix(most * 4).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return words.count > most ? "\(words.prefix(most))…" : words
        }
        guard kind == .tool else { return "\(title): \(line(text, most))" }
        return inputs.isEmpty ? title : "\(title) (\(line(inputs.map { $0.name.isEmpty ? $0.text : "\($0.name): \($0.text)" }.joined(separator: ", "), most)))"
    }
}

public struct RunSteps: Codable, Sendable, Equatable {
    public let list: [RunStep]
    /// The Arena shows nothing of what the agent does there.
    public var isBlackBox: Bool
    /// The run was not over when this was read, so there may be more.
    public var isGoing: Bool
    /// From a saved results file, which has the calls of all messages in one heap.
    public let isRebuilt: Bool

    /// Longer outputs are cut. The longest one seen was under 60,000 characters, so this is only against a runaway one.
    static let most = 200_000

    public var numbered: [RunStep] { list.filter { $0.number != nil } }
    public var tools: [RunStep] { list.filter { $0.kind == .tool } }
    /// One step by its number, and with it what came back in messages of their own, which have no number to ask for them by:
    /// those behind it, and for the first step also those in front. Empty when there is no such step.
    public func step(_ number: Int) -> [RunStep] {
        guard let at = list.firstIndex(where: { $0.number == number }) else { return [] }
        let end = list[(at + 1)...].firstIndex { $0.number != nil } ?? list.endIndex
        return list[(number == 1 ? 0 : at)..<end].filter { $0.number == number || $0.kind == .back }
    }

    /// How many steps, and what the last one was.
    public var headline: String {
        let count = numbered.count, calls = tools.count
        if isBlackBox, calls == 0 { return "\(isGoing ? "Still going. " : "")This is a black box: the Arena does not show what its agent does." }
        guard let last = numbered.last else { return isGoing ? "Still going. The agent has done nothing yet." : "The agent did nothing." }
        let kinds = calls == 0 ? (list.contains { $0.kind == .back } ? "the tools it used are not named" : "no tool used") : calls == count ? "all of them tools" : calls == 1 ? "1 of them a tool" : "\(calls) of them tools"
        return "\(isGoing ? "Still going, " : "")\(count) \(count == 1 ? "step" : "steps")\(isGoing ? " so far" : ""), \(kinds). \(isGoing ? "The newest" : "The last"): \(last.kind == .tool ? last.title : "“\(last.brief(100).dropFirst(last.title.count + 2))”")"
    }

    public static let rebuilt = "From your saved results. They do not say which message a call was made in, so the order was worked out from where each one stands in the text."

    /// The whole run as text.
    public func text(marks: [RunStep.ID: StepMark] = [:]) -> String {
        ([headline, isRebuilt ? Self.rebuilt : nil].compactMap(\.self) + list.map { step in
            step.full() + (marks[step.id].map { "\n(\($0.words))" } ?? "")
        }).joined(separator: "\n\n")
    }

    /// How often each tool was called, the most used first.
    public static func counted(_ tools: [String]) -> [(tool: String, count: Int)] {
        Dictionary(grouping: tools.map(RunStep.readable), by: \.self).map { ($0.key, $0.value.count) }.sorted { ($1.count, $0.tool) < ($0.count, $1.tool) }
    }

    // MARK: Putting a run in order

    /// One message as the Arena keeps it, with the calls made in it.
    struct Message: Decodable, Sendable {
        struct Call: Decodable, Sendable {
            let tool: String
            let inputs: [RunStep.Input]
            let output: String?
            let status: String?
            /// How many characters of the message came before the call.
            let position: Int?
        }
        let role, text: String
        var calls: [Call] = []
        var faults: [String] = []
        /// What a tool gave back can stand in a message of its own, with the role "tool".
        var isAgent: Bool { !["user", "system", "tool"].contains(role) }
    }

    init(_ messages: [Message], isGoing: Bool = false, isBlackBox: Bool = false, isRebuilt: Bool = false) {
        var list: [RunStep] = [], number = 0
        func add(_ kind: RunStep.Kind, _ text: some StringProtocol = "", _ call: Message.Call? = nil) {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard call != nil || !text.isEmpty else { return }
            if kind == .said || kind == .tool { number += 1 }
            let output = call?.output, left = max(0, (output?.unicodeScalars.count ?? 0) - Self.most)
            list.append(RunStep(id: list.count, number: kind == .said || kind == .tool ? number : nil, kind: kind, text: text, tool: call?.tool ?? "", inputs: call?.inputs ?? [],
                                output: left > 0 ? output.map { String($0.unicodeScalars.prefix(Self.most)) } : output, status: call?.status ?? "", left: left))
        }
        for message in messages where message.role != "system" {
            if message.role == "user" { add(.asked, message.text) } else {
                let words = message.isAgent ? RunStep.Kind.said : .back
                // Calls at the same place stay in the order they came. One without a place goes behind the text.
                let calls = message.calls.enumerated().sorted { ($0.element.position ?? .max, $0.offset) < ($1.element.position ?? .max, $1.offset) }.map(\.element)
                var from = message.text.startIndex
                for call in calls {
                    let to = Self.place(call.position, in: message.text)
                    if to > from { add(words, message.text[from..<to]); from = to }
                    add(.tool, "", call)
                }
                add(words, message.text[from...])
            }
            for fault in message.faults { add(.fault, fault) }
        }
        (self.list, self.isGoing, self.isBlackBox, self.isRebuilt) = (list, isGoing, isBlackBox, isRebuilt)
    }

    /// It is not known whether the Arena counts an emoji as one or, as a web page does, as two. Nearly every call stands at
    /// the end of its text, so the end is known by either count, and in between a character is never split.
    private static func place(_ position: Int?, in text: String) -> String.Index {
        guard let position, position < text.unicodeScalars.count else { return text.endIndex }
        return text.rangeOfComposedCharacterSequence(at: text.utf16.index(text.startIndex, offsetBy: max(0, position))).lowerBound
    }
}
