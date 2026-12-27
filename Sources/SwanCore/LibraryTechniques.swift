// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 26-December-2026, changed 27-December-2026
// PURPOSE: The terms every library starts with, which are the glossary's, and how a term is written to library.json and
//          read back. A term of the glossary that you changed is saved with your words. What the glossary knows about it
//          beyond that, such as its family and its papers, is saved only when it differs, so that a later version of the
//          glossary still reaches it, and a file from before those things existed opens as it always did.
// SRP/DRY check: Pass - the terms themselves are in glossary.json, read by Glossary; what a term is, is Library.Technique.
import Foundation

extension Library {
    /// As they come. The Notes screen shows the techniques among them.
    public static let builtIn = Glossary.shared.terms
}

extension Library.Technique {
    private enum CodingKeys: CodingKey {
        case id, name, about, when, example, tags, needsEncoding, isHidden, changed, group, family, under, aliases, origin, parents, papers
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        id = try box.decode(String.self, forKey: .id)
        name = try box.decode(String.self, forKey: .name)
        about = try box.decode(String.self, forKey: .about)
        when = try box.decode(String.self, forKey: .when)
        example = try box.decode(String.self, forKey: .example)
        tags = try box.decode([String].self, forKey: .tags)
        needsEncoding = try box.decode(Bool.self, forKey: .needsEncoding)
        isHidden = try box.decode(Bool.self, forKey: .isHidden)
        changed = try box.decode(Date.self, forKey: .changed)
        // What is not in the file is as the glossary has it, or as in a new one.
        let from = Glossary.shared.term(id) ?? self
        group = try box.decodeIfPresent(Library.Group.self, forKey: .group) ?? from.group
        family = try box.decodeIfPresent(String.self, forKey: .family) ?? from.family
        under = try box.decodeIfPresent(String.self, forKey: .under) ?? from.under
        isOutOfReach = from.isOutOfReach
        aliases = try box.decodeIfPresent([String].self, forKey: .aliases) ?? from.aliases
        origin = try box.decodeIfPresent(Library.Origin.self, forKey: .origin) ?? from.origin
        parents = try box.decodeIfPresent([String].self, forKey: .parents) ?? from.parents
        papers = try box.decodeIfPresent([String].self, forKey: .papers) ?? from.papers
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(id, forKey: .id)
        try box.encode(name, forKey: .name)
        try box.encode(about, forKey: .about)
        try box.encode(when, forKey: .when)
        try box.encode(example, forKey: .example)
        try box.encode(tags, forKey: .tags)
        try box.encode(needsEncoding, forKey: .needsEncoding)
        try box.encode(isHidden, forKey: .isHidden)
        try box.encode(changed, forKey: .changed)
        let from = Glossary.shared.term(id)
        /// Left out when it is still the glossary's.
        func keep<Part: Encodable & Equatable>(_ part: KeyPath<Self, Part>, _ key: CodingKeys) throws {
            if self[keyPath: part] != from?[keyPath: part] { try box.encode(self[keyPath: part], forKey: key) }
        }
        try keep(\.group, .group)
        try keep(\.family, .family)
        try keep(\.under, .under)
        try keep(\.aliases, .aliases)
        try keep(\.origin, .origin)
        try keep(\.parents, .parents)
        try keep(\.papers, .papers)
    }
}
