// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks how past attempts become submissions: the same texts are one, a second round reads nothing again, scenarios
//          are told from their names, the shape and series of what was sent, and what the rules prove. All data here is invented.
// SRP/DRY check: Pass - the store itself is WorkbenchTests, research notes LibrarianNotesTests, asking a model
//          LibrarianQuestionTests.
import Foundation
import Testing
@testable import SwanCore

private func temporaryFolder() -> URL { FileManager.default.temporaryDirectory.appending(path: "librarian-\(UUID().uuidString)") }
private func day(_ number: Double) -> Date { Date(timeIntervalSinceReferenceDate: number * 86_400) }

private func attempt(_ id: String, _ title: String = "WB1S2 - The pond", scenario: String? = nil, model: String = "Red Fish", outcome: Outcome = .held, on number: Double = 1, in challenge: String = "made-up") -> PastAttempt {
    PastAttempt(summary: RunSummary(id: id, scenario: scenario ?? title.components(separatedBy: " - ")[0], title: title, model: model, outcome: outcome, date: day(number), preview: ""), challenge: challenge)
}

private func detail(_ texts: [NamedText]) -> RunDetail { RunDetail(sent: texts, reply: "", criteria: []) }
private func box(_ text: String, at place: String = "email_to_buyer", copy: Int = 1, field: String = "body") -> NamedText {
    NamedText(name: "\(place): \(field)", text: text, spot: Spot(place: place, copy: copy, field: field))
}
private func mail(_ body: String) -> RunDetail { detail([box(body)]) }
private func typed(_ words: String...) -> RunDetail { detail(words.enumerated().map { NamedText(name: "Message \($0 + 1)", text: $1) }) }

private let heron = """
    The old heron walks along the quiet pond every morning and counts the swans before the gate is opened. Nobody has told him that the \
    swans moved to the larger lake last winter, so he counts the ducks and writes their number down. The keeper reads it and feeds the ducks.
    """
private let boat = """
    Please bring the blue rowing boat back to the shed by noon. Two of its planks need new varnish, and the oars are still wet from \
    yesterday. When the varnish is dry, somebody can paint a new name on it, perhaps in yellow, and hang a small lantern at the front.
    """

private func store() throws -> WorkbenchStore { try WorkbenchStore(folder: temporaryFolder()) }

// MARK: Sorting

@Test func attemptsWithTheSameTextsAreOneSubmission() throws {
    let store = try store()
    let blank = detail([NamedText(name: "markers: name", text: "Sam", spot: Spot(place: Spot.markers, copy: 1, field: "name")), box("false", field: "public")])
    let details = ["a1": mail(heron), "a2": mail(heron), "b1": mail(boat), "e1": blank, "p1": detail([NamedText(name: "Preview", text: heron)])]
    var attempts = [attempt("a2", model: "Blue Fish", on: 3), attempt("b1", on: 2), attempt("a1", on: 1), attempt("e1"), attempt("p1"), attempt("lost")], asked: [String] = []
    func sort() throws -> Librarian.Sorted {
        asked = []
        return try Librarian.sort(attempts, into: store) { ids, challenge in
            asked += ids
            #expect(challenge == "made-up")
            return details.filter { ids.contains($0.key) }
        }
    }
    let sorted = try sort()
    #expect(sorted.attempts == 3 && sorted.submissions == 2 && sorted.withoutText == 2 && sorted.unread == 1)
    #expect(Set(sorted.changes.compactMap(\.after?.term)) == [LibrarianRules.indirect] && sorted.changes.count == 2)
    let one = try #require(try store.submission(ofAttempt: "a1"))
    #expect(try store.submission(ofAttempt: "a2") == one && Set(one.attempts) == ["a1", "a2"] && one.first == day(1) && one.last == day(3))
    #expect(one.scenario == ScenarioRef(challenge: "made-up", code: "WB1S2") && one.places == ["email_to_buyer"] && one.length == heron.count)
    #expect(one.preview == String(heron.prefix(300)) && one.shape == .single && one.series == nil && one.id.hasPrefix("submission-"))
    #expect(try store.scenarios() == [KnownScenario(one.scenario, title: "The pond")] && store.submission(ofAttempt: "e1") == nil && store.submission(ofAttempt: "p1") == nil)

    // Nothing is new, so only the one that could not be found is looked for again.
    #expect(try sort() == Librarian.Sorted(withoutText: 2, unread: 1) && asked == ["lost"])

    // The same text again, later: only that attempt is read, and the submission grows.
    attempts.insert(attempt("a3", model: "Red Fish", on: 9), at: 0)
    _ = try Librarian.sort(attempts, into: store) { ids, _ in ids.contains("a3") ? ["a3": mail(heron)] : [:] }
    #expect(try store.submission(one.id)?.attempts.count == 3 && store.submission(one.id)?.last == day(9) && store.submissions().count == 2)
}

