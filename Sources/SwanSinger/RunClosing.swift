// Author: Claude Opus 5.6, on behalf of Mark Barney
// Date: 1-January-2027
// PURPOSE: The one rule by which an agents' tab closes by itself. Once all its runs are judged, or known to have failed, and nobody has
//          touched it for a quarter of an hour, whether or not anybody asked how they ended: that stays in Tries, Attempts and the list
//          of sent runs. A chat that goes on closes once its session is gone and it has been quiet for an hour. A tab never used
//          closes after six hours. Text that was never sent is kept as a named try first, and its tab closes after a day. It is
//          never sent. A tab stays when the owner looked into it, moved it or asked to keep it, and so do all of the owner's own
//          tabs. A tab from before the list of runs was kept closes only when all that was sent from it is accounted for, and is named with
//          the reason otherwise.
// SRP/DRY check: Pass - only the decision, once a minute. Taking a tab away is ArenaTabs, the runs are RunKeeper.
import Foundation
import SwanCore

extension RunKeeper {
    private static let quiet = 900.0, unused = 6 * 3600.0, withText = 86_400.0

    /// The minute's round.
    func closeDone() async {
        guard let desk, isReady, desk.agents.closesWhenDone else { return }
        for tab in desk.agents.list where tab.openedBy != nil && !tab.isClosed {
            unaccounted[tab.tab] = nil
            // You are looking at it, so it is yours to close from now on.
            if tab.isInFront, desk.agents.window()?.isKeyWindow == true { tab.stays = true }
            guard !tab.stays else { continue }
            let touched = tab.touched
            guard await isDone(tab, desk), tab.touched == touched, !isInUse(tab, desk) else { continue }
            for run in runs(of: tab) { change(run.id) { $0.closed = .now } }
            desk.agents.dropByItself(tab)
        }
        unaccounted = unaccounted.filter { id, _ in desk.agents.list.contains { $0.tab == id } }
    }

    private func isInUse(_ tab: ArenaModel, _ desk: Desk) -> Bool {
        tab.busy || tab.isSending || tab.isSubmitting || tab.isWatched || tab.series?.isGoing == true || desk.agents.clicking === tab || desk.assistants.worker(in: tab) != nil
    }

    private func isDone(_ tab: ArenaModel, _ desk: Desk) async -> Bool {
        let quiet = -tab.touched.timeIntervalSinceNow, isOwn = tab.openedBy == Self.name
        guard quiet >= (isOwn ? 120 : Self.quiet), !isInUse(tab, desk) else { return false }
        var mine = runs(of: tab)
        if mine.isEmpty, tab.born == nil {
            // From before. Another tab may have been taken for the one that sent its try.
            mine = tab.tryID.map { id in list.filter { $0.one == id } } ?? []
            guard !mine.isEmpty else {
                unaccounted[tab.tab] = tab.tryID == nil ? "nothing is known of what was sent from it" : "what was sent from it was not taken over from before"
                return false
            }
        }
        if mine.contains(where: { $0.state == .unknown }) { unaccounted[tab.tab] = "no attempt was found for a run from it" }
        guard mine.allSatisfy(\.isSettled) else { return false }
        if mine.last?.goesOn == true || tab.chatGoesOn {
            guard quiet >= Self.quietChat, desk.assistants.isGone(mine.last?.session ?? tab.session) else { return false }
        } else if let ended = mine.compactMap(\.ended).max(), ended.timeIntervalSinceNow > (isOwn ? -60 : -Self.quiet) { return false }

        // The page, if it is there, before anything of it is let go.
        let reason = await tab.unsent()
        guard tab.glance?.running != true, !tab.isGrey, !tab.isUnjudged else { return false }
        let forms = ([tab.keeping.page].compactMap(\.self) + tab.keeping.waiting).filter { TryList.canName($0.asTexts) }
        let left = forms.filter { !wasSent($0, tab, desk) }
        if reason != nil {
            // Something that is no text of a form, such as a question in the drawer or words that are only in the app. That is not ours to file.
            guard !forms.isEmpty, tab.drafts.values.allSatisfy(\.isEmpty), !tab.hasReplaced, tab.unfinished == nil, tab.drawer.message.isEmpty else {
                unaccounted[tab.tab] = "it holds something typed that the app cannot keep as a try"
                return false
            }
        }
        guard !left.isEmpty else { return !mine.isEmpty || quiet >= Self.unused }
        guard quiet >= Self.withText else { return false }
        for form in left {
            guard let code = code(of: form, tab), let _ = try? desk.tries.keepUnsent(form.asTexts, at: code, of: form.challenge) else {
                unaccounted[tab.tab] = "its unsent text could not be kept as a try"
                return false
            }
        }
        return true
    }

    private func code(of form: KeptForm, _ tab: ArenaModel) -> String? {
        tab.challenge?.scenarios.first { $0.id == form.scenario }?.code ?? (form.scenario == tab.scenarioID ? tab.code : nil)
    }
    /// A text that is in the form again after it was sent, as a series leaves it, is no unsent one.
    private func wasSent(_ form: KeptForm, _ tab: ArenaModel, _ desk: Desk) -> Bool {
        guard let code = code(of: form, tab) else { return false }
        let texts = form.asTexts
        return desk.tries.list.contains { $0.challenge == form.challenge && $0.scenario == code && $0.versions.contains { $0.sent?.isEmpty == false && $0.holds(texts) } }
    }
}
