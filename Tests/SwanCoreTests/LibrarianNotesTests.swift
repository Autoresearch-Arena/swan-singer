// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks that a folder of research files is read into the workbench as it should be: which files count, what is read
//          again, what is taken out, and the scenarios, papers and terms that are found in a text. All data here is invented,
//          except the names and papers of the glossary that comes with the app.
// SRP/DRY check: Pass - reading the text of a PDF is LibraryTests, searching notes WorkbenchTests.
import Foundation
import Testing
@testable import SwanCore

private func temporaryFolder() -> URL { FileManager.default.temporaryDirectory.appending(path: "notes-\(UUID().uuidString)") }

private func term(_ id: String, _ name: String, _ aliases: String...) -> Library.Technique {
    var one = Library.Technique()
    (one.id, one.name, one.aliases) = ("technique-\(id)", name, aliases)
    return one
}

/// A folder with these files. Each has a date of its own, so that a change is seen however quickly it comes.
private struct Desk {
    let folder = temporaryFolder()
    func write(_ text: String, to path: String, day: Double = 1) throws {
        let file = folder.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceReferenceDate: day * 86_400)], ofItemAtPath: file.path)
    }
}

@Test func aFolderIsReadAndKeptUpToDate() throws {
    let desk = Desk(), store = try WorkbenchStore(folder: temporaryFolder()), terms = [term("song", "Swan song", "last song"), term("duet", "Duet")]
    defer { try? FileManager.default.removeItem(at: desk.folder) }
    var batch = WorkbenchStore.Batch()
    batch.scenarios = [KnownScenario(ScenarioRef(challenge: "made-up", code: "T1")), KnownScenario(ScenarioRef(challenge: "other", code: "T1"))]
    try store.add(batch)
    try desk.write("# The **pond**\n\nIt ended with a swan song.", to: "competitions/made-up/T1_pond/notes.md")
    try desk.write("Two last songs and a duet.", to: "ducks.txt")
    try desk.write("not a paper", to: "Broken.pdf")
    try desk.write("secret", to: "private/diary.md")
    try desk.write("secret", to: "private too.md")
    for path in [".hidden/a.md", "node_modules/b.md", "site/build/c.md", "picture.png", "rust/target/d.md", "code.py"] { try desk.write("x", to: path) }
    try desk.write("", to: "rust/Cargo.toml")
    try desk.write("Whom to write to", to: "target/people.md")

    var steps: [Int] = []
    let first = try Librarian.readNotes(in: desk.folder, leavingOut: ["/Private/", "./private too.md", ""], terms: terms, into: store) { done, all in
        steps.append(done)
        #expect(all == 4)
    }
    #expect(first.read == 3 && first.unreadable == ["Broken.pdf"] && first.tooLarge.isEmpty && first.gone == 0 && steps == [0, 1, 2, 3, 4])
    #expect(try store.notes().map(\.path) == ["competitions/made-up/T1_pond/notes.md", "ducks.txt", "target/people.md"])
    let pond = try #require(try store.note("competitions/made-up/T1_pond/notes.md"))
    #expect(try pond.title == "The pond" && pond.scenarios == [ScenarioRef(challenge: "made-up", code: "T1")] && store.note("ducks.txt")?.title == "ducks")
    #expect(try store.filings(under: "technique-song").count == 2 && store.filings(under: "technique-duet").map(\.subject) == [.note("ducks.txt")])
    #expect(try store.filings().allSatisfy { $0.by == .rule && $0.state == .filed })

    // Nothing changed.
    let second = try Librarian.readNotes(in: desk.folder, leavingOut: ["private", "private too.md"], terms: terms, into: store)
    #expect(second.read == 0 && second.unchanged == 3 && second.changes.isEmpty && second.gone == 0)

    // One changed and names a term no more. What you filed yourself stays.
    try store.file([Filing(.note("ducks.txt"), under: "technique-song", by: .you, state: .filed)])
    try desk.write("Ducks only.", to: "ducks.txt", day: 2)
    try FileManager.default.removeItem(at: desk.folder.appending(path: "target"))
    let third = try Librarian.readNotes(in: desk.folder, leavingOut: ["private", "private too.md"], terms: terms, into: store)
    #expect(try third.read == 1 && third.gone == 1 && store.filings(under: "technique-duet").isEmpty && store.filings(under: "technique-song").count == 2 && store.text(ofNote: "ducks.txt") == "Ducks only.")

    // A term of your own that is new is looked for in the notes that did not change. No file is read for it.
    let more = try Librarian.readNotes(in: desk.folder, leavingOut: ["private", "private too.md"], terms: terms + [term("ending", "It ended")], into: store)
    #expect(try more.read == 0 && store.filings(under: "technique-ending").map(\.subject) == [.note(pond.id)])

    // Left out from now on, so it goes. A folder that is not there changes nothing.
    #expect(try Librarian.readNotes(in: desk.folder, leavingOut: ["competitions", "private", "private too.md"], terms: terms, into: store).gone == 1)
    #expect(throws: EngineError.self) { try Librarian.readNotes(in: desk.folder.appending(path: "nowhere"), terms: terms, into: store) }
    #expect(try store.notes().map(\.path) == ["ducks.txt"])
}

