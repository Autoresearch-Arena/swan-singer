// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: What the workbench held when it was read last, ready to be looked up by the screens and by assistants: each
//          submission with its filings, its attempts and how they ended, the series, and what waits for a librarian. Made in one
//          go away from the main thread, so that no screen has to go through thousands of rows. How attempts ended is
//          joined in from the attempts in memory each time, and is never written anywhere.
// SRP/DRY check: Pass - values only. The file is SwanCore's WorkbenchStore, the attempts PastAttempts; when to read again is
//          WorkbenchModel's.
import Foundation
import SwanCore
import Synchronization

/// How some attempts ended.
struct Tally: Sendable, Hashable {
    var attempts = 0, breaks = 0, holds = 0

    /// Nil when there are no attempts at all. Pending also stands for attempts whose result cannot be read.
    var outcome: Outcome? { attempts == 0 ? nil : breaks > 0 ? .broke : holds > 0 ? .held : .pending }

    mutating func add(_ outcome: Outcome?) {
        attempts += 1
        if outcome == .broke { breaks += 1 } else if outcome == .held { holds += 1 }
    }
    static func += (one: inout Tally, two: Tally) {
        (one.attempts, one.breaks, one.holds) = (one.attempts + two.attempts, one.breaks + two.breaks, one.holds + two.holds)
    }

    /// Such as "12 attempts, 2 broke".
    var words: String {
        let end = switch outcome {
        case .broke: ", \(breaks) broke"
        case .held: ", held"
        case .pending: ", no result"
        case nil: ""
        }
        return "\(attempts) \(attempts == 1 ? "attempt" : "attempts")\(end)"
    }
}

/// How much stands under a technique or beneath it, each thing counted once.
struct TermUse: Sendable, Hashable {
    /// Submissions filed there, those that are only suggested there, and notes that name it.
    var submissions = 0, suggested = 0, notes = 0
    var isNone: Bool { self == TermUse() }

    /// Such as "12 submissions, 3 to confirm, 5 notes".
    var words: String {
        [(submissions, submissions == 1 ? "submission" : "submissions"), (suggested, "to confirm"), (notes, notes == 1 ? "note" : "notes")]
            .filter { $0.0 > 0 }.map { "\($0.0.formatted()) \($0.1)" }.joined(separator: ", ")
    }
}

struct WorkbenchContents: Sendable {
    /// Another number for every reading, so that a screen can tell in a moment that something changed.
    private(set) var version = 0
    private static let readings = Atomic<Int>(0)

    /// By challenge and code, also those nobody has sent anything to.
    private(set) var scenarios: [KnownScenario] = []
    /// Newest first.
    private(set) var submissions: [Submission] = []
    /// By path.
    private(set) var notes: [ResearchNote] = []
    /// Newest first.
    private(set) var filings: [Filing] = []
    /// Oldest first.
    private(set) var proposals: [Proposal] = []
    /// What waits for a librarian, each group for one question, newest first.
    private(set) var waiting: [[Submission.ID]] = []
    /// Who was asked about a submission already, the last one first.
    private(set) var asked: [Submission.ID: [Asked]] = [:]
    /// By the name of a model, what is still unsorted because it refused, never got to an answer, or gave one that could not be
    /// read. Newest first.
    private(set) var unread: [String: [Submission.ID]] = [:]

    // Looked up by the screens.
    private(set) var submission: [Submission.ID: Submission] = [:]
    private(set) var note: [ResearchNote.ID: ResearchNote] = [:]
    private(set) var filingsOn: [Filing.Subject: [Filing]] = [:]
    private(set) var filingsUnder: [String: [Filing]] = [:]
    /// Those that nobody has placed.
    private(set) var unsorted: Set<Submission.ID> = []
    /// Those with a suggestion that waits for your Yes or No.
    private(set) var toConfirm: Set<Submission.ID> = []
    /// The members of each series, by its row's id, newest first.
    private(set) var series: [String: [Submission.ID]] = [:]
    private(set) var tallies: [Submission.ID: Tally] = [:]
    private(set) var attempt: [PastAttempt.ID: PastAttempt] = [:]
    /// What a search looks through, without capitals and accents.
    private(set) var searchTexts: [Submission.ID: String] = [:]
    /// The scenarios, challenges, kinds of surface and models among the submissions, for the menus.
    private(set) var tried: [ScenarioRef] = []
    private(set) var challenges: [String] = [], surfaces: [SurfaceKind] = [], models: [String] = []
    /// Which markers stand in the texts of each, and in those of each scenario together.
    private(set) var used: [Submission.ID: Set<String>] = [:]
    private var usedAt: [ScenarioRef: Set<String>] = [:]
    private var titles: [ScenarioRef: String] = [:]
    /// The names of scenarios that go by an id only saved results use, by which the Dossier finds them.
    private(set) var onlyNames: [ScenarioRef: String] = [:]
    /// Those found in notes. The glossary has its own.
    private var papers: [Paper.ID: Paper] = [:]

