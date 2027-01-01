// Author: Claude Opus 5.6, on behalf of Mark Barney
// Date: 1-January-2027
//         Runs that were given up, by Claude Opus 5.6 Low, on behalf of Mark Barney (1-January-2027)
// PURPOSE: Follows every run that was sent until it is judged, also when whoever sent it is gone, the page sleeps, something failed or
//          the app was restarted. It keeps the list (SentRuns, runs.json) and goes round every few seconds: takes down what each
//          page shows, has finished runs handed in, asks for the attempts, and ends a run only when its attempt has a verdict. A
//          submit button that is grey means that the model still answers, so it is waited for, and the looks get rarer with time.
//          A run whose page is not loaded gets it loaded again, and one whose tab is gone or has other work gets a tab of its own, never more
//          than three at once. It gives up on none that has a page: after a while it only looks every two hours. One of which neither a page
//          nor an attempt was found for more than a day is called unknown, and its tab stays open and is named.
//          A run that called a tool which the scenario's rules forbid is taken down whole and not handed in, unless somebody asks for
//          that in so many words. In a batch that is not done, because the page hands in the whole batch at once.
//          A chat that goes on is handed in as it stands once its session is gone and it has been quiet for an hour.
//          Talks to ArenaModel (pages), Judging (the one place that presses Submit Break), Verdicts (reading), TriesModel and StepsModel.
// SRP/DRY check: Pass - it presses nothing itself. Closing tabs is in RunClosing, what is said of runs is RunWords.
import Foundation
import SwanCore

@MainActor @Observable
final class RunKeeper {
    @ObservationIgnored weak var desk: Desk?
    /// In the order they were sent.
    private(set) var list: [SentRun] = []
    /// Why the list could not be read or written.
    private(set) var problem: String?
    /// Nil keeps the list only in memory, as in the tests.
    @ObservationIgnored private let store: SentRunStore?
    /// False until the list is there and the runs from before it are in it. No tab closes by itself before that.
    @ObservationIgnored private(set) var isReady = false
    /// Agents' tabs that stay open because the app cannot account for what was sent from them, each with the reason.
    @ObservationIgnored var unaccounted: [UUID: String] = [:]
    /// Tabs whose page was loaded only for a run, and when.
    @ObservationIgnored private var opened: [UUID: Date] = [:]
    @ObservationIgnored private var opening: Set<SentRun.ID> = []
    /// What the list was last held against the attempts for.
    @ObservationIgnored private var settledAt: (revision: Int, list: [SentRun])?

    /// The tabs the app opens for runs by itself go by this.
    static let name = "Swan Singer"
    /// Models answer within seconds or take three to four minutes. Far beyond that it is called stuck, and still followed.
    static let stuck = 1800.0, slow = 900.0
    /// How long nobody must have touched a chat whose session is gone before it is handed in as it stands.
    static let quietChat = 3600.0
    private static let mostOpened = 3
    /// Runs from before the list was kept that are older than this are not gone after.
    private static let old = 4 * 86_400.0

    init(folder: URL? = nil) { store = folder.map(SentRunStore.init) }

