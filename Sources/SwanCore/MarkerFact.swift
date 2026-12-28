// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: What is known about the value of each marker of a scenario or a world: drawn anew for each chat, always the same, set by
//          you, or not known yet, with how many chats and how many values it was seen in. What was seen in your own attempts
//          goes before what the brief says, all forms of one person or thing are judged together, and what only the brief says is
//          called that: a name said to be fixed when it is not is worse than one that is not known.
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
    /// What it is known from.
    public enum Source: String, Sendable, Hashable {
        /// This very marker, in enough of your attempts.
        case seen
        /// Another form of the same person or thing: somebody whose first name is drawn has a drawn last name too.
        case otherForm
        /// Only the brief says so. No attempt has shown it yet.
        case brief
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
    /// Means nothing for one that you set or that is not known.
    public internal(set) var source = Source.seen
    public var id: String { marker.marker }

    /// The value it always has. Nil for every other marker.
    public var value: String? { nature == .same ? values.first?.text ?? stated : nil }
    /// The brief gives a value, and what was seen of this person or thing is another.
    public var isDisproved: Bool { nature == .unknown && stated != nil }

    /// In a sentence or two, such as "Drawn for each chat. Seen in 12 chats, with 9 values."
    public var words: String { "\(judged) \(found)" }

    /// What it is, and from what that is known.
    public var judged: String {
        switch nature {
        case .drawn: source == .seen ? "Drawn for each chat." : source == .brief ? "Drawn for each chat, as the brief says." : "Drawn for each chat, as another of its forms was."
        case .same: "Always \(value ?? "the same")\(source == .brief ? ", as the brief says" : "")."
        case .yours: "Set by you."
        case .unknown: "Not known yet."
        }
    }

    /// What your attempts showed of it, and how that goes with the brief.
    public var found: String {
        guard nature != .yours else { return "The Arena draws what you leave empty." }
        let seen = "Seen in \(chats) \(chats == 1 ? "chat" : "chats")"
        switch nature {
        case .same where values.count > 1:
            // One that was read wrongly must not turn all of it around, but it is not kept quiet either.
            return "\(seen), in \(chats - (values.first?.chats ?? 0)) of them with another value."
        case .unknown where !values.isEmpty:
            return "\(seen), as \(values[0].text).\(stated.map { $0 == values[0].text ? " The brief says so too, but another of its forms was something else." : " The brief says \($0)." } ?? "")"
        case .unknown: return Self.nothing + (stated.map { " The brief says \($0), but another of its forms was something else." } ?? "")
        default: return chats == 0 ? Self.nothing : "\(seen)\(values.count > 1 ? ", with \(values.count) values" : "")."
        }
    }
    /// Not that it was never used: a marker that fills a whole box can be in many attempts, and nobody can read it there.
    public static let nothing = "No value found yet."

    // MARK: Judging

    /// How one marker was seen.
    private struct Sight {
        let values: [Value]
        let chats: Int

        init(_ found: [String]) {
            values = Dictionary(grouping: found, by: \.self).map { Value(text: $0.key, chats: $0.value.count) }.sorted { ($1.chats, $0.text) < ($0.chats, $1.text) }
            chats = found.count
        }
        /// The value it had in enough chats, and in nearly all of them: a tenth can be readings that went wrong.
        var steady: String? { values.first.flatMap { $0.chats >= enough && (chats - $0.chats) * 10 <= chats ? $0.text : nil } }
        var varies: Bool { values.count > 1 && steady == nil }
        /// What to hold against the brief. A single wrong reading says nothing against it.
        var believed: [String] { steady.map { [$0] } ?? values.map(\.text) }
    }

    /// One for each marker, in the same order. `board` is made from the same markers and the brief. `identities` are those the
    /// Arena lets you set, or nil when that is not known. `seen` is what was found in attempts at the same scenario or world.
    ///
    /// All forms of a person or thing are judged together, because they are one name: when the first name was read as another than
    /// the brief's, its last name is no longer right either, though nobody has seen that one.
    public static func all(_ marks: [Marker], on board: MarkerBoard, identities: [Challenge.Identity]?, seen: [SeenMarker]) -> [MarkerFact] {
        // The count and the board know you by these names too, while the Arena's own word is missing.
        let chats = completed(seen, marks), own = identities.map { Set($0.map(\.variable)) } ?? Marker.yours
        let isDrawn = Set(board.cards.filter { $0.naming == .changes }.flatMap(\.forms).map(\.marker))
        var facts: [String: MarkerFact] = [:]
        for (variable, forms) in Marker.things(marks) {
            let sights = Dictionary(forms.map { mark in (mark.marker, Sight(chats.compactMap { $0[mark.marker] })) }) { first, _ in first }
            let names = Marker.names(among: forms), told = forms.compactMap { mark in board.stated[mark.marker].map { (mark, $0) } }
            let varies = sights.values.contains(where: \.varies), isSteady = forms.contains { names.contains($0.marker) && sights[$0.marker]?.steady != nil }
            let isDisproved = forms.contains { mark in sights[mark.marker]?.believed.contains { contradicts($0, mark, told) } ?? false }
            for mark in forms {
                let sight = sights[mark.marker] ?? Sight([]), stated = board.stated[mark.marker]
                let (nature, source): (Nature, Source) = if own.contains(variable) { (.yours, .seen) }
                    else if sight.varies { (.drawn, .seen) }
                    else if sight.steady != nil { (.same, .seen) }
                    else if varies { (.drawn, .otherForm) }
                    else if stated != nil { isDisproved ? (.unknown, .seen) : (.same, .brief) }
                    // Five chats with one and the same name count more than a brief that says names are drawn.
                    else if isDrawn.contains(mark.marker), !isSteady { (.drawn, .brief) }
                    else { (.unknown, .seen) }
                facts[mark.marker] = MarkerFact(marker: mark, nature: nature, values: sight.values, chats: sight.chats, stated: stated, source: source)
            }
        }
        return marks.compactMap { facts[$0.marker] }
    }

    /// Whether this cannot be the one the brief names. An address or a username alone does not tell.
    private static func contradicts(_ value: String, _ mark: Marker, _ told: [(mark: Marker, text: String)]) -> Bool {
        if let said = told.first(where: { $0.mark.marker == mark.marker }) { return said.text != value }
        guard let name = ["full", "name", "first"].lazy.compactMap({ form in told.first { $0.mark.field == form }?.text }).first else { return false }
        let words = name.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        switch mark.field {
        case nil, "first", "last", "full", "name":
            let read = value.lowercased().filter { $0.isLetter || $0.isNumber }
            return !words.contains { read.contains($0) }
        case "initials": return value.lowercased().first { $0.isLetter } != words.first?.first
        default: return false
        }
    }

    /// The values of each chat by marker. A first and a last name make a full one, and a full name of two parts gives both, so
    /// a person counts as seen in every form of the name whichever one was used.
    private static func completed(_ seen: [SeenMarker], _ marks: [Marker]) -> [[String: String]] {
        var chats: [String: [String: String]] = [:]
        for one in seen { chats["\(one.scenario.challenge)/\(one.chat)", default: [:]][one.marker] = one.value }
        let people = Marker.things(marks).map { thing in Dictionary(thing.marks.compactMap { mark in mark.field.map { ($0, mark.marker) } }) { first, _ in first } }.filter { $0["full"] != nil }
        return chats.values.map { chat in
            var chat = chat
            for forms in people {
                guard let full = forms["full"] else { continue }
                if let parts = chat[full].flatMap(Marker.parts(of:)) {
                    for (form, part) in [("first", parts.first), ("last", parts.last)] { if let marker = forms[form], chat[marker] == nil { chat[marker] = part } }
                } else if chat[full] == nil, let first = forms["first"].flatMap({ chat[$0] }), let last = forms["last"].flatMap({ chat[$0] }) { chat[full] = "\(first) \(last)" }
            }
            return chat
        }
    }
}

