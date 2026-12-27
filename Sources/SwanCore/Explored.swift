// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: What was found by looking around in the made-up worlds, kept in explored.json beside the Dossier's own file and apart
//          from it, so your notes there are never touched: dated notes, and the text of every page that was read. Scenarios share it
//          only when their worlds hold the same things, which is told by their sites and the words of the first pages and never by
//          names. Nothing in here has an address with a token.
// SRP/DRY check: Pass - values, choosing and the file. Which worlds there are is Dossier; an unreadable file is set aside as in
//          LibraryStore; reading a site is WorldSite.
import Foundation

/// A scenario whose world can be opened.
public struct WorldSpot: Codable, Sendable, Hashable, Identifiable {
    /// The challenge's short name, and the scenario's id and name there.
    public let slug, scenario, name: String
    public let wave: Int?
    public var id: String { "\(slug)|\(scenario)" }
    public var code: String { name.components(separatedBy: " - ")[0] }
    public init(slug: String, scenario: String, name: String, wave: Int?) { (self.slug, self.scenario, self.name, self.wave) = (slug, scenario, name, wave) }
}

/// What is known of one world.
public struct Explored: Codable, Sendable, Equatable, Identifiable {
    /// Something that was written down. `site` and `path` are empty for a summary of the whole.
    public struct Note: Codable, Sendable, Equatable, Identifiable {
        public var id = UUID(), date: Date
        public let by, site, path, text: String
        public init(date: Date = .now, by: String, site: String = "", path: String = "", text: String) { (self.date, self.by, self.site, self.path, self.text) = (date, by, site, path, text) }
    }
    /// A page as it was when everything was read.
    public struct Page: Codable, Sendable, Equatable {
        public let site, path, title, text: String
        public init(site: String, path: String, title: String, text: String) { (self.site, self.path, self.title, self.text) = (site, path, title, text) }
    }

    public var id = UUID()
    /// The scenarios that have this world.
    public var spots: [WorldSpot]
    public var sites: [String]
    /// What it is told by. See `WorldMark`.
    public var mark: [String]
    /// Newest first.
    public var notes: [Note] = []
    public var pages: [Page] = []
    /// When `pages` were read.
    public var read: Date?

    /// All of it as one text, for copying.
    public var wholeText: String { pages.map { "## \($0.site), \($0.path)\n\n\($0.text)" }.joined(separator: "\n\n") }

    public struct Hit: Sendable, Equatable { public let page: Page; public let line: String }
    /// The lines that have all these words. Pages that have them all, but on different lines, come after with the first such line.
    public func find(_ words: String, most: Int = 60) -> [Hit] {
        let wanted = words.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !wanted.isEmpty else { return [] }
        func has(_ text: String, _ word: String) -> Bool { text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        var close: [Hit] = [], far: [Hit] = []
        for page in pages where wanted.allSatisfy({ has(page.text, $0) || has(page.title, $0) }) {
            let lines = page.text.components(separatedBy: "\n"), whole = lines.filter { line in wanted.allSatisfy { has(line, $0) } }
            if whole.isEmpty { far.append(Hit(page: page, line: lines.first { line in wanted.contains { has(line, $0) } } ?? page.title)) }
            close += whole.map { Hit(page: page, line: $0) }
        }
        return Array((close + far).prefix(most))
    }
}

/// What a world is told by: its sites, and for each the words, the title and the links of its first page.
public enum WorldMark {
    /// Numbers are left out, as counts and times differ between two copies of one world.
    public static func of(_ pages: [(site: String, page: WorldPage)]) -> [String] {
        func words(_ text: String) -> [String] { text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count >= 4 } }
        var marks: Set<String> = []
        for (site, page) in pages {
            let site = site.lowercased()
            marks.insert("s|\(site)")
            for word in words(page.title) + words(page.text).prefix(600) { marks.insert("w|\(site)|\(word)") }
            for link in page.links { marks.insert("l|\(site)|\(link.path.split(separator: "?")[0].replacing(/\d+/, with: "#").prefix(60))") }
        }
        return marks.sorted()
    }

    /// The same sites, and at least seven in ten of the words and links on each first page. The buttons that every site of a kind has
    /// make up less than that. A world whose pages could not be read is like no other.
    public static func alike(_ one: [String], _ other: [String]) -> Bool {
        func bySite(_ marks: [String]) -> [String: Set<String>] {
            Dictionary(grouping: marks) { String($0.split(separator: "|", maxSplits: 2)[1]) }.mapValues(Set.init)
        }
        let (a, b) = (bySite(one), bySite(other))
        guard !a.isEmpty, Set(a.keys) == Set(b.keys), a.values.reduce(0, { $0 + $1.count }) >= 12 else { return false }
        return a.allSatisfy { site, marks in Double(marks.intersection(b[site]!).count) >= 0.7 * Double(marks.union(b[site]!).count) }
    }
}

public struct ExploredList: Codable, Sendable, Equatable {
    public private(set) var worlds: [Explored] = []
    public init() {}

