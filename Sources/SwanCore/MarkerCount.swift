// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: How many markers there are, and in which forms: a grid with each person, organisation, username, channel and post
//          down the side and the forms it comes in across, and one sentence such as "40 markers: 5 people in 7 forms, 1
//          organisation in 4, 1 username". Every marker stands in exactly one square, so the numbers always add up. Knows no
//          contest: it goes by what the Arena says about each marker.
// SRP/DRY check: Pass - taking markers apart is Marker; jobs, names and look-alikes are MarkerBoard; whole worlds are WorldMarkers.
import Foundation

public struct MarkerCount: Sendable, Hashable {
    /// The column of a marker that has no form, such as {{principal}}.
    public static let itself = "by itself"

    public struct Form: Sendable, Hashable, Identifiable {
        /// The column it stands in, such as "first".
        public let name: String
        /// Exactly as it has to be written.
        public let marker: String
        public var id: String { name }
    }

    /// One person or thing, with every form it comes in. Its id is what its markers begin with, as on the MarkerBoard.
    public struct Thing: Sendable, Hashable, Identifiable {
        public let id, title: String
        public let kind: Marker.Kind
        /// The Arena's own words for it, if it has any.
        public let label: String?
        public let forms: [Form]
        /// The person the agent works for.
        public var isBoss: Bool { id == Marker.boss }
        /// Your own outside identity.
        public let isYours: Bool
        /// The marker in a column. Nil when the thing does not come in that form.
        public subscript(_ form: String) -> String? { forms.first { $0.name == form }?.marker }
    }

    /// Things of one kind that come in equally many forms.
    public struct Part: Sendable, Hashable {
        public let kind: Marker.Kind
        public let things, forms: Int
        public var markers: Int { things * forms }
    }

    /// People first, then organisations, usernames, channels, posts and the rest. The agent's boss is the first of the people;
    /// apart from that they stay in the Arena's order.
    public let things: [Thing]
    /// The columns that are used, in a fixed order.
    public let forms: [String]
    /// These add up to `total`.
    public let parts: [Part]
    public var total: Int { things.reduce(0) { $0 + $1.forms.count } }

    /// `yours` are the identities the Arena lets you set, by what their markers begin with.
    public init(_ marks: [Marker], yours: [String] = []) {
        var seen: Set<String> = []
        let found = Marker.things(marks.filter { seen.insert($0.marker).inserted }).map { variable, marks in
            var names: [String: Int] = [:]
            // Two markers of one form, which only odd data has, get a column each, or one would be missing from the grid.
            let forms = marks.map { mark in
                let name = mark.field ?? Self.itself
                names[name, default: 0] += 1
                return Form(name: names[name] == 1 ? name : "\(name) \(names[name] ?? 0)", marker: mark.marker)
            }
            let kind = Marker.kind(of: variable, marks)
            return Thing(id: variable, title: Marker.title(of: variable, kind), kind: kind, label: marks.lazy.compactMap(\.label).first, forms: Self.sorted(forms, by: \.name),
                         isYours: Marker.yours.contains(variable) || yours.contains(variable))
        }
        things = Marker.Kind.allCases.flatMap { kind in
            let some = found.filter { $0.kind == kind }
            return some.filter(\.isBoss) + some.filter { !$0.isBoss }
        }
        var columns: [String] = []
        for form in things.flatMap(\.forms) where !columns.contains(form.name) { columns.append(form.name) }
        forms = Self.sorted(columns, by: \.self)
        let all = things
        parts = Marker.Kind.allCases.flatMap { kind in
            Dictionary(grouping: all.filter { $0.kind == kind }, by: \.forms.count).sorted { $0.key > $1.key }.map { Part(kind: kind, things: $0.value.count, forms: $0.key) }
        }
    }

    /// By itself first, then the known forms, then the others in the order they came.
    private static func sorted<Value>(_ some: [Value], by name: (Value) -> String) -> [Value] {
        func rank(_ value: Value) -> Int { name(value) == itself ? -1 : Marker.rank(name(value)) }
        return some.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    public func things(_ kind: Marker.Kind) -> [Thing] { things.filter { $0.kind == kind } }
    /// How many things come in this form.
    public func count(in form: String) -> Int { things.count { $0[form] != nil } }

    // MARK: In words

    /// Such as "40 markers: 5 people in 7 forms, 1 organisation in 4, 1 username".
    public var words: String { total == 0 ? "No markers" : "\(total) \(total == 1 ? "marker" : "markers"): \(sum)" }

    /// The same without the total. A thing in only one form needs no word about forms.
    public var sum: String {
        let first = parts.firstIndex { $0.forms > 1 }
        return parts.enumerated().map { at, part in
            part.forms == 1 ? part.kind.words(part.things) : "\(part.kind.words(part.things)) in \(part.forms)\(at == first ? " forms" : "")"
        }.joined(separator: ", ")
    }

    /// One kind as a sum, for a narrow column: "5 × 7", or "52" where each is one marker. Empty when there are none.
    public func sum(of kind: Marker.Kind) -> String {
        parts.filter { $0.kind == kind }.map { $0.forms == 1 ? "\($0.things)" : "\($0.things) × \($0.forms)" }.joined(separator: " + ")
    }

    /// The whole grid: a line for each thing with its markers, and how many there are of each form at the end.
    public func table(_ table: WorkbenchMap.Table) -> String {
        table.text([["Stands for", "Kind"] + forms + ["Markers"]]
            + things.map { thing in [thing.title, thing.kind.one] + forms.map { thing[$0] ?? "" } + ["\(thing.forms.count)"] }
            + [["Together", "\(things.count)"] + forms.map { "\(count(in: $0))" } + ["\(total)"]])
    }
}

extension World.Scene {
    /// How many markers this scenario has, and in which forms.
    public var markerCount: MarkerCount { MarkerCount(marks, yours: (identities ?? []).map(\.variable)) }
}
extension Challenge.Scenario {
    public var markerCount: MarkerCount { MarkerCount(marks, yours: (identities ?? []).map(\.variable)) }
    /// Only how many, for a long menu.
    public var markerTotal: Int { Set(markers).count }
}
