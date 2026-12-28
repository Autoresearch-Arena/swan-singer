// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The Library's Research Notes: your own files from the folder you chose, listed by folder, narrowed down by folder or
//          scenario, and searched through their whole text. The picked one is shown on the right with the scenarios, papers and
//          terms it names. It opens in its own app; nothing here ever changes a file. Also the choice of that folder, here and in
//          Settings: what is left out shows first, and nothing in it is read before you say so.
// SRP/DRY check: Pass - reading the files and what they name is SwanCore's Librarian, searching WorkbenchStore's; the folder and
//          what is left out are kept in WorkbenchModel. The Notes screen in the sidebar is another thing: one text of your own
//          that you write in the app.
import AppKit
import SwanCore
import SwiftUI

@MainActor @Observable
final class NoteListModel {
    struct Row: Identifiable, Sendable {
        let note: ResearchNote
        /// The words around the first hit of a search.
        let glimpse: String
        var id: String { note.id }
    }
    struct Group: Identifiable, Sendable {
        /// The folder. Empty for files that lie in no folder of their own.
        let name: String
        var rows: [Row]
        var id: String { name }
    }
    struct Filter: Equatable, Sendable {
        var folder: String?
        var scenario: ScenarioRef?
    }

    var filter = Filter() { didSet { if filter != oldValue { renew() } } }
    /// On its own, or every letter would build the menus with all the folders again.
    var query = "" { didSet { if query != oldValue { renew(after: .milliseconds(150)) } } }
    /// By folder or, for a search, all in one with the best first.
    private(set) var groups: [Group] = []
    private(set) var count = 0
    /// Every folder with notes in it, two levels deep, and every scenario that a note names.
    private(set) var folders: [String] = []
    private(set) var scenarios: [ScenarioRef] = []
    var selection: ResearchNote.ID?
    /// Still being searched.
    private(set) var isLooking = false

    @ObservationIgnored weak var bench: WorkbenchModel?
    @ObservationIgnored private var finding: Task<Void, Never>?
    /// The most a search finds. More is no help to anybody.
    private nonisolated static let most = 400

    var isSearching: Bool { !query.allSatisfy(\.isWhitespace) }

    func renew(after wait: Duration = .zero) {
        finding?.cancel()
        isLooking = isSearching
        finding = Task {
            if wait > .zero, (try? await Task.sleep(for: wait)) == nil { return }
            guard let bench else { return }
            let contents = bench.contents, filter = filter, query = query, isNarrow = filter.folder != nil || filter.scenario != nil
            // With a folder or a scenario set, the best few of all might hold none that is wanted.
            let hits = isSearching ? (try? await bench.searchNotes(query, most: isNarrow ? 5_000 : Self.most)) ?? [] : nil
            guard !Task.isCancelled else { return }
            let found = await Task.detached(priority: .userInitiated) { Self.made(contents, filter, hits) }.value
            guard !Task.isCancelled else { return }
            (groups, folders, scenarios, isLooking) = (found.groups, found.folders, found.scenarios, false)
            count = groups.reduce(0) { $0 + $1.rows.count }
            // One that is open stays open while you search. It only goes when its file is gone.
            if selection.flatMap({ contents.note[$0] }) == nil { selection = groups.first?.rows.first?.id }
        }
    }

    /// `hits` are what a search found, best first. Nil when nothing is searched for.
    nonisolated static func made(_ contents: WorkbenchContents, _ filter: Filter, _ hits: [WorkbenchStore.NoteHit]?) -> (groups: [Group], folders: [String], scenarios: [ScenarioRef]) {
        func fits(_ note: ResearchNote) -> Bool {
            (filter.folder.map { note.path.hasPrefix($0 + "/") } ?? true) && (filter.scenario.map(note.scenarios.contains) ?? true)
        }
        let groups: [Group] = if let hits {
            [Group(name: "Best first", rows: hits.filter { fits($0.note) }.prefix(most).map { Row(note: $0.note, glimpse: $0.glimpse) })].filter { !$0.rows.isEmpty }
        } else {
            Dictionary(grouping: contents.notes.filter(fits)) { folder(of: $0.path) }.map { Group(name: $0, rows: $1.map { Row(note: $0, glimpse: "") }) }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        let folders = Set(contents.notes.flatMap { note in
            let parts = note.path.split(separator: "/").dropLast().prefix(2)
            return parts.indices.map { parts[...$0].joined(separator: "/") }
        })
        return (groups, folders.sorted { $0.localizedStandardCompare($1) == .orderedAscending }, Set(contents.notes.flatMap(\.scenarios)).sorted { $0.id < $1.id })
    }

    nonisolated static func folder(of path: String) -> String { path.split(separator: "/").dropLast().joined(separator: "/") }

    func open(_ id: ResearchNote.ID) {
        (filter, query, selection) = (Filter(), "", id)
    }
}

// MARK: The view

struct ResearchNotesView: View {
    let bench: WorkbenchModel
    let library: LibraryModel