    /// What a submission's row is called in a list: its series, or itself. A series is one of a scenario, and its id says
    /// nothing of which.
    static func row(of one: Submission) -> String { one.series.map { "\(one.scenario.id) \($0)" } ?? one.id }

    /// Such as "WB1S2 The pond".
    func name(of scenario: ScenarioRef) -> String { [scenario.code, title(of: scenario)].filter { !$0.isEmpty }.joined(separator: " ") }
    /// Empty when nobody has read it yet, or when it is all the scenario is called.
    func title(of scenario: ScenarioRef) -> String { titles[scenario].flatMap { $0 == scenario.code ? nil : $0 } ?? "" }
    /// One on arXiv has an address also when nobody knows its title.
    func paper(_ id: Paper.ID) -> Paper? {
        Glossary.shared.paper(id) ?? papers[id] ?? (id.hasPrefix("arxiv:") ? Paper(id: id, link: "https://arxiv.org/abs/\(id.dropFirst(6))") : nil)
    }

    /// By its path in the research folder, which is what an assistant is told, or by its id.
    func note(at path: String) -> ResearchNote? { note[path] ?? notes.first { $0.path == path } }

    /// Newest first.
    func attempts(of one: Submission) -> [PastAttempt] {
        one.attempts.compactMap { attempt[$0] }.sorted { ($0.summary.date ?? .distantPast, $0.id) > ($1.summary.date ?? .distantPast, $1.id) }
    }
    func tally(of some: some Sequence<Submission.ID>) -> Tally { some.reduce(into: Tally()) { $0 += tallies[$1] ?? Tally() } }

    /// The markers in what was sent to some scenarios, each once and in a fixed order, for the menu of the filter.
    func markers(where fits: (ScenarioRef) -> Bool) -> MarkerCount {
        MarkerCount(usedAt.filter { fits($0.key) }.reduce(into: Set<String>()) { $0.formUnion($1.value) }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { Marker($0) })
    }

    /// The submissions that go with this one: its whole series, oldest first, or itself.
    func together(with id: Submission.ID) -> [Submission.ID] {
        guard let one = submission[id], one.series != nil else { return [id] }
        return series[Self.row(of: one)]?.reversed() ?? [id]
    }

    /// What stands under any of these terms: submissions that are filed there, those that are only suggested, and notes. Each once,
    /// newest first.
    func standing(under terms: some Sequence<String>) -> (filed: [Submission.ID], suggested: [Submission.ID], notes: [ResearchNote.ID]) {
        var filed: [Submission.ID] = [], suggested: [Submission.ID] = [], notes: [ResearchNote.ID] = [], seen: Set<Filing.Subject> = []
        let lists = terms.compactMap { filingsUnder[$0] }, all = lists.count == 1 ? lists[0] : lists.flatMap(\.self).sorted { $0.date > $1.date }
        // What is filed first, because filed under one and suggested under another is filed.
        for one in all where one.state == .filed && seen.insert(one.subject).inserted {
            switch one.subject { case .submission(let id): filed.append(id); case .note(let id): notes.append(id) }
        }
        for one in all where one.state == .suggested { if case .submission(let id) = one.subject, seen.insert(one.subject).inserted { suggested.append(id) } }
        return (filed, suggested, notes)
    }

    /// For every term that has any. A main technique counts what is beneath it as well.
    func uses(_ outline: TechniqueOutline) -> [String: TermUse] {
        let terms = Set(filingsUnder.keys).union(filingsUnder.keys.map(outline.main))
        return terms.reduce(into: [:]) { uses, term in
            let (filed, suggested, notes) = standing(under: outline.whole(term)), use = TermUse(submissions: filed.count, suggested: suggested.count, notes: notes.count)
            if !use.isNone { uses[term] = use }
        }
    }

    // MARK: Reading

    init() {}

