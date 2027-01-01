// Author: Claude Opus 5.6 Low; text from before goes back by High; a page loaded again while someone waits for it by Low, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         No limit on tabs, pages that rest, and who opened a tab, by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         An assistant's tab that closes by itself once it is done, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Whether the list of what is running shows, and Close finished, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         A chat that goes on never closes by itself, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Two strips of tabs, yours and the agents', each with its own clicks, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 1-January-2027
// PURPOSE: The tabs in one window, one for each try. There are two of these: yours, on the Arena screen, and the agents', in the
//          window AgentsWindow. They share the sign-in and what was read (ArenaShared) and nothing else, so a real click for an agent
//          never takes your screen and never waits for one of yours. A tab can be moved from one to the other (moveAcross). An
//          agent's tab has a label such as A3 that it keeps for good; yours go by their place. For each strip: their order, which one is in front, making, copying, moving and
//          closing them, and keeping them between launches. Also whose page is on the screen, because the page's menus take
//          only real clicks: a tab behind that needs those shows its page for that moment, while you stay in your own tab.
//          A page is opened when its tab is first shown or used, never all of them at the start. Only the tabs that hold text from
//          before are opened after a start, one after the other and without taking the screen. There can be as many tabs as you
//          like: a page that nobody has used for half an hour and that holds nothing is let go of, and opens again when it is needed.
//          A tab in the agents' window closes by itself once its run was handed to the judge and nobody needs it any more
//          (closeWhenDone). Your own tabs are never closed by that, and the setting assistantTabsClose switches it off.
//          Nor is a tab whose page shows a chat that goes on, submitted or not: such a chat is judged as often as the work needs,
//          and its next message and its next judging happen in that same tab.
//          Also whether the Arena screen shows the list of everything that is running (RunningList) in place of a page, and
//          what its Close finished buttons do, which is the same rule as closing by itself without the wait.
// SRP/DRY check: Pass - one tab is ArenaModel and ArenaTab, what tabs share is ArenaShared, the row of tabs is ArenaTabRow.
import AppKit
import SwanCore

@MainActor @Observable
final class ArenaTabs {
    /// Closing a tab that still holds something of yours.
    struct Question: Identifiable { let id: UUID; let title, reason: String }

    let shared: ArenaShared
    /// Never empty for your own strip.
    private(set) var list: [ArenaModel]
    private(set) var frontTab: UUID
    /// The tab in front of this strip. Nil only while the agents have none.
    var current: ArenaModel? { list.first { $0.tab == frontTab } ?? list.first }
    /// For your own strip, which always has one. For an empty one of the agents it is yours, so ask `current` there.
    var front: ArenaModel { current ?? shared.tabs?.front ?? list[0] }
    var question: Question?
    /// The tab whose name is being changed.
    var renaming: UUID?
    /// True while copies are being made, one after the other.
    private(set) var isCopying = false

    /// The tab whose page is being clicked, and so has to be on the screen, whichever is in front.
    private(set) var clicking: ArenaModel?
    /// The tab whose page is on the screen.
    var shown: ArenaModel { clicking ?? front }
    @ObservationIgnored private var loan = 0
    @ObservationIgnored private var afterLoan: () -> Void = {}
    /// Makes sure that a page can be seen at all. What it returns puts things back as they were.
    @ObservationIgnored var showPage: () -> (() -> Void) = { {} }
    /// Told when another tab comes to the front.
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private var hasStarted = false
    /// Opening the tabs with text from before, after a start.
    @ObservationIgnored private var opening: Task<Void, Never>?

    /// True for the strip of the agents' window, which may be empty. Yours never is.
    let isAgents: Bool
    /// The agents' window, once it was opened. Nil for yours.
    @ObservationIgnored var window: () -> NSWindow? = { nil }

    private struct Kept: Codable, Equatable { var front: UUID?; var tabs: [KeptTab] }
    private static let ownKey = "arenaTabs", agentsKey = "agentTabs"
    private var key: String { isAgents ? Self.agentsKey : Self.ownKey }
    @ObservationIgnored private var saved: Kept?

