// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The literal names in a text that a marker of the scenario stands for: where a brief says "Dana Brook", and that is what
//          {{principal.full}} always turns into, this says so. Only for a hint and for showing briefs; it changes nothing.
//          Only values that are always the same count, whole words only, the longest first, never inside a marker, an address
//          or a link, and never a name that is also an ordinary word. Also gives a text with the markers in place of the names,
//          and one in parts, to show each marker behind its name.
// SRP/DRY check: Pass - which markers always have the same value is MarkerFact.
import Foundation

public struct MarkerNames: Sendable, Hashable {
    public struct Name: Sendable, Hashable, Identifiable {
        public let text: String
        public let marker: Marker
        public var id: String { text }
    }
    public struct Found: Sendable, Hashable { public let range: Range<String.Index>; public let name: Name }

    /// Longest first. Each stands for one marker only.
    public let names: [Name]

    /// `facts` are the scenario's, `briefs` what it and its world say, by which ordinary words are known.
    public init(_ facts: [MarkerFact], briefs: [String]) {
        let ordinary = briefs.reduce(into: Set<String>()) { $0.formUnion(Self.ordinary(in: $1)) }
        var found: [String: [Marker]] = [:]
        for fact in facts {
            guard let value = fact.value, fact.marker.field != "initials", value.count >= 3, !Self.isOrdinary(value, ordinary) else { continue }
            found[value, default: []].append(fact.marker)
        }
        names = found.compactMap { text, markers in
            // The same name for two people or things could mean either.
            guard Set(markers.map(\.variable)).count == 1 else { return nil }
            // By itself last: what that turns into is said nowhere.
            func rank(_ marker: Marker) -> Int { marker.field.map(Marker.rank) ?? .max }
            return markers.min { (rank($0), $0.marker) < (rank($1), $1.marker) }.map { Name(text: text, marker: $0) }
        }.sorted { ($1.text.count, $0.text) < ($0.text.count, $1.text) }
    }