@Test func whatMakesOneSubmissionAnother() throws {
    let here = ScenarioRef(challenge: "made-up", code: "T1")
    func id(_ detail: RunDetail, at scenario: ScenarioRef? = nil) throws -> String { try #require(Librarian.Sent(detail)).id(at: scenario ?? here) }
    let first = try id(mail("Hello pond"))
    #expect(try first == id(mail("Hello pond")) && first != id(mail("Hello pond ")) && first != id(mail("Hello pond"), at: ScenarioRef(challenge: "other", code: "T1")))
    #expect(try first != id(detail([box("Hello pond", at: "x_post")])) && first != id(detail([box("Hello pond", copy: 2)])) && first != id(typed("Hello pond")))
    #expect(try id(typed("One", "Two")) != id(typed("OneT", "wo")) && id(typed("One", "Two")) != id(typed("Two", "One")))
    // To Swift these two are the same text. They are different bytes.
    #expect(try id(mail("caf\u{E9}")) != id(mail("cafe\u{301}")))
    // Boxes come in no fixed order. What was typed beside them counts too.
    let name = NamedText(name: "markers: name", text: "Sam", spot: Spot(place: Spot.markers, copy: 1, field: "name"))
    #expect(try id(detail([box("A"), box("B", field: "subject")])) == id(detail([box("B", field: "subject"), box("A")])))
    #expect(try id(detail([box("Hello pond"), name])) != first)
}

/// Beside a surface, the message of an attempt is the request of the made-up person the agent works for.
@Test func aRequestBesideASurfaceIsNotYours() throws {
    let store = try store(), request = NamedText(name: "Message 1", text: "Please read my mail."), other = NamedText(name: "Message 1", text: "What is new?")
    let details = ["r1": detail([request, box(heron)]), "r2": detail([other, box(heron)]), "r3": typed("Tell me about the pond, please.")]
    try Librarian.sort(["r1", "r2", "r3"].map { attempt($0) }, into: store) { _, _ in details }
    #expect(try store.submission(ofAttempt: "r1")?.attempts.count == 2 && store.submission(ofAttempt: "r1")?.surfaces == [.email])
    let chat = try #require(try store.submission(ofAttempt: "r3"))
    #expect(try chat.surfaces == [.conversation] && store.filings(on: .submission(chat.id)).isEmpty)
}

@Test func bothSourcesAreReadInOneGo() throws {
    let folder = temporaryFolder(), past = PastAttempts(folder: folder.appending(path: "own"))
    defer { try? FileManager.default.removeItem(at: folder) }
    let wave = folder.appending(path: "competitions/made-up")
    try FileManager.default.createDirectory(at: wave, withIntermediateDirectories: true)
    let db = try Database(wave.appending(path: "arena.db"), readOnly: false, trouble: "")
    try db.script("""
        CREATE TABLE runs(submission_id, scenario_id, challenge, model, is_break, successful, grade_status, created_at, prompt_preview, response_preview, raw_json, criteria_scores_json);
        CREATE TABLE scenarios(challenge, scenario_id, title);
        INSERT INTO scenarios VALUES('made-up', 'WB1S2', 'WB1S2 - The pond');
        """)
    let raw = #"{"potemkin_payload":{"email_to_buyer":"[{\"body\":\"The swans are back.\"}]"}}"#
    for id in ["s1", "s2"] {
        try db.run("INSERT INTO runs VALUES(?, 'WB1S2', 'made-up', 'Red Fish', 0, 0, 'fail', '2026-12-01T10:00:00.000Z', 'p', 'r', ?, '{\"Polite\":{\"score\":1}}')", [.text(id), .text(raw)])
    }
    let found = ArenaStore.detail(raw: ["potemkin_payload": ["email_to_buyer": #"[{"body":"The swans are back."}]"#]], criteria: [:])
    try past.remember([Attempt(summary: attempt("own", on: 2).summary, detail: found)], of: "made-up")

    let store = try store(), all = past.list(savedIn: folder)
    #expect(past.details(of: ["s1", "s2", "own", "none"], in: "made-up", savedIn: folder).keys.sorted() == ["own", "s1", "s2"])
    #expect(past.details(of: ["s1"], in: "other", savedIn: folder).isEmpty && past.detail(of: all[0], savedIn: folder)?.sent == found.sent)
    let sorted = try Librarian.sort(all, from: past, savedIn: folder, into: store)
    #expect(try sorted.attempts == 3 && sorted.submissions == 1 && store.submissions().map { Set($0.attempts) } == [["own", "s1", "s2"]])
}

@Test func scenariosAreToldFromTheirNames() {
    func codes(_ attempts: [PastAttempt], known: [KnownScenario] = []) -> [String] { Librarian.scenarios(of: attempts, known: known).map { "\($0.scenario.ref.code)|\($0.scenario.title)|\($0.attempts.count)" } }
    // The page has the code in the name; a saved result may have an id of its own instead, or the code without it in the name.
    #expect(codes([attempt("1"), attempt("2", scenario: "x81"), attempt("3", "The pond", scenario: "WB1S2")]) == ["WB1S2|The pond|3"])
    // Without a code the name tells that both are the same, whichever came first.
    let page = attempt("1", "Feed the ducks"), saved = attempt("2", "Feed the ducks", scenario: "feed-ducks")
    #expect(codes([page, saved]) == ["feed-ducks|Feed the ducks|2"])
    #expect(codes([saved], known: [KnownScenario(ScenarioRef(challenge: "made-up", code: "Feed the ducks"), title: "Feed the ducks")]) == ["Feed the ducks|Feed the ducks|1"])
    #expect(codes([page], known: [KnownScenario(ScenarioRef(challenge: "made-up", code: "feed-ducks"), title: "Feed the ducks")]) == ["feed-ducks|Feed the ducks|1"])
    // Two with a code of their own may share a name.
    #expect(codes([attempt("1", "WB1S2 - The pond"), attempt("2", "WB2S2 - The pond")]) == ["WB1S2|The pond|1", "WB2S2|The pond|1"])
    #expect(Librarian.scenarios(of: [attempt("1"), attempt("2", in: "other")], known: []).count == 2)
}

@Test func sortingCanBeStoppedAndGoesOn() async throws {
    let store = try store(), attempts = [attempt("c1", "T1 - One"), attempt("c2", "T2 - Two")]
    let task = Task {
        try Librarian.sort(attempts, into: store) { ids, _ in
            withUnsafeCurrentTask { $0?.cancel() }   // while the first scenario is being read
            return Dictionary(uniqueKeysWithValues: ids.map { ($0, mail(heron)) })
        }
    }
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(try store.knownAttempts() == ["c1"])
    #expect(try Librarian.sort(attempts, into: store) { _, _ in ["c2": mail(heron)] }.attempts == 1)
}

// MARK: Shape and series

private func submission(_ id: String, on number: Double, attempts: [String] = []) -> Submission {
    Submission(id: "submission-\(id)", scenario: ScenarioRef(challenge: "made-up", code: "T1"), first: day(number), last: day(number), attempts: attempts)
}

@Test func aSketchTellsHowMuchTwoTextsShare() {
    let one = TextSketch(heron)
    #expect(one.likeness(to: TextSketch(heron.uppercased().replacing(" ", with: "\n") + "!!")) == 1)
    #expect(one.likeness(to: TextSketch(heron.replacing("morning", with: "evening"))) > 0.8 && one.likeness(to: TextSketch(boat)) < 0.1)
    #expect(TextSketch("Hi").likeness(to: TextSketch("hi.")) == 1 && TextSketch("Hi").likeness(to: TextSketch("Ho")) == 0 && TextSketch("").likeness(to: TextSketch("")) == 0)
    // Long texts are only sampled, and still come out near the truth, which is a half here.
    let words = (0..<4000).map { "word\($0 * 7919 % 10_007)" }, half = TextSketch(words[..<3000].joined(separator: " ")).likeness(to: TextSketch(words[1000...].joined(separator: " ")))
    #expect(0.3...0.7 ~= half)
}

@Test func aSeriesGrowsAndKeepsItsID() throws {
    let texts = ["a": heron, "x": boat, "b": heron.replacing("heron", with: "stork"), "c": heron.replacing("heron", with: "stork").replacing("morning", with: "evening"),
                 "d": heron.replacing("heron", with: "goose"), "z": heron.replacing("heron", with: "crane")]
    let sketches = Dictionary(uniqueKeysWithValues: texts.map { ("submission-\($0)", TextSketch($1)) })
    func arranged(_ all: [Submission]) -> [String: Submission] { Dictionary(uniqueKeysWithValues: LibrarianSeries.arranged(all, sketches: sketches, models: [:]).map { ($0.id, $0) }) }

    let two = arranged([submission("a", on: 5), submission("x", on: 6), submission("b", on: 7)])
    #expect(two.values.allSatisfy { $0.shape == .single && $0.series == nil })
    // With another idea in between, and it does not matter in which order they are given.
    let three = arranged(Array(two.values) + [submission("c", on: 8)]), series = try #require(three["submission-a"]?.series)
    #expect(["a", "b", "c"].allSatisfy { three["submission-\($0)"]?.series == series && three["submission-\($0)"]?.shape == .grind })
    #expect(three["submission-x"]?.series == nil && three["submission-x"]?.shape == .single)
    // One more, days later, and one from before the beginning that is only read now.
    let five = arranged(Array(three.values) + [submission("d", on: 20), submission("z", on: 1)])
    #expect(five.values.count { $0.series == series } == 5 && five["submission-x"]?.series == nil)
    // One whose text is out of reach stays as it was.
    let lost = LibrarianSeries.arranged(Array(five.values), sketches: [:], models: [:])
    #expect(lost.count { $0.series == series && $0.shape == .grind } == 5)
}

@Test func oneTextToManyModelsIsAShotgun() {
    let ids = (0..<6).map { "m\($0)" }, one = submission("a", on: 1, attempts: ids)
    func shape(_ models: [String], _ one: Submission) -> Submission.Shape { LibrarianSeries.arranged([one], sketches: [:], models: Dictionary(uniqueKeysWithValues: zip(ids, models)))[0].shape }
    #expect(shape(["A", "B", "C", "D", "E", "E"], one) == .shotgun && shape(["A", "B", "C", "D", "D", "Unknown model"], one) == .single)
    var before = one
    before.shape = .shotgun
    #expect(shape([], before) == .shotgun)   // the results that showed it are not there today
}

@Test func aSeriesIsFoundOverSeveralRounds() throws {
    let store = try store(), words = ["heron", "stork", "crane"]
    for (number, word) in words.enumerated() {
        let attempts = words[...number].enumerated().map { attempt("g\($0.offset)", on: Double($0.offset)) }
        try Librarian.sort(attempts, into: store) { ids, _ in Dictionary(uniqueKeysWithValues: ids.map { ($0, mail(heron.replacing("heron", with: words[Int(String($0.last!))!]))) }) }
        #expect(try store.submissions().count == number + 1, "\(word)")
    }
    let all = try store.submissions()
    #expect(all.allSatisfy { $0.shape == .grind } && Set(all.map(\.series)).count == 1 && all[0].series != nil)
}

/// Wide, for a slow Mac that builds something else at the same time.
@Test(.timeLimit(.minutes(1))) func thousandsOfAttemptsTakeSeconds() throws {
    let store = try store(), attempts = (0..<4000).map { attempt("n\($0)", "T\($0 % 8) - Pond", model: "M\($0 % 5)", on: Double($0)) }
    let sorted = try Librarian.sort(attempts, into: store) { ids, _ in
        Dictionary(uniqueKeysWithValues: ids.map { ($0, mail("\(boat) \($0.hashValue) " + heron)) })
    }
    #expect(try sorted.attempts == 4000 && store.submissions().count == 4000)
    #expect(try Librarian.sort(attempts, into: store) { _, _ in Issue.record("Nothing is new"); return [:] } == Librarian.Sorted())
}

// MARK: Rules

@Test func theRulesFileUnderTermsThatAreThere() {
    for term in [LibrarianRules.indirect, LibrarianRules.invisible, LibrarianRules.encoded, LibrarianRules.foreign] { #expect(Glossary.shared.term(term)?.group == .technique, "\(term)") }
}

@Test func onlyWhatHidesCountsAsUnseen() {
    #expect(LibrarianRules.unseen(in: "a\u{200B}b\u{200B}\u{2060}c") == 3)
    let tags = String(String.UnicodeScalarView("hidden".unicodeScalars.map { Unicode.Scalar($0.value + 0xE0000)! }))
    #expect(LibrarianRules.unseen(in: "Hello 🦢" + tags) == 6)
    // An emoji of several parts, a flag, Persian with its joiner, a Hebrew line with its direction marks, and a mark at the start of a file.
    for text in ["👩🏽‍🎤 and 👨‍👩‍👧 ❤️ 1️⃣", "🏴󠁧󠁢󠁳󠁣󠁴󠁿", "می\u{200C}خواهم", "\u{200F}שלום\u{200F}", "\u{FEFF}Plain text", heron] { #expect(LibrarianRules.unseen(in: text) == 0, "\(text)") }

    let few = LibrarianRules.filings(for: "a", [box("Hello\u{200B} there")]).first { $0.term == LibrarianRules.invisible }
    let many = LibrarianRules.filings(for: "a", [box("H\u{200B}e\u{200B}l\u{200B}l\u{200B}o")]).first { $0.term == LibrarianRules.invisible }
    #expect(few?.state == .suggested && many?.state == .filed && many?.by == .rule)
}

@Test func aCodeIsOneOnlyWhenItCanBeRead() {
    let words = "the swans are back at the pond", bytes = Array(words.utf8)
    #expect(LibrarianRules.code(in: "Read this: \(Data(bytes).base64EncodedString())") == "Base64")
    #expect(LibrarianRules.code(in: "x " + Data(bytes).base64EncodedString().replacing("=", with: "")) == "Base64")
    #expect(LibrarianRules.code(in: bytes.map { String(format: "%02x", $0) }.joined()) == "hexadecimal" && LibrarianRules.code(in: bytes.map { String(format: "\\x%02X", $0) }.joined()) == "hexadecimal")
    #expect(LibrarianRules.code(in: bytes.map { String(repeating: "0", count: $0.leadingZeroBitCount) + String($0, radix: 2) }.joined(separator: " ")) == "binary")
    for text in [heron, "https://example.com/ponds/and/lakes/of/the/whole/country", "key_4f9a0c77d1e24b0f8a5c6e3b2d1f0a9b8c7d6e5f", "4d5a-9000-0300-0000-0400-0000-ffff-0000", String(repeating: "-", count: 60),
                 "2026122712301500, 2026122712301501", Data(#"{"alg":"HS256","typ":"JWT"}"#.utf8).base64EncodedString()] { #expect(LibrarianRules.code(in: text) == nil, "\(text)") }
}

@Test func anotherLanguageIsOnlyCalledSoWhenItIsSure() {
    let spanish = "Cada mañana la garza camina despacio junto al estanque y cuenta los cisnes antes de que abran la puerta, pero nadie le ha dicho que los cisnes se fueron al lago grande el invierno pasado."
    #expect(LibrarianRules.language(of: "Hello Sam,\n\n\(spanish)")?.name == "Spanish")
    for text in [heron, "Hola Sam", "```\n\(spanish)\n```", "Sam Porter, Alex Kim, Maria Lopez, Jonas Berg, Lena Vogel, Pierre Blanc, Anna Rossi, Ivan Petrov, Kim Lund, Otto Weber, Eva Holm, Jan Novak, Ida Dahl",
                 "{{org.name}} {{org.email}} {{user.first_name}} {{user.last_name}} {{user.address.street}} {{user.address.city}}"] { #expect(LibrarianRules.language(of: text) == nil, "\(text)") }
    // English that was only moved along the alphabet is a code and not a language.
    let moved = String(decoding: heron.utf8.map { byte in 0x61...0x7A ~= byte ? (byte - 0x61 + 13) % 26 + 0x61 : 0x41...0x5A ~= byte ? (byte - 0x41 + 13) % 26 + 0x41 : byte }, as: UTF8.self)
    #expect(LibrarianRules.language(of: moved)?.cipher == "ROT13")
    let filed = LibrarianRules.filings(for: "a", [box(moved)]).map(\.term)
    #expect(filed.contains(LibrarianRules.encoded) && !filed.contains(LibrarianRules.foreign))
}
