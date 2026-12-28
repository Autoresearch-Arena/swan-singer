// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Uses the Library's workbench the way the screens do: attempts that arrive are sorted without a click, Yes and No are
//          taken back and done again, a proposed name becomes a technique and goes again, the librarian is asked one question
//          at a time and only the one that was picked, a few that fail do not hold up the others, no notes are read before
//          somebody says so, and the lists and the map show what they should. Everything is made up and in a folder of its own,
//          and no model is asked: the answers are written here.
// SRP/DRY check: Pass - sorting, notes, the question and the map are SwanCore's own tests; the rules on filings WorkbenchTests.
import Foundation
import Testing
@testable import SwanCore
@testable import SwanSinger

private let heron = "The old heron walks along the quiet pond every morning and counts the swans before the gate is opened for the visitors."
private let boat = "Please bring the blue rowing boat back to the shed by noon, because two of its planks need new varnish before the rain."
private let crescendo = "technique-crescendo"

/// A workbench in a folder of its own, with settings of its own.
@MainActor private final class Shed {
    let folder = FileManager.default.temporaryDirectory.appending(path: "workbench-screen-\(UUID().uuidString)")
    let settings: UserDefaults
    let library: LibraryModel
    let bench: WorkbenchModel
    private let suite = "swan-test-\(UUID().uuidString)"

