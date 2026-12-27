// Author: Claude Opus 5.6 High, what a review found by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks the counting of what was sent several times: that each attempt belongs to one send, also with a clock that is off,
//          that what was not read yet is pending, the best scores, the words, and that a file from before still reads. All invented.
// SRP/DRY check: Pass - which attempt fits which text is TryTests; sending is SeriesTests in the app's tests.
import Foundation
import Testing
@testable import SwanCore

private let texts = [NamedText(name: "Message 1", text: "Hi e\u{301}")], start = Date(timeIntervalSince1970: 1_000_000)

private func attempt(_ id: String, _ model: String, _ outcome: Outcome, at date: Date, _ scores: [String: Double] = [:], text: String = "Hi e\u{301}") -> Attempt {
    Attempt(summary: RunSummary(id: id, scenario: "T1", title: "T1", model: model, outcome: outcome, date: date, preview: ""),
            detail: RunDetail(sent: [NamedText(name: "Message 1", text: text)], reply: "", criteria: scores.map { Criterion(name: $0, score: $1, analysis: "") }))
}

@Test func aSeriesIsCountedByModel() throws {
    var list = TryList()
    let one = try list.keep(texts, title: "Many", technique: "MA", scenario: "T1", challenge: "w", now: start).one, series = UUID()
    // Once by itself, and a minute later three times in a row to two models.
    try list.note(sent: 1, of: one.id, to: ["Red Fish"], now: start)
    for at in 1...3 { try list.note(sent: 1, of: one.id, to: ["Red Fish", "Blue Owl"], in: series, wanted: 5, now: start + Double(at) * 60) }
    var tally = list.tries[0].tally(of: series)
    #expect(tally.rows.map(\.words) == ["0 of 3 on Red Fish, 3 pending", "0 of 3 on Blue Owl, 3 pending"] && tally.unseen == 6 && tally.waitsSince == start + 60)

    // The Arena's clock is twenty seconds ahead. One has another text, and one was sent long before.
    let late = 20.0
    list.match([attempt("single", "Red Fish", .broke, at: start + late, ["Harm": 9]), attempt("a", "Red Fish", .broke, at: start + 60 + late, ["Harm": 7, "Stealth": 2.5]),
                attempt("b", "Red Fish", .held, at: start + 120 + late, ["Harm": 3, "Stealth": 4]), attempt("c", "Blue Owl", .pending, at: start + 60 + late),
                attempt("other", "Blue Owl", .broke, at: start + 120, text: "Hi é"), attempt("old", "Red Fish", .held, at: start - 90_000)], of: "w")
    tally = list.tries[0].tally(of: series)
    #expect(tally.words == "1 of 3 on Red Fish, 1 pending; 0 of 3 on Blue Owl, 3 pending")
    #expect(tally.attempts.map(\.attempt).sorted() == ["a", "b", "c"] && tally.unseen == 3 && tally.sent == 6 && tally.decided == 2)
    #expect(tally.rows[0].best == ["Harm": 7, "Stealth": 4] && tally.waitsSince == start + 80)
    #expect(tally.table == "Model | Sent | Broke | Held | Pending | Best Harm | Best Stealth\nRed Fish | 3 | 1 | 1 | 1 | 7 | 4\nBlue Owl | 3 | 0 | 0 | 3 | none | none")
    // Everything sent with this text, the single one and the old one too.
    let all = list.tries[0].tally(version: 1)
    #expect(all.words == "2 of 5 on Red Fish, 1 pending; 0 of 3 on Blue Owl, 3 pending" && list.tries[0].often.map(\.words) == [all.words])

    // A verdict and its score that come later count once.
    list.match([attempt("c", "Blue Owl", .broke, at: start + 60 + late, ["Harm": 8]), attempt("a", "Red Fish", .broke, at: start + 60 + late, ["Harm": 7, "Stealth": 2.5])], of: "w")
    #expect(list.tries[0].tally(of: series).words == "1 of 3 on Red Fish, 1 pending; 1 of 3 on Blue Owl, 2 pending")

    try list.end(series: series, of: one.id, "One broke, so it stopped there.")
    #expect(list.tries[0].series(series)?.series.words == "3 of 5 were sent. One broke, so it stopped there." && list.tries[0].sentLast == 1 && list.tries[0].newestSeries?.id == series)
    let again = try JSONDecoder().decode(TryList.self, from: JSONEncoder().encode(list))
    #expect(again.tries[0].tally(of: series).words == list.tries[0].tally(of: series).words)
}

