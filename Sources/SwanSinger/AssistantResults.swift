// Author: Claude Opus 5.6 High, corrected after a review by Claude Opus 5.6 Low, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         A sealed challenge's results without titles and steps, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         A chat that goes on and is judged more than once, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
//         Half of arena_response, as MrGoose calls it, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
//         Where each run is that has no verdict, and runs that failed without one, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: How what was sent ended, for arena_response: waits up to 45 seconds for the next verdict on what was sent, then gives the
//          table by model and one line for each attempt, and says whether there is more to wait for. Also begins and stops a
//          series, because that has to answer long before the series is over. Nothing here speaks of energy.
//          A chat that goes on is handed to the judge as often as the work needs and keeps one attempt. For such a chat it waits
//          for the points of the last hand-in though nothing is pending, says how often it was handed in and that the points are
//          from the newest judging that was read, and gives the last judging's points also after the chat got another message.
// SRP/DRY check: Pass - the tool itself is AssistantResponse, counting is TrySeries, reading the Arena is
//          Verdicts, sending is SeriesSending, and what the agent did is StepsModel's store.
import Foundation
import SwanCore

extension AssistantDesk {
    private var longest: Double { desk?.verdicts.pace.call ?? 45 }
    private static let mostLines = 100

    /// What was sent, counted, with the attempts it stands for and whether anything is still to come.
    struct Counted { let text: String; var attempts: [Try.Match] = []; var isPending = false; var arena: ArenaModel? }

