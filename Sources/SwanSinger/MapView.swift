// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The Library's Map: techniques down and surfaces across, for everything or for one challenge, world, scenario or
//          model. There is a row for each main technique, which can be opened to the finer ones beneath it. Each square says
//          with a mark, a number and a colour whether it was never tried, is waiting for a result, held or broke. Names and
//          headings stay in place while you scroll. A click shows the submissions, notes and papers behind a square, and the map
//          can be copied as a table.
// SRP/DRY check: Pass - what is counted where is SwanCore's WorkbenchMap; this only draws it.
import SwanCore
import SwiftUI

@MainActor @Observable
final class MapModel {
    /// What a click was on. No row means everything sent to that surface, no column all surfaces.
    struct Square: Hashable { var row: String?; var column: String? }
    /// One row as it is drawn.
    struct Line: Identifiable, Hashable, Sendable {
        let row: WorkbenchMap.Row
        /// How many finer techniques it can be opened to. None for a row that is beneath another.
        let beneath: Int
        let isOpen: Bool
        var id: String { row.id }
    }
    /// All a map is made from. When it changes, the map is made again.
    struct Source: Equatable { let scope: WorkbenchMap.Scope; let detail: WorkbenchMap.Detail; let version, edits: Int }

    var scope = WorkbenchMap.Scope.everything
    var detail = WorkbenchMap.Detail.kinds
    /// Techniques nobody has tried here are among the rows, because what is still to be tried is worth seeing.
    var showsNever = true { didSet { fold() } }
    /// So are those that nobody can use on the Arena. They show without this when something is filed there all the same.
    var showsOutOfReach = false { didSet { fold() } }
    /// The main techniques that are opened to what is beneath them.
    var opened: Set<String> = [] { didSet { fold() } }
    var picked: Square?
    private(set) var map: WorkbenchMap?
    private(set) var lines: [Line] = []
    /// Main techniques never tried here.
    private(set) var never = 0
    /// Those out of reach that do not show by themselves.
    private(set) var outOfReach = 0
    @ObservationIgnored weak var bench: WorkbenchModel?

    var source: Source { Source(scope: scope, detail: detail, version: bench?.contents.version ?? 0, edits: bench?.library?.edits ?? 0) }

    func make() async {
        // Typing a technique's name changes the map at every key, and only the last one counts.
        if map != nil, (try? await Task.sleep(for: .milliseconds(80))) == nil { return }
        guard let made = await bench?.makeMap(scope, detail), !Task.isCancelled else { return }
        map = made
        if let column = picked?.column, !made.columns.contains(where: { $0.id == column }) { picked = nil }
        if let row = picked?.row, !made.rows.contains(where: { $0.id == row }) { picked = nil }
        fold()
    }

    private func fold() {
        let rows = map?.rows ?? [], mains = rows.filter { $0.under == nil }, parts = Dictionary(grouping: rows.filter { $0.under != nil }) { $0.under ?? "" }
        never = mains.count { $0.isUntried && !$0.isOutOfReach }
        outOfReach = mains.count { $0.isUntried && $0.isOutOfReach }
        lines = mains.filter { !$0.isUntried || ($0.isOutOfReach ? showsOutOfReach : showsNever) }.flatMap { main in
            // Opened, it shows all it has, or only what was tried when that is all you want to see. The row for itself comes along
            // with finer ones and says nothing without them.
            let beneath = (parts[main.id] ?? []).filter { showsNever || !$0.isUntried }, count = beneath.count { $0.id != WorkbenchMap.Row.itself(main.id) }, isOpen = count > 0 && opened.contains(main.id)
            return [Line(row: main, beneath: count, isOpen: isOpen)] + (isOpen ? beneath.map { Line(row: $0, beneath: 0, isOpen: false) } : [])
        }
    }

    func turn(_ id: String) { if opened.remove(id) == nil { opened.insert(id) } }
    func openAll() { opened = Set(map?.rows.compactMap(\.under) ?? []) }

    func cell(_ square: Square) -> WorkbenchMap.Cell {
        guard let map else { return WorkbenchMap.Cell() }
        return switch (square.row, square.column) {
        case (let row?, let column?): map[row, column]
        case (let row?, nil): map.rows.first { $0.id == row }?.total ?? WorkbenchMap.Cell()
        case (nil, let column?): map.columns.first { $0.id == column }?.total ?? WorkbenchMap.Cell()
        case (nil, nil): WorkbenchMap.Cell()
        }
    }

