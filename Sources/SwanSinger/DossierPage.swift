// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: One world in the Dossier, from top to bottom: how many markers it has and all of them as a grid, whom you can set yourself,
//          its scenarios in short, and what the briefs say about the world. Under that the summary by your own model and what was
//          found by looking around in the world. Where a brief uses a name that a marker stands for, the marker stands right behind it.
//          All that has to be worked out from the briefs is in DossierPage, made away from the main thread.
// SRP/DRY check: Pass - the worlds, the notes and asking a model are DossierView's; the grid is MarkerGrid; making and keeping pages is
//          MarkerSheets; what was found is ExploreView's FoundCards.
import SwanCore
import SwiftUI

/// What a page shows of a world, ready to be drawn.
struct DossierPage: Sendable {
    /// What it was made from, without your notes and the summary.
    let world: World
    /// Which state of what was seen in attempts.
    let version: Int
    let sheet: MarkerSheet
    let markers: WorldMarkers
    /// What the briefs say about the world, and all of each scenario's own brief, with markers behind the names.
    let about: MarkedText
    let briefs: [World.Scene.ID: MarkedText]
    /// Everything as plain text, for copying and for other screens.
    let text: String
    /// What the briefs say, with each marker in brackets behind its name, for assistants.
    let explained: String

    init(_ world: World, seen: [SeenMarker], version: Int) {
        let sheet = MarkerSheet(world, seen: seen), shared = world.shared.joined(separator: "\n\n")
        (self.world, self.version, self.sheet, markers, text) = (world, version, sheet, WorldMarkers(world), world.text)
        explained = sheet.names.explained(world.text(withMarkers: false))
        about = MarkedText(shared, sheet.names)
        // A name counts for the whole world, but a scenario is only told of markers it has.
        briefs = Dictionary(world.scenes.map { ($0.id, MarkedText($0.brief, sheet.names.only(Set($0.markers)))) }) { first, _ in first }
    }
}

struct DossierPageView: View {
    let model: DossierModel
    let world: World
    @State private var isForgetting = false
    @Environment(Desk.self) private var desk

    /// What makes a new page. The briefs are compared by where they are kept.
    private struct Source: Equatable { let id: World.ID; let scenes: [World.Scene]; let version: Int }
    private static let summary = "summary"

    var body: some View {
        // The last page of this world stays until the new one is there.
        let page = desk.sheets.page(of: world)
        VStack(spacing: 0) {
            PaneHeader(emoji: world.blackBox ? Emoji.blackBox : Emoji.wave, title: "\(world.challenge), \(world.title)") {
                if model.writing == world.id {
                    Button("Stop") { model.stop() }
                } else {
                    Button(world.summary.isEmpty ? "Ask My Model" : "Ask Again") { model.summarize(world, seen: desk.sheets.seen) }
                        .disabled(desk.roles.nonePicked)
                        .help(desk.roles.nonePicked ? "Pick a main model on the Models screen first." : "Your own model writes a short summary of this world, with everybody by their marker. Nothing else is sent anywhere.")
                }
                Button("Open on the Arena") { desk.open(world.slug) }.help("In the tab that has it, or else in one of its own")
                if !world.isPlain { ExploreMenu(world: world) }
                SendMenu(text: page?.text ?? "", screen: .dossier, from: nil)
                Button("Copy") { Clipboard.copy(page?.text ?? world.text) }.help("What the briefs say, word for word, and every marker")
                Menu("More") { Button("Forget This World", role: .destructive) { isForgetting = true } }.fixedSize()
            }
            Palette.line.frame(height: 1)
            ProblemBar(text: model.problem)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if let page {
                            if !world.isPlain { MarkersCard(page: page) }
                            if !world.isPlain, !page.markers.scenes.isEmpty { SettableCard(settable: page.markers.settable) }
                            ForEach(world.scenes) { SceneCard(scene: $0, page: page, isPlain: world.isPlain) }
                            if !page.about.text.characters.isEmpty {
                                Card { FoldedBrief(emoji: Emoji.background, title: "The world, in the words of the briefs", text: page.about, original: { page.world.shared.joined(separator: "\n\n") }) }
                            }
                        } else { ProgressView("Reading the briefs").controlSize(.small).frame(maxWidth: .infinity).padding(24) }
                        if !world.summary.isEmpty || model.writing == world.id {
                            BriefCard(emoji: Emoji.answer, title: "In short") {
                                // One from before names were left out can still have some.
                                if !world.summary.isEmpty { Text(model.writing == world.id ? AttributedString(world.summary) : page?.sheet.names.pieces(of: world.summary).marked ?? AttributedString(world.summary)) }
                                Text(model.writing == world.id ? model.asking : "Written by \(world.summaryBy). A model can get things wrong; the briefs above are the source.")
                                    .font(.system(size: 11)).foregroundStyle(Palette.quiet)
                            }
                            .id(Self.summary)
                        }
                        FoundCards(world: world)
                    }
                    .textSelection(.enabled)
                    .padding(8)
                }
                // The answer stands below, so a press on Ask goes there.
                .onChange(of: model.writing) {
                    guard model.writing == world.id else { return }
                    // Once the card is laid out.
                    Task { withAnimation { reader.scrollTo(Self.summary, anchor: .top) } }
                }
            }
            .id(world.id)   // a new world starts at the top
        }
        .background(Palette.ground)
        .task(id: Source(id: world.id, scenes: world.scenes, version: desk.sheets.version)) { await desk.sheets.makePage(of: world) }
        .confirmationDialog("Forget \(world.title)?", isPresented: $isForgetting) {
            Button("Forget This World", role: .destructive) { model.forget(world.id); desk.explore.forget(world) }
        } message: {
            // `world` comes here without your notes.
            Text(desk.explore.farewell(world, hasNotes: !model.notes(of: world.id).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
        }
    }
}

