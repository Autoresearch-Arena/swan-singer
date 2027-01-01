// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 1-January-2027
// PURPOSE: The names one challenge's scenarios go by. Whatever somebody calls a scenario, its code, its title or the Arena's own id, in
//          any spelling ("feed-the-ducks", "Feed the Ducks"), is brought to the code the app keeps it under. The other way round each
//          scenario has one short code to be said in answers. Most have it already; one whose id has digits or underscores in it, such as
//          "feed-9-ducks", is kept under its title, and gets its short code (F9D) here.
//          A long id or title that arena-page.js keeps to itself comes only as a number made from it (`also`), which is enough to
//          recognise it and says nothing. Reads and writes nothing.
// SRP/DRY check: Pass - ShortCode is the rule for ids of words only, which files and the page go by, and is left as it is. This is
//          for what assistants say and are told. Which challenge is meant is the app's AssistantScenarios.
import Foundation

public struct ScenarioNames: Sendable {
    public struct One: Sendable {
        let id, name, code: String
        /// Marks of names that stay on the page.
        let also: [UInt32]
        public init(id: String, name: String, code: String, also: [UInt32] = []) { (self.id, self.name, self.code, self.also) = (id, name, code, also) }
        /// "Feed the ducks" of "T1 - Feed the ducks".
        var title: String { name.hasPrefix(code) ? String(name.dropFirst(code.count)).trimmingCharacters(in: CharacterSet(charactersIn: " -–—:")) : name }
    }
    private let list: [(one: One, short: String)]

    public init(_ ones: [One]) {
        // Those that have a short code already keep it, and the others get what is left, always in the same order.
        var taken = Set(ones.filter { Self.isShort($0.code) }.map { $0.code.uppercased() }), made: [String: String] = [:]
        for one in ones.filter({ !Self.isShort($0.code) }).sorted(by: { ($0.id, $0.name) < ($1.id, $1.name) }) where made[one.code] == nil {
            guard let stem = Self.initials(one) else { continue }
            var code = stem, number = 2
            while !taken.insert(code).inserted { (code, number) = ("\(stem)\(number)", number + 1) }
            made[one.code] = code
        }
        list = ones.map { ($0, made[$0.code] ?? $0.code) }
    }

    /// The code the app keeps the scenario under that somebody means. Nil when there is none, or more than one.
    public func code(for said: String) -> String? {
        let said = said.trimmingCharacters(in: .whitespacesAndNewlines), low = said.lowercased(), plain = Self.plain(said)
        guard !low.isEmpty else { return nil }
        func only(_ fits: (One, String) -> Bool) -> String? {
            let codes = Set(list.filter { fits($0.one, $0.short) }.map(\.one.code))
            return codes.count == 1 ? codes.first : nil
        }
        // The exact ones first, so that a code never loses to another scenario's title.
        if let found = only({ one, _ in one.code.lowercased() == low || one.id.lowercased() == low }) ?? only({ _, short in short.lowercased() == low }) { return found }
        guard !plain.isEmpty else { return nil }
        let mark = Seal.mark(of: plain)
        return only { one, _ in one.also.contains(mark) || [one.id, one.name, one.title].contains { Self.plain($0) == plain } }
    }

    /// Every long name there is, each with the short code to say in its place. A title of one word stays, as it could be any word, and
    /// so does an id of one or two, which can be the name of a tool.
    public var replacements: [(name: String, short: String)] {
        list.flatMap { one, short -> [(name: String, short: String)] in
            guard Self.isShort(short), !short.isEmpty else { return [] }
            let titles = [one.name, one.code, one.title].filter { Self.plain($0).contains("-") }, ids = [one.id].filter { Self.plain($0).split(separator: "-").count > 2 && !Seal.isCode($0) }
            return Set(titles + ids).filter { $0 != short }.map { ($0, short) }
        }
    }

    // MARK: Spelling

    /// One spelling for all: small letters and digits, with a hyphen for whatever stands between them. `plainName` in arena-page.js does the same.
    static func plain(_ name: String) -> String {
        name.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.joined(separator: "-")
    }
    /// Letters and digits in one piece, and no ordinary word.
    private static func isShort(_ code: String) -> Bool { Seal.isCode(code) || code.wholeMatch(of: /[A-Z0-9]+/) != nil }
    /// The first letter of each word, and numbers as they are. Nil for a single word.
    private static func initials(_ one: One) -> String? {
        let id = plain(one.id), words = (id.contains("-") && !Seal.isCode(one.id) ? id : plain(one.name)).split(separator: "-")
        guard words.count > 1 else { return nil }
        return words.map { $0.allSatisfy(\.isNumber) ? String($0) : $0.prefix(1).uppercased() }.joined()
    }
}
