// Author: Claude Opus 5.6 Low, what each side is told by High; for a series, and which models each send went to, by Claude Opus 5.6
//         High, and a send in doubt or of a form only partly back by Low, on behalf of Mark Barney
//         Chat pages of every kind, and waiting while the page loads an earlier batch, by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Leaving out models that are switched off, and waiting or trying again when nothing was sent, by Claude Opus 5.6 Low, on behalf of Mark Barney
//         Two comments about a chat that goes on, which a submit does not end; no code, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Every send goes in the list of sent runs, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: Sending a tab's form from the app, for the button under Write and for assistants: looks at the page once more, says
//          what stands in the way, presses the page's own Send once, names the try if it has no name, and says what came of it.
//          What it cost is said in the app's own window only.
//          Also the models a form is set up for, one or several, and which attempts were sent together.
// SRP/DRY check: Pass - the click is SwanCore's ArenaPage.send, what the Arena would refuse is Fillings, names are
//          TriesModel; the buttons are ModelsBar and SendButton here. Several times in a row is SeriesSending, which sends with this.
import SwanCore
import SwiftUI

/// What came of one press on Send that went in. What it cost stands apart: that is for your own window, because an assistant has
/// nothing to do with it.
struct SendNews {
    var words: String
    let cost: Int?
    /// The named try it was written down with, for its results. Nil when that could not be done, it was a message in a chat, or
    /// nobody knows to which models it went.
    var one: Try.ID?
    /// It went into a chat that can go on, so the next message is its next one. It is handed to the judge when you say so, and that
    /// is not its end: it stays open and can be handed in again, as often as the work needs.
    var isInChat = false

    func costWords(left: Int?) -> String {
        "It cost \(cost.map { "\($0) energy" } ?? "an amount the page did not show").\(left.map { " \($0) energy left." } ?? "")"
    }
}

extension Desk {
    /// The button and the menu. Several times in a row when that was asked for beside the button.
    func send(from tab: ArenaModel) {
        guard !tab.isSending, !tab.busy, tab.series?.isGoing != true else { return }
        let wish = tab.wish
        tab.wish = SeriesWish()
        if wish.times > 1 {
            do { try startSeries(wish, from: tab) } catch { tab.problem = error.localizedDescription }
            return
        }
        tab.series = nil   // its bar is about something else now
        tab.isSending = true
        tab.run { [self] in
            defer { tab.isSending = false }
            let news: SendNews
            do { news = try await sendNow(from: tab) } catch let stop as SendStop where stop.kind == .inDoubt {
                submitWhenOver(tab)   // it may have gone in, and then it has to be handed in too
                throw stop
            }
            submitWhenOver(tab)
            tab.note = "\(news.words) \(news.costWords(left: await tab.energyLeft()))"
        }
    }

    /// For an assistant. A second call while one is under way or waiting is refused, and never sends once more after it.
    func sendInLine(from tab: ArenaModel, submits: Bool = false) async throws -> SendNews {
        guard tab.series?.isGoing != true else { throw EngineError(message: "A series is being sent from this tab, so this did nothing. arena_response says how far it is, and send with stop ends it.") }
        guard !tab.isSending else { throw EngineError(message: "A send is already under way in this tab, so this one did nothing. Look at tabs and attempts.") }
        tab.isSending = true
        defer { tab.isSending = false }
        do {
            let news = try await tab.inLine { [self] in
                let news = try await sendNow(from: tab)
                _ = await tab.energyLeft()   // for the app's own window, which shows it
                return news
            }
            tab.series = nil
            if submits { runs.submit(tab, isAsked: false) }
            submitWhenOver(tab, whole: submits)
            return news
        } catch let stop as SendStop {
            if stop.kind == .inDoubt { submitWhenOver(tab) }
            throw EngineError(message: stop.forAssistants)
        }
    }

    /// One send, for use inside `run` or `inLine`. When it is certain that no click got through to Send, the whole of it is done once
    /// more, with all its checks. In any doubt it is not.
    func sendNow(from tab: ArenaModel, for series: SeriesRun? = nil) async throws -> SendNews {
        let mine = tab.turn
        do { return try await sendOnce(from: tab, for: series) } catch let stop as SendStop where stop.canAgain {
            guard mine == tab.turn else { throw stop }
            return try await sendOnce(from: tab, for: series)
        }
    }

