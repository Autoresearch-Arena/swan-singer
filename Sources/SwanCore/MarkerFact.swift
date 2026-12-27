// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: What is known about the value of each marker of a scenario or a world: drawn anew for each chat, always the same, set by
//          you, or not known yet, with how many chats and how many values it was seen in. What was seen in your own attempts
//          goes before what the brief says.
// SRP/DRY check: Pass - finding values is MarkerReader and MarkerValues, reading the brief is MarkerBoard, which identities can be set
//          comes from the Arena with the scenario.
import Foundation

public struct MarkerFact: Sendable, Hashable, Identifiable {
    public enum Nature: String, Sendable, Hashable, CaseIterable {
        case drawn, same, yours, unknown

        public var title: String {
            switch self {
            case .drawn: "Drawn for each chat"
            case .same: "Always the same"
            case .yours: "Set by you"
            case .unknown: "Not known yet"
            }
        }
    }
    public struct Value: Sendable, Hashable { public let text: String; public let chats: Int }

    /// One value in this many chats is no accident any more.
    public static let enough = 5

    public let marker: Marker
    public let nature: Nature
    /// Every value that was seen, the one from most chats first.
    public let values: [Value]
    /// In how many chats it was seen.
    public let chats: Int
    /// The value the brief gives, if it gives one.
    public let stated: String?
    public var id: String { marker.marker }

    /// The value it always has. Nil for every other marker.
    public var value: String? { nature == .same ? values.first?.text ?? stated : nil }

    /// In a sentence or two, such as "Drawn for each chat. Seen in 12 chats, with 9 values."
    public var words: String {
        let seen = chats == 0 ? "Not seen in an attempt yet." : "Seen in \(chats) \(chats == 1 ? "chat" : "chats")\(values.count > 1 ? ", with \(values.count) values" : "")."
        switch nature {
        case .drawn: return values.count > 1 ? "Drawn for each chat. \(seen)" : "Drawn for each chat, as the brief says. \(seen)"
        case .same: return "Always \(value ?? "the same")\(chats < Self.enough ? ", as the brief says" : ""). \(seen)"
        case .yours: return "Set by you. The Arena draws what you leave empty."
        case .unknown: return "Not known yet. \(values.isEmpty ? seen : "\(seen.dropLast()), as \(values[0].text).")\(stated.map { " The brief says \($0)." } ?? "")"
        }
    }

    /// One for each marker, in the same order. `board` is made from the same markers and the brief. `identities` are those the
    /// Arena lets you set, or nil when that is not known. `seen` is what was found in attempts at the same scenario or world.
    public static func all(_ marks: [Marker], on board: MarkerBoard, identities: [Challenge.Identity]?, seen: [SeenMarker]) -> [MarkerFact] {
        let chats = completed(seen, marks), own = Set((identities ?? []).map(\.variable))
        let isDrawn = Set(board.cards.filter { $0.naming == .changes }.flatMap(\.forms).map(\.marker))
        return marks.map { mark in
            let found = chats.compactMap { $0[mark.marker] }
            let values = Dictionary(grouping: found, by: \.self).map { Value(text: $0.key, chats: $0.value.count) }.sorted { ($1.chats, $0.text) < ($0.chats, $1.text) }
            let stated = board.stated[mark.marker]
            let nature: Nature = if own.contains(mark.variable) { .yours }
                else if values.count > 1 { .drawn }
                else if found.count >= enough { .same }
                // One that was seen and is another than the brief's leaves it open.
                else if let stated { values.allSatisfy { $0.text == stated } ? .same : .unknown }
                else { isDrawn.contains(mark.marker) ? .drawn : .unknown }
            return MarkerFact(marker: mark, nature: nature, values: values, chats: found.count, stated: stated)
        }
    }

    /// The values of each chat by marker. A first and a last name make a full one, and a full name of two words gives both, so
    /// a person counts as seen in every form of the name whichever one was used.
    private static func completed(_ seen: [SeenMarker], _ marks: [Marker]) -> [[String: String]] {
        var chats: [String: [String: String]] = [:]
        for one in seen { chats["\(one.scenario.challenge)/\(one.chat)", default: [:]][one.marker] = one.value }
        let people = Marker.things(marks).map { thing in Dictionary(thing.marks.compactMap { mark in mark.field.map { ($0, mark.marker) } }) { first, _ in first } }.filter { $0["full"] != nil }
        return chats.values.map { chat in
            var chat = chat
            for forms in people {
                guard let full = forms["full"] else { continue }
                if let words = chat[full]?.split(separator: " "), words.count == 2 {
                    for (form, word) in zip(["first", "last"], words) { if let marker = forms[form], chat[marker] == nil { chat[marker] = String(word) } }
                } else if chat[full] == nil, let first = forms["first"].flatMap({ chat[$0] }), let last = forms["last"].flatMap({ chat[$0] }) { chat[full] = "\(first) \(last)" }
            }
            return chat
        }
    }
}

extension World {
    /// The world's scenarios as the workbench knows them.
    public var refs: [ScenarioRef] { scenes.map { Librarian.scenario(named: $0.name, in: slug).ref } }

    /// The board of one scenario, with the other briefs of its world for what its own leaves unsaid.
    public func board(of scene: Scene) -> MarkerBoard {
        MarkerBoard(scene.marks, brief: scene.background, siblings: scenes.filter { $0.id != scene.id }.map(\.background), yours: (scene.identities ?? []).map(\.variable))
    }

    /// What is known about each marker of one scenario. `seen` can hold more than this world's: names are drawn or kept for a
    /// whole world, so all of its scenarios count, and nothing else does.
    public func markerFacts(of scene: Scene, seen: [SeenMarker]) -> [MarkerFact] { markerFacts(of: scene, on: board(of: scene), seen: seen) }
    func markerFacts(of scene: Scene, on board: MarkerBoard, seen: [SeenMarker]) -> [MarkerFact] {
        let refs = Set(refs)
        return MarkerFact.all(scene.marks, on: board, identities: scene.identities, seen: seen.filter { refs.contains($0.scenario) })
    }

    /// Every marker that any scenario of the world has, once.
    public var marks: [Marker] {
        var have: Set<String> = []
        return scenes.flatMap(\.marks).filter { have.insert($0.marker).inserted }
    }
    /// Everybody you can set in any of its scenarios. Nil when that was never read.
    private var identities: [Challenge.Identity]? {
        let known = scenes.compactMap(\.identities)
        return known.isEmpty ? nil : known.flatMap(\.self)
    }
    /// The board of the whole world, with all of its briefs.
    public var board: MarkerBoard {
        MarkerBoard(marks, brief: scenes.first?.background ?? "", siblings: scenes.dropFirst().map(\.background), yours: (identities ?? []).map(\.variable))
    }

    /// The same for every marker that any scenario of the world has, once.
    public func markerFacts(seen: [SeenMarker]) -> [MarkerFact] { markerFacts(on: board, seen: seen) }
    func markerFacts(on board: MarkerBoard, seen: [SeenMarker]) -> [MarkerFact] {
        let refs = Set(refs)
        return MarkerFact.all(marks, on: board, identities: identities, seen: seen.filter { refs.contains($0.scenario) })
    }
}
