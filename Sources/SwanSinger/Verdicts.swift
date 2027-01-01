// Author: Claude Opus 5.6 High, corrected after a review by Claude Opus 5.6 Low, on behalf of Mark Barney
//         Asked by challenge by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         A chat that was judged before is read again after each hand-in, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Two windows, yours and the agents', and readings that RunKeeper asks for, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: Waits for the verdicts on what was sent. Reads the newest attempts now and then, one question at a time for all
//          series together, more slowly the longer nothing changes. When the Arena asks to slow down it leaves it alone for
//          minutes. A series is followed closely for a while here; after that RunKeeper goes on asking, more rarely, for as long as
//          anything has no verdict. The attempts it reads join the named tries as any others do.
//          A form is judged once, and then nothing of it is pending. A chat that goes on is judged as often as the work needs and
//          keeps one attempt, so after its first judging nothing is pending either, and yet a new judging is on its way. For
//          that it is read again after every hand-in (`again`), until a reading from after it has the chat's attempt with a verdict.
// SRP/DRY check: Pass - the reading itself is ArenaModel.readNewest, joining and counting are Tries and TrySeries.
import Foundation
import SwanCore

/// How patient the app is with a series, in seconds. The tests have less.
struct SeriesPace {
    /// Between two looks at the page.
    var look = 1.0
    /// How many looks in a row have to say that no run is going, and how many when none was ever seen.
    var calm = 3, calmUnseen = 10
    var longestRun = 1500.0
    /// How long the next send waits for a verdict, when it is to stop at the first break.
    var verdict = 300.0
    /// Between two questions to the Arena: the first, and the longest when nothing changes.
    var first = 8.0, most = 60.0
    /// After it asked to slow down. Twice as long each time, up to a quarter of an hour.
    var quiet = 120.0
    /// After the last send. Then RunKeeper asks, more rarely and without an end.
    var patience = 1500.0
    /// Between two looks at a run that was sent so many seconds ago. Most answer within four minutes. It never ends.
    func gap(after age: Double) -> Double { look * (age < 300 ? 1 : age < 1800 ? 5 : age < 7200 ? 30 : 120) }
    /// How long one call of an assistant may wait for news. Longer, and it may take the tool for broken.
    var call = 45.0
}

@MainActor @Observable
final class Verdicts {
    private struct Wait {
        let one: Try.ID; let challenge: String; var until: Date
        /// When a chat that goes on was handed to the judge, until its new points were read. Its attempt may have a verdict from the
        /// judging before, so counting what is pending would not wait for this one.
        var again: Date?
    }

    @ObservationIgnored weak var desk: Desk?
    @ObservationIgnored var pace = SeriesPace()
    /// By series.
    private var waits: [Try.Series.ID: Wait] = [:]
    /// Why the last question got no answer, until one does.
    private(set) var trouble: String?
    /// The Arena asked for quiet until then.
    private(set) var quietUntil = Date.distantPast
    var isQuiet: Bool { quietUntil > .now }

    @ObservationIgnored private var asked = Date.distantPast
    /// The same by challenge, so that each has its turn.
    @ObservationIgnored private var askedAt: [String: Date] = [:]
    @ObservationIgnored private var gap = 0.0
    @ObservationIgnored private var timesQuiet = 0
    @ObservationIgnored private var wasRunning: Set<Try.ID> = []
    @ObservationIgnored private var work: Task<Void, Never>?

    /// Challenges whose attempts are to be read once, and from when on. RunKeeper asks for these, as long as a run there has no verdict.
    @ObservationIgnored private var wants: [String: Date] = [:]
    /// Reads the attempts of a challenge once more, in turn with everything else that is asked here.
    func want(_ challenge: String, since: Date) {
        wants[challenge] = min(wants[challenge] ?? since, since)
        if gap == 0 { gap = pace.first }
        if work == nil { work = Task { [weak self] in await self?.go() } }
    }

    func isWaiting(for series: Try.Series.ID) -> Bool { waits[series] != nil }
    /// True while the points of a chat that was handed in, perhaps not for the first time, are still to be read.
    func isReadingAgain(_ series: Try.Series.ID) -> Bool { waits[series]?.again != nil }

    /// Reads until every send of this series has its verdict, or for as long as `seconds` from now. Called again it only waits longer.
    /// `again` is for a chat that goes on and was handed in just now: it is read also when nothing of it is pending, because it may
    /// have been judged before.
    func follow(_ series: Try.Series.ID, of one: Try.ID, at challenge: String, for seconds: Double? = nil, again: Bool = false) {
        let until = Date.now + (seconds ?? pace.patience)
        // Sent just now, so there is nothing to read for a moment. Not when others wait already, or tabs that send all the time would put it off for ever.
        if seconds == nil, waits.isEmpty { asked = .now }
        waits[series] = Wait(one: one, challenge: challenge, until: max(until, waits[series]?.until ?? until), again: again ? .now : waits[series]?.again)
        gap = pace.first
        if work == nil { work = Task { [weak self] in await self?.go() } }
    }

    private func go() async {
        while !waits.isEmpty || !wants.isEmpty {
            await look()
            try? await Task.sleep(for: .seconds(min(0.5, pace.look)))
        }
        work = nil
    }

