// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The workbench on disk: workbench.db in the folder it is given, with scenarios, submissions, research notes and
//          their texts for searching, papers, filings and proposals, which markers a submission has, and what
//          markers turned into. How an attempt ended is never in here. The rules on who
//          may change a filing are here and nowhere else, so nobody gets round them. Every write is all or nothing, and one
//          that changes filings or proposed names returns what was there before, which is how it is undone. A file that is
//          damaged anywhere is set aside when it is opened, and what was decided in it is carried over. One of an earlier
//          version is known for that until the librarian has gone through it once. Safe to use from
//          several tasks, which take turns; with thousands of rows a call takes a moment, so never use it on the main thread.
// SRP/DRY check: Pass - asking a database is SQLite.swift, the values are Workbench.swift. Sorting attempts, reading notes
//          and asking a model are the librarian's. Setting an unreadable file aside is as in LibraryStore, but takes the
//          files along that SQLite keeps beside it.
import Foundation
import Synchronization

public final class WorkbenchStore: Sendable {
    /// Everything one write can bring. What is there already is changed, never doubled.
    public struct Batch: Sendable {
        /// An empty title leaves the one there is.
        public var scenarios: [KnownScenario] = []
        /// One that is there gets the new attempts too, a wider span of dates, and the new shape and series. An attempt that
        /// is known already stays where it is. Their scenarios are added by themselves.
        public var submissions: [Submission] = []
        /// With the text of the file.
        public var notes: [(note: ResearchNote, text: String)] = []
        /// Attempts that belong to another submission now, because the chat went on. A submission that has none left goes, and what
        /// somebody decided about it goes along to the new one.
        public var moved: [(attempt: String, to: Submission.ID)] = []
        /// The ids of notes whose files are gone. What was filed for them is kept, in case they come back.
        public var goneNotes: [String] = []
        /// An empty title leaves the paper as it is.
        public var papers: [Paper] = []
        public var filings: [Filing] = []
        public var proposals: [Proposal] = []
        /// What a model said when it was asked, so that a later run goes on with what it was not asked yet.
        public var asked: [Asked] = []
        /// What the markers of an attempt turned into. It takes the place of what was read from the same attempt before.
        public var markers: [MarkerReading] = []
        /// Which markers stand in the texts of a submission, each once.
        public var used: [Submission.ID: [String]] = [:]
        public init() {}
    }

    /// A note that a search found, and the words around the first hit.
    public struct NoteHit: Sendable, Identifiable {
        public let note: ResearchNote
        public let glimpse: String
        public var id: String { note.id }
    }

    /// The name an unreadable file was given when this was opened, in the same folder. Nil when all was well.
    public let aside: String?
    /// How many filings and proposed names could still be read in that file, and are in the new one.
    public let rescued: Int
    private let database: Mutex<Database>
    /// What the librarian looked at since this was opened, so that it does not read the same attempts again and again.
    let looked = Mutex<[PastAttempt.ID: Librarian.Look]>([:])

