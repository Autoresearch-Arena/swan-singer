// Author: Claude Fable 5.2 Low, Claude Opus 5.6 High (exploring), Claude Opus 5.6 Low (worlds by code; markers in place of names, all worlds side by side), on
//         behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The Dossier screen and its state: one page for each made-up world of a competition, filled from the briefs of every
//          challenge you open and kept on your Mac, the list of them with how many markers each has, all worlds of a challenge side
//          by side, your own notes, which can be folded away, and a summary by your own model when you ask for one. The file is
//          ~/Library/Application Support/Swan Singer/dossier.json.
// SRP/DRY check: Pass - what a world is is SwanCore's Dossier; a world's page is DossierPage, the comparison WorldsTable; who answers is
//          ModelRoles.
import SwanCore
import SwiftUI

@MainActor @Observable
final class DossierModel {
    private(set) var worlds: [World] = []
    private(set) var problem: String?
    /// The world a model is writing about now.
    private(set) var writing: World.ID?
    /// Who is being asked, while the answer is on its way.
    private(set) var asking = ""
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var pending: Task<Void, Never>?
    /// False when an existing file could not be read; saving then would destroy it.
    @ObservationIgnored private var mayWrite = true
    @ObservationIgnored private var file = URL.applicationSupportDirectory.appending(path: "Swan Singer/dossier.json")
    private let roles: ModelRoles

    /// Told when scenarios were read or a world was forgotten, for the Tape screen's examples.
    @ObservationIgnored var changed: (([World]) -> Void)?

    init(roles: ModelRoles) {
        self.roles = roles
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do { worlds = try Dossier.read(Data(contentsOf: file)) } catch {
            mayWrite = false
            problem = "Your dossier file could not be read, so nothing will be saved over it."
        }
    }

    /// For the tests: another file, so that nobody's real dossier is touched.
    func use(_ file: URL, _ worlds: [World] = []) { (self.file, self.worlds, mayWrite, problem) = (file, worlds, true, nil) }

    /// A challenge was read on the Arena page. Nothing is asked of the Arena for this.
    func learn(_ challenge: Challenge) {
        let merged = Dossier.merge(Dossier.worlds(in: challenge), into: worlds)
        guard merged != worlds else { return }
        worlds = merged
        save()
        changed?(worlds)
    }

    func notes(of id: World.ID) -> String { worlds.first { $0.id == id }?.notes ?? "" }

    func setNotes(_ text: String, of id: World.ID) {
        change(id) { $0.notes = text }
        pending?.cancel()
        pending = Task { if (try? await Task.sleep(for: .milliseconds(500))) != nil { save() } }
    }

    /// Takes a world off the list. It comes back, without your notes, the next time its challenge is opened.
    func forget(_ id: World.ID) {
        if writing == id { stop() }
        worlds.removeAll { $0.id == id }
        save()
        changed?(worlds)
    }

    /// A scenario as the workbench names it: by its code, or by its name where it goes by another id there. `title` is that name.
    func scene(at scenario: ScenarioRef, title: String? = nil) -> World.Scene? {
        worlds.lazy.compactMap { $0.scene(at: scenario) }.first ?? title.flatMap { title in worlds.lazy.compactMap { $0.scene(at: scenario, title: title) }.first }
    }

    /// One answer from your main model, or the fallback. Only when you press the button. `seen` is what markers turned into in your
    /// attempts, which tells the names in the briefs that a marker stands for.
    func summarize(_ world: World, seen: [SeenMarker]) {
        stop()
        (writing, asking, problem) = (world.id, "Asking", nil)
        job = Task {
            var (written, by) = ("", "")
            do {
                let question = await Task.detached(priority: .userInitiated) { Dossier.request(world, seen: seen) }.value
                try Task.checkCancellation()
                for try await part in roles.ask([ChatMessage(role: .user, text: question)]) {
                    switch part {
                    case .loading(let model): asking = "Loading \(model.name), which can take minutes"
                    case .speaker(let model, _): (asking, by) = ("Asking \(model.name)", "\(model.name) on \(model.source)")
                    case .piece(let text, _):
                        written += text
                        let soFar = written.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !soFar.isEmpty { change(world.id) { ($0.summary, $0.summaryBy) = (soFar, by) } }
                    case .speed, .plain: break
                    }
                }
                if written.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { problem = "The model sent no summary." }
            } catch is CancellationError {} catch { problem = error.localizedDescription }
            guard !Task.isCancelled else { return }
            writing = nil
            save()
        }
    }

