// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The markers of a whole made-up world: whether all of its scenarios have the same ones and, if not, what each has more
//          or less than most of them, and whom you can set there yourself. Also several worlds side by side as a table. A scenario
//          that was read and has no markers is known, and is not taken for one that nobody has read.
// SRP/DRY check: Pass - counting one list of markers is MarkerCount, the worlds themselves are Dossier's.
import Foundation

public struct WorldMarkers: Sendable, Hashable, Identifiable {
    public struct Scene: Sendable, Hashable, Identifiable {
        public let id, name: String
        public let count: MarkerCount
        /// What it has and most of the others do not, and what it does not have and most of the others do.
        public let more, less: [Marker]
        /// How many of the world's other scenarios have exactly the same markers, and how many others there are.
        public let alike, others: Int

        /// How many it has and how that compares, such as "40 markers, the same as in all others here".
        public var words: String {
            guard count.total > 0 else { return "No markers. The Arena fills nothing in here." }
            let own = "\(count.total) \(count.total == 1 ? "marker" : "markers")"
            if let difference { return "\(own). \(difference)" }
            return own + (others == 0 || alike * 2 <= others ? "" : alike == others ? ", the same as in all others here" : ", the same as in most others here")
        }

        /// Such as "WB1S2 has 1 more: {{till}}. It lacks 2: {{van}}, {{van.name}}." Nil when it is like the others.
        public var difference: String? {
            guard !more.isEmpty || !less.isEmpty else { return nil }
            if count.total == 0 { return "\(name.components(separatedBy: " - ")[0]) has no markers." }
            // One that is nothing like the others would fill a page.
            func list(_ some: [Marker]) -> String { some.prefix(12).map(\.marker).joined(separator: ", ") + (some.count > 12 ? " and \(some.count - 12) more" : "") }
            let short = name.components(separatedBy: " - ")[0]
            return [more.isEmpty ? nil : "\(short) has \(more.count) more: \(list(more)).", less.isEmpty ? nil : "\(more.isEmpty ? short : "It") lacks \(less.count): \(list(less))."]
                .compactMap(\.self).joined(separator: " ")
        }
    }

    /// Somebody you can set yourself, and in which scenarios if not in all of them.
    public struct Settable: Sendable, Hashable, Identifiable {
        public let identity: Challenge.Identity
        /// The short names of the scenarios that have it in just this way. Empty when all have.
        public let only: [String]
        public var id: String { ([identity.variable] + only).joined(separator: " ") }
    }

    public let id: World.ID
    public let title, challenge: String
    /// The scenarios whose markers are known, also those that have none.
    public let scenes: [Scene]
    /// The names of those whose markers were never read. They count for nothing here.
    public let unread: [String]
    /// Every marker that any of the scenarios has, once.
    public let all: MarkerCount
    /// Whom you can set, with the Arena's limits and rules. Nil while no scenario was read since that is kept.
    public let settable: [Settable]?
    public var isSame: Bool { scenes.allSatisfy { $0.alike == $0.others } }

    public init(_ world: World) {
        (id, title, challenge) = (world.id, world.title, world.challenge)
        let known = world.scenes.filter(\.isRead).map { (scene: $0, marks: $0.marks) }
        unread = world.scenes.filter { !$0.isRead }.map(\.name)
        var order: [Marker] = [], times: [String: Int] = [:]
        for mark in known.flatMap(\.marks) {
            if times[mark.marker] == nil { order.append(mark) }
            times[mark.marker, default: 0] += 1
        }
        all = MarkerCount(order, yours: world.scenes.flatMap { $0.identities ?? [] }.map(\.variable))
        settable = Self.settable(world.scenes)
        // Held against what more than half of them have. Against all the others, one odd scenario would make every other differ. Those
        // without any do not count for that, or a few of them would make all the rest look odd.
        let sets = known.map { Set($0.marks.map(\.marker)) }, some = sets.count { !$0.isEmpty }
        let usual = order.filter { (times[$0.marker] ?? 0) * 2 > some }, isUsual = Set(usual.map(\.marker))
        scenes = zip(known, sets).map { one, own in
            Scene(id: one.scene.id, name: one.scene.name, count: one.scene.markerCount, more: one.marks.filter { !isUsual.contains($0.marker) }, less: usual.filter { !own.contains($0.marker) },
                  alike: sets.count { $0 == own } - 1, others: known.count - 1)
        }
    }

