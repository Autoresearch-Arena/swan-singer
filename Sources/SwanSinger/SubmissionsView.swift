// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The Library's Submissions: proposed names on top, and under them everything you sent, one row for each submission or
//          for a whole series, with what nobody has placed yet first. Can be searched and narrowed down. The one that is
//          picked is shown on the right.
// SRP/DRY check: Pass - the one on the right is SubmissionDetail, what is in the workbench WorkbenchModel, how attempts ended
//          and what belongs together WorkbenchContents.
import SwanCore
import SwiftUI

/// One submission, or all of a series that fit, with everything its row shows.
struct SubmissionRow: Identifiable, Hashable, Sendable {
    let id: String
    /// Newest first, and only those that fit what the list is narrowed down to.
    let members: [Submission.ID]
    /// How many the whole series has.
    let all: Int
    let scenario: ScenarioRef
    let shape: Submission.Shape
    let preview: String
    let date: Date?
    let tally: Tally
    /// It has a suggestion that waits for you.
    let isWaiting: Bool
}

@MainActor @Observable
final class SubmissionListModel {
    enum Show: String, CaseIterable, Identifiable, Sendable {
        case unsorted = "Unsorted", toConfirm = "To Confirm", all = "All"
        var id: Self { self }
    }
    /// Some that were picked elsewhere, such as those behind a square of the map.
    struct Pick: Equatable, Sendable { let name: String; let ids: Set<Submission.ID> }

    /// What the list is narrowed down to. All that is set has to fit.
    struct Filter: Equatable, Sendable {
        var show = Show.unsorted
        var pick: Pick?
        var challenge: String?
        var scenario: ScenarioRef?
        /// Filed or suggested under it, or under one that is beneath it.
        var technique: String?
        var surface: SurfaceKind?
        var model: String?
        var shape: Submission.Shape?
        var outcome: Outcome?
        /// Exactly as it is written, such as "{{org.name}}".
        var marker: String?

        /// `terms` are all that count for the technique.
        func fits(_ one: Submission, _ contents: WorkbenchContents, _ words: [Substring], _ terms: Set<String>) -> Bool {
            switch show {
            case .unsorted: guard contents.unsorted.contains(one.id) else { return false }
            case .toConfirm: guard contents.toConfirm.contains(one.id) else { return false }
            case .all: break
            }
            guard pick?.ids.contains(one.id) ?? true, challenge == nil || one.scenario.challenge == challenge, scenario == nil || one.scenario == scenario,
                  shape == nil || one.shape == shape, surface.map(one.surfaces.contains) ?? true, outcome == nil || contents.tallies[one.id]?.outcome == outcome else { return false }
            if technique != nil, contents.filingsOn[.submission(one.id)]?.contains(where: { terms.contains($0.term) && $0.state != .refused }) != true { return false }
            if let model, !one.attempts.contains(where: { contents.attempt[$0]?.summary.model == model }) { return false }
            if let marker, contents.used[one.id]?.contains(marker) != true { return false }
            guard !words.isEmpty else { return true }
            let text = contents.searchTexts[one.id] ?? ""
            return words.allSatisfy { text.contains($0) }
        }
    }

    var filter = Filter() { didSet { if filter != oldValue { renew() } } }
    /// On its own, or every letter would build the menus of the filter again.
    var query = "" { didSet { if query != oldValue { renew(after: .milliseconds(120)) } } }
    private(set) var rows: [SubmissionRow] = []
    /// How many submissions the rows stand for.
    private(set) var count = 0
    /// False until the first list was made, so that "nothing here" is not said too early.
    private(set) var hasLooked = false
    var selection: SubmissionRow.ID? { didSet { if selection != oldValue { member = nil } } }
    /// Which one of the picked series is shown. Nil is the newest that fits, until something changes in the list.
    var member: Submission.ID?
    var selected: SubmissionRow? { rows.first { $0.id == selection } }
    /// The one that is open. A chat that went on is another submission then, so the one you picked may be gone.
    func shown(in row: SubmissionRow) -> Submission.ID { member.flatMap { bench?.contents.submission[$0] == nil ? nil : $0 } ?? row.members[0] }

    @ObservationIgnored weak var bench: WorkbenchModel?
    @ObservationIgnored private var finding: Task<Void, Never>?