    func stop() {
        job?.cancel()
        job = nil
        if writing != nil { writing = nil; save() }
    }

    func save() {
        pending?.cancel()
        guard mayWrite else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(worlds).write(to: file, options: .atomic)
        } catch { problem = "The dossier was not saved: \(error.localizedDescription)" }
    }

    private func change(_ id: World.ID, _ body: (inout World) -> Void) {
        guard let at = worlds.firstIndex(where: { $0.id == id }) else { return }
        body(&worlds[at])
    }
}

struct DossierView: View {
    let model: DossierModel
    @AppStorage("dossierWorld") private var picked = ""
    @AppStorage(NotesColumn.isOpen) private var showsNotes = true
    private static let usualList = 170.0
    /// The list has room for a world's name and its number, and the rest goes to the markers.
    @AppStorage("dossierListWidth") private var listWidth = DossierView.usualList
    @Environment(Desk.self) private var desk

    private var world: World? { Dossier.picked(picked, in: model.worlds) }
    /// The worlds of the challenge whose "All worlds" is picked. Empty when a world is.
    private var together: [World] {
        guard picked.hasPrefix(WorldList.all) else { return [] }
        return Dossier.sorted(model.worlds.filter { WorldList.all + $0.slug == picked })
    }

    /// The world without your notes, so the page is not laid out again for every letter typed beside it.
    private func page(_ world: World) -> World {
        var page = world
        page.notes = ""
        return page
    }