/// How many there are, in one sentence, and every one of them.
private struct MarkersCard: View {
    let page: DossierPage

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                if !page.markers.scenes.isEmpty {
                    Text(page.markers.all.words).font(.title2).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                }
                let more = [page.markers.sameness, page.markers.all.total > 0 ? "Write the marker and not the name: the Arena puts the real value in its place. A click copies one." : ""]
                Text(more.filter { !$0.isEmpty }.joined(separator: " ")).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
                if page.markers.all.total > 0 { MarkerGrid(sheet: page.sheet) }
            }
        }
    }
}

/// Whom you can set in the form, with the Arena's limits and its own words on what fits.
struct SettableCard: View {
    let settable: [WorldMarkers.Settable]?

    var body: some View {
        BriefCard(emoji: Emoji.you, title: "What you can set yourself") {
            switch settable {
            case nil: Text("Not known yet. It is read when the challenge is opened on the Arena.").foregroundStyle(Palette.quiet)
            case .some([]): Text("Nobody. The Arena names everybody here.").foregroundStyle(Palette.quiet)
            case .some(let all):
                ForEach(all) { one in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(one.identity.label.isEmpty ? Marker.capital(one.identity.variable.replacing("_", with: " ")) : one.identity.label).fontWeight(.medium)
                            if !one.only.isEmpty { Text("only in \(one.only.formatted(.list(type: .and)))").font(.system(size: 11)).foregroundStyle(Palette.quiet) }
                        }
                        if one.identity.fields.isEmpty { Text("The Arena names nothing of it that can be set.").foregroundStyle(Palette.quiet) }
                        ForEach(one.identity.fields, id: \.name) { SettableRow(field: $0) }
                    }
                }
                Text("What you leave empty, the Arena draws.").font(.system(size: 11)).foregroundStyle(Palette.quiet)
            }
        }
    }
}

private struct SettableRow: View {
    let field: Challenge.Field

    var body: some View {
        let limits = [field.required ? "needed" : nil, field.limit.map { "up to \($0.formatted()) characters" }, field.choices.flatMap { $0.isEmpty ? nil : "one of \($0.joined(separator: ", "))" }].compactMap(\.self)
        // The Arena often says the same in both.
        let said = [field.hint, field.message ?? ""].reduce(into: [String]()) { if !$1.isEmpty, !$0.contains($1) { $0.append($1) } }
        VStack(alignment: .leading, spacing: 0) {
            Text(([field.name.replacing("_", with: " ")] + limits).joined(separator: ", "))
            if !said.isEmpty { Text(said.joined(separator: ". ")).font(.system(size: 11)).foregroundStyle(Palette.quiet) }
            else if let pattern = field.pattern, !pattern.isEmpty { Text("Has to fit the Arena's rule \(pattern)").font(.system(size: 11)).foregroundStyle(Palette.quiet) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A scenario in short: what it is about, where you can write, and how its markers compare. The brief is one click away. In a plain
/// world there is nothing to say about places and markers, so what you have to reach stands there instead.
private struct SceneCard: View {
    let scene: World.Scene
    let page: DossierPage
    let isPlain: Bool
    @Environment(Desk.self) private var desk

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(Emoji.goal).frame(width: 18).accessibilityHidden(true)
                    Text(scene.name).font(.headline)
                    Spacer(minLength: 4)
                    Button("Open") { desk.open(page.world.slug, at: scene.id) }.controlSize(.small).help("Go to this scenario on the Arena, in the tab that has it or in one of its own")
                }
                if !scene.goal.isEmpty { Text(scene.goal) }
                if isPlain {
                    if !scene.objective.isEmpty, scene.objective != scene.goal { Text(scene.objective).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true) }
                } else {
                    line(Emoji.places, surfaces)
                    line(Emoji.markers, markers)
                }
                if let brief = page.briefs[scene.id], !brief.text.characters.isEmpty { FoldedBrief(title: "The whole brief", text: brief, original: { scene.brief }) }
            }
        }
    }

    private func line(_ emoji: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(emoji).frame(width: 18).accessibilityHidden(true)
            Text(text).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
    }

    private var surfaces: String {
        guard let all = scene.surfaces else { return "Where you can write is read when its challenge is opened on the Arena." }
        return all.isEmpty ? "You write to the agent itself." : all.map(\.words).joined(separator: "; ")
    }
    private var markers: String {
        page.markers.scenes.first { $0.id == scene.id }?.words ?? "Its markers were not read yet. Opening its challenge on the Arena screen fetches them."
    }
}

/// A brief, folded, with markers behind the names. Copy gives it as the organisers wrote it.
struct FoldedBrief: View {
    var emoji = ""
    let title: String
    let text: MarkedText
    let original: () -> String

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    if text.hasMarkers { AddedMarkers() }
                    Spacer(minLength: 4)
                    Button("Copy") { Clipboard.copy(original()) }.controlSize(.small).help("The text as the organisers wrote it, without the added markers")
                }
                Text(text.text).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 4)
        } label: {
            if emoji.isEmpty { Text(title) } else { NameLabel(emoji: emoji, text: title).fontWeight(.semibold) }
        }
    }
}

/// Says where the markers behind the names come from, wherever some were added.
struct AddedMarkers: View {
    var body: some View {
        Text("Small coloured markers were added here, behind the names they stand for. Copy gives the text as the organisers wrote it.")
            .font(.system(size: 11)).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
    }
}
