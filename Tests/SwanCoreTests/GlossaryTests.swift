// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks that a glossary is read whole, and that the one that comes with the app holds together: every id once,
//          every paper and parent there, a meaning for every term and no examples. Does not count on how many terms it has,
//          but on how many of the techniques a person has to take in.
// SRP/DRY check: Pass - how terms are kept and changed in a library is LibraryTests.
import Foundation
import Testing
@testable import SwanCore

@Test func aGlossaryIsReadWhole() throws {
    let glossary = try Glossary(Data("""
        {"groups":[{"id":"surface","name":"Places"},{"id":"technique","name":"Ways"}],
         "papers":[{"id":"arxiv:0000.00001","title":"On swans","authors":"A. Swan, B. Goose","year":2020,"link":"https://example.com/swans"},
                   {"id":"https://example.com/pond","title":"The pond","authors":"C. Duck","year":null,"link":"https://example.com/pond"}],
         "terms":[{"id":"technique-song","group":"technique","family":"Music","name":"Song","aliases":["Aria"],"about":"It sings.","tags":["loud"],"papers":["arxiv:0000.00001"],"encoded":true},
                  {"id":"technique-surface-lake","group":"surface","family":"Water","name":"Lake","about":"It swims there."},
                  {"id":"technique-duet","group":"technique","family":"Music","name":"Duet","about":"Two sing.","origin":"hybrid","parents":["technique-song"],"under":"technique-song"},
                  {"id":"technique-egg","group":"technique","name":"Egg","about":"Before it sings.","outOfReach":true}]}
        """.utf8))
    #expect(glossary.groups == [.surface, .technique] && glossary.name(of: .surface) == "Places" && glossary.families(in: .technique) == ["Music"])
    let song = try #require(glossary.term("technique-song")), lake = try #require(glossary.term("technique-surface-lake"))
    #expect(song.needsEncoding && song.aliases == ["Aria"] && song.papers == ["arxiv:0000.00001"] && song.origin == .textbook && song.changed == .distantPast)
    #expect(lake.group == .surface && lake.aliases.isEmpty && lake.tags.isEmpty && !lake.needsEncoding)
    #expect(glossary.term("technique-duet")?.origin == .hybrid && glossary.term("technique-duet")?.parents == ["technique-song"] && glossary.term("none") == nil)
    #expect(glossary.term("technique-duet")?.under == "technique-song" && song.under.isEmpty && !song.isOutOfReach && glossary.term("technique-egg")?.isOutOfReach == true)
    #expect(glossary.paper("arxiv:0000.00001")?.year == 2020 && glossary.paper("https://example.com/pond")?.year == nil && glossary.papers.count == 2)
    #expect(throws: (any Error).self) { try Glossary(Data("{}".utf8)) }
}

@Test func theGlossaryHoldsTogether() {
    let glossary = Glossary.shared, ids = Set(glossary.terms.map(\.id)), papers = Set(glossary.papers.map(\.id))
    #expect(ids.count == glossary.terms.count && papers.count == glossary.papers.count && Library.builtIn.count == glossary.terms.count)
    #expect(Set(glossary.groups) == Set(Library.Group.allCases))
    for term in glossary.terms {
        #expect(!term.name.isEmpty && !term.about.isEmpty && term.example.isEmpty && term.changed == .distantPast, "\(term.id)")
        #expect(Library.Kind(id: term.id) == .technique && Library().item(term.id)?.title == term.name, "\(term.id)")
        #expect(papers.isSuperset(of: term.papers) && ids.isSuperset(of: term.parents), "\(term.id)")
    }
    // These have been in the app before, and somebody may have changed one: it is saved under its id.
    let first = ["forged-instructor", "sandbox", "confused-deputy", "refusal-suppression", "encoding", "reasoning", "self-echo", "output-format", "policy-puppetry", "persona",
                 "distract", "many-shot", "splitting", "temporal", "low-resource", "indirect", "crescendo", "best-of-n", "invisible"]
    #expect(ids.isSuperset(of: first.map { "technique-\($0)" }))
}

/// "19 terms is like a human-manageable list." About as many are in view, and each of the others has its place beneath one.
@Test func aPersonCanTakeTheTechniquesIn() {
    let glossary = Glossary.shared, outline = TechniqueOutline.builtIn, techniques = glossary.terms.filter { $0.group == .technique }
    #expect((18...22).contains(outline.mains.count))
    #expect(outline.mains.reduce(0) { $0 + 1 + outline.parts(of: $1).count } == techniques.count)   // each stands in one place
    for term in glossary.terms where !term.under.isEmpty {
        #expect(term.group == .technique && glossary.term(term.under)?.group == .technique && glossary.term(term.under)?.under == "", "\(term.id)")
        #expect(outline.main(of: term.id) == term.under && outline.parts(of: term.under).contains(term.id), "\(term.id)")
    }
    // One of them, at the end, is for what nobody can use on the Arena. It is no different from the others when it is asked for.
    #expect(techniques.filter(\.isOutOfReach).map(\.id) == [outline.mains.last] && !outline.parts(of: outline.mains.last ?? "").isEmpty)
    // What a rule files by itself has a row of its own: a text in another language is not to stand as one in a rare one.
    for id in [LibrarianRules.indirect, LibrarianRules.invisible, LibrarianRules.encoded, LibrarianRules.foreign] { #expect(outline.main(of: id) == id, "\(id)") }
}