    private static func settable(_ scenes: [World.Scene]) -> [Settable]? {
        let known = scenes.filter { $0.identities != nil }
        guard !known.isEmpty else { return nil }
        var order: [Challenge.Identity] = [], names: [Challenge.Identity: [String]] = [:]
        for scene in known {
            for one in scene.identities ?? [] {
                if names[one] == nil { order.append(one) }
                names[one, default: []].append(scene.name.components(separatedBy: " - ")[0])
            }
        }
        return order.map { Settable(identity: $0, only: names[$0]?.count == known.count ? [] : names[$0] ?? []) }
    }

    /// Whom you can set, in a few words: "first, last, email", or with who it is when there are several.
    public var settableWords: String {
        guard let settable else { return "not read yet" }
        var order: [String] = [], fields: [String: [String]] = [:]
        for one in settable {
            if fields[one.identity.variable] == nil { order.append(one.identity.variable) }
            for field in one.identity.fields where fields[one.identity.variable]?.contains(field.name) != true { fields[one.identity.variable, default: []].append(field.name) }
        }
        let parts = order.map { who in (order.count > 1 ? "\(who): " : "") + (fields[who] ?? []).joined(separator: ", ") }
        return parts.isEmpty ? "nobody" : parts.joined(separator: "; ")
    }

    /// What there is to say about the world in a sentence or two.
    public var words: String { scenes.isEmpty ? sameness : ["\(all.words).", sameness].filter { !$0.isEmpty }.joined(separator: " ") }

    /// Only whether all of its scenarios have the same markers. Empty for a world with one scenario that has some.
    public var sameness: String {
        guard !scenes.isEmpty else { return "The markers of this world are not known yet. They are read when its challenge is opened on the Arena." }
        let missing = unread.isEmpty ? nil : unread.count == 1 ? "One scenario was not read yet." : "\(unread.count) scenarios were not read yet."
        guard all.total > 0 else { return ["The Arena fills nothing in here, so a name is written as it is.", missing].compactMap(\.self).joined(separator: " ") }
        let totals = scenes.map(\.count.total), least = totals.min() ?? 0, most = totals.max() ?? 0
        let same = isSame ? "\(scenes.count == 2 ? "Both" : "All \(scenes.count)") scenarios have the same ones." : "Not every scenario has all of them: \(least == most ? "each has \(least)" : "they have from \(least) to \(most)")."
        return [scenes.count > 1 ? same : nil, missing].compactMap(\.self).joined(separator: " ")
    }

    /// One line for each scenario that is not like the others.
    public var differences: [String] { scenes.compactMap(\.difference) }
}

/// Several worlds, each with how many markers it has of every kind.
public struct MarkerComparison: Sendable, Hashable {
    public struct Row: Sendable, Hashable, Identifiable {
        public let id, name: String
        /// The challenge, where the rows come from more than one. Empty otherwise.
        public let challenge: String
        /// How many scenarios it is about.
        public let scenarios: Int
        public let count: MarkerCount
        /// Whom you can set yourself, in a few words.
        public let settable: String
        /// All of those scenarios have the same markers.
        public let isSame: Bool
    }
    public let rows: [Row]
    /// The kinds that any of them has.
    public let kinds: [Marker.Kind]

    /// Worlds whose markers are not known are left out.
    public init(_ worlds: [World]) {
        let known = worlds.map(WorldMarkers.init).filter { !$0.scenes.isEmpty }, isMixed = Set(known.map(\.challenge)).count > 1
        let rows = known.map { Row(id: $0.id, name: $0.title, challenge: isMixed ? $0.challenge : "", scenarios: $0.scenes.count, count: $0.all, settable: $0.settableWords, isSame: $0.isSame) }
        self.rows = rows
        kinds = Marker.Kind.allCases.filter { kind in rows.contains { !$0.count.things(kind).isEmpty } }
    }

    /// A square such as "5 × 7" is five people in seven forms each.
    public func table(_ table: WorkbenchMap.Table) -> String {
        let isMixed = rows.contains { !$0.challenge.isEmpty }
        let head = (isMixed ? ["Challenge"] : []) + ["World", "Scenarios"] + kinds.map { Marker.capital($0.many) }
            + ["You can set", "Markers", "Same in all"]
        return table.text([head] + rows.map { row in
            (isMixed ? [row.challenge] : []) + [row.name, "\(row.scenarios)"] + kinds.map(row.count.sum(of:)) + [row.settable, "\(row.count.total)", row.isSame ? "yes" : "no"]
        })
    }
}
