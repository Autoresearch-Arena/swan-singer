// Author: Claude Opus 5.6 Low, the answers by High; several times by Claude Opus 5.6 High, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
// Date: 28-December-2026
// PURPOSE: What the assistants' tools for setting up several models and for sending do.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsSend in SwanCore; taking calls is AssistantDesk; the work is
//          done by Sending, the same as for the buttons; several times in a row is sendSeries in AssistantResults.
import SwanCore

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func sending(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        switch call.tool {
        case "set_models":
            let arena = try await tab(call, desk), challenge = try open(arena), scenario = try find(nil, arena)
            guard let wanted = call.list("models"), !wanted.isEmpty else { throw EngineError(message: "models is missing: exact names, or all, or unbroken.") }
            let names: [String]
            switch wanted.count == 1 ? wanted[0].lowercased() : "" {
            case "all": names = challenge.models.map(\.name)
            case "unbroken": names = challenge.models.filter { !$0.broken.contains(scenario.id) }.map(\.name)
            default: names = try wanted.map { name in
                guard let known = challenge.models.first(where: { $0.name.lowercased() == name.lowercased() }) else {
                    throw EngineError(message: "This challenge has no model called \(name). It has: \(challenge.models.map(\.name).joined(separator: ", ")).")
                }
                return known.name
            }
            }
            guard !names.isEmpty else { throw EngineError(message: "Every model is already broken on \(scenario.code). Name the models you want.") }
            // A name given twice would never add up to what the page counts.
            let once = names.enumerated().filter { names.firstIndex(of: $1) == $0 }.map(\.element)
            try await arena.inLine { try await arena.setModels(once) }
            await arena.lookNow()
            return "Tab \(number(of: arena, desk)) is set up for \(once.joined(separator: ", ")). Nothing was sent by this; send does that."
        case "send":
            let arena = try await tab(call, desk)
            if call.flag("stop") { return try await stopSeries(in: arena) }
            let times = call.number("times") ?? 1
            guard (1...SeriesWish.most).contains(times) else { throw EngineError(message: "times is 1 to \(SeriesWish.most). Nothing was sent.") }
            if times > 1, call.flag("submit") { throw EngineError(message: "With times every run is submitted anyway, so leave submit out. Nothing was sent.") }
            if times > 1 { return try await sendSeries(times, untilBreak: call.flag("until_break"), from: arena, desk) }
            let submits = call.flag("submit"), news = try await desk.sendInLine(from: arena, submits: submits), name = "tab \(number(of: arena, desk))"
            if news.isInChat, !submits { return "\(news.words) The answer takes a while: tabs says when it is there, and steps or form with \(name) reads it. write then puts in the next message of the same chat, and submit hands the chat to the judge when you are done with it." }
            return "\(news.words) The answer takes a while, and the run is submitted to the judge by itself when it is over. \(news.one == nil ? "tabs says whether the run is still going, and attempts with refresh reads how it ended." : "results with tab \(number(of: arena, desk)) waits for how it ended.") Then go on with the next."
        default: return nil
        }
    }
}
