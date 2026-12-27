// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Running a prompt in OpenCode from start to end: watching it until it is done, seeing what it waits for, and
//          stopping it for certain. Chat uses these while an answer grows on the screen. The librarian uses them for one
//          question with one whole answer, in a session that may do nothing else and is deleted afterwards.
// SRP/DRY check: Pass - moved out of the app's ChatModel so that both share it; the single calls are OpenCodeClient.swift.
import Foundation

extension OpenCodeClient {
    /// How often in a row OpenCode may fail to say how it is doing.
    private static let patience = 5

    /// Watches a prompt until OpenCode is done with it. `show` gets everything written since the prompt, again at each look.
    /// `meanwhile` gets the sessions at work, while it is not done. Returns OpenCode's own reason if the run failed.
    public func follow(_ session: String, after prompt: String, isolation: isolated (any Actor)? = #isolation,
                       show: (OpenCodeTurn) -> Void, meanwhile: (Set<String>) async throws -> Void) async throws -> String? {
        var lastSeenRunning = ContinuousClock.now
        var misses = 0
        while true {
            let asked = ContinuousClock.now
            do {
                let running = try await running()
                let turn = try await turn(in: session, after: prompt)
                show(turn)
                if turn.finished {
                    // The reply itself usually carries the reason; say it only once.
                    return turn.replies.contains { $0.problem != nil } ? nil : turn.failure
                }
                try await meanwhile(running)
                misses = 0
                if running.contains(session) { lastSeenRunning = .now }
                if lastSeenRunning.duration(to: .now) > .seconds(10) {
                    if !turn.replies.isEmpty { return "OpenCode stopped before finishing." }
                    misses = Self.patience   // give up now rather than retry
                    throw EngineError(message: "OpenCode stopped without answering.")
                }
            } catch {
                // One slow answer or a short restart is no reason to abandon a long run.
                misses += 1
                if error is CancellationError || (error as? URLError)?.code == .cancelled || misses > Self.patience { throw error }
            }
            // OpenCode sends the pictures back with every look, so after a slow look it is left alone for longer.
            try await Task.sleep(for: max(.milliseconds(400), asked.duration(to: .now) * 4))
        }
    }

    /// What a run is waiting for: permissions, and whether it shows a form that only OpenCode itself can answer. Either can
    /// come from the session itself or from a helper agent working under it.
    public func waits(under session: String, running: Set<String>) async throws -> (asks: [PermissionAsk], form: Bool) {
        guard running.contains(session) else { return ([], false) }
        var asks: [PermissionAsk] = [], form = false
        for member in [session] + (try await children(of: session)).filter(running.contains) {
            asks += try await permissions(in: member)
            if try await isAsking(in: member) { form = true }
        }
        return (asks, form)
    }

    /// Stops a run and waits until it has stopped. Returns a sentence if that could not be confirmed.
    public func halt(_ session: String) async -> String? {
        // A task of its own, because the one calling this has usually just been cancelled.
        await Task { () -> String? in
            for _ in 0..<4 {
                do { if try await interrupt(session) { return nil } } catch {
                    return "OpenCode may still be working on this: \(error.localizedDescription)"
                }
                // Nothing was running. The prompt may only just have been queued, so look again shortly.
                try? await Task.sleep(for: .milliseconds(500))
            }
            return nil
        }.value
    }

    /// One question, one whole answer. The session gets an empty folder and is refused every tool, and nothing of it stays
    /// behind. OpenCode can also answer without a session, but that way leaves out what makes a subscription's sign-in work.
    public func ask(_ messages: [ChatMessage], of model: ModelChoice) async throws -> String {
        // Always the same folder, because OpenCode keeps something in memory for each one it has seen.
        let folder = FileManager.default.temporaryDirectory.appending(path: "swan-singer-librarian")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let thinking = try await leastThinking(of: model)
        try Task.checkCancellation()
        // In a task of its own: cut off half way, it could leave a session whose name nobody knows.
        let session = try await Task {
            try await createSession(title: "Swan Singer's librarian", model: model, agent: "plan", folder: folder, thinking: thinking, refusingAll: true)
        }.value
        var replies: [ChatMessage] = []
        let failure: String?
        do {
            try Task.checkCancellation()
            let prompt = try await prompt(SubscriptionTool.prompt(from: messages), in: session)
            failure = try await follow(session, after: prompt) { replies = $0.replies } meanwhile: { running in
                // Refused from the start, so nothing should ask. If something does, no is the only answer.
                let waits = try await waits(under: session, running: running)
                for ask in waits.asks { try await answer(ask, allow: false) }
                if waits.form { throw EngineError(message: "OpenCode asked a question of its own instead of answering.") }
            }
        } catch {
            _ = await halt(session)   // what could not be stopped is deleted all the same
            await tidy(session)
            throw error
        }
        await tidy(session)
        if let problem = failure ?? replies.lazy.compactMap(\.problem).first { throw EngineError(message: problem) }
        // Anything before the last text was said on the way to it.
        return replies.last { !$0.text.isEmpty }?.text ?? ""
    }

    /// Deletes a session that was made for one question. One that will not go is no reason to lose the answer: it stays in
    /// OpenCode's own list, under a title that says what it was.
    private func tidy(_ session: String) async {
        // Also after a cancel, so again a task of its own.
        await Task {
            for _ in 0..<3 {
                if (try? await remove(session)) != nil { return }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }.value
    }
}
