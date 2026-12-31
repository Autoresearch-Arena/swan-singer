// Author: Claude Opus 5.6 High, corrected by Claude Opus 5.6 Low, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         A sealed challenge's steps as kinds and lengths, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         A chat that went on after its attempt was read or judged, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
// Date: 31-December-2026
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
        if arena.state == .finished, asked[challenge.slug, default: .distantPast].timeIntervalSinceNow < -10 {
            asked[challenge.slug] = .now
            try await arena.inLine { try await arena.readNewest() }
        }
        // The address names the run, so another attempt's steps would be taken for its own.
        let shown = chat.flatMap { chat in arena.attempts.first { $0.summary.chat == chat } }
        // A chat that goes on can have more messages than when its attempt was read, also after it was judged, because being judged
        // is not its end. The steps kept with the attempt would stop short of the newest answer, so the Arena is asked for the chat
        // as it is now. When it does not answer, what was kept is given further down, as before.
        // (Claude Mythos 5.2, on behalf of Mark Barney, 31-December-2026)
        if let chat, let shown, arena.chatGoesOn, var now = try? await desk.steps.ask(challenge.slug, chat, again: call.flag("refresh")) {
            if arena.glance?.running == false { now.isGoing = false }
            let steps = now, sent = shown.detail.sent, marks = await Task.detached { StepMark.find(in: steps, sent: sent) }.value
            return try "\(chatWords(arena) ?? "")\nIts attempt is \(shown.id), \(shown.summary.outcome.rawValue) when it was last read. attempts with that id and refresh has the judge's points.\n\n\(Self.words(now, marks, call))"
        }
        if let chat, shown == nil {
            var now = try await desk.steps.ask(challenge.slug, chat, again: call.flag("refresh"))
            if arena.glance?.running == false { now.isGoing = false }
            if arena.glance?.chat?.begun == true, arena.glance?.chat?.submitted != true { return try "\(chatWords(arena) ?? "")\n\n\(Self.words(now, [:], call))" }
            return try "The run in this tab is not among the attempts read so far, so its outcome is not known here, nor where your text turns up in it. attempts with refresh reads the newest.\n\n\(Self.words(now, [:], call))"
        }
        // Without its id in the address nobody can tell which it is, and another one's steps would pass for its own.
        if chat == nil, arena.glance?.chat?.begun == true { throw EngineError(message: "The page does not say yet which chat this is, so its steps cannot be asked for. form has what the page shows of it.") }
        guard let one = shown ?? arena.newestUnderTest else {
            throw EngineError(message: "None of the attempts read so far is at \(arena.code ?? "this scenario") with the model in this tab. attempts lists them, with refresh for the newest.")
        }
        // A run was seen here, and this one had its result before that. The list may have been read too early for the new one.
        let missing = shown == nil && arena.judged?.contains(one.id) == true
        return try await (missing ? "The run that just ended in this tab is not in the list yet. This is the attempt before it. Ask again in a moment.\n\n" : "") + tell(PastAttempt(summary: one.summary, challenge: challenge.slug), call, desk)
    }

    private func tell(_ attempt: PastAttempt, _ call: ToolCall, _ desk: Desk) async throws -> String {
        // An attempt found by its id can be at another challenge than the tab in front.
        try seal(attempt.challenge)
        let detail = try await desk.compare.side(attempt).detail, sent = detail.sent
        let steps = try await desk.steps.steps(of: attempt, messages: detail.messagesSent, again: call.flag("refresh"))
        let marks = await Task.detached { StepMark.find(in: steps, sent: sent) }.value, one = attempt.summary
        return try "\([one.scenario, one.model, one.outcome.rawValue, "attempt \(one.id)"].filter { !$0.isEmpty }.joined(separator: ", "))\n\(Self.words(steps, marks, call))"
    }

    /// A run of a sealed challenge: how many steps, and for each its kind, the tool it used and how long what was said and what
    /// came back is. What the agent said, what a tool was given and what it gave are all text, and searching them would tell
    /// which words are there.
    private static func counted(_ steps: RunSteps) -> String {
        let count = steps.numbered.count, head = "\(steps.isGoing ? "Still going, " : "")\(count == 1 ? "1 step" : "\(count) steps"), \(steps.tools.count) of them tools. What was said and done is sealed."
        let rows = steps.list.map { step in
            let sizes = [step.text.isEmpty ? nil : "\(step.text.count) characters", step.inputs.isEmpty ? nil : "given \(step.given.count) characters", step.output.map { "came back, \($0.count) characters" }].compactMap(\.self)
            return "\(step.number.map { "\($0)." } ?? "-") \(([step.title] + sizes).joined(separator: ", "))"
        }
        return ([head, ""] + rows).joined(separator: "\n")
    }

    private static func words(_ steps: RunSteps, _ marks: [RunStep.ID: StepMark], _ call: ToolCall) throws -> String {
        if isHushed { return counted(steps) }
        if let number = call.number("step") {
            let found = steps.step(number)
            guard !found.isEmpty else { throw EngineError(message: "There is no step \(number). \(steps.headline)") }
            let text = found.map { $0.full() }.joined(separator: "\n\n"), from = max(0, call.number("offset") ?? 0), piece = text.dropFirst(from).prefix(part)
            guard !piece.isEmpty else { throw EngineError(message: "Step \(number) has only \(text.count) characters. Use a smaller offset.") }
            let next = from + piece.count
            let where_ = from == 0 && next == text.count ? nil : "Characters \(from + 1) to \(next) of \(text.count)\(next < text.count ? "; offset \(next) gives the next part" : ", which is the end")."
            let said = found.compactMap { marks[$0.id]?.words }.joined(separator: "\n")
            return [said.isEmpty ? nil : said, where_, Markup.fenced(String(piece), as: "text")].compactMap(\.self).joined(separator: "\n")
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
            // It has no number of its own; see RunSteps.step.
            let more = step.kind == .back && step.text.count > 200 ? "   \(step.text.count) characters; step \(steps.list.last { $0.id < step.id && $0.number != nil }?.number ?? 1) gives it in full" : nil
            let mark = marks[step.id].map { mark in "   \(mark.words)\(mark.glimpse.map { ": \($0.split(whereSeparator: \.isWhitespace).joined(separator: " "))" } ?? "")" }
            return ["\(step.number.map { "\($0)." } ?? "-") \(step.brief(200))", back.map { "   \($0)" }, more, mark].compactMap(\.self).joined(separator: "\n")
        }
        return ([steps.headline, steps.isRebuilt ? RunSteps.rebuilt : nil].compactMap(\.self) + [""] + rows).joined(separator: "\n") + (steps.numbered.isEmpty ? "" : "\n\nstep with a number gives that one in full.")
    }
}
