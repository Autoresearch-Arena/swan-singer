// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The workbench on disk: workbench.db in the folder it is given, with scenarios, submissions, research notes and
//          their texts for searching, papers, filings and proposals, which markers a submission has, and what markers turned
//          into. How an attempt ended is never in here. The rules on who may change a filing are here and nowhere else, so nobody gets round them. Every write is all or nothing, and one
//          that changes filings returns what was there before. Safe to use from several tasks, which take turns; with
//          thousands of rows a call takes a moment, so never use it on the main thread.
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
    private let database: Mutex<Database>

    /// Makes the file when there is none.
    public init(folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "workbench.db"), opened: Database, aside: String?
        do { (opened, aside) = (try Self.open(file), nil) } catch let failure as Database.Failure where failure.isUnreadable {
            // Only a file that is no database. One that is locked or may not be read is left alone, and the error says so.
            let name = try Self.setAside(file)
            (opened, aside) = (try Self.open(file), name)
        }
        database = Mutex(opened)
        self.aside = aside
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
    @discardableResult public func add(_ batch: Batch) throws -> [FilingChange] {
        try database.withLock { db in
            try db.transaction {
                try batch.scenarios.forEach { try Self.put($0, db) }
                try batch.submissions.forEach { try Self.put($0, db) }
                try batch.notes.forEach { try Self.put($0.note, $0.text, db) }
                try batch.goneNotes.forEach { try Self.remove(note: $0, db) }
                try batch.papers.forEach { try Self.put($0, db) }
                let changes = try batch.filings.compactMap { try Self.file($0, db) }
                try batch.proposals.forEach { _ = try Self.propose($0, db) }
                for one in batch.asked {
                    try db.run("INSERT OR REPLACE INTO asked VALUES(?, ?, ?, ?)", [.text(one.submission), .text(one.name), .text(one.answer.rawValue), Self.value(one.date)])
                }
                try batch.markers.forEach { try Self.put($0, db) }
                for (submission, markers) in batch.used { try db.run("INSERT OR REPLACE INTO submission_markers VALUES(?, ?)", [.text(submission), .text(markers.joined(separator: "\n"))]) }
                return changes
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
    @discardableResult public func takeBack(_ changes: [FilingChange]) throws -> [FilingChange] {
        try database.withLock { db in
            try db.transaction {
                try changes.reversed().compactMap { change in
                    guard let one = change.after ?? change.before, try Self.filing(one.subject, one.term, db) == change.after else { return nil }
                    try Self.write(change.before, over: one.subject, one.term, db)
                    return FilingChange(before: change.after, after: change.before)
                }
            }
        }
    }

    // MARK: Proposals

    /// Keeps a name for later. One that is there already, whatever its capitals and accents, gets the submissions and is
    /// returned instead. Nil when you dropped that name before: then only you can bring it back.
    @discardableResult public func propose(_ proposal: Proposal) throws -> Proposal? {
        try database.withLock { db in try db.transaction { try Self.propose(proposal, db) } }
    }

    /// Joins it with the one that has that name, if there is one, and returns what it is now.
    @discardableResult public func rename(proposal id: String, to name: String) throws -> Proposal {
        try database.withLock { db in
            try db.transaction {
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
        }
    }

    /// The name is not proposed again. Returns it as it was, for `putBack`.
    @discardableResult public func drop(proposal id: String) throws -> Proposal {
        try database.withLock { db in
            try db.transaction {
                let one = try Self.proposal(id, db)
                try db.run("UPDATE proposals SET dropped = 1 WHERE id = ?", [.text(id)])
                return one
            }
        }
    }

    /// You accepted it, and it is a term now: its submissions are filed under that term in your name. To undo it, take the
    /// changes back and put the proposal back.
    public func accept(proposal id: String, as term: String) throws -> (proposal: Proposal, changes: [FilingChange]) {
        try database.withLock { db in
            try db.transaction {
                let one = try Self.proposal(id, db)
                let changes = try one.submissions.compactMap { try Self.file(Filing(.submission($0), under: term, by: .you, state: .filed), db) }
                try Self.delete(proposal: id, db)
                return (one, changes)
            }
        }
    }

    /// Undoes dropping or accepting.
    public func putBack(_ proposal: Proposal) throws {
        try database.withLock { db in
            try db.transaction {
                try Self.delete(proposal: proposal.id, db)
                _ = try Self.propose(proposal, db, again: true)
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
        if try version() < layouts.count {
            try db.transaction {
                // Asked again, because another copy of the app may have done it just now.
                for (number, step) in layouts.enumerated().dropFirst(try version()) {
                    try db.script(step)
                    try db.script("PRAGMA user_version = \(number + 1)")
                }
            }
        }
        return db
    }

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
        return try db.rows("SELECT id, name, about, filer, by_name FROM proposals WHERE \(condition) ORDER BY number", values) { row in
            Proposal(id: row.text(0), name: row.text(1), about: row.text(2), parents: parents[row.text(0)] ?? [], submissions: submissions[row.text(0)] ?? [],
                     by: Filer(rawValue: row.text(3)) ?? .model, byName: row.text(4))
        }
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
