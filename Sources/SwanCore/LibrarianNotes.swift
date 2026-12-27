// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Reads your research files into the workbench: every Markdown, text and PDF file of the folder you chose, where it
//          stands and without changing it. Only new and changed files are read again, and files that went are taken out.
//          In each it finds the scenarios it is about, the papers it links to, and the terms of the library it names.
//          Slow the first time, so never call it on the main thread. Can be cancelled, and goes on from there the next time.
// SRP/DRY check: Pass - taking the text out of a file is LibraryStore's, folding capitals and accents LibraryIndex's, keeping
//          and searching the notes WorkbenchStore's. What is found in one text is NoteReader.swift.
import Foundation
import Synchronization

extension Librarian {
    /// What one round of reading came to. The files are named by their path in the folder.
    public struct NotesRead: Sendable, Equatable {
        /// Files that were new or had changed, files that were the same as before, and notes whose file is gone or left out now.
        public var read = 0, unchanged = 0, gone = 0
        /// Not read because they are too large, or because they could not be opened or are no text. What was read from such a file
        /// before is kept. A PDF with only pictures of pages is read, and has an empty text.
        public var tooLarge: [String] = [], unreadable: [String] = []
        /// What was filed: which terms the notes name.
        public var changes: [FilingChange] = []
    }

    static let kinds: Set<String> = ["md", "markdown", "mdown", "txt", "text", "pdf"]
    /// Folders that programs fill by themselves. Hidden ones are left out as well.
    static let builtFolders: Set<String> = ["node_modules", "bower_components", "site-packages", "__pycache__", "venv", "virtualenv", "build", "dist", "deriveddata", "pods", "carthage", "vendor"]
    private static let mostBytes = (text: 5_000_000, pdf: 100_000_000)
    /// How much is written at once, so that nobody who asks the workbench something has to wait long.
    private static let mostAtOnce = (notes: 50, characters: 1_000_000)

    /// Which terms and scenarios the notes of each workbench were last searched for. When there are others, the notes that
    /// did not change are searched again too, from the text the workbench has. Only while the app is open.
    /// The workbench is held weakly, because a new one can get the place in memory that a closed one had.
    private struct Search: Sendable { weak let store: WorkbenchStore?; let fingerprint: Int }
    private static let searchedFor = Mutex<[Search]>([])

    /// `leavingOut` are folders or files, by their path in the folder. `terms` are the library's, with your own among them.
    /// Throws when the folder cannot be opened, as when its disk is not there, and then nothing is changed. `progress` gets
    /// how many notes are done, and how many there are to do.
    @discardableResult public static func readNotes(in folder: URL, leavingOut: [String] = [], terms: [Library.Technique] = Glossary.shared.terms,
                                                    into store: WorkbenchStore, progress: (_ done: Int, _ of: Int) -> Void = { _, _ in }) throws -> NotesRead {
        let (files, closed) = try files(in: folder, leavingOut: leavingOut)
        let known = Dictionary(try store.notes().map { ($0.path, $0) }) { first, _ in first }
        let reader = NoteReader(terms: terms, scenarios: try store.scenarios().map(\.ref), root: folder)
        var result = NotesRead()
        result.unreadable = closed.map { $0.isEmpty ? folder.lastPathComponent : $0 }.sorted()

        // What stands in a folder that could not be opened is not gone.
        let paths = Set(files.map(\.path)), gone = known.values.filter { note in !paths.contains(note.path) && !closed.contains { $0.isEmpty || note.path.hasPrefix($0 + "/") } }
        var batch = WorkbenchStore.Batch()
        batch.goneNotes = gone.map(\.id)
        try store.add(batch)
        result.gone = gone.count

        let new = files.filter { known[$0.path]?.changed != $0.changed }, same = files.filter { known[$0.path]?.changed == $0.changed }.compactMap { known[$0.path] }
        let isSameSearch = searchedFor.withLock { $0.contains { $0.store === store && $0.fingerprint == reader.fingerprint } }
        result.unchanged = same.count
        let all = new.count + (isSameSearch ? 0 : same.count)
        var done = 0

        batch = WorkbenchStore.Batch()
        var named: [ResearchNote.ID: Set<String>] = [:], waiting = 0
        func write() throws {
            result.changes += try store.add(batch)
            // A rule only says what stands in the note, so it takes back what does not stand there any more.
            for (id, terms) in named {
                for old in try store.filings(on: .note(id)) where old.by == .rule && !terms.contains(old.term) {
                    if let change = try store.unfile(.note(id), from: old.term, by: .rule) { result.changes.append(change) }
                }
            }
            (batch, named, waiting) = (WorkbenchStore.Batch(), [:], 0)
        }
        func keep(_ text: String, _ path: String, _ changed: Date, over old: ResearchNote? = nil) throws {
            let found = reader.read(text, at: path)
            let note = ResearchNote(id: path, path: path, title: found.title, changed: changed, length: old?.length ?? text.count, scenarios: found.scenarios, papers: found.papers.map(\.id))
            if note != old { batch.notes.append((note, text)) }
            // The glossary's own papers need no second copy.
            batch.papers += found.papers.filter { Glossary.shared.paper($0.id) == nil }
            batch.filings += found.terms.map { Filing(.note(path), under: $0.id, by: .rule, name: "Names in notes", state: .filed, why: $0.why) }
            named[path] = Set(found.terms.map(\.id))
            waiting += text.utf8.count
            if named.count >= mostAtOnce.notes || waiting >= mostAtOnce.characters { try write() }
        }
        progress(0, all)
        for file in new {
            try Task.checkCancellation()
            if file.bytes > (file.isPDF ? mostBytes.pdf : mostBytes.text) { result.tooLarge.append(file.path) }
            else if let text = autoreleasepool(invoking: { LibraryStore.text(of: file.url)?.text }) {
                try keep(text, file.path, file.changed)
                result.read += 1
            } else { result.unreadable.append(file.path) }
            done += 1
            progress(done, all)
        }
        if !isSameSearch {
            for note in same {
                try Task.checkCancellation()
                if let text = try store.text(ofNote: note.id) { try keep(text, note.path, note.changed, over: note) }
                done += 1
                progress(done, all)
            }
        }
        try write()
        searchedFor.withLock { $0 = $0.filter { $0.store != nil && $0.store !== store } + [Search(store: store, fingerprint: reader.fingerprint)] }
        return result
    }