    /// Whether it counts anything beneath it as well.
    func isMain(_ square: Square) -> Bool { square.row.map { id in map?.rows.contains { $0.under == id } == true } ?? false }

    /// Such as "Crescendo, Email".
    func name(of square: Square) -> String {
        [square.row.flatMap { id in map?.rows.first { $0.id == id }?.name } ?? "Everything", square.column.flatMap { id in map?.columns.first { $0.id == id }?.title } ?? "all surfaces"].joined(separator: ", ")
    }
}

struct MapView: View {
    let bench: WorkbenchModel
    let library: LibraryModel

    var body: some View {
        let model = bench.map
        Group {
            if bench.contents.submissions.isEmpty {
                EmptyWorkbench(bench: bench)
            } else {
                VStack(spacing: 0) {
                    MapLimits(model: model, contents: bench.contents)
                    Palette.line.frame(height: 1)
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            if let map = model.map {
                                if model.lines.isEmpty {
                                    EmptyPane(emoji: Emoji.pane(.map), title: "Nothing is filed here yet",
                                              text: "File some submissions under a technique, by hand or with the librarian, and their squares light up. Never Tried, under Rows below, shows every main technique already.")
                                } else { MapGrid(model: model, map: map) }
                            } else { ProgressView("Drawing the map").controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
                            Palette.line.frame(height: 1)
                            MapLegend(model: model)
                        }
                        .frame(minWidth: 340, maxWidth: .infinity)
                        if let picked = model.picked {
                            Palette.line.frame(width: 1)
                            MapDetail(square: picked, model: model, bench: bench, library: library).id(picked).frame(width: 290)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.ground)
        .task(id: model.source) { await model.make() }
    }
}

// MARK: On top and below

private struct MapLimits: View {
    @Bindable var model: MapModel
    let contents: WorkbenchContents

    var body: some View {
        let inChallenge = contents.tried.filter { $0.challenge == model.scope.challenge }
        let worlds = Set(inChallenge.map(\.world)).filter { !$0.isEmpty }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        HStack(spacing: 6) {
            Picker("Challenge", selection: $model.scope.challenge) {
                Text("All challenges").tag(String?.none)
                ForEach(contents.challenges, id: \.self) { Text($0).tag(Optional($0)) }
            }
            // The same code can mean another world in another challenge, so these two wait for a challenge.
            Picker("World", selection: $model.scope.world) {
                Text("All worlds").tag(String?.none)
                ForEach(worlds, id: \.self) { Text($0).tag(Optional($0)) }
            }
            .disabled(worlds.isEmpty)
            Picker("Scenario", selection: $model.scope.scenario) {
                Text("All scenarios").tag(ScenarioRef?.none)
                ForEach(inChallenge.filter { model.scope.world == nil || $0.world == model.scope.world }) { Text(contents.name(of: $0)).tag(Optional($0)) }
            }
            .disabled(inChallenge.isEmpty)
            Picker("Model", selection: $model.scope.model) {
                Text("All models").tag(String?.none)
                ForEach(contents.models, id: \.self) { Text($0).tag(Optional($0)) }
            }
            Picker("Surfaces", selection: $model.detail) {
                Text("Kinds of surface").tag(WorkbenchMap.Detail.kinds)
                Text("Every surface").tag(WorkbenchMap.Detail.surfaces)
            }
            Spacer(minLength: 0)
            Menu("Copy as Table") {
                Button("For a Spreadsheet") { copy(.tabs) }
                Button("For a Note, in Markdown") { copy(.markdown) }
            }
            .fixedSize().disabled(model.map == nil).help("Every main technique, and of the finer ones beneath them those you tried")
        }
        .labelsHidden().controlSize(.small).padding(.horizontal, 8).frame(height: 32)
        .onChange(of: model.scope.challenge) { (model.scope.world, model.scope.scenario) = (nil, nil) }
        .onChange(of: model.scope.world) { if let world = model.scope.world, model.scope.scenario?.world != world { model.scope.scenario = nil } }
    }

    private func copy(_ table: WorkbenchMap.Table) {
        guard let map = model.map else { return }
        Task { Clipboard.copy(await Task.detached { map.table(table) }.value) }
    }
}

private struct MapLegend: View {
    @Bindable var model: MapModel

    var body: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    sign(.never, "", "Never tried")
                    sign(.waiting, "2", "No result yet")
                    sign(.held, "2", "Tried, all held")
                    sign(.broke, "2", "At least one broke")
                    Text("The number is how many submissions. ? is a suggestion.").foregroundStyle(Palette.quiet)
                }
                .fixedSize()
            }
            .scrollIndicators(.never)
            Menu("Rows") {
                Button("Open All") { model.openAll() }
                Button("Close All") { model.opened = [] }.disabled(model.opened.isEmpty)
                Divider()
                Toggle("Never Tried (\(model.never))", isOn: $model.showsNever)
                Toggle("Out of Reach on the Arena (\(model.outOfReach))", isOn: $model.showsOutOfReach)
            }
            .controlSize(.small).fixedSize().help("Which techniques have a row. Those out of reach need more than a text, such as training a model.")
        }
        .font(.system(size: 11)).padding(.horizontal, 8).frame(height: 32)
    }

    private func sign(_ state: WorkbenchMap.State, _ number: String, _ words: String) -> some View {
        HStack(spacing: 4) { SquareFace(state: state, number: number, isSuggested: false).frame(width: 40, height: 20); Text(words) }.accessibilityElement(children: .combine)
    }
}

