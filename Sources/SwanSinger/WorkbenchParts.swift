// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The pieces the workbench's views share: the bars on top with what is under way and the way back of the last change,
//          the button that asks the librarian, the list of terms something stands under with your Yes and No, the box to pick
//          a term from, and small marks for how attempts ended.
// SRP/DRY check: Pass - layout only; state is WorkbenchModel and LibrarianRun, the menu of librarians is ModelCard's.
import SwanCore
import SwiftUI

// MARK: The bars on top

/// Shown over all four views of the Library, so a change is in sight whoever made it.
struct WorkbenchBars: View {
    let bench: WorkbenchModel
    let library: LibraryModel

    var body: some View {
        VStack(spacing: 0) {
            if let problem = [bench.fileProblem, bench.savedProblem, bench.markersProblem, bench.actionProblem].compactMap(\.self).nonEmpty {
                HStack {
                    ProblemBar(text: problem.joined(separator: "\n"))
                    if bench.actionProblem != nil { Button("Close", systemImage: "xmark") { bench.forgetProblem() }.labelStyle(.iconOnly) }
                }
                .controlSize(.small).padding(.trailing, 8)
            }
            WorkBar(bench: bench)
            LibrarianBar(run: bench.librarian)
            if let step = bench.step {
                HStack(spacing: 6) {
                    Text(step.said).lineLimit(1).help(step.said)
                    Button("Take Back") { bench.takeBack() }
                    if let term = step.term, library.library.item(term) != nil { Button("Show Technique") { library.show(term) } }
                    Spacer(minLength: 0)
                    Button("Close", systemImage: "xmark") { bench.forgetStep() }.labelStyle(.iconOnly)
                }
                .controlSize(.small).padding(.horizontal, 8).padding(.vertical, 5)
                Palette.line.frame(height: 1)
            }
        }
    }
}

private extension Array {
    /// Nil in place of an empty list.
    var nonEmpty: Self? { isEmpty ? nil : self }
}

/// Sorting and reading that is under way. Nothing when there was nothing new, which is most of the time.
private struct WorkBar: View {
    let bench: WorkbenchModel

    var body: some View {
        if let (name, done, all) = words, all > 0 {
            HStack(spacing: 8) {
                Text(name).fixedSize()
                ProgressView(value: Double(min(done, all)), total: Double(all)).frame(maxWidth: 200).labelsHidden()
                Text("\(done.formatted()) of \(all.formatted())").monospacedDigit().foregroundStyle(Palette.quiet)
                Spacer(minLength: 0)
            }
            .controlSize(.small).padding(.horizontal, 8).padding(.vertical, 5)
            .accessibilityElement(children: .combine)
            Palette.line.frame(height: 1)
        }
    }

    private var words: (String, Int, Int)? {
        switch bench.work {
        case .sorting(let done, let all): ("Sorting attempts", done, all)
        case .markers(let done, let all): ("Looking for markers in what you sent", done, all)
        case .reading(let done, let all): ("Reading your notes", done, all)
        case nil: nil
        }
    }
}

/// How far the librarian is, and how it went.
private struct LibrarianBar: View {
    let run: LibrarianRun

    var body: some View {
        if let count = run.count {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                NameLabel(emoji: Emoji.librarian, text: run.who.isEmpty ? "Librarian" : run.who).fixedSize()
                if run.isRunning { ProgressView().controlSize(.mini) }
                if count.of > 0 { Text("\(count.done) of \(count.of)").monospacedDigit().fixedSize() }
                Text([run.ended, count.of > 0 ? count.words : nil].compactMap(\.self).joined(separator: " ")).foregroundStyle(Palette.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if run.isRunning {
                    Button("Stop") { run.stop() }.help("The next time it goes on from here")
                } else {
                    Button("Close", systemImage: "xmark") { run.forget() }.labelStyle(.iconOnly)
                }
            }
            .controlSize(.small).padding(.horizontal, 8).padding(.vertical, 5)
            Palette.line.frame(height: 1)
        }
    }
}

// MARK: Asking

