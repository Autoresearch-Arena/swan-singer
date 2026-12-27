// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: All worlds of a challenge side by side in the Dossier: how many people, organisations, usernames, channels and posts each has
//          markers for, whom you can set yourself, and how many markers that makes. A click on a world opens its page.
// SRP/DRY check: Pass - looks only; counting and the table as text are SwanCore's MarkerComparison.
import SwanCore
import SwiftUI

struct WorldsTable: View {
    let worlds: [World]
    let open: (World.ID) -> Void
    @State private var made: MarkerComparison?

    var body: some View {
        let unread = worlds.filter { !$0.scenes.contains(where: \.isRead) }
        VStack(spacing: 0) {
            PaneHeader(emoji: Emoji.markers, title: "\(worlds.first?.challenge ?? ""), all worlds") {
                if let made, !made.rows.isEmpty { TableMenu(help: "This table, with a line for each world") { made.table($0) } }
            }
            Palette.line.frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let made, !made.rows.isEmpty {
                        Card {
                            ViewThatFits(in: .horizontal) {
                                ComparisonGrid(made: made, open: open)
                                ComparisonList(made: made, open: open)
                            }
                        }
                    } else if made == nil { ProgressView().controlSize(.small).frame(maxWidth: .infinity) }
                    if !unread.isEmpty {
                        Text("The markers of \(unread.map(\.title).formatted(.list(type: .and))) are not known yet. They are read when the challenge is opened on the Arena.")
                            .foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .textSelection(.enabled).padding(8)
            }
        }
        .background(Palette.ground)
        .task(id: worlds.map(\.scenes)) {
            let worlds = worlds
            made = await Task.detached(priority: .userInitiated) { MarkerComparison(worlds) }.value
        }
    }
}

private struct ComparisonGrid: View {
    let made: MarkerComparison
    let open: (World.ID) -> Void

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 8) {
            GridRow {
                Text("World")
                Text("Scenarios")
                ForEach(made.kinds, id: \.self) { Text(Marker.capital($0.many)) }
                Text("You can set")
                Text("Markers")
                Text("Same in all")
            }
            .font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1).fixedSize()
            ForEach(made.rows) { row in
                Divider()
                GridRow {
                    Button(row.name) { open(row.id) }.buttonStyle(.link).lineLimit(1).fixedSize().help("Open this world")
                    Text("\(row.scenarios)").accessibilityLabel("\(row.scenarios) scenarios")
                    ForEach(made.kinds, id: \.self) { kind in
                        let sum = row.count.sum(of: kind)
                        Text(sum.isEmpty ? "–" : sum).fixedSize().accessibilityLabel(sum.isEmpty ? "no \(kind.many)" : row.count.parts.filter { $0.kind == kind }.map { "\(kind.words($0.things)) in \($0.forms) \($0.forms == 1 ? "form" : "forms")" }.joined(separator: ", "))
                    }
                    Text(row.settable).font(.system(size: 11)).frame(width: 170, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    Text("\(row.count.total)").fontWeight(.semibold).accessibilityLabel("\(row.count.total) markers")
                    Text(row.isSame ? "yes" : "no").accessibilityLabel(row.isSame ? "the same in all scenarios" : "not the same in all scenarios")
                }
                .monospacedDigit()
            }
            Text("5 × 7 is five of them in seven forms each, such as {{principal.first}} and {{principal.email}}.").font(.system(size: 11)).foregroundStyle(Palette.quiet)
                .gridCellColumns(made.kinds.count + 5)
        }
    }
}

/// The same where there is no room for a table.
private struct ComparisonList: View {
    let made: MarkerComparison
    let open: (World.ID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(made.rows) { row in
                VStack(alignment: .leading, spacing: 2) {
                    Button(row.name) { open(row.id) }.buttonStyle(.link).help("Open this world")
                    Text(row.count.words).fontWeight(.medium)
                    Text("You can set: \(row.settable). \(row.scenarios == 1 ? "One scenario" : "\(row.scenarios) scenarios\(row.count.total == 0 ? "" : row.isSame ? ", all with the same markers" : ", not all with the same markers")").")
                        .font(.system(size: 11)).foregroundStyle(Palette.quiet)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