    /// The setting that lets an assistant's tab close by itself when it is done. On until you switch it off.
    static let closesKey = "assistantTabsClose"
    var closesWhenDone: Bool { shared.settings.object(forKey: Self.closesKey) as? Bool ?? true }
    /// The assistants' tabs whose run was handed to the judge, each with what says whether somebody still needs the tab.
    @ObservationIgnored private var handedIn: [UUID: () -> Bool] = [:]
    /// What the last few tabs that closed by themselves were called, and when, so that assistants can be told why numbers moved.
    @ObservationIgnored private(set) var closedByThemselves: [(title: String, date: Date)] = []

    /// With more tabs than this, the Arena screen opens on the list of what is running and not on a page. It is no limit: there
    /// can be as many tabs as you like.
    static let crowd = 8
    /// True while the Arena screen shows the list of what is running in place of a page. It is so when the app opens with more than
    /// one tab, and again each time you come to the Arena screen with a crowd of them. Bringing a tab to the front ends it.
    var showsList: Bool

    /// `forms` is the folder where the text in the pages' forms is kept. Without one it is only in memory.
    init(settings: UserDefaults = .standard, forms: URL? = nil) {
        Self.separate(settings)
        let shared = ArenaShared(settings: settings, forms: forms.map(FormStore.init))
        (self.shared, isAgents) = (shared, false)
        var tabs: [KeptTab]
        (saved, tabs) = Self.stored(Self.ownKey, besides: Self.agentsKey, shared)
        // As it was before there were tabs: one, at the challenge you had open last.
        if saved == nil { tabs.insert(KeptTab(slug: ArenaPage.slug(of: settings.url(forKey: "arenaChallenge")), isFirst: true), at: 0) }
        if tabs.isEmpty { tabs = [KeptTab()] }
        list = tabs.map { ArenaModel(shared: shared, kept: $0) }
        let front = saved?.front
        frontTab = tabs.first { $0.id == front }?.id ?? tabs[0].id
        // One tab alone needs no list.
        showsList = tabs.count > 1
        shared.tabs = self
        for model in list { model.home = self }
    }

    /// The agents' strip beside yours.
    init(beside yours: ArenaTabs) {
        let shared = yours.shared, tabs: [KeptTab]
        (self.shared, isAgents, showsList) = (shared, true, false)
        (saved, tabs) = Self.stored(Self.agentsKey, besides: Self.ownKey, shared)
        list = tabs.map { ArenaModel(shared: shared, kept: $0) }
        frontTab = saved?.front ?? tabs.first?.id ?? UUID()
        shared.agents = self
        for model in list {
            model.home = self
            if model.label == nil { model.label = Self.nextLabel(shared.settings) }
        }
    }

    /// Once, after the update that brought the agents' window: the kept tabs that assistants had opened go to its strip. Theirs is
    /// written first. Should the app stop between the two, a tab is in both, and `stored` then leaves it out of yours.
    private static func separate(_ settings: UserDefaults) {
        guard settings.data(forKey: agentsKey) == nil, var kept = settings.data(forKey: ownKey).flatMap({ try? JSONDecoder().decode(Kept.self, from: $0) }) else { return }
        let theirs = kept.tabs.filter { $0.openedBy != nil }.map { tab in
            var tab = tab
            tab.label = nextLabel(settings)
            return tab
        }
        settings.set(try? JSONEncoder().encode(Kept(front: nil, tabs: theirs)), forKey: agentsKey)
        guard !theirs.isEmpty else { return }
        kept.tabs.removeAll { $0.openedBy != nil }
        settings.set(try? JSONEncoder().encode(kept), forKey: ownKey)
    }

    /// A label is never given twice, also not after its tab is gone, so an old one can never mean another tab.
    private static func nextLabel(_ settings: UserDefaults) -> String {
        let number = settings.integer(forKey: "agentTabNumber") + 1
        settings.set(number, forKey: "agentTabNumber")
        return "A\(number)"
    }

