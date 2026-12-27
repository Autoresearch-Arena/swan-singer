// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Has the librarian file submissions, one question at a time: everything that waits, one submission, or one series.
//          It says how far it is, can be stopped, and goes on with what was not asked yet, also after the app was closed. What
//          the model refused or could not answer is counted and never guessed, and what came of each question is written down,
//          so that a few that always fail do not hold up the others. It starts at your press of a button. By itself it starts
//          only while you have the switch in Settings on, for what you sent since, for a librarian that costs nothing for each
//          question, for a few submissions at a time, and never twice for the same one.
// SRP/DRY check: Pass - who is asked is ModelRoles, the question, the order and reading its answer SwanCore's LibrarianQuestion,
//          what may be changed by an answer WorkbenchStore's rule, and the way back WorkbenchModel's.
import SwanCore
import SwiftUI

@MainActor @Observable
final class LibrarianRun {
    /// How a run is going. All but `filed` and `suggested` are submissions that stay where they are.
    struct Count: Equatable {
        var done = 0, of = 0
        /// Submissions that got at least one filing, and those that only got suggestions.
        var filed = 0, suggested = 0
        /// Read and answered, but nothing on the list fitted. Of these, some got a proposed name.
        var unplaced = 0, named = 0
        var refused = 0, unclear = 0, tooLong = 0, missing = 0, failed = 0

        /// Such as "30 filed, 6 for you to confirm, 3 refused".
        var words: String {
            let parts = [(filed, "filed"), (suggested, "for you to confirm"), (named, "with a proposed name"), (unplaced, "fit nothing on the list"), (refused, "refused by the model"),
                         (unclear, "with an answer that could not be read"), (tooLong, "too long for the model"), (missing, "whose text was not found"), (failed, "without an answer")]
            let said = parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
            return said.isEmpty ? "Nothing filed yet" : said.joined(separator: ", ")
        }

        /// Counts submissions for which nothing came of the question.
        mutating func add(_ answer: Asked.Answer, _ number: Int) {
            switch answer {
            case .answered: break   // counted by what the answer said
            case .refused: refused += number
            case .unclear, .empty: unclear += number
            case .tooLong: tooLong += number
            case .missing: missing += number
            case .failed: failed += number
            }
        }
    }

    /// The run under way, or the last one until you close its line.
    private(set) var count: Count?
    private(set) var isRunning = false
    /// Who is asked, by name.
    private(set) var who = ""
    /// Why it ended before it was through.
    private(set) var ended: String?

    /// "File new ones by itself". Off at first, and only for the librarian you turned it on for: when you pick another one, or
    /// this one runs somewhere else now, your texts must not go there unasked.
    var isByItself: Bool { byItselfFor != nil && byItselfFor == librarian().map(Self.key) }
    private var byItselfFor: String?
    private static func key(_ one: ModelChoice) -> String { "\(one.id) \(one.staysHome ? "home" : "away")" }

    @ObservationIgnored weak var bench: WorkbenchModel? { didSet { byItselfFor = bench?.settings.object(forKey: "librarianByItself") as? String } }
    /// Who has the role now, and how that one is asked.
    @ObservationIgnored var librarian: () -> ModelChoice? = { nil }
    @ObservationIgnored var ask: ([ChatMessage]) async throws -> String = { _ in throw LibrarianProblem.notPicked }
    @ObservationIgnored private var running: Task<Void, Never>?
    /// What the question under way is about, when it went out by itself.
    @ObservationIgnored private var alone: (ids: [Submission.ID], one: ModelChoice)?
    /// The app is about to go, so nothing new is begun.
    @ObservationIgnored private var isQuitting = false

    /// How many submissions it takes by itself at once.
    static let mostByItself = 25
    /// After this many answers in a row that came to nothing, the next would most likely be no better.
    private static let patience = (failed: 3, refused: 10)

    // MARK: Starting

    func setByItself(_ isOn: Bool) {
        byItselfFor = isOn ? librarian().map(Self.key) : nil
        bench?.settings.set(byItselfFor, forKey: "librarianByItself")
        // Only what is sent from now on is new. Thousands of older ones wait for the button.
        if isOn { bench?.settings.set(Date.now, forKey: "librarianSince") }
    }

    /// What the button would ask about, in turn: what this librarian was not asked yet, then what only failed before or, when it was
    /// asked about everything, all that still waits, beginning with what was asked longest ago. Each group is one question.
    func waiting() -> (groups: [[Submission.ID]], isAgain: Bool) {
        guard let contents = bench?.contents else { return ([], false) }
        guard let name = librarian()?.name else { return (contents.waiting, false) }
        return LibrarianQuestion.inTurn(contents.waiting, asked: contents.asked, by: name)
    }

