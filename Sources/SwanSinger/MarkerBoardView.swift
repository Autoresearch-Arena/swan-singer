// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 26-December-2026, changed 27-December-2026
// PURPOSE: The board of markers: every marker of the scenario you are on, as buttons in one narrow column between the
//          writing and the Arena page, on the Arena and the Chat screen alike. A click puts the marker at the cursor in
//          the box you used last, and a line on top always says which one that is. Beside everybody stands whether the name is
//          drawn for each chat, always the same, set by you or not known yet.
// SRP/DRY check: Pass - looks only; the state and what a click does are MarkerBoardModel, the sorting is SwanCore's
//          MarkerBoard, what is known its MarkerSheet. The keys and the marks on look-alikes are MarkerKeys, which the Dossier uses
//          too; headers and rows are the app's own (Kit, and Flow from DossierView).
import SwanCore
import SwiftUI

/// The column with its edge. Beside the page the edge can be dragged; without the page the writing takes the room.
struct MarkerColumn: View {
    static let least = 240.0
    private static let usual = 280.0
    let screen: Section
    let isBesidePage: Bool
    @AppStorage("markerBoardWidth") private var width = MarkerColumn.usual
    @Environment(Desk.self) private var desk

    /// What the board is made from.
    private struct Source: Equatable { let sheet: MarkerSheets.Source; let tab: UUID }

    var body: some View {
        let tag = desk.markerScenario(on: screen)
        let board = MarkerBoardView(model: desk.markers, name: tag?.name ?? "")
            .task(id: Source(sheet: desk.sheets.source(tag), tab: desk.arena.tab)) { await desk.markers.show(tag) }
        if isBesidePage {
            board.frame(minWidth: Self.least, maxWidth: width)
            PanelEdge(usual: Self.usual, limits: Self.least...520, width: $width)
        } else {
            Palette.line.frame(width: 1)
            board.frame(width: min(width, 320))
        }
    }
}

extension Desk {
    /// Whose markers a screen shows: Chat goes by its chat, also when the page is on another scenario.
    func markerScenario(on screen: Section) -> ScenarioTag? { screen == .chat ? chatScenario : arena.tag }
    func showsMarkers(on screen: Section) -> Bool { markers.isOpen && markerScenario(on: screen) != nil }
}

/// The one button that opens and closes the board.
struct MarkerToggle: View {
    let screen: Section
    @Environment(Desk.self) private var desk

    var body: some View {
        @Bindable var markers = desk.markers
        Toggle(isOn: $markers.isOpen) { Label("Markers", systemImage: "curlybraces") }
            .labelStyle(.titleAndIcon).disabled(desk.markerScenario(on: screen) == nil)
            .help("Show or hide every marker of this scenario, to click into your text")
    }
}