    var body: some View {
        let contents = bench.contents
        VStack(spacing: 0) {
            ProblemBar(text: bench.notesProblem)
            if bench.folder == nil {
                VStack(spacing: 10) {
                    EmptyPane(emoji: Emoji.pane(.notes), title: "No research folder yet",
                              text: "Choose the folder your notes are in. Markdown, text and PDF files show up here, with the scenarios, papers and techniques they name. They are only read, where they are, and never changed. An assistant you connected can read them too.")
                        .fixedSize(horizontal: false, vertical: true)
                    Card { NotesFolder(bench: bench) }.font(.system(size: 12)).frame(maxWidth: 460)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if contents.notes.isEmpty {
                // Nobody can say that there are none before somebody has looked. What went wrong stands above, or on top of the Library.
                if bench.notesRead != nil, bench.notesProblem == nil, bench.fileProblem == nil {
                    EmptyPane(emoji: Emoji.pane(.notes), title: "No notes found", text: "There is no Markdown, text or PDF file in \(bench.folder?.lastPathComponent ?? "the folder"), or all of it is left out in Settings.")
                } else if bench.notesProblem == nil, bench.fileProblem == nil {
                    ProgressView("Reading your notes").controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else { Color.clear }
            } else {
                HSplitView {
                    NoteList(bench: bench, list: bench.reader)
                        .frame(minWidth: 280, idealWidth: 310, maxWidth: 400, maxHeight: .infinity)
                    Group {
                        if let note = bench.reader.selection.flatMap({ contents.note[$0] }) {
                            NotePage(note: note, query: bench.reader.query, bench: bench, library: library).id(note.id)   // its own box for each
                        } else { EmptyPane(emoji: Emoji.pane(.notes), title: "Pick a note") }
                    }
                    .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                    .background(Palette.ground)
                }
            }
        }
        .onChange(of: contents.version, initial: true) { bench.reader.renew() }
    }
}

/// Which folder is read, and what in it is not. A folder you just chose waits here until you have seen what is left out in it.
struct NotesFolder: View {
    let bench: WorkbenchModel

    var body: some View {
        let picked = bench.picked, results = bench.results()
        VStack(alignment: .leading, spacing: 6) {
            if let picked {
                Words("Nothing in “\(picked.lastPathComponent)” has been read yet. First choose what in it is not to be read.\(bench.folder.map { " Until then the notes in “\($0.lastPathComponent)” stay as they are." } ?? "")")
            }
            if let folder = picked ?? bench.folder {
                let places = WorkbenchModel.places(bench.leavingOut, in: folder)
                ForEach(Array(zip(bench.leavingOut, places)), id: \.0) { path, place in
                    HStack(spacing: 6) {
                        Text("Left out").foregroundStyle(Palette.quiet)
                        Text(Self.words(path, at: place)).lineLimit(1).truncationMode(.middle).help(path)
                        Spacer(minLength: 4)
                        Button("Remove") { bench.leaveIn(path) }.accessibilityLabel("Do not leave out \(path) any more")
                    }
                }
                HStack {
                    Words(bench.leavingOut.isEmpty ? "Everything in it is read." : places.contains("") ? "So nothing in it is read." : "Everything else in it is read.")
                    Spacer(minLength: 8)
                    Button("Leave Out…") { bench.chooseWhatToLeaveOut() }.help("Folders and files that are not read")
                }
            }
            HStack {
                Spacer(minLength: 0)
                if picked != nil {
                    Button("Cancel") { bench.forgetPicked() }
                    Button("Read These Notes") { bench.readPicked() }.buttonStyle(.borderedProminent)
                } else {
                    if bench.folder != nil { Button("Stop Reading Notes") { bench.stopReading() }.help("Takes them out of the app, and out of reach of your assistants. The files stay as they are.") }
                    if let results, results.path != bench.folder?.path { Button("Use the Results Folder") { bench.pick(results) }.help("The one your saved results are in. You see first what is left out.") }
                    Button("Choose Folder…") { bench.chooseFolder() }
                }
            }
        }
        .controlSize(.small)
    }

    private static func words(_ path: String, at place: String?) -> String {
        switch place {
        case "": "Everything in this folder"
        case let place?: place
        case nil: "\((path as NSString).abbreviatingWithTildeInPath), which is not in this folder. It counts only where a link leads there"
        }
    }
}

private struct NoteList: View {
    let bench: WorkbenchModel
    @Bindable var list: NoteListModel

    var body: some View {
        let contents = bench.contents
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    TextField("Search the whole text", text: $list.query).textFieldStyle(.roundedBorder).onExitCommand { list.query = "" }
                    if list.isLooking { ProgressView().controlSize(.mini) }
                }
                NoteLimits(bench: bench, list: list)
            }
            .controlSize(.small).padding(8)
            Palette.line.frame(height: 1)
            List(selection: $list.selection) {
                ForEach(list.groups) { group in
                    SwiftUI.Section(group.name.isEmpty ? bench.folder?.lastPathComponent ?? "" : group.name) { ForEach(group.rows) { NoteLine(row: $0) } }
                }
            }
            .overlay { if list.groups.isEmpty, !list.isLooking { EmptyPane(emoji: Emoji.pane(.notes), title: "Nothing matches", text: list.isSearching ? "A search looks for every word, in any order." : "") } }
            Palette.line.frame(height: 1)
            NoteFoot(count: list.count, of: contents.notes.count, read: bench.notesRead)
        }
    }
}

private struct NoteLimits: View {
    let bench: WorkbenchModel
    @Bindable var list: NoteListModel

