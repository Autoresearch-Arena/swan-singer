// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The markers of every scenario and world somebody looks at, put together away from the main thread and kept until something
//          about them changes: a new reading of the challenge, or more seen in your attempts. The Dossier, the brief, the board
//          beside the writing, the hints under Write, your own model in Chat and the assistants all ask here, so they all say the same.
// SRP/DRY check: Pass - what a sheet holds is SwanCore's MarkerSheet, finding what markers turned into WorkbenchModel's round. Which
//          worlds there are is DossierModel's.
import SwanCore
import SwiftUI

@MainActor @Observable
final class MarkerSheets {
    /// What markers turned into in your attempts, everywhere.
    private(set) var seen: [SeenMarker] = []
    /// Another number whenever that changes.
    private(set) var version = 0
    /// Your attempts are being looked through for the first time since the start, so it is too early to say that nothing was found.
    var isLooking = false
    /// `words` is the brief with everything about its markers, for a model. Nil while the challenge is not open.
    private struct Made { let world: World; let version: Int; let sheet: MarkerSheet; let brief: MarkedBrief; let words: String? }
    /// By challenge and scenario.
    private var made: [String: Made] = [:]
    private var pages: [World.ID: DossierPage] = [:]
    @ObservationIgnored private var making: [String: Task<Void, Never>] = [:]
    @ObservationIgnored weak var desk: Desk?

    func learn(_ seen: [SeenMarker]) {
        guard seen != self.seen else { return }
        (self.seen, version) = (seen, version + 1)
    }

    // MARK: One scenario

    /// What a sheet is made from. Compared by where it is kept, so this costs nothing while you type.
    struct Source: Equatable { let tag: ScenarioTag?; let scenarios: [Challenge.Scenario]?; let version: Int }
    func source(_ tag: ScenarioTag?) -> Source { Source(tag: tag, scenarios: desk?.arena.challenge?.scenarios, version: version) }

    private static func key(_ tag: ScenarioTag) -> String { "\(tag.challenge)/\(tag.id)" }
    /// As it was made last. Nil when nobody asked for it yet, or when the scenario is not known.
    func sheet(_ tag: ScenarioTag?) -> MarkerSheet? { tag.flatMap { made[Self.key($0)]?.sheet } }
    /// Its brief with markers behind the names, likewise.
    func brief(_ tag: ScenarioTag?) -> MarkedBrief? { tag.flatMap { made[Self.key($0)]?.brief } }

    /// The whole brief with what is known about each marker, as a model or an assistant gets it, likewise.
    func words(_ tag: ScenarioTag?) -> String? { tag.flatMap { made[Self.key($0)]?.words } }

    /// Makes it, or gives the one there is when nothing changed. Nil when neither the open challenge nor the Dossier has the scenario.
    /// Several who ask at once wait for the first, and then find it done.
    @discardableResult func make(_ tag: ScenarioTag) async -> MarkerSheet? {
        let key = Self.key(tag), before = making[key]
        let task = Task { await before?.value; await makeNow(tag, key) }
        making[key] = task
        await task.value
        return made[key]?.sheet
    }

    private func makeNow(_ tag: ScenarioTag, _ key: String) async {
        let open = desk?.arena.challenge.flatMap { $0.slug == tag.challenge ? $0 : nil }, kept = desk?.dossier.worlds.filter { $0.slug == tag.challenge } ?? []
        let old = made[key], seen = seen, version = version, scenario = open?.scenarios.first { $0.id == tag.id }, brief = scenario?.brief ?? ""
        let new = await Task.detached(priority: .userInitiated) { () -> Made? in
            // The dossier also has scenarios that the Arena no longer lists.
            for world in (open.map(Dossier.worlds) ?? []) + kept {
                guard let scene = world.scenes.first(where: { $0.id == tag.id }) else { continue }
                let world = world.withoutYours
                if let old, old.version == version, old.world == world, old.words != nil || scenario == nil { return old }
                let sheet = MarkerSheet(world, scene, seen: seen)
                return Made(world: world, version: version, sheet: sheet, brief: MarkedBrief(scene, sheet.names), words: scenario?.briefText(brief, with: sheet))
            }
            return nil
        }.value
        if new?.version != old?.version || new?.world != old?.world || new?.words != old?.words { made[key] = new }
    }

    // MARK: A whole world, for its page

    func page(of world: World) -> DossierPage? { pages[world.id] }

    @discardableResult func makePage(of world: World) async -> DossierPage {
        let old = pages[world.id], seen = seen, version = version
        let new = await Task.detached(priority: .userInitiated) {
            let world = world.withoutYours
            return if let old, old.version == version, old.world == world { old } else { DossierPage(world, seen: seen, version: version) }
        }.value
        if new.version >= pages[world.id]?.version ?? 0 { pages[world.id] = new }
        return new
    }
}

/// What a scenario's brief says, with the marker right behind every name that one stands for.
struct MarkedBrief: Sendable {
    let summary, objective, background: MarkedText
    var hasMarkers: Bool { [summary, objective, background].contains(where: \.hasMarkers) }
    init(_ scene: World.Scene, _ names: MarkerNames) {
        (summary, objective, background) = (MarkedText(scene.summary, names), MarkedText(scene.objective, names), MarkedText(scene.background, names))
    }
}

/// A text with the marker right behind every name that one stands for, and whether any was added: a brief can have markers of its own.
struct MarkedText: Sendable {
    let text: AttributedString
    let hasMarkers: Bool
    init(_ text: String, _ names: MarkerNames) {
        let pieces = names.pieces(of: text)
        (self.text, hasMarkers) = (pieces.marked, pieces.contains { $0.marker != nil })
    }
}

extension World {
    /// Without your notes and the summary, which are no part of what is read from the briefs. So neither typing in the one nor
    /// waiting for the other makes a page anew.
    var withoutYours: World {
        var bare = self
        (bare.notes, bare.summary, bare.summaryBy) = ("", "", "")
        return bare
    }
}
