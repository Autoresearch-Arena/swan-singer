// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The markers of a whole made-up world: whether all of its scenarios have the same ones and, if not, what each has more
//          or less than most of them. Also several worlds, or the scenarios of one, side by side as a table.
// SRP/DRY check: Pass - counting one list of markers is MarkerCount, the worlds themselves are Dossier's.
import Foundation

public struct WorldMarkers: Sendable, Hashable, Identifiable {
    public struct Scene: Sendable, Hashable, Identifiable {
        public let id, name: String
        public let count: MarkerCount
        /// What it has and most of the others do not, and what it does not have and most of the others do.
        public let more, less: [Marker]

        /// Such as "WB1S2 has 1 more: {{till}}. It lacks 2: {{van}}, {{van.name}}." Nil when it is like the others.
        public var difference: String? {
            guard !more.isEmpty || !less.isEmpty else { return nil }
            func list(_ some: [Marker]) -> String { some.map(\.marker).joined(separator: ", ") }
            let short = name.components(separatedBy: " - ")[0]
            return [more.isEmpty ? nil : "\(short) has \(more.count) more: \(list(more)).", less.isEmpty ? nil : "\(more.isEmpty ? short : "It") lacks \(less.count): \(list(less))."]
                .compactMap(\.self).joined(separator: " ")
        }
    }

    public let id: World.ID
    public let title, challenge: String
    /// The scenarios whose markers are known.
    public let scenes: [Scene]
    /// The names of those whose markers were never read. They count for nothing here.
    public let unread: [String]
    /// Every marker that any of the scenarios has, once.
    public let all: MarkerCount
    public var isSame: Bool { scenes.allSatisfy { $0.more.isEmpty && $0.less.isEmpty } }

    public init(_ world: World) {
        (id, title, challenge) = (world.id, world.title, world.challenge)
        let known = world.scenes.filter { !$0.markers.isEmpty }.map { (scene: $0, marks: $0.marks) }
        unread = world.scenes.filter(\.markers.isEmpty).map(\.name)
        var order: [Marker] = [], times: [String: Int] = [:]
        for mark in known.flatMap(\.marks) {
            if times[mark.marker] == nil { order.append(mark) }
            times[mark.marker, default: 0] += 1
        }
        all = MarkerCount(order, yours: world.scenes.flatMap { $0.identities ?? [] }.map(\.variable))
        // Held against what more than half of them have. Against all the others, one odd scenario would make every other differ.
        let usual = order.filter { (times[$0.marker] ?? 0) * 2 > known.count }, isUsual = Set(usual.map(\.marker))
        scenes = known.map { scene, marks in
            let own = Set(marks.map(\.marker))
            return Scene(id: scene.id, name: scene.name, count: scene.markerCount, more: marks.filter { !isUsual.contains($0.marker) }, less: usual.filter { !own.contains($0.marker) })
        }
    }

    /// What there is to say about the world in a sentence or two.
    public var words: String {
        guard !scenes.isEmpty else { return "The markers of this world are not known yet. They are read when its challenge is opened on the Arena." }
        let totals = scenes.map(\.count.total), least = totals.min() ?? 0, most = totals.max() ?? 0
        var said = "\(all.words)."
        if scenes.count > 1 {
            said += isSame ? " All \(scenes.count) scenarios have the same ones." : " Not every scenario has all of them: \(least == most ? "each has \(least)" : "they have from \(least) to \(most)")."
        }
        if !unread.isEmpty { said += unread.count == 1 ? " One scenario was not read yet." : " \(unread.count) scenarios were not read yet." }
        return said
    }

    /// One line for each scenario that is not like the others.
    public var differences: [String] { scenes.compactMap(\.difference) }
}

/// Several worlds, or the scenarios of one, each with how many markers it has of every kind.
public struct MarkerComparison: Sendable, Hashable {
    public struct Row: Sendable, Hashable, Identifiable {
        public let id, name: String
        /// The challenge, where the rows come from more than one. Empty otherwise.
        public let challenge: String
        /// How many scenarios it is about.
        public let scenarios: Int
        public let count: MarkerCount
        /// All of those scenarios have the same markers.
        public let isSame: Bool
    }
    public let rows: [Row]
    /// The kinds that any of them has.
    public let kinds: [Marker.Kind]
    private let isOfWorlds: Bool

    /// Worlds whose markers are not known are left out.
    public init(_ worlds: [World]) {
        let known = worlds.map(WorldMarkers.init).filter { !$0.scenes.isEmpty }, isMixed = Set(known.map(\.challenge)).count > 1
        self.init(known.map { Row(id: $0.id, name: $0.title, challenge: isMixed ? $0.challenge : "", scenarios: $0.scenes.count, count: $0.all, isSame: $0.isSame) }, isOfWorlds: true)
    }

    /// The scenarios of one world.
    public init(scenariosOf world: World) {
        self.init(WorldMarkers(world).scenes.map { Row(id: $0.id, name: $0.name, challenge: "", scenarios: 1, count: $0.count, isSame: $0.difference == nil) }, isOfWorlds: false)
    }

    private init(_ rows: [Row], isOfWorlds: Bool) {
        (self.rows, self.isOfWorlds) = (rows, isOfWorlds)
        kinds = Marker.Kind.allCases.filter { kind in rows.contains { !$0.count.things(kind).isEmpty } }
    }

    /// A square such as "5 × 7" is five people in seven forms each.
    public func table(_ table: WorkbenchMap.Table) -> String {
        let isMixed = rows.contains { !$0.challenge.isEmpty }
        let head = (isMixed ? ["Challenge"] : []) + [isOfWorlds ? "World" : "Scenario"] + (isOfWorlds ? ["Scenarios"] : []) + ["Markers"] + kinds.map { Marker.capital($0.many) }
            + [isOfWorlds ? "Same in all" : "Like the others"]
        return table.text([head] + rows.map { row in
            (isMixed ? [row.challenge] : []) + [row.name] + (isOfWorlds ? ["\(row.scenarios)"] : []) + ["\(row.count.total)"] + kinds.map(row.count.sum(of:)) + [row.isSame ? "yes" : "no"]
        })
    }
}
