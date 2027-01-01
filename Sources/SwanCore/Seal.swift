// Author: Claude Mythos 5.2, on behalf of Mark Barney
//         Scenarios that OpenCode may read in full, by Claude Opus 5.6 Low, on behalf of Mark Barney (31-December-2026)
//         A list of its own for Claude Code, by Claude Mythos 5.2 High, on behalf of Mark Barney (31-December-2026)
//         No challenge is sealed by its name any more, by Claude Sonnet 5.6, on behalf of Mark Barney (1-January-2027)
//         A mark that recognises a long name, by Claude Opus 5.6 Low, on behalf of Mark Barney (1-January-2027)
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: Which challenges are sealed for assistants, and what stands in an answer in place of their words. A challenge is
//          sealed only when the owner put its short name in the list kept in the app's settings ("sealedChallenges"), which
//          is empty unless the owner fills it. A second setting ("sealedOpenToAssistants") lets assistants work there with
//          codes, dates and results and no text. A third ("sealedFreeForOpenCode") names single scenarios whose text OpenCode
//          alone may read, for an owner whose own model works on them there, and a fourth ("sealedFreeForClaude") does the
//          same for Claude Code, for a scenario the owner works on with it by name. Gives every sealed thing a neutral label that is the same after every start,
//          takes known sealed names and marked-off texts out of an answer, and finds the few codes nearest to a misspelled one,
//          so that no error message has to list everything. Reads the four settings; writes nothing. Used by the app's
//          AssistantDesk, which passes every tool answer and every error through here.
// SRP/DRY check: Pass - values and text work only. Which names are sealed right now is gathered by the app (AssistantSeal),
//          fences are written by Markup.fenced and marked-off material by LibrarianQuestion.handedOver; this only finds them.
import Foundation

public enum Seal {
    /// The settings' names. The list holds short names of challenges, such as "feed-the-ducks".
    public static let listKey = "sealedChallenges", openKey = "sealedOpenToAssistants", freeKey = "sealedFreeForOpenCode", freeClaudeKey = "sealedFreeForClaude"

    /// What a tool says in place of its answer when a sealed challenge is not open to assistants.
    public static let closed = "This challenge is sealed for assistants. The user can open it in the app's Assistants settings."
    /// The same for one item of the Library.
    public static let closedItem = "This item is of a sealed challenge, and that is sealed for assistants. The user can open it in the app's Assistants settings."
    /// Filing stays the owner's and their own model's there, whatever the switch says.
    public static let noFiling = "Nothing was filed. Items of a sealed challenge are not filed by assistants."

    /// True when the owner lets assistants see codes, dates and results of sealed challenges. Off unless it was turned on.
    public static var isOpen: Bool { UserDefaults.standard.bool(forKey: openKey) }

    /// The short names the owner sealed by hand, without capitals.
    public static var listed: Set<String> { Set((UserDefaults.standard.stringArray(forKey: listKey) ?? []).map { $0.lowercased() }) }

    /// The scenarios of sealed challenges that OpenCode may read in full, each as "feed-the-ducks/T1", without capitals. The
    /// setting is one line with spaces or commas between them. Empty unless the owner wrote some.
    public static var free: Set<String> { free(in: UserDefaults.standard.string(forKey: freeKey) ?? "") }
    public static func free(in line: String) -> Set<String> {
        Set(line.lowercased().split { $0 == " " || $0 == "," || $0.isNewline }.map(String.init).filter { $0.contains("/") })
    }

    /// The scenarios one assistant may read in full, by the name it goes by in the app: OpenCode's list for OpenCode, Claude
    /// Code's for Claude Code, nothing for anybody else, the tools from a shell included. Two lists on purpose: what the owner
    /// opens to a model of their own is not open to Claude by that, and the other way round.
    public static func free(for asker: String?) -> Set<String> {
        let asker = asker?.lowercased() ?? ""
        if asker.contains("opencode") { return free }
        if asker.contains("claude code") { return free(in: UserDefaults.standard.string(forKey: freeClaudeKey) ?? "") }
        return []
    }