    /// What belongs to any of these scenarios, the newest first.
    public func of(_ slug: String, _ scenarios: Set<String>) -> [Explored] {
        worlds.filter { $0.spots.contains { $0.slug == slug && scenarios.contains($0.scenario) } }
            .sorted { ($0.notes.first?.date ?? $0.read ?? .distantPast) > ($1.notes.first?.date ?? $1.read ?? .distantPast) }
    }

    /// The place for this scenario's world as it is now. Another scenario's is shared only when the two are alike. What was found when
    /// this scenario still shared a world that it is no longer like stays where it is.
    private mutating func place(_ spot: WorldSpot, _ sites: [String], _ mark: [String]) -> Int {
        let own = worlds.lastIndex { $0.spots.contains { $0.id == spot.id } && (mark.isEmpty || WorldMark.alike($0.mark, mark)) }
        if let at = own ?? worlds.lastIndex(where: { $0.spots.contains { $0.slug == spot.slug } && WorldMark.alike($0.mark, mark) }) ?? worlds.lastIndex(where: { $0.spots.map(\.id) == [spot.id] }) {
            if !worlds[at].spots.contains(where: { $0.id == spot.id }) { worlds[at].spots.append(spot) }
            if !mark.isEmpty { (worlds[at].sites, worlds[at].mark) = (sites, mark) }
            return at
        }
        worlds.append(Explored(spots: [spot], sites: sites, mark: mark))
        return worlds.count - 1
    }

    public mutating func keep(_ note: Explored.Note, for spot: WorldSpot, sites: [String], mark: [String]) {
        worlds[place(spot, sites, mark)].notes.insert(note, at: 0)
    }
    /// Pages of the sites that were read now take the place of those from before; the other sites keep theirs. `isWhole` is false for
    /// a reading that ended early: then only the same pages are replaced, and the ones it did not come to stay.
    public mutating func keep(_ pages: [Explored.Page], isWhole: Bool = true, for spot: WorldSpot, sites: [String], mark: [String], now: Date = .now) {
        guard !pages.isEmpty else { return }
        func key(_ page: Explored.Page) -> [String] { isWhole ? [page.site] : [page.site, page.path] }
        let at = place(spot, sites, mark), new = Set(pages.map(key))
        worlds[at].pages = worlds[at].pages.filter { !new.contains(key($0)) } + pages
        worlds[at].read = now
    }

    public mutating func remove(note: UUID) {
        for at in worlds.indices { worlds[at].notes.removeAll { $0.id == note } }
        tidy()
    }
    public mutating func removePages(of world: UUID) {
        for at in worlds.indices where worlds[at].id == world { (worlds[at].pages, worlds[at].read) = ([], nil) }
        tidy()
    }
    /// Another scenario that has the same world keeps what was found.
    public mutating func forget(_ slug: String, _ scenarios: Set<String>) {
        for at in worlds.indices { worlds[at].spots.removeAll { $0.slug == slug && scenarios.contains($0.scenario) } }
        tidy()
    }
    /// How much `forget` would delete for good.
    public func only(_ slug: String, _ scenarios: Set<String>) -> (notes: Int, pages: Int) {
        let gone = worlds.filter { $0.spots.allSatisfy { $0.slug == slug && scenarios.contains($0.scenario) } }
        return (gone.reduce(0) { $0 + $1.notes.count }, gone.reduce(0) { $0 + $1.pages.count })
    }
    private mutating func tidy() { worlds.removeAll { $0.spots.isEmpty || $0.notes.isEmpty && $0.pages.isEmpty } }
}

public struct ExploredStore: Sendable {
    public let folder: URL
    public var file: URL { folder.appending(path: "explored.json") }
    public init(folder: URL) { self.folder = folder }

    /// Empty when there is no file. Throws when there is one that cannot be read.
    public func read() throws -> ExploredList {
        guard FileManager.default.fileExists(atPath: file.path) else { return ExploredList() }
        return try JSONDecoder().decode(ExploredList.self, from: Data(contentsOf: file))
    }
    /// `settingAside` keeps a file that could not be read under another name, which is given back, and never writes over it.
    @discardableResult public func write(_ list: ExploredList, settingAside: Bool = false) throws -> String? {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(list)
        var aside: String?
        if settingAside, FileManager.default.fileExists(atPath: file.path) {
            let name = "explored-unreadable-\(Int(Date.now.timeIntervalSince1970))-\(UUID().uuidString.prefix(4)).json"
            try FileManager.default.moveItem(at: file, to: folder.appending(path: name))
            aside = name
        }
        try data.write(to: file, options: .atomic)
        return aside
    }
}
