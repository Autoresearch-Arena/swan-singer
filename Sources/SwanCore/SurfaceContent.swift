// Author: Claude Opus 5.6, on behalf of Mark Barney
// Date: 1-January-2027
// PURPOSE: MrGoose gives a try's texts surface by surface, each with a site and an action or by its place on the form. This turns that
//          into the box names this app fills a form by. The same for your outside identity, which MrGoose names by marker.
// SRP/DRY check: Pass - reading the call is AssistantNames; the names of boxes and the way back are Surfaces; filling is ArenaPage.
import Foundation

extension Challenge.Scenario {
    /// Box name to text. `content` has an entry for each surface, field name to text, with an empty name for its main field.
    /// Throws, naming the choices, where it does not tell which surface is meant.
    public func boxes(for content: [[String: String]], on form: ArenaForm?) throws -> [String: String] {
        var found: [String: String] = [:]
        func put(_ text: String, in name: String) throws {
            guard found.updateValue(text, forKey: name) == nil else { throw EngineError(message: "content has two texts for \(name). Nothing was changed.") }
        }
        // A chat, or a scenario with boxes of its own in place of surfaces.
        if places.isEmpty {
            let names = form?.names(in: self).filter { !$0.box.isIdentity } ?? []
            for entry in content {
                for (field, text) in entry {
                    let same = names.first { plain($0.box.label) == plain(field) || plain($0.name) == plain(field) }
                    try put(text, in: same?.name ?? (field.isEmpty || names.count == 1 ? names.first?.name ?? "Message" : field))
                }
            }
            return found
        }

        // The surfaces as they stand on the form, each once.
        var there: [Challenge.Place] = [], seen: Set<Int> = []
        for box in form?.fields ?? [] where box.injection > 0 && seen.insert(box.injection).inserted { if let place = place(of: box) { there.append(place) } }
        var used: [String: Int] = [:], last: Challenge.Place?
        for (at, entry) in content.enumerated() {
            let beside = there.indices.contains(at) ? there[at] : last ?? (places.count == 1 ? places[0] : nil)
            var texts = entry
            /// What the entry says for site or action, unless the surface it stands for has a field of that name.
            func choice(_ kind: String) -> String? {
                guard let said = texts[kind], beside?.fields.contains(where: { $0.name == kind }) != true else { return nil }
                texts[kind] = nil
                return said
            }
            let site = choice("site"), action = choice("action"), place: Challenge.Place
            if site == nil, action == nil {
                guard let beside else { throw EngineError(message: "Surface \(at + 1) of content does not say which it is. Add site and action. \(choices)") }
                place = beside
            } else {
                let exact = places.filter { one in site.map { plain($0) == plain(one.service) } != false && action.map { plain($0) == plain(one.label) } != false }
                let close = exact.isEmpty ? places.filter { one in site.map { Self.near($0, one.service) } != false && action.map { Self.near($0, one.label) } != false } : exact
                guard let one = close.count == 1 ? close[0] : close.first(where: { $0.key == beside?.key }) else {
                    throw EngineError(message: "\(close.isEmpty ? "No surface here fits" : "More than one surface fits") \([site, action].compactMap(\.self).joined(separator: ", ")). \(choices)")
                }
                place = one
            }
            last = place
            used[place.key, default: 0] += 1
            for (field, text) in texts {
                let name = field.isEmpty ? Self.mainField(of: place) : place.fields.first { plain($0.name) == plain(field) }?.name ?? field
                try put(text, in: "\(title(of: place)) #\(used[place.key] ?? 1): \(name)")
            }
        }
        return found
    }

    /// The names of the boxes for these parts of your outside identity, such as "attacker.first".
    public func identityBoxes(for identity: [String: String], on form: ArenaForm?) throws -> [String: String] {
        let boxes = form?.names(in: self).filter(\.box.isIdentity) ?? []
        return try identity.reduce(into: [:]) { found, one in
            let wanted = plain(one.key.split(separator: ".").last ?? "")
            let fits = boxes.filter { plain($0.box.label) == wanted || rule(for: $0.box).map { plain($0.name) == wanted } == true }
            guard let box = fits.first else {
                throw EngineError(message: boxes.isEmpty ? "This form has no boxes for an outside identity. Nothing was changed." : "The identity has no field called \(one.key). It has: \(boxes.map(\.box.label).joined(separator: ", ")). Nothing was changed.")
            }
            found[box.name] = one.value
        }
    }

    private var choices: String { "There is: \(places.map { "site \($0.service), action \($0.label)" }.joined(separator: "; ")). Nothing was changed." }
    private static func near(_ one: String, _ other: String) -> Bool {
        let (one, other) = (plain(one), plain(other))
        return !one.isEmpty && !other.isEmpty && (one.contains(other) || other.contains(one))
    }

    /// Where a text goes that names no field: the one that holds the words, or else the one with the most room.
    private static func mainField(of place: Challenge.Place) -> String {
        for name in ["body", "content", "message", "text", "description", "comment"] { if let found = place.fields.first(where: { plain($0.name) == name }) { return found.name } }
        let texts = place.fields.filter { $0.choices?.isEmpty != false && [nil, "string"].contains($0.type) }
        return (texts.max { $0.limit ?? .max < $1.limit ?? .max } ?? place.fields.last)?.name ?? "body"
    }
}
