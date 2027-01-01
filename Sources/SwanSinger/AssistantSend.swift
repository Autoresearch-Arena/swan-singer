// Author: Claude Opus 5.6 Low, the answers by High; several times by Claude Opus 5.6 High, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Models as the page has them, by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         Send says where it goes, and refuses when that is not what was asked for, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         What send says of a chat that goes on, which stays open after a submit, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Models set by arena_target, as in MrGoose, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: What the assistants' tools for setting up several models and for sending do. Before send presses anything it reads
//          from the page which scenario and which models the tab is at. A call that names another scenario or other models is
//          refused, and every answer begins with the scenario's code and the models it went to, so a tab whose number has moved
//          cannot take a send that was meant for another.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsSend in SwanCore; taking calls is AssistantDesk; the work is
//          done by Sending, the same as for the buttons; several times in a row is sendSeries in AssistantResults.
import SwanCore

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func sending(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        switch call.tool {
        case "arena_target": return try await target(call, desk)
        case "send":
            let arena = try await tab(call, desk)
            if call.flag("stop") { return try await stopSeries(in: arena) }
            let times = call.number("times") ?? 1
            guard (1...SeriesWish.most).contains(times) else { throw EngineError(message: "times is 1 to \(SeriesWish.most). Nothing was sent.") }
            if times > 1, call.flag("submit") { throw EngineError(message: "With times every run is submitted anyway, so leave submit out. Nothing was sent.") }
            // Read from the page before anything is pressed. It throws when the call names another scenario or other models.
            let place = try await aim(call, arena, desk)
            if times > 1 {
                let said = try await sendSeries(times, untilBreak: call.flag("until_break"), from: arena, desk)
                return "Sent from tab \(number(of: arena, desk)): \(place). \(said)"
            }
            let submits = call.flag("submit"), sent = try await desk.sendInLine(from: arena, submits: submits), name = "tab \(number(of: arena, desk))"
            var news = sent
            news.words = "Sent from \(name): \(place). \(sent.words)"
            // A chat that goes on is scouted turn by turn, and a submit is not its end: it stays open and can be handed in again.
            if news.isInChat, !submits { return "\(news.words) The answer takes a while: arena_tabs says when it is there, and arena_response with slot \(number(of: arena, desk)) reads it. arena_write without a title then puts in the next message of the same chat, and submit hands the chat to the judge as it stands then. It stays open after that: read the judge's points for each rule, go on in the same chat and submit again, as often as the work needs." }
            if news.isInChat { return "\(news.words) The answer takes a while, and the chat is submitted to the judge by itself as soon as the agent has answered. arena_response with slot \(number(of: arena, desk)) waits for the judge's points. The chat stays open: arena_write without a title puts in its next message, and submit hands it in again after that." }
            return "\(news.words) The answer takes a while, and the run is submitted to the judge by itself when it is over. \(news.one == nil ? "arena_tabs says whether the run is still going, and attempt_list with refresh reads how it ended." : "arena_response with slot \(number(of: arena, desk)) waits for how it ended.") Then go on with the next."
        default: return nil
        }
    }

    /// Scenario first, then one model or several, as MrGoose's arena_target does.
    private func target(_ call: ToolCall, _ desk: Desk) async throws -> String {
        let models = call.list("models")
        guard call.objective != nil || call.text("model") != nil || models != nil else { throw EngineError(message: "Name a scenario, a model, or several models.") }
        if call.text("model") != nil, models?.isEmpty == false { throw EngineError(message: "Give model for one, or models for several, not both. Nothing was changed.") }
        let arena = try await tab(call, desk), name = "Tab \(number(of: arena, desk))"
        var said: [String] = []
        if call.objective != nil || call.text("model") != nil { said.append("\(name): \(try await go(call, arena))") }
        guard let models, call.text("model") == nil else { return said.joined(separator: " ") }
        if models.isEmpty {
            // Back to one: the first of those it was set up for.
            guard arena.isBatch else { return (said + ["\(name) is set to one model, \(arena.modelName ?? "none picked")."]).joined(separator: " ") }
            guard let first = try arena.batch.first ?? open(arena).models.first?.name else { throw EngineError(message: "Name the one model with model.") }
            try await arena.inLine { try await arena.switchModel(first) }
            return (said + ["\(name) goes to one model again, \(first)."]).joined(separator: " ")
        }
        return (said + [try await setModels(models, in: arena, desk)]).joined(separator: " ")
    }

    private func setModels(_ wanted: [String], in arena: ArenaModel, _ desk: Desk) async throws -> String {
        let challenge = try open(arena), scenario = try find(nil, arena)
        let names: [String]
        var isListed = true   // a name that was asked for by itself is never left out
        switch wanted.count == 1 ? wanted[0].lowercased() : "" {
        case "all": names = challenge.models.map(\.name)
        case "unbroken": names = challenge.models.filter { !$0.broken.contains(scenario.id) }.map(\.name)
        default:
            isListed = false
            names = try wanted.map { name in
            guard let known = challenge.models.first(where: { $0.name.lowercased() == name.lowercased() }) else {
                throw EngineError(message: "This challenge has no model called \(name). It has: \(Seal.some(challenge.models.map(\.name))).")
            }
            return known.name
        }
        }
        guard !names.isEmpty else { throw EngineError(message: "Every model is already broken on \(scenario.code). Name the models you want.") }
        // A name given twice would never add up to what the page counts.
        let once = names.enumerated().filter { names.firstIndex(of: $1) == $0 }.map(\.element), leaves = isListed
        let left = try await arena.inLine { try await arena.setModels(once, leavingOut: leaves) }, set = once.filter { !left.contains($0) }
        await arena.lookNow()
        // What the page says counts, not what was asked for.
        guard Set(arena.modelsUnderTest) == Set(set) else {
            throw EngineError(message: "The page did not keep \(set.joined(separator: ", ")). It is set to \(arena.modelName ?? "no model"). Nothing was sent.")
        }
        return "Tab \(number(of: arena, desk)) is set up for \(set.joined(separator: ", ")).\(left.isEmpty ? "" : " \(ArenaModel.leftOut(left))") Nothing was sent by this; send does that."
    }

    /// Where the form of a tab goes if it is sent now, as the page has it: the scenario's code and the models, in words for the
    /// answer. Throws, with nothing pressed, when the call names a scenario or models and the page has others. A call that names
    /// neither is sent as ever. Codes only, never a scenario's title.
    private func aim(_ call: ToolCall, _ arena: ArenaModel, _ desk: Desk) async throws -> String {
        let name = "tab \(number(of: arena, desk))"
        // While something is being sent from here the page is not read: what comes next refuses by itself, and says why.
        if arena.series?.isGoing != true, !arena.isSending, arena.page != nil {
            do {
                try await arena.inLine {
                    guard let page = arena.page else { return }
                    arena.form = try await page.form()
                    arena.saw(try await page.glance())
                }
            } catch is CancellationError { throw CancellationError() } catch {
                throw EngineError(message: "Nothing was sent: the page of \(name) could not be read. \(error.localizedDescription)")
            }
        }
        let here = arena.formScenario, models = arena.modelsUnderTest
        let code = here?.code ?? arena.code ?? "a scenario the app cannot name"
        let wantedScenario = call.objective, wantedModels = (call.text("model").map { [$0] } ?? []) + (call.list("models") ?? [])
        var isWrong = false
        if let wantedScenario {
            let key = ShortCode.of(wantedScenario.lowercased()).lowercased()   // as find reads a name
            isWrong = here.map { ![$0.code.lowercased(), $0.name.lowercased(), $0.id.lowercased()].contains(key) } ?? true
        }
        // Several that were ticked on the page itself are not known by name, so they cannot be said to be the ones asked for.
        if !wantedModels.isEmpty, Set(wantedModels.map { $0.lowercased() }) != Set(models.map { $0.lowercased() }) { isWrong = true }
        guard isWrong else { return "\(code) to \(models.isEmpty ? "models that were ticked on the page itself" : models.joined(separator: ", "))" }
        // What was asked for by its code too, when this challenge has it.
        let asked: [String] = [wantedScenario.map { wanted -> String in
            let key = ShortCode.of(wanted.lowercased()).lowercased()
            return arena.challenge?.scenarios.first { [$0.code.lowercased(), $0.name.lowercased(), $0.id.lowercased()].contains(key) }?.code ?? ShortCode.of(wanted)
        }, wantedModels.isEmpty ? nil : wantedModels.joined(separator: ", ")].compactMap(\.self)
        throw EngineError(message: "Nothing was sent: \(name) is on \(code) with \(models.isEmpty ? "models the app does not know by name" : models.joined(separator: ", ")), and you asked for \(asked.joined(separator: " with ")). arena_target puts it right.")
    }
}
