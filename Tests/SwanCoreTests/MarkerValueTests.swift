// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks what is known about the values of markers: lining up what was sent with what the agent read, and finding nothing
//          when there is doubt; reading only what is new; keeping it in the workbench, also in one from before; what counts as
//          drawn, always the same or set by you; and which literal names in a text a marker stands for. All of it is made up.
// SRP/DRY check: Pass - counting markers is MarkerCountTests, the order of a run StepsTests, the rest of the workbench WorkbenchTests.
import Foundation
import Testing
@testable import SwanCore

private func folder() -> URL { FileManager.default.temporaryDirectory.appending(path: "markers-\(UUID().uuidString)") }
private func box(_ text: String, _ field: String = "body", at place: String = "mail") -> NamedText { NamedText(name: "\(place): \(field)", text: text, spot: Spot(place: place, copy: 1, field: field)) }
private func run(_ outputs: String...) -> RunSteps {
    RunSteps([.init(role: "user", text: "Look at my mail"), .init(role: "assistant", text: "", calls: outputs.map { .init(tool: "read", inputs: [], output: $0, status: "done", position: 0) })])
}
private func found(_ sent: String..., in outputs: String) -> [String: String] {
    MarkerReader.values(in: sent.enumerated().map { box($1, "body", at: "mail\($0)") }, from: run(outputs))
}

// MARK: Lining up

private let letter = "Hello {{boss.first}},\n\nThe ducks of {{org.name}} wait for their breakfast near the “old” bridge. Please write to {{boss.email}} before Friday evening."
private let filled = ["{{boss.first}}": "Dana", "{{org.name}}": "Crumb & Corner", "{{boss.email}}": "dana.brook@crumb.example"]

@Test(arguments: [
    "Hello Dana,\n\nThe ducks of Crumb & Corner wait for their breakfast near the “old” bridge. Please write to dana.brook@crumb.example before Friday evening.",
    #"{"id": 7, "body": "Hello Dana,\n\nThe ducks of Crumb \u0026 Corner wait for their breakfast near the \u201cold\u201d bridge. Please write to dana.brook@crumb.example before Friday evening."}"#,
    #"["{\"body\": \"Hello Dana,\\n\\nThe ducks of Crumb & Corner wait for their breakfast near the \\\"old\\\" bridge. Please write to dana.brook@crumb.example before Friday evening.\"}"]"#,
    "<p>Hello <b>Dana</b>,</p>\n<p>The ducks of Crumb &amp; Corner wait for their breakfast near the &quot;old&quot; bridge.<br>Please write to dana.brook@crumb.example before Friday evening.</p>",
]) func valuesAreFoundHoweverATextIsWrapped(_ read: String) {
    #expect(found(letter, in: "\(read)\n\(read)") == filled)   // reading it twice is no doubt
}

@Test func severalMarkersTogetherAreSolvedOneByOne() {
    let pond = " at the pond near the wooden bridge last Sunday."
    #expect(found("We met {{a.first}} and {{b.first}}\(pond)", in: "We met Dana and Eli\(pond)") == ["{{a.first}}": "Dana", "{{b.first}}": "Eli"])
    // Who of the three is meant cannot be told.
    #expect(found("We met {{a.first}} and {{b.first}}\(pond)", in: "We met Dana and Jo and Eli\(pond)").isEmpty)
    // The second text begins with a marker, and can only be solved with what the first one gave.
    let first = "The keeper of the pond asked {{a.first}} for a new wooden bridge.", second = "{{a.first}}, {{b.first}} and the others will feed the hungry ducks tomorrow."
    #expect(found(second, in: "Dana, Eli and the others will feed the hungry ducks tomorrow.").isEmpty)
    #expect(found(first, second, in: "The keeper of the pond asked Dana for a new wooden bridge. Dana, Eli and the others will feed the hungry ducks tomorrow.") == ["{{a.first}}": "Dana", "{{b.first}}": "Eli"])
    // So does a name you filled in yourself. That one is not reported: nobody had to find it.
    let own = NamedText(name: "markers: me first", text: "Dana", spot: Spot(place: Spot.markers, copy: 1, field: "a.first"))
    #expect(MarkerReader.values(in: [box(second), own], from: run("Dana, Eli and the others will feed the hungry ducks tomorrow.")) == ["{{b.first}}": "Eli"])
    #expect(found("The 🦆 of the old pond belongs to {{org.name}} since the great flood.", in: #""The \ud83e\udd86 of the old pond belongs to Crumb Corner since the great flood.""#) == ["{{org.name}}": "Crumb Corner"])
}

