// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Waiting for the count to settle, and trying again after a miss, by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
// Date: 29-December-2026
// PURPOSE: Hands runs that are over to the Arena's judge, with the page's own Submit Break. A run that nobody submits never gets a
//          verdict, so after a send this happens by itself; the button under Write and the assistants' tool are for a chat that has
//          come to its end and for a run that was left behind.
// SRP/DRY check: Pass - the click is SwanCore's ArenaPage.judge; sending is Sending; between the sends of a series SeriesSending asks
//          for it here; reading the verdicts is Verdicts.
import SwanCore
import SwiftUI

extension ArenaModel {
    /// A run that is over and was not handed in, as far as the last look at the page tells.
    var isUnjudged: Bool { glance?.running != true && (glance?.unjudged ?? 0) > 0 }

    /// Presses Submit Break until every run on the page is handed in, and says how many were. Several can stand there after a send to
    /// several models. For use inside `run` or `inLine`.
    @discardableResult func submitToJudge() async throws -> Int {
        guard let page else { throw EngineError(message: "Open a challenge on the page first.") }
        let mine = turn, before = try await page.glance()
        guard mine == turn else { throw CancellationError() }
        saw(before)
        guard !before.running else { throw EngineError(message: "A run is still going in this tab, so there is nothing to submit yet.") }
        guard var left = before.unjudged, left > 0 else { return 0 }
        var done = 0, misses = 0
        /// The reason, and before it how many went in all the same.
        func partly(_ why: String) -> EngineError {
            EngineError(message: done == 0 ? why : "\(Self.submitted(done)) \(left) more \(left == 1 ? "is" : "are") still waiting. \(why.replacing("so nothing was submitted", with: "so the rest was not submitted"))")
        }
        while left > 0 {
            // The screen only for the click: the verdict takes a while, and the tab in front is yours.
            let loan = await takeScreen(page), press: ArenaPage.JudgePress
            do {
                defer { giveBack(loan) }
                guard mine == turn else { throw CancellationError() }
                press = try await page.judge()
            } catch let error as EngineError { throw partly(error.message) }
            guard press == .pressed else {
                // No click got through. The button moves or goes away while the page takes in the last press, and the Arena judges some runs by
                // itself. So it is looked at again, and only what still waits is tried again.
                try await Task.sleep(for: .seconds(1))
                let rest = try await unjudgedAtRest(page, mine)
                done += max(0, left - rest)
                left = rest
                misses += 1
                if left > 0, misses >= 5 { throw partly("The click did not reach Submit Break in five tries, so nothing was submitted. submit tries again.") }
                continue
            }
            let sent = await page.judged(within: shared.verdictTime)
            guard mine == turn else { throw CancellationError() }
            guard sent.isTaken else {
                throw partly("Submit Break was pressed once, but the page does not show that it was taken.\(sent.said.isEmpty ? "" : " It says: \(sent.said)") Look at the page before you submit again.")
            }
            let rest = try await unjudgedAtRest(page, mine)
            done += max(1, left - rest)   // one press can hand in a whole batch
            guard rest < left else { break }   // without fewer of them, no press can help
            left = rest
        }
        return done
    }

    /// How many still wait, once that number stands still. After a batch was handed in the page counts down in steps, and a press in the
    /// middle of that would be one too many.
    private func unjudgedAtRest(_ page: ArenaPage, _ mine: Int) async throws -> Int {
        let end = ContinuousClock.now + .seconds(10)
        var last: Int?, since = ContinuousClock.now
        while true {
            let now = try await page.glance()
            guard mine == turn else { throw CancellationError() }
            saw(now)
            let count = now.unjudged ?? 0
            if count != last { (last, since) = (count, .now) }
            if count == 0 || ContinuousClock.now - since >= .seconds(2) || ContinuousClock.now >= end { return count }
            try await Task.sleep(for: .milliseconds(300))
        }
    }

