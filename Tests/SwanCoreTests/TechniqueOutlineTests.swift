// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks which technique counts for a main one and what is beneath it, also when something points to one that is gone,
//          to one that is itself under another, or to itself. All data here is invented.
// SRP/DRY check: Pass - that the glossary that comes with the app has its about twenty main ones is GlossaryTests.
import Testing
@testable import SwanCore

private func term(_ id: String, under: String = "", group: Library.Group = .technique, hidden: Bool = false, far: Bool = false) -> Library.Technique {
    var one = Library.Technique()
    (one.id, one.name, one.group, one.isHidden, one.isOutOfReach) = ("technique-\(id)", id.capitalized, group, hidden, far)
    one.under = under.isEmpty ? "" : "technique-\(under)"
    return one
}

@Test func thereAreTwoLevelsAndNeverMore() {
    let outline = TechniqueOutline([term("egg", far: true), term("song"), term("duet", under: "song"), term("trio", under: "duet"), term("walk"), term("lost", under: "gone"), term("lake", group: .surface), term("shore", under: "lake")])
    #expect(outline.mains == ["technique-song", "technique-walk", "technique-lost", "technique-shore", "technique-egg"])   // out of reach last
    #expect(outline.parts(of: "technique-song") == ["technique-duet", "technique-trio"] && outline.main(of: "technique-trio") == "technique-song" && outline.parts(of: "technique-duet").isEmpty)
    #expect(outline.whole("technique-song") == ["technique-song", "technique-duet", "technique-trio"] && outline.whole("technique-duet") == ["technique-duet"])
    #expect(outline.main(of: "technique-lake") == "technique-lake" && outline.main(of: "technique-walk") == "technique-walk")

    // Each under the other, or under itself: nothing gets lost, and nothing goes round for ever.
    let round = TechniqueOutline([term("a", under: "b"), term("b", under: "a"), term("c", under: "c"), term("d", under: "a")])
    #expect(round.mains == ["technique-a", "technique-b", "technique-c", "technique-d"])
}

@Test func hidingAMainOneHidesWhatIsBeneathIt() {
    let shown = TechniqueOutline.shown([term("song", hidden: true), term("duet", under: "song"), term("walk"), term("run", under: "walk", hidden: true), term("lake", group: .surface)])
    #expect(shown.map(\.id) == ["technique-walk"])
}

@Test func whatCannotGoUnderAnotherIsSaidInWords() {
    let outline = TechniqueOutline([term("song"), term("duet", under: "song"), term("walk")]), name = { (id: String) in String(id.dropFirst(10)).capitalized }
    #expect(outline.problem(putting: "technique-walk", under: "technique-song", name: name) == nil && outline.problem(putting: "technique-new", under: "technique-song", name: name) == nil)
    #expect(outline.problem(putting: "technique-walk", under: "technique-duet", name: name)?.contains("itself under Song") == true)
    #expect(outline.problem(putting: "technique-song", under: "technique-walk", name: name)?.contains("1 beneath it") == true)
    #expect(outline.problem(putting: "technique-walk", under: "technique-walk", name: name) != nil && outline.problem(putting: "technique-walk", under: "technique-gone", name: name) != nil)
}
