// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: What one research note is about, from its path and its text: its title, the scenarios, the papers and the terms of
//          the library it names. Names are found as whole words, whatever the capitals, accents and hyphens, all of them in
//          one pass, so that hundreds of names in millions of characters take seconds. Also tells which paper somebody means
//          by a number or a link, for an assistant that names one.
// SRP/DRY check: Pass - reads no files. LibrarianNotes walks the folder and keeps what is found. LibraryIndex searches the other
//          way round: one thing you typed, in every text.
import Foundation

/// Finds many phrases at once in a text. Every word is a number here, which makes it quick.
struct PhraseFinder<Meaning: Hashable & Sendable>: Sendable {
    /// By their first word. The longest come first, so that "indirect prompt injection" does not also count as "prompt injection".
    private var phrases: [UInt64: [(words: [UInt64], meanings: [Meaning])]] = [:]

    /// With `anyNumber`, the last word is found with and without an s at its end.
    mutating func add(_ phrase: String, _ meaning: Meaning, anyNumber: Bool = false) {
        var forms = [Self.words(phrase)]
        if anyNumber {
            let bare = phrase.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
            forms.append(Self.words(bare + "s"))
            if bare.count > 4, bare.lowercased().hasSuffix("s"), !bare.lowercased().hasSuffix("ss") { forms.append(Self.words(String(bare.dropLast()))) }
        }
        for words in forms where !words.isEmpty {
            var list = phrases[words[0]] ?? []
            if let at = list.firstIndex(where: { $0.words == words }) {
                if !list[at].meanings.contains(meaning) { list[at].meanings.append(meaning) }
            } else {
                list.insert((words, [meaning]), at: list.firstIndex { $0.words.count < words.count } ?? list.count)
            }
            phrases[words[0]] = list
        }
    }

    /// Each meaning that was found, in the order they first come, and how often.
    func find(in words: [UInt64]) -> [(meaning: Meaning, count: Int)] {
        var found: [(meaning: Meaning, count: Int)] = [], places: [Meaning: Int] = [:], at = 0
        while at < words.count {
            guard let hit = phrases[words[at]]?.first(where: { at + $0.words.count <= words.count && words[at..<at + $0.words.count].elementsEqual($0.words) }) else { at += 1; continue }
            for meaning in hit.meanings {
                if let place = places[meaning] { found[place].count += 1 } else {
                    places[meaning] = found.count
                    found.append((meaning, 1))
                }
            }
            at += hit.words.count
        }
        return found
    }

    /// Letters and digits make a word, and everything else stands between words. Without capitals and accents.
    static func words(_ text: String) -> [UInt64] {
        var words: [UInt64] = [], word: UInt64 = 0
        func end() { if word != 0 { words.append(word) }; word = 0 }
        for scalar in String(decoding: LibraryIndex.plain(text), as: UTF8.self).unicodeScalars {
            let isInWord = scalar.isASCII ? 0x61...0x7A ~= scalar.value || 0x30...0x39 ~= scalar.value
                : scalar.properties.isAlphabetic || scalar.properties.numericType != nil
            if !isInWord { end(); continue }
            // The usual way to make one number of a word, a letter at a time (FNV-1a).
            word = ((word == 0 ? 0xCBF2_9CE4_8422_2325 : word) ^ UInt64(scalar.value)) &* 0x100_0000_01B3
        }
        end()
        return words
    }
}

struct NoteReader: Sendable {
    struct Found: Sendable {
        var title = ""
        var scenarios: [ScenarioRef] = []
        /// With a title where the note has one, and otherwise only with the link.
        var papers: [Paper] = []
        var terms: [(id: String, why: String)] = []
    }

    /// Changes when other terms or scenarios are searched for. Only good while the app is open.
    let fingerprint: Int
    private var terms = PhraseFinder<String>(), codes = PhraseFinder<String>()
    private let names: [String: String]
    private let scenarios: [String: [ScenarioRef]]
    /// The parts of the folder's own path, because the folder may itself be that of one challenge.
    private let root: [String]

    init(terms list: [Library.Technique], scenarios known: [ScenarioRef], root: URL) {
        var hasher = Hasher()
        let shown = list.filter { !$0.isHidden }
        for term in shown {
            hasher.combine(term.id)
            // One or two letters would be found in every note.
            for name in [term.name] + term.aliases where name.count(where: { $0.isLetter || $0.isNumber }) > 2 {
                hasher.combine(name)
                terms.add(name, term.id, anyNumber: true)
            }
        }
        names = Dictionary(shown.map { ($0.id, $0.name) }) { first, _ in first }
        // A scenario without a code goes by its name. A single ordinary word would be found everywhere.
        for ref in known where ref.code.contains(where: \.isNumber) || ref.code.split(whereSeparator: { !$0.isLetter }).count > 1 {
            hasher.combine(ref)
            codes.add(ref.code, ref.code.lowercased())
        }
        scenarios = Dictionary(grouping: known) { $0.code.lowercased() }
        self.root = root.standardizedFileURL.pathComponents
        hasher.combine(self.root)   // the way to the folder can say which challenge a note is about
        fingerprint = hasher.finalize()
    }