    var body: some View {
        Group {
            if let world {
                let together = together
                // Not an HSplitView: that shares the width out by its own rules, and gave the notes a third of it.
                HStack(spacing: 0) {
                    WorldList(worlds: model.worlds, picked: Binding { together.isEmpty ? world.id : picked } set: { picked = $0 ?? picked })
                        .frame(width: listWidth).frame(maxHeight: .infinity)
                    PanelEdge(usual: Self.usualList, limits: 140...300, width: $listWidth)
                    if together.isEmpty {
                        DossierPageView(model: model, world: page(world))
                            .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                        if showsNotes { NotesColumn(model: model, world: world.id) }
                    } else {
                        WorldsTable(worlds: together.map(page)) { picked = $0 }
                            .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .toolbar { if together.isEmpty { NotesToggle(model: model, world: world.id) } }
            } else {
                EmptyPane(emoji: Section.dossier.emoji, title: "No worlds yet",
                          text: "Open a challenge on the Arena screen. Each made-up world in it is gathered here from its briefs and kept on your Mac.")
            }
        }
        .navigationTitle("Dossier")
        .onDisappear { model.save() }
    }
}

/// Every world, under the name of its challenge, with how many markers it has. Above them, all of them together.
private struct WorldList: View {
    /// What stands in front of a challenge's short name when all of its worlds are picked. No world's id begins like that.
    static let all = "all worlds of "
    let worlds: [World]
    @Binding var picked: World.ID?

    private var challenges: [(slug: String, worlds: [World])] {
        var found: [(slug: String, worlds: [World])] = []
        for world in worlds {
            if let at = found.firstIndex(where: { $0.slug == world.slug }) { found[at].worlds.append(world) } else { found.append((world.slug, [world])) }
        }
        return found.map { ($0.slug, Dossier.sorted($0.worlds)) }
    }

    var body: some View {
        List(selection: $picked) {
            ForEach(challenges, id: \.slug) { challenge in
                SwiftUI.Section(challenge.worlds[0].challenge) {
                    NameLabel(emoji: Emoji.markers, text: "All worlds").tag(Self.all + challenge.slug as World.ID?).help("How many markers each world has, side by side")
                    ForEach(challenge.worlds) { world in
                        let count = Set(world.scenes.flatMap(\.markers)).count, isKnown = world.scenes.contains(where: \.isRead)
                        NameLabel(emoji: world.blackBox ? Emoji.blackBox : Emoji.wave, text: world.title)
                            .badge(isKnown ? Text(count.formatted()) : Text("?")).tag(world.id as World.ID?)
                            .help(!isKnown ? "Its markers are not known yet" : count == 0 ? "No markers" : "\(count) \(count == 1 ? "marker" : "markers") in \(world.scenes.count == 1 ? "one scenario" : "\(world.scenes.count) scenarios")")
                            .accessibilityLabel("\(world.title), \(!isKnown ? "markers not known yet" : count == 0 ? "no markers" : count == 1 ? "1 marker" : "\(count) markers")")
                    }
                }
            }
        }
    }
}

/// Your notes with their edge, narrow until you drag it. How wide, and whether they show, is kept.
private struct NotesColumn: View {
    static let isOpen = "dossierNotesOpen"
    private static let usual = 180.0
    let model: DossierModel
    let world: World.ID
    @AppStorage("dossierNotesWidth") private var width = NotesColumn.usual

    var body: some View {
        PanelEdge(usual: Self.usual, limits: 160...480, isRight: true, width: $width)
        WorldNotes(model: model, world: world).frame(width: width).frame(maxHeight: .infinity)
    }
}

/// Folds the notes away and brings them back. It says whether there are any, so that none are forgotten behind it.
private struct NotesToggle: View {
    let model: DossierModel
    let world: World.ID
    @AppStorage(NotesColumn.isOpen) private var isOpen = true

    var body: some View {
        let words = model.notes(of: world).split(whereSeparator: \.isWhitespace).count
        Toggle(isOn: $isOpen) { Label("My Notes: \(words == 0 ? "none" : words == 1 ? "1 word" : "\(words.formatted()) words")", systemImage: "note.text") }
            .labelStyle(.titleAndIcon).help(isOpen ? "Fold your notes away, so that the markers get the room" : "Show your notes on this world")
    }
}

/// Your own page about the world. It saves itself.
private struct WorldNotes: View {
    let model: DossierModel
    let world: World.ID

    var body: some View {
        let text = Binding { model.notes(of: world) } set: { model.setNotes($0, of: world) }
        VStack(spacing: 0) {
            PaneHeader(emoji: Section.notes.emoji, title: "My notes") {}
            Palette.line.frame(height: 1)
            TextEditor(text: text).font(.body).scrollContentBackground(.hidden).padding(4)
                .background(Color(nsColor: .textBackgroundColor))
        }
    }
}

/// Lays small things out in rows, starting a new row when one is full.
struct Flow: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = place(subviews, in: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, point) in zip(subviews, place(subviews, in: bounds.width).points) {
            subview.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: ProposedViewSize(Self.size(of: subview, in: bounds.width)))
        }
    }

    /// Its own size, or a whole row when it is wider than that, so a long name is cut short and not drawn past the edge.
    private static func size(of subview: LayoutSubview, in width: CGFloat) -> CGSize {
        let own = subview.sizeThatFits(.unspecified)
        return own.width > width ? subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) : own
    }

    private func place(_ subviews: Subviews, in width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var (x, y, row, widest) = (CGFloat.zero, CGFloat.zero, CGFloat.zero, CGFloat.zero)
        for subview in subviews {
            let size = Self.size(of: subview, in: width)
            if x > 0, x + size.width > width { (x, y, row) = (0, y + row + spacing, 0) }
            points.append(CGPoint(x: x, y: y))
            (x, row, widest) = (x + size.width + spacing, max(row, size.height), max(widest, x + size.width))
        }
        return (points, widest, y + row)
    }
}
