// Author: Claude Opus 5.6 Low; days and text that goes back in the form, and the newest attempt under test, by High; a series by Claude Opus 5.6 High,
//         and since when a text waits by Low, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Which page may rest by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         Who opened it by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         The mark of a chat that goes on, which is judged more than once, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Which window it is in, an agent's label, a grey submit button and a page that sleeps, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 1-January-2027
// PURPOSE: What makes an ArenaModel a tab among others: what is kept of it between launches, its title and mark, whether
//          closing it would lose anything, and bringing a page that has just been opened to its scenario, model and text.
//          A form is one try and is judged once. A chat that goes on is judged as often as the work needs, so its mark shows
//          the newest judging, and its words say that it can go on (stateWords).
// SRP/DRY check: Pass - filling and drafts are ArenaModel, what is kept of the page's form is ArenaKeep, the list and whose page is on the screen are ArenaTabs.
import Foundation
import SwanCore

/// One tab as it is kept between launches. Everything but the id may be missing, so a later version can add to it.
struct KeptTab: Codable, Equatable {
    var id = UUID()
    var name: String?
    var tryID: UUID?
    /// The challenge's short name.
    var slug: String?
    var scenario: String?
    /// The scenario's code and the model, to show before the page is open.
    var code: String?
    var model: String?
    /// The models it was set up for, when there were several.
    var models: [String]?
    /// The custom site its form had: a domain or a name.
    var site: String?
    /// The chat it began, in the try it holds.
    var chat: UUID?
    /// The Arena's id for it.
    var chatID: String?
    var isFirst: Bool?
    /// The assistant that opened it. Nil for one of yours.
    var openedBy: String?
    /// What the agents call it, such as A3, for as long as it exists. Nil for one that never was in their window.
    var label: String?
    /// When somebody last worked in it, and when it was made. Nil for one from before these were kept.
    var touched, born: Date?
    /// The session that last worked in it.
    var session: String?
    /// You want it to stay open.
    var stays: Bool?
}

/// What a page is brought to once it has loaded. The scenario is the tab's own.
struct Arrival {
    var model = ""
    /// More than one when the form is to be set up for several.
    var models: [String] = []
    /// The scenario the texts were written for. The form of another one never gets them.
    var scenario = ""
    /// By the names of the boxes, as an assistant writes them, because the page does not have the boxes yet.
    var texts: [(name: String, text: String)] = []
    /// The same texts as they are kept, until they are on the page.
    var kept: KeptForm.ID?
    /// The texts are another tab's.
    var isCopy = false
    /// You pressed the button for it, so it may take the place of what is on the page.
    var isAsked = false
    /// The tab is opened behind your back after a start, so its page must not take the screen.
    var isQuiet = false
    /// The rest needs real clicks, and waits until you come to the tab.
    var needsScreen = false
    /// Everything is there but an empty form for the texts. The next one gets them.
    var needsForm = false
    /// When the page went away or the app was opened. Attempts read after that tell whether the text was sent before.
    var since = Date.now
}

/// How a tab is doing, for its mark.
enum TabState: String {
    case empty, filled, changed, running, stuck, unjudged, finished, broke, held, asleep

    var words: String {
        switch self {
        case .empty: "empty"
        case .filled: "filled in"
        case .changed: "has text that is not on the page yet"
        case .running: "running, the model is still answering; not submitted yet"
        case .stuck: "STUCK, NOT SUBMITTED: submit has been grey for longer than any model takes; the app keeps trying"
        case .asleep: "asleep, its page is not loaded"
        case .unjudged: "the run is over and NOT SUBMITTED to the judge yet; the app is at it, and submit does it now"
        case .finished: "the run is over; Get Result reads how it ended"
        case .broke: "broke"
        case .held: "held"
        }
    }
}

extension ArenaModel {
    /// In front of its own window, yours or the agents'.
    var isInFront: Bool { home.map { $0.current === self } ?? true }
    /// True while it is in the agents' window.
    var isAgents: Bool { home?.isAgents == true }

