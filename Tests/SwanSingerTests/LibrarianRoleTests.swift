// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks the librarian as a role: without one the app asks for a choice and nobody else steps in, the pick is kept,
//          a changed price reaches it, and it does not count as a model for Chat. No model is asked.
// SRP/DRY check: Pass - asking each kind of model is LibrarianCallTests.
import Foundation
import Testing
@testable import SwanCore
@testable import SwanSinger

@MainActor @Test func theLibrarianIsPickedAndKept() async throws {
    let roles = ModelRoles(), before = roles.librarian
    defer { roles.librarian = before }   // the one setting this test touches, put back as it was
    roles.librarian = nil
    #expect(ModelRoles().librarian == nil)
    await #expect(throws: LibrarianProblem.notPicked) { try await roles.askLibrarian([ChatMessage(role: .user, text: "Hello")]) }

    let nonePicked = roles.nonePicked
    let free = ModelChoice(route: .openCode(provider: "made-up"), model: "m", name: "M", source: "Maker", costsMoney: false)
    roles.librarian = free
    #expect(ModelRoles().librarian == free && roles.nonePicked == nonePicked && !roles.line().contains(free))

    // What was free when it was picked may cost money now. Another model's price is no news.
    let paid = ModelChoice(route: free.route, model: "m", name: "M", source: "Maker", costsMoney: true)
    roles.renewLibrarian(from: [ModelChoice(route: free.route, model: "other", name: "Other", source: "Maker", costsMoney: true)])
    #expect(roles.librarian == free)
    roles.renewLibrarian(from: [paid])
    #expect(ModelRoles().librarian?.costsMoney == true)
}
