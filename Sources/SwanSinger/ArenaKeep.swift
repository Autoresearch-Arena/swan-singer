// Author: Claude Opus 5.6 High; the whole way of a kept text gone through once more by Claude Opus 5.6 Low, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         A text for a chat that is not this tab's asks for a new chat in so many words, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: Keeps the text that is in the page's own form, tab by tab, for when the page or the app goes away before it was
//          sent. Takes in every reading of the form, says when a text was sent, emptied or lost, and has it go back by itself
//          once the page is there again. What could not go back stays, with a bar under Write to try again.
// SRP/DRY check: Pass - what is kept and its file are SwanCore's KeptForms, bringing a page to its scenario and text is settleIn
//          in ArenaTab, as for copies. Text that is only in the app is ArenaModel's drafts, which are kept by themselves.
import Foundation
import SwanCore
import SwiftUI

extension ArenaModel {
    // MARK: Taking in what the form holds

    /// The form as it was just read. `look` is what a look at the page said right after, if there was one: only that tells an
    /// attempt in the form's place from a form that is still being drawn.
    func notice(_ now: ArenaForm, _ look: ArenaPage.Glance? = nil) {
        seenForm = now
        guard !isClosed, let challenge, slug == challenge.slug, let here = challenge.scenarios.first(where: { $0.id == now.scenario }) else { return }
        guard !now.fields.isEmpty else {
            guard let look, look.attempt else { return }
            lastSent = nil
            guard let page = keeping.page else { return }
            if page.scenario != here.id { keeping.park("The page went to another scenario before it was sent.") }
            // A run in the form's place: you pressed Send on the page itself.
            else if look.running || judged != nil { keeping.wasSent() }
            // The run can show a moment after the form has gone, so the next look decides.
            else if !isFormGone { isFormGone = true } else { leftForm() }
            return
        }
        let wasGone = isFormGone, text = KeptForm(now, in: here, of: challenge.slug)
        isFormGone = false
        // The page can go on showing for a moment what it has just sent. The same text in a new form is one to keep again.
        if (look ?? glance)?.running == true, !text.filled.isEmpty, lastSent?.covers(text) == true { return }
        lastSent = nil
        // An attempt was in between, so this is a new form, and not one that you emptied.
        if wasGone, let page = keeping.page, !text.covers(page) { leftForm(isSent: look?.running == true) }
        keeping.see(text)
    }

    /// An attempt took the place of the form. What the form held is not in a new one, so this comes before that is taken in.
    func leftForm(isSent: Bool = false) {
        if isSent || judged != nil { keeping.wasSent() } else { keeping.park("The page showed an attempt in place of the form before it was sent.") }
    }

    /// Right before Send is pressed. From here on nobody knows whether it goes in, so if the page or the app is gone before that is
    /// known, the text is still there but never goes back by itself. Gives the text for `wasNotSent`.
    @discardableResult func willSend(_ form: ArenaForm) -> KeptForm.ID? {
        notice(form)
        return keeping.isBeingSent("Send was pressed, and it is not known whether it went in. Look at Attempts before you send it again.")
    }
    /// It is certain that this press sent nothing, so the text is what the form holds and nothing more.
    func wasNotSent(_ form: ArenaForm, _ doubt: KeptForm.ID?) {
        notice(form)
        if let doubt { keeping.forget(doubt) }
    }
    func wasSent(_ form: ArenaForm, in scenario: Challenge.Scenario, of challenge: String) {
        let text = KeptForm(form, in: scenario, of: challenge)
        keeping.see(text)   // it was on the page, so it does not wait any more either
        keeping.wasSent()
        (lastSent, hasRead) = (text, false)
    }

    /// The page is going away or gone. What it held goes back once there is a page again.
    func willComeBack() {
        seenForm = nil
        guard !isClosed, let text = keeping.comeBack() else { return }
        guard text.challenge == challengeSlug else { return keeping.stay() }
        guard arrival?.kept != text.id else { return }
        scenarioID = text.scenario
        arrival = Arrival(model: arrival?.model ?? modelName ?? "", models: arrival?.models ?? batch, scenario: text.scenario, texts: text.texts, kept: text.id, isQuiet: !isInFront && !isAgents)
    }

    /// The last words typed on the page, before the app closes.
    func lastLook() async {
        guard let page, slug != nil else { return }
        for _ in 0..<40 where busy || isLooking { try? await Task.sleep(for: .milliseconds(25)) }
        guard !busy else { return }
        let mine = turn
        guard let text = try? await page.peek(knowing: seenForm), let now = try? await page.glance(), mine == turn else { return }
        if text.fields.isEmpty { isFormGone = true }   // there is no next look to wait for
        notice(text, now)
    }