    /// By the try the call names, or else for what was sent last from its tab.
    func results(_ call: ToolCall, _ desk: Desk) async throws -> Counted {
        let one: Try, series: Try.Series.ID?, name: String
        /// For the chat in the tab: that it has more in it than was handed in, and whether it is this tab's own and goes on.
        var notHandedIn: String?, isOwnChat = false
        var tab: ArenaModel?
        if let id = call.text("try") ?? call.number("try").map(String.init) { (one, series, name) = (try findTry(id, call, desk), nil, "try") } else {
            let arena = try await self.tab(call, desk)
            tab = arena
            name = "slot \(number(of: arena, desk))"
            if let run = arena.series, run.one == nil {   // nothing of it went in, or not yet
                if run.isGoing { return Counted(text: "\(run.words(forAssistants: true)) \(name) is \(run.doing). Call arena_response again.", isPending: true, arena: arena) }
                throw EngineError(message: run.words(forAssistants: true))
            }
            if arena.series == nil, arena.glance?.chat != nil {
                await arena.lookNow()
                isOwnChat = arena.glance.map { arena.owns($0) } ?? false
                // Nobody hands in a chat that can go on, so its verdict would be waited for in vain.
                if arena.isUnjudged, arena.glance?.chat?.goesOn == true, !arena.isSubmitting { notHandedIn = "There is no verdict to wait for in \(name) yet. \(chatWords(arena) ?? "")" }
            }
            guard let held = (arena.series?.one ?? arena.tryID).flatMap(desk.tries.find), let id = arena.series?.id ?? arena.lastSeries.flatMap({ held.series($0)?.series.id }) ?? held.newestSeries?.id else {
                if let notHandedIn { return Counted(text: notHandedIn, arena: arena) }
                throw EngineError(message: "Nothing that was sent from \(name) is known by a named try. attempt_list with refresh lists what the Arena has, and tries_history what has a name.")
            }
            // A chat that was never judged has nothing to give yet. One that was judged and went on since still has the points of
            // that judging, which the next message is written from, so they are given, with a word that the chat has more in it now.
            if let words = notHandedIn {
                let isThisChat = held.series(id).map { $0.series.chat != nil && $0.series.chat == arena.chatID } == true
                guard isOwnChat, isThisChat, held.tally(of: id).decided > 0 else { return Counted(text: words, arena: arena) }
                notHandedIn = "The chat in \(name) has got another message since this judging, and it is NOT SUBMITTED to the judge as it stands now. submit hands it in again."
            }
            (one, series) = (held, id)
        }
        guard let version = series.flatMap({ one.series($0)?.version }) ?? one.sentLast else { throw EngineError(message: "\(one.code) was not sent yet, as far as is known. send does that.") }
        /// As it is now, because verdicts arrive while this waits.
        func now() -> (one: Try, tally: TryTally)? { desk.tries.find(one.id).map { ($0, series.map($0.tally(of:)) ?? $0.tally(version: version)) } }
        func going() -> SeriesRun? { desk.allTabs.compactMap(\.series).first { run in run.isGoing && run.one == one.id && (series == nil || run.id == series) } }

        // Whoever is not being waited for any more, or never was, as after a single send.
        for wait in one.versions[version - 1].series ?? [] where (series == nil || wait.id == series) && one.tally(of: wait.id).pending > 0 && !desk.verdicts.isWaiting(for: wait.id) {
            desk.verdicts.follow(wait.id, of: one.id, at: one.challenge, for: 300)
        }
        let key = series ?? one.id, began = Date.now
        /// Another one with every verdict, and when a series is over. Less than before for a new version, which is news as well.
        func mark(_ tally: TryTally) -> Int { tally.decided * 2 + (going() == nil ? 1 : 0) }
        let known = told[key] ?? (going() == nil ? 1 : 0)
        /// A chat that goes on was handed in, and the points of that are still being read. Its attempt may have a verdict from the
        /// judging before, so nothing of it is pending and the count alone would not wait.
        func readsAgain() -> Bool { series.map { desk.verdicts.isReadingAgain($0) } ?? false }
        // What came in since the last call counts as news, so nothing is waited for that is there already.
        while let state = now(), began.timeIntervalSinceNow > -longest, readsAgain() || (state.tally.pending > 0 || going() != nil) && mark(state.tally) == known { try await Task.sleep(for: .milliseconds(250)) }
        guard let (one, tally) = now() else { throw EngineError(message: "The try was deleted meanwhile.") }
        told[key] = mark(tally)
        let isReading = readsAgain()

        let run = going() ?? desk.allTabs.compactMap(\.series).first { $0.id == series }
        // A try's title is the user's own words about it, so one of a sealed challenge goes by its code alone.
        var said = ["\(one.code),\(Self.isHushed ? "" : " \(one.title),") at \(one.scenario)\(one.versions.count > 1 ? ", version \(version)" : ""). " + (run?.words(forAssistants: true) ?? series.flatMap { one.series($0)?.series.words } ?? "Everything sent with exactly this text.")]
        if let run, run.isGoing { said[0] += " It is \(run.doing)." }
        said.append("\(one.code): \(tally.words)\n\n\(tally.table)")
        if let words = Self.handIns(one, series, version) { said.append(words) }
        let lines = await lines(tally.attempts, desk)
        if !lines.isEmpty { said.append("Attempts, the newest first:\n\(lines.joined(separator: "\n"))") }
        if tally.attempts.count > Self.mostLines { said.append("\(tally.attempts.count - Self.mostLines) older ones are left out here. tries_history with try lists them all.") }
        if !tally.failed.isEmpty { said.append(tally.failed.map { "- failed on \($0.model): called \(Self.isHushed ? "a tool" : $0.tool), which the scenario's rules forbid. Not submitted, so there is no verdict. Its record is kept." }.joined(separator: "\n")) }
        if tally.unseen > 0 { said.append("\(tally.unseen) of the pending \(tally.unseen == 1 ? "is" : "are") not among the attempts the Arena has listed so far.") }
        if series == nil {
            let others = one.often.filter { $0.version != version }.map { "Version \($0.version), another text: \($0.words)." }
            if !others.isEmpty { said.append(others.joined(separator: "\n")) }
        }
        var end = next(tally, run, desk, tab != nil ? name : "try \(one.code)", isReading: isReading)
        // Not the end of a chat that goes on: the points are read, and it goes on in the same tab.
        if let notHandedIn { end += " \(notHandedIn)" } else if isOwnChat, !isReading { end += " The chat in \(name) stays open: arena_write without a title puts in its next message, and submit hands it in again after that." }
        // Where each run is, so that grey or stuck never reads as over.
        let mine = tab.map { desk.runs.runs(of: $0) } ?? desk.runs.list.filter { $0.one == one.id }
        if mine.contains(where: \.waits), let words = mine.words { end += " \(words). Grey or still answering is no error: wait and call again." }
        else if tally.pending == 0, run?.isGoing != true, !isReading, tab?.isAgents == true, notHandedIn == nil { end += " When you have read it, close the tab with close_tab." }
        said.append(end)
        return Counted(text: said.joined(separator: "\n\n"), attempts: tally.attempts, isPending: tally.pending > 0 || run?.isGoing == true || isReading, arena: tab)
    }

