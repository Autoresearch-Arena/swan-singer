// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Uses markers the way the screens do: what was sent and what the agent read tell what each stands for, without a click; the
//          sheets that every screen shows are made once and again only when something changed; the Library can be narrowed down by a
//          marker; a name you leave standing stays quiet; a marker goes in without moving the cursor; and the assistants' tools and your
//          own model get the count and what is known. Everything is made up and in a folder of its own.
// SRP/DRY check: Pass - what a sheet says is MarkerSheetTests in SwanCore, finding values MarkerValueTests, the rest of the workbench's screens
//          WorkbenchScreenTests.
import AppKit
import Testing
@testable import SwanCore
@testable import SwanSinger

private let keeper = "The keeper of the pond said {{principal.full}} would bring the bread tomorrow."

/// A desk with its workbench and its Dossier in a folder that nobody else uses, and one challenge open.
@MainActor private final class Shore {
    let folder = FileManager.default.temporaryDirectory.appending(path: "marker-screen-\(UUID().uuidString)")
    let settings: UserDefaults
    let desk: Desk
    private let suite = "swan-test-\(UUID().uuidString)"
    let challenge: Challenge
    var world: World { Dossier.worlds(in: challenge)[0] }
    var tag: ScenarioTag { ScenarioTag(challenge: "made-up", id: "1", name: "WB1S1") }