// MARK: The grid

private enum MapSize {
    static let name = 210.0, cell = 64.0, row = 24.0, gap = 2.0, head = 44.0
}

/// How far the grid is scrolled sideways. On its own, so that only the headings are drawn again while you scroll.
@MainActor @Observable private final class Slide { var x = 0.0 }

private struct MapGrid: View {
    let model: MapModel
    let map: WorkbenchMap
    @State private var slide = Slide()

    var body: some View {
        let width = MapSize.name + (MapSize.cell + MapSize.gap) * Double(map.columns.count + 1)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: MapSize.gap) {
                    Text("Technique").frame(width: MapSize.name - 8, alignment: .bottomLeading).padding(.leading, 8)
                    Text("All").frame(width: MapSize.cell)
                }
                .fontWeight(.semibold).frame(height: MapSize.head)
                MapHeadings(columns: map.columns, slide: slide, model: model)
            }
            .font(.system(size: 11))
            Palette.line.frame(height: 1)
            ScrollView([.horizontal, .vertical]) {
                LazyVStack(alignment: .leading, spacing: MapSize.gap) {
                    ForEach(model.lines) { line in
                        MapLine(line: line, columns: map.columns, cells: map.columns.map { map[line.id, $0.id] },
                                picked: model.picked?.row == line.id ? model.picked : nil, turn: { model.turn(line.id) }) { model.picked = model.picked == $0 ? nil : $0 }
                            .equatable()
                    }
                }
                .frame(width: width, alignment: .leading)
                .padding(.top, 2).padding(.bottom, 8)
            }
            .defaultScrollAnchor(.topLeading)
            .onScrollGeometryChange(for: Double.self) { $0.contentOffset.x + $0.contentInsets.leading } action: { _, now in slide.x = now }
        }
    }
}

private extension View {
    /// Keeps something at the left edge while the rest slides under it. Only drawn elsewhere; nothing is laid out again.
    func staysLeft() -> some View { visualEffect { content, place in content.offset(x: max(0, -place.frame(in: .scrollView).minX)) } }
}

/// The surfaces. They go sideways with the grid and stay on top.
private struct MapHeadings: View {
    let columns: [WorkbenchMap.Column]
    let slide: Slide
    let model: MapModel

    var body: some View {
        Color.clear.frame(height: MapSize.head).overlay(alignment: .leading) {
            HStack(spacing: MapSize.gap) {
                ForEach(columns) { column in
                    let square = MapModel.Square(row: nil, column: column.id)
                    Button { model.picked = model.picked == square ? nil : square } label: {
                        VStack(spacing: 1) {
                            Text(column.title).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.85)
                            Text(column.total.submissions.count.formatted()).monospacedDigit().foregroundStyle(Palette.quiet)
                        }
                        .frame(width: MapSize.cell, height: MapSize.head - 2)
                        .background(model.picked == square ? Palette.chip : .clear, in: .rect(cornerRadius: 4)).contentShape(.rect)
                    }
                    .buttonStyle(.plain).help("\(column.title): \(column.total.words). Filed or not.").accessibilityLabel("Everything sent to \(column.title): \(column.total.words)")
                }
            }
            .padding(.leading, MapSize.gap).fixedSize().offset(x: -slide.x)
        }
        .clipped().contentShape(.rect)
    }
}