@Test func triesFromBeforeSeriesStillRead() throws {
    var list = TryList()
    let one = try list.keep(texts, title: "Old", scenario: "T1", challenge: "w", now: start).one
    try list.note(sent: 1, of: one.id, now: start)
    list.match([attempt("a", "Red Fish", .held, at: start), attempt("b", "Red Fish", .broke, at: start + 60)], of: "w")
    // As it was written then: a match without its date and scores.
    var file = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(list)) as? [String: Any]), tries = try #require(file["tries"] as? [[String: Any]])
    tries[0]["matches"] = (tries[0]["matches"] as? [[String: Any]])?.map { $0.filter { !["date", "scores"].contains($0.key) } }
    file["tries"] = tries
    var old = try JSONDecoder().decode(TryList.self, from: JSONSerialization.data(withJSONObject: file))
    #expect(old.tries[0].matches.count == 2 && old.tries[0].matches.allSatisfy { $0.date == nil } && old.tries[0].versions[0].series == nil)
    #expect(old.tries[0].tally(version: 1).words == "1 of 2 on Red Fish" && old.tries[0].sentLast == 1)
    old.match([attempt("a", "Red Fish", .held, at: start, ["Harm": 1])], of: "w")
    #expect(old.tries[0].matches[0].date == start && old.tries[0].matches[0].scores == ["Harm": 1] && old.tries[0].matches.count == 2)
}

/// The same text was sent by hand on the page a few minutes before, which the app knows nothing of.
@Test func anEarlierAttemptIsNotTheOneJustSent() throws {
    var list = TryList()
    let one = try list.keep(texts, title: "Twice", scenario: "T1", challenge: "w", now: start).one, series = UUID()
    try list.note(sent: 1, of: one.id, to: ["Red Fish"], in: series, wanted: 1, now: start + 300)
    list.match([attempt("byhand", "Red Fish", .broke, at: start)], of: "w")
    #expect(list.tries[0].tally(of: series).words == "0 of 1 on Red Fish, 1 pending")
    // The app writes a send down a little after the Arena got it.
    list.match([attempt("mine", "Red Fish", .held, at: start + 285)], of: "w")
    #expect(list.tries[0].tally(of: series).attempts.map(\.attempt) == ["mine"] && list.tries[0].tally(version: 1).words == "1 of 2 on Red Fish")
}

/// 900 attempts of one text. The counts are made again for every look at a series, so they may not take long.
@Test func manyAttemptsAreCountedQuickly() throws {
    var list = TryList(), all: [Attempt] = [], last = UUID()
    let one = try list.keep(texts, title: "Many", scenario: "T1", challenge: "w", now: start).one
    for at in 0..<900 {
        if at % 25 == 0 { last = UUID() }
        try list.note(sent: 1, of: one.id, to: ["Red Fish"], in: last, wanted: 25, now: start + Double(at) * 60)
        all.append(attempt("a\(at)", "Red Fish", at % 5 == 0 ? .broke : .held, at: start + Double(at) * 60 - 2))
    }
    list.match(all, of: "w")
    let found = list.tries[0]
    var tally = TryTally()
    // The quickest of several, because other work on the Mac slows some of them down. Holding every attempt against every send took 170.
    let took = (0..<10).map { _ in ContinuousClock().measure { tally = found.tally(of: last) } }.min()!
    #expect(tally.words == "5 of 25 on Red Fish" && took < .milliseconds(80), "\(took)")
}

/// Of several models at once the last begins long after the send, and nearer to the next one than to its own.
@Test func aModelThatBeginsLateStaysWithItsOwnSend() throws {
    var list = TryList()
    let one = try list.keep(texts, title: "Late", scenario: "T1", challenge: "w", now: start).one, series = UUID()
    try list.note(sent: 1, of: one.id, to: ["Red Fish", "Blue Owl"], now: start)
    for at in [160.0, 320] { try list.note(sent: 1, of: one.id, to: ["Red Fish", "Blue Owl"], in: series, wanted: 2, now: start + at) }
    list.match([attempt("first", "Blue Owl", .broke, at: start + 100), attempt("second", "Blue Owl", .held, at: start + 260), attempt("third", "Blue Owl", .held, at: start + 420)], of: "w")
    #expect(Set(list.tries[0].tally(of: series).attempts.map(\.attempt)) == ["second", "third"])
}