private struct MarkerBoardView: View {
    @Bindable var model: MarkerBoardModel
    let name: String

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(emoji: Emoji.markers, title: name, detail: model.count > 0 ? "\(model.count) markers" : "") {
                TextField("Find", text: $model.search).textFieldStyle(.roundedBorder).frame(width: 110)
            }
            Palette.line.frame(height: 1)
            TargetLine(model: model)
            Palette.line.frame(height: 1)
            MarkerGroups(model: model, name: name)
            NoticeLine(model: model)
        }
        .background(Palette.ground)
        .onHover { if $0 { Task { await model.refresh() } } }
        .task {
            // The page does not say when you go from one of its boxes to the next, so it is looked at now and then.
            while !Task.isCancelled {
                await model.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

/// Where the next click goes. A view of its own, so the keys are not drawn again when it changes.
private struct TargetLine: View {
    let model: MarkerBoardModel
    @Environment(Desk.self) private var desk

    var body: some View {
        // With several tabs it also says which one. The message box of Chat belongs to none.
        let isInTab = switch model.target { case .app: desk.screen == .arena; case .page: true; case .nowhere: false }
        let tab = isInTab && desk.tabs.list.count > 1 ? ", in tab \(desk.arena.title)" : ""
        let (lead, name, tail) = switch model.target {
        case .app(let name): ("Goes into ", name, "")
        case .page(let name): ("Goes into ", name, ", on the page")
        case .nowhere: ("No box used yet, so a click copies", "", "")
        }
        HStack(spacing: 5) {
            Image(systemName: model.target == .nowhere ? "doc.on.doc" : "character.cursor.ibeam").foregroundStyle(Palette.lit)
            HStack(spacing: 0) {
                Text(lead).foregroundStyle(Palette.quiet).layoutPriority(1)
                // The name gives way when it is long, never the word that says it is on the page.
                Text(name).fontWeight(.medium).truncationMode(.middle)
                Text(tail).foregroundStyle(Palette.quiet).layoutPriority(1)
                Text(tab).foregroundStyle(Palette.quiet)
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 11)).lineLimit(1)
        .padding(.horizontal, 8).frame(height: 22)
        .background(Palette.panel)
        .help(lead + name + tail + tab)
        .accessibilityElement(children: .combine)
    }
}

/// At the foot, so that nothing you are about to click moves.
private struct NoticeLine: View {
    let model: MarkerBoardModel

    var body: some View {
        if let notice = model.notice {
            Palette.line.frame(height: 1)
            Text(notice.text).font(.system(size: 11)).foregroundStyle(notice.isProblem ? Palette.problem : Palette.quiet)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8).padding(.vertical, 5).background(Palette.panel)
        }
    }
}

private struct MarkerGroups: View {
    let model: MarkerBoardModel
    let name: String

    var body: some View {
        if let board = model.shown, let sheet = model.sheet, !board.groups.isEmpty {
            let looks = Lookalikes(board.lookalikes)
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(board.groups) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            // Said once in the header when it is true of everybody.
                            let known = sheet.byStanding(group.cards) { $0.forms.map(\.marker) }, common = known.count == 1 ? known[0].known : nil
                            GroupHeader(group: group, common: common, sheet: sheet)
                            switch group.kind {
                            case .usernames, .channels, .posts:
                                NameGrid(known: known, isSaid: common != nil, looks: looks, sheet: sheet, model: model)
                                LookalikeNote(looks: looks, shown: group.cards.map(\.id))
                            default: ForEach(group.cards) { MarkerCard(card: $0, group: group, common: common, sheet: sheet, model: model) }
                            }
                        }
                    }
                }
                .padding(8)
            }
            .id(name)   // another scenario starts at the top
        } else {
            Text(model.count > 0 ? "No marker has that in its name or job."
                : model.isReading ? "Reading the briefs"
                : model.shown == nil ? "The markers of \(name) are not known yet. Open its challenge on the page." : "This scenario has no markers.")
                .font(.callout).foregroundStyle(Palette.quiet).multilineTextAlignment(.center)
                .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private extension MarkerBoard.Group {
    /// The boss, or you: one card, so the group's title is its title too.
    var isOneCard: Bool { cards.count == 1 && (kind == .boss || kind == .you) }
}

private struct GroupHeader: View {
    let group: MarkerBoard.Group
    /// What is known, when it is the same for the whole group.
    let common: MarkerSheet.Standing?
    let sheet: MarkerSheet

    var body: some View {
        let only = group.isOneCard ? group.cards[0] : nil
        let role = only?.role.flatMap { $0 == group.title ? nil : $0 }
        let title = HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(group.title).fontWeight(.semibold).foregroundStyle(.primary).fixedSize()
            if group.cards.count > 1 { Text("\(group.cards.count)").monospacedDigit().fixedSize() }
            if let role { Text(role).help(role) }
        }
        // The job is never cut short to make room for the rest.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 5) { title; Spacer(minLength: 0); known(only) }
            VStack(alignment: .leading, spacing: 1) { title; known(only) }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1)
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func known(_ only: MarkerBoard.Card?) -> some View {
        if let only { StandingButton(title: only.title, markers: only.forms.map(\.marker), sheet: sheet) }
        else if let common { StandingLabel(nature: common.nature, text: common.title).fixedSize() }
    }
}