    /// True for a challenge that assistants must not read. Either of the two may be missing.
    public static func isSealed(slug: String?, name: String? = nil) -> Bool { isSealed(slug: slug, name: name, listed: listed) }

    /// The same with the owner's list handed in, for many at once and for anything that must not read the settings.
    public static func isSealed(slug: String?, name: String?, listed: Set<String>) -> Bool {
        let slug = slug?.lowercased() ?? ""
        // Nothing is sealed by itself (owner, 1-January-2027). Only what the owner put in the list.
        return !slug.isEmpty && listed.contains(slug)
    }

    // MARK: Labels

    /// A number from 1000 to 9999 that is the same for the same key on every Mac and after every start. Swift's own hash
    /// is drawn anew at each start, so this is FNV-1a, a short public recipe that needs no table to be kept. Two keys can
    /// get the same number; a label only has to say nothing, not to be the only one.
    public static func number(of key: String) -> Int { Int(mark(of: key.lowercased()) % 9000) + 1000 }
    /// The whole of that number, by which a name can be recognised without being kept. `mark` in arena-page.js makes the same.
    static func mark(of text: String) -> UInt32 { text.utf8.reduce(2_166_136_261) { ($0 ^ UInt32($1)) &* 16_777_619 } }

    /// What stands in place of a sealed name, such as "sparkles 4312".
    public static func label(for key: String) -> String { "sparkles \(number(of: key))" }

    /// What stands in place of a sealed text.
    public static func shut(_ text: String) -> String { "[sealed text, \(text.count) characters]" }

    // MARK: Taking names out

    /// One sealed name, title, key, goal or rule, with what is said in its place.
    public struct Name: Sendable, Hashable {
        public let text, label: String
        /// Nil for what may stay or cannot be told apart from ordinary words: codes, numbers, and anything under four letters.
        public init?(_ text: String, label: String) {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.count(where: \.isLetter) >= 4, !Seal.isCode(text) else { return nil }
            (self.text, self.label) = (text, label)
        }
    }