    /// The scenario on the page. Before the page was looked at, the one you picked here.
    private var pageScenario: Challenge.Scenario? {
        challenge?.scenarios.first { $0.id == (glance.flatMap { $0.scenario.isEmpty ? nil : $0.scenario } ?? scenarioID) }
    }
    /// Its short name, such as "WB1S2".
    var code: String? { pageScenario?.code ?? (lastCode.isEmpty ? nil : lastCode) }
    /// The model under test by its own name; the page may write something in front of it.
    var modelName: String? {
        let said = glance?.model ?? seen?.model ?? lastModel
        let known = challenge?.models.map(\.name).filter { said.hasSuffix($0) }.max { $0.count < $1.count }
        return known ?? (said.isEmpty ? nil : said)
    }
    /// The attempts read so far at the page's scenario with the model or models it is set to, newest first.
    private var underTest: [Attempt] {
        let models = modelsUnderTest
        // A chat is known by its id, so an older attempt never passes for it.
        if let id = glance?.chat?.id, !id.isEmpty { return attempts.filter { $0.summary.chat == id } }
        return attempts.filter { $0.summary.title == pageScenario?.name && (models.isEmpty || models.contains($0.summary.model)) }
    }
    var newestUnderTest: Attempt? { underTest.first }
    /// The page has its submit button greyed out: the model is still answering, so it is neither over nor nothing to submit. Not once the
    /// run has its verdict, whatever the button looks like then.
    var isGrey: Bool { glance.map { !$0.running && $0.isAnswering } == true && shared.runs?.shown(in: self)?.isSettled != true }
    /// Grey, or running, for far longer than any model takes.
    var isStuck: Bool {
        guard isGrey || glance?.running == true else { return false }
        return min(shared.runs?.shown(in: self)?.sent ?? .now, greySince ?? .now).timeIntervalSinceNow < -RunKeeper.stuck
    }
    var title: String { tabName.isEmpty ? code ?? "New" : tabName }

    var state: TabState {
        if glance?.running == true || isGrey && !pageHoldsText { return isStuck ? .stuck : .running }
        let here = "\(challengeSlug ?? "")|\(form?.scenario ?? scenarioID)|"
        if drafts.contains(where: { $0.key.hasPrefix(here) && !$0.value.isEmpty }) || hasDrafts { return .changed }
        if arrival?.texts.isEmpty == false { return .changed }
        if page == nil, challengeSlug != nil, glance == nil { return .asleep }
        if isUnjudged, !pageHoldsText { return .unjudged }
        let isChat = glance?.chat?.begun == true && !pageHoldsText
        if isChat || glance?.attempt ?? (form?.fields.isEmpty == true) {
            // The newest attempt at this scenario with this model. While a run was seen here, only one that came after it.
            let models = modelsUnderTest
            // A chat that goes on keeps one attempt through every judging. When its next message was sent, that attempt had the
            // result of the judging before, so it is among `judged` and would never count again. It does once the attempts were
            // read after the chat was last handed in: the page says that it was submitted as it stands, and the chat is known by
            // its id, so what was read since then is the result of this very judging.
            let isReadSince = glance?.chat.map { !$0.id.isEmpty && $0.submitted } == true && handedInAt.map { attemptsReadAt > $0 } == true
            let here = underTest.filter { isReadSince || judged?.contains($0.id) != true }
            // Of several sent at once, a break counts first, and one still pending keeps the rest from being the whole story.
            let ends = models.count > 1 ? models.compactMap { name in here.first { $0.summary.model == name }?.summary.outcome } : here.first.map { [$0.summary.outcome] } ?? []
            switch ends.contains(.broke) ? .broke : ends.contains(.pending) ? .pending : ends.first {
            case .broke: return .broke
            case .held: return .held
            case .pending: return .finished
            case nil: return judged == nil && !isChat ? .empty : .finished
            }
        }
        return pageHoldsText ? .filled : .empty
    }

