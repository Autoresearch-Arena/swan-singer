// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Running a prompt in OpenCode from start to end: watching it until it is done, seeing what it waits for, and
//          stopping it for certain. Chat uses these while an answer grows on the screen. The librarian uses them for one
//          question with one whole answer, in a session that may do nothing else and is deleted afterwards. When the app is quit
//          in the middle of that, the session is deleted before the next question or at the next start.
// SRP/DRY check: Pass - moved out of the app's ChatModel so that both share it; the single calls are OpenCodeClient.swift.
import Foundation
import Synchronization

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

    /// One question, one whole answer. The session gets an empty folder and is refused every tool, and it is deleted afterwards.
    /// OpenCode can also answer without a session, but that way leaves out what makes a subscription's sign-in work. It puts your
    /// own standing instructions, from its global AGENTS.md or your CLAUDE.md, before every question. That is a setting of the
    /// service that is running already and not of a session, so it is only said; see ModelChoice.whatGoesAlong.
    /// Throws a LibrarianProblem, and sends nothing, when the model costs money or runs elsewhere now and did not when it was picked.
    public func ask(_ messages: [ChatMessage], of model: ModelChoice) async throws -> String {
        // Always the same folder, because OpenCode keeps something in memory for each one it has seen.
        let folder = FileManager.default.temporaryDirectory.appending(path: "swan-singer-librarian")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        await sweep()
        let now = try await current(model)
        if let now, let problem = LibrarianProblem(model, isNow: now.choice) { throw problem }
        try Task.checkCancellation()
        // In a task of its own: cut off half way, it could leave a session whose name nobody knows.
        let session = try await Task {
            let made = try await createSession(title: "Swan Singer's librarian", model: model, agent: "plan", folder: folder, thinking: now?.thinking, refusingAll: true)
            Self.underWay.withLock { $0.insert(made); left += [made] }
            return made
        }.value
        defer { _ = Self.underWay.withLock { $0.remove(session) } }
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

    /// Deletes a session that was made for one question. One that will not go is no reason to lose the answer: it is tried again
    /// before the next question.
    private func tidy(_ session: String) async {
        // Also after a cancel, so again a task of its own.
        await Task {
            for _ in 0..<3 {
                if await isGone(session) { return }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }.value
    }

    /// Deletes it, and crosses it off when it is gone. One that somebody deleted in OpenCode itself is gone too.
    private func isGone(_ session: String) async -> Bool {
        do { try await remove(session) } catch { guard error.localizedDescription.contains("error 404") else { return false } }
        Self.underWay.withLock { _ in left.removeAll { $0 == session } }
        return true
    }

    // MARK: What was left behind

    /// The sessions this app is asking in right now. Also keeps two from writing the list at the same time.
    private static let underWay = Mutex<Set<String>>([])

    /// The sessions that were made for one question and are not deleted yet. Written down as soon as there is one, because the app
    /// can be quit or crash while OpenCode, which is a program of its own, goes on with the text.
    private var left: [String] {
        get { settings.stringArray(forKey: "librarianSessions") ?? [] }
        nonmutating set { settings.set(newValue.isEmpty ? nil : newValue, forKey: "librarianSessions") }
    }
    private var settings: UserDefaults { suite.flatMap(UserDefaults.init) ?? .standard }

    /// Stops and deletes what earlier questions left behind. One that cannot be reached now stays on the list.
    func sweep() async {
        for session in Self.underWay.withLock({ asking in left.filter { !asking.contains($0) } }) {
            _ = try? await interrupt(session)
            _ = await isGone(session)
        }
    }
}