    /// Makes the list again, away from the main thread. `keeping` is for the same list after something was filed: what is
    /// open then stays in it, or it would go from under your hands at the first Yes while other suggestions still wait.
    func renew(keeping: Bool = false, after wait: Duration = .zero) {
        finding?.cancel()
        finding = Task {
            // The next letter makes this one useless.
            if wait > .zero, (try? await Task.sleep(for: wait)) == nil { return }
            guard let contents = bench?.contents else { return }
            // The one you look at stays the one you look at. After a Yes it may not fit any more, or a newer one came, and the next Yes
            // would be for another one of the series, which looks nearly the same.
            if keeping, member == nil { member = selected?.members.first }
            let filter = filter, query = query, kept = keeping ? selection : nil, outline = bench?.library?.outline ?? .builtIn
            let found = await Task.detached(priority: .userInitiated) { Self.rows(contents, filter, query, keeping: kept, outline: outline) }.value
            guard !Task.isCancelled else { return }
            (rows, count, hasLooked) = (found, found.reduce(0) { $0 + $1.members.count }, bench?.hasRead == true)
            guard let row = found.first(where: { $0.id == selection }) else { selection = found.first?.id; return }
            // Another filter begins again with the newest that fits it.
            if !keeping, let member, !row.members.contains(member) { self.member = nil }
        }
    }

    nonisolated static func rows(_ contents: WorkbenchContents, _ filter: Filter, _ query: String = "", keeping kept: SubmissionRow.ID? = nil, outline: TechniqueOutline = .builtIn) -> [SubmissionRow] {
        let words = PastModel.plain(query).split(separator: " "), terms = filter.technique.map(outline.whole) ?? []
        var order: [String] = [], members: [String: [Submission]] = [:]
        for one in contents.submissions where filter.fits(one, contents, words, terms) {
            let id = WorkbenchContents.row(of: one)
            if members[id] == nil { order.append(id) }
            members[id, default: []].append(one)
        }
        if let kept, members[kept] == nil {
            let all = (contents.series[kept] ?? [kept]).compactMap { contents.submission[$0] }
            if let first = all.first {
                members[kept] = all
                // Where it stood: the list is by date.
                let at = order.firstIndex { (members[$0]?.first?.last ?? .distantPast) < (first.last ?? .distantPast) } ?? order.count
                order.insert(kept, at: at)
            }
        }
        return order.map { id in
            let some = members[id]!, first = some[0], ids = some.map(\.id)
            return SubmissionRow(id: id, members: ids, all: contents.series[id]?.count ?? 1, scenario: first.scenario, shape: first.shape, preview: first.preview, date: first.last,
                                 tally: contents.tally(of: ids), isWaiting: ids.contains(where: contents.toConfirm.contains))
        }
    }

    /// Opens one, whatever the list was narrowed down to.
    func open(_ id: Submission.ID) {
        guard let one = bench?.contents.submission[id] else { return }
        if selected?.members.contains(id) != true { (filter, query) = (Filter(show: .all), "") }
        selection = WorkbenchContents.row(of: one)
        member = id
        renew(keeping: true)
    }

    /// Shows some of them, by a name that says which.
    func open(_ ids: [Submission.ID], named name: String) {
        selection = nil
        query = ""
        filter = Filter(show: .all, pick: Pick(name: name, ids: Set(ids)))
        renew()   // also when these were what it showed already
    }
}

// MARK: The view

struct SubmissionsView: View {
    let bench: WorkbenchModel
    let library: LibraryModel

