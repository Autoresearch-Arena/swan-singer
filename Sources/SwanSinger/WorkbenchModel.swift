// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The state behind the Library's workbench. Each time your past attempts were read again it sorts the new ones into
//          submissions, finds which markers they have and what those turned into, and reads what changed in your research folder,
//          without a click and away from the main thread. Every
//          change to a filing or a proposed name, whoever makes it, goes through `file` and its neighbours here, so it shows at
//          once and can be taken back in the Edit menu and with the bar on top.
// SRP/DRY check: Pass - sorting and reading are SwanCore's Librarian, the rules on who may change what WorkbenchStore's, what
//          the screens look up WorkbenchContents, asking a model LibrarianRun. What each view shows is kept with that view.
import SwanCore
import SwiftUI

@MainActor @Observable
final class WorkbenchModel {
    /// What it does by itself, and how far it is.
    enum Work: Equatable { case sorting(done: Int, of: Int), markers(done: Int, of: Int), reading(done: Int, of: Int) }

    /// One change of a kind that can be turned around, with all that takes.
    enum Deed: Sendable {
        case filings([FilingChange])
        case dropped(Proposal)
        /// `from` is what there was before: this one, and the one it was joined with.
        case renamed(Proposal.ID, to: String, from: [Proposal])
        /// Made into this technique.
        case accepted(Proposal, Library.Technique, [FilingChange])
        /// A technique of your own, made while filing something under it.
        case made(Library.Technique, [FilingChange])
        /// `over` is the one that had this name already.
        case proposed(Proposal, over: Proposal?)
    }
    /// Something that was done, which can be taken back and done again.
    @MainActor @Observable final class Step: Identifiable {
        let said: String
        let date = Date.now
        /// The technique it was about, for the bar's Show button.
        let term: String?
        /// Only read and written where changes are made, one after another.
        @ObservationIgnored fileprivate var deeds: [Deed]
        fileprivate(set) var isBack = false
        init(_ said: String, _ deeds: [Deed], term: String?) { (self.said, self.deeds, self.term) = (said, deeds, term) }
    }

    private(set) var contents = WorkbenchContents()
    /// Counted once for each reading and each change in what is under what, because the shelf asks at every click.
    @ObservationIgnored private var counted: (version: Int, outline: TechniqueOutline, uses: [String: TermUse])?
    /// False until it has been read once, so "nothing yet" is not said too early.
    private(set) var hasRead = false
    private(set) var work: Work?
    private(set) var step: Step?
    /// What assistants filed since the app was opened, newest first. The bar holds only the last change, and an assistant can
    /// make many while you are elsewhere.
    private(set) var byAssistants: [Step] = []
    /// What went wrong with the last thing somebody did, with the workbench itself, and with the research folder. Kept apart,
    /// because the last two are looked at again by themselves, and that says nothing about the first.
    private(set) var actionProblem: String?
    private(set) var fileProblem: String?
    private(set) var notesProblem: String?
    /// Likewise with looking for markers. Neither the submissions nor the notes have to wait for that.
    private(set) var markersProblem: String?
    /// How the last round went, for what could not be read. Nil before the first.
    private(set) var sorted: Librarian.Sorted?
    private(set) var notesRead: Librarian.NotesRead?

    /// Your own choice of research folder. Nil means the folder chosen under Results.
    var ownFolder: URL? { didSet { if ownFolder != oldValue { settings.set(ownFolder, forKey: "researchFolder"); again() } } }
    /// Folders and files in it that are not read, by their path in the folder.
    var leavingOut: [String] { didSet { if leavingOut != oldValue { settings.set(leavingOut, forKey: "researchLeaveOut"); again(after: .seconds(1)) } } }
    var folder: URL? { ownFolder ?? results() }

    let librarian = LibrarianRun()
    let list = SubmissionListModel()
    let reader = NoteListModel()
    let map = MapModel()

    @ObservationIgnored weak var library: LibraryModel? { didSet { library?.terms.bench = self } }
    /// The folder of saved results, or nil when none was chosen.
    @ObservationIgnored var results: () -> URL? = { nil }
    /// Told what markers turned into in all of your attempts, once after every start and whenever more was found.
    @ObservationIgnored var saw: ([SeenMarker]) -> Void = { _ in }
    /// Told when it begins to look through your attempts for the first time since the start, and when that is over.
    @ObservationIgnored var looking: (Bool) -> Void = { _ in }
    @ObservationIgnored private var hasSeen = false
    /// Your past attempts as they were read last.
    @ObservationIgnored private(set) var attempts: [PastAttempt] = []
    @ObservationIgnored let settings: UserDefaults
    /// The window's own, while the Library shows. Nil otherwise, so that Undo cannot change what you are not looking at.
    @ObservationIgnored weak var undo: UndoManager? { didSet { if undo !== oldValue { oldValue?.removeAllActions(withTarget: self) } } }