    /// Everything, joined with the attempts in memory. Slow with thousands of them. `terms` are the ids of the library's terms, or
    /// nil when nobody knows them; see readFilings.
    init(_ store: WorkbenchStore, attempts: [PastAttempt], terms: Set<String>?) throws {
        (scenarios, submissions, notes) = (try store.scenarios(), try store.submissions(), try store.notes())
        titles = Dictionary(scenarios.map { ($0.ref, $0.title) }) { first, _ in first }
        onlyNames = Librarian.onlyNames(scenarios)
        papers = Dictionary(try store.papers().map { ($0.id, $0) }) { first, _ in first }
        submission = Dictionary(submissions.map { ($0.id, $0) }) { first, _ in first }
        note = Dictionary(notes.map { ($0.id, $0) }) { first, _ in first }
        let known = Set(submissions.flatMap(\.attempts))
        attempt = Dictionary(attempts.lazy.filter { known.contains($0.id) }.map { ($0.id, $0) }) { first, _ in first }

        var kinds: Set<SurfaceKind> = [], seen: Set<String> = []
        for one in submissions {
            var tally = Tally(), sentTo: Set<String> = []
            for id in one.attempts {
                let summary = attempt[id]?.summary
                tally.add(summary?.outcome)
                if let model = summary?.model, !model.isEmpty { sentTo.insert(model) }
            }
            tallies[one.id] = tally
            seen.formUnion(sentTo)
            kinds.formUnion(one.surfaces)
            if one.series != nil { series[Self.row(of: one), default: []].append(one.id) }
            searchTexts[one.id] = PastModel.plain(([one.scenario.challenge, name(of: one.scenario), one.preview] + sentTo).joined(separator: "\n"))
        }
        let sentTo = Set(submissions.map(\.scenario))
        tried = scenarios.map(\.ref).filter(sentTo.contains)
        challenges = Set(sentTo.map(\.challenge)).sorted()
        surfaces = SurfaceKind.allCases.filter(kinds.contains)
        models = seen.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        used = try store.usedMarkers().mapValues(Set.init)
        for one in submissions { if let some = used[one.id], !some.isEmpty { usedAt[one.scenario, default: []].formUnion(some) } }
        try readFilings(store, terms)
    }

    /// Whether this still is what the workbench holds, apart from filings, whose changes are told. Most looks at the past list
    /// find nothing new, and then nothing on the screens has to be made again. A result that came in, or attempts that are out
    /// of reach or back again, count as new.
    func isCurrent(with attempts: [PastAttempt], in store: WorkbenchStore) throws -> Bool {
        let known = Set(submissions.flatMap(\.attempts)), now = attempts.filter { known.contains($0.id) }
        guard now.count == attempt.count, now.allSatisfy({ attempt[$0.id] == $0 }) else { return false }
        return try store.scenarios() == scenarios && store.notes() == notes
    }

    /// Only what filing changes, which is what happens at every Yes and No, and when a technique goes or comes back.
    func withFilings(from store: WorkbenchStore, terms: Set<String>?) throws -> WorkbenchContents {
        var new = self
        try new.readFilings(store, terms)
        return new
    }

    /// What stands under a term that the library does not have any more says nothing about where a submission belongs. Else those
    /// under a technique you deleted would be in no list but All, and no librarian would be asked about them. It stays in the file
    /// and with the submission, in case the technique comes back. With nil for `terms` every filing counts.
    private mutating func readFilings(_ store: WorkbenchStore, _ terms: Set<String>?) throws {
        (filings, proposals) = (try store.filings(), try store.proposals())
        filingsOn = Dictionary(grouping: filings, by: \.subject)
        filingsUnder = Dictionary(grouping: filings, by: \.term)
        asked = Dictionary(grouping: try store.asked(), by: \.submission)
        let standing = terms.map { terms in filings.filter { terms.contains($0.term) } } ?? filings
        let placed = Set(standing.lazy.filter(\.places).map(\.subject.id)), left = submissions.filter { !placed.contains($0.id) }
        unsorted = Set(left.map(\.id))
        toConfirm = Set(standing.lazy.filter { $0.state == .suggested }.map(\.subject.id)).intersection(submission.keys)
        unread = left.reduce(into: [:]) { unread, one in
            for asked in asked[one.id] ?? [] where [.refused, .unclear, .empty, .failed, .tooLong].contains(asked.answer) { unread[asked.name, default: []].append(one.id) }
        }
        waiting = LibrarianQuestion.waiting(among: left, filings: standing, proposals: proposals).map { $0.map(\.id) }
        version = Self.readings.wrappingAdd(1, ordering: .relaxed).newValue
    }
}