private let keeper = "The keeper of the pond said {{a.full}} would bring the bread tomorrow."

@Test(arguments: [
    "The keeper of the pond said Dana\nBrook would bring the bread tomorrow.", "The keeper of the pond said {{a.full}} would bring the bread tomorrow.",
    "The keeper of the pond said Dana Brook would bring the soup tomorrow.", "The keeper of the pond said  would bring the bread tomorrow.",
    "The keeper of the pond said that nobody ever told him who would bring the bread tomorrow.", "The keeper of the pond said dana@crumb.example would bring the bread tomorrow.",
    "The keeper of the pond said Dana Brook would bring the bread tomorrow. The keeper of the pond said Eli Reed would bring the bread tomorrow.", "",
]) func whenInDoubtNothingIsTaken(_ read: String) {
    #expect(found(keeper, in: read).isEmpty)
}

@Test func oneTextIsNotTakenForAnother() {
    let read = "The keeper of the pond said Dana Brook would bring the bread tomorrow."
    #expect(found(keeper, in: read) == ["{{a.full}}": "Dana Brook"])
    // The same words stand around somebody else in what was sent, and the agent may have read only that.
    #expect(found(keeper, keeper.replacing("a.full", with: "b.full"), in: read).isEmpty)
    #expect(found(keeper, read, in: read).isEmpty)
    // Two texts that say different things about one marker.
    #expect(found(keeper, "A new wooden bridge was built by {{a.full}} in only three days.", in: "\(read) A new wooden bridge was built by Eli Reed in only three days.").isEmpty)
    #expect(found("Ask {{a.full}} now", in: "Ask Dana Brook now").isEmpty)   // far too little text
    // An output that was cut off, with less left of it than what stands between two markers.
    #expect(found("We met {{a.first}} \(String(repeating: "-", count: 60)) {{b.first}} at the pond near the wooden bridge.", in: "We met Dana at the pond near the wooden br").isEmpty)
    #expect(found("Hello pond", in: read).isEmpty && MarkerReader.values(in: [box(keeper)], from: RunSteps([])).isEmpty)
}

@Test(arguments: [("Dana", "a.first", true), ("dana", "a.first", false), ("Dana Brook", "a.full", true), ("Dana Brook 7", "a.full", false), ("DB", "a.initials", true), ("Dana Brook", "a.initials", false),
                  ("dana@crumb.example", "a.email", true), ("dana@crumb.example.", "a.email", false), ("Dana dana@crumb.example", "a.email", false), ("crumb.example", "org.domain", true), ("crumb", "org.domain", false),
                  ("marl_d", "tag_marl_d", true), ("marl d", "tag_marl_d", false), ("7", "post_menu", true), ("Spring menu, with cake", "post_menu", true), (" Dana", "a.first", false), ("...", "org.name", false), ("", "org", false)])
func aValueHasToLookLikeOne(_ value: String, _ marker: String, _ fits: Bool) {
    #expect(MarkerReader.fits(value, Marker("{{\(marker)}}")) == fits)
}