    /// `most` limits the number of questions.
    func askAll(most: Int = .max) { start(Array(waiting().groups.prefix(most)), onlyWaiting: true) }
    /// One submission or one series, also when something is filed there already.
    func ask(about ids: [Submission.ID]) { start([ids]) }

    /// Called after every round of sorting.
    func fileNew() {
        guard isByItself, !isRunning, let bench, let one = librarian(), !one.costsMoney, let since = bench.settings.object(forKey: "librarianSince") as? Date else { return }
        let contents = bench.contents
        /// Whatever came of it, nothing goes to the same librarian a second time without your press of the button. Looked at for
        /// each submission and not for its series, whose older ones were never asked about.
        func isNew(_ id: Submission.ID) -> Bool {
            (contents.submission[id]?.last ?? .distantPast) >= since && contents.asked[id]?.contains { $0.name == one.name } != true
        }
        var room = Self.mostByItself, few: [[Submission.ID]] = []
        for group in contents.waiting where room > 0 {
            let new = group.filter(isNew).suffix(room)
            if !new.isEmpty { few.append(Array(new)) }
            room -= new.count
        }
        start(few, byItself: true, onlyWaiting: true)
    }

    func stop() { running?.cancel() }
    /// Ends the question under way, takes away what it left elsewhere, and waits for that. How long a quit may take is Quitting's.
    func quit() async {
        isQuitting = true
        running?.cancel()
        await letGo()   // first, as stopping a session elsewhere can take longer than there is time
        await running?.value
    }

    /// A question that went out by itself and gets no answer any more is written down as failed, so that it does not go out by
    /// itself again. The button still has it.
    private func letGo() async {
        guard let (ids, one) = alone, let bench else { return }
        alone = nil
        // In a task of its own, because the one that asked has been stopped.
        let noting = Task { @MainActor in try await note(.failed, ids, one, try await bench.store(), counted: false); try await bench.readFilings() }
        _ = try? await noting.value
    }
    func forget() { if !isRunning { (count, ended) = (nil, nil) } }

    // MARK: Asking

    /// `onlyWaiting` leaves out what was filed since, by you or an assistant. A press of Ask on one submission or series is meant
    /// for what is filed already too.
    private func start(_ groups: [[Submission.ID]], byItself: Bool = false, onlyWaiting: Bool = false) {
        guard !isRunning, !isQuitting, let bench, !groups.isEmpty else { return }
        guard let one = librarian() else { ended = LibrarianProblem.notPicked.errorDescription; count = count ?? Count(); return }
        (isRunning, who, ended, count) = (true, one.name, nil, Count(of: groups.reduce(0) { $0 + $1.count }))
        running = Task {
            var changes: [FilingChange] = []
            do { try await go(through: groups, asking: one, byItself: byItself, onlyWaiting: onlyWaiting, on: bench, changes: &changes) } catch is CancellationError { ended = "Stopped. The next time it goes on from here." }
            catch { ended = error.localizedDescription }
            // The whole run can be taken back in one go.
            if !changes.isEmpty, let count { bench.did("\(one.name): \(count.words).", [.changes(WorkbenchChanges(filings: changes))]) }
            (isRunning, running, alone) = (false, nil, nil)
        }
    }

