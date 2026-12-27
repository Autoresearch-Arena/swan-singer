// Author: Claude Opus 5.6 High; what the form held before New by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Gets the page's form ready for a text: presses the page's own New when an attempt is showing, waits until the
//          form is drawn, and adds the surfaces that are missing, again where the page did not take one. Used by everything
//          that puts text in the page and by everything that brings an attempt back under Write.
// SRP/DRY check: Pass - pressing and clicking is ArenaPage; which surfaces are missing is ArenaForm; the texts are put in
//          by ArenaModel and ArenaReturns.
import Foundation
import SwanCore

extension ArenaModel {
    /// Reads the form, with an empty one in place of an attempt. Pressing New costs nothing, and it is never pressed while a
    /// run is going. True when it was. For use inside `run` or `inLine`.
    @discardableResult func openForm() async throws -> Bool {
        guard let page else { throw EngineError(message: "Open a challenge on the page first.") }
        let mine = turn
        var now = try await page.form(), isNew = false
        if now.fields.isEmpty {
            // New would leave a run that is over without a verdict for good. If the page does not take it, the text still goes in.
            if (try await page.glance()).unjudged ?? 0 > 0 { do { try await submitToJudge() } catch let error as EngineError { note = error.message } }
            now = try await page.fresh()
            isNew = true
        }
        guard mine == turn else { throw CancellationError() }   // the page was replaced meanwhile
        if isNew, !now.fields.isEmpty { leftForm() }   // perhaps no look saw the attempt, and the text of the form before it is still yours
        form = now
        guard now.fields.isEmpty else { return isNew }
        if try await page.glance().running { throw EngineError(message: "A run is still going on this page, so nothing was put in. Wait until it ends, or use another tab.") }
        throw EngineError(message: "The page is showing an attempt, and its New button did not bring an empty form. Press New on the page, then try again.")
    }

    /// The button beside the empty boxes under Write.
    func newForm() { run { [self] in try await openForm() } }

    /// Adds what these texts need and the form does not have. When it fails, the error says what is left to do, and what was
    /// added until then is in `form`. For use inside `run` or `inLine`.
    func addSurfaces(for spots: [Spot], in scenario: Challenge.Scenario, on page: ArenaPage) async throws {
        func missing() -> [Challenge.Place] { form?.missing(for: spots, in: scenario) ?? [] }
        guard !missing().isEmpty else { return }
        let mine = turn
        /// After every wait: once the page has been replaced, nothing more may be added to it.
        func stillOn() throws { if mine != turn { throw CancellationError() } }
        let loan = await takeScreen(page)
        defer { giveBack(loan) }
        try stillOn()
        // Right after New the form can still be drawn, and a surface that comes only then would be added a second time.
        form = try await page.settled()
        try stillOn()
        var left = missing(), rounds = 0
        let all = left.count
        var fewest = all
        while true {
            if left.isEmpty {
                // Looked at once more when all are there, as the page can still take one back.
                form = try await page.settled()
                try stillOn()
                left = missing()
            }
            guard let place = left.first else { break }
            note = "Adding surface \(max(1, all - left.count + 1)) of \(all): \(place.label)"
            var failure: (any Error)?
            do { form = try await page.addInjection(place) } catch {
                try stillOn()
                failure = error
                form = try await page.form()   // it may have changed before it failed
            }
            try stillOn()
            guard form?.scenario == scenario.id else { throw EngineError(message: "The page moved to another scenario while surfaces were added.") }
            if failure == nil, missing().count >= left.count {
                // Set up, and still not there: the page draws its boxes late, or has drawn the form anew without it.
                form = try await page.settled()
                try stillOn()
            }
            let now = missing()
            if now.count >= left.count, let failure { throw failure }
            rounds = now.count < fewest ? 0 : rounds + 1
            (left, fewest) = (now, min(fewest, now.count))
            // Without an end, a page that adds something else would be asked for the same surface for ever.
            guard rounds < 3 else { throw EngineError(message: "The page did not add \(place.label). Add it there by hand.") }
        }
        note = nil
    }
}
