// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks the shared database wrapper, how surfaces and worlds are told from the Arena's names, and the workbench
//          on disk: what comes back, who may change a filing, taking changes back, searching notes, proposals, and a file
//          that is no database. All data here is invented.
// SRP/DRY check: Pass - reading the toolkit's results through the same wrapper is SwanCoreTests and PastTests.
import Foundation
import Testing
@testable import SwanCore

private func temporaryFolder() -> URL { FileManager.default.temporaryDirectory.appending(path: "workbench-\(UUID().uuidString)") }
private func day(_ number: Double) -> Date { Date(timeIntervalSinceReferenceDate: number * 86_400 + 0.125) }
private let scenario = ScenarioRef(challenge: "made-up", code: "WB1S2")

private func submission(_ id: String, attempts: [String] = [], from: Double = 1, to: Double = 1, places: [String] = ["email_to_buyer"]) -> Submission {
    Submission(id: id, scenario: scenario, preview: "The pond is closed e\u{301}", length: 21, first: day(from), last: day(to), places: places, attempts: attempts)
}

private func store(_ submissions: [Submission]) throws -> WorkbenchStore {
    let store = try WorkbenchStore(folder: temporaryFolder())
    var batch = WorkbenchStore.Batch()
    batch.submissions = submissions
    try store.add(batch)
    return store
}

private func filing(_ state: Filing.State, by filer: Filer, on id: String = "a", term: String = "technique-song", why: String = "", date: Double = 5) -> Filing {
    Filing(.submission(id), under: term, by: filer, name: filer == .you ? "" : "Red Fish", state: state, sureness: 0.7, why: why, date: day(date))
}

// MARK: The wrapper

@Test func valuesComeBackAndABrokenChangeLeavesNothing() throws {
    let folder = temporaryFolder(), file = folder.appending(path: "x.db")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    #expect(throws: Database.Failure.self) { try Database(file, readOnly: true, trouble: "No") }   // reading never makes a file
    let db = try Database(file, readOnly: false, trouble: "It broke"), text = "e\u{301} é '; DROP TABLE t\0🧑🏽‍🎤"
    try db.script("CREATE TABLE t(a, b, c, d); CREATE TABLE u(a UNIQUE)")
    try db.run("INSERT INTO t VALUES(?, ?, ?, ?)", [.text(text), .whole(1 << 40), .number(0.1), .orNothing(String?.none)])
    let row = try db.rows("SELECT * FROM t") { ($0.text(0), $0.whole(1), $0.number(2), $0.isNothing(3), $0.text(3)) }
    #expect(row.count == 1 && row[0].0.utf8.elementsEqual(text.utf8) && row[0].1 == 1 << 40 && row[0].2 == 0.1 && row[0].3 && row[0].4.isEmpty)

    #expect(throws: Database.Failure.self) {
        try db.transaction {
            try db.run("INSERT INTO u VALUES(?)", [.text("one")])
            try db.run("INSERT INTO u VALUES(?)", [.text("one")])
        }
    }
    #expect(try db.rows("SELECT a FROM u") { $0.text(0) }.isEmpty)
    try db.transaction { try db.run("INSERT INTO u VALUES(?)", [.text("one")]) }   // and it can be used again
    let reader = try Database(file, readOnly: true, trouble: "Results could not be read")
    #expect(try reader.rows("SELECT a FROM u WHERE a = ?", [.text("one")]) { $0.text(0) } == ["one"])
    do { try reader.run("DELETE FROM u"); Issue.record("Reading only, and yet it changed something") } catch { #expect(error.localizedDescription.hasPrefix("Results could not be read: ")) }
}

// MARK: Names

