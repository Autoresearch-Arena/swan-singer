// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: What you leave out stays out after a restart, a test never asks the Arena for its list, and a challenge from the Dossier opens in
//          the tab that has it or in one of its own.
// SRP/DRY check: Pass - the groups are ChallengeListTests in SwanCore.
import Foundation
import Testing
@testable import SwanCore
@testable import SwanSinger

@MainActor @Test func aChallengeCanBeLeftOutAndOpened() throws {
    let name = "swan-test-\(UUID().uuidString)", settings = try #require(UserDefaults(suiteName: name))
    let file = URL.temporaryDirectory.appending(path: "\(name).json")
    defer { settings.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: file) }
    try Data(#"{"list":[{"slug":"lake","name":"The Lake","isEntered":true,"isOpen":false}],"read":{}}"#.utf8).write(to: file)
    let shelf = ChallengeShelf(settings: settings)
    shelf.want("pond", isPressed: true)
    shelf.look()
    #expect(shelf.list.isEmpty && shelf.reading == nil && shelf.problem == nil)
    shelf.use(file)
    #expect(shelf.list.map(\.name) == ["The Lake"] && !shelf.isRead("lake"))
    shelf.leaveOut("pond", true)
    // One that no list has can be brought back all the same.
    #expect(shelf.out.map(\.slug) == ["pond"] && ChallengeShelf(settings: settings).leftOut == ["pond"])

    let tabs = ArenaTabs(settings: settings), before = tabs.list.count
    tabs.open("lake", at: "one")
    #expect(tabs.list.count == before + 1 && tabs.front.challengeSlug == "lake" && tabs.front.scenarioID == "one")
    tabs.open("lake")
    #expect(tabs.list.count == before + 1)
    tabs.open("lake", at: "two")
    #expect(tabs.list.count == before + 2)
}