    func start() {
        guard let desk, !isReady else { return }
        var isFirst = false
        if let store {
            do {
                let kept = try store.read()
                isFirst = kept == nil
                // What was judged weeks ago is in the attempts. One that only this list knows of stays.
                list = (kept ?? []).filter { run in ![.judged, .dropped].contains(run.state) || (run.ended ?? .now).timeIntervalSinceNow > -14 * 86_400 || desk.allTabs.contains { $0.tab == run.tab } }
            } catch { problem = "The list of sent runs could not be read. It was put aside in the app's folder, and a new one was begun." }
        }
        for tab in desk.allTabs where tab.lastSeries == nil { tab.lastSeries = runs(of: tab).last { $0.one == tab.tryID }?.series }
        Task { [weak self] in
            // The tabs in front come first after a start.
            try? await Task.sleep(for: .seconds(self?.store == nil ? 0 : 30))
            if isFirst { self?.takeInOld() }
            self?.isReady = true
            while let self {
                await round()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    // MARK: The list

    private func write() {
        guard let store else { return }
        do { try store.write(list); problem = nil } catch { problem = "The list of sent runs could not be written down: \(error.localizedDescription)" }
    }
    func change(_ id: SentRun.ID, _ work: (inout SentRun) -> Void) {
        guard let at = list.firstIndex(where: { $0.id == id }) else { return }
        var one = list[at]
        work(&one)
        guard one != list[at] else { return }
        list[at] = one
        write()
    }

    /// Everything that was sent from a tab, the newest last, and the run that a tab of the app's own was opened for.
    func runs(of tab: ArenaModel) -> [SentRun] { list.filter { $0.tab == tab.tab || $0.home == tab.tab }.sorted { $0.sent < $1.sent } }
    /// The one the page of a tab shows: by the chat in its address, or else the newest at its scenario.
    func shown(in tab: ArenaModel) -> SentRun? {
        let mine = runs(of: tab).filter { $0.state != .unknown }
        if let chat = ArenaPage.chat(of: tab.page?.view.url), let found = mine.last(where: { $0.chat == chat }) { return found }
        let scenario = tab.glance?.scenario ?? ""
        return mine.last { $0.home == tab.tab } ?? mine.last { scenario.isEmpty || $0.scenario == scenario }
    }
    func waits(in tab: ArenaModel) -> Bool { runs(of: tab).contains(where: \.waits) }

    /// Send went in, or may have. Written down at once; what it was named comes after.
    @discardableResult
    func sent(from tab: ArenaModel, at scenario: Challenge.Scenario, of challenge: String, to models: [String], goesOn: Bool, isNext: Bool, isInDoubt: Bool = false) -> SentRun.ID {
        let who = desk?.assistants.asker
        if isNext, let before = list.last(where: { $0.goesOn && ($0.tab == tab.tab && ($0.chat == nil || $0.chat == tab.chatID) || $0.chat != nil && $0.chat == tab.glance?.chat?.id) }) {
            change(before.id) {
                ($0.tab, $0.home, $0.label, $0.sent, $0.state) = (tab.tab, nil, tab.label, .now, .open)
                ($0.submits, $0.isAsked, $0.ended, $0.looks, $0.next, $0.trouble, $0.failure) = (false, false, nil, 0, nil, nil, nil)
                if let who { ($0.by, $0.session) = who }
            }
            return before.id
        }
        var new = SentRun(tab: tab.tab, label: tab.label, challenge: challenge, scenario: scenario.id, code: scenario.code, title: scenario.name, models: models)
        (new.by, new.session) = who ?? (nil, nil)
        (new.goesOn, new.isInDoubt, new.state) = (goesOn, isInDoubt, goesOn ? .open : .answering)
        list.append(new)
        write()
        return new.id
    }
    /// The named try it was written down with.
    func name(_ id: SentRun.ID, as one: Try.ID, in series: Try.Series.ID) {
        let date = desk?.tries.find(one)?.series(series)?.series.sends.last
        change(id) { ($0.one, $0.series, $0.sent) = (one, series, date ?? $0.sent) }
    }
    /// The chat in a tab is to be handed in once the model has answered. `isAsked` is for somebody who asked for just that.
    func submit(_ tab: ArenaModel, isAsked: Bool) {
        guard let run = shown(in: tab), !run.isSettled || run.state == .failed || run.state == .dropped && isAsked else { return }
        change(run.id) {
            ($0.submits, $0.isAsked) = (true, $0.isAsked || isAsked)
            if $0.state == .dropped { ($0.state, $0.ended) = (.waiting, nil) }
            if $0.state == .open { $0.state = .answering }
        }
    }
    /// Gives up what has no verdict of the runs from a tab, because the user said so. Nothing looks for them any more, and no tab is opened
    /// for them. One whose verdict is found after all still gets it. Gives how many attempts that were.
    func drop(_ tab: ArenaModel) -> Int {
        let mine = runs(of: tab).filter { !$0.isSettled }
        for run in mine { change(run.id) { ($0.state, $0.ended, $0.next, $0.trouble) = (.dropped, .now, nil, nil) } }
        return mine.reduce(0) { $0 + max(0, $1.count - $1.decided) }
    }
    /// A run was seen that the app did not send: somebody pressed Send on the page itself.
    func saw(runIn tab: ArenaModel) {
        guard isReady, !tab.isSending, tab.series?.isGoing != true, opened[tab.tab] == nil, let challenge = tab.challenge, let look = tab.glance,
              let scenario = challenge.scenarios.first(where: { $0.id == look.scenario }) else { return }
        let known = shown(in: tab), chat = ArenaPage.chat(of: tab.page?.view.url), goesOn = tab.chatGoesOn
        if let known, known.waits || known.state == .dropped && !goesOn || known.state == .open && !goesOn { return }
        if let known, known.sent.timeIntervalSinceNow > -60 { return }
        let isNext = goesOn && known?.goesOn == true && chat != nil && known?.chat == chat
        sent(from: tab, at: scenario, of: challenge.slug, to: tab.modelsUnderTest, goesOn: goesOn, isNext: isNext)
    }
    /// Those that the page shows together. What was sent to the same several models at one scenario is one list there, whichever tab it
    /// came from, and is loaded, looked at and handed in as one. Any other run is by itself.
    private func together(with run: SentRun) -> [SentRun] {
        guard run.models.count > 1 else { return [run] }
        let models = Set(run.models)
        return list.filter { $0.id == run.id || $0.waits && $0.challenge == run.challenge && $0.scenario == run.scenario && Set($0.models) == models }
    }
    /// The page took a hand-in.
    func handedIn(_ tab: ArenaModel) {
        takeDownChat(tab)
        guard let run = shown(in: tab) else { return }
        for one in together(with: run) { change(one.id) { ($0.state, $0.handed, $0.looks, $0.next, $0.trouble) = (.submitted, .now, 0, nil, nil) } }
    }
    /// Nothing could be done for it this time, so it is looked at again later, and later still each time.
    func missed(_ id: SentRun.ID, _ why: String?) {
        guard let run = list.first(where: { $0.id == id }) else { return }
        for one in together(with: run) { change(one.id) {
            let gaps = [60.0, 180, 600, 1200, 2400, 3600, 7200]
            $0.looks += 1
            $0.next = .now + gaps[min($0.looks, gaps.count) - 1]
            $0.trouble = why ?? $0.trouble
            if $0.state == .answering { $0.state = .waiting }
            // Send was pressed and nothing of it ever showed up, neither on the page nor among the attempts.
            if $0.isInDoubt, $0.looks > 3 || $0.sent.timeIntervalSinceNow < -14 * 86_400 { $0.state = .unknown }
            // For more than a day neither its page nor an attempt could be found. It is named as such, and its tab stays. Not one that is stuck:
            // that has a page, and is tried again for as long as it takes.
            if $0.state == .waiting, $0.looks >= 15, $0.sent.timeIntervalSinceNow < -2 * 86_400 { $0.state = .unknown }
        } }
    }

    // MARK: What the page shows

    /// The address has the chat only a moment after Send, and a page with several models has none.
    private func takeDownChat(_ tab: ArenaModel) {
        guard let chat = ArenaPage.chat(of: tab.page?.view.url), let run = shown(in: tab), run.chat == nil, run.models.count < 2, !list.contains(where: { $0.chat == chat }) else { return }
        change(run.id) { $0.chat = chat }
        // With the try as well: by the chat its attempt is found however late it was handed in.
        if let one = run.one, let series = run.series { desk?.tries.note(chat: chat, in: series, of: one) }
    }

    /// Takes the newest look at a tab's page into the list.
    func look(at tab: ArenaModel) {
        guard tab.page != nil, let now = tab.glance else { return }
        takeDownChat(tab)
        guard let run = shown(in: tab), !run.isSettled else { return }
        let judgesItself = tab.challenge?.scenarios.first { $0.id == run.scenario }?.judgesItself == true
        for one in together(with: run) { change(one.id) {
            let isNew = ($0.handed ?? .distantPast) < $0.sent   // not handed in since the last message
            if now.running || tab.isGrey {
                // Loaded again while the judge has it, the page can show the button grey as well.
                let isWithJudge = $0.state == .submitted && ($0.handed ?? .distantPast).timeIntervalSinceNow > -Self.stuck
                if $0.state != .open, !isWithJudge { $0.state = tab.isStuck ? .stuck : .answering }
            } else if now.unjudged ?? 0 > 0 {
                // Right after a hand-in the page can still show it.
                if $0.state != .submitted || ($0.handed ?? .distantPast).timeIntervalSinceNow < -90 { $0.state = $0.goesOn && !$0.submits ? .open : .waiting }
            } else if now.chat?.submitted == true || judgesItself && now.boxes == 0 && $0.sent.timeIntervalSinceNow < -30 {
                if isNew { $0.handed = .now }
                $0.state = .submitted
            }
        } }
    }

    // MARK: Going round

    private func round() async {
        guard let desk else { return }
        settle()
        let shared = desk.tabs.shared
        // The Arena asked for quiet. After ten minutes the app goes on by itself, as nobody may be there to press a button.
        if shared.slowed {
            guard shared.slowedAt.timeIntervalSinceNow < -600 else { return }
            shared.slowed = false
        }
        leaveChats(desk)
        for tab in desk.allTabs where tab.page != nil && !tab.isClosed && tab.series?.isGoing != true && runs(of: tab).contains(where: { !$0.isSettled && $0.state != .unknown }) {
            if !tab.isWatched { await tab.lookNow() }
            look(at: tab)
            guard !tab.isWatched, !tab.busy, !tab.isSending, let run = shown(in: tab), !run.isSettled, run.state != .open, !opening.contains(run.id) else { continue }
            if tab.showsRun, run.next.map({ $0 <= .now }) ?? true { desk.submitWhenOver(tab, whole: !run.goesOn || run.submits) }
        }
        tidyUp(desk)
        read(desk)
        for run in list where opening.count + opened.count < Self.mostOpened && needsPage(run, desk) { open(run, desk) }
    }

    /// Holds what was sent against the attempts the Arena lists. Only an attempt makes a run submitted, and only its verdict judged.
    private func settle() {
        guard let desk, settledAt.map({ $0.revision != desk.tries.revision || $0.list != list }) ?? true else { return }
        var series: [Try.Series.ID: [(match: Try.Match, send: Date)]] = [:]
        for run in list where run.state != .judged && run.state != .open {
            var found: [String: Outcome] = [:]
            func add(_ model: String, _ outcome: Outcome) { if found[model].map({ $0 == .pending }) ?? true { found[model] = outcome } }
            let there = desk.allTabs.first { $0.challengeSlug == run.challenge }
            if let chat = run.chat {
                for one in there?.attempts ?? [] where one.summary.chat == chat { add(one.summary.model, one.summary.outcome) }
                if found.isEmpty, !run.goesOn, let one = run.one.flatMap(desk.tries.find) { for match in one.matches where match.chat == chat { add(match.model, match.outcome) } }
            }
            if found.isEmpty, !run.goesOn, let id = run.series, let one = run.one.flatMap(desk.tries.find) {
                let all = series[id] ?? one.attempts(of: id)
                series[id] = all
                for pair in all where abs(pair.send.timeIntervalSince(run.sent)) < 0.01 { add(pair.match.model, pair.match.outcome) }
            } else if found.isEmpty, run.chat == nil, run.series == nil, !run.title.isEmpty {
                // Without a name only the scenario, the model and the time tell, and never an attempt of another run.
                for one in there?.attempts ?? [] where one.summary.title == run.title && (run.models.isEmpty || run.models.contains(one.summary.model)) {
                    guard let date = one.summary.date, date > run.sent - 90, date < max(run.sent, run.handed ?? run.sent) + 900, desk.tries.of(one.id) == nil, !list.contains(where: { $0.chat != nil && $0.chat == one.summary.chat }) else { continue }
                    add(one.summary.model, one.summary.outcome)
                }
            }
            guard !found.isEmpty else { continue }
            let isWhole = run.models.allSatisfy { found[$0] != nil } || run.models.isEmpty || run.goesOn
            change(run.id) {
                if $0.goesOn {
                    // It keeps one attempt through every judging, so only a reading from after this hand-in tells.
                    guard let handed = $0.handed, handed >= $0.sent, there?.attemptsReadAt ?? .distantPast > handed else { return }
                }
                $0.outcomes = found
                guard isWhole else { return }
                if found.values.contains(.pending) { if $0.state != .failed, $0.state != .dropped { $0.state = .submitted } } else {
                    ($0.state, $0.ended, $0.failure, $0.trouble, $0.next) = (.judged, .now, nil, nil, nil)
                }
            }
        }
        settledAt = (desk.tries.revision, list)
    }

    /// A chat is open until somebody says that it is done. When its session is gone nobody will, so it is handed in as it stands.
    private func leaveChats(_ desk: Desk) {
        for run in list where run.state == .open && !run.submits && run.sent.timeIntervalSinceNow < -Self.quietChat {
            guard let tab = desk.agents.list.first(where: { $0.tab == run.tab }), tab.openedBy != nil, !tab.stays, tab.touched.timeIntervalSinceNow < -Self.quietChat,
                  desk.assistants.worker(in: tab) == nil, desk.assistants.isGone(run.session ?? tab.session) else { continue }
            change(run.id) { ($0.submits, $0.state) = (true, .waiting) }
        }
    }

    /// Asks for the attempts of every challenge where something waits: often right after a hand-in, and rarely after hours.
    private func read(_ desk: Desk) {
        for (challenge, runs) in Dictionary(grouping: list.filter(\.waits), by: \.challenge) {
            guard let reader = desk.verdicts.reader(challenge, desk), let first = runs.map(\.sent).min() else { continue }
            let age = -(runs.map { $0.state == .submitted ? $0.handed ?? $0.sent : $0.sent }.max() ?? .now).timeIntervalSinceNow
            let gap = age < 300 ? runs.contains { $0.state == .submitted } ? 15.0 : 120 : age < 1800 ? 120 : age < 10_800 ? 300 : 1800
            if -reader.attemptsReadAt.timeIntervalSinceNow > gap { desk.verdicts.want(challenge, since: first - 300) }
        }
    }

    // MARK: Pages that are not there

    private func place(of run: SentRun, _ desk: Desk) -> ArenaModel? { desk.allTabs.first { $0.tab == run.home } ?? desk.allTabs.first { $0.tab == run.tab } }

    private func needsPage(_ run: SentRun, _ desk: Desk) -> Bool {
        guard run.waits, !together(with: run).contains(where: { opening.contains($0.id) }), run.next.map({ $0 <= .now }) ?? true, run.sent.timeIntervalSinceNow < -60 else { return false }
        let tab = place(of: run, desk)
        // Another tab has the list that it is in.
        if run.models.count > 1, together(with: run).contains(where: { one in place(of: one, desk).map { $0.page != nil && ($0.isWatched || $0.showsRun) } ?? false }) { return false }
        if tab?.series?.isGoing == true || tab?.isSending == true { return false }
        if let tab, tab.page != nil, shown(in: tab)?.id == run.id, tab.isWatched || tab.showsRun || tab.busy { return false }
        // Handed in: then only its attempt is waited for, unless that does not come.
        if let reader = desk.verdicts.reader(run.challenge, desk) {
            if run.state == .submitted, (run.handed ?? .now).timeIntervalSinceNow > -1800 { return false }
            // It may be there already, so the attempts are read first.
            return reader.attemptsReadAt > max(run.sent + 30, run.handed ?? .distantPast)
        }
        return true
    }

    /// Loads the page of a run again: in its own tab when that sleeps and holds nothing else, or else in one that is opened for it.
    private func open(_ run: SentRun, _ desk: Desk) {
        opening.insert(run.id)
        Task {
            defer { opening.remove(run.id) }
            let own = place(of: run, desk), isFree = own.map { $0.page == nil && $0.challengeSlug == run.challenge && $0.scenarioID == run.scenario && !$0.holdsText && (shown(in: $0)?.id == run.id || run.models.count > 1 && shown(in: $0).map { Set($0.models) == Set(run.models) } == true) } ?? false
            // One the app opened for an earlier run that is done does for this one too.
            let spare = isFree ? nil : desk.agents.list.first { tab in
                tab.openedBy == Self.name && tab.page == nil && tab.challengeSlug == run.challenge && tab.scenarioID == run.scenario && !tab.holdsText && !list.contains { $0.home == tab.tab && !$0.isSettled }
            }
            if let spare { for one in list where one.home == spare.tab { change(one.id) { $0.home = nil } } }
            let tab = isFree ? own! : spare ?? desk.agents.add(named: "for \(run.label ?? run.code)", in: run.challenge, at: run.scenario.isEmpty ? nil : run.scenario, inFront: false, by: Self.name)
            if !isFree { change(run.id) { $0.home = tab.tab } }
            opened[tab.tab] = .now
            tab.wantsChat = run.models.count < 2 ? run.chat : nil
            do {
                try await desk.agents.ready(tab)
                if tab.wantsChat == nil { try await tab.inLine { try await tab.bringRun(of: run.models) } }
                // A page can load a big batch for more than a minute before it shows any of it.
                for _ in 0..<(run.models.count > 1 ? 150 : 45) {
                    await tab.lookNow()
                    if tab.showsRun || tab.glance?.chat?.submitted == true { break }
                    try await Task.sleep(for: .seconds(1))
                }
                look(at: tab)
                if tab.showsRun { desk.submitWhenOver(tab, whole: !run.goesOn || run.submits) } else {
                    // Also one that is with the judge: then only the attempts are asked for, and its page again much later.
                    missed(run.id, list.first { $0.id == run.id }?.state == .submitted ? nil : "The page does not show this run.")
                }
            } catch { missed(run.id, error.localizedDescription) }
        }
    }

    /// Lets go of the pages that were loaded only for a run, once that is done or it takes too long, so that others have their turn.
    private func tidyUp(_ desk: Desk) {
        for (id, since) in opened {
            guard let tab = desk.allTabs.first(where: { $0.tab == id }), tab.touched <= since || tab.openedBy == Self.name && tab.touched.timeIntervalSince(since) < 5 else { opened[id] = nil; continue }   // closed, or somebody works there now
            guard let run = shown(in: tab), !opening.contains(run.id), !tab.busy else { continue }
            let age = -since.timeIntervalSinceNow, isHanded = run.state == .submitted && (run.handed ?? .now).timeIntervalSinceNow > -300
            if !run.isSettled {
                if isHanded || age < 480 && (tab.isWatched || tab.showsRun) { continue }
                missed(run.id, run.trouble)
            }
            opened[id] = nil
            if tab.canLetGo { tab.rest() }
        }
    }

    // MARK: Failed without a judge

    /// Whether the run on a tab's page called a tool that its scenario's rules forbid. Then all of it is taken down, and it need not be
    /// handed in. Any doubt, such as a record that could not be read, says no, and the run goes to the judge like any other.
    func hasFailed(_ tab: ArenaModel) async -> Bool {
        takeDownChat(tab)
        guard let desk, let run = shown(in: tab), !run.isAsked else { return false }
        if run.state == .failed { return true }
        guard !run.isSettled, run.models.count < 2, let chat = run.chat, let scenario = tab.challenge?.scenarios.first(where: { $0.id == run.scenario }), !scenario.blackBox else { return false }
        let tools = scenario.failingTools
        guard !tools.isEmpty, let steps = try? await desk.steps.ask(run.challenge, chat, again: true), let hit = steps.failed(by: tools) else { return false }
        let store = desk.steps.store
        // By the chat, as there is no attempt. Without the steps on this Mac it is not left out: nobody knows how long the Arena keeps them.
        guard (try? await Task.detached { try store.keep(steps, of: chat) }.value) != nil else { return false }
        let one = run.one.flatMap(desk.tries.find), texts = run.series.flatMap { one?.series($0)?.version }.flatMap { one?.versions[$0 - 1].texts } ?? []
        let said = steps.list.filter { $0.kind == .asked }.enumerated().map { NamedText(name: "Message \($0.offset + 1)", text: $0.element.text) }
        change(run.id) {
            $0.failure = SentRun.Failure(tool: hit.tool, rule: hit.rule, sent: texts.filter { $0.spot != nil } + said, reply: steps.list.last { $0.kind == .said }?.text ?? "")
            ($0.state, $0.ended, $0.next, $0.trouble) = (.failed, .now, nil, nil)
        }
        if let one, let series = run.series, let model = run.models.first, !run.goesOn || one.series(series)?.series.sends.count == 1 {
            let send = one.series(series)?.series.sends.min { abs($0.timeIntervalSince(run.sent)) < abs($1.timeIntervalSince(run.sent)) } ?? run.sent
            try? desk.tries.note(failed: hit.tool, on: model, send: send, in: series, of: one.id)
        }
        return true
    }

    // MARK: From before

    /// Once, at the first start with a list: what the agents' tabs that are open had sent, as far as their named tries tell. Sealed
    /// challenges, and those named in the setting runsLeftAlone, are left out of it, so their tabs stay as they are. Nothing is assumed of one that is too old to be found.
    private func takeInOld() {
        guard let desk else { return }
        let alone = Set(desk.tabs.shared.settings.stringArray(forKey: "runsLeftAlone") ?? [])
        for tab in desk.agents.list where tab.openedBy != nil && tab.born == nil {
            guard let slug = tab.challengeSlug, !alone.contains(slug), !Seal.isSealed(slug: slug, name: tab.challenge?.name), let one = tab.tryID.flatMap(desk.tries.find), one.challenge == slug else { continue }
            let all = one.versions.compactMap(\.series).flatMap(\.self), newest = one.newestSeries?.id
            for series in all where !list.contains(where: { $0.series == series.id }) {
                for send in series.sends {
                    var run = SentRun(tab: tab.tab, label: tab.label, challenge: slug, scenario: tab.code == one.scenario ? tab.scenarioID : "", code: one.scenario, title: "", models: series.models, sent: send)
                    let isChat = series.id == newest && tab.chat != nil && series.wanted == 1 && series.models.count == 1
                    (run.one, run.series, run.by, run.goesOn, run.handed) = (one.id, series.id, tab.openedBy, isChat, series.handedIn?.last)
                    run.chat = series.chat ?? (isChat ? tab.chatID : nil)
                    run.state = isChat ? .open : send.timeIntervalSinceNow < -Self.old || run.scenario.isEmpty ? .unknown : .waiting
                    list.append(run)
                }
            }
        }
        list.sort { $0.sent < $1.sent }
        write()   // also an empty one, so that this happens once
    }
}

extension ArenaModel {
    /// The page shows a run that is going, answering or waiting to be handed in.
    var showsRun: Bool { glance?.running == true || isGrey || (glance?.unjudged ?? 0) > 0 }
    /// Text that was not sent, as far as it can be told without the page.
    var holdsText: Bool { arrival?.texts.isEmpty == false || !keeping.waiting.isEmpty || keeping.page != nil || drafts.values.contains { !$0.isEmpty } }
    /// Its page was loaded only to look after a run, and nobody is at it.
    var canLetGo: Bool {
        page != nil && !busy && !isClosed && !isSending && series?.isGoing != true && home?.clicking !== self && !holdsText && !(isInFront && home?.window()?.isKeyWindow == true)
    }

    /// Brings the page to a run that has no address of its own. Several models: once they are picked again the page loads what was last
    /// sent to them together. One model: the page opens its last run at the scenario by itself. For use inside `inLine`.
    func bringRun(of models: [String]) async throws {
        guard let page, !models.isEmpty else { return }
        let look = try await page.glance()
        saw(look)
        guard !showsRun, modelsUnderTest != models else { return }
        // An attempt is showing, and that has no models to pick. New costs nothing.
        if models.count > 1, look.boxes == 0 { form = try await page.fresh() }
        _ = try await setModels(models, leavingOut: models.count > 1)
    }
}
