// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Waiting for the count to settle, and trying again after a miss, by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         A chat that goes on is handed in as often as the work needs, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
//         A grey submit button is waited for, and no watch gives up after a time, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: Hands runs that are over to the Arena's judge, with the page's own Submit Break. A run that nobody submits never gets a
//          verdict, so after a send this happens by itself; the button under Write and the assistants' tool are for a chat that
//          goes on and for a run that was left behind.
//          There are two kinds of scenario. A form with boxes is one try: it is sent, its run ends, and it is judged once, by
//          itself. A chat that goes on is scouted turn by turn and handed in when you say so, and that is not its end: the judge's
//          points are read, the chat goes on in the same tab, and it is handed in again, as often as the work needs. Each time is
//          written down with the try, and the newest judging is read again, because the chat keeps its one attempt.
//          While the model answers the page has its submit button greyed out. That is waited for, with looks that get rarer, for as long as
//          the page is there. Whatever goes wrong here, RunKeeper has the run in its list and begins again.
// SRP/DRY check: Pass - the click is SwanCore's ArenaPage.judge; sending is Sending; between the sends of a series SeriesSending asks
//          for it here; reading the verdicts is Verdicts.
import SwanCore
import SwiftUI

extension ArenaModel {
    /// The page has something that can be handed in now. Also one that is known to have failed, for your own press on Submit.
    var canSubmit: Bool { glance?.running != true && (glance?.unjudged ?? 0) > 0 }
    /// A run that is over, was not handed in and has to be, as far as the last look at the page tells. One whose submit button is grey is not
    /// over: see isGrey in ArenaTab. One that called a tool its scenario forbids is left out, see RunKeeper.
    var isUnjudged: Bool { canSubmit && shared.runs?.shown(in: self)?.state != .failed }

