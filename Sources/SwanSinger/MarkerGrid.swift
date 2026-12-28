// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Every marker of a scenario or a world at once: people and organisations as a table with a row for each and a column for each
//          form it comes in, and usernames, channels and posts as names side by side, since there can be dozens and each has only one
//          form. Beside each stands what is known about its value. A click copies a marker, a right-click sends it on. Used on the
//          Dossier's pages and in the Arena's brief, from a narrow panel to a whole screen.
// SRP/DRY check: Pass - looks only. What is shown is SwanCore's MarkerSheet, the keys are MarkerKeys, copying is Clipboard.
import SwanCore
import SwiftUI

struct MarkerGrid: View {
    let sheet: MarkerSheet
    @State private var query = ""

    var body: some View {
        let things = sheet.searching(for: query), looks = Lookalikes(sheet.board.lookalikes)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TextField("Find a name, a job or a value", text: $query).textFieldStyle(.roundedBorder).frame(minWidth: 90, maxWidth: 260).onExitCommand { query = "" }
                Spacer(minLength: 0)
                TableMenu(help: "The whole grid, with a line for each person and thing") { sheet.count.table($0) }
            }
            .controlSize(.small)
            // On a line of its own: the narrowest panel has room for the box and the menu and no more.
            if !things.isEmpty, things.count < sheet.count.things.count {
                Text("\(things.reduce(0) { $0 + $1.forms.count }) of \(sheet.count.total) markers").font(.system(size: 11)).monospacedDigit().foregroundStyle(Palette.quiet)
            }
            if things.isEmpty { Text("No marker has that in its name, its job or a value.").foregroundStyle(Palette.quiet) }
            ForEach(Marker.Kind.allCases, id: \.self) { kind in
                let some = things.filter { $0.kind == kind }
                if !some.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        // Searching must not turn a table into names, so it goes by all of the kind.
                        let isTight = MarkerSheet.isTight(sheet.count.things(kind))
                        KindTitle(kind: kind, things: some, isTight: isTight)
                        if isTight {
                            NamesAndStanding(things: some, sheet: sheet, looks: looks)
                            LookalikeNote(looks: looks, shown: some.map(\.id))
                        } else { ThingTable(things: some, sheet: sheet) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Copies something as a table, for a spreadsheet or a note.
struct TableMenu: View {
    let help: String
    let table: (WorkbenchMap.Table) -> String

    var body: some View {
        Menu("Copy as Table") {
            Button("For a Spreadsheet") { Clipboard.copy(table(.tabs)) }
            Button("For a Note, in Markdown") { Clipboard.copy(table(.markdown)) }
        }
        .fixedSize().help(help)
    }
}

/// Such as "People, 5 in 7 forms, 35 markers".
private struct KindTitle: View {
    let kind: Marker.Kind
    let things: [MarkerCount.Thing]
    let isTight: Bool

    var body: some View {
        let markers = things.reduce(0) { $0 + $1.forms.count }, forms = Set(things.map(\.forms.count))
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(Marker.capital(kind.many)).fontWeight(.semibold)
            Text(isTight || forms == [1] ? "\(markers)" : forms.count == 1 ? "\(things.count) in \(forms.first ?? 0) forms, \(markers) markers" : "\(things.count), \(markers) markers")
                .foregroundStyle(Palette.quiet).monospacedDigit()
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

// MARK: People and organisations

/// A table where there is room for one. The whole markers stand in the squares when they fit; else only their endings do, under the
/// name of their column and beside the marker they belong to. In a narrow panel everybody is a row of whole markers.
private struct ThingTable: View {
    let things: [MarkerCount.Thing]
    let sheet: MarkerSheet

    var body: some View {
        let used = Set(things.flatMap { $0.forms.map(\.name) }), forms = sheet.count.forms.filter(used.contains)
        ViewThatFits(in: .horizontal) {
            table(forms, isWhole: true)
            if forms.count > 1 {
                VStack(alignment: .leading, spacing: 5) {
                    table(forms, isWhole: false)
                    if let thing = things.first(where: { $0.forms.count > 1 }), let form = thing.forms.last {
                        Text("A click copies the whole marker: .\(form.name) beside \(thing.title) is \(form.marker)").font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1).truncationMode(.middle)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 9) {
                ForEach(things) { thing in
                    VStack(alignment: .leading, spacing: 3) {
                        ThingHead(thing: thing, sheet: sheet)
                        Flow(spacing: 3) { ForEach(thing.forms) { FormKey(thing: thing, form: $0, sheet: sheet, isWhole: true) } }
                    }
                }
            }
        }
    }

    private func table(_ forms: [String], isWhole: Bool) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 4, verticalSpacing: 7) {
            GridRow {
                Text("Stands for")
                ForEach(forms, id: \.self) { Text($0.replacing("_", with: " ")).lineLimit(1).fixedSize() }
            }
            .font(.system(size: 11)).foregroundStyle(Palette.quiet).accessibilityHidden(true)   // each key says its form itself
            ForEach(things) { thing in
                GridRow {
                    ThingHead(thing: thing, sheet: sheet).frame(width: 170, alignment: .leading).padding(.trailing, 6)
                    ForEach(forms, id: \.self) { name in
                        if let form = thing.forms.first(where: { $0.name == name }) { FormKey(thing: thing, form: form, sheet: sheet, isWhole: isWhole).fixedSize() }
                        else { Text("–").font(.system(size: 11)).foregroundStyle(Palette.quiet).padding(.horizontal, 6).accessibilityHidden(true) }
                    }
                }
            }
        }
    }
}

/// Who or what it is, and what is known about its value.
private struct ThingHead: View {
    let thing: MarkerCount.Thing
    let sheet: MarkerSheet

    var body: some View {
        let role = sheet.role(of: thing)
        VStack(alignment: .leading, spacing: 1) {
            // On the next line when there is no room beside it, so that a job is never cut off by a long name.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 5) { title; if !role.isEmpty { Text(role).font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1) } }
                VStack(alignment: .leading, spacing: 0) { title; if !role.isEmpty { Text(role).font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(2).help(role) } }
            }
            StandingButton(title: thing.title, markers: thing.forms.map(\.marker), sheet: sheet)
        }
    }
    private var title: some View { Text(thing.title).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.middle) }
}

/// One square of the table.
private struct FormKey: View {
    let thing: MarkerCount.Thing
    let form: MarkerCount.Form
    let sheet: MarkerSheet
    /// Otherwise only ".first" of {{principal.first}}.
    let isWhole: Bool
    @Environment(Desk.self) private var desk

    var body: some View {
        let isItself = form.name == MarkerCount.itself
        CopyMarker(marker: form.marker, text: Text(isWhole || isItself ? form.marker : ".\(form.name)"), spoken: "\(thing.title), \(isItself ? "by itself" : form.name)",
                   known: sheet.known(form.marker, isLooking: desk.sheets.isLooking))
    }
}

// MARK: Usernames, channels and posts

/// Names side by side, those of which the same is known together, so that it is said in words and only once.
private struct NamesAndStanding: View {
    let things: [MarkerCount.Thing]
    let sheet: MarkerSheet
    let looks: Lookalikes
    @Environment(Desk.self) private var desk

    var body: some View {
        let isLooking = desk.sheets.isLooking
        ForEach(sheet.byStanding(things) { $0.forms.map(\.marker) }, id: \.known) { known, some in
            VStack(alignment: .leading, spacing: 3) {
                StandingLabel(nature: known.nature, text: "\(known.title): \(some.count)")
                Flow(spacing: 3) {
                    ForEach(some) { thing in
                        ForEach(thing.forms) { form in
                            let reasons = looks.reasons(for: thing.id)
                            CopyMarker(marker: form.marker, text: looks.name(thing.id, thing.title, in: form.marker), spoken: thing.title,
                                       known: [sheet.known(form.marker, isLooking: isLooking), reasons].filter { !$0.isEmpty }.joined(separator: "\n"), isMarked: !reasons.isEmpty)
                        }
                    }
                }
            }
        }
    }
}

/// A marker that is copied with a click, and can be sent to any screen that takes text.
struct CopyMarker: View {
    let marker: String
    let text: Text
    let spoken: String
    var known = ""
    var isMarked = false
    @Environment(Desk.self) private var desk

    var body: some View {
        MarkerKey(marker: marker, text: text, spoken: spoken, known: known, isMarked: isMarked) { Clipboard.copy(marker) } actions: {
            Button("Copy \(marker)") { Clipboard.copy(marker) }
            ForEach(Desk.takers) { target in
                Button("Send to \(target.emoji) \(target.rawValue)") { desk.send(marker, to: target) }
            }
        }
    }
}