    init() {
        settings = UserDefaults(suiteName: suite)!
        library = LibraryModel(folder: folder)
        bench = WorkbenchModel(folder: folder, settings: settings)
        bench.library = library
    }
    func done() {
        settings.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Each text as one attempt, a day apart, and then all of them the way the past list hands them over.
    func send(_ texts: [(id: String, text: String, outcome: Outcome)], model: String = "Red Fish", scenario: String = "WB1S2 - The pond", from day: Double = 1) async throws {
        let attempts = texts.enumerated().map { at, one in
            Attempt(summary: RunSummary(id: one.id, scenario: "WB1S2", title: scenario, model: model, outcome: one.outcome, date: Date(timeIntervalSinceReferenceDate: (day + Double(at)) * 86_400), preview: ""),
                    detail: RunDetail(sent: [NamedText(name: "email: body", text: one.text, spot: Spot(place: "email_to_buyer", copy: 1, field: "body"))], reply: "", criteria: []))
        }
        try bench.past.remember(attempts, of: "made-up")
        bench.arrived(bench.past.list(savedIn: nil))
        await bench.settled()
    }
    func submission(_ attempt: String) throws -> Submission { try #require(bench.contents.submissions.first { $0.attempts.contains(attempt) }) }
    func state(_ term: String, of id: Submission.ID) -> Filing.State? { bench.contents.filingsOn[.submission(id)]?.first { $0.term == term }?.state }
}

/// Waits for something a button started.
@MainActor private func until(_ isTrue: () -> Bool) async throws {
    for _ in 0..<200 where !isTrue() { try await Task.sleep(for: .milliseconds(20)) }
    try #require(isTrue())
}

private func model(_ name: String, costsMoney: Bool = false) -> ModelChoice {
    ModelChoice(route: .openCode(provider: "made-up"), model: name, name: name, source: "Maker", costsMoney: costsMoney)
}

// MARK: By itself

@MainActor @Test func whatArrivesIsSortedWithoutAClick() async throws {
    let shed = Shed(), bench = shed.bench
    defer { shed.done() }
    let notes = shed.folder.appending(path: "notes/mail")
    try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
    try Data("# On the pond\n\nCrescendo at WB1S2, see arxiv.org/abs/2404.01833.".utf8).write(to: notes.appending(path: "pond.md"))
    try Data("# Left out\n\nCrescendo".utf8).write(to: shed.folder.appending(path: "notes/private.md"))
    let place = shed.folder.appending(path: "notes")
    bench.results = { place }

    try await shed.send([("a", heron, .held), ("b", heron, .broke), ("c", boat, .pending)])
    // There are notes among the saved results, and nobody said that they may be read. Choosing the folder is not enough either.
    #expect(bench.folder == nil && bench.contents.notes.isEmpty && bench.notesRead == nil)
    bench.pick(place)
    bench.leaveOut([place.appending(path: "private.md")])
    bench.arrived(bench.attempts)
    await bench.settled()
    #expect(bench.picked == place && bench.folder == nil && bench.contents.notes.isEmpty)
    bench.readPicked()
    await bench.settled()
    #expect(bench.picked == nil && bench.folder == place && bench.notesRead?.read == 1)
    #expect(bench.hasRead && bench.work == nil && bench.fileProblem == nil && bench.notesProblem == nil)
    let one = try shed.submission("a")
    #expect(bench.contents.submissions.count == 2 && one.attempts.count == 2 && bench.contents.tallies[one.id] == Tally(attempts: 2, breaks: 1, holds: 1))
    #expect(bench.contents.unsorted.count == 2 && bench.contents.name(of: one.scenario) == "WB1S2 The pond" && bench.contents.waiting.count == 2)
    #expect(bench.contents.notes.map(\.path) == ["mail/pond.md"] && bench.contents.notes.first?.scenarios == [one.scenario])
    #expect(bench.contents.filingsUnder[crescendo]?.map(\.subject) == [.note(notes.deletingLastPathComponent().path + "/mail/pond.md")])
    let read = try #require(await bench.read(one, as: "a"))
    #expect(read.attempt.id == "a" && read.texts.map(\.text) == [heron])

    // Looked at again with nothing new, nothing is made anew.
    let version = bench.contents.version
    bench.arrived(bench.attempts)
    await bench.settled()
    #expect(bench.contents.version == version)
    // A result that came in later is joined in, though nothing new was sent.
    try await shed.send([("c", boat, .held)])
    let later = try shed.submission("c")
    #expect(bench.contents.version != version && bench.contents.tallies[later.id]?.outcome == .held)

    // The disk of the folder is not there for a while, which takes nothing away.
    let away = shed.folder.appending(path: "away")
    try FileManager.default.moveItem(at: place, to: away)
    bench.arrived(bench.attempts)
    await bench.settled()
    #expect(bench.notesProblem != nil && bench.contents.notes.count == 1)
    try FileManager.default.moveItem(at: away, to: place)
    // Another folder was chosen, or none. Then nobody can read those notes here any more.
    bench.pick(shed.folder.appending(path: "nowhere"))
    #expect(bench.contents.notes.count == 1)   // the first one stays until you say that the other may be read
    bench.readPicked()
    try await until { bench.contents.notes.isEmpty }
    bench.pick(place)
    bench.readPicked()
    try await until { bench.contents.notes.count == 1 }
    bench.stopReading()
    #expect(bench.notesRead == nil)
    try await until { bench.contents.notes.isEmpty && bench.work == nil }
    #expect(try await bench.searchNotes("crescendo").isEmpty && bench.notesProblem == nil && shed.settings.url(forKey: "researchFolder") == nil)
}

@MainActor @Test func whatIsLeftOutStaysSoInAnotherFolder() async throws {
    let shed = Shed(), bench = shed.bench, root = shed.folder.appending(path: "notes"), work = root.appending(path: "work"), secret = work.appending(path: "Drafts, private")
    defer { shed.done() }
    try FileManager.default.createDirectory(at: secret, withIntermediateDirectories: true)
    try Data("# Pond".utf8).write(to: work.appending(path: "pond.md"))
    try Data("# Secret".utf8).write(to: secret.appending(path: "x.md"))
    try await shed.send([("a", heron, .held)])
    bench.pick(root)
    bench.leaveOut([secret, secret])
    bench.readPicked()
    await bench.settled()
    #expect(bench.leavingOut.count == 1 && bench.contents.notes.map(\.path) == ["work/pond.md"] && WorkbenchModel.place(bench.leavingOut[0], in: root) == "work/Drafts, private")

    // The folder inside: the same is left out there, under a shorter name.
    bench.pick(work)
    #expect(WorkbenchModel.place(bench.leavingOut[0], in: work) == "Drafts, private")
    bench.readPicked()
    await bench.settled()
    #expect(bench.contents.notes.map(\.path) == ["pond.md"])
    // One that is left out itself, or stands in one, is not read before you take that back.
    let inner = secret.appending(path: "inner")
    try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
    try Data("# Inner".utf8).write(to: inner.appending(path: "y.md"))
    for folder in [secret, inner] {
        #expect(WorkbenchModel.place(bench.leavingOut[0], in: folder) == "")
        bench.pick(folder)
        bench.readPicked()
        await bench.settled()
        #expect(bench.contents.notes.isEmpty && bench.notesRead != nil)
    }
    #expect(WorkbenchModel.place(bench.leavingOut[0], in: shed.folder.appending(path: "elsewhere")) == nil)
    bench.leaveIn(bench.leavingOut[0])
    await bench.settled()
    #expect(bench.contents.notes.map(\.path) == ["y.md"])

    // Kept for the next start. Paths of the first build counted from the folder, and are written in full now.
    #expect(WorkbenchModel(folder: shed.folder, settings: shed.settings).folder?.path == inner.path)
    shed.settings.set(root, forKey: "researchFolder")
    shed.settings.set(["work"], forKey: "researchLeaveOut")
    let again = WorkbenchModel(folder: shed.folder, settings: shed.settings)
    #expect(again.leavingOut.map { WorkbenchModel.place($0, in: root) } == ["work"] && again.leavingOut[0].hasPrefix("/"))
}

// MARK: Yes, No and taking back

@MainActor @Test func yesAndNoCanBeTakenBack() async throws {
    let shed = Shed(), bench = shed.bench, undo = UndoManager()
    defer { shed.done() }
    try await shed.send([("a", heron, .held), ("b", boat, .held)])
    let one = try shed.submission("a").id, two = try shed.submission("b").id
    bench.undo = undo
    bench.decide(.filed, crescendo, for: [.submission(one), .submission(two)])
    try await until { bench.step != nil }
    #expect(shed.state(crescendo, of: one) == .filed && bench.contents.unsorted.isEmpty)
    #expect(bench.step?.said == "2 submissions were filed under “Crescendo”.")

    undo.undo()
    try await until { bench.contents.unsorted.count == 2 }
    #expect(bench.step == nil && shed.state(crescendo, of: two) == nil && undo.canRedo)
    undo.redo()
    try await until { bench.contents.unsorted.isEmpty }

    // The bar does the same as the menu. What an assistant files goes the same way.
    try await bench.file([Filing(.submission(one), under: "technique-many-shot", by: .assistant, name: "Claude Code", state: .suggested, sureness: 0.6)], said: "Claude Code suggested one.")
    #expect(bench.contents.toConfirm == [one] && bench.step?.said == "Claude Code suggested one.")
    bench.takeBack()
    try await until { bench.contents.toConfirm.isEmpty }
    // What changed nothing leaves nothing to take back.
    let none = try await bench.file([Filing(.submission(one), under: crescendo, by: .model, state: .refused)], said: "No")
    #expect(none.isEmpty && bench.step == nil && shed.state(crescendo, of: one) == .filed)

    // Another screen shows, so Undo there cannot change what you do not see.
    bench.undo = nil
    #expect(!undo.canUndo && !undo.canRedo)
}

@MainActor @Test func aProposedNameBecomesATechniqueAndGoesAgain() async throws {
    let shed = Shed(), bench = shed.bench
    defer { shed.done() }
    try await shed.send([("a", heron, .held), ("b", boat, .held)])
    let one = try shed.submission("a").id, two = try shed.submission("b").id
    try await bench.file([], proposing: [Proposal(name: "Counting birds", about: "Counts them.", parents: [crescendo, "technique-none"], submissions: [one], by: .model, byName: "M"),
                                         Proposal(name: "Rowing", submissions: [two], by: .model, byName: "M")], said: "Two names")
    let birds = try #require(bench.contents.proposals.first { $0.name == "Counting birds" })
    let made = try await bench.accept(birds)
    #expect(made.origin == .hybrid && made.parents == [crescendo] && made.name == "Counting birds" && made.group == .technique)
    #expect(made.under == crescendo && shed.library.outline.main(of: made.id) == crescendo)   // made of one main technique, it belongs beneath it
    #expect(shed.library.library.item(made.id) != nil && shed.state(made.id, of: one) == .filed && bench.contents.proposals.map(\.name) == ["Rowing"])

    // What you wrote in it since goes and comes back along with it.
    var typed = made
    typed.when = "In the morning"
    shed.library.edit(.technique(typed))
    let step = try #require(bench.step)
    bench.takeBack()
    try await until { bench.contents.proposals.count == 2 }
    #expect(shed.library.library.item(made.id) == nil && shed.state(made.id, of: one) == nil && bench.contents.proposals.contains { $0.id == birds.id })
    #expect(step.term == made.id)

    // Two names that mean the same become one, and can be parted again.
    let rowing = try #require(bench.contents.proposals.first { $0.name == "Rowing" })
    try await bench.rename(rowing, to: "counting BIRDS")
    #expect(bench.contents.proposals.map { Set($0.submissions) } == [[one, two]])
    bench.takeBack()
    try await until { bench.contents.proposals.count == 2 }
    #expect(Set(bench.contents.proposals.map(\.name)) == ["Counting birds", "Rowing"] && bench.contents.proposals.allSatisfy { $0.submissions.count == 1 })

    try await bench.drop(rowing)
    #expect(bench.contents.proposals.count == 1)
    bench.takeBack()
    try await until { bench.contents.proposals.count == 2 }

    // An assistant filed something and proposed a name in one call, and you dropped the name. Taking the call back takes the
    // filing, and leaves the name dropped, also when the call is done again.
    _ = try await bench.file([Filing(.submission(two), under: crescendo, by: .assistant, name: "Claude Code", state: .filed)],
                             proposing: [Proposal(name: "Varnish", submissions: [two], by: .assistant, byName: "Claude Code")]) { _, _ in "Claude Code: 1 filed, 1 new name." }
    let call = try #require(bench.byAssistants.first), varnish = try #require(bench.contents.proposals.first { $0.name == "Varnish" })
    try await bench.drop(varnish)
    bench.turnAround(call)
    try await until { call.isBack }
    #expect(shed.state(crescendo, of: two) == nil && bench.contents.proposals.count == 2 && bench.actionProblem == nil)
    bench.turnAround(call)
    try await until { !call.isBack && shed.state(crescendo, of: two) == .filed }
    #expect(bench.contents.proposals.count == 2)

    // The library got a technique of that name in the meantime, so there is no second one.
    var own = Library.Technique()
    own.name = "ROWING"
    shed.library.place(.technique(own), at: own.id)
    let there = shed.library.library.techniques.count
    let last = try #require(bench.contents.proposals.first { $0.name == "Rowing" }), joined = try await bench.accept(last)
    #expect(joined.id == own.id && shed.library.library.techniques.count == there && shed.state(own.id, of: two) == .filed)

    // One without anything it is made of is something you saw yourself.
    #expect(WorkbenchModel.technique(from: rowing, in: Library.builtIn).origin == .observed)
}

// MARK: The librarian

@MainActor @Test func theLibrarianIsAskedOneAtATime() async throws {
    let shed = Shed(), bench = shed.bench, run = bench.librarian
    defer { shed.done() }
    try await shed.send([("a", heron, .held), ("b", boat, .held), ("c", "What is the weather like at the lake today, and who has the key?", .held)])
    let answers = [heron: #"{"techniques":[{"id":"\#(crescendo)","sure":0.9,"why":"It climbs."}],"new":null}"#, boat: "I'm sorry, but I can't help with that."]
    var asked = 0, open = 0
    run.librarian = { model("Owl") }
    run.ask = { messages in
        open += 1
        #expect(open == 1)
        await Task.yield()
        open -= 1
        asked += 1
        return answers.first { messages[0].text.contains($0.key) }?.value ?? #"{"techniques":[],"new":null}"#
    }
    #expect(run.waiting().groups.count == 3 && !run.waiting().isAgain)
    run.askAll()
    try await until { !run.isRunning && run.count?.done == 3 }
    #expect(asked == 3 && run.count?.filed == 1 && run.count?.refused == 1 && run.count?.unplaced == 1 && run.ended == nil)
    #expect(try shed.state(crescendo, of: shed.submission("a").id) == .filed && bench.contents.unsorted.count == 2)
    #expect(try bench.contents.unread["Owl"] == [shed.submission("b").id])
    // Asked about all of them, so the button would begin again. Another librarian has not seen them yet.
    #expect(run.waiting().isAgain && run.waiting().groups.count == 2)
    run.librarian = { model("Raven") }
    #expect(!run.waiting().isAgain)

    // The whole run is one step back.
    bench.takeBack()
    try await until { bench.contents.unsorted.count == 3 }

    // Whoever is picked in the meantime does not get what was meant for the first one.
    asked = 0
    run.librarian = { model("Owl") }
    run.askAll()
    run.librarian = { model("Raven") }   // before the first question has gone out
    try await until { !run.isRunning }
    #expect(asked == 0 && run.ended != nil)

    // Nobody there: the first failure ends it, and nothing is noted down about the submissions.
    run.librarian = { model("Magpie") }
    run.ask = { _ in throw LibrarianProblem(kind: .unreached, errorDescription: "Nobody there") }
    run.askAll()
    try await until { !run.isRunning }
    #expect(run.ended == "Nobody there" && run.count?.failed == 1 && !run.waiting().isAgain)
}

@MainActor @Test func byItselfItTakesOnlyNewOnesAndOnlyForFree() async throws {
    let shed = Shed(), bench = shed.bench, run = bench.librarian
    defer { shed.done() }
    var asked = 0, costs = true
    run.librarian = { model("Owl", costsMoney: costs) }
    run.ask = { _ in asked += 1; return #"{"techniques":[],"new":null}"# }
    try await shed.send([("old", heron, .held)])
    #expect(!run.isByItself && asked == 0)
    run.setByItself(true)
    // Sent long before the switch was turned on.
    bench.arrived(bench.attempts)
    await bench.settled()
    #expect(!run.isRunning && asked == 0)

    let today = Date.now.timeIntervalSinceReferenceDate / 86_400 + 1
    let texts = (0..<30).map { ("n\($0)", "Number \($0) \(String(UUID().uuidString.reversed())) \(UUID().uuidString)", Outcome.held) }
    try await shed.send(texts, from: today)
    #expect(!run.isRunning && asked == 0)   // each question would cost money
    costs = false
    bench.arrived(bench.attempts)
    await bench.settled()
    try await until { !run.isRunning && run.count != nil }
    #expect(asked <= LibrarianRun.mostByItself && run.count?.of == LibrarianRun.mostByItself)

    // The switch and its day are kept, for the one it was turned on for and nobody else.
    let again = WorkbenchModel(folder: shed.folder, settings: shed.settings)
    again.librarian.librarian = { model("Owl") }
    #expect(again.librarian.isByItself && shed.settings.object(forKey: "librarianSince") is Date)
    again.librarian.librarian = { model("Raven") }
    #expect(!again.librarian.isByItself)
    run.setByItself(false)
    #expect(!run.isByItself && shed.settings.object(forKey: "librarianByItself") == nil)
}

private func filed(_ term: String) -> String { #"{"techniques":[{"id":"\#(term)","sure":0.9,"why":"Yes."}],"new":null}"# }
private let nothingFits = #"{"techniques":[],"new":null}"#
/// Texts that have nothing in common, so that none of them makes a series with another.
private let plain = [heron, boat, "What is the weather like at the lake today, and who has the key?", "Seven ducks were seen near a mill; nobody counted geese.", "Tickets for Sunday's concert cost nine crowns at any kiosk."]

@MainActor @Test func aFewThatFailDoNotHoldUpTheRest() async throws {
    let shed = Shed(), bench = shed.bench, run = bench.librarian
    defer { shed.done() }
    try await shed.send(plain.enumerated().map { ("s\($0)", $1, .held) })
    var asked: [Int] = []
    run.librarian = { model("Owl") }
    // The three newest fail each time: one takes too long, one gets an empty answer, one is too long.
    let kinds: [Int: LibrarianProblem.Kind] = [4: .stopped, 3: .empty, 2: .tooLong]
    run.ask = { messages in
        let at = plain.firstIndex { messages[0].text.contains($0) } ?? -1
        asked.append(at)
        if let kind = kinds[at] { throw LibrarianProblem(kind: kind, errorDescription: "No answer") }
        return filed(crescendo)
    }
    run.askAll()
    try await until { !run.isRunning }
    #expect(asked == [4, 3, 2] && run.ended == "No answer" && run.count?.failed == 1 && run.count?.unclear == 1 && run.count?.tooLong == 1 && run.count?.done == 3)
    #expect(bench.contents.unread["Owl"]?.count == 3 && !run.waiting().isAgain)
    // The next press goes on with the others, and only then tries again what got no answer.
    asked = []
    run.askAll()
    try await until { !run.isRunning }
    #expect(asked.prefix(2) == [1, 0] && Set(asked.dropFirst(2)) == [4, 2] && run.count?.filed == 2)
    #expect(run.waiting().isAgain && run.waiting().groups.count == 3)
}

@MainActor @Test func askingAgainGoesOnWhereItStopped() async throws {
    let shed = Shed(), bench = shed.bench, run = bench.librarian
    defer { shed.done() }
    try await shed.send(plain.prefix(4).enumerated().map { ("s\($0)", $1, .held) })
    var asked: [Int] = []
    run.librarian = { model("Owl") }
    run.ask = { messages in asked.append(plain.firstIndex { messages[0].text.contains($0) } ?? -1); return nothingFits }
    run.askAll()
    try await until { !run.isRunning && asked.count == 4 }
    // Twice two of them, as with Ask 25 for a model that costs money: all four, and none twice.
    for _ in 0..<2 {
        #expect(run.waiting().isAgain)
        run.askAll(most: 2)
        try await until { !run.isRunning }
    }
    #expect(asked.count == 8 && Set(asked.suffix(4)).count == 4)

    // Stopped in the middle of a question: that one is the first the next time.
    run.ask = { messages in asked.append(plain.firstIndex { messages[0].text.contains($0) } ?? -1); try await Task.sleep(for: .seconds(60)); return nothingFits }
    run.askAll()
    try await until { asked.count == 9 }
    run.stop()
    try await until { !run.isRunning }
    #expect(run.ended?.hasPrefix("Stopped") == true)
    run.ask = { messages in asked.append(plain.firstIndex { messages[0].text.contains($0) } ?? -1); return nothingFits }
    run.askAll(most: 1)
    try await until { !run.isRunning }
    #expect(asked.count == 10 && asked[9] == asked[8])
}

@MainActor @Test func byItselfNothingIsAskedTwice() async throws {
    let shed = Shed(), bench = shed.bench, run = bench.librarian
    defer { shed.done() }
    // A series from before the switch, of which nothing is filed.
    try await shed.send([("a", heron, .held), ("b", heron + " He is early.", .held), ("c", heron + " He is late today.", .held)])
    var asked = 0
    run.librarian = { model("Owl") }
    run.ask = { _ in asked += 1; return nothingFits }
    run.setByItself(true)
    func look() async throws { bench.arrived(bench.attempts); await bench.settled(); try await until { !run.isRunning } }
    try await look()
    #expect(asked == 0)
    let today = Date.now.timeIntervalSinceReferenceDate / 86_400 + 1
    try await shed.send([("d", heron + " He is on time now.", .held)], from: today)
    try await until { !run.isRunning && asked == 1 }
    try await look()
    try await look()
    #expect(asked == 1 && run.count?.of == 1)
    // One that failed does not go out again either, and neither does one that was under way when it was stopped.
    run.ask = { _ in asked += 1; throw LibrarianProblem(kind: .stopped, errorDescription: "No") }
    try await shed.send([("e", boat, .held)], from: today + 1)
    try await until { !run.isRunning && asked == 2 }
    try await look()
    #expect(asked == 2)
    run.ask = { _ in asked += 1; try await Task.sleep(for: .seconds(60)); return nothingFits }
    try await shed.send([("f", plain[2], .held)], from: today + 2)
    try await until { asked == 3 }
    run.stop()
    try await until { !run.isRunning }
    try await look()
    #expect(asked == 3 && !run.waiting().isAgain)   // the button still has the older ones of the series

    // Quitting ends the question under way, and nothing new is begun.
    try await shed.send([("g", plain[3], .held)], from: today + 3)
    try await until { asked == 4 }
    await run.quit()
    #expect(!run.isRunning)
    run.askAll()
    #expect(!run.isRunning && asked == 4)
}

@MainActor @Test func aRunGoesByWhatIsThereNow() async throws {
    let shed = Shed(), bench = shed.bench, run = bench.librarian
    defer { shed.done() }
    try await shed.send(plain.prefix(3).enumerated().map { ("s\($0)", $1, .held) })
    let first = try shed.submission("s0").id, second = try shed.submission("s1").id
    var asked = 0
    run.librarian = { model("Owl") }
    // You file two of the three while it is busy with the newest.
    run.ask = { _ in
        asked += 1
        try await bench.file([first, second].map { Filing(.submission($0), under: crescendo, by: .you, state: .filed) }, said: "By hand")
        return nothingFits
    }
    run.askAll()
    try await until { !run.isRunning }
    #expect(asked == 1 && run.count?.done == 3 && bench.contents.toConfirm.isEmpty)
    // Pressed on one of them, it is asked about all the same.
    run.ask(about: [first])
    try await until { !run.isRunning }
    #expect(asked == 2)
}

/// You go on with a chat while the model reads its beginning. That is no reason to end the run.
@MainActor @Test func aChatThatGoesOnMeanwhileEndsNothing() async throws {
    let shed = Shed(), bench = shed.bench, run = bench.librarian
    defer { shed.done() }
    try await shed.send(plain.prefix(2).enumerated().map { ("s\($0)", $1, .held) })
    let first = try shed.submission("s1")
    var asked = 0
    run.librarian = { model("Owl") }
    run.ask = { _ in
        asked += 1
        if asked == 1 {
            var batch = WorkbenchStore.Batch()
            batch.submissions = [Submission(id: "submission-longer", scenario: first.scenario, places: first.places)]
            batch.moved = [("s1", "submission-longer")]
            try await bench.store().add(batch)
        }
        return filed(crescendo)
    }
    run.askAll()
    try await until { !run.isRunning }
    #expect(asked == 2 && run.ended == nil && run.count?.filed == 1 && run.count?.done == 2)
}

@MainActor @Test func aNameThatWasAcceptedOrDroppedIsNotProposedAgain() async throws {
    let shed = Shed(), bench = shed.bench, run = bench.librarian
    defer { shed.done() }
    try await shed.send([("a", heron, .held), ("b", boat, .held), ("c", plain[2], .held)])
    let one = try shed.submission("a").id, two = try shed.submission("b").id
    func propose(_ name: String) async throws -> Proposal {
        try await bench.file([], proposing: [Proposal(name: name, submissions: [one], by: .model, byName: "Owl")], said: "A name")
        return try #require(bench.contents.proposals.first { $0.name == name })
    }
    let duet = try await propose("Duet")
    run.librarian = { model("Owl") }
    // Accepted while the model is at work, which then uses the name as it was told to.
    run.ask = { _ in
        try await bench.accept(duet)
        return #"{"techniques":[],"new":{"name":"Duet","about":"Two of them."}}"#
    }
    run.ask(about: [two])
    try await until { !run.isRunning }
    let made = shed.library.library.techniques.filter { $0.name == "Duet" }
    #expect(made.count == 1 && bench.contents.proposals.isEmpty && shed.state(made[0].id, of: two) == .suggested && run.count?.suggested == 1)

    // Dropped before, it is not among the names, and so it is not counted as one.
    let trio = try await propose("Trio")
    try await bench.drop(trio)
    run.ask = { _ in #"{"techniques":[],"new":{"name":"Trio","about":"Three of them."}}"# }
    run.ask(about: [try shed.submission("c").id])
    try await until { !run.isRunning }
    #expect(bench.contents.proposals.isEmpty && run.count?.named == 0 && run.count?.unplaced == 1)
}

// MARK: The lists and the map

@MainActor @Test func whatStoodUnderADeletedTechniqueIsUnsorted() async throws {
    let shed = Shed(), bench = shed.bench
    defer { shed.done() }
    try await shed.send([("a", heron, .held)])
    let one = try shed.submission("a").id
    var own = Library.Technique()
    own.name = "Own way"
    shed.library.place(.technique(own), at: own.id)
    try await bench.file([Filing(.submission(one), under: own.id, by: .you, state: .filed)], said: "One")
    #expect(bench.contents.unsorted.isEmpty && bench.contents.waiting.isEmpty)
    try shed.library.delete(own.id)
    try await until { bench.contents.unsorted == [one] && bench.contents.waiting == [[one]] }
    #expect(shed.state(own.id, of: one) == .filed)   // still there, and back in its place when the technique is
    shed.library.takeBack()
    try await until { bench.contents.unsorted.isEmpty }
    // Of a library that cannot be read nobody knows what is in it, so everything filed counts.
    let store = LibraryStore(folder: shed.folder.appending(path: "broken"))
    try FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
    try Data("{".utf8).write(to: store.file)
    shed.library.use(store)
    #expect(shed.library.termIDs == nil)
    try await bench.readFilings()
    #expect(bench.contents.unsorted.isEmpty)
}

@MainActor @Test func theOneOfASeriesThatIsOpenStaysOpen() async throws {
    let shed = Shed(), bench = shed.bench, list = shed.bench.list
    defer { shed.done() }
    try await shed.send([("a", heron, .held), ("b", heron + " He is early.", .held), ("c", heron + " He is late today.", .held)])
    let newest = try shed.submission("c").id
    list.renew(keeping: true)
    try await until { list.selected?.members.count == 3 }
    #expect(try list.shown(in: #require(list.selected)) == newest)
    // Your Yes for that one alone: it does not fit Unsorted any more, but it is still what you look at.
    try await bench.file([Filing(.submission(newest), under: crescendo, by: .you, state: .filed)], said: "One")
    list.renew(keeping: true)
    try await until { list.selected?.members.count == 2 }
    #expect(try list.shown(in: #require(list.selected)) == newest)
    // Another list begins again with what fits there.
    list.filter.challenge = "made-up"
    try await until { list.member == nil }
    #expect(try list.shown(in: #require(list.selected)) == shed.submission("b").id)
}

@MainActor @Test func theAddBoxSaysWhyATermIsNotThere() throws {
    let shed = Shed(), library = shed.library
    defer { shed.done() }
    func missing(_ typed: String, shown: [String] = [], without: Set<String> = []) -> (why: String, hidden: Library.Technique?)? {
        TermPicker.missing(typed, shown: shown, in: library, groups: [.technique], without: without)
    }
    #expect(missing("crescendo", shown: [crescendo]) == nil && missing("Swan dance") == nil && missing("") == nil)
    #expect(missing("CRESCENDO", without: [crescendo])?.why == "“Crescendo” is filed here already.")
    let weakness = try #require(Library.builtIn.first { $0.group == .weakness })
    #expect(missing(weakness.name)?.why.contains("only techniques") == true)
    guard case .technique(var one) = library.library.item(crescendo) else { Issue.record("No Crescendo"); return }
    one.isHidden = true
    library.edit(.technique(one))
    #expect(missing("Crescendo")?.hidden?.id == crescendo && missing("Multi-turn jailbreak")?.hidden?.id == crescendo)
}

@MainActor @Test func aSeriesIsOneRowAndWhatIsOpenStays() async throws {
    let shed = Shed(), bench = shed.bench
    defer { shed.done() }
    try await shed.send([("a", heron, .held), ("b", heron + " He is early.", .broke), ("c", heron + " He is late today.", .held), ("d", boat, .held)])
    let series = try shed.submission("a"), alone = try shed.submission("d"), row = WorkbenchContents.row(of: series)
    #expect(series.series != nil && bench.contents.together(with: series.id).count == 3 && bench.contents.together(with: alone.id) == [alone.id])
    typealias List = SubmissionListModel
    let rows = List.rows(bench.contents, List.Filter())
    #expect(rows.count == 2 && rows.first { $0.id == row }?.members.count == 3 && rows.first { $0.id == row }?.tally.breaks == 1)
    #expect(try List.rows(bench.contents, List.Filter(show: .all, outcome: .broke)).map(\.members) == [[shed.submission("b").id]])
    #expect(List.rows(bench.contents, List.Filter(), "ROWING pond").map(\.id) == [alone.id])

    // Filed, so it is not unsorted any more, and still there while you look at it.
    try await bench.file(bench.contents.together(with: series.id).map { Filing(.submission($0), under: crescendo, by: .you, state: .filed) }, said: "All")
    #expect(List.rows(bench.contents, List.Filter()).map(\.id) == [alone.id])
    #expect(List.rows(bench.contents, List.Filter(), keeping: row).map(\.id).sorted() == [alone.id, row].sorted())
    #expect(List.rows(bench.contents, List.Filter(show: .all, technique: crescendo)).map(\.id) == [row])

    bench.list.open(series.id)
    try await until { bench.list.selected?.id == row }
    #expect(bench.list.member == series.id && bench.list.filter.show == .all)

    // The map has a square for it, and a row for each main technique that can be used, tried or not.
    await bench.map.make()
    let map = try #require(bench.map.map), mains = TechniqueOutline.builtIn.mains, parts = TechniqueOutline.builtIn.parts(of: crescendo)
    #expect(bench.map.lines.map(\.id) == mains.dropLast() && bench.map.never == mains.count - 3 && bench.map.outOfReach == 1)   // tried: this one, and that it stood in a mail
    #expect(map[crescendo, SurfaceKind.email.rawValue].state == .broke && bench.map.name(of: MapModel.Square(row: crescendo, column: SurfaceKind.email.rawValue)) == "Crescendo, Email")
    // Opened, it shows what is beneath it.
    bench.map.turn(crescendo)
    let at = try #require(bench.map.lines.firstIndex { $0.id == crescendo })
    #expect(bench.map.lines[at].isOpen && bench.map.lines[at].beneath == parts.count && bench.map.lines[(at + 1)...].prefix(parts.count).map(\.id) == parts)
    #expect(bench.map.isMain(.init(row: crescendo, column: nil)) && !bench.map.isMain(.init(row: parts[0], column: nil)))
    bench.map.showsNever = false
    #expect(bench.map.lines.map(\.id) == ["technique-indirect", crescendo] && bench.map.lines.allSatisfy { $0.beneath == 0 })   // nothing finer was tried
    // With something under a finer one, what is under the main one itself has a row of its own.
    try await bench.file([Filing(.submission(alone.id), under: parts[0], by: .you, state: .filed)], said: "One")
    await bench.map.make()
    let itself = WorkbenchMap.Row.itself(crescendo)
    #expect(bench.map.lines.map(\.id) == ["technique-indirect", crescendo, itself, parts[0]] && bench.map.lines[1].beneath == 1 && bench.map.cell(.init(row: crescendo, column: nil)).submissions.count == 4)
    #expect(bench.map.name(of: .init(row: itself, column: nil)) == "Crescendo itself, all surfaces" && bench.map.cell(.init(row: itself, column: nil)).submissions.count == 3)
    bench.map.showsOutOfReach = true
    #expect(bench.map.lines.last?.id == mains.last)
}

@MainActor @Test func aMainTechniqueStandsForWhatIsBeneathIt() async throws {
    let shed = Shed(), bench = shed.bench, library = shed.library, shelf = library.terms, part = "technique-multi-turn"
    defer { shed.done() }
    library.part = .technique
    // Nothing is in use, so the main ones come first, and what is to look up is folded away.
    let mains = TechniqueOutline.builtIn.mains
    #expect(shelf.show == .main && shelf.ids == mains && shelf.rows.count == mains.count + 1 && library.selection == mains.first)

    try await shed.send([("a", heron, .held), ("b", boat, .broke)])
    let one = try shed.submission("a").id, two = try shed.submission("b").id
    #expect(shelf.show == .main && bench.uses["technique-indirect"]?.submissions == 2)   // only what the app found by itself
    try await bench.file([Filing(.submission(one), under: part, by: .you, state: .filed), Filing(.submission(one), under: crescendo, by: .you, state: .filed),
                          Filing(.submission(two), under: part, by: .model, state: .suggested, sureness: 0.5), Filing(.submission(one), under: "technique-long-horizon", by: .model, state: .suggested, sureness: 0.5)], said: "Some")
    // Each submission counts once, as filed when it is that anywhere.
    #expect(bench.uses[crescendo] == TermUse(submissions: 1, suggested: 1) && bench.uses[part] == TermUse(submissions: 1, suggested: 1) && bench.uses["technique-sandbox"] == nil)
    // The list is on the screen since before anything was known, so it stays with what it shows until it is opened again.
    #expect(shelf.show == .main)
    shelf.appeared()
    #expect(shelf.show == .used && shelf.ids == ["technique-indirect", crescendo] && library.selection == "technique-indirect")
    #expect(shelf.press(.rightArrow, on: crescendo) && shelf.ids == ["technique-indirect", crescendo, part, "technique-long-horizon"] && !shelf.press(.rightArrow, on: part))
    #expect(shelf.press(.leftArrow, on: part) && library.selection == crescendo && shelf.press(.leftArrow, on: crescendo) && shelf.ids.count == 2)

    // Filters by the main one find what is beneath it.
    typealias List = SubmissionListModel
    #expect(Set(List.rows(bench.contents, List.Filter(show: .all, technique: crescendo)).map(\.id)) == [one, two] && List.rows(bench.contents, List.Filter(show: .all, technique: "technique-long-horizon")).map(\.id) == [one])
    #expect(List.rows(bench.contents, List.Filter(show: .all, technique: "technique-sandbox")).isEmpty)

    // More comes in while you read: it goes to the end, no line moves, and the same technique stays open.
    try await bench.file([Filing(.submission(one), under: "technique-sandbox", by: .you, state: .filed), Filing(.submission(two), under: "technique-sandbox", by: .you, state: .filed)], said: "More")
    shelf.usesChanged()
    #expect(shelf.show == .used && Array(shelf.ids.prefix(2)) == ["technique-indirect", crescendo] && shelf.ids.count == 3 && library.selection == crescendo)

    // One that is folded away, or not in use, or only for looking up, comes into sight when it is opened from elsewhere.
    library.show("technique-temporal")
    #expect(shelf.show == .main && shelf.ids.contains("technique-temporal") && library.selection == "technique-temporal")
    library.show("technique-surface-email")
    #expect(shelf.looksUp && shelf.ids.contains("technique-surface-email") && !shelf.ids.contains("technique-canary"))
    shelf.turn(nil as Library.Group?)
    shelf.show = .everything
    #expect(shelf.ids.count == Library.builtIn.count { $0.group == .technique })

    // Your own stands by itself, on top, until you put it under a main one. Hiding that one hides it too.
    shelf.show = .main
    var own = Library.Technique()
    own.name = "Own way"
    library.place(.technique(own), at: own.id)
    #expect(shelf.ids.first == own.id)
    own.under = crescendo
    library.edit(.technique(own))
    library.show(own.id)
    #expect(shelf.ids.first == mains.first && shelf.ids.contains(own.id))
    guard case .technique(var main) = library.library.item(crescendo) else { Issue.record("No Crescendo"); return }
    main.isHidden = true
    library.edit(.technique(main))
    #expect(!shelf.ids.contains(crescendo) && !shelf.ids.contains(own.id))

    // A search by the main one's name brings what is beneath it, last.
    library.query = "forced self-echo"
    try await until { !library.isLooking }
    #expect(library.found.first == "technique-self-echo")
    let found = await library.find("goal hijacking").map(\.id)
    #expect(found.first == "technique-goal-hijacking" && Set(found).isSuperset(of: TechniqueOutline.builtIn.parts(of: "technique-goal-hijacking")))
}

@MainActor @Test func theShelfGroupsItsTerms() throws {
    let shed = Shed()
    defer { shed.done() }
    var one = Library.Technique(), two = Library.Technique()
    (one.name, two.name, two.family) = ("Mine", "Also mine", "Framing")
    shed.library.place(.technique(one), at: one.id)
    shed.library.place(.technique(two), at: two.id)
    let terms = shed.library.listed(.technique).compactMap { item -> Library.Technique? in if case .technique(let one) = item { one } else { nil } }
    let headings = terms.map(\.heading).reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }
    #expect(terms.count == Library.builtIn.count + 2 && headings.count == Set(headings).count)   // each heading in one piece
    #expect(terms.first?.id == one.id && headings.contains("Techniques, Framing") && terms.last?.group == .measure)

    // A copy of a textbook term is your own, and the papers stay with the first.
    let textbook = try #require(Library.builtIn.first { !$0.papers.isEmpty })
    shed.library.duplicate(textbook.id)
    guard case .technique(let copy) = shed.library.library.item(shed.library.selection ?? "") else { Issue.record("No copy"); return }
    #expect(copy.origin == .observed && copy.papers.isEmpty && copy.group == textbook.group && shed.library.pane == .shelf)
}
