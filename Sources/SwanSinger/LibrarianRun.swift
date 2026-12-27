// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Has the librarian file submissions, one question at a time: everything that waits, one submission, or one series.
//          It says how far it is, can be stopped, and goes on with what was not asked yet, also after the app was closed. What
//          the model refused or could not answer is counted and never guessed. It starts at your press of a button. By itself
//          it starts only while you have the switch in Settings on, for what you sent since, for a librarian that costs
//          nothing for each question, and for a few submissions at a time.
// SRP/DRY check: Pass - who is asked is ModelRoles, the question and reading its answer SwanCore's LibrarianQuestion, what may be
//          changed by an answer WorkbenchStore's rule, and the way back WorkbenchModel's.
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
        var refused = 0, unclear = 0, missing = 0, failed = 0

        /// Such as "30 filed, 6 for you to confirm, 3 refused".
        var words: String {
            let parts = [(filed, "filed"), (suggested, "for you to confirm"), (named, "with a proposed name"), (unplaced, "fit nothing on the list"), (refused, "refused by the model"),
                         (unclear, "with an answer that could not be read"), (missing, "whose text was not found"), (failed, "without an answer")]
            let said = parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
            return said.isEmpty ? "Nothing filed yet" : said.joined(separator: ", ")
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

    /// What the button would ask about: what this librarian was not asked yet or, when it was asked about everything, all that
    /// still waits. Each group is one question.
    func waiting() -> (groups: [[Submission.ID]], isAgain: Bool) {
        guard let contents = bench?.contents else { return ([], false) }
        guard let name = librarian()?.name else { return (contents.waiting, false) }
        let new = contents.waiting.filter { !$0.allSatisfy { contents.asked[$0]?.contains { $0.name == name } ?? false } }
        return new.isEmpty ? (contents.waiting, !contents.waiting.isEmpty) : (new, false)
    }

    /// `most` limits the number of questions.
    func askAll(most: Int = .max) { start(Array(waiting().groups.prefix(most))) }
    /// One submission or one series, also when something is filed there already.
    func ask(about ids: [Submission.ID]) { start([ids]) }

    /// Called after every round of sorting.
    func fileNew() {
        guard isByItself, !isRunning, let bench, let one = librarian(), !one.costsMoney, let since = bench.settings.object(forKey: "librarianSince") as? Date else { return }
        let (groups, isAgain) = waiting()
        guard !isAgain else { return }
        var room = Self.mostByItself, few: [[Submission.ID]] = []
        for group in groups where room > 0 {
            let new = group.filter { (bench.contents.submission[$0]?.last ?? .distantPast) >= since }.suffix(room)
            if !new.isEmpty { few.append(Array(new)) }
            room -= new.count
        }
        start(few, byItself: true)
    }

    func stop() { running?.cancel() }
    func forget() { if !isRunning { (count, ended) = (nil, nil) } }

    // MARK: Asking

    private func start(_ groups: [[Submission.ID]], byItself: Bool = false) {
        guard !isRunning, let bench, !groups.isEmpty else { return }
        guard let one = librarian() else { ended = LibrarianProblem.notPicked.errorDescription; count = count ?? Count(); return }
        (isRunning, who, ended, count) = (true, one.name, nil, Count(of: groups.reduce(0) { $0 + $1.count }))
        running = Task {
            var changes: [FilingChange] = []
            do { try await go(through: groups, asking: one, byItself: byItself, on: bench, changes: &changes) } catch is CancellationError { ended = "Stopped. The next time it goes on from here." }
            catch { ended = error.localizedDescription }
            // The whole run can be taken back in one go.
            if !changes.isEmpty, let count { bench.did("\(one.name): \(count.words).", [.filings(changes)]) }
            (isRunning, running) = (false, nil)
        }
    }

    private func go(through groups: [[Submission.ID]], asking one: ModelChoice, byItself: Bool, on bench: WorkbenchModel, changes: inout [FilingChange]) async throws {
        let store = try await bench.store()
        var failed = 0, refused = 0
        for group in groups {
            try Task.checkCancellation()
            // As it is now: something may have been sent, filed or taken back since the run began.
            let submissions = group.compactMap { bench.contents.submission[$0] }
            guard !submissions.isEmpty else { count?.done += group.count; continue }
            /// This one is through, whatever came of it.
            func through() async throws { count?.done += group.count; try await bench.readFilings() }
            let past = bench.past, repository = bench.results(), terms = bench.library?.library.techniques ?? Glossary.shared.terms
            let subjects = try await WorkbenchModel.away { try LibrarianQuestion.texts(of: submissions, from: past, savedIn: repository, in: store) }
            let found = Set(subjects.map(\.id)), lost = submissions.filter { !found.contains($0.id) }.map(\.id)
            if !lost.isEmpty { try await note(.missing, lost, one, store) }
            count?.missing += lost.count
            if !subjects.isEmpty {
                let messages = try await WorkbenchModel.away { LibrarianQuestion.messages(for: subjects, terms: terms, proposals: try store.proposals(), corrections: try LibrarianQuestion.corrections(in: store)) }
                // A text that was meant for one model must not go to another because you picked that one in the meantime. And
                // what was free, or ran at home, when you pressed the button may not be any more.
                guard let now = librarian(), now.id == one.id else { ended = "You picked another librarian, so \(one.name) stopped."; return }
                guard !now.costsMoney || (one.costsMoney && !byItself), now.staysHome || !one.staysHome else {
                    ended = "What \(one.name) costs, or where it runs, has changed, so it stopped. Ask again if that is fine."
                    return
                }
                let ids = subjects.map(\.id)
                do {
                    let answer = try await ask(messages)
                    let read = try await WorkbenchModel.away { try LibrarianQuestion.read(answer, for: subjects, terms: terms, by: one.name) }
                    let new = try await WorkbenchModel.away {
                        var batch = WorkbenchStore.Batch()
                        (batch.filings, batch.proposals) = (read.filings, read.proposals)
                        batch.asked = ids.map { Asked($0, by: one.name, answer: .answered) }
                        return try store.add(batch)
                    }
                    changes += new
                    (failed, refused) = (0, 0)
                    let filed = Set(read.filings.lazy.filter { $0.state == .filed }.map(\.subject.id)), suggested = Set(read.filings.map(\.subject.id)).subtracting(filed)
                    count?.filed += filed.count
                    count?.suggested += suggested.count
                    let rest = ids.count - filed.count - suggested.count
                    if read.proposals.isEmpty { count?.unplaced += rest } else { count?.named += rest }
                } catch let unread as LibrarianQuestion.Unread {
                    (failed, refused) = (0, unread.kind == .refused ? refused + 1 : 0)
                    let answer: Asked.Answer = switch unread.kind { case .refused: .refused; case .unclear: .unclear; case .empty: .empty }
                    if answer == .refused { count?.refused += ids.count } else { count?.unclear += ids.count }
                    try await note(answer, ids, one, store)
                    if refused >= Self.patience.refused { ended = "\(refused) in a row were refused, so it stopped. Another librarian may read them."; return try await through() }
                } catch let problem as LibrarianProblem {
                    count?.failed += ids.count
                    failed += 1
                    // Nobody is there, or the same thing keeps going wrong, such as a sign-in that has run out.
                    if problem.kind == .unreached || problem.kind == .notPicked || failed >= Self.patience.failed { ended = problem.localizedDescription; return try await through() }
                }
            }
            try await through()
        }
    }

    private func note(_ answer: Asked.Answer, _ ids: [Submission.ID], _ one: ModelChoice, _ store: WorkbenchStore) async throws {
        try await WorkbenchModel.away {
            var batch = WorkbenchStore.Batch()
            batch.asked = ids.map { Asked($0, by: one.name, answer: answer) }
            try store.add(batch)
        }
    }
}
