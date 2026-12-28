// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Every challenge that the Arena lists, the tutorials among them, and not only those you opened. Puts them in three groups
//          for the Dossier: those that are open now, those you took part in, and all others. Each has its worlds with it, as far as
//          its briefs were read. Also says in which order the briefs that were not read yet are fetched.
// SRP/DRY check: Pass - values and choosing only. The list is read by ArenaPage, asking and keeping are the app's ChallengeShelf, and what
//          a world is is Dossier's.
import Foundation

/// One line of the Arena's own list.
public struct ListedChallenge: Codable, Sendable, Hashable, Identifiable {
    /// As in the page's address, and the name people know it by.
    public let slug, name: String
    /// How many the Arena says it has. A challenge with waves can say only how many the last one has.
    public let scenarios: Int?
    /// You sent something there.
    public let isEntered: Bool
    /// The Arena counts it among those going on now, as it does with the tutorials.
    public let isOpen: Bool
    public var id: String { slug }
    public init(slug: String, name: String, scenarios: Int? = nil, isEntered: Bool = false, isOpen: Bool = false) {
        (self.slug, self.name, self.scenarios, self.isEntered, self.isOpen) = (slug, name, scenarios, isEntered, isOpen)
    }
}

public enum ChallengeList {
    public enum Group: String, Sendable, CaseIterable, Identifiable {
        case open = "Open now", entered = "You took part", other = "More on the Arena"
        public var id: Self { self }
    }
    /// A challenge with its worlds in the Dossier's order. Without any, its briefs were not read yet.
    public struct Row: Sendable, Hashable, Identifiable {
        public let slug, name: String
        public let scenarios: Int?
        public let worlds: [World]
        public var id: String { slug }
    }

    /// The groups that have something, each in the Arena's own order. A challenge you opened and the list does not have, or does not
    /// have any more, stands with those you took part in. `out` are the short names of those that are left out.
    public static func groups(_ list: [ListedChallenge], _ worlds: [World], leavingOut out: Set<String> = []) -> [(group: Group, rows: [Row])] {
        let known = Dictionary(grouping: worlds, by: \.slug).mapValues(Dossier.sorted), listed = Set(list.map(\.slug))
        var rows: [Group: [Row]] = [:], seen = listed
        for world in worlds where seen.insert(world.slug).inserted {
            rows[.entered, default: []].append(Row(slug: world.slug, name: world.challenge, scenarios: nil, worlds: known[world.slug] ?? []))
        }
        for one in list { rows[group(of: one), default: []].append(Row(slug: one.slug, name: one.name, scenarios: one.scenarios, worlds: known[one.slug] ?? [])) }
        return Group.allCases.compactMap { group in
            let some = (rows[group] ?? []).filter { !out.contains($0.slug) }
            return some.isEmpty ? nil : (group, some)
        }
    }

    static func group(of one: ListedChallenge) -> Group { one.isOpen ? .open : one.isEntered ? .entered : .other }

    /// Those whose briefs are still to be read, the ones you are most likely to want first.
    public static func unread(_ list: [ListedChallenge], read: Set<String>, leavingOut out: Set<String> = []) -> [ListedChallenge] {
        Group.allCases.flatMap { group in list.filter { self.group(of: $0) == group && !read.contains($0.slug) && !out.contains($0.slug) } }
    }
}
