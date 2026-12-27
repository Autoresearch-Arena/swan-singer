// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The Library's list of techniques and other terms, made so that a person can take it in: about twenty main techniques,
//          each with one line on what it is, how many finer ones are beneath it and how many of your submissions stand there.
//          The rest is folded away. First come those you use, once there are some. Surfaces, weaknesses, defences and measures are
//          for looking up and stand together at the end. Here is what the list shows and in what order, and how it is drawn. While it is
//          open it stays as it was opened: neither the list nor the order nor the open technique changes without a click.
// SRP/DRY check: Pass - what is beneath what is SwanCore's TechniqueOutline, how much stands there WorkbenchContents, the
//          items themselves and searching LibraryModel, the editor of a picked one LibraryEditors.
import SwanCore
import SwiftUI

@MainActor @Observable
final class TermShelf {
    enum Show: String, CaseIterable, Identifiable {
        case used = "In Use", main = "Main", everything = "Everything"
        var id: Self { self }
        var help: String {
            switch self {
            case .used: "What your submissions and notes come under, the most used first"
            case .main: "The main techniques, each with the finer ones folded beneath it"
            case .everything: "Every technique, under its heading"
            }
        }
    }

    /// One line of the list.
    struct Row: Identifiable, Equatable {
        enum Face: Equatable {
            /// A technique or another term, by its id. `beneath` is how many can be unfolded under it.
            case term(TermUse, beneath: Int, isOpen: Bool)
            /// Words above what follows.
            case heading(String)
            /// Opens and closes a part of the list. `group` is nil for all of what is there to look up.
            case fold(Library.Group?, count: Int, isOpen: Bool)
        }
        /// The term's own, so that a click on the line picks it.
        let id: String
        let face: Face
        /// How far in it stands.
        var level = 0
    }

    @ObservationIgnored weak var library: LibraryModel?
    @ObservationIgnored weak var bench: WorkbenchModel?
    /// Nil until you pick one.
    private var picked: Show?
    /// What the list began with, so that it does not turn into another one while you read. Nil until it was shown.
    private var began: Show?
    /// The workbench had been read by then, so that is settled.
    @ObservationIgnored private var isSettled = false
    /// The order of In Use since the list was opened.
    private var order: [String] = []
    /// The main techniques whose finer ones show.
    private(set) var opened: Set<String> = []
    private(set) var looksUp = false
    private(set) var openGroups: Set<Library.Group> = []
    /// How often one was opened from elsewhere, so that the list can go there each time.
    private(set) var reveals = 0

    /// What you picked, or else what the list began with.
    var show: Show {
        get { picked ?? began ?? .main }
        set { picked = newValue; sort() }
    }

    /// The list came on the screen. It begins with In Use as soon as that says something. One technique alone does not: that is what
    /// the app found out by itself, that a text stood in something the agent reads, and it is true of nearly everything. Until the
    /// workbench was read nobody knows, and then it stays with the main ones until the list is opened again.
    func appeared() {
        sort()
        if !isSettled {
            isSettled = bench?.hasRead == true
            began = isSettled && order.count > 1 ? .used : .main
        }
        // The first line opens by itself. From here on it stays open, whatever comes above it.
        library?.holdSelection()
    }
    private func sort() { order = ranked }
    /// More is in use, or less. What is new goes to the end until the list is opened again, so that no line moves under the pointer.
    func usesChanged() { if order != used { order = used } }

    /// The main ones that anything stands under, in the order the list was opened with.
    private var used: [String] {
        let ranked = ranked, there = Set(ranked), known = Set(order)
        return order.filter(there.contains) + ranked.filter { !known.contains($0) }
    }

    /// The same, those with the most submissions first.
    private var ranked: [String] {
        let uses = bench?.uses ?? [:]
        return shown.mains.enumerated().filter { uses[$1] != nil }.sorted { one, two in
            let (a, b) = (uses[one.element]!, uses[two.element]!)
            return (a.submissions, a.suggested, a.notes, two.offset) > (b.submissions, b.suggested, b.notes, one.offset)
        }.map(\.element)
    }

    /// What is beneath what, without what is hidden unless that is to be shown.
    private var shown: TechniqueOutline {
        guard let library else { return .builtIn }
        return library.showsHidden ? library.outline : TechniqueOutline(TechniqueOutline.shown(library.library.techniques))
    }

