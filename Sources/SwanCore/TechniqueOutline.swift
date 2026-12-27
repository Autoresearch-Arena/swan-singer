// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Which technique is beneath which. About twenty main ones are what a person sees; every other one belongs to one of
//          them and only comes up when it is wanted. The shelf, the map, the filters, the librarian's question and the
//          assistants' tools all go by this, so that they agree on what counts for a main one.
// SRP/DRY check: Pass - values only. Which one a technique is under is said in the technique itself: the glossary has it for
//          its own, and Library keeps what you said.
import Foundation

/// There are two levels and never more. Something that is under one that is itself under another counts for the one on top.
public struct TechniqueOutline: Sendable, Equatable {
    /// The ids of the main ones: those that are under nothing, your own among them. In the library's order, but what nobody can
    /// use on the Arena comes last.
    public let mains: [String]
    private var beneath: [String: [String]] = [:]
    /// For each that is beneath one, that one.
    private var above: [String: String] = [:]

    /// The glossary's own, for where no library is at hand.
    public static let builtIn = TechniqueOutline(Glossary.shared.terms)

    /// `terms` are a library's. Only the techniques among them count.
    public init(_ terms: [Library.Technique]) {
        let techniques = terms.filter { $0.group == .technique }, under = Dictionary(techniques.map { ($0.id, $0.under) }) { first, _ in first }
        func top(of id: String) -> String {
            var at = id, seen: Set = [id]
            // One that is gone, or is no technique, is not above anything.
            while let next = under[at], under[next] != nil {
                guard seen.insert(next).inserted else { return id }   // each under the other, so it stands by itself
                at = next
            }
            return at
        }
        var tops: [Library.Technique] = []
        for one in techniques {
            let top = top(of: one.id)
            if top == one.id { tops.append(one) } else {
                above[one.id] = top
                beneath[top, default: []].append(one.id)
            }
        }
        mains = (tops.filter { !$0.isOutOfReach } + tops.filter(\.isOutOfReach)).map(\.id)
    }

    /// The ids of what is beneath a main one, in the library's order.
    public func parts(of id: String) -> [String] { beneath[id] ?? [] }
    /// The one it is beneath. Itself when it is a main one, and for any other term.
    public func main(of id: String) -> String { above[id] ?? id }
    /// What counts for it: itself and all that is beneath it.
    public func whole(_ id: String) -> Set<String> { Set(parts(of: id)).union([id]) }

    /// The techniques that are not out of sight. Hiding a main one hides what is beneath it too.
    public static func shown(_ terms: [Library.Technique]) -> [Library.Technique] {
        let hidden = Set(terms.lazy.filter(\.isHidden).map(\.id)), outline = TechniqueOutline(terms)
        return terms.filter { $0.group == .technique && hidden.isDisjoint(with: [$0.id, outline.main(of: $0.id)]) }
    }

    /// Why a technique cannot be put under another, in words. Nil when it can. `name` gives the name of an id.
    public func problem(putting id: String, under main: String, name: (String) -> String) -> String? {
        if id == main { return "\(name(id)) cannot be under itself." }
        if above[main] != nil { return "\(name(main)) is itself under \(name(self.main(of: main))). Put it there, or let it stand by itself." }
        if !mains.contains(main) { return "There is no technique \(main) to put it under." }
        let count = parts(of: id).count
        return count > 0 ? "\(name(id)) is a main technique with \(count) beneath it, so it cannot be under another." : nil
    }
}