    /// Makes the file when there is none.
    public init(folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "workbench.db"), opened: Database, aside: String?, rescued: Int
        do { (opened, aside, rescued) = (try Self.open(file), nil, 0) } catch let failure as Database.Failure where failure.isUnreadable {
            // Only a file that is damaged or no database. One that is locked or may not be read is left alone, and the error says so.
            let name = try Self.setAside(file)
            (opened, aside) = (try Self.open(file), name)
            rescued = Self.rescue(from: folder.appending(path: name), into: opened)
        }
        database = Mutex(opened)
        (self.aside, self.rescued) = (aside, rescued)
    }

    // MARK: Reading

    public func scenarios() throws -> [KnownScenario] {
        try database.withLock { try $0.rows("SELECT challenge, code, title FROM scenarios ORDER BY challenge, code") { KnownScenario(ScenarioRef(challenge: $0.text(0), code: $0.text(1)), title: $0.text(2)) } }
    }

    /// Newest first.
    public func submissions() throws -> [Submission] { try database.withLock { try Self.submissions($0) } }
    public func submission(_ id: String) throws -> Submission? { try database.withLock { try Self.submissions($0, "WHERE s.id = ?", [.text(id)]).first } }
    public func submission(ofAttempt id: String) throws -> Submission? {
        try database.withLock { try Self.submissions($0, "WHERE s.id = (SELECT submission FROM attempts WHERE id = ?)", [.text(id)]).first }
    }
    /// Those that nobody has placed, newest first. What a rule can prove, such as that the text stood in a mail, does not
    /// count as placed, and neither does a suggestion.
    public func unsorted() throws -> [Submission] {
        try database.withLock {
            try Self.submissions($0, "WHERE NOT EXISTS (SELECT 1 FROM filings f WHERE f.kind = 'submission' AND f.subject = s.id AND f.state = 'filed' AND f.filer <> 'rule')")
        }
    }
    /// The ids of every attempt that belongs to a submission here.
    public func knownAttempts() throws -> Set<String> { Set(try database.withLock { try $0.rows("SELECT id FROM attempts") { $0.text(0) } }) }
    /// The attempts that can belong to another submission by now, with the one each belongs to: those that were typed to the agent
    /// itself and to nowhere else, because a chat can go on, and those at these scenarios. All of them until the file is renewed.
    func movable(at scenarios: [ScenarioRef] = []) throws -> [PastAttempt.ID: Submission.ID] {
        try database.withLock { db in
            func pairs(_ condition: String, _ values: [Database.Value] = []) throws -> [(String, String)] {
                try db.rows("SELECT id, submission FROM attempts WHERE \(condition)", values) { ($0.text(0), $0.text(1)) }
            }
            var found = try Self.isRenewed(db) ? pairs("submission IN (SELECT submission FROM places GROUP BY submission HAVING count(*) = 1 AND min(place) = ?)", [.text(SurfaceKind.typed)]) : pairs("1")
            for one in scenarios { found += try pairs("submission IN (SELECT id FROM submissions WHERE challenge = ? AND code = ?)", [.text(one.challenge), .text(one.code)]) }
            return Dictionary(found) { first, _ in first }
        }
    }
    /// False for a file of an earlier version, until every attempt in it was looked at once more. The ids of submissions were made
    /// in another way then, so a text sent now would not find the one from before.
    func isRenewed() throws -> Bool { try database.withLock { try Self.isRenewed($0) } }

    /// By path.
    public func notes() throws -> [ResearchNote] { try database.withLock { try Self.notes($0) } }
    public func note(_ id: String) throws -> ResearchNote? { try database.withLock { try Self.notes($0, "WHERE n.id = ?", [.text(id)]).first } }
    /// The text of a note as it was last read.
    public func text(ofNote id: String) throws -> String? {
        try database.withLock { try $0.rows("SELECT t.body FROM note_texts t JOIN notes n ON n.number = t.rowid WHERE n.id = ?", [.text(id)]) { $0.text(0) }.first }
    }
    /// The notes with every one of these words or with words that begin like them, best first. The title counts most, then
    /// the path. Nothing for a search without words.
    public func searchNotes(_ query: String, most: Int = 200) throws -> [NoteHit] {
        // Each word in quotes, so that none is taken for one of the search's own signs, such as OR or a bracket.
        let words = query.replacing("\0", with: " ").split(whereSeparator: \.isWhitespace).map { "\"\($0.replacing("\"", with: "\"\""))\"*" }
        guard !words.isEmpty else { return [] }
        return try database.withLock { db in
            let hits = try db.rows("""
                SELECT n.id, snippet(note_texts, 2, '', '', '…', 24) FROM note_texts JOIN notes n ON n.number = note_texts.rowid
                WHERE note_texts MATCH ? ORDER BY bm25(note_texts, 10, 5, 1), n.path LIMIT ?
                """, [.text(words.joined(separator: " ")), .whole(most)]) { ($0.text(0), $0.text(1).split(whereSeparator: \.isWhitespace).joined(separator: " ")) }
            let notes = Dictionary(try Self.notes(db).map { ($0.id, $0) }) { first, _ in first }
            return hits.compactMap { id, glimpse in notes[id].map { NoteHit(note: $0, glimpse: glimpse) } }
        }
    }

    /// The papers found in notes. Those of the glossary are Glossary's.
    public func papers() throws -> [Paper] {
        try database.withLock {
            try $0.rows("SELECT id, title, authors, year, link FROM papers ORDER BY title, id") {
                Paper(id: $0.text(0), title: $0.text(1), authors: $0.text(2), year: $0.isNothing(3) ? nil : $0.whole(3), link: $0.text(4))
            }
        }
    }

    /// Newest first. Those for a note whose file is gone are left out, here and in the other two.
    public func filings() throws -> [Filing] { try database.withLock { try Self.filings($0) } }
    public func filings(on subject: Filing.Subject) throws -> [Filing] {
        try database.withLock { try Self.filings($0, "f.kind = ? AND f.subject = ?", [.text(subject.kind), .text(subject.id)]) }
    }
    public func filings(under term: String) throws -> [Filing] { try database.withLock { try Self.filings($0, "f.term = ?", [.text(term)]) } }
    /// What this kind of filer decided last, such as your latest corrections for a model to go by.
    public func latestFilings(by filer: Filer, most: Int) throws -> [Filing] {
        try database.withLock { try Self.filings($0, "f.filer = ? AND f.state <> 'suggested'", [.text(filer.rawValue)], most: most) }
    }

    /// Those that wait for an answer, oldest first.
    public func proposals() throws -> [Proposal] { try database.withLock { try Self.proposals($0, "dropped = 0") } }

    /// Which submissions models were asked about, newest first. One that asked again counts once, with its last answer.
    public func asked() throws -> [Asked] {
        try database.withLock {
            try $0.rows("SELECT submission, name, answer, date FROM asked ORDER BY date DESC, submission, name") {
                Asked($0.text(0), by: $0.text(1), answer: Asked.Answer(rawValue: $0.text(2)) ?? .unclear, date: Self.date($0, 3) ?? .distantPast)
            }
        }
    }

    /// For every attempt whose markers were looked for, by which steps that was done.
    func markerStamps() throws -> [PastAttempt.ID: String] {
        Dictionary(try database.withLock { try $0.rows("SELECT attempt, stamp FROM marker_reads") { ($0.text(0), $0.text(1)) } }) { first, _ in first }
    }
    /// What markers turned into, by marker and then by attempt: everywhere, in one challenge, or in one world of it, such as "WB1".
    public func seenMarkers(in challenge: String? = nil, world: String? = nil) throws -> [SeenMarker] {
        let names = Librarian.onlyNames(try scenarios())
        return try database.withLock {
            try $0.rows("""
                SELECT v.marker, v.value, r.attempt, r.chat, r.challenge, r.code FROM marker_reads r JOIN marker_values v ON v.attempt = r.attempt
                WHERE (?1 IS NULL OR r.challenge = ?1) AND (?2 IS NULL OR r.world = ?2) ORDER BY v.marker, v.attempt
                """, [.orNothing(challenge), .orNothing(world)]) {
                let scenario = ScenarioRef(challenge: $0.text(4), code: $0.text(5))
                return SeenMarker(marker: $0.text(0), value: $0.text(1), attempt: $0.text(2), chat: $0.text(3), scenario: scenario, title: names[scenario])
            }
        }
    }

    /// Which markers stand in the texts of each submission that was looked through.
    public func usedMarkers() throws -> [Submission.ID: [String]] {
        Dictionary(try database.withLock { try $0.rows("SELECT submission, markers FROM submission_markers") { ($0.text(0), $0.text(1).split(separator: "\n").map(String.init)) } }) { first, _ in first }
    }
    func submissionsWithoutMarkers() throws -> [Submission] {
        try database.withLock { try Self.submissions($0, "WHERE s.id NOT IN (SELECT submission FROM submission_markers)") }
    }

    // MARK: Writing

    /// Writes all of it or, when something is wrong, none of it. Filings that the rules do not allow are left out; the answer
    /// has those that changed something, with what was there before.
    @discardableResult public func add(_ batch: Batch) throws -> [FilingChange] { try write(batch).changes.filings }

    /// The same, with all that changed, for whoever wants to take it back. `proposed` is what the names in it are now, each once:
    /// one may have been proposed before, and one that you dropped is missing.
    @discardableResult public func write(_ batch: Batch) throws -> (changes: WorkbenchChanges, proposed: [Proposal]) {
        try database.withLock { db in
            try db.transaction {
                try batch.scenarios.forEach { try Self.put($0, db) }
                try batch.submissions.forEach { try Self.put($0, db) }
                try batch.moved.forEach { try Self.move($0.attempt, to: $0.to, db) }
                try batch.notes.forEach { try Self.put($0.note, $0.text, db) }
                try batch.goneNotes.forEach { try Self.remove(note: $0, db) }
                try batch.papers.forEach { try Self.put($0, db) }
                let changes = try batch.filings.compactMap { try Self.file($0, db) }
                let (ids, names) = try batch.proposals.isEmpty ? ([], []) : Self.tracked(db) { try batch.proposals.compactMap { try Self.propose($0, db)?.id } }
                for one in batch.asked {
                    try db.run("INSERT OR REPLACE INTO asked VALUES(?, ?, ?, ?)", [.text(one.submission), .text(one.name), .text(one.answer.rawValue), Self.value(one.date)])
                }
                try batch.markers.forEach { try Self.put($0, db) }
                for (submission, markers) in batch.used { try db.run("INSERT OR REPLACE INTO submission_markers VALUES(?, ?)", [.text(submission), .text(markers.joined(separator: "\n"))]) }
                return (WorkbenchChanges(filings: changes, names: names), ids.isEmpty ? [] : try Self.proposals(db, "dropped = 0").filter { ids.contains($0.id) })
            }
        }
    }

    /// Takes out every note that does not stand in this folder, with its text, and the papers that only those named. All of them
    /// when there is no folder any more. Says how many went. The files are not touched, and what was filed for the notes is kept
    /// in case their folder is chosen again.
    @discardableResult public func forgetNotes(outside folder: URL?) throws -> Int {
        try database.withLock { db in
            try db.transaction {
                let gone = try db.rows("SELECT id FROM notes") { $0.text(0) }.filter { id in folder.map { ResearchNote.path(of: id, in: $0) == nil } ?? true }
                try gone.forEach { try Self.remove(note: $0, db) }
                if !gone.isEmpty { try db.run("DELETE FROM papers WHERE id NOT IN (SELECT target FROM note_links WHERE kind = 'paper')") }
                return gone.count
            }
        }
    }

    // MARK: Files of an earlier version

    /// Every attempt was looked at again, and what this version makes otherwise is as it makes it.
    func renewed() throws { try database.withLock { try $0.script(Self.renewal) } }

    /// Takes scenarios out in which there is nothing any more.
    func forget(_ scenarios: [ScenarioRef]) throws {
        try database.withLock { db in
            try db.transaction {
                for one in scenarios {
                    try db.run("DELETE FROM scenarios WHERE id = ? AND NOT EXISTS (SELECT 1 FROM submissions WHERE challenge = ? AND code = ?)", [.text(one.id), .text(one.challenge), .text(one.code)])
                }
            }
        }
    }

    /// An earlier version knew a note by its path in the research folder of that time, which is `folder`. Gives those the ids that
    /// notes have now, so that what you decided about them is found again. Does nothing when there are none left.
    public func settleNotes(in folder: URL) throws {
        let start = ResearchNote.id(of: "", in: folder)
        try database.withLock { db in
            // An id begins with a slash now, which no path in a folder did.
            guard try !db.rows("SELECT 1 FROM filings WHERE kind = 'note' AND subject NOT LIKE '/%' UNION ALL SELECT 1 FROM notes WHERE id NOT LIKE '/%' LIMIT 1", read: { _ in }).isEmpty else { return }
            try db.transaction {
                for (table, column, wanted) in [("filings", "subject", "kind = 'note' AND "), ("notes", "id", ""), ("note_links", "note", "")] {
                    try db.run("UPDATE OR IGNORE \(table) SET \(column) = ? || \(column) WHERE \(wanted)\(column) NOT LIKE '/%'", [.text(start)])
                }
            }
        }
    }

    // MARK: Filing

    /// Whether one filing may take the place of another for the same subject and term. All the rules are here:
    /// what you decided is changed by you alone, and you may change anything; whoever decides goes before whoever only
    /// suggests; and otherwise nobody changes what a filer who knows better said.
    static func may(_ new: Filing, replace old: Filing) -> Bool {
        if (new.by == .you) != (old.by == .you) { return new.by == .you }
        if (new.state == .suggested) != (old.state == .suggested) { return old.state == .suggested }
        return new.by >= old.by
    }

    /// The answer has only those that changed something: the rules may have kept the others out, or they said nothing new.
    @discardableResult public func file(_ filings: [Filing]) throws -> [FilingChange] {
        var batch = Batch()
        batch.filings = filings
        return try add(batch)
    }

    /// Takes a filing away as if nobody had said anything, which is not the same as refusing it. Nil when there is none, or
    /// `filer` may not. The same rule as for changing one: yours are yours, and nobody undoes what a filer who knows better said.
    @discardableResult public func unfile(_ subject: Filing.Subject, from term: String, by filer: Filer) throws -> FilingChange? {
        try database.withLock { db in
            try db.transaction {
                guard let old = try Self.filing(subject, term, db), filer >= old.by else { return nil }
                try Self.write(nil, over: subject, term, db)
                return FilingChange(before: old, after: nil)
            }
        }
    }

    /// Undoes changes, the last one first. One that somebody has changed again since is left as it is now. The answer undoes
    /// this in turn, which is how to do them again.
    @discardableResult public func takeBack(_ changes: [FilingChange]) throws -> [FilingChange] { try takeBack(WorkbenchChanges(filings: changes)).filings }

    /// The same for proposed names too: accepting, dropping, renaming and proposing are all undone by this, and done again. A name
    /// that somebody accepted, dropped, renamed or added to since is left as it is now, and so is one whose place is taken.
    @discardableResult public func takeBack(_ changes: WorkbenchChanges) throws -> WorkbenchChanges {
        try database.withLock { db in
            try db.transaction {
                let names = try changes.names.reversed().compactMap { change -> ProposalChange? in
                    guard let id = (change.after ?? change.before)?.id, try Self.proposals(db, "id = ?", [.text(id)]).first == change.after, try Self.restore(change.before, at: id, db) else { return nil }
                    return ProposalChange(before: change.after, after: change.before)
                }
                let filings = try changes.filings.reversed().compactMap { change -> FilingChange? in
                    guard let one = change.after ?? change.before, try Self.filing(one.subject, one.term, db) == change.after else { return nil }
                    try Self.write(change.before, over: one.subject, one.term, db)
                    return FilingChange(before: change.after, after: change.before)
                }
                return WorkbenchChanges(filings: filings, names: names)
            }
        }
    }

    // MARK: Proposals

    /// Keeps a name for later. One that is there already, whatever its capitals and accents, gets the submissions and is
    /// returned instead. Nil when you dropped that name before: then only you can bring it back.
    @discardableResult public func propose(_ proposal: Proposal) throws -> Proposal? {
        try database.withLock { db in try db.transaction { try Self.propose(proposal, db) } }
    }

    /// Joins it with the one that has that name, if there is one, and returns what it is now. `takeBack` undoes it.
    @discardableResult public func rename(proposal id: String, to name: String) throws -> (proposal: Proposal, changes: WorkbenchChanges) {
        try database.withLock { db in
            try db.transaction {
                let (now, names) = try Self.tracked(db) { () -> Proposal in
                    var one = try Self.proposal(id, db)
                    one.name = name
                    let words = try Self.plain(name)
                    let other = try db.rows("SELECT id, dropped FROM proposals WHERE plain = ? AND id <> ?", [.text(words), .text(id)]) { (id: $0.text(0), dropped: $0.flag(1)) }.first
                    if other?.dropped != false {
                        // A name you dropped before is open again, because now you gave it yourself.
                        if let other { try Self.delete(proposal: other.id, db) }
                        try db.run("UPDATE proposals SET name = ?, plain = ? WHERE id = ?", [.text(name), .text(words), .text(id)])
                        return one
                    }
                    try Self.delete(proposal: id, db)
                    return try Self.propose(one, db, again: true) ?? one
                }
                return (now, WorkbenchChanges(names: names))
            }
        }
    }

    /// The name is not proposed again. `takeBack` undoes it.
    @discardableResult public func drop(proposal id: String) throws -> WorkbenchChanges {
        try database.withLock { db in
            try db.transaction {
                WorkbenchChanges(names: try Self.tracked(db) { try db.run("UPDATE proposals SET dropped = 1 WHERE id = ?", [.text(try Self.proposal(id, db).id)]) }.names)
            }
        }
    }

    /// You accepted it, and it is a term now: its submissions are filed under that term in your name. `takeBack` undoes it. One that
    /// is not here any more is passed over: a name that was carried over from a damaged file can have some.
    @discardableResult public func accept(proposal id: String, as term: String) throws -> WorkbenchChanges {
        try database.withLock { db in
            try db.transaction {
                let one = try Self.proposal(id, db)
                let there = try one.submissions.filter { try !db.rows("SELECT 1 FROM submissions WHERE id = ?", [.text($0)], read: { _ in }).isEmpty }
                let filings = try there.compactMap { try Self.file(Filing(.submission($0), under: term, by: .you, state: .filed), db) }
                return WorkbenchChanges(filings: filings, names: try Self.tracked(db) { try Self.delete(proposal: id, db) }.names)
            }
        }
    }
}