    private func go(through groups: [[Submission.ID]], asking one: ModelChoice, byItself: Bool, onlyWaiting: Bool, on bench: WorkbenchModel, changes: inout [FilingChange]) async throws {
        let store = try await bench.store()
        var failed = 0, refused = 0
        for group in groups {
            try Task.checkCancellation()
            // As it is now: something may have been sent, filed or taken back since the run began, and a run can take hours.
            let waiting = onlyWaiting ? Set(bench.contents.waiting.joined()) : Set(group)
            let submissions = group.filter(waiting.contains).compactMap { bench.contents.submission[$0] }
            guard !submissions.isEmpty else { count?.done += group.count; continue }
            /// This one is through, whatever came of it.
            func through() async throws { count?.done += group.count; try await bench.readFilings() }
            let past = bench.past, repository = bench.results()
            func terms() -> [Library.Technique] { bench.library?.library.techniques ?? Glossary.shared.terms }
            let subjects = try await WorkbenchModel.away { try LibrarianQuestion.texts(of: submissions, from: past, savedIn: repository, in: store) }
            let found = Set(subjects.map(\.id)), lost = submissions.filter { !found.contains($0.id) }.map(\.id)
            if !lost.isEmpty { try await note(.missing, lost, one, store) }
            if !subjects.isEmpty {
                let offered = terms()
                let messages = try await WorkbenchModel.away { LibrarianQuestion.messages(for: subjects, terms: offered, proposals: try store.proposals(), corrections: try LibrarianQuestion.corrections(in: store)) }
                // A text that was meant for one model must not go to another because you picked that one in the meantime. And
                // what was free, or ran at home, when you pressed the button may not be any more.
                guard let now = librarian(), now.id == one.id else { ended = "You picked another librarian, so \(one.name) stopped."; return }
                guard !now.costsMoney || (one.costsMoney && !byItself), now.staysHome || !one.staysHome else {
                    ended = "What \(one.name) costs, or where it runs, has changed, so it stopped. Ask again if that is fine."
                    return
                }
                let ids = subjects.map(\.id)
                /// Nothing came of it. A reason when the next question would most likely end the same way.
                func nothing(_ answer: Asked.Answer, _ reason: String) async throws -> String? {
                    // Written down before anything else, so that the next run goes on with the others.
                    try await note(answer, ids, one, store)
                    // An answer that cannot be read is one all the same, and says nothing about the next.
                    failed = [.failed, .tooLong, .empty].contains(answer) ? failed + 1 : 0
                    refused = answer == .refused ? refused + 1 : 0
                    if refused >= Self.patience.refused { return "\(refused) in a row were refused, so it stopped. Another librarian may read them." }
                    return failed >= Self.patience.failed ? reason : nil
                }
                try Task.checkCancellation()   // nothing has gone out yet
                if byItself { alone = (ids, one) }
                do {
                    let answer = try await ask(messages)
                    alone = nil
                    // The techniques as they are now: you may have accepted a proposed name while the model was at work, and then
                    // it is not proposed again.
                    let known = terms()
                    let read = try await WorkbenchModel.away { try LibrarianQuestion.read(answer, for: subjects, terms: known, by: one.name) }
                    // A chat that went on while the model was at work is another submission now, and this answer is not about that one.
                    let there = try await WorkbenchModel.away { Set(try ids.filter { try store.submission($0) != nil }) }, filings = read.filings.filter { there.contains($0.subject.id) }
                    let written = try await WorkbenchModel.away {
                        var batch = WorkbenchStore.Batch()
                        (batch.filings, batch.proposals) = (filings, there.isEmpty ? [] : read.proposals)
                        batch.asked = there.map { Asked($0, by: one.name, answer: .answered) }
                        return try store.write(batch)
                    }
                    changes += written.changes.filings
                    (failed, refused) = (0, 0)
                    let filed = Set(filings.lazy.filter { $0.state == .filed }.map(\.subject.id)), suggested = Set(filings.map(\.subject.id)).subtracting(filed)
                    count?.filed += filed.count
                    count?.suggested += suggested.count
                    let rest = there.count - filed.count - suggested.count
                    // Only names that wait for you now. One that you dropped before is not back because the model said it again.
                    if written.proposed.isEmpty { count?.unplaced += rest } else { count?.named += rest }
                } catch let unread as LibrarianQuestion.Unread {
                    let answer: Asked.Answer = switch unread.kind { case .refused: .refused; case .unclear: .unclear; case .empty: .empty }
                    if let reason = try await nothing(answer, unread.localizedDescription) { ended = reason; return try await through() }
                } catch let problem as LibrarianProblem {
                    alone = nil
                    // Nothing was sent, or nobody was there: that says nothing about the texts, and the next would go the same way.
                    guard let answer = problem.answer else { count?.failed += ids.count; ended = problem.localizedDescription; return try await through() }
                    if let reason = try await nothing(answer, problem.localizedDescription) { ended = reason; return try await through() }
                } catch where Task.isCancelled {
                    // You stopped it, or the app quits. What the button asked has no record, so the button begins with it the next time.
                    await letGo()
                    throw error
                }
            }
            try await through()
        }
    }

    /// Writes down what came of a question, and counts it.
    private func note(_ answer: Asked.Answer, _ ids: [Submission.ID], _ one: ModelChoice, _ store: WorkbenchStore, counted: Bool = true) async throws {
        if counted { count?.add(answer, ids.count) }
        try await WorkbenchModel.away {
            var batch = WorkbenchStore.Batch()
            batch.asked = ids.map { Asked($0, by: one.name, answer: answer) }
            try store.add(batch)
        }
    }
}