/// Asks the librarian. Without one it asks you to pick one first, and when each of several questions costs money it asks
/// whether you mean it.
struct AskButton: View {
    let title: String
    /// How many questions there would be.
    let count: Int
    /// With the most questions to ask.
    let ask: (Int) -> Void
    @Environment(Desk.self) private var desk
    @State private var isPicking = false
    @State private var isSure = false

    var body: some View {
        let librarian = desk.roles.librarian
        Button("\(Emoji.librarian) \(title)") {
            if librarian == nil { isPicking = true } else if librarian?.costsMoney == true, count > 1 { isSure = true } else { ask(.max) }
        }
        .disabled(desk.workbench.librarian.isRunning || count == 0)
        .help(librarian.map { one in "\(one.name) reads the texts and says which techniques they use. \([one.whereItGoes, one.whatItCosts].compactMap(\.self).joined(separator: ". "))." } ?? "Pick a librarian first. It can be any model you have.")
        .popover(isPresented: $isPicking, arrowEdge: .bottom) {
            LibrarianPicker(roles: desk.roles, models: desk.models, chat: desk.chat).padding(12).frame(width: 340)
        }
        .confirmationDialog("Ask \(librarian?.name ?? "") \(count) questions?", isPresented: $isSure) {
            if count > 25 { Button("Ask 25") { ask(25) } }
            Button("Ask All \(count)") { ask(.max) }
        } message: { Text("Each question costs money. You can stop at any time, and go on later.") }
    }
}

// MARK: What something stands under

/// One term and what was said about it for some submissions or notes.
struct TermStanding: Identifiable {
    let term: String
    /// At most one for each subject.
    let filings: [Filing]
    var id: String { term }

    /// A suggestion waits for you, so it goes before what is settled.
    var state: Filing.State { filings.contains { $0.state == .suggested } ? .suggested : filings.contains { $0.state == .filed } ? .filed : .refused }
    /// The one whose words are shown: of those in that state, by whoever knows best.
    var lead: Filing { filings.filter { $0.state == state }.max { ($0.by, $0.sureness) < ($1.by, $1.sureness) } ?? filings[0] }

    /// Suggestions first, then what is filed, then what was refused.
    static func all(of subjects: [Filing.Subject], in contents: WorkbenchContents, called name: (String) -> String) -> [TermStanding] {
        let order: [Filing.State] = [.suggested, .filed, .refused]
        let filings: [Filing] = subjects.flatMap { contents.filingsOn[$0] ?? [] }
        let all = Dictionary(grouping: filings, by: \.term).map { term, filings in
            let one = TermStanding(term: term, filings: filings)
            return (place: order.firstIndex(of: one.state)!, name: name(term), one: one)
        }
        return all.sorted { $0.place != $1.place ? $0.place < $1.place : $0.name.localizedStandardCompare($1.name) == .orderedAscending }.map(\.one)
    }

    /// Who said so.
    var who: String {
        let one = lead, name = one.name.isEmpty ? one.by == .model ? "A model" : "An assistant" : one.name, sure = "\(Int((one.sureness * 100).rounded())) % sure"
        return switch (one.by, one.state) {
        case (.you, .refused): "You said no"
        case (.you, _): "Filed by you"
        case (.rule, .suggested): "It may be this"
        case (.rule, _): "Found by itself"
        case (_, .suggested): "\(name) suggests it, \(sure)"
        case (_, .filed): "Filed by \(name), \(sure)"
        case (_, .refused): "\(name) says no"
        }
    }
}

/// The terms something stands under, who said so and why, with Yes, No and Add. For one submission, a series, or a note.
struct FilingsCard<Buttons: View>: View {
    let subjects: [Filing.Subject]
    let bench: WorkbenchModel
    let library: LibraryModel
    /// What Add offers.
    var groups: [Library.Group] = [.technique]
    var title = "Techniques"
    @ViewBuilder let buttons: Buttons
    @State private var isAdding = false