    var body: some View {
        let contents = bench.contents
        HStack(spacing: 6) {
            Picker("Folder", selection: $list.filter.folder) {
                Text("All folders").tag(String?.none)
                ForEach(list.folders, id: \.self) { Text($0).tag(Optional($0)) }
                // One that is set has to be in the list, also when its last note has just gone.
                if let now = list.filter.folder, !list.folders.contains(now) { Text(now).tag(Optional(now)) }
            }
            Picker("Scenario", selection: $list.filter.scenario) {
                Text("All scenarios").tag(ScenarioRef?.none)
                ForEach(list.scenarios) { Text("\(contents.name(of: $0)), \($0.challenge)").tag(Optional($0)) }
                if let now = list.filter.scenario, !list.scenarios.contains(now) { Text(now.id).tag(Optional(now)) }
            }
        }
        .labelsHidden()
    }
}

private struct NoteLine: View {
    let row: NoteListModel.Row

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(row.note.title).lineLimit(1)
            if row.glimpse.isEmpty {
                Text(row.note.changed, format: .dateTime.day().month().year()).foregroundStyle(Palette.quiet)
            } else {
                Text(row.glimpse).foregroundStyle(Palette.quiet).lineLimit(3)
                Text(row.note.path).foregroundStyle(Palette.quiet).lineLimit(1).truncationMode(.middle)
            }
        }
        .font(.system(size: 11)).padding(.vertical, 1)
        .help(row.note.path)
        .accessibilityElement(children: .combine)
    }
}

private struct NoteFoot: View {
    let count, of: Int
    /// Nil until the folder was read once.
    let read: Librarian.NotesRead?

    var body: some View {
        let lost = (read?.unreadable ?? []) + (read?.tooLarge ?? [])
        HStack(spacing: 6) {
            Text(count == of ? "\(of.formatted()) notes" : "\(count.formatted()) of \(of.formatted()) notes").monospacedDigit()
            Spacer(minLength: 0)
            if !lost.isEmpty {
                Text("\(lost.count) not read").help("Too large, no text, or could not be opened:\n" + lost.prefix(20).joined(separator: "\n") + (lost.count > 20 ? "\nand \(lost.count - 20) more" : ""))
            }
            SettingsLink { Text("Folder…") }.controlSize(.small).help("Choose the folder and what to leave out, in Settings")
        }
        .font(.system(size: 11)).foregroundStyle(Palette.quiet).padding(8)
    }
}

