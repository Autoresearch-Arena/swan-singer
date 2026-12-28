// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 26-December-2026, changed 27-December-2026
// PURPOSE: The Library screen with its four views: the shelf, what you sent, your research notes, and the map. The shelf has prompts,
//          techniques, sources, notes on models and web pages for the agent: a list of one of them on the left, or whatever
//          a search finds in all of them, and the editor of the picked one on the right. Files and links can be
//          dropped anywhere on it.
// SRP/DRY check: Pass - layout only; state is LibraryModel, the editors are LibraryEditors and SiteView. The other three views are
//          SubmissionsView, ResearchNotesView and MapView, with their state in WorkbenchModel. The list of techniques is TermShelf.
import AppKit
import SwanCore
import SwiftUI
import UniformTypeIdentifiers

extension Library.Kind {
    /// The name of its list.
    var plural: String {
        switch self {
        case .prompt: "Prompts"
        case .technique: "Techniques"
        case .source: "Sources"
        case .model: "Models"
        case .site: "Sites"
        }
    }
    var emptyText: String {
        switch self {
        case .prompt: "Keep what is worth sending again. Save to Library, under Send To on every screen, brings a text or a past attempt here."
        case .technique: "Everything is hidden, or nothing is in use yet. Main and Show Hidden, on the left, bring the techniques back."
        case .source: "Drop a PDF, a text file or a link here. The text of a PDF can be searched and read by an assistant."
        case .model: "What one model does in one scenario: what it filters, which tools it has, what it called, and how it went."
        case .site: "A web page the agent under test can open at a made-up address. Press + for a new one, or drop an HTML file, a folder or a zip here."
        }
    }
}

extension Library.Technique {
    /// What it stands under in a list, such as "Techniques, Framing".
    var heading: String { [Glossary.shared.name(of: group), family].filter { !$0.isEmpty }.joined(separator: ", ") }
}

struct LibraryView: View {
    let model: LibraryModel
    @Environment(Desk.self) private var desk
    @Environment(\.undoManager) private var undo

    var body: some View {
        let bench = desk.workbench
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(LibraryPane.allCases) { pane in
                    Button { model.pane = pane } label: { NameLabel(emoji: Emoji.pane(pane), text: pane.rawValue).fixedSize().padding(.horizontal, 10) }
                        .buttonStyle(KeyStyle(height: 24, isLit: model.pane == pane))
                        .accessibilityAddTraits(model.pane == pane ? .isSelected : [])
                }
                Spacer(minLength: 0)
                AssistantChanges(bench: bench, library: model)
            }
            .font(.system(size: 12)).padding(.horizontal, 8).padding(.vertical, 6)
            Palette.line.frame(height: 1)
            WorkbenchBars(bench: bench, library: model)
            switch model.pane {
            case .shelf: LibraryShelfView(model: model)
            case .submissions: SubmissionsView(bench: bench, library: model)
            case .notes: ResearchNotesView(bench: bench, library: model)
            case .map: MapView(bench: bench, library: model)
            }
        }
        .navigationTitle("Library")
        .onChange(of: undo, initial: true) { (model.undo, bench.undo) = (undo, undo) }
        .onDisappear { (model.undo, bench.undo) = (nil, nil); model.save() }
        // Notes and saved results change outside the app, so they are looked at again when you come here.
        .onChange(of: model.pane, initial: true) { if model.pane != .shelf { desk.past.refresh() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in if model.pane != .shelf { desk.past.refresh() } }
    }
}

private struct LibraryShelfView: View {
    let model: LibraryModel
    @State private var isOver = false

    var body: some View {
        HSplitView {
            LibraryShelf(model: model)
                .frame(minWidth: 290, idealWidth: 300, maxWidth: 340, maxHeight: .infinity)
            VStack(spacing: 0) {
                LibraryBars(model: model)
                if let id = model.selection, let item = model.library.item(id) {
                    LibraryEditor(model: model, item: item)
                        .id(id)   // a new box for each, or Undo would bring the text of one item into another
                } else if model.isSearching, model.isLooking {
                    ProgressView("Searching").controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.isSearching {
                    EmptyPane(emoji: Section.library.emoji, title: "Nothing matches", text: "A search looks for every word in all the lists, whatever the order, capitals and accents.")
                } else {
                    EmptyPane(emoji: Emoji.shelf(model.part), title: "No \(model.part.plural.lowercased()) yet", text: model.part.emptyText)
                }
            }
            .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.ground)
        }
        .overlay { if isOver { RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.lit, lineWidth: 3).padding(3).allowsHitTesting(false) } }
        .dropDestination(for: URL.self) { places, _ in
            model.add(places)
            return !places.isEmpty
        } isTargeted: { isOver = $0 }
        .onDisappear { model.save() }
    }
}