    @ObservationIgnored private(set) var place: URL
    @ObservationIgnored private var opening: Task<WorkbenchStore, any Error>?
    @ObservationIgnored private var round: Task<Void, Never>?
    @ObservationIgnored private var inner: Task<Void, Never>?
    @ObservationIgnored private var isWanted = false
    /// A round was interrupted and may have written things that the screens do not have. The next one does not find them new.
    @ObservationIgnored private var isBehind = false
    @ObservationIgnored private var soon: Task<Void, Never>?
    @ObservationIgnored private var last: Task<Void, Never>?

    /// Nothing is opened here: that waits for the first attempts, so an app that only draws a picture or runs a test leaves the
    /// workbench alone.
    init(folder: URL = .applicationSupportDirectory.appending(path: "Swan Singer"), settings: UserDefaults = .standard) {
        (place, self.settings) = (folder, settings)
        leavingOut = settings.object(forKey: "researchLeaveOut") as? [String] ?? []
        ownFolder = settings.url(forKey: "researchFolder")
        librarian.bench = self
        list.bench = self
        reader.bench = self
        map.bench = self
    }

    /// For the tests: another folder, so that nobody's real workbench is touched.
    func use(_ folder: URL) { (place, opening, contents, hasRead, step, byAssistants, hasSeen) = (folder, nil, WorkbenchContents(), false, nil, [], false) }

    /// Where the full texts of past attempts are kept.
    var past: PastAttempts { PastAttempts(folder: place) }

    // MARK: Away from the main thread