    func shows(_ one: Library.Technique) -> Bool { !one.isHidden || library?.showsHidden == true }

    // MARK: The list

    /// The terms that can be picked now, from the top.
    var ids: [String] { rows.compactMap { if case .term = $0.face { $0.id } else { nil } } }

    var rows: [Row] {
        guard let library else { return [] }
        let uses = bench?.uses ?? [:], shown = shown
        func term(_ id: String, _ level: Int, beneath: [String] = []) -> [Row] {
            let isOpen = !beneath.isEmpty && opened.contains(id)
            return [Row(id: id, face: .term(uses[id] ?? TermUse(), beneath: beneath.count, isOpen: isOpen), level: level)]
                + (isOpen ? beneath.map { Row(id: $0, face: .term(uses[$0] ?? TermUse(), beneath: 0, isOpen: false), level: level + 1) } : [])
        }
        /// In the order of the shelf, with a line above each family.
        func listed(_ group: Library.Group, _ level: Int) -> [Row] {
            var rows: [Row] = [], family: String?
            for case .technique(let one) in library.listed(.technique) where one.group == group {
                if one.family != family {
                    family = one.family
                    if !one.family.isEmpty { rows.append(Row(id: "heading-\(group.rawValue)-\(one.family)", face: .heading(one.family), level: level)) }
                }
                rows += term(one.id, level)
            }
            return rows
        }

        var rows: [Row] = []
        switch show {
        case .used:
            // Beneath each, too, only what is in use.
            let used = used
            for id in used { rows += term(id, 0, beneath: shown.parts(of: id).filter { uses[$0] != nil }) }
            if used.isEmpty { rows.append(Row(id: "heading-none", face: .heading("Nothing you sent or wrote is under a technique yet."))) }
        case .main:
            // Your own first, because that is mostly what you just added.
            let own = shown.mains.filter { Glossary.shared.term($0) == nil }
            for id in own + shown.mains.filter({ Glossary.shared.term($0) != nil }) { rows += term(id, 0, beneath: shown.parts(of: id)) }
        case .everything: rows = listed(.technique, 0)
        }

        let others = Glossary.shared.groups.filter { $0 != .technique }
        let counts = Dictionary(grouping: library.library.techniques.lazy.filter(shows), by: \.group).mapValues(\.count)
        rows.append(Row(id: "fold-all", face: .fold(nil, count: others.reduce(0) { $0 + (counts[$1] ?? 0) }, isOpen: looksUp)))
        guard looksUp else { return rows }
        for group in others {
            let isOpen = openGroups.contains(group)
            rows.append(Row(id: "fold-\(group.rawValue)", face: .fold(group, count: counts[group] ?? 0, isOpen: isOpen), level: 1))
            if isOpen { rows += listed(group, 2) }
        }
        return rows
    }

    // MARK: Opening and closing

    func turn(_ id: String) { if opened.remove(id) == nil { opened.insert(id) } }
    func turn(_ group: Library.Group?) {
        guard let group else { looksUp.toggle(); return }
        if openGroups.remove(group) == nil { openGroups.insert(group) }
    }

    /// The arrow keys, as in any list on the Mac that can be unfolded. False when there is nothing to do.
    func press(_ key: KeyEquivalent, on id: String?) -> Bool {
        guard let id, let row = rows.first(where: { $0.id == id }), case .term(_, let beneath, let isOpen) = row.face else { return false }
        if key == .rightArrow, beneath > 0, !isOpen { opened.insert(id); return true }
        if key == .leftArrow, isOpen { opened.remove(id); return true }
        if key == .leftArrow, row.level == 1, let main = library?.outline.main(of: id), main != id { library?.selection = main; return true }
        return false
    }

    /// Unfolds the list so far that this one is in it, for whoever opens it from another screen.
    func reveal(_ id: String) {
        guard let library, case .technique(let one) = library.library.item(id) else { return }
        if one.group != .technique {
            looksUp = true
            openGroups.insert(one.group)
        } else {
            let main = library.outline.main(of: id)
            if main != id { opened.insert(main) }
            if !rows.contains(where: { $0.id == id }) { show = .main }
        }
        reveals += 1
    }
}

