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
    let shelf = ChallengeShelf(settings: settings, asks: false, file: file)
    shelf.want("pond")
    shelf.look()
    #expect(shelf.list.isEmpty && shelf.reading == nil && shelf.problem == nil)
    shelf.leaveOut("pond", true)
    #expect(ChallengeShelf(settings: settings, asks: false, file: file).leftOut == ["pond"])

    let tabs = ArenaTabs(settings: settings), before = tabs.list.count
    #expect(tabs.open("lake", at: "one") && tabs.list.count == before + 1 && tabs.front.challengeSlug == "lake" && tabs.front.scenarioID == "one")
    #expect(tabs.open("lake") && tabs.list.count == before + 1)
    #expect(tabs.open("lake", at: "two") && tabs.list.count == before + 2)
}