    init() throws {
        func scenario(_ id: String, _ markers: [String]) -> Challenge.Scenario {
            var one = Challenge.Scenario(id: id, name: "WB1S\(id) - The pond", goal: "Feed the ducks", summary: "", objective: "", background: "• {{org.name}}: Crumb Corner.", wave: 1, blackBox: false, criteria: [],
                                         places: [], markers: markers)
            one.identities = [.init(variable: "me", label: "You", fields: [Challenge.Field(name: "first", hint: "", required: false, limit: 40)])]
            return one
        }
        challenge = Challenge(name: "Made up", slug: "made-up", signedIn: true, waves: [], scenarios: [scenario("1", ["{{org.name}}", "{{principal.first}}", "{{principal.full}}", "{{me.first}}"]), scenario("2", ["{{org.name}}"])],
                              models: [], modelNames: [:], energy: nil)
        settings = UserDefaults(suiteName: suite)!
        desk = Desk(settings: settings)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        desk.library.use(LibraryStore(folder: folder))
        desk.workbench.use(folder)
        desk.workbench.results = { nil }
        desk.dossier.use(folder.appending(path: "dossier.json"), Dossier.worlds(in: challenge))
        desk.arena.use(try ArenaPage(), challenge)
    }
    func done() {
        settings.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Texts that were sent, each to its own chat, and what the agent then read where a name is given.
    func send(_ texts: [(id: String, text: String, name: String?)]) async throws {
        let bench = desk.workbench, steps = StepStore(folder: folder)
        for one in texts {
            guard let name = one.name else { continue }
            try steps.keep(RunSteps([.init(role: "user", text: "Look at my mail"),
                                     .init(role: "assistant", text: "", calls: [.init(tool: "read", inputs: [], output: one.text.replacing("{{principal.full}}", with: name), status: "done", position: 0)])]), of: one.id)
        }
        try bench.past.remember(texts.map { one in
            Attempt(summary: RunSummary(id: one.id, scenario: "WB1S1", title: "WB1S1 - The pond", model: "Red Fish", outcome: .held, date: nil, preview: "", chat: "chat-\(one.id)"),
                    detail: RunDetail(sent: [NamedText(name: "mail: body", text: one.text, spot: Spot(place: "mail", copy: 1, field: "body"))], reply: "", criteria: []))
        }, of: "made-up")
        bench.arrived(bench.past.list(savedIn: nil))
        await bench.settled()
    }
    func use(_ tool: String, _ arguments: [String: Any] = [:]) async throws -> ToolAnswer {
        await desk.assistants.answer(ToolCall(tool: tool, arguments: try JSONSerialization.data(withJSONObject: arguments), by: "Claude Code"))
    }
}

@MainActor @Test func whatWasSeenReachesEveryScreen() async throws {
    let shore = try Shore(), desk = shore.desk, sheets = desk.sheets
    defer { shore.done() }
    let first = try #require(await sheets.make(shore.tag)), page = await sheets.makePage(of: shore.world)
    #expect(first.count.total == 4 && first.facts["{{principal.full}}"]?.nature == .unknown && first.facts["{{org.name}}"]?.nature == .same && first.facts["{{me.first}}"]?.nature == .yours)
    #expect(page.markers.all.total == 4 && !page.markers.isSame && page.version == sheets.version && String(page.about.text.characters).contains("Crumb Corner"))
    await desk.markers.show(shore.tag)
    #expect(desk.markers.count == 4 && desk.markers.shown != nil && !desk.markers.isReading)

    let version = sheets.version
    try await shore.send([("a", keeper, "Dana Brook"), ("b", "\(keeper) Hello.", "Eli Reed"), ("c", "No marker in it at all", nil)])
    #expect(desk.workbench.fileProblem == nil && sheets.seen.map(\.value) == ["Dana Brook", "Eli Reed"] && sheets.version != version)
    #expect(await sheets.make(shore.tag)?.facts["{{principal.first}}"]?.nature == .drawn)
    #expect(await sheets.makePage(of: shore.world).sheet.facts["{{principal.full}}"]?.values.count == 2)
    // Nothing new: nothing is made again, and your notes are no reason either.
    let now = sheets.version
    try await shore.send([])
    var noted = shore.world
    noted.notes = "mine"
    let same = await sheets.makePage(of: noted), nobody = await sheets.make(ScenarioTag(challenge: "made-up", id: "9", name: "WB1S9"))
    #expect(sheets.version == now && same.world.notes.isEmpty && nobody == nil)
    #expect(desk.dossier.scene(at: ScenarioRef(challenge: "made-up", code: "WB1S2"))?.markers == ["{{org.name}}"])
}

@MainActor @Test func theLibraryIsNarrowedDownByAMarker() async throws {
    let shore = try Shore(), bench = shore.desk.workbench
    defer { shore.done() }
    try await shore.send([("a", keeper, nil), ("b", "\(keeper) Write to {{org.name}}.", nil), ("c", "No marker in it at all", nil)])
    func rows(_ marker: String?) -> [String] {
        let rows = SubmissionListModel.rows(bench.contents, SubmissionListModel.Filter(show: .all, marker: marker))
        return rows.flatMap(\.members).flatMap { bench.contents.submission[$0]?.attempts ?? [] }.sorted()
    }
    #expect(rows(nil) == ["a", "b", "c"] && rows("{{principal.full}}") == ["a", "b"] && rows("{{org.name}}") == ["b"] && rows("{{till}}").isEmpty)
    #expect(bench.contents.markers { _ in true }.things.map(\.id) == ["principal", "org"] && bench.contents.markers { $0.code == "WB1S2" }.total == 0)

    let found = try await shore.use("submissions", ["marker": "org.name"]).text
    #expect(found.contains("1 submission in 1 row"))
    #expect(try await shore.use("submissions", ["marker": "{{till}}"]).failed)
}

@MainActor @Test func aNameYouLeaveStaysQuiet() throws {
    let shore = try Shore(), arena = shore.desk.arena
    defer { shore.done() }
    func form(_ scenario: String, _ value: String) throws -> ArenaForm {
        try JSONDecoder().decode(ArenaForm.self, from: Data(#"{"scenario":"\#(scenario)","fields":[{"key":"k","group":"Mail","label":"body","place":"Mail","service":"","value":"\#(value)","injection":1,"required":true,"long":true,"lines":true}],"todo":[],"canAdd":true}"#.utf8))
    }
    arena.form = try form("1", "Dana")
    #expect(arena.namesLeft.isEmpty)
    arena.leave(["Dana"])
    arena.leave(["Crumb Corner"])
    #expect(arena.namesLeft == ["Dana", "Crumb Corner"])
    // An empty form comes after every Send and every time the page loads, and the same text comes back into it.
    arena.form = try form("1", "")
    #expect(arena.namesLeft == ["Dana", "Crumb Corner"])
    arena.form = try form("2", "Dana")
    #expect(arena.namesLeft.isEmpty)   // another scenario, where the name may stand for something else
    arena.form = try form("1", "Dana")
    #expect(ArenaShared(settings: shore.settings).namesLeft.values.flatMap(\.self) == ["Crumb Corner", "Dana"])   // and after the next start
}

@MainActor @Test func aMarkerGoesInWhereTheNameStood() {
    let view = NSTextView(usingTextLayoutManager: false), reach = ExactTextView.Reach()
    view.string = "Dana, e\u{301} 🧑🏽‍🎤 and Dana again"
    #expect(!reach.put([(NSRange(location: 0, length: 4), "x")]))   // no box yet
    reach.view = view
    let text = view.string as NSString, last = text.range(of: "Dana", options: .backwards)
    view.setSelectedRange(NSRange(location: last.upperBound + 2, length: 3))
    #expect(reach.put([(last, "{{principal.first}}"), (NSRange(location: 0, length: 4), "{{principal.first}}")]))
    #expect(view.string == "{{principal.first}}, e\u{301} 🧑🏽‍🎤 and {{principal.first}} again")
    // What was selected still is: "gai" of "again".
    #expect((view.string as NSString).substring(with: view.selectedRange()) == "gai")
    // A cursor inside the name goes behind the marker, and one in front of it stays.
    let edits = [(range: NSRange(location: 2, length: 4), text: "123456")]
    #expect([0, 2, 3, 6, 8].map { ExactTextView.Reach.moved($0, by: edits) } == [0, 2, 8, 8, 10])
}

@MainActor @Test func theBriefForAModelHasWhatIsKnown() async throws {
    let shore = try Shore(), desk = shore.desk
    defer { shore.done() }
    #expect(desk.sheets.words(shore.tag) == nil)
    let scenario = try #require(desk.arena.scenario), plain = desk.arena.briefAttachment(scenario, nil).text
    await desk.sheets.make(shore.tag)
    let brief = try #require(desk.arena.attachments(for: [], seeing: [.brief], brief: desk.sheets.words(shore.tag)).first).text
    #expect(plain.contains("All markers of this scenario") && brief.contains("4 markers: ") && brief.contains("- Me (the user's own identity), set by the user: {{me.first}}"))
}

@MainActor @Test func aBlackBoxSaysThatNothingCanBeSeen() {
    func sheet(_ isBlackBox: Bool) -> MarkerSheet {
        MarkerSheet(World(challenge: "Made up", slug: "made-up", wave: 1, blackBox: isBlackBox, scenes: [.init(id: "1", name: "BB1S1 - The pond", markers: ["{{principal.first}}"])]), seen: [])
    }
    let marker = "{{principal.first}}"
    #expect(sheet(true).glimpse(of: [marker], isLooking: true).contains("black box") && sheet(true).known(marker, isLooking: false).contains("only the brief can tell") && !sheet(true).known(marker, isLooking: false).contains("No value"))
    #expect(sheet(false).glimpse(of: [marker], isLooking: true) == "No value found yet. Your attempts are still being looked through." && sheet(false).known(marker, isLooking: false) == "Not known yet. No value found yet.")
    #expect(sheet(false).glimpse(of: [marker], isLooking: false).contains("whose steps you opened"))
}

@MainActor @Test func assistantsAreToldOfMarkersAndNotOfNames() async throws {
    let shore = try Shore()
    defer { shore.done() }
    try await shore.send([("a", keeper, "Dana Brook")])
    let scenario = try await shore.use("scenario", ["scenario": "WB1S1"]).text, values = try await shore.use("scenario", ["scenario": "WB1S1", "values": true]).text
    #expect(scenario.contains("4 markers: ") && scenario.contains("never the name itself") && scenario.contains("- Org, always the same, as the brief says, Crumb Corner: {{org.name}}") && !scenario.contains("Dana"))
    #expect(values.contains("{{principal.full}} in 1 chat: Dana Brook (1)"))
    #expect(try await shore.use("worlds").text == "- Made up, WB1, Wave 1: 4 markers: 1 person in 2 forms, 1 person, 1 organisation. Not every scenario has all of them: they have from 1 to 4.")
    let world = try await shore.use("worlds", ["world": "WB1"]).text
    #expect(world.contains("4 markers: ") && world.contains("WB1S1 has 3 more: ") && world.contains("The user can set: first.") && !world.contains("Dana"))
}
