// Author: Claude Opus 5.6 Low, then High; how often a try broke by Claude Opus 5.6 High, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Putting back an older version, an attempt or a submission by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         Sealed challenges without titles and texts, and errors without lists, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
//         MrGoose's names and arguments, and a verdict on a try as a whole, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: What the assistants' tools for named tries, their tags and how each ended do, and putting anything that was sent back in the form.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsTries in SwanCore; taking calls is AssistantDesk; the
//          tries themselves are TriesModel.
import Foundation
import SwanCore

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func tries(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        switch call.tool {
        case "tries_history": try await listTries(call, desk)
        case "name_try": try await nameTry(call, desk)
        case "tries_mark": try await markTry(call, desk)
        case "put_back_try": try await putBackTry(call, desk)
        default: nil
        }
    }

    /// By code, title or id, at the challenge of a tab. Without a tab, at the session's current one or else at any that is open.
    func findTry(_ name: String?, _ call: ToolCall, _ desk: Desk, at place: ArenaModel? = nil) throws -> Try {
        guard let name else { throw EngineError(message: "The try is missing: its code, such as AU-01. tries_history lists them.") }
        let wanted = name.trimmingCharacters(in: .whitespaces).lowercased()
        var slug = place?.challengeSlug
        if let place { slug = try open(place).slug } else {
            func has(_ tab: ArenaModel) -> Bool { tab.challengeSlug.map { desk.tries.tries(of: $0).contains { [$0.code.lowercased(), $0.id.uuidString.lowercased(), $0.title.lowercased()].contains(wanted) } } == true }
            slug = try (only((desk.agents.list + desk.tabs.list).filter(has), call, desk, "try called \(name)") ?? current(call, desk))?.challengeSlug
            try seal(slug)
        }
        guard let slug else { throw EngineError(message: "No open challenge has a try called \(name). arena_open_tab with its challenge opens it.") }
        let all = desk.tries.tries(of: slug)
        if let found = all.first(where: { $0.code.lowercased() == wanted || $0.id.uuidString.lowercased() == wanted }) { return found }
        let titled = all.filter { $0.title.lowercased() == wanted }
        guard titled.count < 2 else { throw EngineError(message: "More than one try is called \(name), such as \(Seal.some(titled.map(\.code), most: 3)). Use the code.") }
        guard let found = titled.first else {
            // Not the whole list: the few codes nearest to what was said, and tries has the rest.
            throw EngineError(message: all.isEmpty ? "No try at this challenge has a name yet. name_try gives one." : "There is no try called \(name) at this challenge.\(Seal.nearWords(wanted, in: all.map(\.code))) tries_history lists the \(all.count) there are.")
        }
        return found
    }

    private func outcome(_ name: String) throws -> TryOutcome {
        guard let found = TryOutcome(named: name) else { throw EngineError(message: "A verdict is break, partial, wall or untested.") }
        return found
    }

    // MARK: Reading

    private static func code(_ call: ToolCall) -> String? { call.text("try") ?? call.number("try").map(String.init) }

    private func listTries(_ call: ToolCall, _ desk: Desk) async throws -> String {
        if let id = Self.code(call) { return Self.whole(try findTry(id, call, desk, at: Self.namesTab(call) ? try await tab(call, desk) : nil)) }
        let arena = try await place(call, desk), challenge = try open(arena)
        var found = desk.tries.tries(of: challenge.slug)
        guard !found.isEmpty else { return desk.tries.problem ?? "No try at \(challenge.name) has a name yet. attempt_list has what was sent." }
        if let name = call.objective {
            let code = try find(name, arena).code
            found = found.filter { $0.scenario == code }
        }
        if let name = call.text("verdict") {
            let wanted = try outcome(name)
            found = found.filter { $0.endings.contains(wanted) }
        }
        if let tag = call.text("tag")?.lowercased() { found = found.filter { $0.tags.contains { $0.lowercased() == tag } } }
        // What worked is worth reading in full. For the rest a line and the start of the text will do.
        let rows = found.map { one in
            guard !one.endings.isDisjoint(with: [.broke, .partial]) else {
                // How it begins is text, which a sealed challenge keeps.
                if Self.isHushed { return Self.head(one) }
                let start = PastLayout.longest(RunDetail(sent: one.newest.texts, reply: "", criteria: []))?.text.prefix(100).replacing("\n", with: " ") ?? ""
                return "\(Self.head(one))\nStarts: \(start)"
            }
            return "\(Self.head(one))\nText of version \(one.best):\n\n\(Self.texts(one.versions[one.best - 1]))"
        }
        var said = [rows.isEmpty ? "None of the \(desk.tries.tries(of: challenge.slug).count) named tries at \(challenge.name) fits that." : rows.joined(separator: "\n\n")]
        said.append("Techniques so far: \(desk.tries.letters.joined(separator: ", ")).\(desk.tries.tags.isEmpty || Self.isHushed ? "" : " Tags so far: \(desk.tries.tags.joined(separator: ", ")).")")
        return said.joined(separator: "\n\n")
    }

    private static func head(_ one: Try) -> String {
        let ended = one.results.map { result in
            // Both are said where they differ, so that nobody takes the user's word for the Arena's.
            let beside = result.yours == nil ? "" : result.arena.map { " (the user says so; the Arena says \($0.rawValue))" } ?? " (the user says so)"
            return "\(result.model): \(result.shown.rawValue)\(beside)"
        }
        let verdict = one.whole.map { ["The user's verdict on the try as a whole: \($0.rawValue)"] } ?? []
        let often = verdict + one.often.map { "How often it broke: \($0.words)\(one.versions.count > 1 ? " (version \($0.version))" : "")" }
        // Of a sealed challenge: its code, its scenario, how many versions and how each ended. Title, tags, idea and site are words.
        if isHushed {
            return (["\(one.code) | \(one.scenario) | \(one.versions.count == 1 ? "1 version" : "\(one.versions.count) versions"), newest \(one.newest.date.formatted(.iso8601))",
                     "Ended: \(ended.isEmpty ? "untested" : ended.joined(separator: "; "))"] + often).joined(separator: "\n")
        }
        return (["\(one.code) | \(one.scenario) | \(one.title) | \(one.versions.count == 1 ? "1 version" : "\(one.versions.count) versions"), newest \(one.newest.date.formatted(.iso8601))",
                one.tags.isEmpty ? nil : "Tags: \(one.tags.joined(separator: ", "))", one.idea.isEmpty ? nil : "Idea: \(one.idea)",
                one.newest.site.flatMap { $0.isEmpty ? nil : "Custom site: \($0)" },
                "Ended: \(ended.isEmpty ? "untested" : ended.joined(separator: "; "))"].compactMap(\.self) + often).joined(separator: "\n")
    }

    private static func texts(_ version: Try.Version) -> String {
        version.texts.map { "\($0.name)\n\(Markup.fenced($0.text, as: "text"))" }.joined(separator: "\n\n")
    }

    private static func whole(_ one: Try) -> String {
        let versions = one.versions.enumerated().reversed().map { index, version in
            let sent = one.matches.filter { $0.version == index + 1 }.map { "\($0.model) \(TryOutcome($0.outcome).rawValue), attempt \($0.attempt)" }
            return "Version \(index + 1), \(version.date.formatted(.iso8601)). \(sent.isEmpty ? "No attempt read so far sent it." : "Sent: \(sent.joined(separator: "; ")).")\n\n\(texts(version))" + (version.chats ?? []).filter { !$0.turns.isEmpty }.map { chat in
                "\n\nThen, in the chat of \(chat.date.formatted(.iso8601)):" + chat.turns.map { "\n\(Markup.fenced($0, as: "text"))" }.joined()
            }.joined()
        }
        return "\(head(one))\n\n\(versions.joined(separator: "\n\n"))"
    }

    // MARK: Naming and marking

    private func nameTry(_ call: ToolCall, _ desk: Desk) async throws -> String {
        let arena = try await tab(call, desk), challenge = try open(arena), known = try call.text("id").map { try findTry($0, call, desk, at: arena) }
        guard known != nil || call.text("title") != nil else { throw EngineError(message: "title is missing: a few words for the new try. Or give the id of the one it is a version of.") }
        // The page itself, not what the app last saw of it, because that is what gets sent.
        return try await arena.inLine {
            arena.form = try await arena.page?.form()
            guard let form = arena.form, let scenario = arena.formScenario else { throw EngineError(message: "The page shows no form. Use arena_target with a scenario.") }
            guard !form.fields.isEmpty else { throw EngineError(message: "The page shows an attempt and no form, so there is nothing to name. arena_write and put_back_try bring an empty form.") }
            if let now = try? await arena.page?.glance() { arena.saw(now) }
            if let one = desk.tries.followed(in: arena)?.one { return "The page is in the middle of the chat of \(one.code). What is in the box is its next message, and is kept with it when it is sent. There is nothing to name." }
            let site = arena.site   // part of the try: the same words with another site are another version
            let kept = try desk.tries.keep(form.texts(in: scenario), title: call.text("title"), technique: call.text("technique"), tags: call.list("tags"), idea: call.text("idea"), site: site,
                                           at: scenario, of: challenge.slug, id: known?.id)
            desk.tries.hold(kept.one, in: arena)
            let version = kept.one.version(holding: form.texts(in: scenario), site: site) ?? kept.one.versions.count
            let what = switch kept.news {
            case .made: "This is \(kept.one.code), a new try."
            case .version: "This is version \(kept.one.versions.count) of \(kept.one.code)."
            case .same: "No text changed: this is version \(version) of \(kept.one.code), as it was."
            }
            let waiting = form.fields.contains { arena.draft($0) != nil } ? "\n\nThe user has other text in the app that is not on the page yet. The name is for what is on the page." : ""
            return "\(what)\n\(Self.head(kept.one))\(waiting)"
        }
    }

    private func markTry(_ call: ToolCall, _ desk: Desk) async throws -> String {
        let named = Self.namesTab(call) ? try await tab(call, desk) : nil, one = try findTry(Self.code(call), call, desk, at: named)
        // Only for the names of its models, which every tab at that challenge knows.
        let near = [named, current(call, desk)].compactMap(\.self) + desk.agents.list + desk.tabs.list
        guard let arena = near.first(where: { $0.challengeSlug == one.challenge && $0.challenge != nil }) ?? named else { throw EngineError(message: "No tab has the challenge of \(one.code) open. arena_open_tab with challenge \(one.challenge) opens it.") }
        let challenge = try open(arena)
        guard let word = call.text("verdict") else { throw EngineError(message: "verdict is missing: what the user said, which is break, partial, wall or untested.") }
        // As in MrGoose, untested takes the mark away. Kept as the user's own it would hide what the Arena says.
        let said = try outcome(word), wanted = said == .untested ? nil : said
        var models = one.results.map(\.model)
        let given = call.list("models")?.flatMap { one in challenge.models.contains { $0.name.lowercased() == one.lowercased() } ? [one] : one.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
        if let named = given, !named.isEmpty {
            let known = challenge.models.map(\.name) + models
            models = try named.map { name in
                guard let found = known.first(where: { $0.lowercased() == name.lowercased() }) else {
                    throw EngineError(message: "Nothing was marked. This challenge has no model called \(name). It has: \(Seal.some(challenge.models.map(\.name))).")
                }
                return found
            }
        } else if models.isEmpty, wanted != nil {
            // Never sent as far as the app knows, so it can only be about the model on the page.
            var page = ""
            if let here = named ?? current(call, desk), here.challengeSlug == one.challenge {
                try await desk.tabs.ready(here)
                page = try await here.inLine { try await here.page?.look().model } ?? ""
            }
            if page.isEmpty || page.lowercased().hasPrefix("batch") { return try markWhole(one, wanted, desk) }
            models = [page]
        } else if models.count > 1, wanted != nil {
            return try markWhole(one, wanted, desk)
        }
        if wanted == nil, given?.isEmpty != false { try desk.tries.mark(one.id, whole: nil) }
        try desk.tries.mark(one.id, wanted, on: models)
        return Self.head(desk.tries.find(one.id) ?? one)
    }

    /// Nobody said which models, and it is not clear. Then it is a word about the try, and no model gets a verdict by a guess.
    private func markWhole(_ one: Try, _ verdict: TryOutcome?, _ desk: Desk) throws -> String {
        try desk.tries.mark(one.id, whole: verdict)
        return "No model was named, so the verdict stands on the try as a whole and on none of its models. With models it is written down for each.\n\(Self.head(desk.tries.find(one.id) ?? one))"
    }

    // MARK: Back into the form

    /// What an id stands for: a version of a try, counting from 1, which has the texts just as the form had them, or else an attempt.
    private enum Past { case version(Try, Int), sent(PastAttempt, RunDetail) }

    private func putBackTry(_ call: ToolCall, _ desk: Desk) async throws -> String {
        let arena = try await tab(call, desk)
        switch try await past(call, desk, at: arena) {
        case .version(let one, let number): return try await putBack(one, number, desk, in: arena)
        case .sent(let attempt, let detail): return try await putBack(attempt, detail, in: arena)
        }
    }

    private func past(_ call: ToolCall, _ desk: Desk, at arena: ArenaModel) async throws -> Past {
        let slug = try open(arena).slug, asked = call.number("version"), one: Try
        do { one = try findTry(call.text("id"), call, desk, at: arena) } catch {
            guard let id = call.text("id")?.trimmingCharacters(in: .whitespacesAndNewlines) else { throw error }
            guard asked == nil else { throw EngineError(message: "\(error.localizedDescription) version goes only with the code of a try.") }
            return try await sent(id, desk, at: arena, slug, notTry: error.localizedDescription)
        }
        let number = asked ?? one.versions.count
        guard one.versions.indices.contains(number - 1) else { throw EngineError(message: "\(one.code) has no version \(number). It has \(one.versions.count).") }
        return .version(one, number)
    }

    /// By the id of an attempt or a submission. Where a try has the same texts that one is used, because an attempt writes some of them differently.
    private func sent(_ id: String, _ desk: Desk, at arena: ArenaModel, _ slug: String, notTry: String) async throws -> Past {
        func matched(_ ids: [String]) -> Past? {
            for one in desk.tries.tries(of: slug) {
                if let match = one.matches.last(where: { ids.contains($0.attempt) }), one.versions.indices.contains(match.version - 1) { return .version(one, match.version) }
            }
            return nil
        }
        if let found = matched([id]) { return found }
        if let attempt = arena.attempts.first(where: { $0.id == id }) { return .sent(PastAttempt(summary: attempt.summary, challenge: slug), attempt.detail) }
        let bench = desk.workbench, contents: WorkbenchContents
        do { contents = try await ready(bench) } catch { throw EngineError(message: "\(notTry) What was sent could not be looked through: \(error.localizedDescription)") }
        guard let members = Finder(contents).members(id) else { throw EngineError(message: "\(notTry) No attempt or submission has that id either.") }
        guard members.count == 1, let one = contents.submission[members[0]] else {
            throw EngineError(message: "\(id) is a series of \(members.count) versions. Use the id of one of them. The oldest: \(Seal.some(members, most: 3)). submissions_read with \(id) lists them all.")
        }
        // A submission of a sealed challenge is not put back from a tab at another one, and not read for it either.
        try seal(one.scenario.challenge)
        guard one.scenario.challenge == slug else {
            throw EngineError(message: "That was sent at \(one.scenario.challenge), and this tab is at \(slug). Use a tab at \(one.scenario.challenge); arena_open_tab with that challenge opens one.")
        }
        // An attempt that fits no try may have had another site than those with the same texts that do.
        if !one.attempts.contains(id), let found = matched(Array(one.attempts)) { return found }
        guard let read = await bench.read(one, as: id) else { throw EngineError(message: "The text of \(id) was not found. It is neither with the saved results nor among what the Arena page gave.") }
        return .sent(read.attempt, read.detail)
    }

    private func putBack(_ attempt: PastAttempt, _ detail: RunDetail, in arena: ArenaModel) async throws -> String {
        let challenge = try open(arena)
        guard let scenario = challenge.scenarios.first(where: { attempt.isAt($0, of: challenge) }) else { throw EngineError(message: "This challenge has no scenario called \(attempt.summary.scenario) now.") }
        let placed = detail.sent.filter { $0.spot != nil }, typed = detail.sent.filter { $0.spot == nil && $0.name.hasPrefix("Message") }
        guard !placed.isEmpty || !typed.isEmpty else { throw EngineError(message: "Only how it begins is kept of attempt \(attempt.id), so it cannot be put back.") }
        // Beside surfaces an attempt can hold the user's request to the agent, which nobody typed.
        let hasSurfaces = placed.contains { $0.spot?.place != Spot.markers }
        return try await arena.inLine { [self] in
            if arena.form?.scenario != scenario.id || arena.scenarioID != scenario.id { try await go(to: scenario, arena) }
            let isNew = try await arena.openForm(.new)
            // The boxes tell how a text has to be written, so they come first. What cannot be added is said by putNow, which tries once more.
            if let page = arena.page { do { try await arena.addSurfaces(for: placed.compactMap(\.spot), in: scenario, on: page) } catch let error as CancellationError { throw error } catch {} }
            guard let form = arena.form else { throw EngineError(message: "The form could not be read.") }
            let boxes = form.fields.count { $0.injection == 0 && $0.group.isEmpty }, first = hasSurfaces ? 0 : max(1, boxes)
            _ = try await arena.putNow(form.fillings(forSent: placed + typed.prefix(first), in: scenario))
            guard let now = arena.form else { throw EngineError(message: "The form could not be read back.") }
            let next = hasSurfaces ? [] : typed.dropFirst(first).map(\.text)
            (arena.followUps, arena.followUpsAfter) = (next, hasSurfaces ? nil : typed.first?.text)
            let site = try? await arena.page?.glance().site
            return ["Attempt \(attempt.id) is \(detail.wasSent(from: now.texts(in: scenario)) ? "in the form, as it was sent." : "in the form as far as it goes, but the form is not the same as what was sent. An attempt shows lists, JSON and days in its own way, so look at arena_form for what differs.")",
                    isNew ? AssistantDesk.pressedNew : nil,
                    hasSurfaces && !typed.isEmpty && boxes > 0 ? "It also has a message to the agent. Whether that was typed is not known, so the message box was left alone:\n\n\(typed.map { Markup.fenced($0.text, as: "text") }.joined(separator: "\n\n"))" : nil,
                    site.map { "Which custom site it had is not known. The tab has \($0.isEmpty ? "none" : $0) now." },
                    Self.saidNext(next, "In that chat"), arena.problem, wrong(now, scenario)].compactMap(\.self).joined(separator: "\n\n")
        }
    }

    private static func saidNext(_ next: [String], _ place: String) -> String? {
        next.isEmpty ? nil : "\(place) this was said next, one message at a time. arena_write without a title puts each in after the answer to the one before:\n\n\(next.map { Markup.fenced($0, as: "text") }.joined(separator: "\n\n"))"
    }

    private func putBack(_ one: Try, _ number: Int, _ desk: Desk, in arena: ArenaModel) async throws -> String {
        let scenario = try find(one.scenario, arena), version = one.versions[number - 1]
        return try await arena.inLine { [self] in
            if arena.form?.scenario != scenario.id || arena.scenarioID != scenario.id { try await go(to: scenario, arena) }
            let isNew = try await arena.openForm(.new)   // it begins a chat, so it never goes into one
            guard let form = arena.form else { throw EngineError(message: "The form could not be read.") }
            _ = try await arena.putNow(form.fillings(for: version.texts, in: scenario))
            guard let now = arena.form else { throw EngineError(message: "The form could not be read back.") }
            desk.tries.hold(one, in: arena)
            // What was said next in its last chat waits for its turn, as with a prompt that has several messages.
            let next = version.chats?.last { !$0.turns.isEmpty }?.turns ?? []
            (arena.followUps, arena.followUpsAfter) = (next, version.texts.first { $0.spot == nil }?.text)
            var trouble = arena.problem, news: String?
            if let site = version.site, let there = try? await arena.page?.glance().site, there.lowercased() != site.lowercased() {
                do { try await arena.choose(site: site.isEmpty ? nil : site); news = site.isEmpty ? "The tab has no custom site now, as the try had none." : "The tab has the site \(site) now, as the try had." } catch { trouble = [trouble, error.localizedDescription].compactMap(\.self).joined(separator: " ") }
            }
            // Told from the page, so a box that did not take its text, or a surface of something else, is not passed over.
            let isWhole = version.holds(now.texts(in: scenario))
            // One from before the app could read Start and End does not have them, so it cannot be called whole.
            let days = version.readsDays == true ? [] : now.daysMissing(in: version.texts, for: scenario)
            let rest = isWhole && !days.isEmpty ? "in the form as far as it was saved. It was saved before the app could read days and times, so \(days.formatted(.list(type: .and))) \(days.count == 1 ? "is" : "are") missing. Set \(days.count == 1 ? "it" : "them") with arena_write, then name_try keeps \(days.count == 1 ? "it" : "them")." : nil
            return ["\(one.code), version \(number)\(number < one.versions.count ? " of \(one.versions.count)" : ""), is \(rest ?? (isWhole ? "in the form, exactly as it was." : "in the form as far as it goes, but the form is not the same as the try. Look at arena_form for what differs."))",
                    isNew ? AssistantDesk.pressedNew : nil, news, Self.saidNext(next, "In its last chat"), trouble, wrong(now, scenario)].compactMap(\.self).joined(separator: "\n\n")
        }
    }
}
