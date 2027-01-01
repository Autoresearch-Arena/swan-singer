// Author: Claude Opus 5.6 High; markers by Claude Opus 5.6 Low, on behalf of Mark Barney
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
// Date: 27-December-2026, changed 1-January-2027
// PURPOSE: What the agent did in the attempts that were opened. Each is looked up once: among those kept, then in the results
//          you save yourself, then on the Arena, with one request that only reads. What the Arena gave is kept, unless the run
//          is still going. The screens, Compare and the assistants all ask here.
// SRP/DRY check: Pass - the request is ArenaPageSteps, the files are StepStore, how it looks is StepsView.
import Foundation
import SwanCore

@MainActor @Observable
final class StepsModel {
    enum Look { case reading, there(RunSteps), missing(String) }

    private(set) var looks: [RunSummary.ID: Look] = [:]
    /// Why reading again, or keeping what was read, did not work, though there are steps to show.
    private(set) var problem: (id: RunSummary.ID, text: String)?
    @ObservationIgnored weak var desk: Desk?
    /// The tests have a folder of their own.
    @ObservationIgnored var store = StepStore(folder: URL.applicationSupportDirectory.appending(path: "Swan Singer"))
    @ObservationIgnored private var reading: [RunSummary.ID: Task<RunSteps, any Error>] = [:]
    @ObservationIgnored private var isAsking = false

    func steps(at id: RunSummary.ID) -> RunSteps? { if case .there(let steps)? = looks[id] { steps } else { nil } }

    /// The button. After the Arena asked to slow down, only this asks it again.
    func readAgain(_ attempt: PastAttempt) {
        desk?.tabs.shared.slowed = false
        Task { _ = try? await steps(of: attempt, again: true) }
    }

    /// The steps of one attempt, looked up if that was not done yet. `messages` is how many you wrote in it: a chat that went
    /// on since its steps were kept is read again. `again` asks the Arena whatever is known. The error is a sentence to show.
    func steps(of attempt: PastAttempt, messages: Int = 0, again: Bool = false) async throws -> RunSteps {
        let id = attempt.id
        if !again, let known = steps(at: id), !Self.isBehind(known, messages) { return known }
        // On its own, so that going to another attempt does not throw away an answer that is on its way.
        let work = reading[id] ?? Task { try await find(attempt, messages, again) }
        let isFirst = reading[id] == nil, before = steps(at: id)
        reading[id] = work
        if before == nil { looks[id] = .reading }
        if isFirst, problem?.id == id { problem = nil }
        defer { if isFirst { reading[id] = nil } }
        do {
            let steps = try await work.value
            // A run can be hundreds of kilobytes, and all of them are kept as files or in your results.
            if looks.count > 40 { looks = looks.filter { reading[$0.key] != nil } }
            looks[id] = .there(steps)
            return steps
        } catch {
            if before == nil { looks[id] = .missing(error.localizedDescription) } else { problem = (id, error.localizedDescription) }
            throw error
        }
    }

    private static func isBehind(_ steps: RunSteps, _ messages: Int) -> Bool {
        steps.isGoing || !steps.isRebuilt && steps.list.count { $0.kind == .asked } < messages
    }

    private func find(_ attempt: PastAttempt, _ messages: Int, _ again: Bool) async throws -> RunSteps {
        let store = store, folder = ResultsModel.savedFolder
        if !again, let known = await Task.detached(operation: { store.find(attempt, savedIn: folder) }).value, !Self.isBehind(known, messages) { return known }
        // One kept long ago can have been read again since, and has its chat then.
        let fresh = desk?.allTabs.lazy.flatMap(\.attempts).first { $0.id == attempt.id }?.summary.chat
        let saved = fresh == nil ? await Task.detached { store.chat(of: attempt, savedIn: folder) }.value : nil
        guard let chat = fresh ?? saved else {
            throw EngineError(message: "This attempt was kept before Swan Singer could look up steps. Under Attempts on the Arena screen, Get Result and Read 50 More read it again, and then its steps can be found.")
        }
        var steps = try await ask(attempt.challenge, chat, again: again)
        // An attempt that was judged is over, whatever the messages say.
        if attempt.summary.outcome != .pending { steps.isGoing = false }
        if !steps.isGoing {
            let done = steps
            do {
                try await Task.detached { try store.keep(done, of: attempt.id) }.value
                desk?.workbench.stepsArrived()
            } catch { problem = (attempt.id, "The steps could not be kept: \(error.localizedDescription)") }
        }
        return steps
    }

    /// One request at a time, over any tab's page. It leaves the page and its form alone, so it does not wait for what is being
    /// done there, and a result opened during a run still shows its steps.
    func ask(_ challenge: String, _ chat: String, again: Bool = false) async throws -> RunSteps {
        while isAsking { try await Task.sleep(for: .milliseconds(50)) }
        guard let tabs = desk?.tabs, let page = tabs.front.page ?? tabs.shared.all.lazy.compactMap(\.page).first else { throw EngineError(message: "Open the Arena on the Arena screen first. The steps are read from there.") }
        guard again || !tabs.shared.slowed else { throw EngineError(message: "The Arena asked to slow down, so the steps were not read. Read them again in a few minutes.") }
        isAsking = true
        defer { isAsking = false }
        // A page that is loaded anew meanwhile never answers.
        var outcome: Result<RunSteps, any Error>?
        Task { do { outcome = .success(try await page.steps(challenge, chat: chat)) } catch { outcome = .failure(error) } }
        for _ in 0..<600 where outcome == nil { try await Task.sleep(for: .milliseconds(50)) }
        guard let outcome else { throw EngineError(message: "The Arena did not answer. Try again.") }
        if case .failure(let error) = outcome, error.localizedDescription.contains("asked to slow down") { tabs.shared.slowed = true }
        return try outcome.get()
    }
}
