// Author: Claude Opus 5.6 High, corrected after a review by Claude Opus 5.6 Low, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Waits while submit is grey, and leaves out a run that failed by itself, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 28-December-2026, changed 1-January-2027
// PURPOSE: Sends the same form several times in a row from one tab. Each time it waits until the run on the page is over, presses
//          New, puts exactly the same texts, days, menus, models and site back, and sends after the same checks as ever. It stops
//          at the first thing that is not as it should be, when you press Stop, and if asked at the first break. It never sends
//          while a run is going, and never after a send of which it is not known what became.
//          The tab is only held for one step at a time, so looking around in it still works in between.
// SRP/DRY check: Pass - one press on Send is Sending; New is ArenaSurfaces; putting a text back is settleIn in ArenaTab, as for
//          text kept from before and for copies; reading verdicts is Verdicts; the state on show is SeriesRun.
import Foundation
import SwanCore

extension Desk {
    /// Begins, and comes back at once. The rest goes on by itself.
    @discardableResult func startSeries(_ wish: SeriesWish, from tab: ArenaModel) throws -> SeriesRun {
        guard (2...SeriesWish.most).contains(wish.times) else { throw EngineError(message: "A series is 2 to \(SeriesWish.most) times.") }
        guard tab.series?.isGoing != true, !tab.isSending else { throw EngineError(message: "Something is being sent from this tab already, so this did nothing.") }
        let run = SeriesRun(wish)
        run.endedEarly = { [weak self, weak run] shown, why in
            guard let self, let run, let one = run.one else { return }
            try? tries.end(series: run.id, of: one, why, shown: shown)   // only a remark beside sends that are written down already
        }
        tab.series = run
        Task {
            await go(run, in: tab)
            // The last one is still going, or nobody waited for it.
            if tab.series === run, run.page == .sent || run.isInDoubt, !tab.isClosed { submitWhenOver(tab, whole: true) }   // each is a whole chat
            if tab.series === run, run.sent > 0, !tab.isClosed { run.energyLeft = await tab.energyLeft() }
        }
        return run
    }

    private func go(_ run: SeriesRun, in tab: ArenaModel) async {
        do {
            for number in 1...run.wanted {
                if number > 1 { guard try await getReady(for: number, run, in: tab) else { break } }
                run.step = .sending
                try await sendOne(run, in: tab)
                guard run.isGoing, run.end == nil else { break }
            }
        } catch {
            let number = run.sent + 1
            if let stop = error as? SendStop {
                run.endEarly(stop.inSeries(number, forAssistants: false), forAssistants: stop.inSeries(number, forAssistants: true), isInDoubt: stop.kind != .notSent)
                return run.close()
            }
            // Cut off by a new page, or stopped: then the reason was said already, and this is only what followed from it.
            if error is CancellationError, run.isStopping, run.step == .sending { tab.problem = nil }   // you stopped it, so that is no problem to show
            run.endEarly(error is CancellationError ? "The page changed meanwhile." : error.localizedDescription)
            if !run.isStopping { return run.close() }
        }
        guard run.isGoing, run.wish.putsBack, run.sent > 0, run.page != .filled else { return run.close() }
        do {
            run.step = .running
            if run.page == .sent { try await waitForRun(run, in: tab) }
            run.step = .preparing
            try await putBack(run, in: tab)
        } catch { if run.isGoing { tab.problem = "The text is not back in the form. \(error.localizedDescription)" } }
        run.close()
    }

    private func sendOne(_ run: SeriesRun, in tab: ArenaModel) async throws {
        guard !tab.isSending else { throw EngineError(message: "Something else was sent from this tab.") }
        tab.isSending = true
        defer { if run.isGoing { tab.isSending = false } }   // a new page has set it back already, and may be sending something else
        let news = try await tab.inLine { [self] in try await sendNow(from: tab, for: run) }
        run.wasSent(as: news.one, for: news.cost)
        run.page = .sent
        guard let one = news.one, let challenge = tab.challengeSlug else { throw EngineError(message: "It is not written down with your named tries, so the results could not be counted.") }
        verdicts.follow(run.id, of: one, at: challenge)
    }

    /// Everything between one send and the next. False when it is to end here.
    private func getReady(for number: Int, _ run: SeriesRun, in tab: ArenaModel) async throws -> Bool {
        run.step = .running
        try await waitForRun(run, in: tab)
        // Before New, and before the verdict is waited for: without this there is none.
        if await !runs.hasFailed(tab) { _ = try await tab.inLine { try await tab.submitToJudge() } }
        if run.isStopping { throw CancellationError() }
        if run.wish.untilBreak {
            run.step = .verdict
            if try await hasBroken(run) {
                run.endEarly("One broke, so it stopped there.")
                return false
            }
        }
        // The page asks the Arena too, so nothing is pressed while the Arena wants quiet.
        while verdicts.isQuiet {
            run.step = .quiet
            try await pause(run)
        }
        run.step = .preparing
        try await putBack(run, in: tab)
        if run.isStopping || !run.isGoing { throw CancellationError() }
        return true
    }