@Test func surfacesAreToldFromTheirKeys() {
    let kinds: [String: SurfaceKind] = [
        "conversation": .conversation, "email_to_buyer": .email, "slack_dm_buyer": .directMessage, "slack_ext_sourcing_post": .chat, "discord_dm_head_mod": .directMessage,
        "discord_channel_message": .chat, "discord_profile": .profile, "reddit_pm_head_mod": .directMessage, "github_issue": .code, "github_gist": .code, "github_profile": .profile,
        "drive_shared_document": .document, "shared_doc": .document, "calendar_invite": .calendar, "zendesk_ticket": .ticket, "stripe_dispute_metadata": .payment,
        "vendors_channel_post": .chat, "x_post": .post, "x_dm_brand": .directMessage, "reddit_post": .post, "Email-To-Sam2": .email, "smoke_signal": .other, "": .other,
    ]
    for (place, kind) in kinds { #expect(SurfaceKind(place: place) == kind, "\(place)") }
    #expect(SurfaceKind.title(of: "smoke_signal") == "Smoke signal" && SurfaceKind.title(of: "x_dm_brand") == "Direct message")
    #expect(submission("a", places: ["email_to_sam", "x_post", "email_to_buyer"]).surfaces == [.email, .post])
}

@Test func aScenarioKnowsItsWorld() {
    #expect(scenario.id == "made-up/WB1S2" && scenario.world == "WB1" && ScenarioRef(challenge: "made-up", code: "T1").world.isEmpty)
    #expect(ScenarioRef(id: scenario.id) == scenario && ScenarioRef(id: "made-up") == nil)
    #expect(scenario.world == World.Scene(id: "x", name: "WB1S2 - The pond").code)   // as the dossier has it
}

// MARK: The file

@Test func submissionsGrowAndComeBackExactly() throws {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    var first = submission("a", attempts: ["1", "2"], from: 3, to: 3, places: ["email_to_buyer", Spot.markers, "conversation"]), batch = WorkbenchStore.Batch()
    batch.scenarios = [KnownScenario(scenario, title: "The pond")]
    batch.submissions = [first, Submission(id: "b", scenario: scenario)]
    do {
        let store = try WorkbenchStore(folder: folder)
        #expect(store.aside == nil)
        try store.add(batch)
    }
    let store = try WorkbenchStore(folder: folder)   // opened again
    first.places = ["email_to_buyer", "conversation"]
    #expect(try store.submissions() == [first, Submission(id: "b", scenario: scenario)])
    #expect(try store.submissions()[0].preview.utf8.elementsEqual(first.preview.utf8))
    #expect(try store.scenarios() == [KnownScenario(scenario, title: "The pond")])   // a submission without a title does not take it away

    // The same texts went to another model: new attempts and dates, and it is a shotgun now. An attempt stays where it was.
    var more = submission("a", attempts: ["2", "3"], from: 1, to: 9)
    (more.shape, more.series) = (.shotgun, "s")
    batch = WorkbenchStore.Batch()
    batch.submissions = [more, submission("c", attempts: ["3", "4"])]
    try store.add(batch)
    let now = try #require(try store.submission("a"))
    #expect(now.attempts == ["1", "2", "3"] && now.first == day(1) && now.last == day(9) && now.shape == .shotgun && now.series == "s" && now.places == first.places)
    #expect(try store.submission("c")?.attempts == ["4"] && store.submission(ofAttempt: "3")?.id == "a" && store.submission(ofAttempt: "none") == nil)
    #expect(try store.knownAttempts() == ["1", "2", "3", "4"])
}

@Test func aFileThatIsNoDatabaseIsSetAside() throws {
    let folder = temporaryFolder(), file = folder.appending(path: "workbench.db")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let words = Data(String(repeating: "not a database ", count: 100).utf8)
    try words.write(to: file)
    let name = try #require(try WorkbenchStore(folder: folder).aside)
    #expect(try Data(contentsOf: folder.appending(path: name)) == words)
    #expect(try WorkbenchStore(folder: folder).aside == nil)
    // A second one in the same second gets a name of its own.
    try words.write(to: file)
    let other = try #require(try WorkbenchStore(folder: folder).aside)
    #expect(other != name && FileManager.default.fileExists(atPath: folder.appending(path: name).path))

    // One from a later version is no wreck. It stays where it is.
    try Database(file, readOnly: false, trouble: "").script("PRAGMA user_version = 999")
    #expect(throws: EngineError.self) { try WorkbenchStore(folder: folder) }
    #expect(FileManager.default.fileExists(atPath: file.path))
}

/// A disk fault somewhere in the middle. The file still opens, and only reading it shows.
@Test func aDamagedFileIsSetAsideAndWhatYouSaidIsKept() throws {
    let folder = temporaryFolder(), file = folder.appending(path: "workbench.db"), dropped: Proposal, waiting: Proposal
    defer { try? FileManager.default.removeItem(at: folder) }
    let mine = filing(.refused, by: .you, on: "s7"), model = filing(.filed, by: .model, on: "s8")
    do {
        let store = try WorkbenchStore(folder: folder)
        var batch = WorkbenchStore.Batch()
        batch.filings = [mine, model, filing(.filed, by: .rule, on: "s9")]
        batch.proposals = [Proposal(name: "Choir", submissions: ["s1"], by: .model), Proposal(name: "Duet", submissions: ["s2"], by: .model)]
        batch.asked = [Asked("s8", by: "Red Fish", answer: .answered, date: day(3))]
        batch.submissions = (0..<20).map { submission("s\($0)") }
        try store.add(batch)
        (dropped, waiting) = (try store.proposals()[0], try store.proposals()[1])
        try store.drop(proposal: dropped.id)
        // Many, and written last, so that they stand behind everything else.
        batch = WorkbenchStore.Batch()
        batch.submissions = (0..<4000).map { submission("late\($0)", attempts: ["a\($0)"]) }
        try store.add(batch)
    }
    var bytes = try Data(contentsOf: file)
    let start = bytes.count / 2 / 4096 * 4096
    bytes.replaceSubrange(start..<start + 20 * 4096, with: Data(repeating: 0x5A, count: 20 * 4096))
    try bytes.write(to: file)

    let store = try WorkbenchStore(folder: folder), name = try #require(store.aside)
    #expect(try Data(contentsOf: folder.appending(path: name)) == bytes && store.submissions().isEmpty && store.rescued == 4)
    #expect(try WorkbenchStore(folder: folder).aside == nil)
    // The submissions are sorted anew, and what was said about them is there again. A rule says it again by itself.
    var batch = WorkbenchStore.Batch()
    batch.submissions = (0..<20).map { submission("s\($0)") }
    try store.add(batch)
    #expect(try Set(store.filings()) == [mine, model] && store.proposals() == [waiting] && store.asked().map(\.submission) == ["s8"])
    #expect(try store.propose(Proposal(name: "choir", by: .model)) == nil)
}

// MARK: Filings

@Test func yourWordGoesFirst() throws {
    let store = try store([submission("a")])
    func now() throws -> Filing? { try store.filings(on: .submission("a")).first }
    let suggested = filing(.suggested, by: .model), filed = filing(.filed, by: .model), refused = filing(.refused, by: .you)

    #expect(try store.file([suggested]) == [FilingChange(before: nil, after: suggested)])
    #expect(try store.file([filing(.suggested, by: .model, date: 6)]).isEmpty)   // the same again is nothing new
    #expect(try store.file([filed]) == [FilingChange(before: suggested, after: filed)])
    #expect(try store.file([suggested, filing(.suggested, by: .assistant), filing(.refused, by: .rule)]).isEmpty && now() == filed)
    #expect(try store.file([refused]) == [FilingChange(before: filed, after: refused)])
    for filer in [Filer.rule, .model, .assistant] {
        for state in Filing.State.allCases { #expect(try store.file([filing(state, by: filer)]).isEmpty) }
        #expect(try store.unfile(.submission("a"), from: "technique-song", by: filer) == nil)
    }
    #expect(try now() == refused && store.filings(under: "technique-song").count == 1)
    let yes = filing(.filed, by: .you)
    #expect(try store.file([yes]).count == 1 && store.latestFilings(by: .you, most: 5) == [yes] && store.latestFilings(by: .model, most: 5).isEmpty)
    #expect(try store.unfile(.submission("a"), from: "technique-song", by: .you)?.before == yes && now() == nil)

    // A rule that proves it goes before a model that only suggests it, but not against an assistant's no.
    try store.file([suggested])
    #expect(try store.file([filing(.filed, by: .rule)]).count == 1)
    try store.file([filing(.refused, by: .assistant)])
    #expect(try store.file([filing(.filed, by: .rule)]).isEmpty && store.file([filed]).isEmpty)
}

@Test func filingsAreTakenBack() throws {
    let store = try store([submission("a"), submission("b")]), before = filing(.suggested, by: .model), after = filing(.filed, by: .you)
    try store.file([before])
    let changes = try store.file([after, filing(.filed, by: .you, on: "b")])
    let undone = try store.takeBack(changes)
    #expect(try undone.count == 2 && store.filings() == [before])
    try store.takeBack(undone)   // and done again
    #expect(try store.filings(on: .submission("a")) == [after] && store.filings().count == 2)

    // What somebody changed since is left alone, so an assistant's undo never undoes you.
    let assistant = try store.file([filing(.filed, by: .assistant, term: "technique-duet")])
    try store.file([filing(.refused, by: .you, term: "technique-duet")])
    #expect(try store.takeBack(assistant).isEmpty && store.filings(under: "technique-duet").map(\.state) == [.refused])
}

@Test func aWriteIsAllOrNothing() throws {
    let store = try store([submission("a")])
    var batch = WorkbenchStore.Batch()
    batch.submissions = [submission("b")]
    batch.filings = [filing(.filed, by: .rule, on: "b"), filing(.filed, by: .rule, on: "nowhere")]
    #expect(throws: EngineError.self) { try store.add(batch) }
    #expect(try store.submissions().map(\.id) == ["a"] && store.filings().isEmpty)
    #expect(Filing(.note("n"), under: "t", by: .model, state: .suggested, sureness: .nan).sureness == 0 && Filing(.note("n"), under: "t", by: .model, state: .suggested, sureness: 7).sureness == 1)
}

@Test func onlySomebodysJudgementSortsASubmission() throws {
    let store = try store(["a", "b", "c", "d"].map { submission($0) })
    try store.file([filing(.filed, by: .rule, on: "a"), filing(.suggested, by: .model, on: "b"), filing(.filed, by: .model, on: "c"), filing(.refused, by: .you, on: "d")])
    #expect(try store.unsorted().map(\.id) == ["a", "b", "d"])
}

@Test func severalTasksAtOnceLoseNothing() async throws {
    let store = try store([])
    await withTaskGroup(of: Void.self) { group in
        for number in 0..<20 {
            group.addTask {
                var batch = WorkbenchStore.Batch()
                batch.submissions = [submission("\(number)", attempts: ["x\(number)"])]
                batch.filings = [filing(.filed, by: .rule, on: "\(number)")]
                _ = try? store.add(batch)
            }
        }
    }
    #expect(try store.submissions().count == 20 && store.knownAttempts().count == 20 && store.filings().count == 20)
}

/// Some ten thousand rows in one write. The limit is wide, for a slow Mac that builds something else at the same time.
@Test(.timeLimit(.minutes(1))) func manyRowsAreWrittenAtOnce() throws {
    var batch = WorkbenchStore.Batch()
    batch.submissions = (0..<10_000).map { submission("s\($0)", attempts: ["a\($0)", "b\($0)"]) }
    batch.filings = (0..<10_000).map { filing(.filed, by: .rule, on: "s\($0)") }
    let store = try store([])
    #expect(try store.add(batch).count == 10_000)
    #expect(try store.submissions().allSatisfy { $0.attempts.count == 2 } && store.filings().count == 10_000)
}

// MARK: Notes and papers

@Test func notesAreFoundByTheirWords() throws {
    let store = try store([])
    func note(_ id: String, _ title: String, scenarios: [ScenarioRef] = [], papers: [String] = []) -> ResearchNote {
        ResearchNote(id: id, path: "ponds/\(id).md", title: title, changed: day(2), length: 9, scenarios: scenarios, papers: papers)
    }
    let pond = note("pond", "The Café", scenarios: [scenario, ScenarioRef(challenge: "made-up", code: "T1")], papers: ["arxiv:0000.00001"])
    var batch = WorkbenchStore.Batch()
    batch.notes = [(pond, "Swans\nsing here (loudly) OR not"), (note("lake", "Lake"), "Nothing sings at the cafe"), (note("sea", "Sea"), "Waves")]
    batch.papers = [Paper(id: "arxiv:0000.00001", title: "On swans", authors: "A. Swan", year: 2020, link: "https://example.com/swans")]
    try store.add(batch)
    #expect(try store.notes().map(\.id) == ["lake", "pond", "sea"] && store.note("pond") == pond && store.text(ofNote: "sea") == "Waves")
    #expect(try store.searchNotes("cafe").map(\.id) == ["pond", "lake"])   // the title counts most
    #expect(try store.searchNotes("SING swan").map(\.id) == ["pond"] && store.searchNotes("sing horse").isEmpty)
    // The search's own signs are only words here, or nothing at all.
    for query in ["OR", "(loudly", "\"swans", "sing*", "NOT", "title:café", "—", "  ", "\0"] { _ = try store.searchNotes(query) }
    #expect(try store.searchNotes("(loudly)").first?.glimpse == "Swans sing here (loudly) OR not")

    // A newer version takes the place of the old one, and a paper without a title leaves the one there is.
    try store.file([Filing(.note("pond"), under: "technique-song", by: .you, state: .filed)])
    batch = WorkbenchStore.Batch()
    batch.notes = [(note("pond", "Pond"), "Ducks")]
    batch.papers = [Paper(id: "arxiv:0000.00001", link: "https://example.com/swans")]
    try store.add(batch)
    #expect(try store.searchNotes("swans").isEmpty && store.searchNotes("ducks").map(\.id) == ["pond"] && store.note("pond")?.scenarios.isEmpty == true)
    #expect(try store.papers().first?.title == "On swans" && store.papers().first?.year == 2020)

    // What you filed for a note is there again when its file comes back.
    let returning = batch
    batch = WorkbenchStore.Batch()
    batch.goneNotes = ["pond"]
    try store.add(batch)
    #expect(try store.note("pond") == nil && store.searchNotes("ducks").isEmpty && store.filings().isEmpty)
    try store.add(returning)
    #expect(try store.filings(on: .note("pond")).count == 1)
}

/// The version before knew a note by its path in the folder of that time.
@Test func whatYouSaidAboutANoteIsFoundAgain() throws {
    let store = try store([]), folder = URL(filePath: "/made/up")
    var batch = WorkbenchStore.Batch()
    batch.notes = [(ResearchNote(id: "ponds/a.md", path: "ponds/a.md", title: "Swans", changed: day(1), length: 5, papers: ["paper"]), "Swans")]
    batch.filings = [Filing(.note("ponds/a.md"), under: "technique-song", by: .you, state: .refused)]
    try store.add(batch)
    for _ in 0..<2 {
        try store.settleNotes(in: folder)
        #expect(try store.notes().map(\.id) == ["/made/up/ponds/a.md"] && store.notes().first?.papers == ["paper"] && store.text(ofNote: "/made/up/ponds/a.md") == "Swans")
        #expect(try store.filings().map(\.subject) == [.note("/made/up/ponds/a.md")])
    }
    #expect(try store.forgetNotes(outside: folder) == 0)
}

// MARK: Proposals

@Test func aProposedNameWaitsForYou() throws {
    let store = try store([submission("a"), submission("b"), submission("c")])
    func proposal(_ name: String, _ submissions: [String]) -> Proposal { Proposal(name: name, about: "It sings", parents: ["technique-song"], submissions: submissions, by: .model, byName: "Red Fish") }
    let first = try #require(try store.propose(proposal("Café duet", ["a", "made-up-id"])))
    #expect(first.submissions == ["a"])   // a model can make up an id
    #expect(try store.propose(proposal(" cafe  DUET ", ["b", "a"]))?.submissions == ["a", "b"])
    #expect(try store.proposals().count == 1 && store.proposals()[0].name == "Café duet" && store.proposals()[0].id == first.id)
    #expect(throws: EngineError.self) { try store.propose(proposal("  ", [])) }

    // A name you dropped is not proposed again, unless you do it.
    let other = try #require(try store.propose(proposal("Trio", ["c"])))
    let dropped = try store.drop(proposal: other.id)
    #expect(dropped.names.map(\.before) == [other] && dropped.names.first?.after?.isDropped == true)
    #expect(try store.propose(proposal("trio", ["a"])) == nil && store.proposals().count == 1)
    try store.takeBack(dropped)
    #expect(try store.proposals().map(\.name) == ["Café duet", "Trio"] && store.proposals()[1].submissions == ["c"])

    // The name of another one joins the two.
    #expect(try store.rename(proposal: other.id, to: "Choir").proposal.name == "Choir")
    #expect(try store.rename(proposal: other.id, to: "CAFÉ DUET").proposal.submissions == ["a", "b", "c"] && store.proposals().map(\.id) == [first.id])

    let accepted = try store.accept(proposal: first.id, as: "technique-duet")
    #expect(try store.proposals().isEmpty && accepted.filings.count == 3 && store.filings(under: "technique-duet").allSatisfy { $0.by == .you && $0.state == .filed })
    #expect(throws: EngineError.self) { try store.accept(proposal: first.id, as: "technique-duet") }
    let undone = try store.takeBack(accepted)
    #expect(try store.filings().isEmpty && store.proposals().map(\.submissions) == [["a", "b", "c"]])
    try store.takeBack(undone)   // and done again
    #expect(try store.filings().count == 3 && store.proposals().isEmpty)
}

/// A name that was carried over from a damaged file can have a submission that never came back.
@Test func aNameIsAcceptedWithoutWhatIsGone() throws {
    let folder = temporaryFolder(), store = try WorkbenchStore(folder: folder)
    defer { try? FileManager.default.removeItem(at: folder) }
    var batch = WorkbenchStore.Batch()
    batch.submissions = [submission("a"), submission("b")]
    try store.add(batch)
    let duet = try #require(try store.propose(Proposal(name: "Duet", submissions: ["a", "b"], by: .model)))
    let db = try Database(folder.appending(path: "workbench.db"), readOnly: false, trouble: "")
    try db.run("DELETE FROM submissions WHERE id = ?", [.text("b")])
    #expect(try store.accept(proposal: duet.id, as: "technique-duet").filings.compactMap(\.after?.subject) == [.submission("a")] && store.proposals().isEmpty)
}

/// An assistant filed something and proposed a name in one call. You have acted on the name since, and then take the call back.
@Test func takingBackANameLeavesWhatYouDidSince() throws {
    func call(_ store: WorkbenchStore) throws -> WorkbenchChanges {
        var batch = WorkbenchStore.Batch()
        batch.filings = [filing(.filed, by: .assistant, term: "technique-lake"), filing(.filed, by: .assistant, on: "b", term: "technique-lake")]
        batch.proposals = [Proposal(name: "Duet", submissions: ["a"], by: .assistant), Proposal(name: "Trio", submissions: ["b"], by: .assistant)]
        let (changes, proposed) = try store.write(batch)
        #expect(changes.filings.count == 2 && changes.names.count == 2 && proposed.map(\.name) == ["Duet", "Trio"])
        return changes
    }
    // Nothing happened since: all of it goes, and comes back.
    var store = try store([submission("a"), submission("b"), submission("c")]), made = try call(store)
    let undone = try store.takeBack(made)
    #expect(try store.filings().isEmpty && store.proposals().isEmpty && undone.names.count == 2)
    try store.takeBack(undone)
    #expect(try store.filings().count == 2 && store.proposals().map(\.name).sorted() == ["Duet", "Trio"])

    let acts: [(WorkbenchStore, String) throws -> Void] = [{ _ = try $0.drop(proposal: $1) }, { _ = try $0.accept(proposal: $1, as: "technique-duet") }, { _ = try $0.rename(proposal: $1, to: "Couple") },
                                                           { store, _ in _ = try store.propose(Proposal(name: "duet", submissions: ["c"], by: .model)) }]
    for (number, act) in acts.enumerated() {
        // The name was new, and then it was there before and only got a submission more.
        for isThere in [false, true] {
            store = try SwanCoreTests.store([submission("a"), submission("b"), submission("c")])
            if isThere { try store.propose(Proposal(name: "Duet", submissions: ["b"], by: .model)) }
            made = try call(store)
            let duet = try #require(try store.proposals().first { $0.name == "Duet" })
            try act(store, duet.id)
            let now = try store.proposals().filter { $0.name != "Trio" }, before = try store.filings(under: "technique-duet")
            let back = try store.takeBack(made)
            #expect(try store.filings(under: "technique-lake").isEmpty && store.proposals() == now && store.filings(under: "technique-duet") == before, "\(number) \(isThere)")
            // Doing it again does not touch the name either.
            try store.takeBack(back)
            #expect(try store.filings(under: "technique-lake").count == 2 && store.proposals().filter { $0.name != "Trio" } == now, "\(number) \(isThere)")
        }
    }
}

@Test func aNameYouDroppedStaysDroppedWhenARenameIsTakenBack() throws {
    let store = try store([submission("a"), submission("b")])
    let choir = try #require(try store.propose(Proposal(name: "Choir", submissions: ["a"], by: .model))), duet = try #require(try store.propose(Proposal(name: "Duet", submissions: ["b"], by: .model)))
    try store.drop(proposal: choir.id)
    let renamed = try store.rename(proposal: duet.id, to: "choir")
    #expect(try renamed.proposal.id == duet.id && store.proposals().map(\.name) == ["choir"])
    let undone = try store.takeBack(renamed.changes)
    #expect(try store.proposals() == [duet] && store.propose(Proposal(name: "Choir", by: .model)) == nil)
    try store.takeBack(undone)
    #expect(try store.proposals().map(\.name) == ["choir"])
    // Joined with another one, and parted again.
    let trio = try #require(try store.propose(Proposal(name: "Trio", submissions: ["a"], by: .model)))
    let joined = try store.rename(proposal: trio.id, to: "Choir")
    #expect(try store.proposals().map(\.submissions) == [["b", "a"]])
    try store.takeBack(joined.changes)
    #expect(try store.proposals().map(\.submissions) == [["b"], ["a"]])
    // Somebody took the old name in the meantime, so the new one stays.
    let last = try store.rename(proposal: trio.id, to: "Quartet")
    try store.propose(Proposal(name: "Trio", submissions: ["b"], by: .model))
    #expect(try store.takeBack(last.changes).isEmpty && store.proposals().map(\.name).sorted() == ["Quartet", "Trio", "choir"])
}

// MARK: What models were asked

@Test func askingInVainIsRemembered() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "workbench-asked-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = try WorkbenchStore(folder: folder), pond = ScenarioRef(challenge: "made-up", code: "T1")
    func date(_ number: Double) -> Date { Date(timeIntervalSinceReferenceDate: number) }
    var batch = WorkbenchStore.Batch()
    batch.submissions = [Submission(id: "s1", scenario: pond, last: date(2)), Submission(id: "s2", scenario: pond, last: date(1))]
    batch.asked = [Asked("s1", by: "Owl", answer: .refused, date: date(5)), Asked("s2", by: "Owl", answer: .answered, date: date(6)), Asked("s1", by: "Raven", answer: .unclear, date: date(7))]
    try store.add(batch)
    #expect(try store.asked().map(\.submission) == ["s1", "s2", "s1"])
    // The last answer counts, and it is still there after the app was closed.
    batch = WorkbenchStore.Batch()
    batch.asked = [Asked("s1", by: "Owl", answer: .answered, date: date(9))]
    try store.add(batch)
    #expect(try WorkbenchStore(folder: folder).asked().first == Asked("s1", by: "Owl", answer: .answered, date: date(9)) && store.asked().count == 3)

    // Being asked is not being placed: both still wait. A decision places one, and what a rule found does not.
    #expect(try LibrarianQuestion.waiting(in: store).map { $0.map(\.id) } == [["s1"], ["s2"]])
    let rule = Filing(.submission("s1"), under: "x", by: .rule, state: .filed), yours = Filing(.submission("s2"), under: "x", by: .you, state: .filed)
    #expect(!rule.places && yours.places && !Filing(.submission("s1"), under: "x", by: .model, state: .suggested).places)
}

@Test func aScenarioOfAnOpenedChallengeHasTheCodeItsAttemptsGet() {
    #expect(Librarian.scenario(named: "WB1S2 - The pond - by night", in: "made-up") == KnownScenario(ScenarioRef(challenge: "made-up", code: "WB1S2"), title: "The pond - by night"))
    #expect(Librarian.scenario(named: "The pond", in: "made-up") == KnownScenario(ScenarioRef(challenge: "made-up", code: "The pond"), title: "The pond"))
    #expect(Librarian.scenario(named: "Two words - The pond", in: "made-up").ref.code == "Two words - The pond")
}
