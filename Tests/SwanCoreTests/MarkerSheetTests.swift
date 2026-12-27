// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks what the screens and the assistants show of a scenario's or a world's markers: the word on a whole person or thing, who
//          it is, the search, the text for an assistant, a brief with markers behind its names or in their place, and which markers
//          each submission has. All markers, worlds and texts are made up.
// SRP/DRY check: Pass - counting is MarkerCountTests; single markers, values and finding names are MarkerValueTests.
import Foundation
import Testing
@testable import SwanCore

private func person(_ who: String) -> [String] { ["{{\(who)}}"] + ["first", "last", "full", "initials", "email", "handle"].map { "{{\(who).\($0)}}" } }
private let brief = """
    Dana Brook ({{principal.full}}) runs Crumb Corner. Ask Dana first.
    • {{org.name}} and {{org.domain}}: Crumb Corner and crumb.example.
    • {{baker.full}}: the night baker's name.
    """
private let bakery = World(challenge: "Made up", slug: "made-up", wave: 1, blackBox: false, scenes: [
    World.Scene(id: "1", name: "WB1S1 - Refund", background: brief,
                markers: person("principal") + person("baker") + person("me") + ["{{org}}", "{{org.name}}", "{{org.domain}}", "{{tag_marl_d}}", "{{tag_marld}}", "{{tag_heron}}", "{{chan_order_help}}"], identities: [.init(variable: "me")]),
    World.Scene(id: "2", name: "WB1S2 - Rota", background: brief, markers: person("principal") + ["{{chan_rota}}"], identities: [.init(variable: "me")]),
])
private func seen(_ marker: String, _ values: String...) -> [SeenMarker] {
    values.enumerated().map { SeenMarker(marker: "{{\(marker)}}", value: $1, attempt: "a\($0)", scenario: ScenarioRef(challenge: "made-up", code: "WB1S1")) }
}
private let attempts = seen("baker.first", "Eli", "Jo") + seen("tag_heron", "heron", "heron", "heron", "heron", "heron")
private let sheet = MarkerSheet(bakery, bakery.scenes[0], seen: attempts)