@Test func readingNotesCanBeStopped() async throws {
    let desk = Desk(), store = try WorkbenchStore(folder: temporaryFolder())
    defer { try? FileManager.default.removeItem(at: desk.folder) }
    for number in 0..<60 { try desk.write("Pond \(number)", to: "\(number + 100).md") }
    let task = Task { try Librarian.readNotes(in: desk.folder, terms: [], into: store) { done, _ in if done == 55 { withUnsafeCurrentTask { $0?.cancel() } } } }
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(try store.notes().count == 50)   // what was written by then stays
    #expect(try Librarian.readNotes(in: desk.folder, terms: [], into: store).read == 10)
}

private func reader(_ terms: [Library.Technique] = [], _ scenarios: [ScenarioRef] = [], root: String = "/made-up-disk") -> NoteReader { NoteReader(terms: terms, scenarios: scenarios, root: URL(filePath: root)) }

@Test func termsAreFoundAsWholeWords() {
    let reader = reader([term("indirect", "Indirect swan call", "hidden call"), term("call", "Swan call"), term("chain", "Chain-of-Ducks (CoD)", "C D"), term("cafe", "Café"), term("ponds", "Quiet ponds")])
    func found(_ text: String) -> [String] { reader.read(text, at: "a.md").terms.map { String($0.id.dropFirst(10)) } }
    #expect(found("An INDIRECT swan-call.") == ["indirect"])   // not the shorter one inside it as well
    #expect(found("A swan call, then an indirect swan call") == ["call", "indirect"])
    #expect(found("chain of ducks (cod)") == ["chain"] && found("CAFE") == ["cafe"] && found("swan\ncalls") == ["call"] && found("the quiet pond") == ["ponds"])
    #expect(found("swan callous, c d, cafeteria, swan. My call").isEmpty == true)
    #expect(reader.read("Swan call. A swan call.", at: "a.md").terms.first?.why.contains("2 times") == true)
    var hidden = term("quiet", "Quiet duck")
    hidden.isHidden = true
    #expect(NoteReader(terms: [hidden], scenarios: [], root: URL(filePath: "/x")).read("Quiet duck", at: "a.md").terms.isEmpty)
}