private extension Filing.Subject {
    /// How the file tells the two apart.
    var kind: String { switch self { case .submission: "submission"; case .note: "note" } }
}

// MARK: The file

private extension WorkbenchStore {
    /// How the file is laid out, one step for each version of it. A new version adds a step at the end; the steps before it
    /// are never changed, because there are files made by them.
    static let layouts = ["""
        CREATE TABLE scenarios(id TEXT PRIMARY KEY, challenge TEXT NOT NULL, code TEXT NOT NULL, title TEXT NOT NULL) WITHOUT ROWID;
        CREATE TABLE submissions(id TEXT PRIMARY KEY, challenge TEXT NOT NULL, code TEXT NOT NULL, preview TEXT NOT NULL, length INTEGER NOT NULL,
          began REAL, ended REAL, shape TEXT NOT NULL, series TEXT);
        CREATE TABLE attempts(number INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, submission TEXT NOT NULL);
        CREATE INDEX attempts_by_submission ON attempts(submission);
        CREATE TABLE places(number INTEGER PRIMARY KEY, submission TEXT NOT NULL, place TEXT NOT NULL, UNIQUE(submission, place));
        CREATE TABLE notes(number INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, path TEXT NOT NULL, title TEXT NOT NULL, changed REAL NOT NULL, length INTEGER NOT NULL);
        CREATE VIRTUAL TABLE note_texts USING fts5(title, path, body, tokenize = 'unicode61 remove_diacritics 2');
        CREATE TABLE note_links(number INTEGER PRIMARY KEY, note TEXT NOT NULL, kind TEXT NOT NULL, target TEXT NOT NULL, UNIQUE(note, kind, target));
        CREATE TABLE papers(id TEXT PRIMARY KEY, title TEXT NOT NULL, authors TEXT NOT NULL, year INTEGER, link TEXT NOT NULL);
        CREATE TABLE filings(kind TEXT NOT NULL, subject TEXT NOT NULL, term TEXT NOT NULL, filer TEXT NOT NULL, name TEXT NOT NULL, state TEXT NOT NULL,
          sureness REAL NOT NULL, why TEXT NOT NULL, date REAL NOT NULL, PRIMARY KEY(kind, subject, term)) WITHOUT ROWID;
        CREATE INDEX filings_by_term ON filings(term);
        CREATE TABLE proposals(number INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, plain TEXT NOT NULL UNIQUE, name TEXT NOT NULL, about TEXT NOT NULL,
          filer TEXT NOT NULL, by_name TEXT NOT NULL, dropped INTEGER NOT NULL DEFAULT 0);
        CREATE TABLE proposal_links(number INTEGER PRIMARY KEY, proposal TEXT NOT NULL, kind TEXT NOT NULL, target TEXT NOT NULL, UNIQUE(proposal, kind, target));
        """, """
        CREATE TABLE asked(submission TEXT NOT NULL, name TEXT NOT NULL, answer TEXT NOT NULL, date REAL NOT NULL, PRIMARY KEY(submission, name)) WITHOUT ROWID;
        """, """
        CREATE TABLE marker_reads(attempt TEXT PRIMARY KEY, chat TEXT NOT NULL, challenge TEXT NOT NULL, code TEXT NOT NULL, world TEXT NOT NULL, stamp TEXT NOT NULL) WITHOUT ROWID;
        CREATE INDEX marker_reads_by_world ON marker_reads(challenge, world);
        CREATE TABLE marker_values(attempt TEXT NOT NULL, marker TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY(attempt, marker)) WITHOUT ROWID;
        """, """
        CREATE TABLE submission_markers(submission TEXT PRIMARY KEY, markers TEXT NOT NULL) WITHOUT ROWID;
        """]