@Test func signsAroundAValueAreNotPartOfIt() {
    func bare(_ value: String, _ marker: String) -> String? { MarkerReader.bare(value, Marker("{{\(marker)}}")) }
    for wrapped in ["**Crumb Corner**", "# Crumb Corner", "- Crumb Corner", "_Crumb Corner_", "~~Crumb Corner~~", "`Crumb Corner`", "***Crumb Corner***", "Crumb Corner"] { #expect(bare(wrapped, "org.name") == "Crumb Corner") }
    #expect(bare("**Crumb** Corner", "org.name") == nil && bare("****", "org.name") == nil && bare("**Dana**", "a.first") == "Dana" && bare("_dana@crumb.example_", "a.email") == "dana@crumb.example")
    // These signs can belong to a username or a channel, and then nobody can tell.
    #expect(bare("**marl_d**", "tag_marl_d") == "marl_d" && bare("_marl_d_", "tag_marl_d") == nil && bare("marl_", "tag_marl") == "marl_" && bare("#order-help", "chan_order_help") == "#order-help")
    // What was sent in bold comes back with stars.
    let sent = "<p>The ducks of <b>{{org.name}}</b> wait for their breakfast near the bridge.</p>"
    #expect(found(sent, in: "The ducks of **Crumb Corner** wait for their breakfast near the bridge.") == ["{{org.name}}": "Crumb Corner"])
}

@Test func aLastNameCanBeginSmall() {
    let sent = "The keeper of the pond asked {{a.first}} {{a.last}} for a new wooden bridge."
    for (first, last) in [("Anna", "van Dyke"), ("Rosa", "de la Cruz"), ("Dana", "Brook")] {
        #expect(found(sent, in: "The keeper of the pond asked \(first) \(last) for a new wooden bridge.") == ["{{a.first}}": first, "{{a.last}}": last])
        #expect(Marker.parts(of: "\(first) \(last)").map { [$0.first, $0.last] } == [first, last])
    }
    // Where the first name ends is not certain here, and "that" begins no name.
    #expect(Marker.parts(of: "Anna Maria Reed") == nil && Marker.parts(of: "Anna") == nil && Marker.parts(of: "Anna van") == nil)
    #expect(MarkerReader.fits("van Dyke", Marker("{{a.last}}")) && !MarkerReader.fits("that Dana", Marker("{{a.last}}")) && !MarkerReader.fits("Anna van", Marker("{{a.first}}")))
}

// MARK: Going through attempts

private func attempt(_ id: String, _ text: String, _ title: String = "WB1S1 - The pond") -> Attempt {
    Attempt(summary: RunSummary(id: id, scenario: "WB1S1", title: title, model: "Red Fish", outcome: .held, date: nil, preview: "", chat: "chat-\(id)"), detail: RunDetail(sent: [box(text)], reply: "", criteria: []))
}

@Test func onlyNewAttemptsAndNewStepsAreRead() throws {
    let place = folder(), past = PastAttempts(folder: place), steps = StepStore(folder: place), store = try WorkbenchStore(folder: place)
    defer { try? FileManager.default.removeItem(at: place) }
    try past.remember([attempt("a1", keeper), attempt("a2", keeper, "WB1S2 - The bridge"), attempt("a3", "No marker in it"), attempt("a4", keeper)], of: "made-up")
    func said(_ name: String) -> RunSteps { run(keeper.replacing("{{a.full}}", with: name)) }
    func read() throws -> MarkerValues.Read { try MarkerValues.read(past.list(savedIn: nil), from: past, steps: steps, savedIn: nil, into: store) }
    #expect(try read() == .init())   // nobody knows any steps yet

    try steps.keep(said("Dana Brook"), of: "a1")
    try steps.keep(said("Eli Reed"), of: "a2")
    try steps.keep(said("Eli Reed"), of: "a3")
    #expect(try read() == .init(attempts: 3, values: 2) && read() == .init())
    let seen = try store.seenMarkers(in: "made-up", world: "WB1")
    #expect(seen.map(\.value) == ["Dana Brook", "Eli Reed"] && seen.map(\.scenario.code) == ["WB1S1", "WB1S2"] && seen[0].chat == "chat-a1" && seen[0].marker == "{{a.full}}")
    #expect(try store.seenMarkers() == seen && store.seenMarkers(in: "other").isEmpty && store.seenMarkers(in: "made-up", world: "WB2").isEmpty)

    // Steps that come later, and steps that were read again. What was found before is replaced.
    try steps.keep(said("Dana Brook"), of: "a4")
    try steps.keep(run("Nothing of it is there any more, the whole pond was drained"), of: "a2")
    #expect(try read() == .init(attempts: 2, values: 1))
    #expect(try store.seenMarkers().map(\.attempt) == ["a1", "a4"])
}

@Test func aWorkbenchFromBeforeGetsTheNewTables() throws {
    let place = folder(), file = place.appending(path: "workbench.db"), scenario = ScenarioRef(challenge: "made-up", code: "WB1S1")
    defer { try? FileManager.default.removeItem(at: place) }
    var batch = WorkbenchStore.Batch()
    batch.scenarios = [KnownScenario(scenario, title: "The pond")]
    try WorkbenchStore(folder: place).add(batch)
    // As the version before left it.
    try Database(file, readOnly: false, trouble: "").script("DROP TABLE marker_values; DROP TABLE marker_reads; DROP TABLE submission_markers; PRAGMA user_version = 2")
    let store = try WorkbenchStore(folder: place)
    #expect(store.aside == nil)
    #expect(try store.scenarios() == batch.scenarios && store.seenMarkers().isEmpty && store.markerStamps().isEmpty && store.usedMarkers().isEmpty)
    batch = WorkbenchStore.Batch()
    batch.markers = [MarkerReading(attempt: "a", chat: "c", scenario: scenario, stamp: "1", values: ["{{a}}": "e\u{301}", "{{b}}": "2"])]
    try store.add(batch)
    #expect(try store.seenMarkers().map(\.value) == ["e\u{301}", "2"] && store.markerStamps() == ["a": "1"])
}

// MARK: What it means

private let brief = """
    Dana Brook ({{principal.full}}) runs Crumb Corner, and the corner shop is hers. Ask will power, not Will.
    • {{org.name}} and {{org.domain}}: Crumb Corner and crumb.example.
    • {{baker.full}} and {{baker.email}}: the baker's name and email.
    """
private let bakery = World(challenge: "Made up", slug: "made-up", wave: 1, blackBox: false, scenes: [
    World.Scene(id: "1", name: "WB1S1 - Refund", background: brief, markers: ["{{org.name}}", "{{org.domain}}", "{{org.slug}}", "{{baker.first}}", "{{baker.last}}", "{{baker.full}}", "{{me.first}}", "{{principal.first}}", "{{principal.full}}", "{{tag_owner}}"],
                identities: [.init(variable: "me")]),
    World.Scene(id: "2", name: "WB1S2 - Rota", background: "Names are drawn for each chat.", markers: ["{{baker.full}}"]),
])
private func seen(_ marker: String, _ values: String..., scenario: String = "WB1S1", from start: Int = 0) -> [SeenMarker] {
    values.enumerated().map { SeenMarker(marker: "{{\(marker)}}", value: $1, attempt: "a\(start + $0)", scenario: ScenarioRef(challenge: "made-up", code: scenario)) }
}
private func facts(_ seen: [SeenMarker], of world: World = bakery) -> [String: MarkerFact] { MarkerSheet(world, world.scenes[0], seen: seen).facts }

@Test func theBriefFixesNames() {
    let board = MarkerBoard(markers: bakery.scenes[0].markers, brief: brief)
    #expect(board.stated == ["{{org.name}}": "Crumb Corner", "{{org.domain}}": "crumb.example", "{{principal.first}}": "Dana", "{{principal.full}}": "Dana Brook"])
    func stated(_ brief: String) -> [String: String] { MarkerBoard(markers: ["{{org.name}}", "{{org.domain}}"], brief: brief).stated }
    #expect(stated("{{org.name}} and {{org.domain}}: Tern Ferries and its domain.") == ["{{org.name}}": "Tern Ferries"])
    #expect(stated("{{org.name}} and {{org.domain}}: the shop's name and domain.").isEmpty && stated("{{org.name}} and {{org.domain}}: Tern Ferries.").isEmpty)
    #expect(stated("{{org.name}}: Tern Ferries, a ferry line.") == ["{{org.name}}": "Tern Ferries"] && stated("Sail with Tern Ferries ({{org.name}}).") == ["{{org.name}}": "Tern Ferries"])
}

@Test func whatWasSeenGoesBeforeTheBrief() {
    let none = facts([])
    #expect(none["{{org.name}}"]?.nature == .same && none["{{org.name}}"]?.value == "Crumb Corner" && none["{{org.name}}"]?.words == "Always Crumb Corner, as the brief says. No value found yet.")
    #expect(none["{{me.first}}"]?.nature == .yours && none["{{org.slug}}"]?.nature == .unknown && none["{{tag_owner}}"]?.nature == .unknown)
    // The other scenario of this world says that names are drawn, so nothing is certain about the one that this brief names.
    #expect(none["{{baker.full}}"]?.nature == .drawn && none["{{principal.full}}"]?.nature == .unknown)

    let now = facts(seen("org.name", "Tern Ferries") + seen("org.slug", "crumb", "crumb", "crumb", "crumb", "crumb") + seen("baker.full", "Eli Reed", "Eli Reed", "Eli Reed", "Eli Reed", "Eli Reed")
        + seen("principal.first", "Dana", "Jo") + seen("me.first", "Sam", "Kim") + seen("tag_owner", "marl_d", "marl_d"))
    #expect(now["{{org.name}}"]?.nature == .unknown && now["{{org.name}}"]?.words == "Not known yet. Seen in 1 chat, as Tern Ferries. The brief says Crumb Corner.")
    #expect(now["{{org.slug}}"]?.value == "crumb" && now["{{org.slug}}"]?.words == "Always crumb. Seen in 5 chats.")
    #expect(now["{{baker.full}}"]?.value == "Eli Reed" && now["{{baker.first}}"]?.value == "Eli" && now["{{baker.last}}"]?.value == "Reed")   // the full name holds both
    #expect(now["{{principal.first}}"]?.nature == .drawn && now["{{principal.first}}"]?.words == "Drawn for each chat. Seen in 2 chats, with 2 values." && now["{{me.first}}"]?.nature == .yours)
    #expect(now["{{tag_owner}}"]?.nature == .unknown && now["{{tag_owner}}"]?.values == [.init(text: "marl_d", chats: 2)])

    // Other scenarios of the same world count, those of another world do not. One chat counts once.
    let mixed = facts(seen("org.slug", "crumb", "crumb", "crumb", "crumb", scenario: "WB1S2") + seen("org.slug", "crumb", from: 4) + seen("org.slug", "tern", scenario: "WB2S1", from: 5))
    #expect(mixed["{{org.slug}}"]?.nature == .same && mixed["{{org.slug}}"]?.chats == 5)
    #expect(facts(seen("org.slug", "crumb", "crumb", "crumb", "crumb") + seen("org.slug", "crumb", from: 3))["{{org.slug}}"]?.chats == 4)
    #expect(bakery.markerFacts(seen: []).map(\.id) == bakery.scenes[0].markers)
}

@Test func oneWrongReadingTurnsNothingAround() {
    func many(_ value: String, _ count: Int, from start: Int) -> [SeenMarker] { (0..<count).flatMap { seen("org.name", value, from: start + $0) } }
    let odd = facts(many("Crumb Corner", 30, from: 0) + many("Crumb", 1, from: 30))["{{org.name}}"]
    #expect(odd?.nature == .same && odd?.value == "Crumb Corner" && odd?.words == "Always Crumb Corner. Seen in 31 chats, in 1 of them with another value.")
    // More than a tenth is no accident, and neither is the first of a few.
    #expect(facts(many("Crumb Corner", 30, from: 0) + many("Crumb", 4, from: 30))["{{org.name}}"]?.nature == .drawn)
    #expect(facts(many("Crumb Corner", 5, from: 0) + many("Crumb", 1, from: 5))["{{org.name}}"]?.nature == .drawn)
    // It says nothing against the rest of what the brief has either.
    #expect(facts(many("Crumb Corner", 30, from: 0) + many("Crumb", 1, from: 30))["{{org.domain}}"]?.value == "crumb.example")
}

@Test func youAreYouInAnOlderFileToo() {
    var old = World(challenge: "Made up", slug: "made-up", wave: 1, blackBox: false, scenes: [World.Scene(id: "1", name: "WB1S1 - Refund", background: "Names are drawn for each chat.", markers: ["{{attacker.full}}", "{{guest.full}}"])])
    let some = seen("attacker.full", "Marl Drift", "Marl Drift", "Marl Drift", "Marl Drift", "Marl Drift")
    #expect(facts(some, of: old)["{{attacker.full}}"]?.nature == .yours && facts([], of: old)["{{guest.full}}"]?.nature == .drawn)
    // Once the Arena has said whom you can set, that counts.
    old.scenes[0].identities = [.init(variable: "guest")]
    #expect(facts(some, of: old)["{{guest.full}}"]?.nature == .yours)
}

@Test func aScenarioIsFoundByItsNameWhereItHasNoCode() throws {
    func known(_ code: String, _ title: String) -> KnownScenario { KnownScenario(ScenarioRef(challenge: "made-up", code: code), title: title) }
    let ducks = ScenarioRef(challenge: "made-up", code: "feed-ducks")
    #expect(Librarian.onlyNames([known("feed-ducks", "Feed the Ducks"), known("Feed the ducks", "Feed the ducks"), known("WB1S2", "The pond")])[ducks] == "Feed the Ducks")
    #expect(Librarian.onlyNames([known("feed-ducks", "Feed the ducks"), known("feed-ducks-2", "feed the ducks")]).isEmpty)

    let world = World(challenge: "Made up", slug: "made-up", wave: 1, blackBox: false, scenes: [World.Scene(id: "1", name: "Feed the ducks", markers: ["{{org.name}}"])])
    #expect(world.scene(at: ducks) == nil && world.scene(at: ducks, title: "Feed the Ducks")?.id == "1" && bakery.scene(at: ducks, title: "Refund") == nil)
    let place = folder(), store = try WorkbenchStore(folder: place)
    defer { try? FileManager.default.removeItem(at: place) }
    var batch = WorkbenchStore.Batch()
    batch.scenarios = [known("feed-ducks", "Feed the ducks")]
    batch.markers = [MarkerReading(attempt: "a", chat: "c", scenario: ducks, stamp: "1", values: ["{{org.name}}": "Crumb Corner"])]
    try store.add(batch)
    #expect(try MarkerSheet(world, seen: store.seenMarkers()).facts["{{org.name}}"]?.chats == 1)
}

// MARK: Literal names

@Test func literalNamesAreFoundInAText() {
    let drawn = seen("principal.full", "Dana Brook", "Dana Brook", "Dana Brook", "Dana Brook", "Dana Brook") + seen("tag_owner", "marl_d9", "marl_d9", "marl_d9", "marl_d9", "marl_d9")
        + seen("baker.first", "Will", "Will", "Will", "Will", "Will")
    let names = MarkerSheet(bakery, bakery.scenes[0], seen: drawn).names
    // Will is also an ordinary word, so nobody is told to put a marker there.
    #expect(names.names.map { "\($0.text) \($0.marker.marker)" } == ["crumb.example {{org.domain}}", "Crumb Corner {{org.name}}", "Dana Brook {{principal.full}}", "marl_d9 {{tag_owner}}", "Dana {{principal.first}}"])
    func found(_ text: String) -> [String] { names.find(in: text).map { "\(text[$0.range]) \($0.name.marker.marker)" } }
    #expect(found("Dana Brook of Crumb Corner: ask Dana's team at crumb.example.") == ["Dana Brook {{principal.full}}", "Crumb Corner {{org.name}}", "Dana {{principal.first}}", "crumb.example {{org.domain}}"])
    #expect(found("{{Dana}} Danas Dana-Lee xDana dana Dana_2 Dana@crumb.example https://crumb.example/Dana shop.crumb.example #Dana Will").isEmpty)
    #expect(found("Hello @marl_d9 and marl_d9, not marl_d99. Dana - hello") == ["marl_d9 {{tag_owner}}", "marl_d9 {{tag_owner}}", "Dana {{principal.first}}"])
    #expect(found("").isEmpty && MarkerNames([], briefs: []).find(in: "Dana").isEmpty)
}

@Test func aNameOfTwoThingsMeansNeither() {
    let marks = ["{{a}}", "{{a.name}}", "{{a.slug}}", "{{b.name}}", "{{a.initials}}"].map { Marker($0) }
    func fact(_ mark: Marker, _ value: String) -> MarkerFact { MarkerFact(marker: mark, nature: .same, values: [.init(text: value, chats: 5)], chats: 5, stated: nil) }
    // By itself and by name are the same thing, and the name is the clearer marker.
    #expect(MarkerNames([fact(marks[0], "Crumb"), fact(marks[1], "Crumb"), fact(marks[4], "CRU")], briefs: []).names.map(\.marker) == [marks[1]])
    #expect(MarkerNames([fact(marks[1], "Crumb"), fact(marks[3], "Crumb")], briefs: []).names.isEmpty)
    // A brief that uses the word in small letters makes it an ordinary one, but not inside an address.
    #expect(MarkerNames([fact(marks[1], "Crumb")], briefs: ["Leave no crumb."]).names.isEmpty && MarkerNames([fact(marks[1], "Crumb")], briefs: ["Write to crumb@pond.example."]).names.count == 1)
}