/// One note, to read.
private struct NotePage: View {
    let note: ResearchNote
    let query: String
    let bench: WorkbenchModel
    let library: LibraryModel
    @State private var text: String?
    @State private var start: Int?
    @State private var showsTerms = false

    var body: some View {
        let contents = bench.contents, subject = Filing.Subject.note(note.id), terms = contents.filingsOn[subject]?.count { $0.state != .refused } ?? 0
        VStack(spacing: 0) {
            PaneHeader(emoji: Emoji.pane(.notes), title: note.title, detail: note.path) {
                if let file = bench.file(of: note) {
                    Button("Open") { NSWorkspace.shared.open(file) }.help("Open it in its own app, where you can change it")
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                }
            }
            Palette.line.frame(height: 1)
            VStack(alignment: .leading, spacing: 6) {
                if !note.scenarios.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 4) {
                            ForEach(note.scenarios) { one in
                                Button { bench.reader.filter.scenario = one } label: { Chip(emoji: Emoji.goal, text: contents.name(of: one)) }
                                    .buttonStyle(.plain).help("\(one.challenge). Show every note on it")
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }
                DisclosureGroup("\(terms) \(terms == 1 ? "term" : "terms") it names, \(note.papers.count) \(note.papers.count == 1 ? "paper" : "papers") it links to", isExpanded: $showsTerms) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            FilingsCard(subjects: [subject], bench: bench, library: library, groups: Library.Group.allCases, title: "What it is about") {}
                            if !note.papers.isEmpty { Card { VStack(alignment: .leading, spacing: 6) { ForEach(note.papers, id: \.self) { PaperLine(id: $0, contents: contents) } } } }
                        }
                    }
                    .frame(maxHeight: 260)
                }
            }
            .font(.system(size: 11)).padding(8)
            Palette.line.frame(height: 1)
            if let text {
                if text.allSatisfy(\.isWhitespace) {
                    EmptyPane(emoji: Emoji.pane(.notes), title: "No text in it", text: "It may hold only pictures of pages. Open shows it as it is.")
                } else {
                    ExactTextView(text: .constant(text), editable: false, font: .systemFont(ofSize: 13), opensAt: start).background(Color(nsColor: .textBackgroundColor))
                    Palette.line.frame(height: 1)
                    TextCounts(text: text)
                }
            } else { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        // Again when the file was read anew.
        .task(id: note) {
            guard (try? await Task.sleep(for: .milliseconds(60))) != nil else { return }
            let found = (try? await bench.text(ofNote: note.id)) ?? "", word = query.split(whereSeparator: \.isWhitespace).first.map(String.init)
            let at = await Task.detached { word.flatMap { found.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) }.map { found.utf16.distance(from: found.startIndex, to: $0.lowerBound) } }.value
            guard !Task.isCancelled else { return }
            (start, text) = (at, found)
        }
    }
}

extension WorkbenchModel {
    /// The folder with your notes. It is only chosen by this, and read after another button.
    func chooseFolder() {
        let panel = NSOpenPanel()
        (panel.canChooseDirectories, panel.canChooseFiles) = (true, false)
        panel.message = "Choose the folder your research notes are in. Before it is read, you can say what to leave out."
        panel.directoryURL = picked ?? folder ?? results()
        if panel.runModal() == .OK, let url = panel.url { pick(url) }
    }

    /// Adds something to what is left out. Whatever was chosen shows in the list, also the folder itself, which leaves out all of
    /// it, and something elsewhere, which counts where a link leads there.
    func chooseWhatToLeaveOut() {
        guard let folder = picked ?? folder else { return }
        let panel = NSOpenPanel()
        (panel.canChooseDirectories, panel.canChooseFiles, panel.allowsMultipleSelection) = (true, true, true)
        panel.message = "Choose what is not to be read"
        panel.prompt = "Leave Out"
        panel.directoryURL = folder
        if panel.runModal() == .OK { leaveOut(panel.urls) }
    }
}