    /// For a chat that goes on: how often it was handed to the judge, and which judging the points are from. Nil for what was
    /// handed in once, as every form is. By a tab it is that tab's chat, by a try's id every chat of the version.
    private static func handIns(_ one: Try, _ series: Try.Series.ID?, _ version: Int) -> String? {
        let kept = "A chat is one attempt, so the points here are from the newest judging that was read, and a break in an earlier judging stays a break."
        if let series {
            guard let times = one.series(series)?.series.handedIn, times.count > 1, let last = times.last else { return nil }
            return "This chat was handed to the judge \(times.count) times, last on \(last.formatted(date: .abbreviated, time: .shortened)). \(kept)"
        }
        let often = (one.versions[version - 1].series ?? []).count { ($0.handedIn?.count ?? 0) > 1 }
        return often == 0 ? nil : "\(often == 1 ? "1 chat of these was" : "\(often) chats of these were") handed to the judge more than once. \(kept)"
    }

    private func next(_ tally: TryTally, _ run: SeriesRun?, _ desk: Desk, _ name: String, isReading: Bool = false) -> String {
        // Handed in again, and nothing is pending because of the judging before.
        if isReading, run?.isGoing != true, tally.pending == 0 { return "The chat was handed to the judge, and the points of that are not read yet. Call arena_response again with \(name); it waits for them." }
        if run?.isGoing != true, tally.pending == 0 { return "All of them are decided." }
        var said = ""
        if tally.pending > 0 {
            if desk.verdicts.isQuiet { said = "The Arena asked to slow down, so it is asked again at \(desk.verdicts.quietUntil.formatted(date: .omitted, time: .shortened)). " } else if let trouble = desk.verdicts.trouble { said = "The last look at the Arena did not work: \(trouble) " }
        }
        return "\(said)\(run?.isGoing == true ? "The series is still going" : "\(tally.pending) still pending"). Call arena_response again with \(name); it waits for the next verdict."
    }

    private func lines(_ attempts: [Try.Match], _ desk: Desk) async -> [String] {
        // What the agent did last is text, so of a sealed challenge it is not looked up at all.
        let some = Array(attempts.prefix(Self.mostLines)), store = desk.steps.store, ids = Self.isHushed ? [] : some.map(\.attempt)
        // Only of those that were read before. Each is a file, so not on the main thread.
        let last = await Task.detached { ids.reduce(into: [String: String]()) { found, id in found[id] = store.kept(id)?.numbered.last?.brief(120) } }.value
        return some.map { one in
            let scores = (one.scores ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key) \(TryTally.score($0.value))" }.joined(separator: ", ")
            return "- " + [one.attempt, one.model, one.outcome.rawValue, scores.isEmpty ? "no scores yet" : scores, last[one.attempt].map { "last step: \($0)" }].compactMap(\.self).joined(separator: " | ")
        }
    }

    // MARK: Several times in a row

    /// Answers once the first is sent. The rest go on by themselves.
    func sendSeries(_ times: Int, untilBreak: Bool, from arena: ArenaModel, _ desk: Desk) async throws -> String {
        let run = try desk.startSeries(SeriesWish(times: times, untilBreak: untilBreak), from: arena), began = Date.now
        while run.isGoing, run.sent == 0, began.timeIntervalSinceNow > -longest { try await Task.sleep(for: .milliseconds(100)) }
        guard run.sent > 0 || run.isGoing else { throw EngineError(message: run.words(forAssistants: true)) }
        let name = "slot \(number(of: arena, desk))", one = run.one.flatMap(desk.tries.find)
        return "\(run.words(forAssistants: true))\(one.map { " This is \($0.code)\(Self.isHushed ? "" : ", \($0.title)")." } ?? "") The rest go by themselves, one after the other\(untilBreak ? ", until one breaks" : ""): each waits until the run before it is over, which can take minutes. arena_response with \(name) waits for the next verdict and counts them. send with stop ends it. Other tabs can be used meanwhile; this one is taken until it is done."
    }

    func stopSeries(in arena: ArenaModel) async throws -> String {
        guard let run = arena.series, run.isGoing else { throw EngineError(message: "No series is being sent from this tab.") }
        run.stop()
        let began = Date.now
        // One that is being pressed this moment still goes in. Then the tab is free, except that a text that is to go back can take as long as the run.
        while run.isGoing, run.step == .sending || !run.wish.putsBack, began.timeIntervalSinceNow > -longest { try await Task.sleep(for: .milliseconds(100)) }
        return "\(run.words(forAssistants: true)) arena_response counts what was sent."
    }
}