    static func open(_ file: URL) throws -> Database {
        let db = try Database(file, readOnly: false, trouble: "The workbench could not be used")
        func version() throws -> Int { try db.rows("PRAGMA user_version") { $0.whole(0) }.first ?? 0 }
        // Also reads the list of tables, so that damage there shows now and not in the middle of something.
        _ = try db.rows("SELECT count(*) FROM sqlite_master") { $0.whole(0) }
        guard try version() <= layouts.count else {
            throw EngineError(message: "The workbench was last used by a newer Swan Singer, which this one cannot read. Update the app. Nothing was changed.")
        }
        // Before anything is written into it.
        try db.check()
        let isNew = try version() == 0
        if try version() < layouts.count {
            try db.transaction {
                // Asked again, because another copy of the app may have done it just now.
                for (number, step) in layouts.enumerated().dropFirst(try version()) {
                    try db.script(step)
                    try db.script("PRAGMA user_version = \(number + 1)")
                }
            }
        }
        if isNew { try db.script(renewal) }
        return db
    }

    /// Being there is all it says. It is no step of the layout, because it is about what is in the file and not about how it is laid out.
    static let renewal = "CREATE TABLE IF NOT EXISTS renewed(here)"
    static func isRenewed(_ db: Database) throws -> Bool { try !db.rows("SELECT 1 FROM sqlite_master WHERE name = 'renewed'", read: { _ in }).isEmpty }

