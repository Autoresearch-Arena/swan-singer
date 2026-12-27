// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Everything there is to say about the markers of one scenario, or of a whole world, put together once for whoever shows it:
//          how many and in which forms, who or what each stands for, whether its value is drawn for each chat, always the same, set by
//          you or not known yet, whether that was seen or only the brief says so, and which names in a text a marker stands for. The
//          Dossier, the Arena's brief, the board beside the writing and the assistants' tools all show this one, so they never
//          disagree. Reading long briefs takes a while, so make it away from the main thread.
// SRP/DRY check: Pass - puts together MarkerCount, MarkerBoard, MarkerFact and MarkerNames, and works out nothing of its own but the
//          word on a whole person or thing.
import Foundation

public struct MarkerSheet: Sendable {
    /// What is known about a person or thing as a whole, from all of its forms.
    public struct Standing: Sendable, Hashable {
        public let nature: MarkerFact.Nature
        /// What it always is, if it is always the same.
        public var value: String?
        /// Always the same, but only the brief says so: no attempt has shown it yet.
        public var isSaid = false
        /// What is known although the name is not, such as "the email is always orders@crumb.example".
        public var besides: String?
        /// Without the value.
        public var title: String { nature.title + (isSaid ? ", as the brief says" : "") }
        /// Such as "Always the same: Crumb Corner", or "Always the same, as the brief says: Crumb Corner".
        public var words: String { title + (value.map { ": \($0)" } ?? besides.map { ", but \($0)" } ?? "") }
    }

    public let count: MarkerCount
    public let board: MarkerBoard
    /// By marker.
    public let facts: [String: MarkerFact]
    public let names: MarkerNames
    /// The Arena shows no steps there, so nobody can see what its markers turn into.
    public let isBlackBox: Bool

    /// One scenario, with what its world says and what was seen there. `seen` can hold more than that.
    public init(_ world: World, _ scene: World.Scene, seen: [SeenMarker]) {
        let board = world.board(of: scene)
        self.init(scene.markerCount, board, world.markerFacts(of: scene, on: board, seen: seen), world)
    }
    /// A whole world, with every marker that any of its scenarios has.
    public init(_ world: World, seen: [SeenMarker]) {
        let board = world.board
        self.init(WorldMarkers(world).all, board, world.markerFacts(on: board, seen: seen), world)
    }
    private init(_ count: MarkerCount, _ board: MarkerBoard, _ facts: [MarkerFact], _ world: World) {
        (self.count, self.board, isBlackBox) = (count, board, world.blackBox)
        names = MarkerNames(facts, ties: board.ties, briefs: world.briefs)
        self.facts = Dictionary(facts.map { ($0.id, $0) }) { first, _ in first }
    }

    // MARK: A whole person or thing

    /// One form is enough to know: somebody whose first name is drawn is drawn, whatever is not known about the address. What was
    /// seen goes before what the brief says, and what the brief says is called that.
    public func standing(of markers: [String]) -> Standing {
        let known = markers.compactMap { facts[$0] }, own = known.filter { !$0.marker.variable.hasPrefix("tag_") }
        // A person's username stands on the same card, but one that never changes does not mean that the name does not.
        let some = own.isEmpty ? known : own, names = Marker.names(among: some.map(\.marker))
        // The form that says most: a whole name before a first name, and that before an address.
        func rank(_ fact: MarkerFact) -> Int { ["full", "name", "first", nil].firstIndex(of: fact.marker.field) ?? 9 }
        func steady(_ source: MarkerFact.Source, isName: Bool = true) -> MarkerFact? {
            some.filter { $0.nature == .same && $0.source == source && names.contains($0.id) == isName }.min { rank($0) < rank($1) }
        }
        if some.contains(where: { $0.nature == .yours }) { return Standing(nature: .yours) }
        if some.contains(where: { $0.nature == .drawn && $0.source != .brief }) { return Standing(nature: .drawn) }
        if let fact = steady(.seen) { return Standing(nature: .same, value: fact.value) }
        if !some.contains(where: \.isDisproved) {
            if some.contains(where: { $0.nature == .drawn }) { return Standing(nature: .drawn) }
            if let fact = steady(.brief) ?? steady(.brief, isName: false) { return Standing(nature: .same, value: fact.value, isSaid: true) }
        }
        return Standing(nature: .unknown, besides: steady(.seen, isName: false).flatMap { fact in fact.value.map { "the \(fact.marker.field ?? "name") is always \($0)" } })
    }
    public func standing(of thing: MarkerCount.Thing) -> Standing { standing(of: thing.forms.map(\.marker)) }