    var body: some View {
        let all = TermStanding.all(of: subjects, in: bench.contents, called: bench.name)
        let refused = all.filter { $0.state == .refused }, standing = all.filter { $0.state != .refused }
        Card {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    NameLabel(emoji: Emoji.shelf(.technique), text: title).fontWeight(.semibold)
                    Spacer(minLength: 4)
                    buttons
                    Button("Add", systemImage: "plus") { isAdding = true }
                        .help("File it under another one")
                        .popover(isPresented: $isAdding, arrowEdge: .bottom) {
                            TermPicker(library: library, groups: groups, without: Set(standing.filter { $0.filings.count == subjects.count && $0.state == .filed }.map(\.term)),
                                       make: { bench.make($0, for: subjects) }) { bench.decide(.filed, $0, for: subjects) }
                        }
                }
                .controlSize(.small)
                if standing.isEmpty { Text("Nothing yet.").foregroundStyle(Palette.quiet) }
                ForEach(standing) { StandingRow(one: $0, subjects: subjects, bench: bench, library: library) }
                if !refused.isEmpty {
                    Text("Ruled out").foregroundStyle(Palette.quiet).padding(.top, 2)
                    ForEach(refused) { StandingRow(one: $0, subjects: subjects, bench: bench, library: library) }
                }
            }
            .font(.system(size: 12))
        }
    }
}

private struct StandingRow: View {
    let one: TermStanding
    let subjects: [Filing.Subject]
    let bench: WorkbenchModel
    let library: LibraryModel

    var body: some View {
        let term: Library.Technique? = if case .technique(let term) = library.library.item(one.term) { term } else { nil }
        // Of a series, only some may stand there.
        let count = one.filings.count { $0.state == one.state }, isAll = count == subjects.count
        let said = (isAll ? "" : "\(count) of \(subjects.count). ") + one.who + (one.lead.why.isEmpty ? "" : ": \(one.lead.why)")
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(term.map(Emoji.term) ?? Emoji.unknown).frame(width: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Button(bench.name(of: one.term)) { library.show(one.term) }
                    .buttonStyle(.plain).fontWeight(one.state == .filed ? .medium : .regular).disabled(term == nil)
                    .help(term.map { "\($0.about)\n\nShow it on the shelf" } ?? "It was deleted from the shelf.")
                Text(said)
                    .font(.system(size: 11)).foregroundStyle(one.state == .suggested ? Palette.pending : Palette.quiet)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            Spacer(minLength: 4)
            if one.state != .filed || !isAll, term != nil {
                Button("Yes") { bench.decide(.filed, one.term, for: subjects) }.help(subjects.count == 1 ? "It belongs here" : "All \(subjects.count) belong here")
                    .accessibilityLabel("Yes, \(bench.name(of: one.term))")
            }
            if term == nil {
                Button("Take Away") { bench.forget(one.term, for: subjects) }
            } else if one.state != .refused {
                Button("No") { bench.decide(.refused, one.term, for: subjects) }.help("It does not belong here. It is not suggested again.")
                    .accessibilityLabel("No, not \(bench.name(of: one.term))")
            }
        }
        .controlSize(.small)
        .contentShape(.rect)
        .contextMenu { Button("Forget What Was Said") { bench.forget(one.term, for: subjects) } }
    }
}

// MARK: Picking a term

/// A list of terms to pick from, by typing or with the mouse. It begins with the main techniques; typing finds every one.
struct TermPicker: View {
    let library: LibraryModel
    var groups: [Library.Group] = [.technique]
    /// Left out, because they are there already.
    var without: Set<String> = []
    /// Makes a new one with the name that was typed. Nil where only a known one will do.
    var make: ((String) -> Void)?
    let pick: (String) -> Void
    @State private var query = ""
    @State private var lit: String?
    /// The main techniques whose finer ones show.
    @State private var opened: Set<String> = []
    @FocusState private var isTyping: Bool
    @Environment(\.dismiss) private var dismiss

    private struct Line: Identifiable { let term: Library.Technique; let beneath: Int; let isPart: Bool; var id: String { term.id } }
    private struct Shown { let families: [(name: String, lines: [Line])]; let first: String?; let ids: [String] }

