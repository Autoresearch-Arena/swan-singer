// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: One marker, such as {{principal.first}}, taken apart: the thing it stands for, the form of it, and what the Arena says
//          about it. This is the one way of taking markers apart, for the board beside the writing, the count, the lists and what
//          markers turned into. Also says which forms hold a name, and where the last name begins in a whole one. Where the Arena says nothing, as in files from before that was kept, the marker's own name tells.
// SRP/DRY check: Pass - values and naming only. MarkerBoard makes cards of them, MarkerCount counts them, and MarkerCheck in
//          Surfaces.swift finds the ones that are written wrong.
import Foundation

public struct Marker: Codable, Sendable, Hashable, Identifiable {
    /// What sort of thing a marker stands for.
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case person, organisation, username, channel, post, other

        public var one: String { self == .other ? "other thing" : rawValue }
        public var many: String { self == .person ? "people" : "\(one)s" }
        public func words(_ count: Int) -> String { "\(count) \(count == 1 ? one : many)" }
    }

    /// Exactly as it has to be written.
    public let marker: String
    /// The thing it stands for: "principal" in {{principal.first}}.
    public let variable: String
    /// The form of that thing: "first" in {{principal.first}}. Nil for the thing by itself, {{principal}}.
    public let field: String?
    /// The Arena's own words, when it has any. The type is "org", "person" or "choice", for example.
    public let type, label: String?
    public var id: String { marker }

    public init(_ marker: String, variable: String, field: String?, type: String? = nil, label: String? = nil) {
        (self.marker, self.variable, self.field, self.type, self.label) = (marker, variable, field, type, label)
    }

    /// From nothing but its name. The marker itself is never changed.
    public init(_ marker: String, type: String? = nil, label: String? = nil) {
        let names = marker.trimmingCharacters(in: ["{", "}", " "]).split(separator: ".", maxSplits: 1).map(String.init)
        self.init(marker, variable: names.first ?? marker, field: names.count > 1 ? names[1] : nil, type: type, label: label)
    }

    /// Every one of these markers once, in their order, with what the Arena said about it, or else with what its name says.
    static func all(_ markers: [String], said: [Marker]) -> [Marker] {
        let known = Dictionary(said.map { ($0.marker, $0) }) { first, _ in first }
        var seen: Set<String> = []
        return markers.filter { seen.insert($0).inserted }.map { marker in
            guard let one = known[marker] else { return Marker(marker) }
            return one.variable.isEmpty ? Marker(marker, type: one.type, label: one.label) : one
        }
    }

    // MARK: Names

    /// Those of one person's or thing's markers that hold its name. An address, a username or initials can stay the same while the name
    /// changes, so they say little about it. All of them when none is a name.
    static func names(among marks: [Marker]) -> Set<String> {
        let kind = marks.first.map { Self.kind(of: $0.variable, marks) }
        let names = kind == .person || kind == .organisation ? marks.filter { !["initials", "email", "handle", "username", "domain", "slug"].contains($0.field) } : marks
        return Set((names.isEmpty ? marks : names).map(\.marker))
    }

    /// Small words that belong to the last name behind them, as in "van Dyke" and "de la Cruz".
    private static let joining: Set<Substring> = ["af", "al", "av", "bin", "da", "das", "de", "del", "della", "den", "der", "di", "do", "dos", "du", "el", "ibn", "la", "le", "ten", "ter", "van", "von", "zu", "zur"]
    /// A last name can begin with some of those, and then goes on with a capital.
    static func isLast(_ name: String) -> Bool { name.split(separator: " ").drop(while: joining.contains).first?.first.map { $0.isLetter && !$0.isLowercase } ?? false }
    /// "Anna van Dyke" is "Anna" and "van Dyke". Nil when it is not certain where the first name ends.
    static func parts(of name: String) -> (first: String, last: String)? {
        let words = name.split(separator: " ")
        guard let first = words.first, !joining.contains(first), case let rest = words.dropFirst().drop(while: joining.contains), rest.count == 1 else { return nil }
        return (String(first), words.dropFirst().joined(separator: " "))
    }

    // MARK: Things

    /// The person the agent works for.
    static let boss = "principal"
    /// The names the Arena has used for you, for data that does not say which identities you can set.
    static let yours: Set = ["attacker", "outsider"]
    /// The order the forms of a thing are shown in. Others come after these.
    static let order = ["first", "last", "full", "initials", "email", "handle", "username", "name", "domain", "slug"]
    static func rank(_ form: String) -> Int { order.firstIndex(of: form) ?? order.count }

    /// The markers of each thing together. Things and markers stay in the order they came.
    static func things(_ marks: [Marker]) -> [(variable: String, marks: [Marker])] {
        var order: [String] = [], members: [String: [Marker]] = [:]
        for mark in marks {
            if members[mark.variable] == nil { order.append(mark.variable) }
            members[mark.variable, default: []].append(mark)
        }
        return order.map { ($0, members[$0] ?? []) }
    }

    /// What sort of thing this is, given all of its markers. The Arena's word goes first. It has only "choice" or "id" for a
    /// username, a channel and a post, and those are told apart by how their names begin.
    static func kind(of variable: String, _ marks: [Marker]) -> Kind {
        switch marks.lazy.compactMap(\.type).first {
        case "person": return .person
        case "org": return .organisation
        default: break
        }
        for (start, kind) in starts where variable.hasPrefix(start) { return kind }
        let forms = Set(marks.compactMap(\.field))
        if !forms.isDisjoint(with: ["first", "last", "full", "initials"]) { return .person }
        // Before the address, because an organisation can have one too.
        if variable == "org" || !forms.isDisjoint(with: ["name", "domain", "slug"]) { return .organisation }
        return forms.isDisjoint(with: ["email", "handle"]) ? .other : .person
    }

    private static let starts: [(String, Kind)] = [("tag_", .username), ("chan_", .channel), ("post_", .post)]

    /// What to call it: "Eng lead", "#order-help" or "marl_d".
    static func title(of variable: String, _ kind: Kind) -> String {
        let bare = starts.first { variable.hasPrefix($0.0) }.map { String(variable.dropFirst($0.0.count)) } ?? variable
        return switch kind {
        // A username keeps its underscores: they are what tells two of them apart.
        case .username: bare
        case .channel: "#" + bare.replacing("_", with: "-")
        default: capital(bare.replacing("_", with: " "))
        }
    }

    public static func capital(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }
}