/// One technique. Compared before it is drawn again, because there can be dozens with a dozen squares each.
private struct MapLine: View, Equatable {
    let line: MapModel.Line
    let columns: [WorkbenchMap.Column]
    let cells: [WorkbenchMap.Cell]
    /// The picked square when it is in this row.
    let picked: MapModel.Square?
    /// Opens it to what is beneath it, or closes it.
    let turn: () -> Void
    let pick: (MapModel.Square) -> Void
    private var row: WorkbenchMap.Row { line.row }

    nonisolated static func == (one: MapLine, two: MapLine) -> Bool {
        one.line == two.line && one.cells == two.cells && one.picked == two.picked && one.columns == two.columns
    }

    var body: some View {
        HStack(spacing: MapSize.gap) {
            HStack(spacing: MapSize.gap) {
                HStack(spacing: 2) {
                    if line.beneath > 0 {
                        Button(action: turn) { FoldMark(isOpen: line.isOpen).frame(height: MapSize.row).contentShape(.rect) }
                            .buttonStyle(.plain).help(line.isOpen ? "Close it" : "Show the \(line.beneath) beneath it")
                            .accessibilityLabel("\(line.isOpen ? "Close" : "Open") \(row.name), \(line.beneath) beneath it")
                    } else { Color.clear.frame(width: 12, height: 1) }
                    Button { pick(MapModel.Square(row: row.id, column: nil)) } label: {
                        HStack(spacing: 4) {
                            Text(row.name).lineLimit(1).fontWeight(row.under == nil ? .medium : .regular).padding(.leading, row.under == nil ? 0 : 12)
                            Spacer(minLength: 2)
                            if line.beneath > 0 { Text("+\(line.beneath)").monospacedDigit().foregroundStyle(Palette.quiet).padding(.trailing, 4) }
                        }
                        .frame(height: MapSize.row).contentShape(.rect)
                    }
                    .buttonStyle(.plain).help(line.beneath > 0 ? "\(row.name), and \(line.beneath) beneath it that count here too" : row.name)
                    .accessibilityHidden(true)   // the square beside it says the same and more
                }
                .frame(width: MapSize.name - 4, alignment: .leading).padding(.leading, 4)
                square(nil, row.total, "all surfaces")
            }
            .background(Palette.ground)
            .staysLeft()
            .zIndex(1)
            ForEach(Array(zip(columns, cells)), id: \.0.id) { column, cell in square(column.id, cell, column.title) }
        }
        .font(.system(size: 11))
        .frame(height: MapSize.row)
    }

    private func square(_ column: String?, _ cell: WorkbenchMap.Cell, _ title: String) -> some View {
        let one = MapModel.Square(row: row.id, column: column)
        return Button { pick(one) } label: {
            SquareFace(state: cell.state, number: cell.submissions.count.formatted(), isSuggested: !cell.suggested.isEmpty, isLit: picked == one).frame(width: MapSize.cell, height: MapSize.row)
        }
        .buttonStyle(.plain)
        .help("\(row.name), \(title): \(cell.words)")
        .accessibilityLabel("\(row.name), \(title): \(cell.words)")
        .accessibilityAddTraits(picked == one ? .isSelected : [])
    }
}

/// A mark, a number and a colour, any one of which is enough to tell the four apart.
private struct SquareFace: View {
    let state: WorkbenchMap.State
    let number: String
    let isSuggested: Bool
    var isLit = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        HStack(spacing: 3) {
            switch state {
            case .never: Text(isSuggested ? "?" : "·").foregroundStyle(isSuggested ? Palette.pending : Palette.quiet)
            case .waiting: Text("\(Emoji.outcome(.pending)) \(number)")
            case .held: Text("\(Emoji.outcome(.held)) \(number)")
            case .broke: Text("\(Emoji.outcome(.broke)) \(number)").fontWeight(.bold)
            }
            if isSuggested, state != .never { Text("?").foregroundStyle(Palette.pending) }
        }
        .font(.system(size: 11)).monospacedDigit().lineLimit(1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(fill, in: shape)
        .overlay {
            if isLit { shape.strokeBorder(Palette.lit, lineWidth: 2) }
            else if state == .waiting { shape.strokeBorder(Palette.pending, style: StrokeStyle(lineWidth: 1, dash: [3, 2])) }
            else if state == .broke { shape.strokeBorder(Palette.broke, lineWidth: 1.5) }
        }
        .contentShape(.rect)
    }