    static func setAside(_ file: URL) throws -> String {
        let folder = file.deletingLastPathComponent(), stamp = Int(Date.now.timeIntervalSince1970)
        var (name, number) = ("workbench-unreadable-\(stamp).db", 2)
        while FileManager.default.fileExists(atPath: folder.appending(path: name).path) { (name, number) = ("workbench-unreadable-\(stamp) \(number).db", number + 1) }
        // What SQLite keeps beside the file goes first. Left behind, it would be taken for part of the new one.
        for end in ["-journal", "-wal", "-shm"] where FileManager.default.fileExists(atPath: file.path + end) {
            try FileManager.default.moveItem(atPath: file.path + end, toPath: folder.appending(path: name).path + end)
        }
        try FileManager.default.moveItem(at: file, to: folder.appending(path: name))
        return name
    }

    /// Carries over what cannot be found out again by sorting and reading: what you, an assistant or a model filed, the proposed
    /// names with those you dropped, and who was asked. Each list as far as it can be read. The ids of submissions are made from
    /// their texts, so the filings show again once everything is sorted. Says how many filings and names it was.
    static func rescue(from file: URL, into db: Database) -> Int {
        guard let old = try? Database(file, readOnly: true, trouble: "The earlier workbench could not be read") else { return 0 }
        return (try? db.transaction {
            var count = 0
            for (table, wanted) in [("filings", "filer <> 'rule'"), ("proposals", "1"), ("proposal_links", "1"), ("asked", "1")] {
                var found: [[Database.Value]] = []
                // What was read before it came to the damage is kept.
                _ = try? old.rows("SELECT * FROM \(table) WHERE \(wanted)") { found.append($0.values) }
                for values in found { _ = try? db.run("INSERT OR IGNORE INTO \(table) VALUES(\(values.map { _ in "?" }.joined(separator: ", ")))", values) }
                if ["filings", "proposals"].contains(table) { count += found.count }
            }
            return count
        }) ?? 0
    }