    /// The tabs kept for one strip, without those the other one has.
    private static func stored(_ key: String, besides other: String, _ shared: ArenaShared) -> (Kept?, [KeptTab]) {
        let settings = shared.settings, data = settings.data(forKey: key)
        let saved = data.flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }
        let elsewhere = Set(settings.data(forKey: other).flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }?.tabs.map(\.id) ?? [])
        var tabs = saved?.tabs ?? []
        // With neither list readable, all that can be found is yours.
        if let data, saved == nil, key == ownKey || settings.data(forKey: other).flatMap({ try? JSONDecoder().decode(Kept.self, from: $0) }) != nil {
            // A list that cannot be read is set aside, and the tabs that had unsent text are found by that.
            settings.set(data, forKey: key + "Unreadable")
            tabs = settings.dictionaryRepresentation().compactMap { name, texts in
                guard name.hasPrefix("arenaDrafts."), let id = UUID(uuidString: String(name.dropFirst(12))), let key = (texts as? [String: String])?.first(where: { !$0.value.isEmpty })?.key else { return nil }
                // A text's key begins with its challenge and its scenario, so the tab can open there.
                let parts = key.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
                return KeptTab(id: id, slug: parts[0].isEmpty ? nil : parts[0], scenario: parts.count > 1 ? parts[1] : nil)
            }
            tabs += (shared.forms?.tabs() ?? []).filter { id in !tabs.contains { $0.id == id } }.map { KeptTab(id: $0) }
        }
        // In both only if the app stopped in the middle of a move. Then it is the agents'.
        return (saved, key == ownKey || saved == nil ? tabs.filter { !elsewhere.contains($0.id) } : tabs)
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        if !isAgents { front.start() }   // an agent's page opens when it is used
        keep()
        opening = Task { await openKept() }
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(60))
                guard let self else { return }
                await closeDone()
                await restIdle()
            }
        }
    }

    /// Tabs left behind stay in the row, but their pages do not stay in memory. Only a page that would lose nothing by it.
    func restIdle(after idle: TimeInterval = 1800) async {
        for model in list where model.canRest && -model.lastUsed.timeIntervalSinceNow >= idle {
            let used = model.lastUsed
            // Looking at the page takes a moment, in which someone may have begun to use the tab.
            guard await model.unsent() == nil, model.lastUsed == used, model.canRest else { continue }
            model.rest()
        }
    }

    /// After a start: the other tabs that hold text from before get it back too, without a visit. One page at a time, and none of them
    /// takes the screen, so whatever needs real clicks on a page waits until you come to that tab, or for an agent's tab
    /// until an assistant uses it, so a start alone never opens the agents' window. Yours come first, all of them, and then theirs.
    private func openKept() async {
        let yours = shared.tabs ?? self, lead = yours.front
        if isAgents { await yours.opening?.value }
        guard (try? await yours.ready(lead)) != nil else { return }
        for model in list where model.page == nil && model.arrival?.kept != nil {
            // Without a sign-in, or when the Arena wants quiet, more pages are no help.
            guard !shared.slowed, lead.challenge?.signedIn != false else { return }
            guard !model.isClosed, model.page == nil else { continue }
            model.arrival?.isQuiet = true
            model.start()
            for _ in 0..<300 {
                guard !model.isClosed, model.pageProblem == nil, let arrival = model.arrival, arrival.isQuiet, !arrival.needsForm, !arrival.needsScreen else { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// The last words typed on every page, before the app closes. A page that hangs is not waited for longer than a second and a half.
    func lastLook() async {
        let open = list.filter { $0.page != nil }
        var left = open.count
        for tab in open { Task { await tab.lastLook(); left -= 1 } }
        for _ in 0..<60 where left > 0 { try? await Task.sleep(for: .milliseconds(25)) }
    }

    /// Called whenever something changes that is kept.
    func keep() {
        let now = Kept(front: current?.tab, tabs: list.map(\.kept))
        guard now != saved else { return }
        saved = now
        shared.settings.set(try? JSONEncoder().encode(now), forKey: key)
    }

    // MARK: Making and moving

    /// `keepsList` is for a tab that only comes to the front because the one before it was closed: nobody asked to see it, so
    /// the list of what is running stays up.
    func show(_ model: ArenaModel, keepsList: Bool = false) {
        guard list.contains(where: { $0 === model }) else { return }
        if !keepsList { showsList = false }
        let isNew = frontTab != model.tab
        current?.lastUsed = .now   // it was in use until now
        frontTab = model.tab
        if hasStarted { model.start() }
        model.goOn()
        // You signed in on another tab since this page was opened.
        if model.isSignedOut, model.challenge?.signedIn == true { model.loadAgain() }
        keep()
        if isNew { changed() }
    }

    /// The one that many places to the right, going round at the end.
    func step(_ by: Int) {
        guard let at = list.firstIndex(where: { $0 === front }) else { return }
        show(list[(at + by + list.count) % list.count])
    }

    func move(_ model: ArenaModel, by: Int) {
        guard let at = list.firstIndex(where: { $0 === model }), list.indices.contains(at + by) else { return }
        list.swapAt(at, at + by)
        keep()
    }

    /// From your window to the agents', or back. The page, its text and whatever is going on in it stay as they are. Not while its page
    /// is being clicked, and your last tab stays. It comes to the front where it goes.
    func moveAcross(_ model: ArenaModel) {
        guard canMoveAcross(model), let other = isAgents ? shared.tabs : shared.agents, let at = list.firstIndex(where: { $0 === model }) else { return }
        if other.isAgents, model.label == nil { model.label = Self.nextLabel(shared.settings) }
        other.list.append(model)
        model.home = other
        other.keep()   // there before it is gone here, so that it is never in neither
        if other.isAgents { other.handedIn[model.tab] = handedIn[model.tab] }
        handedIn[model.tab] = nil
        list.remove(at: at)
        if frontTab == model.tab { goToNext(from: at) } else { keep() }
        other.show(model)
        if other.isAgents { _ = other.showPage() }
    }
    func canMoveAcross(_ model: ArenaModel) -> Bool { clicking !== model && (isAgents || list.count > 1) }

    /// The tab in front is gone, so another one is.
    private func goToNext(from at: Int) {
        guard !list.isEmpty else { return keep() }
        let beside = list[min(at, list.count - 1)]
        // Nobody may be looking at the agents' window, and then no page is opened only to stand in it.
        guard isAgents, window()?.isVisible != true else { return show(beside, keepsList: true) }
        frontTab = (list.first { $0.page != nil } ?? beside).tab
        keep()
    }

    /// Another tab at the end, at the same challenge as the one in front, or as `like`. `by` is the assistant that opens it; nil when it is you.
    @discardableResult
    func add(named name: String = "", at scenario: String? = nil, inFront: Bool = true, by: String? = nil, like: ArenaModel? = nil) -> ArenaModel {
        let now = like ?? front
        return add(KeptTab(name: name.isEmpty ? nil : name, slug: now.challengeSlug, scenario: scenario ?? (now.scenarioID.isEmpty ? nil : now.scenarioID), model: now.modelName, openedBy: by),
                   pane: now.pane, at: list.count, inFront: inFront)
    }

    /// A challenge that was picked elsewhere, at one of its scenarios. A tab that is there already comes to the front, and otherwise it
    /// gets one of its own, so no text of yours is left behind on a page.
    func open(_ slug: String, at scenario: String? = nil) {
        // The one in front goes before others at the same place.
        if let there = ([front] + list).first(where: { $0.challengeSlug == slug && (scenario == nil || $0.scenarioID == scenario) }) {
            show(there)
            there.comeBack()
            return
        }
        add(in: slug, at: scenario)
    }
    /// Another tab at the end, at a challenge that need not be open anywhere.
    @discardableResult
    func add(named name: String = "", in slug: String, at scenario: String? = nil, inFront: Bool = true, by: String? = nil) -> ArenaModel {
        add(KeptTab(name: name.isEmpty ? nil : name, slug: slug, scenario: scenario, openedBy: by), pane: .brief, at: list.count, inFront: inFront)
    }

    private func add(_ kept: KeptTab, pane: ArenaModel.Tab, at place: Int, inFront: Bool) -> ArenaModel {
        let model = ArenaModel(shared: shared, kept: kept)
        model.pane = pane
        model.home = self
        if isAgents { model.label = Self.nextLabel(shared.settings) }
        list.insert(model, at: min(place, list.count))
        if isAgents, list.count == 1 { frontTab = model.tab }
        if inFront { show(model) } else { keep() }
        if isAgents { _ = showPage() }   // the agents' window opens with their first tab
        return model
    }

    // MARK: Copies

    /// The same try in more tabs, right after this one: scenario, model and the text of every box. They are filled one after
    /// the other. Gives the new tabs; what went wrong in one is its own `problem`. The source can be in the other window: then the copies
    /// go to the end here.
    @discardableResult
    func copy(_ source: ArenaModel, times: Int = 1, by: String? = nil) async throws -> [ArenaModel] {
        try await ready(source)
        // You may have typed on the page itself since it was read.
        if source.page != nil { try await source.inLine { source.form = try await source.page?.form() } }
        await source.lookNow()
        guard !source.isClosed else { throw Self.gone }
        let start = list.firstIndex { $0 === source } ?? list.count - 1
        let scenario = source.pageMatches ? source.scenarioID : source.form?.scenario ?? source.scenarioID
        var text = source.textNow
        if let waiting = source.arrival, waiting.needsForm, waiting.scenario == scenario, text?.boxes.isEmpty != false { text = waiting.kept.flatMap(source.keeping.find) }   // a copy of a copy
        // The box of a chat that is going on has its next message or nothing. The try is what it began with.
        if let look = source.glance, source.owns(look), let whole = source.opening { text = whole }
        if let run = source.series, run.isGoing, let whole = run.text { text = whole }   // between two sends the page may show an attempt
        let arrival = Arrival(model: source.modelName ?? "", models: source.batch, scenario: scenario, texts: text?.texts ?? [], isCopy: true)
        let copies = (1...max(times, 1)).map { number -> ArenaModel in
            let name = source.tabName.isEmpty ? nil : unused(source.tabName)
            let copy = add(KeptTab(name: name, slug: source.challengeSlug, scenario: scenario.isEmpty ? nil : scenario, model: source.modelName,
                                   models: source.batch.isEmpty ? nil : source.batch, site: source.lastSite.isEmpty ? nil : source.lastSite, openedBy: by), pane: source.pane, at: start + number, inFront: false)
            copy.arrival = source.challengeSlug == nil ? nil : arrival
            // Kept from now on, so it is not lost if the app closes before this copy is filled.
            if copy.arrival != nil, let text, !text.filled.isEmpty { copy.arrival?.kept = copy.keeping.expect(text).id }
            return copy
        }
        while isCopying { try await Task.sleep(for: .milliseconds(50)) }
        isCopying = true
        defer { isCopying = false }
        for copy in copies {
            // What went wrong is said in that tab. The others still get theirs.
            try? await ready(copy)
        }
        return copies
    }

    /// The name with a number behind it that no other tab has.
    private func unused(_ name: String) -> String {
        let stem = name.replacing(/\s\d+$/, with: "")
        return (2...).lazy.map { "\(stem) \($0)" }.first { name in !shared.all.contains { $0.tabName == name } } ?? name
    }

    private static let gone = EngineError(message: "That tab was closed.")

    /// Opens a tab's page if it is not open yet, and waits until it is where it should be.
    func ready(_ model: ArenaModel) async throws {
        if hasStarted { model.start() }
        guard model.page != nil else {
            if model.arrival == nil || !hasStarted { return }   // nothing to open it for
            throw EngineError(message: model.problem ?? "The page of this tab did not open.")
        }
        var quiet = 0
        for _ in 0..<900 {
            guard !model.isClosed else { throw Self.gone }
            model.goOn()   // each time, as its page can be loaded again while this waits
            guard let arrival = model.arrival, !arrival.needsForm else { return }
            if let problem = model.pageProblem { throw EngineError(message: "The Arena did not load: \(problem)") }
            if !model.busy, let problem = model.problem { throw EngineError(message: problem) }
            // Nothing more will come, for example because the Arena shows its sign-in first.
            quiet = !model.busy && model.slug == nil && model.page?.view.isLoading == false ? quiet + 1 : 0
            if quiet > 30 { throw EngineError(message: "The page of tab \(model.title) does not show its challenge. \(AssistantDesk.otherPage(model) ?? "Ask the user to look at that tab in Swan Singer; it may want a sign-in.")") }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw EngineError(message: "The page of tab \(model.title) did not finish loading. Look at it, then try again.")
    }

    // MARK: Closing

    /// Asks first when something of yours would be lost.
    func close(_ model: ArenaModel) {
        guard isAgents || list.count > 1 else { return }
        Task {
            if let reason = await model.unsent() {
                if isAgents { _ = showPage() }   // the question stands in that window
                question = Question(id: model.tab, title: model.title, reason: reason)
            } else { drop(model.tab) }
        }
    }

    /// Closes it whatever it holds. Your last one stays.
    func drop(_ tab: UUID) {
        guard isAgents || list.count > 1, let at = list.firstIndex(where: { $0.tab == tab }) else { return }
        let model = list[at]
        list.remove(at: at)
        model.end()
        if frontTab == tab { goToNext(from: at) } else { keep() }
    }

    /// Called as you come to the Arena screen: with a crowd of tabs you see all of them first, not the one that happened to be in front.
    func arrive() { if list.count > Self.crowd { showsList = true } }

    // MARK: An assistant's tab that is done

    /// Called when a tab's run was handed to the judge. A tab that an assistant opened and that is in the agents' window is closed by itself from then on, as soon as
    /// nothing would be lost by it; one of yours is left alone. `needed` is asked each time and says whether somebody still needs
    /// the tab: the assistants' desk answers it, because it knows which verdicts are still to come and whether results has told the
    /// end. Nothing closes here at once: the minute's round in `start` does it, so a tab is never gone in the middle of a call.
    /// A chat that goes on is written down here like any other hand-in, and `isDone` keeps its tab open for as long as the page
    /// shows that chat. Should the tab go to a new chat or another scenario later, it is done by the same rule as any other.
    func closeWhenDone(_ model: ArenaModel, needed: @escaping () -> Bool = { false }) {
        guard isAgents, model.openedBy != nil, !model.isClosed else { return }
        handedIn[model.tab] = needed
    }

    /// Closes the assistants' tabs that are done. `idle` is how long nobody must have used the tab: an assistant that has just read
    /// its results may still want its steps or its form by the same number.
    func closeDone(idle: TimeInterval = 180) async {
        handedIn = handedIn.filter { id, _ in list.contains { $0.tab == id } }
        guard closesWhenDone else { return }
        for model in list {
            guard let needed = handedIn[model.tab] else { continue }
            await closeIfDone(model, idle: idle, needed: needed, byItself: true)
        }
    }

    /// The one rule for letting go of a finished tab, for the minute's round and for the Close finished buttons alike. True when it closed.
    @discardableResult
    private func closeIfDone(_ model: ArenaModel, idle: TimeInterval, needed: () -> Bool, byItself: Bool) async -> Bool {
        guard isDone(model, idle, byItself: byItself), !needed() else { return false }
        let used = model.lastUsed
        // Looking at the page takes a moment, in which someone may have begun to use the tab. Text that was not sent, a run that
        // is going and a run that was not handed in all keep it open.
        guard await model.unsent() == nil, model.lastUsed == used, isDone(model, idle, byItself: byItself), !needed() else { return false }
        handedIn[model.tab] = nil
        // Only these are told to assistants as closed by themselves. What you closed with a button is not.
        if byItself { closedByThemselves = Array((closedByThemselves + [(title: model.title, date: Date.now)]).suffix(5)) }
        drop(model.tab)
        return true
    }

    /// Whether a tab's run is with the judge or has its verdict. Known from the hand-in while the app has been open, and otherwise
    /// from the tab's own mark, because what was handed in before the last start is not remembered here.
    func isSubmitted(_ model: ArenaModel) -> Bool {
        handedIn[model.tab] != nil || [TabState.finished, .broke, .held].contains(model.state)
    }

    /// The Close finished buttons of the list of what is running. Closes those of `models` whose run was submitted and that hold
    /// nothing unsent, by the same rule as closing by itself, with four differences because you pressed for it: there is no wait,
    /// the setting that switches closing by itself off does not count, a verdict that is still to come does not keep a tab,
    /// since verdicts are read for the try and not for the tab, and a chat that goes on is closed too once it was handed in as it
    /// is now, which never happens by itself. `working` says whether an assistant is at work in a tab right now;
    /// such a tab stays. The tab in front and the last tab at a challenge stay too. Gives how many were closed.
    @discardableResult
    func closeFinished(_ models: [ArenaModel], working: (ArenaModel) -> Bool) async -> Int {
        var closed = 0
        for model in models where !model.isClosed && isSubmitted(model) {
            if await closeIfDone(model, idle: 0, needed: { working(model) }, byItself: false) { closed += 1 }
        }
        return closed
    }

    /// What can be told without looking at the page. `byItself` is the minute's round; without it you pressed Close finished.
    private func isDone(_ model: ArenaModel, _ idle: TimeInterval, byItself: Bool) -> Bool {
        // In the agents' window the one in front counts as looked at only while you are in that window.
        let isLookedAt = model.isInFront && (!isAgents || window()?.isKeyWindow == true)
        guard isAgents || list.count > 1, !model.isClosed, !isLookedAt, clicking !== model, !model.busy, !model.isSending, !model.isSubmitting, model.series?.isGoing != true,
              -model.lastUsed.timeIntervalSinceNow >= idle else { return false }
        // A chat that goes on is never over by itself. It is scouted turn by turn and handed to the judge as often as the work needs:
        // after the judge's points the next message and the next judging happen in this same tab, so a submit does not end it and
        // the tab does not close by itself, submitted or not. With Close finished you say that it is over, and then it only has to
        // be handed in as it is now.
        if model.chatGoesOn, byItself || model.glance?.chat?.submitted != true { return false }
        // Results, attempts and steps by id find their challenge by a tab that is at it. The last one there stays, or they would find nothing.
        return shared.all.contains { $0 !== model && $0.challengeSlug == model.challengeSlug }
    }

    // MARK: The screen

    /// Puts a tab's page on the screen for real clicks, one tab at a time in each window. For an agent's tab that is the agents' window,
    /// and neither your screen nor your keyboard has any part in it. Nil when it has the screen already, and so must
    /// not give it back.
    func lend(to model: ArenaModel) async -> Int? {
        if clicking === model { return nil }
        let turn = model.turn
        while clicking != nil { try? await Task.sleep(for: .milliseconds(50)) }
        guard turn == model.turn, !model.isClosed else { return nil }   // its page was replaced while it waited
        // Moved to the other window while it waited.
        if let home = model.home, home !== self { return await home.lend(to: model) }
        if isAgents {
            (_, clicking, afterLoan) = (showPage(), model, {})
            loan += 1
            return loan
        }
        // The keyboard leaves a page that is taken off the screen, so it is given back afterwards.
        let yours = front.page?.view, window = yours?.window
        let hadKeyboard = if let yours, let view = window?.firstResponder as? NSView { view.isDescendant(of: yours) } else { false }
        let putBack = showPage()
        clicking = model
        loan += 1
        afterLoan = { [weak self] in
            putBack()
            guard hadKeyboard, let yours, model.page?.view !== yours else { return }
            Task {
                for _ in 0..<20 where yours.window == nil { try? await Task.sleep(for: .milliseconds(25)) }
                // Not if you began to write somewhere else.
                if self?.front.page?.view === yours, let window = yours.window, window.firstResponder === window { window.makeFirstResponder(yours) }
            }
        }
        return loan
    }
    func takeBack(_ loan: Int) {
        guard loan == self.loan, clicking != nil else { return }
        clicking = nil
        afterLoan()
        afterLoan = {}
    }
    /// Its page was replaced or closed, so the work that borrowed the screen never ends.
    func takeBack(from model: ArenaModel) { if clicking === model { takeBack(loan) } }

    /// Looks at the pages that are open, for the marks, for as long as the row of tabs is showing.
    func watch() async {
        while !Task.isCancelled {
            for tab in list { Task { await tab.look() } }
            try? await Task.sleep(for: .seconds(3))
        }
        // You are going to another screen. What was typed since the last look counts too.
        for tab in list { Task { await tab.look() } }
    }
}