    private func look() async {
        guard let desk else { (waits, wants) = ([:], [:]); return }
        let running = await running(desk)
        // A run that has just ended is judged soon, so then it is asked sooner.
        if !wasRunning.subtracting(running).isEmpty { gap = pace.first }
        wasRunning = running
        // One whose last page has gone is asked for again when there is one.
        wants = wants.filter { reader($0.key, desk) != nil }
        var due = wants
        for (id, wait) in waits {
            guard let one = desk.tries.find(wait.one), let found = one.series(id) else { waits[id] = nil; continue }   // the try was deleted
            let tally = one.tally(of: id), isGoing = desk.allTabs.contains { $0.series?.id == id && $0.series?.isGoing == true }
            // A chat that was handed in again. Its attempt is as old as its first message, however long the chat went on, so the
            // reading goes back that far. Once the time is up it is let go of like any other.
            if wait.again != nil, wait.until >= .now {
                let since = found.series.sends.min() ?? .now
                due[wait.challenge] = min(due[wait.challenge] ?? since, since)
                continue
            }
            guard let since = tally.waitsSince else { if !isGoing { waits[id] = nil }; continue }
            if wait.until < .now, !isGoing { waits[id] = nil; continue }
            // Only the run that is going now is without a verdict, and that one has none yet.
            if running.contains(wait.one), tally.pending <= found.series.models.count { continue }
            due[wait.challenge] = min(due[wait.challenge] ?? since, since)
        }
        // Also when something else in the app was told so.
        if desk.tabs.shared.slowed { quietUntil = max(quietUntil, desk.tabs.shared.slowedAt + pace.quiet) }
        guard !isQuiet, asked.timeIntervalSinceNow <= -gap, let first = due.min(by: { $0.value < $1.value }) else { return }
        // The one that was asked about longest ago, or one whose verdict never comes would keep all others waiting.
        let open = due.compactMap { challenge, since in reader(challenge, desk).map { (challenge: challenge, since: since, tab: $0, asked: askedAt[challenge] ?? .distantPast) } }
        guard let next = open.min(by: { ($0.asked, $0.since) < ($1.asked, $1.since) }) else {
            trouble = "No tab has \(first.key) open, so the results cannot be read."
            return
        }
        askedAt[next.challenge] = .now
        await ask(next.tab, since: next.since - 300, desk)
    }

    /// The tries whose run is going on a page right now.
    private func running(_ desk: Desk) async -> Set<Try.ID> {
        let wanted = Set(waits.values.map(\.one)), tabs = desk.allTabs.filter { $0.page != nil && $0.tryID.map(wanted.contains) == true }
        for tab in tabs { await tab.lookNow() }
        return Set(tabs.filter { $0.glance?.running == true }.compactMap(\.tryID))
    }

    func reader(_ challenge: String, _ desk: Desk) -> ArenaModel? { (desk.agents.list + desk.tabs.list).first { $0.page != nil && $0.slug == challenge && $0.challenge != nil } }

    /// Leaves the page and its form alone, so it does not wait for what is being done there.
    private func ask(_ tab: ArenaModel, since: Date, _ desk: Desk) async {
        func decided() -> Int { waits.reduce(0) { sum, wait in sum + (desk.tries.find(wait.value.one)?.tally(of: wait.key).decided ?? 0) } }
        let before = decided(), began = Date.now
        (asked, desk.assistants.asked[tab.challengeSlug ?? ""]) = (.now, .now)
        // A page that is loaded anew meanwhile never answers.
        var outcome: Result<Void, any Error>?
        Task { do { outcome = .success(try await tab.readNewest(since: since)) } catch { outcome = .failure(error) } }
        for _ in 0..<1200 where outcome == nil { try? await Task.sleep(for: .milliseconds(50)) }
        asked = .now
        switch outcome {
        case .success:
            trouble = nil
            if let slug = tab.challengeSlug { wants[slug] = nil }
            (timesQuiet, desk.tabs.shared.slowed) = (0, false)   // it answers again
            readAgain(since: began, at: tab.challengeSlug, desk)
        case .failure(let error):
            trouble = error.localizedDescription
            // The page helper's own words for it, as in ArenaModel.run.
            if error.localizedDescription.contains("asked to slow down") {
                desk.tabs.shared.slowed = true
                quietUntil = .now + min(pace.quiet * pow(2, Double(timesQuiet)), 900)
                timesQuiet += 1
            }
        case nil: trouble = "The Arena did not answer."
        }
        gap = decided() > before ? pace.first : min(gap * 1.5, pace.most)
    }

    /// A reading that began at `began` has come back. A chat that was handed in before that has its new points now, and is not
    /// read for them any more. Only while the Arena shows its attempt without a verdict is it read once more, because then the
    /// judge is still at it. An attempt that was not among those read is not asked for again and again.
    private func readAgain(since began: Date, at challenge: String?, _ desk: Desk) {
        for (id, wait) in waits where wait.challenge == challenge {
            guard let again = wait.again, again <= began else { continue }
            let chat = desk.tries.find(wait.one)?.series(id)?.series.chat
            let attempt = chat.flatMap { chat in desk.allTabs.lazy.flatMap(\.attempts).first { $0.summary.chat == chat } }
            if attempt?.summary.outcome != .pending { waits[id]?.again = nil }
        }
    }
}