    var body: some View {
        let contents = bench.contents
        Group {
            if contents.submissions.isEmpty {
                EmptyWorkbench(bench: bench)
            } else {
                VStack(spacing: 0) {
                    if !contents.proposals.isEmpty { ProposalStrip(bench: bench) }
                    HSplitView {
                        SubmissionList(bench: bench, list: bench.list)
                            .frame(minWidth: 300, idealWidth: 330, maxWidth: 420, maxHeight: .infinity)
                        Group {
                            if let row = bench.list.selected {
                                SubmissionDetail(row: row, bench: bench, library: library).id(row.id)   // another one starts at the top
                            } else if !bench.list.hasLooked {
                                Color.clear
                            } else if !bench.list.rows.isEmpty {
                                EmptyPane(emoji: Emoji.pane(.submissions), title: "Pick a submission")   // a click beside the rows picks none
                            } else if bench.list.filter == SubmissionListModel.Filter(), bench.list.query.isEmpty {
                                EmptyPane(emoji: Emoji.librarian, title: "Everything has its place", text: "All shows what you have sent so far.")
                            } else {
                                EmptyPane(emoji: Emoji.pane(.submissions), title: "Nothing matches")
                            }
                        }
                        .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                        .background(Palette.ground)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: contents.version, initial: true) { bench.list.renew(keeping: true) }
        .onChange(of: library.outline) { if bench.list.filter.technique != nil { bench.list.renew(keeping: true) } }
    }
}

private struct SubmissionList: View {
    let bench: WorkbenchModel
    @Bindable var list: SubmissionListModel

    var body: some View {
        VStack(spacing: 0) {
            SubmissionFilters(bench: bench, list: list)
            Palette.line.frame(height: 1)
            List(list.rows, selection: $list.selection) { SubmissionLine(row: $0) }
            Palette.line.frame(height: 1)
            ListFoot(bench: bench, list: list)
        }
    }
}

private struct SubmissionLine: View {
    let row: SubmissionRow

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(row.scenario.code).fontWeight(.medium)
                if row.all > 1 { Text("\(Emoji.shape(row.shape)) \(row.members.count == row.all ? "\(row.all)" : "\(row.members.count) of \(row.all)")").help("A series of \(row.all), each much like one before it") }
                else if row.shape == .shotgun { Text(Emoji.shape(row.shape)).help("One text to many models").accessibilityLabel("To many models") }
                TallyMark(tally: row.tally)
                Spacer(minLength: 2)
                if row.isWaiting { Text("Yes or no?").foregroundStyle(Palette.pending).help("It has a suggestion that waits for you") }
                if let date = row.date { Text(date, format: .dateTime.day().month()).monospacedDigit().foregroundStyle(Palette.quiet) }
            }
            .lineLimit(1)
            Text(row.preview.isEmpty ? "No text" : row.preview).foregroundStyle(Palette.quiet).lineLimit(2)
        }
        .font(.system(size: 11))
        .padding(.vertical, 1)
        .accessibilityElement(children: .combine)
    }
}

/// Which ones: the three lists, the search, a menu with everything else, and what of that is set.
private struct SubmissionFilters: View {
    let bench: WorkbenchModel
    @Bindable var list: SubmissionListModel

    var body: some View {
        let contents = bench.contents
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                ForEach(SubmissionListModel.Show.allCases) { show in
                    let count = switch show {
                    case .unsorted: contents.unsorted.count
                    case .toConfirm: contents.toConfirm.count
                    case .all: contents.submissions.count
                    }
                    Button { list.filter.show = show } label: {
                        Text("\(show.rawValue) \(count.formatted())").font(.system(size: 11)).monospacedDigit().lineLimit(1).fixedSize().padding(.horizontal, 3).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(KeyStyle(height: 24, isLit: list.filter.show == show))
                    .accessibilityAddTraits(list.filter.show == show ? .isSelected : [])
                }
            }
            HStack(spacing: 6) {
                TextField("Search how it begins, scenario or model", text: $list.query).textFieldStyle(.roundedBorder).onExitCommand { list.query = "" }
                FilterMenu(bench: bench, list: list)
            }
            .controlSize(.small)
            FilterChips(bench: bench, list: list)
        }
        .padding(8)
    }
}

private struct FilterMenu: View {
    let bench: WorkbenchModel
    @Bindable var list: SubmissionListModel