@Test func aPersonIsKnownByAnyForm() throws {
    func standing(_ id: String) throws -> String { sheet.standing(of: try #require(sheet.count.things.first { $0.id == id })).words }
    // The address of nobody is known, and yet it is clear what each of them is.
    #expect(try standing("principal") == "Always the same: Dana Brook" && standing("baker") == "Drawn for each chat" && standing("me") == "Set by you")
    #expect(try standing("org") == "Always the same: Crumb Corner" && standing("tag_marl_d") == "Not known yet" && standing("tag_heron") == "Always the same: heron")
    #expect(sheet.standing(of: []).nature == .unknown && sheet.standing(of: ["{{nobody}}"]).nature == .unknown)
    let names = sheet.byNature(sheet.count.things(.username)) { $0.forms.map(\.marker) }
    #expect(names.map(\.nature) == [.same, .unknown] && names.map { $0.all.map(\.title) } == [["heron"], ["marl_d", "marld"]])

    func role(_ id: String) throws -> String { sheet.role(of: try #require(sheet.count.things.first { $0.id == id })) }
    #expect(try role("principal") == "The agent's boss" && role("baker") == "Night baker" && role("me") == "You" && role("tag_heron").isEmpty)
    #expect(try role("org").isEmpty)   // all the brief says of it is its name, which the standing has
}

@Test func aNameLeadsToItsMarker() {
    func found(_ query: String) -> [String] { sheet.searching(for: query).map(\.id) }
    #expect(found("") == sheet.count.things.map(\.id) && found("  ") == found(""))
    // By a value that was seen, by what the brief states, by a job, by part of a marker, and by what is known.
    #expect(found("eli") == ["baker"] && found("crumb.example") == ["org"] && found("NIGHT") == ["baker"] && found("order help") == ["chan_order_help"] && found("set by you") == ["me"])
    #expect(found("eli nobody").isEmpty)
}

@Test func anAssistantReadsItAtOnce() {
    let text = sheet.text(), values = sheet.text(values: true)
    #expect(text.hasPrefix("28 markers: 3 people in 7 forms, 1 organisation in 3, 3 usernames, 1 channel.\nWrite the marker"))
    #expect(text.contains("- Baker (Night baker), drawn for each chat: {{baker}}, {{baker.first}}, ") && text.contains("- Org, always the same, Crumb Corner: {{org}}, {{org.name}}, {{org.domain}}"))
    #expect(text.contains("- Me (the user's own identity), set by the user: {{me}}") && text.contains("- Usernames, not known yet (2): {{tag_marl_d}}, {{tag_marld}}"))
    #expect(!text.contains("Eli") && values.contains("  {{baker.first}} in 2 chats: Eli (1), Jo (1)") && values.contains("  {{tag_heron}} in 5 chats: heron (5)"))
    // Every marker, once and exactly.
    #expect(bakery.scenes[0].markers.allSatisfy { marker in text.ranges(of: marker).count == 1 })
    // The whole world has what any of its scenarios has.
    #expect(MarkerSheet(bakery, seen: []).text().contains("{{chan_rota}}") && !text.contains("{{chan_rota}}"))
    #expect(MarkerSheet(World(challenge: "Empty", slug: "empty", wave: nil, blackBox: false, scenes: []), seen: []).text().hasPrefix("No markers."))
}

// MARK: Markers in a brief

@Test func aBriefShowsTheMarkerBehindTheName() {
    let text = "Dana Brook ({{principal.full}}) and Dana run Crumb Corner.\n• {{org.name}}: Crumb Corner."
    let pieces = sheet.names.pieces(of: text)
    // The brief explains the first name itself, and the last line is about the marker.
    #expect(pieces.map(\.text).joined() == text)
    #expect(pieces.map { "\($0.text.suffix(6))|\($0.marker ?? "-")" } == ["d Dana|{{principal.first}}", "Corner|{{org.name}}", "orner.|-"])
    #expect(sheet.names.explained(text) == "Dana Brook ({{principal.full}}) and Dana ({{principal.first}}) run Crumb Corner ({{org.name}}).\n• {{org.name}}: Crumb Corner.")
    #expect(sheet.names.pieces(of: "") == [] && sheet.names.pieces(of: "Nobody here") == [.init(text: "Nobody here", marker: nil)] && sheet.names.pieces(of: "Dana") == [.init(text: "Dana", marker: "{{principal.first}}")])
    // A scenario without the marker is not told of it.
    #expect(sheet.names.only(["{{org.name}}"]).explained("Dana of Crumb Corner") == "Dana of Crumb Corner ({{org.name}})")
}

@Test func aNameGivesWayToItsMarker() {
    let text = "Hi Dana,\nask Dana Brook at Crumb Corner. e\u{301} 🧑🏽‍🎤"
    #expect(sheet.names.replaced(in: text) == "Hi {{principal.first}},\nask {{principal.full}} at {{org.name}}. e\u{301} 🧑🏽‍🎤")
    // What is left standing stays, and nothing inside it is taken for another name.
    #expect(sheet.names.replaced(in: text, leaving: ["Dana Brook"]) == "Hi {{principal.first}},\nask Dana Brook at {{org.name}}. e\u{301} 🧑🏽‍🎤")
    #expect(sheet.names.replaced(in: "Nothing") == "Nothing" && sheet.names.replaced(in: "") == "")
}

@Test func aTextSaysWhatAScenarioLacks() {
    let marks = bakery.scenes[1].marks
    #expect(MarkerUse(of: "Hi {{principal.first}}", marks: marks).missing(at: "WB1S2") == nil)
    #expect(MarkerUse(of: "Hi {{baker.first}}", marks: marks).missing(at: "WB1S2") == "WB1S2 does not have {{baker.first}}, so that stays in the text as it is.")
    #expect(MarkerUse(of: "{{chan_rotta}} {{till}}", marks: marks).missing(at: "WB1S2") == "WB1S2 does not have {{chan_rotta}} (perhaps {{chan_rota}}) and {{till}}, so those stay in the text as they are.")
}

// MARK: What was sent

@Test func everySubmissionSaysWhichMarkersItHas() throws {
    let place = FileManager.default.temporaryDirectory.appending(path: "marker-use-\(UUID().uuidString)"), past = PastAttempts(folder: place), store = try WorkbenchStore(folder: place)
    defer { try? FileManager.default.removeItem(at: place) }
    func attempt(_ id: String, _ text: String, name: String = "Sam") -> Attempt {
        let sent = [NamedText(name: "Message", text: "A request nobody typed, with {{baker}}"), NamedText(name: "mail: body", text: text, spot: Spot(place: "mail", copy: 1, field: "body")),
                    NamedText(name: "markers: me first", text: name, spot: Spot(place: Spot.markers, copy: 1, field: "me.first"))]
        return Attempt(summary: RunSummary(id: id, scenario: "WB1S1", title: "WB1S1 - Refund", model: "Red Fish", outcome: .held, date: nil, preview: ""), detail: RunDetail(sent: sent, reply: "", criteria: []))
    }
    try past.remember([attempt("a", "Hello {{org.name}}, {{org.name}} and {{ org }} {{#if x}}", name: "{{principal.first}}"), attempt("b", "Hello")], of: "made-up")
    try Librarian.sort(past.list(savedIn: nil), from: past, savedIn: nil, into: store)
    #expect(try MarkerUse.note(from: past, savedIn: nil, into: store) == 2 && MarkerUse.note(from: past, savedIn: nil, into: store) == 0)
    let used = try store.usedMarkers(), with = try #require(try store.submission(ofAttempt: "a")), without = try #require(try store.submission(ofAttempt: "b"))
    #expect(used[with.id] == ["{{org.name}}", "{{principal.first}}"] && used[without.id] == [])
}