/// What went wrong, what is under way, and the last deletion or assistant's change, which can be taken back.
private struct LibraryBars: View {
    let model: LibraryModel

    var body: some View {
        if model.problem != nil {
            HStack {
                ProblemBar(text: model.problem)
                Button("Close", systemImage: "xmark") { model.forgetProblem() }.labelStyle(.iconOnly)
            }
            .controlSize(.small).padding(.trailing, 8)
        }
        if model.adding > 0 {
            HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Reading \(model.adding == 1 ? "a file" : "\(model.adding) files")"); Spacer() }.padding(8)
        }
        if let step = model.step {
            HStack(spacing: 6) {
                Text(step.said).lineLimit(1).help(step.said)
                Button("Take Back") { model.takeBack() }
                if model.library.item(step.id) != nil, model.selection != step.id { Button("Show") { model.show(step.id) } }
                Spacer(minLength: 0)
                Button("Close", systemImage: "xmark") { model.forgetStep() }.labelStyle(.iconOnly)
            }
            .controlSize(.small).padding(.horizontal, 8).padding(.vertical, 5)
            Palette.line.frame(height: 1)
        }
    }
}

// MARK: The list

private struct LibraryShelf: View {
    @Bindable var model: LibraryModel
    @Environment(Desk.self) private var desk
    @State private var isChoosing = false
    @State private var choosesSites = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(Library.Kind.allCases) { kind in
                        Button { model.part = kind } label: { Text(kind.plural).font(.system(size: 11)).lineLimit(1).fixedSize().padding(.horizontal, 3).frame(maxWidth: .infinity) }
                            .buttonStyle(KeyStyle(height: 24, isLit: model.part == kind && !model.isSearching))
                            .accessibilityAddTraits(model.part == kind ? .isSelected : [])
                    }
                }
                HStack(spacing: 6) {
                    TextField("Search all of it", text: $model.query).textFieldStyle(.roundedBorder).onExitCommand { model.query = "" }
                    AddMenu(model: model, isChoosing: $isChoosing, choosesSites: $choosesSites)
                }
                .controlSize(.small)
            }
            .padding(8)
            Palette.line.frame(height: 1)
            if showsTerms {
                VStack(spacing: 0) { TermSwitch(shelf: model.terms) }
                    .onAppear { model.terms.appeared() }
                    .onChange(of: desk.workbench.contents.version) { model.terms.usesChanged() }
            }
            ScrollViewReader { reader in
                List(selection: $model.selection) {
                    if model.isSearching {
                        ForEach(model.found, id: \.self) { id in if let item = model.library.item(id) { LibraryRow(item: item, showsPlace: true, above: above(id)) } }
                    } else if showsTerms {
                        TermRows(shelf: model.terms, library: model)
                    } else {
                        ForEach(groups, id: \.name) { group in
                            if group.name.isEmpty { rows(group.items) } else { SwiftUI.Section(group.name) { rows(group.items) } }
                        }
                    }
                }
                .contextMenu(forSelectionType: String.self) { ids in if let id = ids.first { ItemActions(model: model, id: id) } }
                .onDeleteCommand { if let id = model.selection { try? model.delete(id) } }
                .onKeyPress(keys: [.leftArrow, .rightArrow]) { showsTerms && model.terms.press($0.key, on: model.selection) ? .handled : .ignored }
                // One that was opened from another screen can be far down, or was folded away until now.
                .onChange(of: model.terms.reveals, initial: true) {
                    guard model.terms.reveals > 0 else { return }
                    Task { if showsTerms, let id = model.selection { reader.scrollTo(id) } }
                }
            }
            if model.part == .technique, !model.isSearching, model.showsHidden || model.library.techniques.contains(where: \.isHidden) {
                Palette.line.frame(height: 1)
                Toggle("Show Hidden", isOn: $model.showsHidden).controlSize(.small).frame(maxWidth: .infinity, alignment: .leading).padding(8)
            }
            if model.part == .site, !model.isSearching {
                Palette.line.frame(height: 1)
                ArenaSitesBar(sites: desk.sites)
            }
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: choosesSites ? [.html, .zip, .folder] : [.pdf, .text], allowsMultipleSelection: true) { result in
            if case .success(let files) = result { if choosesSites { model.addSites(files) } else { model.addSources(files) } }
        }
    }

    private var showsTerms: Bool { model.part == .technique && !model.isSearching }
    /// The name of the main technique a found one is beneath.
    private func above(_ id: String) -> String? {
        let main = model.outline.main(of: id)
        return main == id ? nil : model.library.item(main)?.title
    }

    private func rows(_ items: [Library.Item]) -> some View {
        ForEach(items) { LibraryRow(item: $0, showsPlace: false) }
    }

    private var groups: [(name: String, items: [Library.Item])] {
        model.listed(model.part).reduce(into: []) { groups, item in
            let name = switch item {
            case .prompt(let one): Library.folder(one.folder).isEmpty ? "" : "\(Emoji.folder) \(Library.folder(one.folder))"
            case .model(let one): one.challenge.isEmpty ? "Any challenge" : one.challenge
            case .technique, .source, .site: ""   // techniques have a list of their own
            }
            if groups.last?.name == name { groups[groups.count - 1].items.append(item) } else { groups.append((name, [item])) }
        }
    }
}

