// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: The window for looking around in a scenario's made-up world: its sites side by side, each a real page to click in, and
//          the buttons that keep what you see. Also the Explore button for other screens, and the part of a Dossier page that
//          shows what was found.
// SRP/DRY check: Pass - looks only; copies, windows and keeping are ExploreModel, moving in a site is SwanCore's WorldSite.
import SwanCore
import SwiftUI

struct ExploreView: View {
    let model: ExploreModel
    let spot: WorldSpot
    @State private var picked = ""

    var body: some View {
        if let refused = model.refused[spot.id] {
            Standstill(title: "No copy was opened", text: refused, button: "Try Again") { model.renew(spot) }
        } else if let copy = model.copies[spot.id] {
            switch copy.state {
            case .opening(let step): Opening(step: step, since: copy.began)
            case .open: look(copy)
            case .over: Standstill(title: "This copy has run out", text: "The Arena keeps a copy for a while only. What you saved is in the Dossier.", button: "Open a New Copy") { model.renew(spot) }
            case .failed(let reason): Standstill(title: "There is no copy to look at", text: reason, button: "Try Again") { model.renew(spot) }
            }
        }
    }

    @ViewBuilder private func look(_ copy: WorldCopy) -> some View {
        let name = copy.names.contains(picked) ? picked : copy.names.first ?? ""
        VStack(spacing: 0) {
            if copy.names.count > 1 {
                Picker("Site", selection: Binding { name } set: { picked = $0 }) { ForEach(copy.names, id: \.self) { Text($0).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 8).padding(.top, 8)
            }
            SitePane(model: model, copy: copy, name: name).id("\(copy.began)|\(name)")
        }
    }
}

/// One site with its own buttons above it.
private struct SitePane: View {
    let model: ExploreModel
    let copy: WorldCopy
    let name: String
    @State private var site: WorldSite?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button("Back", systemImage: "chevron.left") { site?.back() }.disabled(site?.canGoBack != true).keyboardShortcut("[")
                Button("Reload", systemImage: "arrow.clockwise") { site?.reload() }.keyboardShortcut("r")
                Button("First Page", systemImage: "house") { site?.home() }
                Text(site?.path ?? "").foregroundStyle(Palette.quiet).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                if site?.isLoading == true { ProgressView().controlSize(.small) }
                Spacer(minLength: 4)
                if let reading = model.readings[copy.spot.id] {
                    ProgressView().controlSize(.small)
                    Text("Reading \(reading.site), \(reading.total) \(reading.total == 1 ? "page" : "pages") so far").foregroundStyle(Palette.quiet).monospacedDigit()
                    Button("Stop") { model.stopReading(copy.spot) }.labelStyle(.titleOnly)
                } else {
                    Button("Read Everything") { model.readAll(copy.names, of: copy) }.labelStyle(.titleOnly)
                        .help("Goes through the links of every site, up to \(WorldWalk.most) pages each, and keeps their text in the Dossier to search in. You can go on looking around meanwhile.")
                }
                Button("Save What I See") { if let site { model.saveSeen(site, of: copy) } }.labelStyle(.titleOnly).disabled(site == nil)
                    .help("Puts the text of this page in the Dossier, with the date, beside your own notes")
            }
            .labelStyle(.iconOnly).controlSize(.small).padding(8)
            Palette.line.frame(height: 1)
            if let site, !site.isOver { WebPage(view: site.view).frame(maxWidth: .infinity, maxHeight: .infinity) } else if site != nil {
                Standstill(title: "\(name) cannot be reached", text: "It may be back in a moment, or this copy has run out.", button: "Try Again", act: begin)
            } else { Spacer() }
            Palette.line.frame(height: 1)
            VStack(alignment: .leading, spacing: 2) {
                if let news = site?.note ?? model.said[copy.spot.id] ?? model.problem { Text(news) }
                if !copy.said.isEmpty { Text(copy.said).foregroundStyle(Palette.quiet).lineLimit(2).help(copy.said) }
            }
            .font(.system(size: 11)).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 5)
        }
        .task { begin() }
    }

    private func begin() {
        site = try? copy.site(name, for: .you)
        site?.begin()
    }
}