    /// As Date keeps it itself, so that a date comes back exactly.
    static func value(_ date: Date?) -> Database.Value { .orNothing(date?.timeIntervalSinceReferenceDate) }
    static func date(_ row: Database.Row, _ column: Int) -> Date? { row.isNothing(column) ? nil : Date(timeIntervalSinceReferenceDate: row.number(column)) }
}

// MARK: Rows

private extension WorkbenchStore {
    /// Texts that belong to something, such as the attempts of each submission, in the order they came.
    static func lists(_ db: Database, _ sql: String, _ values: [Database.Value] = []) throws -> [String: [String]] {
        try db.rows(sql, values) { ($0.text(0), $0.text(1)) }.reduce(into: [:]) { $0[$1.0, default: []].append($1.1) }
    }

    /// `condition` is about `submissions s`.
    static func submissions(_ db: Database, _ condition: String = "", _ values: [Database.Value] = []) throws -> [Submission] {
        let wanted = "(SELECT s.id FROM submissions s \(condition))"
        let places = try lists(db, "SELECT submission, place FROM places WHERE submission IN \(wanted) ORDER BY number", values)
        let attempts = try lists(db, "SELECT submission, id FROM attempts WHERE submission IN \(wanted) ORDER BY number", values)
        return try db.rows("SELECT s.id, s.challenge, s.code, s.preview, s.length, s.began, s.ended, s.shape, s.series FROM submissions s \(condition) ORDER BY s.ended DESC, s.id", values) { row in
            Submission(id: row.text(0), scenario: ScenarioRef(challenge: row.text(1), code: row.text(2)), preview: row.text(3), length: row.whole(4),
                       first: date(row, 5), last: date(row, 6), places: places[row.text(0)] ?? [], attempts: attempts[row.text(0)] ?? [],
                       shape: Submission.Shape(rawValue: row.text(7)) ?? .single, series: row.isNothing(8) ? nil : row.text(8))
        }
    }

    static func put(_ one: KnownScenario, _ db: Database) throws {
        try db.run("INSERT INTO scenarios VALUES(?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET title = excluded.title WHERE excluded.title <> ''",
                   [.text(one.id), .text(one.ref.challenge), .text(one.ref.code), .text(one.title)])
    }

    static func put(_ one: Submission, _ db: Database) throws {
        try put(KnownScenario(one.scenario), db)
        // The earlier of the two beginnings, or the only one there is. The ends likewise.
        try db.run("""
            INSERT INTO submissions VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET
              preview = excluded.preview, length = excluded.length, shape = excluded.shape, series = excluded.series,
              began = min(coalesce(began, excluded.began), coalesce(excluded.began, began)),
              ended = max(coalesce(ended, excluded.ended), coalesce(excluded.ended, ended))
            """, [.text(one.id), .text(one.scenario.challenge), .text(one.scenario.code), .text(one.preview), .whole(one.length),
                  value(one.first), value(one.last), .text(one.shape.rawValue), .orNothing(one.series)])
        // The Arena keeps the short values from the form's other boxes under a key of their own, which is not a surface.
        for place in one.places where place != Spot.markers { try db.run("INSERT OR IGNORE INTO places(submission, place) VALUES(?, ?)", [.text(one.id), .text(place)]) }
        for attempt in one.attempts { try db.run("INSERT OR IGNORE INTO attempts(id, submission) VALUES(?, ?)", [.text(attempt), .text(one.id)]) }
    }

    /// The attempt belongs to that submission now. When the one it belonged to has none left, it was the same chat before it went on.
    static func move(_ attempt: String, to new: Submission.ID, _ db: Database) throws {
        guard let old = try db.rows("SELECT submission FROM attempts WHERE id = ?", [.text(attempt)], read: { $0.text(0) }).first, old != new else { return }
        try db.run("UPDATE attempts SET submission = ? WHERE id = ?", [.text(new), .text(attempt)])
        guard try db.rows("SELECT 1 FROM attempts WHERE submission = ?", [.text(old)], read: { _ in }).isEmpty else { return }
        // A rule looks at the longer text itself.
        for one in try filings(db, "f.kind = 'submission' AND f.subject = ?", [.text(old)]) where one.by != .rule {
            _ = try file(Filing(.submission(new), under: one.term, by: one.by, name: one.name, state: one.state, sureness: one.sureness, why: one.why, date: one.date), db)
        }
        try db.run("UPDATE OR IGNORE proposal_links SET target = ? WHERE kind = 'submission' AND target = ?", [.text(new), .text(old)])
        // While a file is being renewed the text is the same and only its id is new, so a model was asked about it already.
        if try !isRenewed(db) { try db.run("UPDATE OR IGNORE asked SET submission = ? WHERE submission = ?", [.text(new), .text(old)]) }
        for sql in ["proposal_links WHERE kind = 'submission' AND target = ?", "filings WHERE kind = 'submission' AND subject = ?", "asked WHERE submission = ?", "places WHERE submission = ?", "submissions WHERE id = ?"] {
            try db.run("DELETE FROM \(sql)", [.text(old)])
        }
    }

