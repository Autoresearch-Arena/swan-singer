// Author: Claude Opus 5.6, on behalf of Mark Barney
// Date: 1-January-2027
// PURPOSE: What assistants are told of the runs that were sent: how many of a tab's have a verdict, how many of a session's still wait,
//          which tab had a run that closed by itself, and which old tabs stay because the app cannot account for them. Codes,
//          models and counts only, so it is the same for a sealed challenge.
// SRP/DRY check: Pass - words only. The runs are RunKeeper's, counting them in one line is SentRuns'.
import Foundation
import SwanCore

extension RunKeeper {
    /// Of one tab, for the list of tabs. For one from before this list its named try tells.
    func words(of tab: ArenaModel) -> String? {
        if let words = runs(of: tab).words { return words }
        guard tab.born == nil, let one = tab.tryID.flatMap({ desk?.tries.find($0) }), let version = one.sentLast else { return nil }
        let tally = one.tally(version: version)
        return "sent before: \(tally.sent) \(tally.sent == 1 ? "run" : "runs"), \(tally.broke) broke, \(tally.pending) without a verdict"
    }

    /// For the end of an answer: what still has no verdict, in this tab and of everything the one who asks has sent.
    func waiting(in tab: ArenaModel, for call: ToolCall) -> String {
        func count(_ runs: [SentRun]) -> Int { runs.filter(\.waits).reduce(0) { $0 + max(1, $1.count - $1.outcomes.count) } }
        let here = count(runs(of: tab)), mine = list.filter { call.session == nil ? $0.session == nil && $0.by == call.by : $0.session == call.session }.filter(\.waits), all = count(mine)
        if here == 0, all == 0 { return "No run of yours waits for a verdict." }
        let labels = mine.compactMap(\.label).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return "Without a verdict now: \(here) \(here == 1 ? "run" : "runs") in this tab\(all > here ? ", \(all) \(call.session == nil ? "sent by \(call.by ?? "a shell")" : "of yours") in all\(labels.isEmpty ? "" : ", in \(labels.suffix(12).joined(separator: ", "))")" : "")."
    }

    /// How to see that it was submitted, said after every send.
    static let finish = "Submit is grey until the model has answered, in seconds or in 3 to 4 minutes. The app then submits it and keeps trying, but it counts only once arena_response shows its verdict. Before you finish: arena_response until nothing is pending, then close_tab."

    /// For a label whose tab closed by itself: where its runs are now.
    func closed(_ label: String) -> String? {
        let mine = list.filter { $0.label?.lowercased() == label.lowercased() && $0.closed != nil }
        guard let last = mine.last else { return nil }
        let tries = mine.compactMap { $0.one.flatMap { desk?.tries.find($0)?.code } }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return "\(last.label ?? label) closed by itself once its runs were judged (\(mine.words ?? "")). \(tries.isEmpty ? "attempt_list has them." : "arena_response with try \(tries.joined(separator: " or ")) has them.")"
    }

    /// The tabs that stay because the app does not know what became of their runs, by reason. Nil for none.
    var left: String? {
        guard let desk, !unaccounted.isEmpty else { return nil }
        let rows = Dictionary(grouping: desk.agents.list.filter { unaccounted[$0.tab] != nil }) { unaccounted[$0.tab] ?? "" }.sorted { $0.key < $1.key }
        return rows.map { "- \($0.key): \($0.value.map { desk.assistants.number(of: $0, desk) }.joined(separator: ", "))" }.joined(separator: "\n")
    }
}