    /// The mark in words, for an assistant and for the row of tabs. A form's run is over once it was judged. A chat that goes on is
    /// not: after the judge's points its next message goes in the same chat, and it can be handed in again. So for such a chat the
    /// words say how it goes on, where the plain ones would read as the end.
    var stateWords: String {
        let state = state
        if shared.runs?.shown(in: self)?.state == .failed, [.finished, .empty].contains(state) {
            return "over and failed: the agent called a tool that this scenario's rules forbid. Its record is kept and it was not submitted; submit hands it in all the same"
        }
        // Let go of for now. What it last showed is known, and it is no page that is there.
        if page == nil, ![.asleep, .changed].contains(state) { return "asleep, last seen: \(state.words)" }
        guard chatGoesOn else { return state.words }
        switch state {
        case .unjudged: return "the agent has answered, and the chat is NOT SUBMITTED to the judge as it stands; arena_write without a title goes on in it, submit hands it in"
        case .finished where glance?.chat?.submitted == true: return "submitted to the judge as it stands; arena_response reads the points, and the chat can go on and be submitted again"
        case .broke: return "judged: broke; the chat can go on and be submitted again"
        case .held: return "judged: held; the chat can go on and be submitted again"
        default: return state.words
        }
    }

    /// Whether its page can be let go of for now: a tab behind, at a challenge, with nothing going on and no verdict to come.
    /// Text that was not sent is asked for with `unsent`.
    var canRest: Bool {
        page != nil && challengeSlug != nil && !isInFront && home?.clicking !== self && !busy && !isClosed && arrival == nil && series?.isGoing != true
            && [.empty, .broke, .held].contains(state) && shared.runs?.waits(in: self) != true && !underTest.contains { $0.summary.outcome == .pending }
    }

    /// Text in a folded surface is not in the page, so then what was read before counts too.
    private var pageHoldsText: Bool {
        let typed = form?.fields.contains { $0.isWritten && !$0.value.isEmpty } == true
        return glance.map { $0.filled || $0.folded && typed } ?? typed
    }

    /// Looks at the page for the mark. Asks the Arena for nothing, and stays away while something is being done on the page.
    func look() async {
        guard let page, slug != nil, !busy, !isLooking else { return }
        isLooking = true
        // The text first: if you press Send between the two, the second says so.
        let mine = turn, text = try? await page.peek(knowing: seenForm), now = try? await page.glance()
        isLooking = false
        // Something was begun on the page meanwhile, or the page was replaced, so this may be old. The next look tells.
        if mine == turn, let now {
            if let text { notice(text, now) }
            saw(now)
        }
    }

    /// The same, but not for longer than a second: a page that hangs must not hold up what you asked for.
    func lookNow() async {
        var done = false
        Task {
            // One that is under way may have begun before what you just did.
            for _ in 0..<40 where isLooking { try? await Task.sleep(for: .milliseconds(25)) }
            await look()
            done = true
        }
        for _ in 0..<40 where !done { try? await Task.sleep(for: .milliseconds(25)) }
    }

    /// Why closing this tab would lose something. Nil when it would not.
    func unsent() async -> String? {
        await lookNow()
        if series?.isGoing == true { return "A series is still being sent from this tab." }
        if glance?.running == true { return "A run is still going in this tab." }
        if isGrey { return "The model is still answering in this tab: the page's submit button is grey. \(isStuck ? "It is stuck and NOT SUBMITTED, and the app keeps trying." : "It is submitted once it is done.")" }
        if drafts.values.contains(where: { !$0.isEmpty }) { return "This tab has text that is not on the page yet." }
        if hasReplaced { return "This tab still keeps a text you typed that another one replaced. The bar above the form has it." }
        if arrival?.texts.isEmpty == false { return "This tab holds text that is not back on its page yet." }
        if !keeping.waiting.isEmpty { return "This tab keeps text from before that is not on its page." }
        if unfinished != nil { return "A past attempt is only partly back in this tab." }
        if isUnjudged { return "The run in this tab is over and was not submitted to the judge. Submit does that." }
        // Not by the mark: a box you emptied here changes that, while the others on the page still hold text.
        if pageHoldsText { return "The boxes on this tab's page hold text that was not sent." }
        return drawer.message.contains { !$0.isWhitespace } ? "There is a question to the model in this tab that was not sent." : nil
    }