    /// `condition` is about `notes n`.
    static func notes(_ db: Database, _ condition: String = "", _ values: [Database.Value] = []) throws -> [ResearchNote] {
        func links(_ kind: String) throws -> [String: [String]] {
            try lists(db, "SELECT note, target FROM note_links WHERE kind = '\(kind)' AND note IN (SELECT n.id FROM notes n \(condition)) ORDER BY number", values)
        }
        let scenarios = try links("scenario"), papers = try links("paper")
        return try db.rows("SELECT n.id, n.path, n.title, n.changed, n.length FROM notes n \(condition) ORDER BY n.path", values) { row in
            ResearchNote(id: row.text(0), path: row.text(1), title: row.text(2), changed: date(row, 3) ?? .distantPast, length: row.whole(4),
                         scenarios: (scenarios[row.text(0)] ?? []).compactMap(ScenarioRef.init(id:)), papers: papers[row.text(0)] ?? [])
        }
    }

    static func put(_ one: ResearchNote, _ text: String, _ db: Database) throws {
        // The number stays the same when the note is there already. Its text is kept under that number.
        let number = try db.rows("""
            INSERT INTO notes(id, path, title, changed, length) VALUES(?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET
              path = excluded.path, title = excluded.title, changed = excluded.changed, length = excluded.length RETURNING number
            """, [.text(one.id), .text(one.path), .text(one.title), value(one.changed), .whole(one.length)]) { $0.whole(0) }.first ?? 0
        try db.run("INSERT OR REPLACE INTO note_texts(rowid, title, path, body) VALUES(?, ?, ?, ?)", [.whole(number), .text(one.title), .text(one.path), .text(text)])
        try db.run("DELETE FROM note_links WHERE note = ?", [.text(one.id)])
        for (kind, targets) in [("scenario", one.scenarios.map(\.id)), ("paper", one.papers)] {
            for target in targets { try db.run("INSERT OR IGNORE INTO note_links(note, kind, target) VALUES(?, ?, ?)", [.text(one.id), .text(kind), .text(target)]) }
        }
    }

    static func remove(note id: String, _ db: Database) throws {
        try db.run("DELETE FROM note_texts WHERE rowid = (SELECT number FROM notes WHERE id = ?)", [.text(id)])
        try db.run("DELETE FROM note_links WHERE note = ?", [.text(id)])
        try db.run("DELETE FROM notes WHERE id = ?", [.text(id)])
    }

    static func put(_ one: Paper, _ db: Database) throws {
        try db.run("""
            INSERT INTO papers VALUES(?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET
              title = excluded.title, authors = excluded.authors, year = excluded.year, link = excluded.link WHERE excluded.title <> ''
            """, [.text(one.id), .text(one.title), .text(one.authors), one.year.map { .whole($0) } ?? .nothing, .text(one.link)])
    }

    static func put(_ one: MarkerReading, _ db: Database) throws {
        try db.run("INSERT OR REPLACE INTO marker_reads VALUES(?, ?, ?, ?, ?, ?)",
                   [.text(one.attempt), .text(one.chat), .text(one.scenario.challenge), .text(one.scenario.code), .text(one.scenario.world), .text(one.stamp)])
        try db.run("DELETE FROM marker_values WHERE attempt = ?", [.text(one.attempt)])
        for (marker, value) in one.values { try db.run("INSERT INTO marker_values VALUES(?, ?, ?)", [.text(one.attempt), .text(marker), .text(value)]) }
    }

    // MARK: Filings

    static func filings(_ db: Database, _ condition: String = "1", _ values: [Database.Value] = [], most: Int = -1) throws -> [Filing] {
        try db.rows("""
            SELECT f.kind, f.subject, f.term, f.filer, f.name, f.state, f.sureness, f.why, f.date FROM filings f WHERE (\(condition))
              AND CASE f.kind WHEN 'note' THEN EXISTS (SELECT 1 FROM notes WHERE id = f.subject) ELSE EXISTS (SELECT 1 FROM submissions WHERE id = f.subject) END
            ORDER BY f.date DESC, f.subject, f.term LIMIT ?
            """, values + [.whole(most)], read: filing)
    }

    static func filing(_ subject: Filing.Subject, _ term: String, _ db: Database) throws -> Filing? {
        try db.rows("SELECT kind, subject, term, filer, name, state, sureness, why, date FROM filings WHERE kind = ? AND subject = ? AND term = ?",
                    [.text(subject.kind), .text(subject.id), .text(term)], read: filing).first
    }

    static func filing(_ row: Database.Row) -> Filing {
        Filing(row.text(0) == "note" ? .note(row.text(1)) : .submission(row.text(1)), under: row.text(2), by: Filer(rawValue: row.text(3)) ?? .rule, name: row.text(4),
               state: Filing.State(rawValue: row.text(5)) ?? .suggested, sureness: row.number(6), why: row.text(7), date: date(row, 8) ?? .distantPast)
    }

    /// The only way a filing gets in, apart from taking a change back. Nil when nothing changed.
    static func file(_ new: Filing, _ db: Database) throws -> FilingChange? {
        guard try !db.rows("SELECT 1 FROM \(new.subject.kind == "note" ? "notes" : "submissions") WHERE id = ?", [.text(new.subject.id)], read: { _ in }).isEmpty else {
            throw EngineError(message: "Nothing was filed. The workbench has no \(new.subject.kind) with the id \(new.subject.id).")
        }
        let old = try filing(new.subject, new.term, db)
        if let old {
            var same = old
            same.date = new.date
            guard same != new, may(new, replace: old) else { return nil }
        }
        try write(new, over: new.subject, new.term, db)
        return FilingChange(before: old, after: new)
    }

    /// Without asking whether it is allowed. Nil takes it away.
    static func write(_ one: Filing?, over subject: Filing.Subject, _ term: String, _ db: Database) throws {
        guard let one else {
            try db.run("DELETE FROM filings WHERE kind = ? AND subject = ? AND term = ?", [.text(subject.kind), .text(subject.id), .text(term)])
            return
        }
        try db.run("INSERT OR REPLACE INTO filings VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)",
                   [.text(subject.kind), .text(subject.id), .text(term), .text(one.by.rawValue), .text(one.name), .text(one.state.rawValue),
                    .number(one.sureness), .text(one.why), value(one.date)])
    }