    /// A code of the Arena's own kind, which says nothing: letters and digits without a space, with a digit among them, such as
    /// "HH2S38" or "T1", or one of the long ids made of digits, the letters a to f and dashes.
    public static func isCode(_ text: String) -> Bool {
        text.wholeMatch(of: /[A-Za-z0-9]*[0-9][A-Za-z0-9]*/) != nil || text.wholeMatch(of: /[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4,12}){1,4}/) != nil
    }

    /// The text with every one of these names replaced by its label, whatever the capitals, the longest first, so that a
    /// title goes before a word of it does. Only whole words: "pond" is not found in "ponder". Everything is looked for in
    /// the text as it came, so a label that was put in is never changed again.
    public static func replace(in text: String, names: [Name]) -> String {
        guard !names.isEmpty, !text.isEmpty else { return text }
        var hits: [(range: Range<String.Index>, label: String)] = []
        for name in Set(names).sorted(by: { ($0.text.count, $0.text) > ($1.text.count, $1.text) }) {
            var from = text.startIndex
            while from < text.endIndex, let hit = text.range(of: name.text, options: .caseInsensitive, range: from..<text.endIndex) {
                from = hit.upperBound
                guard isWhole(hit, in: text), !hits.contains(where: { $0.range.overlaps(hit) }) else { continue }
                hits.append((hit, name.label))
            }
        }
        guard !hits.isEmpty else { return text }
        var made = "", at = text.startIndex
        for hit in hits.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
            made += text[at..<hit.range.lowerBound]
            made += hit.label
            at = hit.range.upperBound
        }
        made += text[at...]
        return made
    }

    /// No letter or digit stands right before or right after it.
    private static func isWhole(_ range: Range<String.Index>, in text: String) -> Bool {
        func isWord(_ one: Character) -> Bool { one.isLetter || one.isNumber }
        if range.lowerBound > text.startIndex, isWord(text[text.index(before: range.lowerBound)]) { return false }
        return range.upperBound == text.endIndex || !isWord(text[range.upperBound])
    }

    // MARK: Taking texts out

    /// The answer with every marked-off text taken out: what stands in a fence, as Markup.fenced writes it, and what stands
    /// between BEGIN and END, as LibrarianQuestion.handedOver writes it. In its place is said how long it was. A fence that
    /// is never closed is taken out to the end, because what follows it cannot be told from the text.
    public static func withoutTexts(_ answer: String) -> String {
        let lines = answer.components(separatedBy: "\n")
        var kept: [String] = [], at = 0
        while at < lines.count {
            let line = lines[at], trimmed = line.trimmingCharacters(in: .whitespaces)
            var end: Int?
            if let mark = trimmed.first, mark == "`" || mark == "~", case let length = trimmed.prefix(while: { $0 == mark }).count, length >= 3 {
                // It ends at a line of nothing but the same marks, at least as many. Markup.fenced makes the fence longer than
                // any row of marks inside, so the first such line is the end.
                end = lines[(at + 1)...].firstIndex { later in
                    let later = later.trimmingCharacters(in: .whitespaces)
                    return later.count >= length && later.allSatisfy { $0 == mark }
                } ?? lines.count
            } else if let found = trimmed.wholeMatch(of: /BEGIN (MATERIAL-[A-Za-z0-9]+)/) {
                let last = "END \(found.1)"
                end = lines[(at + 1)...].firstIndex { $0.trimmingCharacters(in: .whitespaces) == last } ?? lines.count
            }
            guard let end else {
                kept.append(line)
                at += 1
                continue
            }
            kept.append(shut(lines[(at + 1)..<end].joined(separator: "\n")))
            at = end + 1
        }
        return kept.joined(separator: "\n")
    }

    // MARK: Errors without lists

    /// At most `most` of these codes that are nearest to what was said: those that begin the same way first, then those a few
    /// letters apart. Empty when nothing is near, and then the error says only that it was not found.
    public static func near(_ said: String, in codes: [String], most: Int = 3) -> [String] {
        let wanted = Array(said.lowercased())
        guard !wanted.isEmpty else { return [] }
        var seen: Set<String> = []
        let scored = codes.filter { seen.insert($0.lowercased()).inserted }.compactMap { code -> (code: String, start: Int, apart: Int)? in
            let other = Array(code.lowercased())
            let start = zip(wanted, other).prefix { $0 == $1 }.count, apart = distance(wanted, other)
            // Two letters the same at the start, or no more than a third of it different.
            return start >= 2 || apart <= max(2, max(wanted.count, other.count) / 3) ? (code, start, apart) : nil
        }
        return scored.sorted { ($1.start, $0.apart, $0.code) < ($0.start, $1.apart, $1.code) }.prefix(most).map(\.code)
    }

    /// How to say them at the end of an error. Empty when there are none.
    public static func nearWords(_ said: String, in codes: [String], most: Int = 3) -> String {
        let found = near(said, in: codes, most: most)
        return found.isEmpty ? "" : " Close to it: \(found.joined(separator: ", "))."
    }

    /// A list that stops after `most`, with how many more there are. For names that say nothing, such as those of models.
    public static func some(_ names: [String], most: Int = 8, separator: String = ", ") -> String {
        guard !names.isEmpty else { return "none" }
        return names.prefix(most).joined(separator: separator) + (names.count > most ? " and \(names.count - most) more" : "")
    }

    /// How many letters have to be changed, added or taken away to make one of the other.
    private static func distance(_ one: [Character], _ two: [Character]) -> Int {
        guard !one.isEmpty, !two.isEmpty else { return max(one.count, two.count) }
        var row = Array(0...two.count)
        for (at, letter) in one.enumerated() {
            var before = row[0]
            row[0] = at + 1
            for (next, other) in two.enumerated() {
                let above = row[next + 1]
                row[next + 1] = letter == other ? before : min(before, above, row[next]) + 1
                before = above
            }
        }
        return row[two.count]
    }
}