    /// Writes it down, after every change.
    func writeKept() {
        guard !isClosed, let store = shared.forms else { return }
        do {
            let aside = try store.write(keeping, for: tab, settingAside: isKeptUnreadable)
            if let aside { keepTrouble = "What was kept of this tab's form could not be read. It was put aside as \(aside), in the folder Forms beside the app's other files." }
            else if didNotKeep { keepTrouble = nil }
            (isKeptUnreadable, didNotKeep) = (false, false)
        } catch { (keepTrouble, didNotKeep) = ("The text in this tab's form could not be kept on this Mac, so it is only on the page: \(error.localizedDescription)", true) }
    }

    // MARK: Going back

    /// What came of bringing texts to the page.
    enum Brought { case done, needsForm, needsScreen }

    /// Texts for the form, into the page's boxes and nowhere else, so that unsent text of yours in the app stays as it is.
    /// What does not get there stays kept.
    func bring(_ wanted: Arrival, to page: ArenaPage, _ trouble: inout [String]) async throws -> Brought {
        let mine = turn
        @MainActor func stillOn() throws { if mine != turn { throw CancellationError() } }
        // The page opens your last attempt at a scenario, and that has no boxes.
        let look = try await page.glance(), isOldChat = look.chat?.begun == true && !owns(look)
        try stillOn()
        // A next message is for its own chat and no other.
        if isOldChat, chat != nil, chatID != nil, !wanted.isCopy, !wanted.isAsked {
            leave(wanted, "The page shows another chat than the one this was written in.")
            return .done
        }
        if form?.fields.isEmpty == true || isOldChat {
            // It may be the attempt that this very text became, sent on the page while nobody looked.
            if let kept = wanted.kept.flatMap(keeping.find), kept.comesBack, kept.wasOnPage {
                await attemptsSince(wanted.since)
                try stillOn()
                guard keeping.find(kept.id)?.comesBack == true else { return .done }
            }
            // The chat showing is not this tab's, so the text must never become its next message: a new chat, said in so many words.
            // This tab's own chat is not an old one, also after it was submitted, and takes the text as its next message further down.
            if isOldChat { try await openForm(.new) }
            let new = try await page.fresh()   // leaves a new chat as it is
            try stillOn()
            if !new.fields.isEmpty { leftForm() }
            form = new
        } else {
            // It can be there already and still be drawn anew, and then what was put in is gone.
            form = try await page.settled()
            try stillOn()
        }
        guard let form, !form.fields.isEmpty, let scenario, let slug = challengeSlug else { return .needsForm }
        let kept = wanted.kept.flatMap(keeping.find), now = KeptForm(form, in: scenario, of: slug)
        // A copy, or a text you asked for, may take the place of what is there. Not once it has waited for a form: you or an
        // assistant may have written in that one since.
        if let kept, wanted.needsForm || !(wanted.isCopy || wanted.isAsked), kept.clashes(with: now) {
            notice(form)   // some of it can be there, and is only let go of below
            keeping.settle(kept.id, left: kept.missing(from: now), "The page has other text in this form, and that was left as it is.")
            if keeping.find(kept.id) != nil { note = "The page has other text in its form. Yours from before is kept under Write." }
            return .done
        }
        let (fillings, lost) = fillings(for: wanted.texts, in: form, at: scenario)
        // Read now, because you may have come to this tab since.
        if arrival?.isQuiet == true, needsScreen(fillings, in: form, at: scenario) { return .needsScreen }
        _ = try await putNow(fillings, onlyOnPage: true)
        if let kept {
            // Only what is there when the page is done drawing counts. What it lost again goes in once more, but never over
            // something you wrote meanwhile.
            self.form = try await page.settled()
            try stillOn()
            if let form = self.form, form.scenario == scenario.id, !form.fields.isEmpty {
                let there = KeptForm(form, in: scenario, of: slug), again = self.fillings(for: wanted.texts, in: form, at: scenario).found
                // A surface that the page refused a moment ago is not asked for a second time.
                if !kept.missing(from: there).isEmpty, !kept.clashes(with: there), problem == nil || !lacksSurfaces(again, in: form, at: scenario) {
                    problem = nil
                    _ = try await putNow(again, onlyOnPage: true)
                }
            }
        }
        if let problem { trouble.append(problem) }
        if !lost.isEmpty { trouble.append("There is no box here for \(lost.formatted(.list(type: .and))).") }
        if kept != nil {
            leave(wanted, trouble.last ?? "The page did not take it.")
            if !wanted.isCopy, trouble.isEmpty { note = "Your text from before is back in the form." }
        }
        return .done
    }

    /// Where each text goes, and the names that have no place here.
    private func fillings(for texts: [(name: String, text: String)], in form: ArenaForm, at scenario: Challenge.Scenario) -> (found: [Filling], lost: [String]) {
        var found: [Filling] = [], lost: [String] = []
        let names = form.ownNames(in: scenario)
        for (name, text) in texts {
            // By exactly its name first. Reading a name the way an assistant writes it passes over some, such as a lone "text".
            let same = names.filter { $0.name == name }
            if let target = same.count == 1 ? .box(same[0].box.id) : scenario.target(named: name, on: form) { found.append(Filling(target: target, text: text)) } else if !text.isEmpty { lost.append(name) }
        }
        return (found, lost)
    }