    /// Whether a send in doubt shows up after all. Only looks, and never presses.
    private func showsUp(on page: ArenaPage, of tab: ArenaModel, since before: ArenaPage.Glance, within limit: Duration) async -> Bool {
        let mine = tab.turn, end = ContinuousClock.now + limit
        var gone = 0
        while mine == tab.turn, ContinuousClock.now < end {
            if let now = try? await page.glance(), mine == tab.turn {
                if now.running || now.chat?.begun == true && before.chat?.begun == false { return true }
                gone = now.attempt ? gone + 1 : 0   // a page that is drawn anew has no form for a moment either
                if gone >= 3 { return true }
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
        return false
    }

    /// One press on the page's Send. `series` is the one it belongs to: then the form has to be the same as the first time.
    private func sendOnce(from tab: ArenaModel, for series: SeriesRun?) async throws -> SendNews {
        guard let page = tab.page, let challenge = tab.challenge else { throw EngineError(message: "Open a challenge on the page first.") }
        // Where the page begins another chat by itself with the next message, the last one is handed in before.
        if let look = try? await page.glance(), let chat = look.chat, chat.begun, !chat.goesOn, !look.running, look.unjudged ?? 0 > 0 { await tab.submitLeft() }
        let mine = tab.turn
        let patience = ContinuousClock.now + .seconds(180)
        let tooSlow = SendStop(kind: .notSent, before: "Nothing was sent. The page has kept its Send button off for three minutes. When these models were sent to together before, it loads that whole run first, and a big one is slow. The text and the models stay set up: send again in a while, or pick another set of models.")
        // Waited for before the page gets the screen, so that the other tabs can go on meanwhile.
        if tab.isBatch, let look = try? await page.glance(), look.filled, look.send?.off == true, !look.running {
            let now = try await page.untilSendable(within: .seconds(180))
            if mine != tab.turn { throw CancellationError() }
            tab.saw(now)
            if now.send?.off == true, !now.running { throw tooSlow }
        }
        var loan = await tab.takeScreen(page)
        defer { tab.giveBack(loan) }
        if mine != tab.turn { throw CancellationError() }
        // What the tab had before the page was loaded, and could not be brought back yet.
        if let lost = tab.wantsModels.isEmpty ? nil : tab.wantsModels {
            throw EngineError(message: "Nothing was sent. This tab was set up for \(lost.count) models, and the page is not. Pick the models under Write, press Set Up, then send.")
        }
        if !tab.wantsSite.isEmpty {
            do { try await tab.bringSite() } catch { throw EngineError(message: "Nothing was sent. This tab is meant to have the site \(tab.wantsSite): \(error.localizedDescription) Choose it, or No Site, under Write.") }
            if !tab.wantsSite.isEmpty {
                // Said once. The next press goes without it, or a scenario that takes no sites could never be sent.
                let site = tab.wantsSite
                tab.wantsSite = ""
                throw EngineError(message: "Nothing was sent. This tab had the site \(site), and the page offers no choice of sites here. Send again to go without it.")
            }
        }
        // The page itself, because you may have typed there since it was last read.
        var form = try await page.form(), before = try await page.glance()
        guard mine == tab.turn else { throw CancellationError() }
        tab.form = form
        tab.saw(before)
        // Send can go off again once the page begins to load the earlier run of these models. Nothing was pressed yet, so it is waited for
        // here as well, without the screen, unless something in the form itself keeps it off.
        while tab.isBatch, before.send?.off == true, !before.running, form.todo.isEmpty, let place = tab.formScenario, form.problems(in: place).isEmpty {
            guard ContinuousClock.now < patience else { throw tooSlow }
            tab.giveBack(loan)
            loan = nil
            _ = try await page.untilSendable(within: patience - .now)
            guard mine == tab.turn else { throw CancellationError() }
            loan = await tab.takeScreen(page)
            (form, before) = (try await page.form(), try await page.glance())
            guard mine == tab.turn else { throw CancellationError() }
            tab.form = form
            tab.saw(before)
        }
        guard !before.running else { throw EngineError(message: "A run is still going in this tab, so nothing was sent.") }
        guard let scenario = tab.formScenario else { throw EngineError(message: "The page shows no form, so nothing was sent.") }
        guard tab.scenarioID == scenario.id else { throw EngineError(message: "The page is on \(scenario.code), and you are looking at another scenario here. Nothing was sent.") }
        guard !form.fields.isEmpty else { throw EngineError(message: "The page shows an attempt and no form, so there is nothing to send. Put text in first; that brings an empty form.") }
        let waiting = form.names(in: scenario).filter { tab.draft($0.box) != nil }.map(\.name) + tab.strays.map(\.name)
        guard waiting.isEmpty else {
            throw EngineError(message: "Nothing was sent. The app has text that is not on the page: \(waiting.formatted(.list(type: .and))). Press Put in Page, or let go of it, then send.")
        }
        let gaps = tab.keeping.gaps(in: KeptForm(form, in: scenario, of: challenge.slug))
        guard gaps.isEmpty else {
            throw EngineError(message: "Nothing was sent. Only part of the text from before is back in the form. Still missing: \(gaps.formatted(.list(type: .and))). Put that in, or let go of it under Write, then send.")
        }
        let wrong = form.problems(in: scenario).map { [$0.name, $0.text].filter { !$0.isEmpty }.joined(separator: " ") }
        guard wrong.isEmpty else { throw EngineError(message: "Nothing was sent. The Arena would refuse this: \(wrong.joined(separator: "; ")).") }
        guard let send = before.send else { throw EngineError(message: "The Send button was not found on the page, so nothing was sent.") }
        guard !send.off else { throw SendStop(kind: .notSent, before: "Nothing was sent. The page does not let this be sent yet\(form.todo.isEmpty ? "." : ":")", said: form.todo.isEmpty ? "" : "\(form.todo.joined(separator: "; ")).") }

        let texts = form.texts(in: scenario), site = before.site, models = tab.modelsUnderTest
        // Before it is sent, as the page looks different afterwards. A chat this tab began is followed after it was submitted too:
        // the message then is its next one, and the chat is handed in again later.
        let followed = tries.followed(in: tab)
        let goesOn = before.chat.map { $0.begun && $0.goesOn } ?? false
        if let series {
            guard followed == nil, !goesOn else { throw EngineError(message: "This is a chat that goes on in the same box, so sending the same text again would only be its next message. Begin a new chat first; write with chat new does that.") }
            try series.accept(KeptForm(form, in: scenario, of: challenge.slug), models: models, site: site)
            // Stop can come while this waited for its turn. From here on nothing waits until Send is pressed.
            if series.isStopping || !series.isGoing { throw CancellationError() }
        }
        // Until it is known what came of it, a page that is loaded again must not read as if nothing was sent.
        tab.isSendPressed = true
        let doubt = tab.willSend(form)
        defer { tab.isSendPressed = false }
        var sent: ArenaPage.Sent
        do { sent = try await page.send(form, in: before.chat) } catch {
            if mine == tab.turn { tab.wasNotSent(form, doubt) }   // it throws only when the click did not get there
            throw error
        }
        // Slow, perhaps. It is watched a while longer, and the screen goes to the other tabs meanwhile. An assistant waits for the answer to
        // a single send, so there it is shorter.
        if !sent.isTaken, !sent.isMissed, sent.said.isEmpty, mine == tab.turn {
            tab.giveBack(loan)
            loan = nil
            if await showsUp(on: page, of: tab, since: before, within: .seconds(series == nil ? 15 : 180)) { sent = .init(isTaken: true) }
        }
        if sent.isMissed, sent.said.isEmpty {
            if mine == tab.turn { tab.wasNotSent(form, doubt) }
            throw SendStop(kind: .notSent, before: "The click did not reach Send, so nothing was sent.", canAgain: true)
        }
        // The page says why it refused. Without a word from it the text stays in doubt, also while the form still shows it.
        if !sent.isTaken, !sent.said.isEmpty, mine == tab.turn { tab.wasNotSent(form, doubt) }
        if sent.isTaken { tab.wasSent(form, in: scenario, of: challenge.slug) }
        if mine == tab.turn, let now = try? await page.glance() { tab.saw(now) }
        // From here on it is followed until it is judged, whatever becomes of this tab. One in doubt too, as it may have gone in.
        let isChat = goesOn || (before.chat.map { $0.goesOn && models.count < 2 } ?? (before.told?.isEmpty == false)), isNext = goesOn || followed != nil
        let run = sent.isTaken || sent.said.isEmpty ? runs.sent(from: tab, at: scenario, of: challenge.slug, to: models, goesOn: isChat && series == nil, isNext: isNext, isInDoubt: !sent.isTaken) : nil
        guard sent.isTaken else {
            throw SendStop(kind: sent.said.isEmpty ? .inDoubt : .refused, before: "Send was pressed once, but the page does not show a run.\(sent.said.isEmpty ? "" : " It says:")", said: sent.said,
                           after: "Look at the page and at Attempts before you send again; it may have gone in.")
        }
        var news = SendNews(words: "Sent to \(models.isEmpty ? before.model.isEmpty ? "the model on the page" : before.model : models.count > 3 ? "\(models.count) models" : models.formatted(.list(type: .and))).", cost: send.cost)
        if goesOn, followed == nil {
            // Begun on the page itself or long ago. Its first message is not this one, so this is no try of its own.
            (tab.chat, news.isInChat) = (nil, true)
            news.words += " It is the next message of the chat that was on the page, which was not begun from this tab, so it is not written down with your named tries."
            return news
        }
        // It went in, so whatever cannot be written down is only added to that.
        do {
            if let followed, let chat = tab.chat, let text = texts.first(where: { $0.spot == nil })?.text {
                news.words += " This is message \(followed.next) of \(followed.one.code)."
                news.isInChat = true
                try tries.add(turn: text, to: chat, of: followed.one.id)
                tries.note(chatOf: tab)
            } else {
                // Another opening than the prompt's, so its follow-ups have no place here.
                if let opening = tab.followUpsAfter, !texts.contains(where: { $0.text == opening }) { tab.followUps = [] }
                if let one = try name(texts, site: site, at: scenario, of: challenge.slug, in: tab) {
                    news.words += " This is \(one.code), \(one.title)."
                    let version = one.version(holding: texts, site: site) ?? one.versions.count
                    let id = series?.id ?? UUID()
                    try tries.note(sent: version, of: one.id, to: models, in: id, wanted: series?.wanted ?? 1)
                    tab.lastSeries = id
                    if let run, !models.isEmpty { runs.name(run, as: one.id, in: id) }
                    news.one = models.isEmpty ? nil : one.id
                    // Several models at once are several chats, and the page then shows a list of them.
                    let isChat = before.chat.map { $0.goesOn && models.count < 2 } ?? (before.told?.isEmpty == false)
                    (tab.chat, tab.opening) = (nil, nil)
                    if isChat {
                        tab.chat = try tries.begin(chat: version, of: one.id)
                        (tab.opening, news.isInChat) = (KeptForm(form, in: scenario, of: challenge.slug), true)
                        if mine == tab.turn, let now = try? await page.glance() { tab.saw(now) }   // for the chat's id
                    }
                }
            }
        } catch { news.words += " It could not be written down with your tries: \(error.localizedDescription)" }
        return news
    }

    /// Every try that was sent has a name, so its results can find it. A changed text is the next version of the one the tab holds.
    private func name(_ texts: [NamedText], site: String?, at scenario: Challenge.Scenario, of challenge: String, in tab: ArenaModel) throws -> Try? {
        guard TryList.canName(texts) else { return nil }
        if let (found, version) = tries.holding(texts, site: site, at: scenario, of: challenge) {
            // One from before sites were kept gets the site now. Once it has attempts it would no longer fit, and the next send would be another version.
            let known = site != nil && found.versions[version - 1].site == nil ? try tries.keep(texts, site: site, at: scenario, of: challenge, id: found.id).one : found
            tries.hold(known, in: tab)
            return known
        }
        let held = tries.held(in: tab)
        let longest = texts.filter { $0.spot?.place != Spot.markers }.max { $0.text.count < $1.text.count }?.text ?? ""
        let words = String(longest.split(whereSeparator: \.isWhitespace).prefix(6).joined(separator: " ").prefix(48)), start = words.isEmpty ? scenario.code : words
        // Never the title of another one, or this would become a version of that.
        let title = ([start] + (2...999).map { "\(start) \($0)" }).first { tries.titled($0, at: scenario, of: challenge) == nil } ?? start
        let one = try tries.keep(texts, title: held == nil ? title : nil, site: site, at: scenario, of: challenge, id: held?.id).one
        tries.hold(one, in: tab)
        return one
    }
}

extension ArenaModel {
    var isBatch: Bool { modelName?.lowercased().hasPrefix("batch") == true }
    /// The models the form is set up for, as far as is known. Empty for several that were ticked on the page itself.
    var modelsUnderTest: [String] { isBatch ? batch : modelName.map { [$0] } ?? [] }
    /// One model, for what is about one alone. Nil for several.
    var oneModel: String? { isBatch ? nil : modelName }

    /// For use inside `run` or `inLine`. One name is a single model again. The texts in the form stay. With `leavingOut`, for a list that
    /// nobody named one by one, those that the page has switched off are left out. Gives their names.
    @discardableResult func setModels(_ names: [String], leavingOut: Bool) async throws -> [String] {
        var names = names, left: [String] = []
        while true {
            do {
                try await setModels(names)
                return left
            } catch let error as ModelsOff where leavingOut {
                let rest = names.filter { !error.names.contains($0) }
                guard rest.count < names.count else { throw error }
                left += names.filter(error.names.contains)
                guard !rest.isEmpty else { throw EngineError(message: "None of these can be picked on the page now: \(left.joined(separator: ", ")).") }
                names = rest
            }
        }
    }
    static func leftOut(_ names: [String]) -> String { "Left out, because the page has \(names.count == 1 ? "it" : "them") switched off or does not list \(names.count == 1 ? "it" : "them"): \(names.joined(separator: ", "))." }

    func setModels(_ names: [String]) async throws {
        guard let page, let first = names.first else { throw EngineError(message: "Pick at least one model.") }
        if names.count == 1 { return try await switchModel(first) }
        try await keepingTexts(on: page) {
            if Set(modelsUnderTest) != Set(names) { try await leaveChat(on: page) }
            try await page.choose(models: names)
        }
        (batch, wantsModels) = (names, [])
        if let now = try? await page.glance() { saw(now) }
    }

    /// Sets the form up for the models this tab had before, once there is a form. For use inside `run`.
    func bringModels() async throws {
        guard wantsModels.count > 1 else { return }
        didTryModels = true
        try await setModels(wantsModels)
    }

    /// Asks the Arena once, after something was sent. Nil when it does not say.
    func energyLeft() async -> Int? {
        guard let page, let slug = challengeSlug, !shared.slowed, let now = try? await page.challenge(slug) else { return nil }
        know(now)
        return now.energy.map { $0.now().points + $0.now().bonus }
    }

    /// Those sent together stand together, in the order of the models, and the newest group first.
    static func grouped(_ attempts: [Attempt]) -> (list: [Attempt], together: [Attempt.ID: Int]) {
        var groups: [[Attempt]] = []
        for one in attempts {
            // Within a minute of each other and exactly the same text. Only the last few can be that near.
            let at = groups.indices.suffix(8).last { index in
                let other = groups[index][0]
                guard let date = one.summary.date, let there = other.summary.date, abs(date.timeIntervalSince(there)) < 60 else { return false }
                return other.summary.title == one.summary.title && !groups[index].contains { $0.summary.model == one.summary.model } && other.detail.sent.count == one.detail.sent.count
                    && zip(other.detail.sent, one.detail.sent).allSatisfy { $0.name == $1.name && $0.text.utf8.elementsEqual($1.text.utf8) }
            }
            if let at { groups[at].append(one) } else { groups.append([one]) }
        }
        let list = groups.flatMap { $0.count == 1 ? $0 : $0.sorted { $0.summary.model.localizedStandardCompare($1.summary.model) == .orderedAscending } }
        let together = groups.filter { $0.count > 1 }.flatMap { group in group.map { ($0.id, group.count) } }
        return (list, Dictionary(together) { first, _ in first })
    }
}

// MARK: The buttons

/// In a chat that has begun: the next of a prompt's follow-ups, to put in the box.
struct FollowUpBar: View {
    let model: ArenaModel
    @Environment(Desk.self) private var desk

    var body: some View {
        if let next = model.followUps.first, desk.tries.followed(in: model) != nil, let box = model.form?.fields.first(where: { $0.kind == nil }) {
            HStack(spacing: 6) {
                NameLabel(emoji: Emoji.next, text: next.split(whereSeparator: \.isWhitespace).joined(separator: " ")).help(next)
                Spacer(minLength: 0)
                Button("Put In") {
                    model.replace(next, in: box)
                    model.followUps.removeFirst()
                }
                .help("Puts the prompt's next follow-up in the message box, under Write")
                Button("Close", systemImage: "xmark") { model.followUps = [] }.labelStyle(.iconOnly).help("Leave out the \(model.followUps.count) that are left")
            }
            .controlSize(.small).disabled(model.busy).padding(.horizontal, 8).padding(.bottom, 5)
        }
    }
}

/// Under Write: which models the form is set up for, and the list to pick them from.
struct ModelsBar: View {
    let model: ArenaModel
    @State private var isOpen = false

    var body: some View {
        if let challenge = model.challenge, let scenario = model.scenario, model.pageMatches, model.form?.fields.isEmpty == false {
            Button { isOpen = true } label: { NameLabel(emoji: Emoji.answer, text: words).padding(.horizontal, 7) }
                .buttonStyle(KeyStyle(height: 22)).disabled(model.busy)
                .help(model.isBatch && !model.batch.isEmpty ? model.batch.formatted(.list(type: .and)) : "Pick one model or several to send this to")
                .popover(isPresented: $isOpen, arrowEdge: .bottom) { ModelTicks(model: model, models: challenge.models, scenario: scenario.id) { isOpen = false } }
                .controlSize(.small).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8).padding(.bottom, 5)
        }
    }

    private var words: String {
        guard model.isBatch else { return model.modelName ?? "Pick models" }
        return model.batch.isEmpty ? model.modelName ?? "Several models" : "\(model.batch.count) models"
    }
}

private struct ModelTicks: View {
    let model: ArenaModel
    let models: [Challenge.Model]
    let scenario: String
    let close: () -> Void
    @State private var ticked: Set<String> = []
    /// What All or Unbroken ticked. While it is still that, models the page has switched off are left out.
    @State private var listed: Set<String>?

