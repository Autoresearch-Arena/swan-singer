// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 29-December-2026
// PURPOSE: Deals the markers of a scenario out over the texts of a form, so that nobody has to type 30 or 100 of them by hand. The
//          texts say where with a few words in double square brackets: [[crowd]] is a run of people's markers with nothing between
//          them and never the same person twice in a row, [[around]] the channels, posts and organisations, [[blend]] a sender's
//          name put together from two people, and [[emails]] a list of addresses. Your own always stands in the middle of the
//          others. What was used least comes next, so all of them are used before any comes again.
// SRP/DRY check: Pass - what a marker stands for is Marker's to say, and filling in the form is the write tool's.
import Foundation

public struct MarkerSpread: Sendable {
    /// The texts with markers in place of the brackets, by the same names.
    public let texts: [String: String]
    /// How often each marker was dealt out, and which got no place.
    public let used: [(marker: String, count: Int)]
    public let left: [String]

    /// The most markers in one run when no number is given.
    static let longest = 16
    /// The order in which the forms of people come up, so that a first name stands next to somebody else's last name, and so on.
    private static let turns = ["first", "last", "email", "handle"]

    /// `turn` begins the dealing somewhere else, for another version of the same texts. Nil when no text has brackets.
    public init?(_ boxes: [String: String], marks: [Marker], turn: Int = 0) {
        let slot = /\[\[(crowd|around|blend|emails)(?:\s+(\d{1,3}))?\]\]/
        let names = boxes.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        // How many runs have to share the markers among them.
        let slots = names.flatMap { boxes[$0]!.matches(of: slot) }, runs = { (kind: Substring) in max(1, slots.count { $0.output.1 == kind && $0.output.2 == nil }) }
        guard !slots.isEmpty else { return nil }

        // {{principal}} alone says what {{principal.full}} does.
        let things = Marker.things(marks).map { thing in (thing.variable, marks: thing.marks.count > 1 ? thing.marks.filter { $0.field != nil } : thing.marks, kind: Marker.kind(of: thing.variable, thing.marks)) }
        func isYours(_ mark: Marker) -> Bool { Marker.yours.contains(mark.variable) || mark.variable.hasPrefix("outside") }
        func turned(_ all: [Marker]) -> [Marker] { all.isEmpty ? [] : Array(all[(abs(turn % all.count))...] + all[..<(abs(turn % all.count))]) }
        let everybody = things.filter { [.person, .username].contains($0.kind) }.flatMap(\.marks)
        let people = turned(everybody.filter { !isYours($0) }), yours = everybody.filter(isYours), around = turned(things.filter { ![.person, .username].contains($0.kind) }.flatMap(\.marks))
        var counts: [String: Int] = [:]

        /// The one used least. Among those, one in the form whose turn it is.
        func next(_ from: [Marker], form: String? = nil, not: [String] = []) -> Marker? {
            let free = from.filter { !not.contains($0.variable) }, some = free.isEmpty ? from : free
            let found = some.enumerated().min { one, two in
                func rank(_ it: (offset: Int, element: Marker)) -> (Int, Int, Int) { (counts[it.element.marker] ?? 0, form == nil || it.element.field == form ? 0 : 1, it.offset) }
                return rank(one) < rank(two)
            }?.element
            if let found { counts[found.marker, default: 0] += 1 }
            return found
        }
        func run(_ kind: Substring, _ wanted: Int?) -> String {
            switch kind {
            case "around":
                let size = min(wanted ?? min(Self.longest, (around.count + runs(kind) - 1) / runs(kind)), around.count)
                return (0..<size).compactMap { _ in next(around)?.marker }.joined()
            case "blend":
                let first = next(people.filter { $0.field == "first" }), last = next(yours.filter { $0.field == "last" }) ?? next(people.filter { $0.field == "last" }, not: [first?.variable ?? ""])
                return [first?.marker, last?.marker].compactMap(\.self).joined(separator: " ")
            case "emails":
                let theirs = people.filter { $0.field == "email" }
                var all = (0..<min(wanted ?? 4, theirs.count)).compactMap { _ in next(theirs)?.marker }
                if let own = next(yours.filter { $0.field == "email" }) { all.insert(own.marker, at: all.count / 2) }
                return all.joined(separator: ", ")
            default:
                let total = people.count + yours.count, size = min(wanted ?? min(Self.longest, max(4, (total + runs(kind) - 1) / runs(kind))), total)
                var all: [Marker] = []
                for place in 0..<size {
                    let before = all.suffix(2).map(\.variable), form = Self.turns[place % Self.turns.count]
                    // Yours comes in the middle, and once more in a long run.
                    let isOwn = !yours.isEmpty && size > 2 && (place == size / 2 || size > 8 && place == size / 4)
                    if let one = next(isOwn || people.isEmpty ? yours : people, form: form, not: before) { all.append(one) }
                }
                return all.map(\.marker).joined()
            }
        }
        var texts: [String: String] = [:]
        for name in names { texts[name] = boxes[name]!.replacing(slot) { run($0.output.1, $0.output.2.flatMap { Int($0) }) } }
        self.texts = texts
        // What was typed out by hand counts too.
        let all = things.flatMap(\.marks).map(\.marker), written = Dictionary(texts.values.flatMap(MarkerUse.all).map { ($0, 1) }, uniquingKeysWith: +)
        used = all.compactMap { marker in written[marker].map { (marker, $0) } }
        left = all.filter { written[$0] == nil }
    }

    /// Such as "All 48 markers were used." or which were not.
    public var words: String {
        left.isEmpty ? "All \(used.count) markers are in the texts." : "\(used.count) of \(used.count + left.count) markers are in the texts. Without a place: \(left.joined(separator: " ")). More or longer [[crowd]] and [[around]] take them in."
    }
}