    /// Some of it needs real clicks, and those need the page on the screen.
    private func needsScreen(_ fillings: [Filling], in form: ArenaForm, at scenario: Challenge.Scenario) -> Bool {
        !wantsSite.isEmpty || lacksSurfaces(fillings, in: form, at: scenario) || fillings.contains { filling in
            box(filling.target).map { $0.kind == "choice" && $0.value != filling.text } ?? false
        }
    }

    private func lacksSurfaces(_ fillings: [Filling], in form: ArenaForm, at scenario: Challenge.Scenario) -> Bool {
        !form.missing(for: fillings.compactMap { if case .spot(let spot, _) = $0.target { spot } else { nil } }, in: scenario).isEmpty
    }

    /// Whatever of a text did not get to the page stays under Write, with the reason.
    func leave(_ wanted: Arrival, _ why: String) {
        guard let kept = wanted.kept.flatMap(keeping.find) else { return }
        // First what the page holds: from here on the kept text is gone, and the work on this page can take long after that.
        if let form { notice(form) }
        let now = form.flatMap { form in challenge?.scenarios.first { $0.id == form.scenario }.map { KeptForm(form, in: $0, of: kept.challenge) } }
        let left = now.map { $0.scenario == kept.scenario ? kept.missing(from: $0) : kept.filled } ?? kept.filled
        keeping.settle(kept.id, left: left, why, isPart: left.count < kept.filled.count)
    }

    /// The tab is shown or used now, so its page may have the screen for what is still to be done on it.
    func goOn() {
        guard arrival?.isQuiet == true else { return }
        arrival?.isQuiet = false
        guard arrival?.needsScreen == true else { return }
        arrival?.needsScreen = false
        run(waits: true) { [self] in
            form = try await page?.form()
            try await settleIn()
        }
    }

    /// The button under Write. What stands in those boxes on the page is replaced, and stays in reach there.
    func bringBack(_ kept: KeptForm) {
        run { [self] in
            scenarioID = kept.scenario
            keeping.stay("Another text was put back in the form instead.")   // one that was still waiting for its form
            arrival = Arrival(scenario: kept.scenario, texts: kept.texts, kept: kept.id, isAsked: true)
            form = try await page?.form()
            try await settleIn()
        }
    }

    // MARK: Saying so

    /// Those to show at the scenario you are looking at. One whose scenario is not offered any more shows at every scenario.
    var keptHere: [KeptForm] {
        guard !isSending, let challenge else { return [] }
        return keeping.waiting.filter { one in !one.comesBack && one.challenge == challenge.slug && (one.scenario == scenarioID || !challenge.scenarios.contains { $0.id == one.scenario }) }
    }

    /// In a few words, for an assistant's list of tabs. Nil when nothing waits.
    var keptWords: String? {
        func count(_ boxes: [KeptForm.Box]) -> String { boxes.count == 1 ? "1 box" : "\(boxes.count) boxes" }
        var said: [String] = []
        if let arrival, let text = arrival.kept.flatMap(keeping.find) {
            said.append("holds text in \(count(text.filled)) from before, which goes back in the form by itself \(arrival.needsForm ? "once the page shows an empty form" : "when the tab is used")")
        }
        let left = keeping.waiting.filter { !$0.comesBack }.flatMap(\.filled)
        if !left.isEmpty { said.append("keeps text of \(count(left)) that is not on the page; arena_form shows what belongs to its scenario") }
        return said.isEmpty ? nil : said.joined(separator: ", and ")
    }
}

/// Under Write: text that was in the page's form before and is not there now. Yours until you let go of it.
struct KeptTextBar: View {
    let model: ArenaModel

    var body: some View {
        ForEach(model.keptHere) { kept in
            VStack(alignment: .leading, spacing: 4) {
                Text("Text from this form is kept here: \(kept.filled.map(\.name).formatted(.list(type: .and))). \(kept.why ?? "")")
                    .foregroundStyle(Palette.pending).lineLimit(4).help(kept.filled.map { "\($0.name):\n\($0.text.prefix(400))" }.joined(separator: "\n\n"))
                HStack(spacing: 6) {
                    Button("Put It Back") { model.bringBack(kept) }.disabled(model.busy || model.page == nil || model.slug != kept.challenge)
                        .help("Puts it in the page's form again, and adds the surfaces it needs. Nothing is sent.")
                    Button("Copy") { Clipboard.copy(kept.filled.count == 1 ? kept.filled[0].text : kept.filled.map { "\($0.name):\n\($0.text)" }.joined(separator: "\n\n")) }
                    Spacer(minLength: 0)
                    Button("Close", systemImage: "xmark") { model.keeping.forget(kept.id) }.labelStyle(.iconOnly).help("Let go of this text")
                }
            }
            .font(.callout).controlSize(.small)
            .padding(.horizontal, 8).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