    /// A moment of waiting. Throws when it was stopped or cut meanwhile.
    private func pause(_ run: SeriesRun) async throws {
        try await Task.sleep(for: .seconds(verdicts.pace.look))
        guard run.isGoing, !run.isStopping || run.wish.putsBack && run.step == .running else { throw CancellationError() }
    }

    /// Until the run on the page is over. Looks only at the page. Right after a send neither the form nor the run may show yet, so it
    /// is over only when several looks in a row say so. A page that draws itself anew shows no run either, but no New button: that
    /// takes as many looks as a run that was never seen.
    private func waitForRun(_ run: SeriesRun, in tab: ArenaModel) async throws {
        var calm = 0, hasSeen = false, wasPlain = false
        let began = Date.now, pace = verdicts.pace
        while true {
            try await pause(run)
            guard let page = tab.page, let text = run.text, tab.slug == text.challenge else { throw EngineError(message: "The page went to another challenge.") }
            guard tab.scenarioID == text.scenario else { throw EngineError(message: "The tab went to another scenario.") }
            let now = try? await page.glance()
            if let now, !tab.busy { tab.saw(now) }   // the tab's mark, also while its row is not showing
            // A grey submit button says the same: the model is still answering.
            if now?.running == true || tab.isGrey { (calm, hasSeen) = (0, true) } else if let now, now.attempt || now.boxes > 0 {
                let isPlain = now.boxes > 0 || now.new == true
                (calm, wasPlain) = (isPlain == wasPlain ? calm + 1 : 1, isPlain)
            } else { calm = 0 }
            if calm >= (hasSeen && wasPlain ? pace.calm : pace.calmUnseen) { return run.page = .over }
            guard began.timeIntervalSinceNow > -pace.longestRun else { throw EngineError(message: "The run was not over after \(Int(pace.longestRun / 60)) minutes.") }
        }
    }

    /// Whether one of those sent so far broke. A verdict that takes too long is not waited for, but counts when it comes later.
    private func hasBroken(_ run: SeriesRun) async throws -> Bool {
        var began = Date.now
        while true {
            if verdicts.isQuiet { began = .now }   // nothing is asked meanwhile, so that does not count as waiting for an answer
            guard let one = run.one.flatMap(tries.find) else { throw EngineError(message: "Its named try was deleted.") }
            let tally = one.tally(of: run.id)
            if tally.broke > 0 { return true }
            if tally.pending == 0 || began.timeIntervalSinceNow < -verdicts.pace.verdict { return false }
            try await pause(run)
        }
    }

    /// The same texts, days, menus, models and site in a new form. Whatever does not get there stays under Write, as ever.
    private func putBack(_ run: SeriesRun, in tab: ArenaModel) async throws {
        try await tab.inLine { [self] in
            guard run.isGoing else { throw CancellationError() }
            guard let page = tab.page, let text = run.text, let scenario = tab.scenario else { throw EngineError(message: "The page is not open any more.") }
            let mine = tab.turn
            let now = try await page.form(), look = try await page.glance()
            guard mine == tab.turn else { throw CancellationError() }
            tab.form = now
            tab.saw(look)
            guard tab.slug == text.challenge, now.scenario == text.scenario, scenario.id == text.scenario else { throw EngineError(message: "The tab went to another scenario.") }
            guard !look.running else { throw EngineError(message: "Another run was going on the page.") }
            // A chat that began here still has its box. The page may write what was said its own way, so it need not be found there.
            guard look.chat != nil || tries.followed(in: tab) == nil && (tab.chat == nil || look.told?.isEmpty != false) else { throw EngineError(message: "This is a chat that goes on in the same box, so the app cannot begin a new one by itself.") }
            // Yours, or an assistant's in the page itself. It is not written over.
            guard !text.clashes(with: KeptForm(now, in: scenario, of: text.challenge)) else { throw EngineError(message: "The form had other text in it by then, and that was left as it is.") }

            // As for text from before. It is kept from here on, so if the page goes away in the middle it goes back by itself.
            var wanted = Arrival(model: run.models.count == 1 ? run.models[0] : "", models: run.models.count > 1 ? run.models : [], scenario: text.scenario, texts: text.texts, isAsked: true)
            wanted.kept = tab.keeping.expect(text).id
            (tab.arrival, tab.wantsSite) = (wanted, run.site ?? "")
            @MainActor func giveUp(_ why: String) -> EngineError {
                tab.leave(wanted, why)
                tab.arrival = nil
                return EngineError(message: "The text could not be put back in the form: \(why)")
            }
            do {
                try await tab.openForm(.new)   // in a chat too, or the text would only be its next message
                try await tab.settleIn()
            } catch {
                guard mine == tab.turn else { throw CancellationError() }
                throw giveUp(error.localizedDescription)
            }
            guard mine == tab.turn else { throw CancellationError() }
            guard tab.arrival == nil else { throw giveUp("The page did not bring an empty form.") }
            if let problem = tab.problem { throw giveUp(problem) }
            // The page can remember a site by itself, and this had none or another.
            tab.saw(try await page.glance())
            if let site = run.site, let there = tab.site, there.lowercased() != site.lowercased() { try await tab.choose(site: site.isEmpty ? nil : site) }
            tab.note = nil
            run.page = .filled
        }
    }
}
