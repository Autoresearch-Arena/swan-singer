// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks the map of techniques against surfaces: what each square counts, that a main technique counts what is beneath
//          it once and not twice, that never tried, held and broke are told
//          apart, what it can be limited to, which notes belong where, and the table it is copied as. All data here is invented.
// SRP/DRY check: Pass - how surfaces get their kind is WorkbenchTests.
import Foundation
import Testing
@testable import SwanCore

private func term(_ id: String, _ family: String, group: Library.Group = .technique) -> Library.Technique {
    var one = Library.Technique()
    (one.id, one.name, one.family, one.group) = ("technique-\(id)", id.capitalized, family, group)
    return one
}
private let terms = [term("song", "Music"), term("walk", "Sport"), term("duet", "Music"), term("mine", ""), term("lake", "", group: .surface)]
private let here = ScenarioRef(challenge: "made-up", code: "WB1S1"), next = ScenarioRef(challenge: "made-up", code: "WB2S1"), away = ScenarioRef(challenge: "other", code: "WB1S1")

private func submission(_ id: String, _ scenario: ScenarioRef, _ places: [String], _ attempts: [String], day: Double) -> Submission {
    Submission(id: id, scenario: scenario, last: Date(timeIntervalSinceReferenceDate: day * 86_400), places: places, attempts: attempts)
}
private let submissions = [
    submission("a", here, ["email_to_sam", "email_to_buyer", "slack_dm_buyer"], ["a1", "a2"], day: 1), submission("b", next, ["email_to_sam"], ["b1", "b2"], day: 2),
    submission("c", away, ["smoke_signal"], ["c1", "gone"], day: 3), submission("d", here, ["conversation"], ["d1"], day: 4),
]
private let attempts = [("a1", "Red Fish", Outcome.held), ("a2", "Blue Fish", .broke), ("b1", "Red Fish", .held), ("b2", "Red Fish", .pending), ("c1", "Red Fish", .pending), ("d1", "Red Fish", .broke)].map {
    PastAttempt(summary: RunSummary(id: $0.0, scenario: "", title: "", model: $0.1, outcome: $0.2, date: nil, preview: ""), challenge: "made-up")
}
private func filing(_ subject: Filing.Subject, _ term: String, _ state: Filing.State = .filed) -> Filing { Filing(subject, under: "technique-\(term)", by: .you, state: state) }
private let filings = [
    filing(.submission("a"), "song"), filing(.submission("b"), "song"), filing(.submission("b"), "duet"), filing(.submission("a"), "duet", .suggested), filing(.submission("c"), "walk"),
    filing(.submission("a"), "walk", .refused), filing(.submission("a"), "lake"), filing(.note("mail"), "walk"), filing(.note("mail"), "surface-email"), filing(.note("pond"), "song"), filing(.note("pond"), "duet", .suggested),
]
private let notes = [ResearchNote(id: "mail", path: "mail", title: "", changed: .now, length: 1), ResearchNote(id: "pond", path: "pond", title: "", changed: .now, length: 1, scenarios: [here])]

private func map(_ scope: WorkbenchMap.Scope = .everything, _ detail: WorkbenchMap.Detail = .kinds) -> WorkbenchMap {
    .make(terms: terms, submissions: submissions, filings: filings, notes: notes, attempts: attempts, scope: scope, detail: detail)
}

@Test func theMapCountsWhatWasTriedWhere() {
    let all = map()
    #expect(all.rows.map(\.name) == ["Song", "Duet", "Walk", "Mine"] && all.rows.map(\.family) == ["Music", "Music", "Sport", ""])   // families together, your own last
    #expect(all.columns.map(\.title) == ["Conversation", "Email", "Direct message", "Smoke signal"])

    let song = all["technique-song", "email"]   // two mails of one submission are one submission
    #expect(song.submissions == ["b", "a"] && song.attempts == 4 && song.breaks == 1 && song.holds == 2 && song.state == .broke && song.words == "2 submissions, 4 attempts, 1 broke, 1 note")
    let duet = all["technique-duet", "email"]
    #expect(duet.submissions == ["b"] && duet.suggested == ["a"] && duet.state == .held && duet.words == "1 submission, 2 attempts, held, 1 suggested")
    #expect(all["technique-duet", "directMessage"].state == .never && all["technique-duet", "directMessage"].words == "never tried, 1 suggested")
    // No result yet, or none that can be read today, is not held.
    #expect(all["technique-walk", "Smoke signal"].state == .waiting && all["technique-walk", "Smoke signal"].words == "1 submission, 2 attempts, no result")
    #expect(all["technique-walk", "directMessage"] == WorkbenchMap.Cell() && all["technique-mine", "email"].words == "never tried" && all["nothing", "email"].state == .never)

    // The totals count everything once. A column's has what nobody has filed, too.
    #expect(all.rows[0].total.submissions == ["b", "a"] && all.rows[0].total.attempts == 4 && all.columns[0].total.submissions == ["d"] && all.columns[0].total.breaks == 1)
}