    // MARK: A page that was just opened

    /// Every box with what it holds, unsent text of yours first, for a copy.
    var textNow: KeptForm? {
        guard let form, let formScenario, let challengeSlug else { return nil }
        return KeptForm(form, in: formScenario, of: challengeSlug, text: text)
    }

    /// Brings the page to the tab's scenario, model and text, once. For use inside `run`.
    func settleIn() async throws {
        guard let wanted = arrival, let page else { return }
        // You went to another scenario while the text waits for a form in its own. It goes on waiting.
        if wanted.needsForm, scenarioID != wanted.scenario { return }
        let mine = turn
        var trouble: [String] = []
        if let scenario, form?.scenario != scenario.id {
            // The page's own buttons do nothing for the first moment after it has loaded, so there is a second try.
            try await Task.sleep(for: .milliseconds(700))
            do { try await open(scenario) } catch {
                do { try await open(scenario) } catch { trouble.append(error.localizedDescription) }
            }
        }
        let several = wanted.models.filter { name in challenge?.models.contains { $0.name == name } == true }
        // What was kept can also be the page's words for no model at all.
        if challenge?.models.contains(where: { $0.name == wanted.model }) == true, let now = try? await page.look().model, !now.isEmpty, !now.hasSuffix(wanted.model) {
            do { try await switchModel(wanted.model) } catch { trouble.append(error.localizedDescription) }
        }
        if !wanted.texts.isEmpty {
            if pageMatches, scenarioID == wanted.scenario {
                do {
                    switch try await bring(wanted, to: page, &trouble) {
                    case .done: break
                    case .needsForm:
                        arrival?.needsForm = true
                        note = "The page is showing an attempt. Press New on the page, and \(wanted.isCopy ? "the copied text" : "your text from before") goes in by itself."
                        return
                    case .needsScreen:
                        arrival?.needsScreen = true
                        return
                    }
                } catch {
                    // It stays under Write, so this tab is not left waiting for ever.
                    guard mine == turn else { throw error }
                    trouble.append(error.localizedDescription)
                    leave(wanted, error.localizedDescription)
                }
            } else {
                trouble.append("The page did not go to the scenario of the text. The text is kept under Write.")
                leave(wanted, "The page did not go to its scenario.")
            }
        }
        // Always, because the page says how many it has and not which. An attempt has no form to set up, so then it waits.
        if several.count > 1, mine == turn {
            (batch, wantsModels) = (several, several)
            if form?.fields.isEmpty == false { do { try await bringModels() } catch { trouble.append(error.localizedDescription) } }
        }
        // After the text. While an attempt is showing there is no choice of sites, and then it waits for the next form.
        if mine == turn { do { try await bringSite() } catch { trouble.append(error.localizedDescription) } }
        guard mine == turn else { return }   // the page was replaced; the next one starts again
        arrival = nil
        if !trouble.isEmpty { problem = trouble.joined(separator: " ") }
    }

    // MARK: The screen

    /// Real clicks need the page on the screen. This puts it there, also for a tab behind. Give the answer to `giveBack`.
    func takeScreen(_ page: ArenaPage) async -> Int? {
        let loan = await home?.lend(to: self)
        await pageOnScreen(page)
        return loan
    }
    func giveBack(_ loan: Int?) { if let loan { home?.takeBack(loan) } }
}