/// One person or thing with all its forms. Somebody who has only one is a single row.
private struct MarkerCard: View {
    let card: MarkerBoard.Card
    let group: MarkerBoard.Group
    let common: MarkerSheet.Standing?
    let sheet: MarkerSheet
    let model: MarkerBoardModel

    var body: some View {
        if card.forms.count == 1 {
            HStack(spacing: 6) {
                BoardKey(marker: card.forms[0].marker, text: Text(card.title), spoken: card.title, sheet: sheet, model: model)
                about
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                if !group.isOneCard {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(card.title).fontWeight(.medium).lineLimit(1).layoutPriority(1)
                        about
                    }
                }
                Flow(spacing: 3) {
                    ForEach(card.forms) { BoardKey(marker: $0.marker, text: Text($0.label), spoken: "\(card.title), \($0.label)", sheet: sheet, model: model) }
                }
            }
            .font(.system(size: 11))
            .padding(group.isOneCard ? 0 : 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(group.isOneCard ? .clear : Palette.panel, in: .rect(cornerRadius: 6))
        }
    }

    /// The job, and what is known unless the header has said it. A value is always said here: the header has none.
    @ViewBuilder private var about: some View {
        if !group.isOneCard {
            let markers = card.forms.map(\.marker), standing = sheet.standing(of: markers), value = standing.value ?? standing.besides
            // A brief can say no more than the name, for a person as for an organisation.
            if let role = card.role, role != value, role.lowercased() != card.title.lowercased() { Text(role).font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1).help(role) }
            if common == nil || value != nil { StandingButton(title: card.title, markers: markers, sheet: sheet, isOnlyValue: common != nil) }
        }
    }
}

/// Usernames, channels and posts: only names, as close together as they fit, in the Arena's order. Those of which the same is known stand
/// together, so that it is said in words. Names that are easy to mix up are tinted, with the signs that differ in colour, and
/// the help text names the others.
private struct NameGrid: View {
    let known: [(known: MarkerSheet.Standing, all: [MarkerBoard.Card])]
    /// The header has said it for all of them.
    let isSaid: Bool
    let looks: Lookalikes
    let sheet: MarkerSheet
    let model: MarkerBoardModel

    var body: some View {
        ForEach(known, id: \.known) { known, cards in
            if !isSaid { StandingLabel(nature: known.nature, text: "\(known.title): \(cards.count)") }
            Flow(spacing: 3) {
                ForEach(cards) { card in
                    // More than one form is not expected here, but none may be left out.
                    ForEach(card.forms) { form in
                        BoardKey(marker: form.marker, text: card.forms.count == 1 ? looks.name(card.id, card.title) : Text("\(card.title) \(form.label)"), spoken: card.title,
                                 more: looks.reasons(for: card.id), sheet: sheet, model: model)
                    }
                }
            }
        }
    }
}

/// One marker. A click puts it in, exactly as it is written in the help text.
private struct BoardKey: View {
    let marker: String
    let text: Text
    let spoken: String
    /// With which names it is easy to mix up.
    var more = ""
    let sheet: MarkerSheet
    let model: MarkerBoardModel
    @Environment(Desk.self) private var desk

    var body: some View {
        MarkerKey(marker: marker, text: text, spoken: spoken, known: [sheet.known(marker, isLooking: desk.sheets.isLooking), more].filter { !$0.isEmpty }.joined(separator: "\n"), isMarked: !more.isEmpty,
                  hint: "Puts the marker in your text") { model.put(marker) } actions: { Button("Copy \(marker)") { model.copy(marker) } }
    }
}