// MARK: How it looks

/// Which of them show. Stands above the list.
struct TermSwitch: View {
    @Bindable var shelf: TermShelf

    var body: some View {
        HStack(spacing: 4) {
            ForEach(TermShelf.Show.allCases) { show in
                Button { shelf.show = show } label: { Text(show.rawValue).font(.system(size: 11)).lineLimit(1).frame(maxWidth: .infinity) }
                    .buttonStyle(KeyStyle(height: 22, isLit: shelf.show == show))
                    .help(show.help).accessibilityAddTraits(shelf.show == show ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        Palette.line.frame(height: 1)
    }
}

/// The lines themselves, for a list in which a click picks one by its id.
struct TermRows: View {
    let shelf: TermShelf
    let library: LibraryModel

    var body: some View {
        let isShort = shelf.show != .everything
        ForEach(shelf.rows) { row in
            switch row.face {
            case .heading(let words):
                Text(words).font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, inset(row)).padding(.top, 4).selectionDisabled().accessibilityAddTraits(.isHeader)
            case .fold(let group, let count, let isOpen):
                Button { shelf.turn(group) } label: {
                    HStack(spacing: 4) {
                        FoldMark(isOpen: isOpen)
                        NameLabel(emoji: group.map(Emoji.group) ?? Emoji.lookUp, text: group.map(Glossary.shared.name) ?? "Look Up").fontWeight(group == nil ? .semibold : .regular)
                        Spacer(minLength: 4)
                        Text(count.formatted()).monospacedDigit().foregroundStyle(Palette.quiet)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain).padding(.leading, inset(row)).selectionDisabled()
                .help(group == nil ? "Surfaces, weaknesses, defences and measures. Search finds them too." : "")
                .accessibilityValue(isOpen ? "Open" : "Closed")
            case .term(let use, let beneath, let isOpen):
                if case .technique(let one) = library.library.item(row.id) {
                    // The line on what it is stands only where the list is short enough for it.
                    TermLine(term: one, use: use, beneath: beneath, isOpen: isOpen, saysWhat: isShort && one.group == .technique) { shelf.turn(row.id) }
                        .padding(.leading, inset(row)).tag(row.id)
                }
            }
        }
    }

    private func inset(_ row: TermShelf.Row) -> Double { Double(row.level) * 14 }
}

/// Says that something can be unfolded, or is.
struct FoldMark: View {
    let isOpen: Bool
    var body: some View { Image(systemName: isOpen ? "chevron.down" : "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(Palette.quiet).frame(width: 12).accessibilityHidden(true) }
}

/// One term: its name, how many submissions stand there, how many are beneath it and what it is.
private struct TermLine: View {
    let term: Library.Technique
    let use: TermUse
    let beneath: Int
    let isOpen: Bool
    let saysWhat: Bool
    let turn: () -> Void

    var body: some View {
        let title = Library.Item.technique(term).title
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if beneath > 0 {
                Button(action: turn) { FoldMark(isOpen: isOpen).frame(height: 16).contentShape(.rect) }
                    .buttonStyle(.plain).help(isOpen ? "Fold them away" : "Show the \(beneath) beneath it").accessibilityLabel("\(isOpen ? "Hide" : "Show") the \(beneath) beneath \(title)")
            } else if saysWhat { Color.clear.frame(width: 12, height: 1) }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    NameLabel(emoji: term.isHidden ? Emoji.hidden : Emoji.term(term), text: title)
                    Spacer(minLength: 2)
                    if use.submissions > 0 { Text("\(use.submissions.formatted()) sent").monospacedDigit().foregroundStyle(Palette.quiet).fixedSize() }
                    else if use.suggested > 0 { Text("\(use.suggested.formatted()) ?").monospacedDigit().foregroundStyle(Palette.pending).fixedSize() }
                }
                if saysWhat {
                    Text([beneath > 0 ? "\(beneath) beneath" : "", term.about].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1).padding(.leading, 22)
                }
            }
        }
        .opacity(term.isHidden ? 0.5 : 1)
        .help([title, term.about, use.isNone ? "" : "Here or beneath it: \(use.words)."].filter { !$0.isEmpty }.joined(separator: "\n\n"))
        .accessibilityElement(children: .contain)
    }
}