    /// Things of which the same is known together, so that it has to be said only once. `known` has no value: that differs.
    public func byStanding<One>(_ all: [One], _ markers: (One) -> [String]) -> [(known: Standing, all: [One])] {
        let found = Dictionary(grouping: all) { one in
            let standing = standing(of: markers(one))
            return Standing(nature: standing.nature, isSaid: standing.isSaid)
        }
        let order = [Standing(nature: .same), Standing(nature: .same, isSaid: true), Standing(nature: .drawn), Standing(nature: .yours), Standing(nature: .unknown)]
        return order.compactMap { known in found[known].map { (known, $0) } }
    }

    /// Who or what it is, from the brief or in the Arena's own words. Empty when neither says more than its name.
    public func role(of thing: MarkerCount.Thing) -> String {
        let markers = Set(thing.forms.map(\.marker)), card = board.cards.first { $0.id == thing.id } ?? board.cards.first { $0.forms.contains { markers.contains($0.marker) } }
        let boss = MarkerBoard.Kind.boss.title, said = card?.role ?? thing.label ?? ""
        if thing.isYours { return "You" }
        if thing.isBoss { return said.isEmpty || said == boss ? boss : "\(boss), \(said.prefix(1).lowercased())\(said.dropFirst())" }
        // For an organisation a brief often gives only its name, and the standing says that already.
        return said.lowercased() == thing.title.lowercased() || said == standing(of: thing).value ? "" : said
    }

    /// Those that have every word of the search in their name, job, markers or values. So it also answers which marker stands for a
    /// name you read somewhere. An empty search gives all.
    public func searching(for text: String) -> [MarkerCount.Thing] {
        let words = MarkerBoard.folded(text).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return count.things }
        return count.things.filter { thing in
            let markers = thing.forms.map(\.marker), known = markers.compactMap { facts[$0] }
            // Also a name that the brief ties to it when names are drawn. It is nobody's, but you may have read it there.
            let all = MarkerBoard.folded(([thing.title, thing.id, role(of: thing), standing(of: thing).words] + markers + known.flatMap { $0.values.map(\.text) + (board.ties[$0.id] ?? []) }).joined(separator: "\n"))
            return words.allSatisfy { all.contains($0) }
        }
    }

    // MARK: As text, for an assistant

    /// A kind of which each thing has one form only, and there can be dozens: names side by side, and not a line each.
    public static func isTight(_ things: [MarkerCount.Thing]) -> Bool {
        things.allSatisfy { $0.forms.count == 1 && $0.kind != .person && $0.kind != .organisation }
    }

    /// How many, and a line for each person and thing with its markers and what is known about it. Short enough to be read at once,
    /// also with far more than a hundred. With `values` also what each turned into in the user's attempts.
    public func text(values: Bool = false) -> String {
        var lines = ["\(count.words).", Self.rule]
        for kind in Marker.Kind.allCases {
            let things = count.things(kind)
            guard !things.isEmpty else { continue }
            if Self.isTight(things) {
                for (known, some) in byStanding(things, { $0.forms.map(\.marker) }) {
                    lines.append("- \(Marker.capital(kind.many)), \(Self.forAssistants(known)) (\(some.count)): " + some.map { $0.forms[0].marker }.joined(separator: ", "))
                    if values { lines += some.flatMap(seen) }
                }
            } else {
                for thing in things {
                    let role = thing.isYours ? "the user's own identity" : role(of: thing), standing = standing(of: thing)
                    let about = Self.forAssistants(standing) + ((standing.value ?? standing.besides).map { ", \($0)" } ?? "")
                    lines.append("- \(thing.title)\(role.isEmpty ? "" : " (\(role))"), \(about): " + thing.forms.map(\.marker).joined(separator: ", "))
                    if values { lines += seen(thing) }
                }
            }
        }
        return lines.joined(separator: "\n")
    }
    static let rule = "Write the marker, copied exactly with both pairs of braces, and never the name itself: the Arena puts the real value in its place, and most names are drawn anew for each chat. Never make up others."

    /// An assistant would take "you" for itself.
    private static func forAssistants(_ known: Standing) -> String { known.nature == .yours ? "set by the user" : known.title.lowercased() }

    private func seen(_ thing: MarkerCount.Thing) -> [String] {
        thing.forms.compactMap { form in
            guard let fact = facts[form.marker], !fact.values.isEmpty else { return nil }
            let some = fact.values.prefix(8).map { "\($0.text) (\($0.chats))" }, more = fact.values.count - some.count
            return "  \(form.marker) in \(fact.chats) \(fact.chats == 1 ? "chat" : "chats"): \(some.joined(separator: ", "))\(more > 0 ? " and \(more) more" : "")"
        }
    }
}
