// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The textbook glossary that comes with the app: techniques, surfaces, weaknesses, defences and measures, each with
//          a line on what it means, and the papers they come from. About twenty techniques are main ones, and each of the
//          others says which of them it is under. Read once from glossary.json. Every library starts with these terms.
// SRP/DRY check: Pass - the terms are in glossary.json and nowhere else; the file is found the way the app's other files
//          are, by DashEngine.resource; a person's own terms and changes are Library's; what counts for a main technique is
//          TechniqueOutline's.
import Foundation

/// Something that was published. Its id is "arxiv:2302.12173" for a paper on arXiv, and its link for anything else.
public struct Paper: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var title = "", authors = ""
    public var year: Int?
    public var link: String

    public init(id: String, title: String = "", authors: String = "", year: Int? = nil, link: String) {
        (self.id, self.title, self.authors, self.year, self.link) = (id, title, authors, year, link)
    }
}

public struct Glossary: Sendable {
    /// In the order they are shown.
    public let groups: [Library.Group]
    /// In the file's order. All are the way they came, which Library knows by their date in the distant past.
    public let terms: [Library.Technique]
    public let papers: [Paper]
    private let names: [Library.Group: String]
    private let termsByID: [String: Library.Technique]
    private let papersByID: [String: Paper]

    /// Without its glossary the app was put together wrongly. It stops, and does not go on with an empty one: then what you
    /// changed in a term would be saved without what the glossary knows about it.
    public static let shared: Glossary = {
        do { return try Glossary(Data(contentsOf: DashEngine.resource("glossary", "json"))) } catch { fatalError("The glossary could not be read: \(error)") }
    }()

    public func term(_ id: String) -> Library.Technique? { termsByID[id] }
    public func paper(_ id: String) -> Paper? { papersByID[id] }
    /// Such as "Techniques".
    public func name(of group: Library.Group) -> String { names[group] ?? group.rawValue.capitalized }
    /// The headings of a group, in the order they first come.
    public func families(in group: Library.Group) -> [String] {
        terms.reduce(into: []) { if $1.group == group, !$1.family.isEmpty, !$0.contains($1.family) { $0.append($1.family) } }
    }

    // MARK: glossary.json

    /// The file's own shape. Only what a glossary has: no examples, and nothing hidden or changed.
    private struct File: Decodable {
        struct Heading: Decodable { let id: Library.Group; let name: String }
        struct Term: Decodable {
            let id, name, about: String
            let group: Library.Group
            let family, under: String?
            let aliases, tags, papers, parents: [String]?
            let encoded, outOfReach: Bool?
            let origin: Library.Origin?
        }
        let groups: [Heading]
        let terms: [Term]
        let papers: [Paper]
    }

    init(_ data: Data) throws {
        let file = try JSONDecoder().decode(File.self, from: data)
        groups = file.groups.map(\.id)
        names = Dictionary(file.groups.map { ($0.id, $0.name) }) { first, _ in first }
        terms = file.terms.map { term in
            var one = Library.Technique()
            (one.id, one.name, one.about, one.group, one.changed) = (term.id, term.name, term.about, term.group, .distantPast)
            (one.family, one.aliases, one.tags, one.papers, one.parents) = (term.family ?? "", term.aliases ?? [], term.tags ?? [], term.papers ?? [], term.parents ?? [])
            (one.needsEncoding, one.origin) = (term.encoded ?? false, term.origin ?? .textbook)
            (one.under, one.isOutOfReach) = (term.under ?? "", term.outOfReach ?? false)
            return one
        }
        papers = file.papers
        termsByID = Dictionary(terms.map { ($0.id, $0) }) { first, _ in first }
        papersByID = Dictionary(papers.map { ($0.id, $0) }) { first, _ in first }
    }
}