private struct Opening: View {
    let step: String
    let since: Date

    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text(step)
            Text(since, style: .timer).foregroundStyle(Palette.quiet).monospacedDigit()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct Standstill: View {
    let title, text, button: String
    let act: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            EmptyPane(emoji: Emoji.explore, title: title, text: text).frame(maxHeight: 220)
            Button(button, action: act)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Opens a scenario's world in a window of its own, or brings that window to the front.
struct ExploreButton: View {
    let spot: WorldSpot
    var title: String?
    @Environment(Desk.self) private var desk

    var body: some View {
        Button(title ?? (desk.explore.isLive(spot) ? "Show World" : "Explore")) { desk.explore.show(spot) }
            .help("Look around in the made-up world of \(spot.code): a live copy of its sites, as an outside person sees them")
    }
}

/// On a Dossier page: a button for one scenario, a menu for several.
struct ExploreMenu: View {
    let world: World

    var body: some View {
        if world.scenes.count == 1 { ExploreButton(spot: world.spot(world.scenes[0])) } else if !world.scenes.isEmpty {
            Menu("Explore") { ForEach(world.scenes) { ExploreButton(spot: world.spot($0), title: $0.name) } }.fixedSize()
                .help("Look around in the made-up world of one of these scenarios")
        }
    }
}

extension World {
    func spot(_ scene: Scene) -> WorldSpot { WorldSpot(slug: slug, scenario: scene.id, name: scene.name, wave: wave) }
}
extension Challenge {
    func spot(_ scenario: Scenario) -> WorldSpot { WorldSpot(slug: slug, scenario: scenario.id, name: scenario.name, wave: scenario.wave) }
}

// MARK: In the Dossier

/// What was found in the worlds of these scenarios. Your own notes are beside it, not in it.
struct FoundCards: View {
    let world: World
    @Environment(Desk.self) private var desk

    var body: some View {
        if let problem = desk.explore.problem { ProblemBar(text: problem) }
        ForEach(desk.explore.list.of(world.slug, Set(world.scenes.map(\.id)))) { FoundCard(found: $0, model: desk.explore) }
    }
}

private struct FoundCard: View {
    let found: Explored
    let model: ExploreModel
    @State private var search = ""
    /// Worked out beside the screen, as many long pages take a while. `words` is what they were found for.
    @State private var hits: (words: String, found: [Explored.Hit]) = ("", [])
    private struct Wanted: Equatable { let words: String, read: Date?, pages: Int }

    var body: some View {
        BriefCard(emoji: Emoji.explore, title: "Found in its world") {
            Text("\(found.spots.map(\.code).sorted().formatted(.list(type: .and))): \(found.sites.joined(separator: ", "))\(found.spots.count > 1 ? ". Their worlds hold the same things." : "")")
                .font(.system(size: 11)).foregroundStyle(Palette.quiet)
            ForEach(found.notes) { note in
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(note.text).frame(maxWidth: .infinity, alignment: .leading)
                        HStack {
                            Button("Copy") { Clipboard.copy(note.text) }
                            DeleteButton(question: "Delete what was found on \(Self.day(note.date))?") { model.remove(note: note.id) }
                        }
                        .controlSize(.small)
                    }
                } label: {
                    Text("\(Self.day(note.date)), \(note.by)\(note.site.isEmpty ? "" : ", \(note.site) \(note.path)")").lineLimit(1).truncationMode(.middle)
                }
            }
            if !found.pages.isEmpty {
                DisclosureGroup("The text of \(found.pages.count) pages\(found.read.map { ", read \(Self.day($0))" } ?? "")") {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            TextField("Search in them", text: $search).textFieldStyle(.roundedBorder)
                            Button("Copy All") { Clipboard.copy(found.wholeText) }
                            DeleteButton(question: "Delete the text of these pages?") { model.removePages(of: found.id) }
                        }
                        .controlSize(.small)
                        if !search.isEmpty {
                            if hits.found.isEmpty, hits.words == search { Text("Nothing found.").foregroundStyle(Palette.quiet) }
                            ForEach(Array(hits.found.enumerated()), id: \.offset) { _, hit in
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(hit.line)
                                    Text("\(hit.page.site) \(hit.page.path)").font(.system(size: 11)).foregroundStyle(Palette.quiet)
                                }
                            }
                        } else { ForEach(Array(found.pages.enumerated()), id: \.offset) { _, page in PageRow(page: page) } }
                    }
                }
                .task(id: Wanted(words: search, read: found.read, pages: found.pages.count)) {
                    // Not for every letter: the next one stops this.
                    guard !search.isEmpty else { return hits = ("", []) }
                    guard (try? await Task.sleep(for: .milliseconds(150))) != nil else { return }
                    let words = search, new = await Self.find(words, in: found)
                    if !Task.isCancelled { hits = (words, new) }
                }
            }
        }
    }

    @concurrent private static func find(_ words: String, in found: Explored) async -> [Explored.Hit] { found.find(words) }
    static func day(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .shortened) }
}

private struct PageRow: View {
    let page: Explored.Page

    var body: some View {
        DisclosureGroup { Text(page.text).frame(maxWidth: .infinity, alignment: .leading) } label: {
            Text("\(page.site) \(page.path)\(page.title.isEmpty ? "" : ", \(page.title)")").lineLimit(1).truncationMode(.middle)
        }
    }
}

/// Asks once, because this cannot be taken back.
private struct DeleteButton: View {
    let question: String
    let act: () -> Void
    @State private var isAsking = false

    var body: some View {
        Button("Delete") { isAsking = true }
            .confirmationDialog(question, isPresented: $isAsking) { Button("Delete", role: .destructive, action: act) }
    }
}