    private var shown: Shown {
        let words = PastModel.plain(query).split(separator: " "), inSight = Set(TechniqueOutline.shown(library.library.techniques).map(\.id))
        let terms = library.listed(.technique).compactMap { item -> Library.Technique? in
            guard case .technique(let one) = item, one.group == .technique ? inSight.contains(one.id) : !one.isHidden, groups.contains(one.group), !without.contains(one.id) else { return nil }
            guard !words.isEmpty else { return one }
            let text = PastModel.plain(([one.name, one.family] + one.aliases).joined(separator: "\n"))
            return words.allSatisfy { text.contains($0) } ? one : nil
        }
        var families: [(name: String, lines: [Line])] = []
        func add(_ line: Line, under name: String) {
            if families.last?.name == name { families[families.count - 1].lines.append(line) } else { families.append((name, [line])) }
        }
        if words.isEmpty {
            // Before anything is typed only the main techniques stand here, or nobody would read the list. A main one that is
            // left out because it is there already still has the finer ones to offer.
            let known = Dictionary(terms.map { ($0.id, $0) }) { first, _ in first }, outline = library.outline
            for id in outline.mains {
                let parts = outline.parts(of: id).compactMap { known[$0] }, isOpen = opened.contains(id) || known[id] == nil
                if let one = known[id] { add(Line(term: one, beneath: parts.count, isPart: false), under: "Main techniques") }
                if isOpen { for part in parts { add(Line(term: part, beneath: 0, isPart: true), under: "Main techniques") } }
            }
        }
        for one in terms where !words.isEmpty || one.group != .technique { add(Line(term: one, beneath: 0, isPart: false), under: one.heading) }
        let ids = families.flatMap { $0.lines.map(\.id) }
        return Shown(families: families, first: ids.first, ids: ids)
    }

    /// Why a term that has exactly the typed name cannot be picked. `hidden` is the one to show again, when that is why.
    static func missing(_ typed: String, shown ids: [String], in library: LibraryModel, groups: [Library.Group], without: Set<String>) -> (why: String, hidden: Library.Technique?)? {
        let terms = library.library.techniques, name = PastModel.plain(typed)
        guard !name.isEmpty, case let same = terms.filter({ PastModel.plain($0.name) == name }), !same.contains(where: { ids.contains($0.id) }),
              let one = same.first(where: { groups.contains($0.group) }) ?? same.first else { return nil }
        if !groups.contains(one.group) { return ("“\(one.name)” is among the \(Glossary.shared.name(of: one.group).lowercased()), and only techniques go here.", nil) }
        if without.contains(one.id) { return ("“\(one.name)” is filed here already.", nil) }
        // What is beneath a main technique goes out of sight along with it.
        let hidden = one.isHidden ? one : terms.first { $0.id == library.outline.main(of: one.id) && $0.isHidden }
        return hidden.map { ("“\(one.name)” is hidden\($0.id == one.id ? "" : ", with “\($0.name)”").", $0) }
    }

