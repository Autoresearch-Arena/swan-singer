// Author: Claude Opus 5.6 Low
//         Sealed challenges, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
// Date: 26-December-2026, changed 31-December-2026
// PURPOSE: What the assistants' tools for comparing two attempts and saving the evidence do. Of attempts at a sealed
//          challenge they say which boxes differ and how the judge scored, and give none of the text.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsCompare in SwanCore; taking calls is AssistantDesk;
//          finding and comparing the attempts is CompareModel.
import Foundation
import SwanCore

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func compare(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        guard ["attempt_compare", "attempt_evidence_export"].contains(call.tool) else { return nil }
        let baseline = try call.attempt("baseline")
        guard let second = try call.attempt("candidate") else { throw EngineError(message: "candidate is missing: the attemptId of an attempt, from attempt_list.") }
        guard let first = baseline else {
            guard call.tool == "attempt_evidence_export" else { throw EngineError(message: "baseline is missing: the attemptId of the attempt to compare with.") }
            try seal(desk.compare.find(second).challenge)
            let (file, checksum) = try await desk.compare.save(one: second)
            // The file's name can say what a sealed scenario is called.
            return "Saved\(Self.isHushed ? " in the user's evidence folder." : ": \(file.path(percentEncoded: false))")\nSHA-256: \(checksum)\nIt has the attempt \(second) in full."
        }
        guard first != second else { throw EngineError(message: "Both are the same attempt. Name two.") }
        // Whose attempts they are is known before anything is read, and a sealed challenge stops it here.
        for id in [first, second] { try seal(desk.compare.find(id).challenge) }
        let found = try await desk.compare.comparison(of: first, and: second)
        if Self.isHushed {
            // No titles, no differences in words and no rule by its name: codes, models, outcomes, dates and counts.
            func line(_ side: Comparison.Side) -> String {
                let one = side.summary
                return [one.scenario.isEmpty ? "scenario not known" : one.scenario, one.model, one.outcome.rawValue, one.date?.formatted(.iso8601) ?? "no date", "id \(one.id)"].joined(separator: ", ")
            }
            let scores = found.scores.enumerated().map { "- rule \($0.offset + 1): \($0.element.first?.score.map { "\($0.formatted())" } ?? "no score") and \($0.element.second?.score.map { "\($0.formatted())" } ?? "no score")" }
            let boxes = found.parts.flatMap(\.boxes).map { "- \($0.name): \($0.second == nil ? "only in the first" : $0.first == nil ? "only in the second" : $0.difference.isSame ? "the same" : "not the same")" }
            var said = [([found.headline] + found.cautions).joined(separator: "\n"), "First: \(line(found.first))\nSecond: \(line(found.second))"]
            if !scores.isEmpty { said.append("Judge's scores, first and second:\n\(scores.joined(separator: "\n"))") }
            if !boxes.isEmpty { said.append("Boxes:\n\(boxes.joined(separator: "\n"))") }
            guard call.tool == "attempt_evidence_export" else { return said.joined(separator: "\n\n") }
            // The file is the user's and has all of it. Its name can say what the scenario is called, so it stays out of the answer.
            let (_, checksum) = try desk.compare.save(found)
            return "Saved in the user's evidence folder.\nSHA-256: \(checksum)\n\(said.joined(separator: "\n\n"))"
        }
        // Two long texts in full would be most of what an assistant can hold; the evidence has all of it.
        guard call.tool == "attempt_evidence_export" else { return found.text(longest: 4000, most: 24_000) }
        let (file, checksum) = try desk.compare.save(found)
        return "Saved: \(file.path(percentEncoded: false))\nSHA-256: \(checksum)\n\(found.headline)"
    }
}