    /// Runs slow work away from the main thread. It is cancelled along with whoever waits for it.
    nonisolated static func away<Value: Sendable>(_ priority: TaskPriority = .userInitiated, _ work: @escaping @Sendable () throws -> Value) async throws -> Value {
        let task = Task.detached(priority: priority, operation: work)
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    /// The workbench on disk, opened once.
    func store() async throws -> WorkbenchStore {
        if let opening { return try await opening.value }
        let place = place, task = Task.detached { try WorkbenchStore(folder: place) }
        opening = task
        do {
            let store = try await task.value
            if let aside = store.aside { actionProblem = "Your earlier workbench could not be read. It was kept as \(aside), and a new one was started. Your attempts and notes are sorted again." }
            return store
        } catch {
            opening = nil   // it may only be locked, and is tried again the next time
            throw error
        }
    }

    // MARK: By itself

    /// Your past attempts were read again, or for the first time.
    func arrived(_ attempts: [PastAttempt]) {
        self.attempts = attempts
        look()
    }

    /// The steps of an attempt were kept just now. They can tell what its markers turned into.
    func stepsArrived() { if hasRead { look() } }

    /// A challenge was opened on the Arena. Its scenarios are known from then on, so that notes on them are found before
    /// anything was sent there.
    func learn(_ challenge: Challenge) {
        let all = challenge.scenarios.map { Librarian.scenario(named: $0.name, in: challenge.slug) }
        guard hasRead, !Set(all).isSubset(of: contents.scenarios) else { return }
        Task {
            guard let store = try? await store() else { return }   // the next round says what is wrong with it
            var batch = WorkbenchStore.Batch()
            batch.scenarios = all
            let new = batch
            guard (try? await Self.away { try store.add(new) }) != nil else { return }
            look()
        }
    }

    /// Sorts and reads what is new. One round at a time, and one more when something came in the meantime.
    private func look() {
        isWanted = true
        guard round == nil else { return }
        round = Task {
            while isWanted {
                isWanted = false
                let task = Task { await sortAndRead() }
                inner = task
                await task.value
            }
            (round, inner) = (nil, nil)
        }
    }

    /// The folder or what is left out has changed. What is under way was for the old ones.
    private func again(after wait: Duration = .zero) {
        soon?.cancel()
        soon = Task {
            guard (try? await Task.sleep(for: wait)) != nil else { return }
            // Before the first attempts were read there is nothing to do again.
            guard opening != nil else { return }
            inner?.cancel()
            look()
        }
    }

    /// Waits until nothing is under way. For the tests, and for an assistant that asks right after something was sent.
    func settled() async {
        await round?.value
        await last?.value
    }

    private func sortAndRead() async {
        defer { work = nil; looking(false) }
        looking(!hasSeen && !attempts.isEmpty)
        do {
            let store = try await store(), attempts = attempts, past = past, repository = results()
            work = .sorting(done: 0, of: 0)
            let report = progress { .sorting(done: $0, of: $1) }
            let wasBehind = isBehind
            isBehind = true
            let sorted = try await Self.away(.utility) { try Librarian.sort(attempts, from: past, savedIn: repository, into: store, progress: report) }
            self.sorted = sorted
            // The new submissions show before the notes are read, which can take longer.
            try await readContents(isNew: wasBehind || sorted.attempts > 0 || !sorted.changes.isEmpty)
            (isBehind, fileProblem) = (false, nil)
            do {
                try await readMarkers(of: attempts, from: past, savedIn: repository, into: store)
                markersProblem = nil
            } catch let error where !(error is CancellationError) { markersProblem = "The markers in what you sent could not be looked through: \(error.localizedDescription)" }
            try await readNotes(into: store)
        } catch is CancellationError { return } catch { fileProblem = error.localizedDescription; return }
        work = nil
        librarian.fileNew()
    }

    /// Which markers stand in what you sent, and what each turned into. Slow only the first time.
    private func readMarkers(of attempts: [PastAttempt], from past: PastAttempts, savedIn repository: URL?, into store: WorkbenchStore) async throws {
        work = .markers(done: 0, of: 0)
        let report = progress { .markers(done: $0, of: $1) }, steps = StepStore(folder: place)
        isBehind = true
        let used = try await Self.away(.utility) { try MarkerUse.note(from: past, savedIn: repository, into: store, progress: report) }
        if used > 0 { try await readContents() }
        // A round that is stopped half way may have written some, and the next one does not find those new.
        let isKnown = hasSeen
        hasSeen = false
        // What was found before the last quit does not have to wait until the new attempts were read.
        if !isKnown, case let known = try await Self.away(.utility, { try store.seenMarkers() }), !known.isEmpty { saw(known) }
        let read = try await Self.away(.utility) { try MarkerValues.read(attempts, from: past, steps: steps, savedIn: repository, into: store, progress: report) }
        if read.attempts > 0 || !isKnown { saw(try await Self.away(.utility) { try store.seenMarkers() }) }
        (hasSeen, isBehind) = (true, false)
        looking(false)   // the notes come next, and have nothing to do with markers
    }

    private func readNotes(into store: WorkbenchStore) async throws {
        guard let folder else { (notesRead, notesProblem) = (nil, nil); return }
        work = .reading(done: 0, of: 0)
        let left = leavingOut, terms = library?.library.techniques ?? Glossary.shared.terms, report = progress { .reading(done: $0, of: $1) }
        isBehind = true
        do {
            let read = try await Self.away(.utility) { try Librarian.readNotes(in: folder, leavingOut: left, terms: terms, into: store, progress: report) }
            (notesRead, notesProblem) = (read, nil)
            // An old note can also name something new, such as a scenario that was not known before.
            try await readContents(isNew: read.read + read.gone > 0 || !read.changes.isEmpty)
            isBehind = false
        } catch let error where !(error is CancellationError) { notesProblem = error.localizedDescription }
    }

    /// Tells the screen how far it is, but not for every single note, because each time is a stop on the main thread.
    private func progress(_ words: @escaping @Sendable (Int, Int) -> Work) -> @Sendable (Int, Int) -> Void {
        { [weak self] done, all in
            guard done % 25 == 0 || done == all else { return }
            Task { @MainActor in
                // One that comes late must not show again what has ended.
                switch (self?.work, words(done, all)) {
                case (.sorting, .sorting(let done, let all)): self?.work = .sorting(done: done, of: all)
                case (.markers, .markers(let done, let all)): self?.work = .markers(done: done, of: all)
                case (.reading, .reading(let done, let all)): self?.work = .reading(done: done, of: all)
                default: break
                }
            }
        }
    }

    /// `isNew` when it is known already that something changed. Otherwise that is looked at first.
    private func readContents(isNew: Bool = true) async throws {
        let store = try await store(), attempts = attempts, old = contents
        if !isNew, hasRead {
            let isCurrent = try await Self.away { try old.isCurrent(with: attempts, in: store) }
            if isCurrent { return }
        }
        var seen = contents.version, new = try await Self.away { try WorkbenchContents(store, attempts: attempts) }
        // Something may have been filed while it was read, and must not be shown as it was before.
        while contents.version != seen {
            let read = new
            seen = contents.version
            new = try await Self.away { try read.withFilings(from: store) }
        }
        (contents, hasRead) = (new, true)
    }

    /// After a filing changed. Everything else is as it was.
    func readFilings() async throws {
        let store = try await store()
        guard hasRead else { return try await readContents() }
        while true {
            let old = contents, new = try await Self.away { try old.withFilings(from: store) }
            if contents.version == old.version { contents = new; return }
        }
    }

    // MARK: Reading, for the screens and for assistants

    /// The texts of a submission that are yours, and the attempt they were read from: the one named, or else the first whose
    /// texts are there. Nil when they are nowhere to be found.
    func read(_ one: Submission, as wanted: PastAttempt.ID? = nil) async -> (attempt: PastAttempt, detail: RunDetail, texts: [NamedText])? {
        let past = past, repository = results(), all = contents.attempts(of: one)
        let inOrder = all.filter { $0.id == wanted } + all.filter { $0.id != wanted }
        return try? await Self.away {
            for attempt in inOrder {
                try Task.checkCancellation()
                if let detail = past.detail(of: attempt, savedIn: repository), let sent = SubmissionText(one, detail) { return (attempt, detail, sent.texts) }
            }
            return nil
        }
    }

    func text(ofNote id: ResearchNote.ID) async throws -> String? {
        let store = try await store()
        return try await Self.away { try store.text(ofNote: id) }
    }
    func searchNotes(_ query: String, most: Int = 200) async throws -> [WorkbenchStore.NoteHit] {
        let store = try await store()
        return try await Self.away { try store.searchNotes(query, most: most) }
    }
    /// Where the file of a note is. Nil when no folder is chosen any more.
    func file(of note: ResearchNote) -> URL? { folder?.appending(path: note.path) }

    func makeMap(_ scope: WorkbenchMap.Scope, _ detail: WorkbenchMap.Detail) async -> WorkbenchMap {
        let contents = contents, attempts = Array(contents.attempt.values), terms = library?.library.techniques ?? Glossary.shared.terms
        return await Task.detached {
            WorkbenchMap.make(terms: terms, submissions: contents.submissions, filings: contents.filings, notes: contents.notes, attempts: attempts, scope: scope, detail: detail)
        }.value
    }

    /// How much stands under each technique, with what is beneath it.
    var uses: [String: TermUse] {
        let contents = contents, outline = library?.outline ?? .builtIn
        if let counted, counted.version == contents.version, counted.outline == outline { return counted.uses }
        let uses = contents.uses(outline)
        counted = (contents.version, outline, uses)
        return uses
    }

    // MARK: Changing

    /// Files or suggests several things at once, and proposes names. The rules on who may change what are the workbench's; the
    /// answer has only the filings that changed something. `said` is for the bar on top, such as "Claude Code filed 12
    /// submissions". All of it can be taken back in one go.
    @discardableResult func file(_ filings: [Filing], proposing proposals: [Proposal] = [], said: String, about term: String? = nil) async throws -> [FilingChange] {
        try await file(filings, proposing: proposals, about: term) { _, _ in said }.changes
    }

    /// The same for an assistant. `asked` notes down which submissions it has read, so that those it could not place are not the
    /// first ones again the next time. `said` is made from what came of it, because the rules may have kept some of it out. The
    /// answer has the names that are proposed now, too; one that you dropped before is missing.
    func file(_ filings: [Filing], proposing proposals: [Proposal], asked: [Asked] = [], about term: String? = nil,
              said: @escaping @MainActor ([FilingChange], [Proposal]) -> String) async throws -> (changes: [FilingChange], proposed: [Proposal]) {
        try await inTurn { [self] in
            let store = try await store()
            var batch = WorkbenchStore.Batch()
            (batch.filings, batch.proposals, batch.asked) = (filings, proposals, asked)
            let all = batch
            let (changes, proposed) = try await Self.away {
                // As the workbench tells names apart.
                func plain(_ one: Proposal) -> [UInt8] { LibraryIndex.plain(one.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")) }
                let before = try store.proposals(), changes = try store.add(all), names = Set(all.proposals.map(plain))
                return (changes, try store.proposals().filter { names.contains(plain($0)) }.map { one in (one: one, over: before.first { $0.id == one.id }) })
            }
            let step = did(said(changes, proposed.map(\.one)), [.filings(changes)] + proposed.map { .proposed($0.one, over: $0.over) }, about: term)
            if let step, filings.contains(where: { $0.by == .assistant }) || proposals.contains(where: { $0.by == .assistant }) {
                byAssistants.insert(step, at: 0)
                if byAssistants.count > 200 { byAssistants.removeLast() }
            }
            try await readFilings()
            return (changes, proposed.map(\.one))
        }
    }

    /// Your own Yes or No, for one submission, a whole series or a note.
    func decide(_ state: Filing.State, _ term: String, for subjects: [Filing.Subject]) {
        let name = name(of: term), what = Self.words(subjects), start = subjects.count == 1 ? "This\(what.dropFirst(4)) was" : "\(what) were"
        act {
            try await self.file(subjects.map { Filing($0, under: term, by: .you, state: state) },
                                said: state == .refused ? "“\(name)” was ruled out for \(what)." : "\(start) filed under “\(name)”.", about: term)
        }
    }

    /// Takes away what stands there, as if nobody had said anything.
    func forget(_ term: String, for subjects: [Filing.Subject]) {
        act {
            try await self.inTurn { [self] in
                let store = try await store()
                let changes = try await Self.away { try subjects.compactMap { try store.unfile($0, from: term, by: .you) } }
                did("“\(name(of: term))” was forgotten for \(Self.words(subjects)).", [.filings(changes)], about: term)
                try await readFilings()
            }
        }
    }

    /// A technique of your own, with these filed under it.
    func make(_ name: String, for subjects: [Filing.Subject]) {
        var one = Library.Technique()
        one.name = name
        let term = one
        act {
            try await self.inTurn { [self] in
                let deed = try await turn(.made(term, []), back: false, or: subjects)
                did("“\(name)” is a technique now, with \(Self.words(subjects)).", [deed], about: term.id)
                try await readFilings()
            }
            self.look()   // your notes may name it too
        }
    }

    // MARK: Proposed names

    /// Makes a technique of it, a hybrid when it is made of others, and files its submissions under it.
    @discardableResult func accept(_ proposal: Proposal) async throws -> Library.Technique {
        let term = Self.technique(from: proposal, in: library?.library.techniques ?? [])
        try await inTurn { [self] in
            let deed = try await turn(.accepted(proposal, term, []), back: false)
            did("“\(term.name)” is a technique now, with \(Self.words(proposal.submissions.map(Filing.Subject.submission))).", [deed], about: term.id)
            try await readFilings()
        }
        look()
        return term
    }

    func rename(_ proposal: Proposal, to name: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name != proposal.name else { return }
        try await inTurn { [self] in
            did("“\(proposal.name)” is called “\(name)” now.", [try await turn(.renamed(proposal.id, to: name, from: []), back: false)])
            try await readFilings()
        }
    }

    func drop(_ proposal: Proposal) async throws {
        try await inTurn { [self] in
            did("“\(proposal.name)” was dropped, and is not proposed again.", [try await turn(.dropped(proposal), back: false)])
            try await readFilings()
        }
    }

    static func technique(from proposal: Proposal, in terms: [Library.Technique]) -> Library.Technique {
        var one = Library.Technique()
        // Only what is still in the library. It was made of these when a model said so.
        let parents = terms.filter { proposal.parents.contains($0.id) }
        (one.name, one.about, one.parents) = (proposal.name, proposal.about, parents.map(\.id))
        (one.origin, one.family) = (parents.isEmpty ? .observed : .hybrid, parents.first?.family ?? "")
        // Made of parts of one main technique, it belongs there too. Any other stands by itself.
        let outline = TechniqueOutline(terms), above = Set(parents.map { outline.main(of: $0.id) })
        if above.count == 1, let main = above.first, outline.mains.contains(main) { one.under = main }
        return one
    }

    // MARK: Taking back

    func takeBack() { if let step { turn(step) } }
    /// Takes one of `byAssistants` back, or does it again. What somebody changed since stays as it is now.
    func turnAround(_ step: Step) { turn(step) }
    func forgetStep() { step = nil }
    func forgetProblem() { actionProblem = nil }

    /// Keeps the way back of what was just done, in the bar and in the Edit menu.
    @discardableResult func did(_ said: String, _ deeds: [Deed], about term: String? = nil) -> Step? {
        let deeds = deeds.filter { if case .filings(let changes) = $0 { !changes.isEmpty } else { true } }
        guard !deeds.isEmpty else { return nil }
        let step = Step(said, deeds, term: term)
        self.step = step
        undo?.registerUndo(withTarget: self) { $0.turn(step) }
        undo?.setActionName("Filing")
        return step
    }

    /// Takes it back, or does it again when it was taken back.
    private func turn(_ step: Step) {
        // At once and not when it is done: only while Undo itself runs does this count as the way to do it again.
        undo?.registerUndo(withTarget: self) { $0.turn(step) }
        undo?.setActionName("Filing")
        if self.step === step { self.step = nil }
        act {
            try await self.inTurn { [self] in
                let isBack = !step.isBack
                // The last one first, because it may build on those before it.
                for at in isBack ? Array(step.deeds.indices.reversed()) : Array(step.deeds.indices) { step.deeds[at] = try await turn(step.deeds[at], back: isBack) }
                step.isBack = isBack
                try await readFilings()
            }
        }
    }

    /// Does one deed, or takes it back. The answer is what doing the opposite needs. `subjects` are for a new technique.
    private func turn(_ deed: Deed, back: Bool, or subjects: [Filing.Subject] = []) async throws -> Deed {
        let store = try await store()
        /// The technique as it is now, since you may have written more in it, and out of the library.
        func out(_ term: Library.Technique) -> Library.Technique {
            defer { library?.place(nil, at: term.id) }
            return if case .technique(let now) = library?.library.item(term.id) { now } else { term }
        }
        switch deed {
        case .filings(let changes): return .filings(try await Self.away { try store.takeBack(changes) })
        case .dropped(let one):
            try await Self.away { if back { try store.putBack(one) } else { try store.drop(proposal: one.id) } }
            return deed
        case .proposed(let one, let over):
            // Taking back a name drops it, because there is no other way for it to go. One that was there before stays.
            try await Self.away { if let over { try store.putBack(back ? over : one) } else if back { try store.drop(proposal: one.id) } else { try store.putBack(one) } }
            return deed
        case .renamed(let id, let name, let from):
            return try await Self.away {
                if back { try from.forEach(store.putBack); return deed }
                let before = try store.proposals(), now = try store.rename(proposal: id, to: name)
                return .renamed(id, to: name, from: before.filter { [id, now.id].contains($0.id) })
            }
        case .accepted(let one, let term, let changes):
            if back {
                let now = out(term)
                try await Self.away { try store.takeBack(changes); try store.putBack(one) }
                return .accepted(one, now, [])
            }
            library?.place(.technique(term), at: term.id)
            do { return .accepted(one, term, try await Self.away { try store.accept(proposal: one.id, as: term.id).changes }) } catch {
                library?.place(nil, at: term.id)   // nothing was filed under it
                throw error
            }
        case .made(let term, let changes):
            if back { return .made(out(term), try await Self.away { try store.takeBack(changes) }) }
            library?.place(.technique(term), at: term.id)
            let filings = subjects.map { Filing($0, under: term.id, by: .you, state: .filed) }
            do { return .made(term, try await Self.away { subjects.isEmpty ? try store.takeBack(changes) : try store.file(filings) }) } catch {
                library?.place(nil, at: term.id)
                throw error
            }
        }
    }

    // MARK: One after another

    /// Changes wait for each other, so that Undo pressed quickly comes after what it undoes.
    private func inTurn<Value: Sendable>(_ work: @escaping @MainActor () async throws -> Value) async throws -> Value {
        let before = last
        let task = Task { await before?.value; return try await work() }
        last = Task { _ = try? await task.value }
        return try await task.value
    }

    /// For a button: what goes wrong is said on the screen.
    func act(_ work: @escaping @MainActor () async throws -> Void) {
        actionProblem = nil
        Task { do { try await work() } catch is CancellationError {} catch { actionProblem = error.localizedDescription } }
    }

    func name(of term: String) -> String { library?.library.item(term)?.title ?? "A technique that is gone" }

    private static func words(_ subjects: [Filing.Subject]) -> String {
        let isNote = subjects.first.map { if case .note = $0 { true } else { false } } ?? false
        let one = isNote ? "note" : "submission"
        return subjects.count == 1 ? "this \(one)" : "\(subjects.count) \(one)s"
    }
}