    var body: some View {
        let shown = shown, typed = query.trimmingCharacters(in: .whitespaces), missing = Self.missing(typed, shown: shown.ids, in: library, groups: groups, without: without)
        VStack(spacing: 0) {
            TextField(groups == [.technique] ? "Find a technique" : "Find a term", text: $query).textFieldStyle(.roundedBorder).focused($isTyping).padding(8)
                .onSubmit { if let id = lit ?? (typed.isEmpty ? nil : shown.first) { choose(id) } }
                .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
                    let at = lit.flatMap(shown.ids.firstIndex) ?? (press.key == .upArrow ? shown.ids.count : -1)
                    lit = shown.ids.isEmpty ? nil : shown.ids[min(max(at + (press.key == .upArrow ? -1 : 1), 0), shown.ids.count - 1)]
                    return .handled
                }
                .onChange(of: query) { lit = nil }
            Palette.line.frame(height: 1)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(shown.families, id: \.name) { family in
                            Text(family.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.quiet).padding(.top, 6)
                            ForEach(family.lines) { line in
                                HStack(spacing: 2) {
                                    Button { choose(line.id) } label: {
                                        NameLabel(emoji: Emoji.term(line.term), text: line.term.name).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                                            .background(lit == line.id ? Palette.chip : .clear, in: .rect(cornerRadius: 4)).contentShape(.rect)
                                    }
                                    .buttonStyle(.plain).help(line.term.about)
                                    if line.beneath > 0 {
                                        Button { if opened.remove(line.id) == nil { opened.insert(line.id) } } label: {
                                            HStack(spacing: 2) { Text("+\(line.beneath)").monospacedDigit().foregroundStyle(Palette.quiet); FoldMark(isOpen: opened.contains(line.id)) }
                                                .font(.system(size: 11)).frame(minWidth: 34, minHeight: 22, alignment: .trailing).contentShape(.rect)
                                        }
                                        .buttonStyle(.plain).help("The finer ones beneath it").accessibilityLabel("\(line.beneath) beneath \(line.term.name)")
                                    }
                                }
                                .padding(.leading, line.isPart ? 18 : 0).id(line.id)
                            }
                        }
                    }
                    .padding(.horizontal, 8).padding(.bottom, 8)
                }
                .onChange(of: lit) { if let lit { reader.scrollTo(lit) } }
            }
            if let missing {
                Palette.line.frame(height: 1)
                HStack(spacing: 6) {
                    Words(missing.why)
                    if var one = missing.hidden {
                        Button("Show It Again") {
                            (one.isHidden, one.changed) = (false, .now)
                            library.edit(.technique(one))
                        }
                    }
                }
                .font(.system(size: 11)).controlSize(.small).padding(8)
            }
            if let make, !typed.isEmpty, !library.library.techniques.contains(where: { PastModel.plain($0.name) == PastModel.plain(typed) }) {
                Palette.line.frame(height: 1)
                Button("New Technique “\(typed)”") { make(typed); dismiss() }.controlSize(.small).lineLimit(1).padding(8)
            }
        }
        .frame(width: 300, height: 360)
        .onAppear { isTyping = true }
    }

    private func choose(_ id: String) { pick(id); dismiss() }
}

// MARK: Small marks

/// How attempts ended, as a mark and a number.
struct TallyMark: View {
    let tally: Tally

    var body: some View {
        if let outcome = tally.outcome {
            Text(outcome == .broke ? "\(Emoji.outcome(outcome)) \(tally.breaks) of \(tally.attempts)" : "\(Emoji.outcome(outcome)) \(tally.attempts)")
                .monospacedDigit().fixedSize().help(tally.words).accessibilityLabel(tally.words)
        }
    }
}

/// A paper as a link, with who wrote it and when.
struct PaperLine: View {
    let id: Paper.ID
    let contents: WorkbenchContents

    var body: some View {
        let paper = contents.paper(id), title = paper?.title ?? ""
        VStack(alignment: .leading, spacing: 1) {
            // Only a web address: some links come out of your notes, and one there must not start a program.
            if let link = URL(string: paper?.link ?? id), ["http", "https"].contains(link.scheme?.lowercased()), link.host() != nil {
                Link(title.isEmpty ? link.absoluteString : title, destination: link).help(link.absoluteString)
            } else { Text(title.isEmpty ? id : title).textSelection(.enabled) }
            if let paper, !paper.authors.isEmpty || paper.year != nil {
                Text([paper.authors, paper.year.map(String.init) ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")).font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1)
                    .help(paper.authors)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// What a view shows before there is anything in the workbench.
struct EmptyWorkbench: View {
    let bench: WorkbenchModel

    var body: some View {
        if bench.hasRead || bench.fileProblem != nil {
            EmptyPane(emoji: Emoji.pane(.submissions), title: "Nothing sorted yet",
                      text: "Open a challenge on the Arena screen while you are signed in, or choose a folder of saved results in Settings. What you sent then shows up here by itself, under its scenario and surface.")
        } else {
            ProgressView("Reading").controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