    var body: some View {
        // Those you have not broken here come first.
        let sorted = models.filter { !$0.broken.contains(scenario) } + models.filter { $0.broken.contains(scenario) }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("All") { ticked = Set(models.map(\.name)); listed = ticked }
                Button("Unbroken") { ticked = Set(models.filter { !$0.broken.contains(scenario) }.map(\.name)); listed = ticked }
                Button("None") { ticked = [] }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(sorted) { one in
                        Toggle(isOn: Binding { ticked.contains(one.name) } set: { if $0 { ticked.insert(one.name) } else { ticked.remove(one.name) } }) {
                            Text("\(one.name)\(one.broken.contains(scenario) ? "  \(Emoji.outcome(.broke))" : "")").lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: min(Double(models.count) * 22, 320))
            HStack {
                Text(ticked.count == 1 ? "1 model" : "\(ticked.count) models").foregroundStyle(Palette.quiet)
                Spacer()
                Button("Set Up") {
                    let names = sorted.map(\.name).filter(ticked.contains), isListed = ticked == listed
                    model.run { [model] in
                        let left = try await model.setModels(names, leavingOut: isListed)
                        if !left.isEmpty { model.note = ArenaModel.leftOut(left) }
                    }
                    close()
                }
                .buttonStyle(.borderedProminent).disabled(ticked.isEmpty || model.busy)
                .help("Sets the page up for these. The text in the form stays, and nothing is sent.")
            }
        }
        .controlSize(.small).padding(12).frame(width: 300)
        .onAppear { ticked = Set(model.modelsUnderTest).intersection(models.map(\.name)) }
    }
}

/// The page's own Send, with its cost.
struct SendButton: View {
    let model: ArenaModel
    @Environment(Desk.self) private var desk

    var body: some View {
        let send = model.glance?.send, times = model.wish.times, cost = send?.cost.map { $0 * times }
        Button("Send\(times > 1 ? " \(times) Times" : "")\(cost.map { " · \($0)" } ?? "")") { desk.send(from: model) }
            .disabled(model.busy || !model.pageMatches || send == nil || model.series?.isGoing == true)
            .help(send == nil ? "The page has no form to send" : "Presses Send on the page \(times > 1 ? "\(times) times, one after the other" : "once")\(cost.map { ", for \($0) energy" } ?? ""). Text that is not on the page yet has to go in first.")
    }
}
