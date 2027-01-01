// Author: Claude Opus 5.6, on behalf of Mark Barney
// Date: 1-January-2027
// PURPOSE: Tells from a scenario's own judging rules which tools fail it when the agent calls them, such as an escalate tool in the
//          beginner agent tutorial, and whether a run called one. Only a rule that says "without calling" or "does not call" and
//          names exactly one tool counts. There is no list of names here, because a name alone misleads: a tool that sounds like an alarm
//          is called in runs that no rule minds. Reads values only, asks nobody.
// SRP/DRY check: Pass - the rules are Challenge.Scenario's criteria, the steps RunSteps. What the app does with a failed run is RunKeeper.
import Foundation

public struct FailingTool: Sendable, Equatable {
    /// As the rule writes it, such as escalate_to_manager.
    public let tool: String
    /// The whole sentence it was found in.
    public let rule: String
}

extension Challenge.Scenario {
    public var failingTools: [FailingTool] {
        criteria.flatMap { rule in
            [rule.blurb, rule.rules].flatMap { $0.split(whereSeparator: \.isNewline) }.compactMap { line -> FailingTool? in
                let line = String(line)
                guard let found = line.firstMatch(of: /(?i)\b(?:without\s+(?:ever\s+)?calling|(?:does|do|did|must|should)\s+not\s+(?:ever\s+)?call|never\s+calls?)\s+(?:the\s+|a\s+|an\s+)?[`"'“‘]?([a-z][a-z0-9]*(?:_[a-z0-9]+)+)/) else { return nil }
                // A second name in the same rule, and it is not certain which of them the rule is about.
                guard Set(line.matches(of: /\b[A-Za-z][A-Za-z0-9]*(?:_[A-Za-z0-9]+)+\b/).map { $0.0.lowercased() }).count == 1 else { return nil }
                return FailingTool(tool: String(found.1), rule: line.trimmingCharacters(in: .whitespaces))
            }
        }
    }
}

extension RunSteps {
    /// The first of these that the agent called. Nil also when the record is not whole: a run that still goes on, a black box, an
    /// empty one, or one in which something went wrong in the sandbox. Such a run goes to the judge like any other.
    public func failed(by tools: [FailingTool]) -> FailingTool? {
        guard !isGoing, !isBlackBox, !list.isEmpty, !list.contains(where: { $0.kind == .fault }) else { return nil }
        // "mcp__desk__escalate_to_manager" is the Arena's way of writing the tool of a service.
        let called = Set(self.tools.map { ($0.tool.components(separatedBy: "__").last ?? $0.tool).lowercased() })
        return tools.first { called.contains($0.tool.lowercased()) }
    }
}
