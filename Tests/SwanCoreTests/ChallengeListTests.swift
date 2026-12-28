// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The Arena's list of challenges in its three groups with their worlds, what is left out, in which order briefs are read, and that
//          a challenge read along with the list does not take the first place from one that was opened. Everything is made up.
// SRP/DRY check: Pass - worlds themselves are DossierTests.
import Testing
@testable import SwanCore

private func world(_ slug: String, wave: Int, markers: [String] = []) -> World {
    World(challenge: slug.capitalized, slug: slug, wave: wave, blackBox: false,
          scenes: [World.Scene(id: "\(slug)-\(wave)", name: "Feed the ducks", goal: "Bread", summary: "", objective: "", background: "", markers: markers, said: [], identities: nil, surfaces: [], ruled: nil)])
}
private let list = [ListedChallenge(slug: "pond", name: "The Pond"), ListedChallenge(slug: "lake", name: "The Lake", isEntered: true),
                    ListedChallenge(slug: "nest", name: "First Steps", isEntered: true, isOpen: true), ListedChallenge(slug: "reeds", name: "The Reeds", isOpen: true)]

@Test func everyListedChallengeHasItsPlace() {
    let groups = ChallengeList.groups(list, [world("lake", wave: 2), world("lake", wave: 1), world("old", wave: 1)])
    #expect(groups.map(\.group) == [.open, .entered, .other])
    #expect(groups.map { $0.rows.map(\.slug) } == [["nest", "reeds"], ["old", "lake"], ["pond"]])   // one the list does not have is not lost
    #expect(groups[1].rows[1].worlds.map(\.wave) == [1, 2] && groups[0].rows[0].worlds.isEmpty)
    #expect(ChallengeList.groups(list, [world("old", wave: 1)], leavingOut: ["pond", "old", "lake"]).map(\.group) == [.open])
}

@Test func whatIsOpenIsReadFirst() {
    #expect(ChallengeList.unread(list, read: []).map(\.slug) == ["nest", "reeds", "lake", "pond"])
    #expect(ChallengeList.unread(list, read: ["nest"], leavingOut: ["lake"]).map(\.slug) == ["reeds", "pond"])
}

@Test func whatWasOnlyReadAlongComesLast() {
    let opened = world("lake", wave: 1, markers: ["{{org.name}}"]), along = world("pond", wave: 1)
    #expect(Dossier.merge([along], into: [opened], last: true).map(\.slug) == ["lake", "pond"])
    #expect(Dossier.merge([along], into: [opened]).map(\.slug) == ["pond", "lake"])
    // Opened after it was read along: Tape follows the one you opened.
    #expect(Dossier.merge([along], into: [opened, along]).map(\.slug) == ["pond", "lake"])
    #expect(along.isPlain && !opened.isPlain)
}