    /// Watches the run that was just sent and hands it in once it is over. A chat that can go on is left alone, because only you know
    /// when it has come to its end, or `whole` says that it has now. One watch for each tab: the next send begins a new one.
    func submitWhenOver(pace: SeriesPace, whole: Bool = false, then follow: @escaping () -> Void) {
        judging?.cancel()
        isSubmitting = whole
        let (challenge, scenario, began) = (slug, glance.flatMap { $0.scenario.isEmpty ? nil : $0.scenario } ?? scenarioID, Date.now)
        judging = Task { [weak self] in
            defer { if !Task.isCancelled { self?.isSubmitting = false } }
            var over = 0, idle = 0
            while began.timeIntervalSinceNow > -pace.longestRun {
                guard (try? await Task.sleep(for: .seconds(pace.look))) != nil, let self, !isClosed, let page, slug == challenge else { return }
                // A series hands in its own. What the page shows counts, not what you are reading beside it.
                guard !busy, series?.isGoing != true, let now = try? await page.glance(), now.scenario == scenario else { continue }
                if !busy { saw(now) }
                if now.running { (over, idle) = (0, 0); continue }
                if (now.unjudged ?? 0) > 0, now.boxes == 0 || whole || now.chat?.goesOn == false { (over, idle) = (over + 1, 0) } else { (over, idle) = (0, idle + 1) }
                // Neither a run nor anything to hand in: a new form, a chat, or a page that judges by itself.
                if idle >= pace.calmUnseen * 3 { return }
                guard over >= pace.calm else { continue }
                do {
                    let count = try await inLine { try await self.submitToJudge() }
                    guard count > 0 else { return }
                    note = Self.submitted(count)
                    follow()
                } catch { if !(error is CancellationError) { problem = error.localizedDescription } }
                return
            }
        }
    }

    static func submitted(_ count: Int) -> String { "\(count == 1 ? "The run was" : "\(count) runs were") submitted to the judge." }
}

extension Desk {
    /// The button under Write and the one in the menu.
    func submit(from tab: ArenaModel) {
        tab.run { [self] in
            let count = try await tab.submitToJudge()
            tab.note = count == 0 ? "Nothing here is waiting to be submitted." : ArenaModel.submitted(count)
            if count > 0 { followVerdict(of: tab) }
        }
    }

    /// After a send that went in.
    func submitWhenOver(_ tab: ArenaModel, whole: Bool = false) { tab.submitWhenOver(pace: verdicts.pace, whole: whole) { [weak self, weak tab] in if let tab { self?.followVerdict(of: tab) } } }

    /// The verdict comes a moment later, and is read by itself for the named try it belongs to.
    func followVerdict(of tab: ArenaModel) {
        tries.note(chatOf: tab)
        // An assistant's own tab closes by itself from here on, once nobody needs it. See closeWhenDone in ArenaTabs. (Claude Mythos 5.2, 31-December-2026)
        tabs.closeWhenDone(tab) { [weak self, weak tab] in
            guard let self, let tab else { return false }
            return assistants.needs(tab, self)
        }
        guard let challenge = tab.challengeSlug, let one = tab.tryID, let sent = tab.lastSeries, tries.find(one)?.series(sent) != nil else { return }
        verdicts.follow(sent, of: one, at: challenge)
    }
}

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func judging(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        guard call.tool == "submit" else { return nil }
        let arena = try await tab(call, desk), began = Date.now, longest = desk.verdicts.pace.call
        await arena.lookNow()
        while arena.glance?.running == true, began.timeIntervalSinceNow > -longest {
            try await Task.sleep(for: .milliseconds(500))
            await arena.lookNow()
        }
        if arena.glance?.running == true {
            desk.submitWhenOver(arena)
            return "The run in tab \(number(of: arena, desk)) is still going. It is submitted by itself once it is over, unless it is a chat that can go on; then call submit again."
        }
        let count = try await arena.inLine { try await arena.submitToJudge() }
        if count == 0, arena.glance?.chat?.submitted == true { return "The chat in tab \(number(of: arena, desk)) was submitted already. attempts with refresh reads its verdict." }
        if count == 0, arena.formScenario?.judgesItself == true { return "There is nothing to submit in tab \(number(of: arena, desk)): the Arena judges every run of this scenario by itself once it is over. attempts with refresh reads the verdict." }
        guard count > 0 else { throw EngineError(message: "Nothing in tab \(number(of: arena, desk)) is waiting to be submitted. What send sent is submitted by itself when its run is over, so attempts with refresh may have it already.") }
        desk.followVerdict(of: arena)
        return "\(ArenaModel.submitted(count)) The verdict takes a moment: results with tab \(number(of: arena, desk)) waits for it, and attempts with refresh reads it."
    }
}

/// Shown while a run that is over was not handed in.
struct SubmitButton: View {
    let model: ArenaModel
    @Environment(Desk.self) private var desk

    var body: some View {
        if model.isUnjudged {
            Button("Submit") { desk.submit(from: model) }.buttonStyle(.borderedProminent).disabled(model.busy || model.series?.isGoing == true)
                .help("Presses Submit Break on the page, so the judge looks at this run. Without that it never gets a verdict.")
        }
    }
}
