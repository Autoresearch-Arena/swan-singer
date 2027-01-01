// Author: Claude Opus 5.6, on behalf of Mark Barney
//         A compiler warning mended by Claude Opus 5.6, on behalf of Mark Barney
// Date: 29-December-2026, changed 1-January-2027
// PURPOSE: A scenario whose key on the Arena is only words goes by its short code, the first letter of each word: "FTD" for
//          "feed-the-ducks". arena-page.js gives out codes and takes them, so the key and the title stay on the page. Here is the
//          same rule for saved results, and what brings files of an earlier version over to codes, once.
// SRP/DRY check: Pass - naming only. The page's side of the rule is `codeOf` in arena-page.js; who reads which file is unchanged.
import Foundation

public enum ShortCode {
    /// Two or more words in small letters with hyphens between them. "wb1s2-the-pond" has a digit and is not one.
    public static func isWords(_ key: String) -> Bool { key.wholeMatch(of: /[a-z]+(?:-[a-z]+)+/) != nil }
    /// The code of such a key. Anything else comes back as it was.
    public static func of(_ key: String) -> String {
        isWords(key) ? key.split(separator: "-").compactMap(\.first).map(String.init).joined().uppercased() : key
    }
    /// The name has a code of its own in front, such as "WB1S2 - The pond" or "T1".
    static func leads(_ name: String) -> Bool { name.prefixMatch(of: /[A-Za-z]{1,4}[0-9]+(?:[Ss][0-9]+)?\s*(?:[-–—:]|$)/) != nil }
    /// A criterion's name with the code where the words of the key stand in it.
    static func inside(_ name: String, _ key: String) -> String {
        guard isWords(key), let words = try? Regex(key.replacing("-", with: "[ _-]")).ignoresCase() else { return name }
        return name.replacing(words, with: of(key))
    }
    /// What a scenario is called, from its key and its title.
    static func name(_ key: String, _ title: String) -> String { isWords(key) && !leads(title) ? of(key) : title }
}

/// Files and settings of an earlier version have the long keys and titles. This puts the codes in their place, so that what was
/// kept is found again. It runs before anything else reads them.
public struct LongNames {
    /// The code by the long name in small letters.
    private var codes: [String: String] = [:]
    private var inside: NSRegularExpression?
    private var seen: [String: String] = [:]

    public static let home = URL.applicationSupportDirectory.appending(path: "Swan Singer")
    private static let done = "scenariosHaveCodes"

    /// Does nothing once it was done. When something fails it is tried again at the next start.
    public static func moveOnce(in folder: URL = home, settings: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier) {
        guard !settings.bool(forKey: done) else { return }
        do {
            var names = LongNames()
            try names.learn(in: folder)
            if !names.codes.isEmpty { try names.move(in: folder, settings, domain) }
            settings.set(true, forKey: done)
        } catch { NSLog("Swan Singer could not bring its files over to short codes: \(error.localizedDescription)") }
    }

    // MARK: Which names there are

    private mutating func learn(in folder: URL) throws {
        var slugs: Set<String> = []
        // The Dossier has the key and the title of every scenario whose brief was read.
        let dossier = folder.appending(path: "dossier.json")
        if let data = try? Data(contentsOf: dossier) {
            let worlds = try Dossier.read(data)
            slugs = Set(worlds.map(\.slug))
            for (_, some) in Dictionary(grouping: worlds, by: \.slug) {
                let scenes = some.flatMap(\.scenes).filter { ShortCode.isWords($0.id) }
                for (code, same) in Dictionary(grouping: scenes, by: { ShortCode.of($0.id) }) {
                    // As in arena-page.js: when two have one code, the second by the alphabet gets a 2 behind it.
                    for (number, key) in Set(same.map(\.id)).sorted().enumerated() {
                        let own = number == 0 ? code : "\(code)\(number + 1)"
                        codes[key] = own
                        // An older scenario can have no title.
                        for scene in same where scene.id == key && !scene.name.isEmpty && !ShortCode.leads(scene.name) { codes[scene.name.lowercased()] = own }
                    }
                }
            }
        }
        // And the workbench those of results that were saved elsewhere.
        try Self.workbench(in: folder) { db in
            for (key, title) in try db.rows("SELECT code, title FROM scenarios", read: { ($0.text(0), $0.text(1)) }) where ShortCode.isWords(key) {
                let code = codes[key] ?? ShortCode.of(key)
                codes[key] = code
                if !title.isEmpty, !ShortCode.leads(title), codes[title.lowercased()] == nil { codes[title.lowercased()] = code }
            }
        }
        for slug in slugs { codes[slug] = nil }
        codes[""] = nil
        let words = codes.keys.filter(ShortCode.isWords).sorted { $0.count > $1.count }.map { $0.replacing("-", with: "[ _-]") }
        inside = words.isEmpty ? nil : try NSRegularExpression(pattern: "\\b(?:\(words.joined(separator: "|")))\\b", options: .caseInsensitive)
    }

    // MARK: Putting the codes in