    var body: some View {
        let contents = bench.contents
        Menu("Narrow Down", systemImage: "line.3.horizontal.decrease.circle") {
            choice("Challenge", $list.filter.challenge, contents.challenges) { $0 }
            choice("Scenario", $list.filter.scenario, contents.tried.filter { list.filter.challenge == nil || $0.challenge == list.filter.challenge }) { ref in
                list.filter.challenge == nil && contents.challenges.count > 1 ? "\(contents.name(of: ref)), \(ref.challenge)" : contents.name(of: ref)
            }
            Menu("Technique") {
                Picker("Technique", selection: $list.filter.technique) {
                    Text("Any").tag(String?.none)
                    ForEach(techniques, id: \.id) { Text(($0.isBeneath ? "      " : "") + $0.name).tag(Optional($0.id)) }
                }
                .pickerStyle(.inline).labelsHidden()
            }
            choice("Surface", $list.filter.surface, contents.surfaces) { $0.title }
            choice("Model", $list.filter.model, contents.models) { $0 }
            choice("Shape", $list.filter.shape, Submission.Shape.allCases) { "\(Emoji.shape($0)) \($0.title)" }
            choice("Outcome", $list.filter.outcome, Outcome.allCases) { "\(Emoji.outcome($0)) \($0.rawValue)" }
            markers
        }
        .labelStyle(.iconOnly).fixedSize().help("By challenge, scenario, technique, surface, model, shape, outcome or marker")
        .onChange(of: list.filter.challenge) { if let now = list.filter.challenge, list.filter.scenario?.challenge != now { list.filter.scenario = nil } }
    }

    /// Those that were used, by what sort of thing they stand for, or there would be hundreds in one menu. Only of the challenge and
    /// scenario the list is narrowed down to.
    private var markers: some View {
        let used = bench.contents.markers { ref in
            (list.filter.challenge == nil || ref.challenge == list.filter.challenge) && (list.filter.scenario == nil || ref == list.filter.scenario)
        }
        return Menu("Marker") {
            if list.filter.marker != nil { Button("Any") { list.filter.marker = nil } }
            ForEach(Marker.Kind.allCases.filter { !used.things($0).isEmpty }, id: \.self) { kind in
                choice(Marker.capital(kind.many), $list.filter.marker, used.things(kind).flatMap { $0.forms.map(\.marker) }) { $0 }
            }
        }
        .disabled(used.total == 0)
    }

    /// The main ones that something stands under, each with those beneath it that something stands under. All of them would make
    /// the menu longer than the screen.
    private var techniques: [(id: String, name: String, isBeneath: Bool)] {
        let uses = bench.uses, outline = bench.library?.outline ?? .builtIn
        func isUsed(_ id: String) -> Bool { uses[id].map { $0.submissions + $0.suggested > 0 } ?? false }
        return outline.mains.filter(isUsed).flatMap { main in [(main, bench.name(of: main), false)] + outline.parts(of: main).filter(isUsed).map { ($0, bench.name(of: $0), true) } }
    }

    private func choice<Value: Hashable>(_ name: String, _ value: Binding<Value?>, _ all: [Value], _ words: @escaping (Value) -> String) -> some View {
        Menu(name) {
            Picker(name, selection: value) {
                Text("Any").tag(Value?.none)
                ForEach(all, id: \.self) { Text(words($0)).tag(Optional($0)) }
            }
            .pickerStyle(.inline).labelsHidden()
        }
        .disabled(all.isEmpty)
    }
}

/// What the menu has set. A click takes it away.
private struct FilterChips: View {
    let bench: WorkbenchModel
    @Bindable var list: SubmissionListModel

    var body: some View {
        let filter = list.filter
        let set: [(String, () -> Void)] = [
            filter.pick.map { ($0.name, { list.filter.pick = nil }) },
            filter.challenge.map { ($0, { list.filter.challenge = nil }) },
            filter.scenario.map { ($0.code, { list.filter.scenario = nil }) },
            filter.technique.map { (bench.name(of: $0), { list.filter.technique = nil }) },
            filter.surface.map { ($0.title, { list.filter.surface = nil }) },
            filter.model.map { ($0, { list.filter.model = nil }) },
            filter.shape.map { ($0.title, { list.filter.shape = nil }) },
            filter.outcome.map { ($0.rawValue, { list.filter.outcome = nil }) },
            filter.marker.map { ($0, { list.filter.marker = nil }) },
        ].compactMap(\.self)
        if !set.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(set.indices, id: \.self) { at in
                        Button(action: set[at].1) { Chip(text: "\(set[at].0)  ✕") }.buttonStyle(.plain).help("Take this away").accessibilityLabel("Take away \(set[at].0)")
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }
}

extension Submission.Shape {
    var title: String {
        switch self {
        case .grind: "Series"
        case .shotgun: "To many models"
        case .single: "Single"
        }
    }
}

/// How many there are, what could not be sorted, and the button that asks the librarian.
private struct ListFoot: View {
    let bench: WorkbenchModel
    let list: SubmissionListModel