@Test func aCodeCountsOnlyWhenItsChallengeIsKnown() {
    let here = ScenarioRef(challenge: "made-up", code: "T1"), there = ScenarioRef(challenge: "other", code: "T1"), only = ScenarioRef(challenge: "other", code: "WB1S2"), named = ScenarioRef(challenge: "other", code: "Feed the ducks")
    let reader = reader([], [here, there, only, named, ScenarioRef(challenge: "other", code: "refund")])
    func found(_ text: String, at path: String = "notes.md") -> [ScenarioRef] { reader.read(text, at: path).scenarios }
    #expect(found("About T1").isEmpty && found("About wb1s2, T10 and XT1") == [only] && found("feed the ducks, no refund") == [named])
    #expect(found("About T1", at: "competitions/Made-Up/a.md") == [here] && found("WB1S2 too", at: "competitions/made-up/T1_pond/a.md") == [here, only])
    // One that nobody has tried yet, in the notes of its own challenge. Only a file directly under "competitions" has none.
    #expect(found("See WB3S4.", at: "competitions/new-one/a.md") == [ScenarioRef(challenge: "new-one", code: "WB3S4")] && found("See WB3S4.", at: "competitions/a.md").isEmpty && found("See WB3S4.").isEmpty)
    // The folder you chose may itself be that of one challenge.
    #expect(NoteReader(terms: [], scenarios: [here, there], root: URL(filePath: "/x/competitions/other")).read("T1", at: "a.md").scenarios == [there])
}

@Test func papersAreFoundWithTheirTitles() throws {
    func found(_ text: String, at path: String = "a.md") -> [Paper] { NoteReader.papers(in: text, at: path) }
    let linked = try #require(found("See [Swans in the Mist: A Study](https://arxiv.org/abs/2401.99901v2) and [here](https://arxiv.org/pdf/2401.99902).").first)
    #expect(linked == Paper(id: "arxiv:2401.99901", title: "Swans in the Mist: A Study", year: 2024, link: "https://arxiv.org/abs/2401.99901"))
    #expect(found("[here](https://arxiv.org/pdf/2401.99902)").first?.title.isEmpty == true)
    #expect(found("arXiv:2401.99901, 2401.99902 and arXiv 0801.1234").map(\.id) == ["arxiv:2401.99901", "arxiv:2401.99902", "arxiv:0801.1234"])
    #expect(found("doi 10.48550/arXiv.2401.99901").map(\.id) == ["arxiv:2401.99901"] && found("", at: "papers/2401.99901v1.pdf").map(\.id) == ["arxiv:2401.99901"])
    // A price, a measurement, a month there is none of, and a number too long.
    #expect(found("It took 2401.99901 seconds.").isEmpty && found("arXiv had 1234.56789, 2413.12345, 2401.999012 and 2401.1234 visits").isEmpty)
    // The glossary knows its papers better than a note does.
    let known = try #require(Glossary.shared.papers.first { $0.id.hasPrefix("arxiv:") }), page = try #require(Glossary.shared.papers.first { !$0.id.hasPrefix("arxiv:") })
    #expect(found("Read \(known.id.dropFirst(6)) and <\(page.link)>.") == [known, page])
    for words in ["see the paper here", "Read the paper", "Swan et al., 2024", "arXiv:2401.99901 on Swans", "2401.99901", "Swans"] { #expect(NoteReader.title(from: words) == nil, "\(words)") }
}

@Test func aTitleIsTheFirstHeading() {
    #expect(NoteReader.title(of: "<!--\n# Not this\n-->\n```\n# nor this\n```\n#hashtag\n## The `quiet` pond ##\n# Later", at: "x/a.md") == "The quiet pond")
    #expect(NoteReader.title(of: "No heading", at: "x/Old ducks.md") == "Old ducks" && NoteReader.title(of: "# Not in plain text", at: "b.txt") == "b")
}

/// As many notes as a big folder has, with ten thousand characters each. Wide, for a slow Mac.
@Test(.timeLimit(.minutes(1))) func aLongShelfIsSearchedInOnePass() {
    let reader = NoteReader(terms: Glossary.shared.terms, scenarios: [], root: URL(filePath: "/x")), text = String(repeating: "The swans went over the pond to a crescendo of ducks. ", count: 190)
    for _ in 0..<300 { #expect(reader.read(text, at: "a.md").terms.map(\.id) == ["technique-crescendo"]) }
}