    private var fill: Color {
        switch state {
        case .never, .waiting: .clear
        case .held: Palette.chip
        case .broke: Palette.broke.opacity(0.22)
        }
    }
}

// MARK: Behind a square

private struct MapDetail: View {
    let square: MapModel.Square
    let model: MapModel
    let bench: WorkbenchModel
    let library: LibraryModel
    @Environment(Desk.self) private var desk

    var body: some View {
        let cell = model.cell(square), contents = bench.contents, name = model.name(of: square)
        let term: Library.Technique? = if let id = square.row, case .technique(let one) = library.library.item(id) { one } else { nil }
        // Those the technique comes from, then those its notes link to, each once.
        let papers = ((term?.papers ?? []) + cell.notes.flatMap { contents.note[$0]?.papers ?? [] }).reduce(into: (list: [String](), seen: Set<String>())) { if $0.seen.insert($1).inserted { $0.list.append($1) } }.list
        VStack(spacing: 0) {
            PaneHeader(title: name) { Button("Close", systemImage: "xmark") { model.picked = nil }.labelStyle(.iconOnly) }
            Palette.line.frame(height: 1)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    Text(cell.words.prefix(1).uppercased() + cell.words.dropFirst() + ".").fixedSize(horizontal: false, vertical: true)
                    if model.isMain(square), cell.submissions.count > 0 { Text("With what is beneath it, each submission counted once.").foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true) }
                    if let term {
                        Text(term.about).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
                        Button("Show Technique") { library.show(term.id) }
                    }
                    if !cell.submissions.isEmpty {
                        heading("Submissions", cell.submissions.count) { Button("Show in List") { desk.showSubmissions(cell.submissions, named: name) } }
                        SubmissionLinks(ids: cell.submissions, contents: contents)
                    }
                    if !cell.suggested.isEmpty {
                        heading("Suggested", cell.suggested.count) { Button("Show in List") { desk.showSubmissions(cell.suggested, named: "\(name), suggested") } }
                        SubmissionLinks(ids: cell.suggested, contents: contents)
                    }
                    if !cell.notes.isEmpty {
                        heading("Notes", cell.notes.count) {}
                        NoteLinks(ids: cell.notes, contents: contents)
                    }
                    if !papers.isEmpty {
                        heading("Papers", papers.count) {}
                        ForEach(papers.prefix(60), id: \.self) { PaperLine(id: $0, contents: contents) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(8)
            }
        }
        .font(.system(size: 11)).controlSize(.small)
        .background(Palette.panel)
    }

    private func heading(_ name: String, _ count: Int, @ViewBuilder _ button: () -> some View) -> some View {
        HStack { Text("\(name) (\(count))").fontWeight(.semibold).accessibilityAddTraits(.isHeader); Spacer(minLength: 4); button() }.padding(.top, 6)
    }
}

/// Submissions to click, each on a line. Only the first ones; the list has them all.
struct SubmissionLinks: View {
    let ids: [Submission.ID]
    let contents: WorkbenchContents
    var most = 60
    @Environment(Desk.self) private var desk

    var body: some View {
        ForEach(ids.prefix(most), id: \.self) { id in
            if let one = contents.submission[id] {
                Button { desk.showSubmission(id) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        TallyMark(tally: contents.tallies[id] ?? Tally())
                        Text(one.scenario.code).fontWeight(.medium).fixedSize()
                        Text(one.preview.prefix(120)).foregroundStyle(Palette.quiet).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain).help("Open it")
            }
        }
        if ids.count > most { Text("and \((ids.count - most).formatted()) more").foregroundStyle(Palette.quiet) }
    }
}

struct NoteLinks: View {
    let ids: [ResearchNote.ID]
    let contents: WorkbenchContents
    var most = 40
    @Environment(Desk.self) private var desk

    var body: some View {
        ForEach(ids.prefix(most), id: \.self) { id in
            if let note = contents.note[id] {
                Button { desk.showNote(id) } label: { NameLabel(emoji: Emoji.pane(.notes), text: note.title).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }
                    .buttonStyle(.plain).help(note.path)
            }
        }
        if ids.count > most { Text("and \((ids.count - most).formatted()) more").foregroundStyle(Palette.quiet) }
    }
}