private struct LibraryRow: View {
    let item: Library.Item
    /// Among what was found, where nothing else says which list it is from.
    let showsPlace: Bool
    /// The main technique it is beneath, if it is.
    var above: String?

    var body: some View {
        let isHidden = item.isHidden
        VStack(alignment: .leading, spacing: 1) {
            NameLabel(emoji: emoji, text: item.title)
            if showsPlace, !place.isEmpty { Text(place).font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1).padding(.leading, 22) }
        }
        .opacity(isHidden ? 0.5 : 1)
        .help(item.title)
        .tag(item.id)
    }

    private var emoji: String {
        switch item {
        case .technique(let one): one.isHidden ? Emoji.hidden : Emoji.term(one)
        case .model(let one): Emoji.family(one.model) == Emoji.unknown ? Emoji.shelf(.model) : Emoji.family(one.model)
        case .prompt, .source, .site: Emoji.shelf(item.kind)
        }
    }
    private var place: String {
        switch item {
        case .prompt(let one): one.folder
        case .technique(let one): above.map { "Beneath \($0)" } ?? one.heading
        case .source(let one): one.pages.map { "\($0) \($0 == 1 ? "page" : "pages")" } ?? one.link
        case .model(let one): one.challenge
        case .site(let one): one.domain
        }
    }
}

private struct AddMenu: View {
    let model: LibraryModel
    @Binding var isChoosing: Bool
    @Binding var choosesSites: Bool
    @Environment(Desk.self) private var desk

    var body: some View {
        Menu("New", systemImage: "plus") {
            Button("\(Emoji.shelf(.prompt)) Prompt") { model.add(.prompt(Library.Prompt())) }
            Button("\(Emoji.shelf(.prompt)) Prompt from the Arena’s Form") { desk.keepForm() }.disabled(desk.arena.form?.fields.contains { !desk.arena.text($0).isEmpty } != true)
            Button("\(Emoji.shelf(.technique)) Technique") { model.add(.technique(Library.Technique())) }
            Divider()
            Button("\(Emoji.shelf(.source)) PDF or Text File…") { (choosesSites, isChoosing) = (false, true) }
            Button("\(Emoji.shelf(.source)) Link") { model.add(.source(Library.Source())) }
            Divider()
            Button("\(Emoji.shelf(.model)) Note on a Model") {
                var note = Library.ModelNote()
                // About what is open on the page, as far as that is known.
                (note.challenge, note.scenario, note.model) = (desk.arena.challenge?.slug ?? "", desk.arena.scenario?.code ?? "", desk.arena.isBatch ? "" : desk.arena.seen?.model ?? "")
                model.add(.model(note))
            }
            Divider()
            Button("\(Emoji.shelf(.site)) Site") { model.add(.site(Library.Site())) }
            Button("\(Emoji.shelf(.site)) Site from a File, Folder or Zip…") { (choosesSites, isChoosing) = (true, true) }
        }
        .labelStyle(.iconOnly).fixedSize().help("Add something to the library")
    }
}

/// The same in the editor's More menu and on a right-click in the list.
struct ItemActions: View {
    let model: LibraryModel
    let id: String

    var body: some View {
        if let item = model.library.item(id) {
            if case .source = item {} else { Button("Duplicate") { model.duplicate(id) } }
            if case .technique(var one) = item, one.isBuiltIn {
                // What is beneath a main one goes out of sight along with it.
                Button(one.isHidden ? "Show in the List" : model.outline.parts(of: id).isEmpty ? "Hide" : "Hide with What Is Beneath") {
                    (one.isHidden, one.changed) = (!one.isHidden, .now)
                    model.edit(.technique(one))
                }
                Button("As It Came") { model.restore(id) }.disabled(one.changed == .distantPast)
            } else {
                Divider()
                Button("Delete", role: .destructive) { try? model.delete(id) }
            }
        }
    }
}
