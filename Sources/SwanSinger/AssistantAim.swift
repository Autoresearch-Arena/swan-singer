// Author: Claude Opus 5.6, on behalf of Mark Barney
//         A tab that sleeps, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 1-January-2027
// PURPOSE: Which tab arena_form, arena_target, arena_write and spread work in when the call names a scenario or a try's title and no tab,
//          as MrGoose does it: work that stands in a tab is never written over by work for another scenario or another try. It goes
//          to the tab that has the try, or to the session's current one where that fits or is empty, or else to a new one in the
//          agents' window. A slot that is named is that very tab, and new is always a new one. Never one of the owner's by itself.
// SRP/DRY check: Pass - what a slot stands for and the current tab are AssistantSessions; opening is ArenaTabs; writing is
//          AssistantWrite. The seal asks `around` and `holder` as well, so it looks at the challenge that the tool will use.
import Foundation
import SwanCore

extension AssistantDesk {
    static func looksForTab(_ call: ToolCall) -> Bool { call.wantsNewTab || call.slot == nil && (call.objective != nil || call.has("title")) }

    /// A tab at the challenge that such a call is about. Only looked at: nothing is done in it.
    func around(_ call: ToolCall, _ desk: Desk) -> ArenaModel { holder(call, desk) ?? (try? known(call, desk)) ?? current(call, desk) ?? desk.arena }

    /// The agents' tab that has the try with the call's title. Not one that another session is working in, unless a message is to
    /// go on in its chat, which only that tab can do.
    func holder(_ call: ToolCall, _ desk: Desk) -> ArenaModel? {
        guard !call.wantsNewTab, call.slot == nil, let title = call.text("title")?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        let here = (try? known(call, desk)) ?? current(call, desk), goesOn = call.flag("followUp")
        let wanted = call.objective.map { ShortCode.of($0.lowercased()).lowercased() }
        let found = desk.agents.list.filter { tab in
            guard let one = tab.tryID.flatMap(desk.tries.find), one.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == title, here == nil || one.challenge == here?.challengeSlug else { return false }
            if let wanted {
                guard tab.challenge?.scenarios.first(where: { [$0.code.lowercased(), $0.name.lowercased(), $0.id.lowercased()].contains(wanted) })?.code ?? wanted == one.scenario else { return false }
            } else if let code = here?.code, code != one.scenario { return false }
            return goesOn ? tab.chat != nil : tab === current(call, desk) || !isOthers(tab, call, desk)
        }
        if goesOn { return call.number("copy").map { found.indices.contains($0 - 1) ? found[$0 - 1] : nil } ?? found.last }
        return found.last { !Self.wasSent($0) } ?? found.last
    }

    /// A run was made from what the tab shows, so it stays where it is.
    private static func wasSent(_ tab: ArenaModel) -> Bool { ![.empty, .filled, .changed, .asleep].contains(tab.state) || tab.series?.isGoing == true || tab.glance?.chat?.begun == true }

    /// The tab, and whether it was opened for this.
    func goal(_ call: ToolCall, _ desk: Desk) async throws -> (tab: ArenaModel, isNew: Bool) {
        if call.flag("followUp") {
            guard let found = holder(call, desk) else { throw EngineError(message: "No open tab has a chat of a try called \(call.text("title") ?? "that")\(call.has("copy") ? " with that number" : ""). Name its tab with slot. Nothing was written.") }
            return (found, false)
        }
        if let found = holder(call, desk) {
            try await desk.tabs.ready(found)
            await found.lookNow()
            if !Self.wasSent(found) { return (found, false) }
        }
        let mine = current(call, desk)
        guard let here = try known(call, desk) ?? mine ?? (call.wantsNewTab || call.objective != nil ? desk.arena : nil) else { throw noTab(call, desk) }
        let scenario = try find(call.objective, here)
        if !call.wantsNewTab, let mine, mine.challengeSlug == here.challengeSlug {
            try await desk.tabs.ready(mine)
            let isEmpty = await mine.unsent() == nil && mine.state == .empty && mine.tryID == nil
            if isEmpty || !call.has("title") && mine.code == scenario.code { return (mine, false) }
        }
        let new = desk.agents.add(at: scenario.id, inFront: false, by: call.by ?? Self.unnamed, like: here)
        touch(new)
        do {
            try await desk.agents.ready(new)
            await new.lookNow()
            if let code = new.code, code != scenario.code { throw EngineError(message: "The page went to \(code) and not to \(scenario.code).") }
        } catch {
            // It holds nothing yet, and a tab at the wrong place is the one a later send goes wrong in.
            desk.agents.drop(new.tab)
            throw EngineError(message: "No tab was opened: \(error is CancellationError ? "The page changed before it was ready. Try again." : error.localizedDescription)")
        }
        return (new, true)
    }
}