    // MARK: The folder

    struct NoteFile { let path: String; let url: URL; let changed: Date; let bytes: Int; var isPDF: Bool { url.pathExtension.lowercased() == "pdf" } }

    /// Every file that may be a note, by path, and the folders that could not be opened. An empty path among those stands for
    /// one whose place is not known.
    static func files(in folder: URL, leavingOut: [String]) throws -> (files: [NoteFile], closed: Set<String>) {
        let root = folder.resolvingSymlinksInPath()
        let trouble = EngineError(message: "The research folder \(folder.lastPathComponent) could not be opened. It may have been moved, or its disk is not there. Your notes were left as they were.")
        guard (try? FileManager.default.contentsOfDirectory(atPath: root.path)) != nil else { throw trouble }
        /// The path in the folder. Nil for one that is not in it.
        func inside(_ path: String) -> String? {
            [root.path, folder.path].lazy.compactMap { path == $0 ? "" : path.hasPrefix($0 + "/") ? String(path.dropFirst($0.count + 1)) : nil }.first
        }
        // The walk may write the way there in full, "/private/var" for "/var".
        func inside(_ url: URL) -> String? { inside(url.path) ?? inside(url.resolvingSymlinksInPath().path) }
        // However it was typed: with slashes around it, as a full path, or in other capitals, which the Mac takes for the same.
        let left = leavingOut.compactMap { typed -> String? in
            var path = (typed.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
            path = inside(path) ?? path
            while path.hasPrefix("./") { path.removeFirst(2) }
            path = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return path.isEmpty || path == "." ? nil : path.lowercased()
        }
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        var closed: Set<String> = [], files: [NoteFile] = []
        guard let walk = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { url, _ in
            closed.insert(inside(url) ?? "")
            return true
        }) else { throw trouble }
        for case let url as URL in walk {
            try Task.checkCancellation()
            guard let path = inside(url), let about = try? url.resourceValues(forKeys: keys) else { continue }
            let plain = path.lowercased(), isLeftOut = left.contains { plain == $0 || plain.hasPrefix($0 + "/") }
            if about.isDirectory == true {
                if isLeftOut || isBuilt(url) { walk.skipDescendants() }
            } else if about.isRegularFile == true, !isLeftOut, kinds.contains(url.pathExtension.lowercased()) {
                files.append(NoteFile(path: path, url: url, changed: about.contentModificationDate ?? .distantPast, bytes: about.fileSize ?? 0))
            }
        }
        return (files.sorted { $0.path < $1.path }, closed)
    }

    private static func isBuilt(_ folder: URL) -> Bool {
        let name = folder.lastPathComponent.lowercased()
        // "target" is also a good name for a folder of notes. It is a program's only beside the program's own file.
        guard name == "target" else { return builtFolders.contains(name) }
        return ["Cargo.toml", "pom.xml"].contains { FileManager.default.fileExists(atPath: folder.deletingLastPathComponent().appending(path: $0).path) }
    }
}
