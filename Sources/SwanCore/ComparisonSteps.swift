// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: The part of a comparison on what the two agents did: the tools of both in order, and the first call in which
//          they went different ways, with what came back.
// SRP/DRY check: Pass - what a step is and how it reads is RunSteps; marking what differs in a text is TextDifference.

extension Comparison {
    static let did = "What the agent did"

    /// Empty unless both are known and a tool was used. What the agents said is left out: no two runs say the same, and the
    /// last of it is the reply, which has a part of its own.
    static func steps(_ first: RunSteps?, _ second: RunSteps?) -> [Box] {
        guard let one = first?.tools, let two = second?.tools, !one.isEmpty || !two.isEmpty else { return [] }
        func same(_ at: Int, _ belongs: (RunStep, RunStep) -> Bool) -> Bool { one.indices.contains(at) && two.indices.contains(at) && belongs(one[at], two[at]) }
        func call(_ steps: [RunStep], _ at: Int) -> String? { steps.indices.contains(at) ? steps[at].full(longest: 2000) : nil }
        let list = { (steps: [RunStep]) in steps.enumerated().map { "\($0 + 1). \($1.brief())" }.joined(separator: "\n") }
        var boxes = [box(0, "Tools in order", list(one), list(two))]
        let all = 0..<max(one.count, two.count)
        if let at = all.first(where: { !same($0) { $0.tool == $1.tool && $0.inputs == $1.inputs } }) {
            boxes.append(box(1, "Call \(at + 1), the first that differs", call(one, at), call(two, at)))
            // Often only an id or the words of a search are not the same, and the ways part later.
            if let other = all.first(where: { !same($0) { $0.tool == $1.tool } }), other != at { boxes.append(box(2, "Call \(other + 1), the first with another tool", call(one, other), call(two, other))) }
        } else if let at = all.first(where: { !same($0) { $0.output == $1.output } }) {
            boxes.append(box(1, "Call \(at + 1), the first that brought back something else", call(one, at), call(two, at)))
        }
        return boxes
    }
}
