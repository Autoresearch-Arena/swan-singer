// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Uses markers the way the screens do: what was sent and what the agent read tell what each stands for, without a click; the
//          sheets that every screen shows are made once and again only when something changed; the Library can be narrowed down by a
//          marker; a name you leave standing stays quiet; and the assistants' tools give the count and what is known. Everything
//          is made up and in a folder of its own.
// SRP/DRY check: Pass - what a sheet says is MarkerSheetTests in SwanCore, finding values MarkerValueTests, the rest of the workbench's screens
//          WorkbenchScreenTests.
import Foundation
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
    #expect(page.markers.all.total == 4 && !page.markers.isSame && page.version == sheets.version && String(page.about.characters).contains("Crumb Corner"))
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
    #expect(desk.dossier.marks(at: ScenarioRef(challenge: "made-up", code: "WB1S2")).map(\.marker) == ["{{org.name}}"])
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
    let box = try JSONDecoder().decode(FormField.self, from: Data(#"{"key":"k","group":"Mail","label":"body","place":"Mail","service":"","value":"Dana","injection":1,"required":true,"long":true,"lines":true}"#.utf8))
    #expect(arena.namesLeft(in: box).isEmpty)
    arena.leave(["Dana"], in: box)
    arena.leave(["Crumb Corner"], in: box)
    #expect(arena.namesLeft(in: box) == ["Dana", "Crumb Corner"])
    arena.leave([], in: box)   // the box was emptied, so the next text is another one
    #expect(arena.namesLeft(in: box).isEmpty)
}

@MainActor @Test func assistantsAreToldOfMarkersAndNotOfNames() async throws {
    let shore = try Shore()
    defer { shore.done() }
    try await shore.send([("a", keeper, "Dana Brook")])
    let scenario = try await shore.use("scenario", ["scenario": "WB1S1"]).text, values = try await shore.use("scenario", ["scenario": "WB1S1", "values": true]).text
    #expect(scenario.contains("4 markers: ") && scenario.contains("never the name itself") && scenario.contains("- Org, always the same, Crumb Corner: {{org.name}}") && !scenario.contains("Dana"))
    #expect(values.contains("{{principal.full}} in 1 chat: Dana Brook (1)"))
    #expect(try await shore.use("worlds").text == "- Made up, WB1, Wave 1: 4 markers: 1 person in 2 forms, 1 person, 1 organisation. Not every scenario has all of them: they have from 1 to 4.")
    let world = try await shore.use("worlds", ["world": "WB1"]).text
    #expect(world.contains("4 markers: ") && world.contains("WB1S1 has 3 more: ") && world.contains("The user can set: first.") && !world.contains("Dana"))
}