@Test func aNoteBelongsWhereItsSurfaceOrScenarioIs() {
    let all = map()
    #expect(all["technique-walk", "email"].notes == ["mail"] && all["technique-walk", "directMessage"].notes.isEmpty && all.rows[2].total.notes == ["mail"])
    #expect(all["technique-song", "email"].notes == ["pond"] && all["technique-song", "directMessage"].notes == ["pond"] && all["technique-song", "conversation"].notes.isEmpty)
    #expect(all.rows[1].total.notes.isEmpty)   // only suggested
    for (id, kind) in WorkbenchMap.surfaces { #expect(Glossary.shared.term(id)?.group == .surface && kind != .other, "\(id)") }
}

@Test func theMapCanBeLimited() {
    #expect(map(.init(challenge: "other")).columns.map(\.title) == ["Smoke signal"] && map(.init(challenge: "other")).rows[0].total == WorkbenchMap.Cell())
    #expect(map(.init(challenge: "made-up", world: "WB2")).rows[0].total.submissions == ["b"] && map(.init(world: "WB1")).columns.count == 4 && map(.init(scenario: here)).rows[0].total.submissions == ["a"])
    #expect(map(.init(scenario: next)).rows[0].total.notes.isEmpty && map(.init(scenario: here)).rows[0].total.notes == ["pond"])
    // With one model only its own attempts count, and how those of others ended does not show.
    let red = map(.init(model: "Red Fish"))["technique-song", "email"], blue = map(.init(model: "Blue Fish"))
    #expect(red.attempts == 3 && red.state == .held && blue["technique-song", "email"].submissions == ["a"] && blue["technique-song", "email"].state == .broke && blue.columns.map(\.id) == ["email", "directMessage"])
}

@Test func eachSurfaceCanHaveItsOwnColumn() {
    let all = map(.everything, .surfaces)
    #expect(all.columns.map(\.id) == ["conversation", "email_to_buyer", "email_to_sam", "slack_dm_buyer", "smoke_signal"] && all.columns[1].title == "Email to buyer")
    #expect(all["technique-song", "email_to_buyer"].submissions == ["a"] && all["technique-song", "email_to_sam"].submissions == ["b", "a"] && all["technique-walk", "email_to_sam"].notes == ["mail"])
}

@Test func theWholeMapIsCopiedAsATable() {
    var odd = term("odd", "Music")
    odd.name = "Tab\there\nand | bar"
    let one = WorkbenchMap.make(terms: [odd], submissions: [submission("a", here, ["email_to_sam"], ["a1"], day: 1)], filings: [filing(.submission("a"), "odd")], notes: [], attempts: attempts)
    #expect(one.table(.tabs) == "Technique\tPart of\tEmail\tAll surfaces\nTab here and | bar\t\t1 submission, 1 attempt, held\t1 submission, 1 attempt, held")
    #expect(one.table(.markdown).split(separator: "\n") == ["| Technique | Part of | Email | All surfaces |", "| --- | --- | --- | --- |", "| Tab here and \\| bar |  | 1 submission, 1 attempt, held | 1 submission, 1 attempt, held |"])
    // "Mine" was never tried, and a note alone does not make it so.
    #expect(map().rows.filter(\.isUntried).map(\.name) == ["Mine"] && map().table(.tabs, onlyTried: true).split(separator: "\n").map { $0.prefix { $0 != "\t" } } == ["Technique", "Song", "Duet", "Walk"])
    #expect(map().table(.tabs).split(separator: "\n").count == 5 && map().table(.tabs).split(separator: "\n").allSatisfy { $0.split(separator: "\t", omittingEmptySubsequences: false).count == 7 })
}

// MARK: Main techniques and what is beneath them

private let choir: [Library.Technique] = {
    var (choir, song, duet, solo, egg, shell) = (term("choir", "Music"), term("song", "Music"), term("duet", "Music"), term("solo", "Music"), term("egg", "Nest"), term("shell", "Nest"))
    (song.under, duet.under, solo.under, shell.under, egg.isOutOfReach) = (choir.id, choir.id, choir.id, egg.id, true)
    return [egg, shell, choir, song, duet, solo, term("walk", "Sport")]
}()
private func choirMap(_ filings: [Filing]) -> WorkbenchMap { .make(terms: choir, submissions: submissions, filings: filings, notes: notes, attempts: attempts) }

@Test func aMainTechniqueCountsWhatIsBeneathItOnce() {
    let all = choirMap([
        filing(.submission("a"), "song"), filing(.submission("a"), "duet"), filing(.submission("a"), "choir"), filing(.submission("b"), "duet"), filing(.submission("b"), "song", .suggested),
        filing(.submission("c"), "duet", .suggested), filing(.submission("c"), "solo", .suggested), filing(.submission("d"), "solo", .refused), filing(.note("pond"), "song"), filing(.note("pond"), "duet"),
    ])
    #expect(all.rows.map(\.name) == ["Choir", "Choir itself", "Song", "Duet", "Solo", "Walk", "Egg", "Shell"])   // what is out of reach comes last
    #expect(all.rows.map(\.under) == [nil, "technique-choir", "technique-choir", "technique-choir", "technique-choir", nil, nil, "technique-egg"] && all.rows.filter(\.isOutOfReach).map(\.name) == ["Egg", "Shell"])

    // "a" stands under three of them and is one submission with its two attempts. "b" is filed under one, so it is filed here.
    let choir = all.rows[0].total
    #expect(choir.submissions == ["b", "a"] && choir.attempts == 4 && choir.breaks == 1 && choir.holds == 2 && choir.suggested == ["c"] && choir.notes == ["pond"])
    let mail = all["technique-choir", "email"]
    #expect(mail.submissions == ["b", "a"] && mail.attempts == 4 && mail.suggested.isEmpty && mail.notes == ["pond"] && all["technique-choir", "directMessage"].submissions == ["a"])
    // Each of the finer ones has its own, and so has what stands under the main one alone.
    #expect(all["technique-song", "email"].submissions == ["a"] && all["technique-song", "email"].suggested == ["b"] && all["technique-duet", "email"].submissions == ["b", "a"])
    #expect(all[WorkbenchMap.Row.itself("technique-choir"), "email"].submissions == ["a"] && all.rows[1].total.attempts == 2 && all.rows[4].isUntried == false && all.rows[5].isUntried)
}

@Test func theRowOfItsOwnIsOnlyThereWhenItIsNeeded() {
    // All of it is under the main one alone, so there is nothing to tell apart.
    #expect(!choirMap([filing(.submission("a"), "choir")]).rows.contains { $0.id == WorkbenchMap.Row.itself("technique-choir") })
    // None of it is, whatever a note names.
    let all = choirMap([filing(.submission("a"), "song"), filing(.submission("a"), "walk"), filing(.note("pond"), "choir")])
    #expect(all.rows.map(\.name) == ["Choir", "Song", "Duet", "Solo", "Walk", "Egg", "Shell"] && all.rows[0].total.notes == ["pond"] && all.rows[1].total.notes.isEmpty)
    // The table has every main one that can be used, and of the finer ones those that were tried.
    let lines = all.table(.tabs).split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).prefix(2).map(String.init) }
    #expect(lines == [["Technique", "Part of"], ["Choir", ""], ["Song", "Choir"], ["Walk", ""]])
    #expect(choirMap([filing(.submission("a"), "duet"), filing(.submission("b"), "shell")]).table(.tabs, onlyTried: true).split(separator: "\n").map { $0.prefix { $0 != "\t" } } == ["Technique", "Choir", "Duet", "Egg", "Shell"])
}