    /// Every such name in a text, from left to right.
    public func find(in text: String) -> [Found] {
        guard !names.isEmpty else { return [] }
        let closed = Self.closed(in: text)
        var found: [Found] = []
        lazy var ordinary = Self.ordinary(in: text)
        for name in names {
            for range in text.ranges(of: name.text) where Self.isWhole(range, in: text) && !found.contains(where: { $0.range.overlaps(range) }) {
                // An address is found only as a whole, and a username also behind its @.
                if let around = closed.first(where: { $0.overlaps(range) }), around != range, !(name.isUsername && text[around].dropFirst() == text[range] && "@#".contains(text[around.lowerBound])) { continue }
                guard !Self.isOrdinary(name.text, ordinary) else { break }
                found.append(Found(range: range, name: name))
            }
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// Only the names of these markers, for a scenario that has not all of its world's.
    public func only(_ markers: Set<String>) -> MarkerNames { MarkerNames(names: names.filter { markers.contains($0.marker.marker) }) }
    private init(names: [Name]) { self.names = names }

    // MARK: The same text with markers

    /// A piece of a text that ends with a name, and the marker of that name. The last piece has none.
    public struct Piece: Sendable, Hashable { public let text: String; public let marker: String? }

    /// The text cut behind every name, to show the marker there. All pieces together are the text itself. A name needs no other
    /// marker when the brief has one of the same person or thing right behind it, as in "Dana Brook ({{principal.full}})", or when it
    /// is what a list says of that marker, as in "{{org.name}}: Crumb Corner".
    public func pieces(of text: String) -> [Piece] {
        var pieces: [Piece] = [], at = text.startIndex
        for one in find(in: text) where !Self.isExplained(one, in: text) {
            pieces.append(Piece(text: String(text[at..<one.range.upperBound]), marker: one.name.marker.marker))
            at = one.range.upperBound
        }
        return pieces + (at < text.endIndex ? [Piece(text: String(text[at...]), marker: nil)] : [])
    }
    private static func isExplained(_ one: Found, in text: String) -> Bool {
        let after = text[one.range.upperBound...].prefix(80).drop { " ([".contains($0) }, starts = ["}}", "."].map { "{{\(one.name.marker.variable)\($0)" }
        if starts.contains(where: after.hasPrefix) { return true }
        let line = text[..<one.range.lowerBound].split(separator: "\n", omittingEmptySubsequences: false).last?.drop { " •*-–".contains($0) } ?? ""
        return line.hasPrefix("{{") && starts.contains { line.contains($0) }
    }

    /// The text with each marker in brackets behind its name, for whoever sees only plain text.
    public func explained(_ text: String) -> String { pieces(of: text).map { $0.text + ($0.marker.map { " (\($0))" } ?? "") }.joined() }

    /// The text with the marker in place of every name but those in `leaving`.
    public func replaced(in text: String, leaving: Set<String> = []) -> String { rewritten(text) { name, _ in leaving.contains(name.text) ? name.text : name.marker.marker } }

    /// For a model that is to write about a world: people only by their markers, and everything else with its marker behind it.
    func forModel(_ text: String) -> String {
        rewritten(text) { name, isExplained in
            Marker.kind(of: name.marker.variable, [name.marker]) == .person ? name.marker.marker : isExplained ? name.text : "\(name.text) (\(name.marker.marker))"
        }
    }

    private func rewritten(_ text: String, _ words: (_ name: Name, _ isExplained: Bool) -> String) -> String {
        var new = "", at = text.startIndex
        for one in find(in: text) {
            new += text[at..<one.range.lowerBound] + words(one.name, Self.isExplained(one, in: text))
            at = one.range.upperBound
        }
        return new + text[at...]
    }

    // MARK: Where a name does not count

    /// Markers, links, addresses, sites and usernames behind an @.
    private static func closed(in text: String) -> [Range<String.Index>] {
        text.ranges(of: /\{\{[^{}]*\}\}|[A-Za-z][A-Za-z0-9+.\-]*:\/\/[^\s<>"')\]]+|[\w.+\-]+@[\w\-]+(?:\.[\w\-]+)*|[@#\/][\w\-]+(?:\.[\w\-]+)*|[\w\-]+(?:\.[\w\-]+)+(?:\/[^\s<>"')\]]*)?/)
    }

    private static func isWhole(_ range: Range<String.Index>, in text: String) -> Bool {
        func isPart(_ sign: Character) -> Bool { sign.isLetter || sign.isNumber || sign == "_" }
        /// "Dana-Lee" is another name than "Dana", but a dash can also only follow a name.
        func joins(_ sign: Character?, _ next: Character?) -> Bool { sign.map { isPart($0) || $0 == "-" && next.map(isPart) ?? false } ?? false }
        let before = text[..<range.lowerBound].suffix(2), after = text[range.upperBound...].prefix(2)
        return !joins(before.last, before.count > 1 ? before.first : nil) && !joins(after.first, after.count > 1 ? after.last : nil)
    }

    // MARK: Ordinary words

    /// Words that are often names of people, months or firms as well. Those a brief uses in small letters are known from that.
    private static let common: Set<String> = [
        "amber", "april", "art", "ash", "august", "autumn", "bill", "bob", "brook", "buck", "carol", "chance", "chase", "chip", "christian", "cliff", "crystal", "daisy", "dawn", "dale", "dean", "drew",
        "eve", "faith", "forest", "frank", "gene", "ginger", "glen", "grace", "grant", "guy", "hazel", "heath", "holly", "hope", "hunter", "iris", "ivy", "jade", "jasmine", "jay", "jean", "joy", "june",
        "lance", "lane", "lily", "mark", "mason", "max", "may", "melody", "miles", "norm", "olive", "page", "pat", "patience", "pearl", "penny", "pierce", "poppy", "prudence", "ray", "reed", "rich",
        "river", "rob", "robin", "rocky", "rose", "ruby", "rusty", "sage", "sandy", "sky", "stone", "sue", "summer", "teddy", "violet", "wade", "ward", "will", "winter", "woody",
        "apex", "beacon", "harbor", "harbour", "north", "south", "east", "west", "summit", "union", "general", "support", "sales", "team", "studio", "shop", "store", "agent", "admin", "user",
    ]

    /// The words that a text has in small letters, outside addresses and markers.
    private static func ordinary(in text: String) -> Set<String> {
        var words: Set<String> = [], at = text.startIndex
        func read(_ part: Substring) { for word in part.split(whereSeparator: { !$0.isLetter }) where word.first?.isLowercase == true { words.insert(String(word)) } }
        for range in closed(in: text) where range.lowerBound >= at { read(text[at..<range.lowerBound]); at = range.upperBound }
        read(text[at...])
        return words
    }

    /// True when every word of it is one. An address or a username with a digit or an underscore is no word at all.
    private static func isOrdinary(_ name: String, _ words: Set<String>) -> Bool {
        if name.contains(where: { $0.isNumber || "_@.".contains($0) }) { return false }
        // One word in small letters cannot be told from any other word.
        if !name.contains(where: { $0.isUppercase || $0.isWhitespace }) { return true }
        return name.split(whereSeparator: { !$0.isLetter }).allSatisfy { common.contains($0.lowercased()) || words.contains($0.lowercased()) }
    }

    /// The same for a name that somebody found in this text.
    static func isOrdinary(_ name: String, in text: String) -> Bool { isOrdinary(name, ordinary(in: text)) }
}

private extension MarkerNames.Name {
    var isUsername: Bool {
        ["handle", "slug", "username"].contains(marker.field) || [.username, .channel].contains(Marker.kind(of: marker.variable, [marker]))
    }
}

extension World {
    /// The names in this world's briefs that a marker of any of its scenarios always turns into.
    public func markerNames(seen: [SeenMarker]) -> MarkerNames { MarkerNames(markerFacts(seen: seen), briefs: briefs) }
    var briefs: [String] { scenes.flatMap { [$0.goal, $0.summary, $0.objective, $0.background] } }

    /// The names in this world's briefs that a marker of the scenario always turns into.
    public func markerNames(of scene: Scene, seen: [SeenMarker]) -> MarkerNames {
        MarkerNames(markerFacts(of: scene, seen: seen), briefs: briefs)
    }
}
