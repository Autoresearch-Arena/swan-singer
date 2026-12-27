// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: What the assistants' tool for the steps of a run does: a short list, one step in full, or that the run is still
//          going, with what it did so far where the page tells which run it is.
// SRP/DRY check: Pass - its name and inputs are AssistantToolsSteps in SwanCore; taking calls is AssistantDesk; finding the
//          steps is StepsModel, and finding an attempt by its id is CompareModel.
import Foundation
import SwanCore

extension AssistantDesk {
    /// How many characters of one step are given at once.
    private static let part = 20_000

    /// Nil when the call is for another part of the app.
    func steps(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        guard call.tool == "steps" else { return nil }
        guard let id = call.text("id") else { return try await newest(in: tab(call, desk), call, desk) }
        return try await tell(desk.compare.find(id), call, desk)
    }

    /// The run a tab shows, or else the newest attempt at its scenario with its models.
    private func newest(in arena: ArenaModel, _ call: ToolCall, _ desk: Desk) async throws -> String {
        let challenge = try open(arena)
        await arena.lookNow()
        let chat = ArenaPage.chat(of: arena.page?.view.url)
        if arena.glance?.running == true {
            let going = "The run in this tab is still going."
            guard let chat, var now = try? await desk.steps.ask(challenge.slug, chat) else { return "\(going) Ask again when tabs says that it is over." }
            now.isGoing = true
            return try "\(going) This is what it did so far.\n\n\(Self.words(now, [:], call))"
        }
        // A run that has ended since the attempts were read is not among them yet.
        if arena.state == .finished, asked.timeIntervalSinceNow < -10 {
            asked = .now
            try await arena.inLine { try await arena.readNewest() }
        }
        guard let one = arena.attempts.first(where: { chat != nil && $0.summary.chat == chat }) ?? arena.newestUnderTest else {
            throw EngineError(message: "None of the attempts read so far is at \(arena.code ?? "this scenario") with the model in this tab. attempts lists them, with refresh for the newest.")
        }
        return try await tell(PastAttempt(summary: one.summary, challenge: challenge.slug), call, desk)
    }

    private func tell(_ attempt: PastAttempt, _ call: ToolCall, _ desk: Desk) async throws -> String {
        let sent = try await desk.compare.side(attempt).detail.sent
        let steps = try await desk.steps.steps(of: attempt, messages: sent.count { $0.spot == nil && $0.name.hasPrefix("Message") }, again: call.flag("refresh"))
        let marks = await Task.detached { StepMark.find(in: steps, sent: sent) }.value, one = attempt.summary
        return try "\([one.scenario, one.model, one.outcome.rawValue, "attempt \(one.id)"].filter { !$0.isEmpty }.joined(separator: ", "))\n\(Self.words(steps, marks, call))"
    }

    private static func words(_ steps: RunSteps, _ marks: [RunStep.ID: StepMark], _ call: ToolCall) throws -> String {
        if let number = call.number("step") {
            guard let step = steps.step(number) else { throw EngineError(message: "There is no step \(number). \(steps.headline)") }
            let text = step.full(), from = max(0, call.number("offset") ?? 0), piece = text.dropFirst(from).prefix(part)
            guard !piece.isEmpty else { throw EngineError(message: "Step \(number) has only \(text.count) characters. Use a smaller offset.") }
            let next = from + piece.count
            let where_ = from == 0 && next == text.count ? nil : "Characters \(from + 1) to \(next) of \(text.count)\(next < text.count ? "; offset \(next) gives the next part" : ", which is the end")."
            return [marks[step.id]?.words, where_, Markup.fenced(String(piece), as: "text")].compactMap(\.self).joined(separator: "\n")
        }
        var list = steps.list
        if let search = call.text("search") {
            list = list.filter { $0.title.localizedStandardContains(search) || $0.full().localizedStandardContains(search) }
            if list.isEmpty { return "\(steps.headline)\nNo step holds \(search)." }
        }
        let rows = list.map { step in
            let back = step.kind != .tool ? nil : step.output.map { output in
                let start = output.prefix(400).split(whereSeparator: \.isWhitespace).joined(separator: " ")
                return "came back, \(output.count) characters: \(start.prefix(100))\(start.count > 100 || output.count > 400 ? "…" : "")"
            } ?? step.nothing
            let mark = marks[step.id].map { mark in "   \(mark.words)\(mark.glimpse.map { ": \($0.split(whereSeparator: \.isWhitespace).joined(separator: " "))" } ?? "")" }
            return ["\(step.number.map { "\($0)." } ?? "-") \(step.brief(200))", back.map { "   \($0)" }, mark].compactMap(\.self).joined(separator: "\n")
        }
        return ([steps.headline, steps.isRebuilt ? RunSteps.rebuilt : nil].compactMap(\.self) + [""] + rows).joined(separator: "\n") + (steps.numbered.isEmpty ? "" : "\n\nstep with a number gives that one in full.")
    }
}