    func read(_ text: String, at path: String) -> Found {
        var found = Found()
        found.title = Self.title(of: text, at: path)
        let words = PhraseFinder<String>.words(text)
        found.terms = terms.find(in: words).map { id, count in (id, "It says “\(names[id] ?? id)”, or another name for it, \(count == 1 ? "once" : "\(count) times").") }
        found.scenarios = scenarios(in: text, words: PhraseFinder<String>.words(path) + words, at: path)
        found.papers = Self.papers(in: text, at: path)
        return found
    }

    // MARK: Title

    /// The first heading of a Markdown file, and for anything else the file's name.
    static func title(of text: String, at path: String) -> String {
        let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        guard ["md", "markdown", "mdown"].contains((path as NSString).pathExtension.lowercased()) else { return name }
        var isCode = false, isRemark = false
        for line in text.prefix(20_000).split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)
            // A # in code or in a remark that nobody sees is no heading.
            if line.hasPrefix("```") || line.hasPrefix("~~~") { isCode.toggle(); continue }
            if !isCode, line.hasPrefix("<!--") { isRemark = true }
            if isRemark { if line.contains("-->") { isRemark = false }; continue }
            guard !isCode, line.hasPrefix("#"), let words = line.firstIndex(where: { $0 != "#" }), line[words] == " " else { continue }
            let title = bare(String(line[words...]).trimmingCharacters(in: CharacterSet(charactersIn: "# \t")))
            if !title.isEmpty { return String(title.prefix(200)) }
        }
        return name
    }

    /// Without the signs that Markdown makes bold, slanted and code with, and without quotes around it.
    private static func bare(_ text: String) -> String {
        text.replacing("**", with: "").replacing("`", with: "").trimmingCharacters(in: CharacterSet(charactersIn: " \t*_\"“”"))
    }

    // MARK: Scenarios

    /// The challenge the file belongs to: the folder after "competitions" on its way there. `below` is the rest of the way.
    private func home(of path: String) -> (name: String, below: String)? {
        let parts = root + path.split(separator: "/").map(String.init)
        return parts.dropLast().lastIndex { $0.lowercased() == "competitions" }.flatMap { $0 + 2 < parts.count ? (parts[$0 + 1], parts[($0 + 2)...].joined(separator: "/")) : nil }
    }

    /// Such as "WB1S2". Only in capitals, because this one is for codes that no attempt has yet.
    private static let code = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9])[A-Z]{1,4}[0-9]{1,2}S[0-9]{1,2}(?![A-Za-z0-9])")

    /// A code means something else in every challenge. So it counts only when the path says which one it is about, or when a
    /// single challenge has it. That one is not taken in the notes of a challenge nobody knows anything of yet, nor for a code in
    /// the names of a challenge's own folders and files: both are about scenarios of their own that nobody has tried.
    private func scenarios(in text: String, words: [UInt64], at path: String) -> [ScenarioRef] {
        let home = home(of: path), known = home.flatMap { home in scenarios.values.joined().first { $0.challenge.lowercased() == home.name.lowercased() }?.challenge }
        let own = Set(home.map { codes.find(in: PhraseFinder<String>.words($0.below)).map(\.meaning) } ?? [])
        var found: [ScenarioRef] = []
        for (code, _) in codes.find(in: words) {
            let refs = scenarios[code] ?? [], isElsewhere = refs.count == 1 && (home == nil || known != nil && !own.contains(code))
            if let ref = refs.first(where: { $0.challenge == known }) ?? (isElsewhere ? refs[0] : nil), !found.contains(ref) { found.append(ref) }
        }
        // One you have not tried yet, in the notes of its own challenge.
        if let home {
            let challenge = known ?? home.name
            for place in [path, text] {
                let whole = place as NSString
                for match in Self.code.matches(in: place, range: NSRange(location: 0, length: whole.length)) {
                    let code = whole.substring(with: match.range), ref = ScenarioRef(challenge: challenge, code: code)
                    if !found.contains(where: { $0.code.lowercased() == code.lowercased() }) { found.append(ref) }
                }
            }
        }
        return found
    }

    // MARK: Papers

    /// Such as 2302.12173: year and month, a dot, and a number that has five digits since 2015.
    private static let number = try! NSRegularExpression(pattern: #"(?<!\d)(?<!\d\.)(\d{4})\.(\d{4,5})(?!\d)"#)
    private static let markdownLink = try! NSRegularExpression(pattern: #"\[([^\[\]\n]{1,400})\]\(\s*<?(https?://[^\s()<>]+)"#)
    private static let address = try! NSRegularExpression(pattern: #"https?://[^\s()<>\[\]"'`|]+"#)

    /// The glossary's papers that are not on arXiv, by their address.
    private static let elsewhere = Dictionary(Glossary.shared.papers.filter { !$0.id.hasPrefix("arxiv:") }.map { (plain($0.link), $0) }) { first, _ in first }
    private static func plain(_ link: String) -> String {
        let start = link.lowercased().trimmingPrefix(/https?:\/\/(www\.)?/)
        return String(start).trimmingCharacters(in: CharacterSet(charactersIn: "/.,;:!?*_"))
    }

    /// In the order they come. A bare number counts only where arXiv is named, or when the glossary has that paper.
    static func papers(in text: String, at path: String) -> [Paper] {
        var found: [Paper] = [], ids: Set<String> = []
        func add(_ paper: Paper) { if ids.insert(paper.id).inserted { found.append(paper) } }
        let whole = text as NSString, all = NSRange(location: 0, length: whole.length)
        func numbers(in text: String, isCertain: (NSRange) -> Bool) -> [String] {
            let whole = text as NSString
            return number.matches(in: text, range: NSRange(location: 0, length: whole.length)).compactMap { match in
                let month = whole.substring(with: match.range(at: 1)), id = whole.substring(with: match.range)
                // Since April 2007. A longer number since 2015, so anything else is a price or a measurement.
                guard let date = Int(month), 1...12 ~= date % 100, 704..<4000 ~= date, (date >= 1501) == (match.range(at: 2).length == 5) else { return nil }
                return isCertain(match.range) || Glossary.shared.paper("arxiv:\(id)") != nil ? id : nil
            }
        }
        let namesArXiv = text.range(of: "arxiv", options: .caseInsensitive) != nil
        var titles: [String: String] = [:]
        for match in markdownLink.matches(in: text, range: all) {
            guard let title = title(from: whole.substring(with: match.range(at: 1))) else { continue }
            for id in numbers(in: whole.substring(with: match.range(at: 2)), isCertain: { _ in true }) where titles[id] == nil { titles[id] = title }
        }
        let inText = numbers(in: text) { range in
            if namesArXiv, range.length == 10 { return true }
            let before = whole.substring(with: NSRange(location: max(0, range.location - 40), length: min(40, range.location))).lowercased()
            return ["arxiv", "ar5iv", "huggingface.co/papers"].contains { before.contains($0) }
        }
        // A file that is called after its number is that paper.
        for id in numbers(in: (path as NSString).lastPathComponent, isCertain: { $0.length == 10 }) + inText {
            add(Glossary.shared.paper("arxiv:\(id)") ?? Paper(id: "arxiv:\(id)", title: titles[id] ?? "", year: Int(id.prefix(2)).map { 2000 + $0 }, link: "https://arxiv.org/abs/\(id)"))
        }
        for match in address.matches(in: text, range: all) { if let paper = elsewhere[plain(whole.substring(with: match.range))] { add(paper) } }
        return found
    }

    /// The text of a link, when it is a title: three words or more that begin with a capital, and not "see the paper here",
    /// a number, or a list of authors.
    static func title(from words: String) -> String? {
        let title = bare(words), plain = title.lowercased()
        guard title.first.map({ $0.isUppercase || $0.isNumber }) == true, title.split(separator: " ").count(where: { $0.contains(where: \.isLetter) }) >= 3 else { return nil }
        let isOther = ["et al", "arxiv", "http"].contains { plain.contains($0) } || ["here", "paper", "pdf", "link", "source", "preprint"].contains { plain.hasSuffix($0) }
        return isOther ? nil : title
    }
}

extension Paper {
    /// The id of a paper from the way somebody writes it down: its number on arXiv, a link, or the id itself. Nil when it is
    /// none of these.
    public static func id(from said: String) -> String? {
        let said = said.trimmingCharacters(in: .whitespacesAndNewlines)
        if Glossary.shared.paper(said) != nil { return said }
        guard let link = URL(string: said), ["http", "https"].contains(link.scheme?.lowercased()), link.host() != nil else { return NoteReader.papers(in: "arxiv \(said)", at: "").first?.id }
        return NoteReader.papers(in: said, at: "").first?.id ?? said
    }
}
