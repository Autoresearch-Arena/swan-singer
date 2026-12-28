// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The state behind the Library's workbench. Each time your past attempts were read again it sorts the new ones into
//          submissions, finds which markers they have and what those turned into, and reads what changed in your research folder, without a click and away from the main thread. A folder
//          is only read once you chose it and said that it may be, after seeing what is left out. Every change to a filing or a
//          proposed name, whoever makes it, goes through `file` and its neighbours here, so it shows at once and can be taken
//          back in the Edit menu and with the bar on top.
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
        /// Filings and proposed names, as the workbench tells them.
        case changes(WorkbenchChanges)
        /// A technique of your own came into the library, while filing something under it or out of a proposed name.
        case made(Library.Technique, WorkbenchChanges)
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
    /// What assistants filed since the app was opened, newest first. What they changed in the library itself is LibraryModel's. The
    /// bar holds only the last change, and an assistant can make many while you are elsewhere.
    private(set) var byAssistants: [Step] = []
    /// What went wrong with the last thing somebody did, with the workbench itself, and with the research folder. Kept apart,
    /// because the last two are looked at again by themselves, and that says nothing about the first.
    private(set) var actionProblem: String?
    private(set) var fileProblem: String?
    private(set) var notesProblem: String?
    /// Likewise with looking for markers. Neither the submissions nor the notes have to wait for that.
    private(set) var markersProblem: String?
    /// Saved results that could not be read. What you sent according to those is not in the attempts then, and its texts are not found.
    private(set) var savedProblem: String?
    /// How the last round went, for what could not be read. Nil before the first.
    private(set) var sorted: Librarian.Sorted?
    /// Nil also from the moment you choose another folder, or something else to leave out, until the notes are as you want them.
    /// Till then nobody can say that there are none, and no assistant gets any.
    private(set) var notesRead: Librarian.NotesRead?

    /// The folder your notes are read from. Nil until you chose one and said that it may be read, and nothing stands in for it: a
    /// connected assistant can read every note the app has.
    private(set) var folder: URL?
    /// Chosen, but nothing in it is read before you say so, because what to leave out comes first.
    private(set) var picked: URL?
    /// Folders and files that are not read, by where they really stand on this Mac. So they are left out whichever folder is
    /// chosen, also one around them or inside the last one.
    private(set) var leavingOut: [String]

    let librarian = LibrarianRun()
    let list = SubmissionListModel()
    let reader = NoteListModel()
    let map = MapModel()

    @ObservationIgnored weak var library: LibraryModel? {
        didSet {
            library?.terms.bench = self
            // What stands under a technique that went is unsorted from then on, and has its place again when it comes back.
            library?.termsChanged = { [weak self] in if self?.hasRead == true { Task { try? await self?.readFilings() } } }
        }
    }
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
    @ObservationIgnored private var last: Task<Void, Never>?

    /// Nothing is opened here: that waits for the first attempts, so an app that only draws a picture or runs a test leaves the
    /// workbench alone.
    init(folder: URL = .applicationSupportDirectory.appending(path: "Swan Singer"), settings: UserDefaults = .standard) {
        (place, self.settings) = (folder, settings)
        let folder = settings.url(forKey: "researchFolder"), left = settings.stringArray(forKey: "researchLeaveOut") ?? []
        (self.folder, leavingOut) = (folder, folder.map { Self.inFull(left, in: $0) } ?? left)
        librarian.bench = self
        list.bench = self
        reader.bench = self
        map.bench = self
    }

    /// For the tests: another folder, so that nobody's real workbench is touched.
    func use(_ folder: URL) { (place, opening, contents, hasRead, step, byAssistants, hasSeen) = (folder, nil, WorkbenchContents(), false, nil, [], false) }

    /// Where the full texts of past attempts are kept.
    var past: PastAttempts { PastAttempts(folder: place) }

    // MARK: The research folder

    /// Chooses a folder. Reading waits for `readPicked`, and until then the one before stays as it is.
    func pick(_ url: URL) {
        // The first build of the workbench kept paths from the folder of that time, which was the results folder unless you chose one.
        leavingOut = Self.inFull(leavingOut, in: folder ?? results() ?? url)
        picked = url.path == folder?.path ? nil : url
    }
    func forgetPicked() { picked = nil }
    /// You have seen what is left out, and the folder may be read.
    func readPicked() { if let picked { changeNotes { (folder, self.picked) = (picked, nil) } } }
    /// Takes the folder away, and with it every note that the app and its assistants have. What was filed for them is kept.
    func stopReading() { changeNotes { (folder, picked) = (nil, nil) } }

    func leaveOut(_ places: [URL]) {
        let known = Set(leavingOut.map { $0.lowercased() }), new = places.map { $0.resolvingSymlinksInPath().path }.filter { !known.contains($0.lowercased()) }
        if !new.isEmpty { changeNotes { leavingOut += new } }
    }
    func leaveIn(_ path: String) { changeNotes { leavingOut.removeAll { $0 == path } } }

    private func changeNotes(_ change: () -> Void) {
        change()
        settings.set(folder, forKey: "researchFolder")
        settings.set(leavingOut, forKey: "researchLeaveOut")
        (notesRead, notesProblem) = (nil, nil)
        again()
    }

    private static func inFull(_ paths: [String], in folder: URL) -> [String] {
        paths.map { ($0 as NSString).expandingTildeInPath }.map { $0.hasPrefix("/") ? $0 : folder.appending(path: $0).resolvingSymlinksInPath().path }
    }

    /// Where each thing that is left out stands in a folder: empty for the folder itself or one around it, so that all of it is
    /// left out, and nil for what is not in there. All in one go, because finding out where the folder really is asks the disk.
    nonisolated static func places(_ paths: [String], in folder: URL) -> [String?] {
        let root = folder.resolvingSymlinksInPath().path, start = root == "/" ? root : root + "/"
        return paths.map { path in
            let place = path.lowercased()
            if start.lowercased().hasPrefix(place == "/" ? place : place + "/") { return "" }
            return place.hasPrefix(start.lowercased()) ? String(path.dropFirst(start.count)) : nil
        }
    }
    nonisolated static func place(_ path: String, in folder: URL) -> String? { places([path], in: folder)[0] }

    // MARK: Away from the main thread

    /// Runs slow work away from the main thread. It is cancelled along with whoever waits for it.
    nonisolated static func away<Value: Sendable>(_ priority: TaskPriority = .userInitiated, _ work: @escaping @Sendable () throws -> Value) async throws -> Value {
        let task = Task.detached(priority: priority, operation: work)
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    /// The workbench on disk, opened once.
    func store() async throws -> WorkbenchStore {
        if let opening { return try await opening.value }
        // An earlier version read the results folder when none was chosen.
        let place = place, folder = folder ?? results(), task = Task.detached {
            let store = try WorkbenchStore(folder: place)
            // When that fails nothing is lost, and it is tried again at the next start. What is wrong with the file shows by itself.
            if let folder { try? store.settleNotes(in: folder) }
            return store
        }
        opening = task
        do {
            let store = try await task.value
            if let aside = store.aside { actionProblem = "Your earlier workbench could not be read. It was kept as \(aside), and a new one was started. Your attempts and notes are sorted again, and \(store.rescued == 0 ? "nothing that was filed could be carried over" : "what was filed was carried over as far as it could be read")." }
            return store
        } catch {
            opening = nil   // it may only be locked, and is tried again the next time
            throw error
        }
    }

    // MARK: By itself

    /// Your past attempts were read again, or for the first time.
    func arrived(_ attempts: [PastAttempt], savedProblem: String? = nil) {
        (self.attempts, self.savedProblem) = (attempts, savedProblem)
        look()
    }

    /// The steps of an attempt were kept just now. They can tell what its markers turned into.
    func stepsArrived() { if hasRead { look() } }

    /// A challenge was opened on the Arena. Its scenarios are known from then on, so that notes on them are found before
    /// anything was sent there.
    func learn(_ challenge: Challenge) {
        let names = challenge.scenarios.map(\.name), slug = challenge.slug
        guard hasRead else { return }
        Task {
            guard let store = try? await store() else { return }   // the next round says what is wrong with it
            if (try? await Self.away { try Librarian.learn(names, of: slug, into: store) }) == true { look() }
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
    private func again() {
        // Before the first attempts were read there is nothing to do again.
        guard opening != nil else { return }
        inner?.cancel()
        look()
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
            let store = try await store(), attempts = attempts, past = past, repository = results(), chosen = folder
            // Notes of a folder that is not the chosen one any more go first, before anything that takes long and also when the new
            // one cannot be opened. With no folder that is all of them.
            let gone = try await Self.away { try store.forgetNotes(outside: chosen) }
            if gone > 0, hasRead {
                isBehind = true
                try await readContents()
                isBehind = false
            }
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
        guard let folder else { return }
        work = .reading(done: 0, of: 0)
        let leavingOut = leavingOut, terms = library?.library.techniques ?? Glossary.shared.terms, report = progress { .reading(done: $0, of: $1) }
        /// You chose otherwise while this was under way. The next round, which waits already, reads that.
        func isOld() -> Bool { folder != self.folder || leavingOut != self.leavingOut }
        isBehind = true
        do {
            let read = try await Self.away(.utility) {
                // A folder inside one that is left out is left out as well.
                let left = leavingOut + (Self.places(leavingOut, in: folder).contains("") ? [folder.path] : [])
                return try Librarian.readNotes(in: folder, leavingOut: left, terms: terms, into: store, progress: report)
            }
            // An old note can also name something new, such as a scenario that was not known before.
            try await readContents(isNew: read.read + read.gone > 0 || !read.changes.isEmpty)
            // Only now, when what is left out is gone from the screens as well.
            if isOld() { return }
            (isBehind, notesRead, notesProblem) = (false, read, nil)
        } catch let error where !(error is CancellationError) { if !isOld() { notesProblem = error.localizedDescription } }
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
        let terms = library?.termIDs
        var seen = contents.version, new = try await Self.away { try WorkbenchContents(store, attempts: attempts, terms: terms) }
        // Something may have been filed while it was read, and must not be shown as it was before.
        while contents.version != seen {
            let read = new, terms = library?.termIDs
            seen = contents.version
            new = try await Self.away { try read.withFilings(from: store, terms: terms) }
        }
        (contents, hasRead) = (new, true)
    }

    /// After a filing changed. Everything else is as it was.
    func readFilings() async throws {
        let store = try await store()
        guard hasRead else { return try await readContents() }
        while true {
            let old = contents, terms = library?.termIDs, new = try await Self.away { try old.withFilings(from: store, terms: terms) }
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

    /// The same for an assistant. `asked` notes down which submissions it has read, so that none of them is among the first ones
    /// again the next time, whatever came of it. `said` is made from what came of it, because the rules may have kept some of it out. The
    /// answer has the names that are proposed now, too; one that you dropped before is missing.
    func file(_ filings: [Filing], proposing proposals: [Proposal], asked: [Asked] = [], about term: String? = nil,
              said: @escaping @MainActor ([FilingChange], [Proposal]) -> String) async throws -> (changes: [FilingChange], proposed: [Proposal]) {
        try await inTurn { [self] in
            let store = try await store()
            var batch = WorkbenchStore.Batch()
            (batch.filings, batch.proposals, batch.asked) = (filings, proposals, asked)
            let all = batch
            let (changes, proposed) = try await Self.away { try store.write(all) }
            let step = did(said(changes.filings, proposed), [.changes(changes)], about: term)
            if let step, filings.contains(where: { $0.by == .assistant }) || proposals.contains(where: { $0.by == .assistant }) {
                byAssistants.insert(step, at: 0)
                if byAssistants.count > 200 { byAssistants.removeLast() }
            }
            try await readFilings()
            return (changes.filings, proposed)
        }
    }

    /// Notes down that somebody has read these, which files nothing.
    func note(_ asked: [Asked]) async throws {
        guard !asked.isEmpty else { return }
        try await inTurn { [self] in
            let store = try await store()
            var batch = WorkbenchStore.Batch()
            batch.asked = asked
            let all = batch
            try await Self.away { _ = try store.add(all) }
            try await readFilings()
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
                did("“\(name(of: term))” was forgotten for \(Self.words(subjects)).", [.changes(WorkbenchChanges(filings: changes))], about: term)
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
                let deed = try await make(term) { store in WorkbenchChanges(filings: try store.file(subjects.map { Filing($0, under: term.id, by: .you, state: .filed) })) }
                did("“\(name)” is a technique now, with \(Self.words(subjects)).", [deed], about: term.id)
                try await readFilings()
            }
            self.look()   // your notes may name it too
        }
    }

    // MARK: Proposed names

    /// Makes a technique of it, a hybrid when it is made of others, and files its submissions under it. When the library has a
    /// technique of that name by now, they go there.
    @discardableResult func accept(_ proposal: Proposal) async throws -> Library.Technique {
        if let known = library?.library.term(named: proposal.name), known.group == .technique {
            try await inTurn { [self] in
                let store = try await store(), changes = try await Self.away { try store.accept(proposal: proposal.id, as: known.id) }
                did("“\(proposal.name)” was a technique already, with \(Self.words(proposal.submissions.map(Filing.Subject.submission))) more now.", [.changes(changes)], about: known.id)
                try await readFilings()
            }
            return known
        }
        let term = Self.technique(from: proposal, in: library?.library.techniques ?? [])
        try await inTurn { [self] in
            let deed = try await make(term) { try $0.accept(proposal: proposal.id, as: term.id) }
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
            let store = try await store()
            did("“\(proposal.name)” is called “\(name)” now.", [.changes(try await Self.away { try store.rename(proposal: proposal.id, to: name).changes })])
            try await readFilings()
        }
    }

    func drop(_ proposal: Proposal) async throws {
        try await inTurn { [self] in
            let store = try await store()
            did("“\(proposal.name)” was dropped, and is not proposed again.", [.changes(try await Self.away { try store.drop(proposal: proposal.id) })])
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
        let deeds = deeds.filter { if case .changes(let changes) = $0 { !changes.isEmpty } else { true } }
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

    /// Does one deed, or takes it back. The answer is what doing the opposite needs. What somebody changed since is left alone by
    /// the workbench, filings and names alike.
    private func turn(_ deed: Deed, back: Bool) async throws -> Deed {
        switch deed {
        case .changes(let changes):
            let store = try await store()
            return .changes(try await Self.away { try store.takeBack(changes) })
        case .made(let term, let changes):
            guard back else { return try await make(term) { try $0.takeBack(changes) } }
            // The technique as it is now, since you may have written more in it, and out of the library.
            let store = try await store(), now = if case .technique(let now) = library?.library.item(term.id) { now } else { term }
            library?.place(nil, at: term.id)
            return .made(now, try await Self.away { try store.takeBack(changes) })
        }
    }

    /// Puts a technique in the library and files what belongs under it. When that fails, it goes again.
    private func make(_ term: Library.Technique, _ work: @escaping @Sendable (WorkbenchStore) throws -> WorkbenchChanges) async throws -> Deed {
        let store = try await store()
        library?.place(.technique(term), at: term.id)
        do { return .made(term, try await Self.away { try work(store) }) } catch {
            library?.place(nil, at: term.id)
            throw error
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