    private mutating func move(in folder: URL, _ settings: UserDefaults, _ domain: String?) throws {
        let files = FileManager.default, forms = folder.appending(path: "Forms")
        // The Dossier last: the names come from it, so until then all of this can be done again.
        let all = ["attempts", "tries", "chats", "explored", "library"].map { folder.appending(path: "\($0).json") }
            + ((try? files.contentsOfDirectory(at: forms, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }
        for file in all { try move(file) }
        try Self.workbench(in: folder) { try move($0) }
        for (key, value) in domain.flatMap({ settings.persistentDomain(forName: $0) }) ?? [:] {
            if let new = coded(value) { settings.set(new, forKey: key) }
        }
        try move(folder.appending(path: "dossier.json"))
    }

    /// A file that is not there or cannot be read is left to whoever reads it.
    private mutating func move(_ file: URL) throws {
        guard let data = try? Data(contentsOf: file), let new = coded(data) as? Data else { return }
        try new.write(to: file, options: .atomic)
    }

    /// The same value with codes, or nil when there is nothing to change in it.
    private mutating func coded(_ value: Any, under key: String = "") -> Any? {
        switch value {
        case let text as String:
            return coded(text, under: key)
        case let data as Data:
            guard let whole = try? JSONSerialization.jsonObject(with: data), let new = coded(whole) else { return nil }
            return try? JSONSerialization.data(withJSONObject: new)
        case let list as [Any]:
            var changed = false
            let new = list.map { one in if let other = coded(one, under: key) { changed = true; return other } else { return one } }
            return changed ? new : nil
        case let table as [String: Any]:
            var changed = false, new: [String: Any] = [:]
            for (name, one) in table {
                let other = coded(one, under: name), called = coded(name, under: Self.mark)
                if other != nil || called != nil { changed = true }
                new[called ?? name] = other ?? one
            }
            return changed ? new : nil
        default: return nil
        }
    }

    /// What a table's own keys count as: chats and drafts are kept under marks made of names, such as "made-up|feed-the-ducks".
    private static let mark = "|"
    /// The only places where a scenario's key or title stands by itself. A note, an answer or an idea is never touched.
    private static let places: Set = ["scenario", "title", "name", "id", "code", "goal", mark]
    /// A criterion or a title can have the words of the key inside it.
    private mutating func coded(_ text: String, under key: String) -> String? {
        guard Self.places.contains(key), !text.isEmpty, text.utf8.count < 400 else { return nil }
        if let known = seen["\(key)\n\(text)"] { return known == text ? nil : known }
        var new = codes[text.lowercased()] ?? text
        if key == Self.mark, new.contains("|") {
            new = new.components(separatedBy: "|").map { codes[$0.lowercased()] ?? $0 }.joined(separator: "|")
        }
        if ["name", "title"].contains(key), new == text, text.utf8.count < 120, let inside {
            for found in inside.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let place = Range(found.range, in: new) else { continue }
                let words = new[place].lowercased().replacing(/[ _]/, with: "-")
                if let code = codes[words] { new.replaceSubrange(place, with: code) }
            }
        }
        seen["\(key)\n\(text)"] = new
        return new == text ? nil : new
    }

    // MARK: The workbench

    private static func workbench(in folder: URL, _ work: (Database) throws -> Void) throws {
        let file = folder.appending(path: "workbench.db")
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let db = try Database(file, readOnly: false, trouble: "The workbench could not be used")
        // One that is damaged is set aside by WorkbenchStore, which starts a new one.
        guard (try? db.rows("SELECT 1 FROM scenarios LIMIT 1", read: { _ in })) != nil else { return }
        try work(db)
    }

    /// Submissions go to the scenario's code. Their ids are made from it too, and WorkbenchStore's own way of renewing a file gives
    /// them new ones, with all that was filed: it looks at every attempt once more when the mark for that is gone.
    private func move(_ db: Database) throws {
        let tables = Set(try db.rows("SELECT name FROM sqlite_master WHERE type = 'table'") { $0.text(0) })
        let old = try db.rows("SELECT id, challenge, code FROM scenarios") { ($0.text(0), $0.text(1), $0.text(2)) }.filter { codes[$0.2.lowercased()] != nil }
        guard !old.isEmpty else { return }
        try db.transaction {
            for (id, challenge, name) in old {
                guard let code = codes[name.lowercased()] else { continue }
                let new = ScenarioRef(challenge: challenge, code: code).id
                try db.run("DELETE FROM scenarios WHERE id = ?", [.text(id)])
                try db.run("INSERT OR REPLACE INTO scenarios(id, challenge, code, title) VALUES(?, ?, ?, ?)", [.text(new), .text(challenge), .text(code), .text(code)])
                for table in ["submissions", "marker_reads"] where tables.contains(table) {
                    try db.run("UPDATE \(table) SET code = ? WHERE challenge = ? AND code = ?", [.text(code), .text(challenge), .text(name)])
                }
                for (table, column) in [("filings", "term"), ("filings", "subject"), ("note_links", "target")] where tables.contains(table) {
                    try db.run("UPDATE OR IGNORE \(table) SET \(column) = ? WHERE \(column) = ?", [.text(new), .text(id)])
                }
            }
            try db.script("DROP TABLE IF EXISTS renewed")
        }
    }
}