    /// Presses Submit Break until every run on the page is handed in, and says how many were. Several can stand there after a send to
    /// several models. `inPart` hands in what is done of a batch while a slow model in it still answers. For use inside `run` or `inLine`.
    @discardableResult func submitToJudge(inPart: Bool = false) async throws -> Int {
        guard let page else { throw EngineError(message: "Open a challenge on the page first.") }
        let mine = turn, before = try await page.glance()
        guard mine == turn else { throw CancellationError() }
        saw(before)
        guard !before.running || inPart && before.isBatchGoing == true else { throw EngineError(message: "The model is still answering in this tab, so nothing was submitted yet.") }
        if isGrey { throw EngineError(message: "The page's submit button is grey, which means that the model is still answering. Nothing was submitted yet.") }
        guard var left = before.unjudged, left > 0 else { return 0 }
        var done = 0, misses = 0
        /// The reason, and before it how many went in all the same.
        func partly(_ why: String) -> EngineError {
            if done > 0 { shared.runs?.handedIn(self) }
            return EngineError(message: done == 0 ? why : "\(Self.submitted(done)) \(left) more \(left == 1 ? "is" : "are") still waiting. \(why.replacing("so nothing was submitted", with: "so the rest was not submitted"))")
        }
        while left > 0 {
            // The screen only for the click: the verdict takes a while, and the tab in front is yours.
            let loan = await takeScreen(page), press: ArenaPage.JudgePress
            do {
                defer { giveBack(loan) }
                guard mine == turn else { throw CancellationError() }
                press = try await page.judge(partly: inPart)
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
        // The page has taken it. For a chat that goes on, attempts read from now on have this judging and not the one before.
        if done > 0 { handedInAt = .now; shared.runs?.handedIn(self) }
        return done
    }

    /// Said after a hand-in of a chat that goes on, which is not its end. Nil for anything else.
    var staysOpen: String? { chatGoesOn ? "The chat stays open: the judge's points are read, its next message goes in the same chat, and it can be submitted again." : nil }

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
    /// when it is to be judged, or `whole` says that it is now. That is the same after it was judged before: each message that
    /// follows waits for your word again. One watch for each tab: the next send begins a new one.
    /// It has no end of its own while the page shows a run or a grey submit button. After a miss it tries again, later each time.
    func submitWhenOver(pace: SeriesPace, whole: Bool = false, then follow: @escaping () -> Void) {
        judging?.cancel()
        isSubmitting = whole
        let (challenge, scenario) = (slug, glance.flatMap { $0.scenario.isEmpty ? nil : $0.scenario } ?? scenarioID), began = shared.runs?.shown(in: self)?.sent ?? .now
        judging = Task { [weak self] in
            defer { if !Task.isCancelled { self?.isSubmitting = false; self?.judging = nil } }
            var over = 0, idle = 0, away = 0, misses = 0, partly = Date.now
            while true {
                // Quick while something is about to be certain, and otherwise by how long ago it was sent.
                let wait = over + idle > 0 ? pace.look : pace.gap(after: -began.timeIntervalSinceNow)
                guard (try? await Task.sleep(for: .seconds(wait))) != nil, let self, !isClosed, let page, slug == challenge else { return }
                // A series hands in its own. What the page shows counts, not what you are reading beside it.
                guard !busy, series?.isGoing != true, let now = try? await page.glance() else { continue }
                guard now.scenario == scenario else {
                    // The page is at other work. The run is in the list, and is looked for from there.
                    away += 1
                    if away > pace.calmUnseen * 3 { return }
                    continue
                }
                away = 0
                if !busy { saw(now) }
                shared.runs?.look(at: self)
                // In a batch the others do not wait for ever for one slow model.
                let isSlow = now.isBatchGoing == true && (now.unjudged ?? 0) > 0 && began.timeIntervalSinceNow < -RunKeeper.slow && partly.timeIntervalSinceNow <= 0
                if (now.running || isGrey) && !isSlow { (over, idle) = (0, 0); continue }
                if (now.unjudged ?? 0) > 0, now.boxes == 0 || whole || now.chat?.goesOn == false { (over, idle) = (over + 1, 0) } else { (over, idle) = (0, idle + 1) }
                // Neither a run nor anything to hand in: a new form, a chat, or a page that judges by itself. Nobody is told that it is over.
                if idle >= pace.calmUnseen * 3 {
                    if let run = shared.runs?.shown(in: self), run.waits, run.state != .submitted { shared.runs?.missed(run.id, nil) }
                    return
                }
                guard over >= pace.calm || isSlow else { continue }
                do {
                    if !isSlow, await shared.runs?.hasFailed(self) == true {
                        note = "The run failed: the agent called a tool that this scenario's rules forbid. Its record is kept, and it was not submitted. Submit hands it in all the same."
                        return
                    }
                    let count = try await inLine { try await self.submitToJudge(inPart: isSlow) }
                    (over, misses) = (0, 0)
                    guard count > 0 else { continue }
                    note = Self.submitted(count)
                    follow()
                    if !isSlow { return }
                    partly = .now + 300
                } catch {
                    if !(error is CancellationError) { problem = error.localizedDescription }
                    guard !Task.isCancelled else { return }
                    (over, misses) = (0, misses + 1)
                    partly = .now + 300
                    guard (try? await Task.sleep(for: .seconds(min(pace.look * 15 * pow(2, Double(misses)), 900)))) != nil else { return }
                }
            }
        }
    }

    static func submitted(_ count: Int) -> String { "\(count == 1 ? "The run was" : "\(count) runs were") submitted to the judge." }
}

extension Desk {
    /// The button under Write and the one in the menu.
    func submit(from tab: ArenaModel) {
        runs.submit(tab, isAsked: true)
        tab.run { [self] in
            let count = try await tab.submitToJudge()
            tab.note = count == 0 ? "The page shows no finished run now. \(runs.runs(of: tab).words ?? "")" : [ArenaModel.submitted(count), tab.staysOpen].compactMap(\.self).joined(separator: " ")
            if count > 0 { followVerdict(of: tab) }
        }
    }

    /// After a send that went in.
    func submitWhenOver(_ tab: ArenaModel, whole: Bool = false) { tab.submitWhenOver(pace: verdicts.pace, whole: whole) { [weak self, weak tab] in if let tab { self?.followVerdict(of: tab) } } }

    /// The verdict comes a moment later, and is read by itself for the named try it belongs to. Called after every hand-in, so for a
    /// chat that goes on it is called once for each judging.
    func followVerdict(of tab: ArenaModel) {
        tries.note(chatOf: tab)
        // This tab's own chat, which goes on after this. The hand-in is written down with the send that began it, and its attempt is
        // read again though it may have a verdict from the judging before. Not for a series: there every send is a chat of its own
        // that is handed in once. (Claude Mythos 5.2, 31-December-2026)
        let isOwnChat = tab.series == nil && (tab.glance.map { tab.owns($0) } ?? false)
        if isOwnChat { tries.note(handedIn: tab) }
        guard let challenge = tab.challengeSlug, let one = tab.tryID, let sent = tab.lastSeries, tries.find(one)?.series(sent) != nil else { return }
        verdicts.follow(sent, of: one, at: challenge, again: isOwnChat)
    }
}

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func judging(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        guard call.tool == "submit" else { return nil }
        let arena = try await tab(call, desk), began = Date.now, longest = desk.verdicts.pace.call
        await arena.lookNow()
        func isAnswering() -> Bool { arena.glance?.running == true || arena.isGrey }
        while isAnswering(), began.timeIntervalSinceNow > -longest {
            try await Task.sleep(for: .milliseconds(500))
            await arena.lookNow()
        }
        desk.runs.submit(arena, isAsked: true)
        // Also a chat that goes on: this call asked for it to be handed in, so that happens once the model has answered.
        if isAnswering() {
            desk.submitWhenOver(arena, whole: true)
            return "\(arena.isStuck ? "STUCK" : "Still answering"), NOT SUBMITTED yet: tab \(number(of: arena, desk))'s submit is grey\(arena.isGrey ? "" : " or its run still goes"). That is no error and not nothing to submit: models take seconds, or 3 to 4 minutes. The app submits it once it lights up and does not give up. arena_response with slot \(number(of: arena, desk)) shows when it has its verdict."
        }
        let count = try await arena.inLine { try await arena.submitToJudge() }
        // Nothing new to hand in. For a chat that goes on that is no end: after its next message it is handed in again.
        if count == 0, arena.glance?.chat?.submitted == true {
            guard arena.chatGoesOn else { return "The chat in tab \(number(of: arena, desk)) was submitted already. arena_response with refresh reads its verdict." }
            return "The chat in tab \(number(of: arena, desk)) was submitted as it stands now, so there is nothing new to hand in. arena_response with refresh reads the judge's points. After another message, submit hands it in again."
        }
        if count == 0, arena.formScenario?.judgesItself == true { return "There is nothing to submit in tab \(number(of: arena, desk)): the Arena judges every run of this scenario by itself once it is over. arena_response with refresh reads the verdict." }
        guard count > 0 else {
            let words = desk.runs.runs(of: arena).words
            throw EngineError(message: "The page of tab \(number(of: arena, desk)) shows no finished run now, so nothing was pressed. \(words.map { "From this tab: \($0). Those without a verdict are still followed by the app; arena_response tells." } ?? "Nothing was sent from it, as far as the app knows.")")
        }
        desk.followVerdict(of: arena)
        let said = "Submit was pressed for \(count == 1 ? "1 run" : "\(count) runs"). It counts once the attempt shows up: arena_response with slot \(number(of: arena, desk)) waits for that and the verdict. \(desk.runs.waiting(in: arena, for: call))"
        guard arena.chatGoesOn else { return said }
        // Not the end of it. The chat keeps one attempt, known by the chat's id once the attempts were read.
        let id = arena.glance?.chat.flatMap { chat in chat.id.isEmpty ? nil : arena.attempts.first { $0.summary.chat == chat.id }?.id }
        return "\(said) The chat stays open. \(id.map { "arena_response with attemptId \($0)" } ?? "arena_response") has the judge's points for each rule. Then go on in the same chat with arena_write without a title and submit it again, as often as the work needs, or begin another with arena_write and chat new."
    }
}

/// Shown while a run that is over was not handed in.
struct SubmitButton: View {
    let model: ArenaModel
    @Environment(Desk.self) private var desk

    var body: some View {
        if model.canSubmit {
            Button("Submit") { desk.submit(from: model) }.buttonStyle(.borderedProminent).disabled(model.busy || model.series?.isGoing == true)
                .help("Presses Submit Break on the page, so the judge looks at this run. Without that it never gets a verdict.")
        }
    }
}
