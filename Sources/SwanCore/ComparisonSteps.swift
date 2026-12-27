// Author: Claude Opus 5.6 High, corrected by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The part of a comparison on what the two agents did: the tools of both in order, and the first call in which
//          they went different ways, with what came back.
//          Calls are compared with their inputs by name, and a long text is shown from just before the first difference.
// SRP/DRY check: Pass - what a step is and how it reads is RunSteps; marking what differs in a text is TextDifference.
import Foundation

extension Comparison {
    static let did = "What the agent did"

    /// Empty unless both are known and a tool was used. What the agents said is left out: no two runs say the same, and the
    /// last of it is the reply, which has a part of its own.
    static func steps(_ first: RunSteps?, _ second: RunSteps?) -> [Box] {
        guard let one = first?.tools.map(level), let two = second?.tools.map(level), !one.isEmpty || !two.isEmpty else { return [] }
        func same(_ at: Int, _ belongs: (RunStep, RunStep) -> Bool) -> Bool { one.indices.contains(at) && two.indices.contains(at) && belongs(one[at], two[at]) }
        func calls(_ id: Int, _ at: Int, _ what: String) -> Box {
            guard one.indices.contains(at), two.indices.contains(at) else {
                let alone = { (steps: [RunStep]) in steps.indices.contains(at) ? steps[at].full(longest: longest) : nil }
                return box(id, "Call \(at + 1), \(what)", alone(one), alone(two))
            }
            let (left, right) = (one[at], two[at]), given = excerpts(left.given, right.given), back = excerpts(left.output ?? "", right.output ?? "")
            return box(id, "Call \(at + 1), \(what)", with(left, given.first, back.first).full(), with(right, given.second, back.second).full())
        }
        let list = { (steps: [RunStep]) in steps.enumerated().map { "\($0 + 1). \($1.brief())" }.joined(separator: "\n") }
        var boxes = [box(0, "Tools in order", list(one), list(two))]
        let all = 0..<max(one.count, two.count)
        if let at = all.first(where: { !same($0) { $0.tool == $1.tool && $0.inputs == $1.inputs } }) {
            boxes.append(calls(1, at, "the first that differs"))
            // Often only an id or the words of a search are not the same, and the ways part later.
            if let other = all.first(where: { !same($0) { $0.tool == $1.tool } }), other != at { boxes.append(calls(2, other, "the first with another tool")) }
        } else if let at = all.first(where: { !same($0) { $0.output == $1.output } }) {
            boxes.append(calls(1, at, "the first that brought back something else"))
        }
        return boxes
    }

    // MARK: Side by side

    /// How much of an input or an output is shown.
    private static let longest = 2000

    /// The Arena gives a call's inputs in the order the agent gave them, a saved results file in that of the alphabet, and
    /// the same goes for the names inside one. That order means nothing, so here both sides have the alphabet's.
    private static func level(_ step: RunStep) -> RunStep {
        let inputs = step.inputs.map { RunStep.Input(name: $0.name, text: sorted($0.text)) }.sorted { $0.name < $1.name }
        return RunStep(id: step.id, number: step.number, kind: step.kind, text: step.text, tool: step.tool, inputs: inputs, output: step.output, status: step.status, left: step.left)
    }

    /// A list or an object in JSON, written the way ArenaStoreSteps writes it. Any other text stays as it is.
    private static func sorted(_ text: String) -> String {
        guard let start = text.first(where: { !$0.isWhitespace }), "[{".contains(start), let value = try? JSONSerialization.jsonObject(with: Data(text.utf8)),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes]) else { return text }
        return String(decoding: data, as: UTF8.self)
    }

    private static func with(_ step: RunStep, _ given: String, _ output: String) -> RunStep {
        RunStep(id: step.id, number: step.number, kind: step.kind, text: step.text, tool: step.tool, inputs: given.isEmpty ? [] : [.init(name: "", text: given)],
                output: step.output == nil ? nil : output, status: step.status, left: step.left)
    }

    /// Both texts cut to the same stretch. When they first differ far down, it begins shortly before that, or the two would
    /// look the same though they are not.
    private static func excerpts(_ first: String, _ second: String) -> (first: String, second: String) {
        let same = zip(first, second).prefix { $0 == $1 }.count
        let from = first == second || same <= longest * 3 / 4 ? 0 : same - 300
        func cut(_ text: String) -> String {
            let rest = text.dropFirst(from), left = rest.count - longest
            return "\(from > 0 ? "\(from) characters the same in front…" : "")\(rest.prefix(longest))\(left > 0 ? "… and \(left) more characters" : "")"
        }
        return (cut(first), cut(second))
    }
}