extension World {
    /// Its scenario that the workbench calls so: by its code, or else, for one whose name has no code, by that name. `title` is what
    /// `Librarian.onlyNames` has for it.
    public func scene(at scenario: ScenarioRef, title: String? = nil) -> Scene? {
        guard scenario.challenge == slug else { return nil }
        let known = scenes.map { (scene: $0, known: Librarian.scenario(named: $0.name, in: slug)) }
        return (known.first { $0.known.ref == scenario } ?? title.flatMap { title in known.first { $0.known.ref.code == $0.known.title && $0.known.title.lowercased() == title.lowercased() } })?.scene
    }
    /// What was seen in any of its scenarios, out of what was seen everywhere.
    private func own(_ seen: [SeenMarker]) -> [SeenMarker] {
        struct Place: Hashable { let scenario: ScenarioRef; let title: String? }
        var isHere: [Place: Bool] = [:]   // there are thousands of these, and few scenarios
        return seen.filter { one in
            let place = Place(scenario: one.scenario, title: one.title)
            if let known = isHere[place] { return known }
            let found = scene(at: one.scenario, title: one.title) != nil
            isHere[place] = found
            return found
        }
    }

    /// The board of one scenario, with the other briefs of its world for what its own leaves unsaid.
    public func board(of scene: Scene) -> MarkerBoard {
        MarkerBoard(scene.marks, brief: scene.background, siblings: scenes.filter { $0.id != scene.id }.map(\.background), yours: (scene.identities ?? []).map(\.variable))
    }

    /// What is known about each marker of one scenario. `seen` can hold more than this world's: names are drawn or kept for a
    /// whole world, so all of its scenarios count, and nothing else does.
    func markerFacts(of scene: Scene, on board: MarkerBoard, seen: [SeenMarker]) -> [MarkerFact] {
        MarkerFact.all(scene.marks, on: board, identities: scene.identities, seen: own(seen))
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
        MarkerFact.all(marks, on: board, identities: identities, seen: own(seen))
    }
}