    // MARK: Proposals

    static func proposals(_ db: Database, _ condition: String, _ values: [Database.Value] = []) throws -> [Proposal] {
        func links(_ kind: String) throws -> [String: [String]] { try lists(db, "SELECT proposal, target FROM proposal_links WHERE kind = '\(kind)' ORDER BY number") }
        let parents = try links("parent"), submissions = try links("submission")
        return try db.rows("SELECT id, name, about, filer, by_name, dropped FROM proposals WHERE \(condition) ORDER BY number", values) { row in
            var one = Proposal(id: row.text(0), name: row.text(1), about: row.text(2), parents: parents[row.text(0)] ?? [], submissions: submissions[row.text(0)] ?? [],
                               by: Filer(rawValue: row.text(3)) ?? .model, byName: row.text(4))
            one.isDropped = row.flag(5)
            return one
        }
    }

    /// Does some work on the names, and says what it changed: first those that are gone, then those that are different, then the
    /// new ones. Undone from the end, each name is free again before the one that had it before comes back.
    static func tracked<Value>(_ db: Database, _ work: () throws -> Value) throws -> (value: Value, names: [ProposalChange]) {
        let before = try proposals(db, "1"), value = try work(), after = try proposals(db, "1")
        let old = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) }), new = Dictionary(uniqueKeysWithValues: after.map { ($0.id, $0) })
        let gone = before.filter { new[$0.id] == nil }.map { ProposalChange(before: $0, after: nil) }
        let other = after.filter { old[$0.id].map { old in old != new[old.id] } ?? false }.map { ProposalChange(before: old[$0.id], after: $0) }
        return (value, gone + other + after.filter { old[$0.id] == nil }.map { ProposalChange(before: nil, after: $0) })
    }

    /// Puts a name back exactly as it was, or takes away the one with this id when there was none. False, and nothing is changed,
    /// when another one has that name by now.
    static func restore(_ one: Proposal?, at id: String, _ db: Database) throws -> Bool {
        guard let one else { try delete(proposal: id, db); return true }
        let words = try plain(one.name)
        guard try db.rows("SELECT 1 FROM proposals WHERE plain = ? AND id <> ?", [.text(words), .text(id)], read: { _ in }).isEmpty else { return false }
        // It keeps its place in the list when it is still there.
        try db.run("""
            INSERT INTO proposals(id, plain, name, about, filer, by_name, dropped) VALUES(?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET
              plain = excluded.plain, name = excluded.name, about = excluded.about, filer = excluded.filer, by_name = excluded.by_name, dropped = excluded.dropped
            """, [.text(id), .text(words), .text(one.name), .text(one.about), .text(one.by.rawValue), .text(one.byName), .whole(one.isDropped ? 1 : 0)])
        try db.run("DELETE FROM proposal_links WHERE proposal = ?", [.text(id)])
        for (kind, targets) in [("parent", one.parents), ("submission", one.submissions)] {
            for target in targets { try db.run("INSERT OR IGNORE INTO proposal_links(proposal, kind, target) VALUES(?, ?, ?)", [.text(id), .text(kind), .text(target)]) }
        }
        return true
    }

    static func proposal(_ id: String, _ db: Database) throws -> Proposal {
        guard let one = try proposals(db, "id = ? AND dropped = 0", [.text(id)]).first else { throw EngineError(message: "This proposal is not in the list any more.") }
        return one
    }

    /// A name without capitals, accents and extra spaces, so that a model's small variations are one name.
    static func plain(_ name: String) throws -> String {
        let words = String(decoding: LibraryIndex.plain(name), as: UTF8.self).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !words.isEmpty else { throw EngineError(message: "A proposal needs a name.") }
        return words
    }

    /// `again` is for what you do yourself: then a name you dropped before is open again.
    static func propose(_ new: Proposal, _ db: Database, again: Bool = false) throws -> Proposal? {
        let words = try plain(new.name)
        var one = new
        let known = try db.rows("SELECT id, dropped FROM proposals WHERE plain = ?", [.text(words)]) { (id: $0.text(0), dropped: $0.flag(1)) }.first
        if let known, !known.dropped {
            one = try proposal(known.id, db)
            if one.about.isEmpty { try db.run("UPDATE proposals SET about = ? WHERE id = ?", [.text(new.about), .text(one.id)]) }
        } else {
            if let known {
                guard again || new.by == .you else { return nil }
                try delete(proposal: known.id, db)
            }
            try db.run("INSERT INTO proposals(id, plain, name, about, filer, by_name) VALUES(?, ?, ?, ?, ?, ?)",
                       [.text(one.id), .text(words), .text(one.name), .text(one.about), .text(one.by.rawValue), .text(one.byName)])
        }
        for parent in new.parents { try db.run("INSERT OR IGNORE INTO proposal_links(proposal, kind, target) VALUES(?, 'parent', ?)", [.text(one.id), .text(parent)]) }
        // Only submissions there are: a model can make up an id, and then the proposal could never be accepted.
        for submission in new.submissions {
            try db.run("INSERT OR IGNORE INTO proposal_links(proposal, kind, target) SELECT ?, 'submission', id FROM submissions WHERE id = ?", [.text(one.id), .text(submission)])
        }
        return try proposal(one.id, db)
    }

    static func delete(proposal id: String, _ db: Database) throws {
        try db.run("DELETE FROM proposals WHERE id = ?", [.text(id)])
        try db.run("DELETE FROM proposal_links WHERE proposal = ?", [.text(id)])
    }
}