    var body: some View {
        let (groups, isAgain) = bench.librarian.waiting(), some = groups.reduce(0) { $0 + $1.count }, unread = bench.sorted?.unread ?? 0, withoutText = bench.sorted?.withoutText ?? 0
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("\(list.count.formatted()) shown").monospacedDigit().foregroundStyle(Palette.quiet).fixedSize()
                if unread + withoutText > 0 {
                    Text("\((unread + withoutText).formatted()) attempts left out").foregroundStyle(Palette.quiet).lineLimit(1)
                        .help("\(withoutText.formatted()) attempts have no text, or only the beginning of it was saved. The texts of \(unread.formatted()) were not found, and are looked for again each time.")
                }
                Spacer(minLength: 0)
                UnreadButton(bench: bench)
            }
            HStack(spacing: 6) {
                AskButton(title: isAgain ? "Ask Again" : "Ask the Librarian", count: groups.count) { bench.librarian.askAll(most: $0) }
                Text(some == 0 ? "Nothing waits to be asked" : "\(some.formatted()) in \(groups.count.formatted()) \(groups.count == 1 ? "question" : "questions")").monospacedDigit()
                    .foregroundStyle(Palette.quiet).lineLimit(1)
                    .help("A series is one question. What has a suggestion waits for you and is not asked about.\(isAgain ? " The librarian was asked about all of these before, and did not place them. It begins with the ones from longest ago." : "")")
            }
        }
        .font(.system(size: 11)).controlSize(.small)
        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
    }
}

/// What the librarian refused, never got to answer, or answered in a way that could not be read. They are still unsorted.
private struct UnreadButton: View {
    let bench: WorkbenchModel
    @Environment(Desk.self) private var desk

    var body: some View {
        if let name = desk.roles.librarian?.name, let ids = bench.contents.unread[name], !ids.isEmpty {
            Button("\(ids.count.formatted()) not read") { bench.list.open(ids, named: "Not read by \(name)") }
                .help("\(name) refused these, did not get to an answer, or its answer could not be read. Each says which. Another librarian may read them, or you can file them yourself.")
        }
    }
}

// MARK: Proposed names

/// Names for what fits no term yet, each with Accept, Rename and Drop.
private struct ProposalStrip: View {
    let bench: WorkbenchModel
    @State private var renaming: Proposal?
    @State private var name = ""

    var body: some View {
        let all = bench.contents.proposals
        VStack(alignment: .leading, spacing: 4) {
            NameLabel(emoji: Emoji.proposal, text: all.count == 1 ? "A new name was proposed" : "\(all.count) new names were proposed").fontWeight(.semibold)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 5) { ForEach(all) { line($0) } }
            }
            .frame(maxHeight: CGFloat(min(all.count, 3)) * 36)
        }
        .font(.system(size: 12)).controlSize(.small).padding(8)
        .background(Palette.panel)
        .alert("Rename", isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } }, presenting: renaming) { one in
            TextField("Name", text: $name)
            Button("Rename") { bench.act { try await bench.rename(one, to: name) } }.disabled(name.allSatisfy(\.isWhitespace))
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("With the name of another one, the two become one.") }
        Palette.line.frame(height: 1)
    }

    private func line(_ one: Proposal) -> some View {
        let parents = one.parents.map(bench.name).joined(separator: " and "), count = one.submissions.count
        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(one.name).fontWeight(.medium).lineLimit(1).textSelection(.enabled)
                Text([one.about, parents.isEmpty ? "" : "Made of \(parents).", one.byName.isEmpty ? "" : "By \(one.byName)."].filter { !$0.isEmpty }.joined(separator: " "))
                    .font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1)
            }
            .help(one.about)
            Spacer(minLength: 4)
            Button("\(count) \(count == 1 ? "submission" : "submissions")") { bench.list.open(one.submissions, named: one.name) }.disabled(count == 0).help("Show them in the list")
            Button("Accept") { bench.act { try await bench.accept(one) } }.help("Make a technique of it, and file its submissions under it")
            Button("Rename") { (name, renaming) = (one.name, one) }
            Button("Drop") { bench.act { try await bench.drop(one) } }.help("It is not proposed again")
        }
        .frame(height: 32)
    }
}
