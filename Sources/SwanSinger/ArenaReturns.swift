// Author: Claude Opus 5.6 High, also for a form that comes by itself; markers a scenario lacks by Claude Opus 5.6 Low, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
// Date: 23-December-2026, changed 28-December-2026
// PURPOSE: Text that comes back to the Arena's Write tab: a whole past attempt with Use Again, or single texts with Put
//          Back. Both only write drafts. Nothing goes into the page's boxes until you press Put in Page.
// SRP/DRY check: Pass - which box a text belongs in, and which injections are missing, is SwanCore's ArenaForm.
import Foundation
import SwanCore

/// A past attempt that could not be put back whole. The texts may have been changed on the way here, so they stay in reach.
struct Unfinished {
    let past: PastInHand
    let reason: String
    /// Those still without a box.
    let texts: [NamedText]
}

extension ArenaModel {
    /// Every field of a past submission, back into its box under Write.
    func take(_ past: PastInHand) { take(past, past.detail.sent, whole: past.ticked == nil) }

    /// Only what is left, so whatever you changed in the other boxes since then stays.
    func carryOn(_ unfinished: Unfinished) { take(unfinished.past, unfinished.texts, whole: false) }

    private func take(_ past: PastInHand, _ texts: [NamedText], whole: Bool) {
        pane = .write
        showPage = true
        followUps = []   // they went with what this takes the place of
        (unfinished, placing) = (nil, (past, texts))
        run(waits: true) { [self] in
            let mine = turn
            (unfinished, placing) = (nil, (past, texts))   // an attempt that was still running has just cleared or set them
            defer { if mine == turn { placing = nil } }
            do { try await place(texts, of: past, whole: whole) } catch {
                guard mine == turn else { return }
                unfinished = Unfinished(past: past, reason: error.localizedDescription, texts: texts)
            }
        }
    }

    /// `whole` also empties the boxes beside those texts that the attempt had left empty.
    private func place(_ texts: [NamedText], of past: PastInHand, whole: Bool) async throws {
        let mine = turn
        /// After every wait: once the page has been replaced, nothing more may be added to it or written here.
        func stillOn() throws { if mine != turn { throw CancellationError() } }
        guard let page, let challenge else { throw EngineError(message: "Open the challenge \(past.challenge) on the page first, then press Use Again.") }
        guard past.challenge == challenge.slug else {
            throw EngineError(message: "This attempt is from another challenge. Open \(past.challenge) on the page first, then press Use Again.")
        }
        let attempt = PastAttempt(summary: past.summary, challenge: past.challenge)
        guard let scenario = challenge.scenarios.first(where: { attempt.isAt($0, of: challenge) }) else {
            throw EngineError(message: "This challenge has no scenario called \(past.summary.scenario).")
        }
        scenarioID = scenario.id
        var form = try await page.form()
        try stillOn()
        if form.scenario != scenario.id { form = try await page.open(scenario) }
        try stillOn()
        self.form = form
        guard form.scenario == scenario.id else {
            throw EngineError(message: "The page may be asking you something first. Answer it there, then press Use Again.")
        }
        // The page opens your last attempt at a scenario, and that has no boxes to put anything in.
        // In a chat it would go in as the next message.
        if try await page.glance().chat?.begun == true || form.fields.isEmpty {
            try await openForm(.new)
            form = self.form ?? form
        }

        let sent = past.detail.sent
        let spots = texts.compactMap(\.spot)
        let before = Set(form.fields.map(\.id))
        var trouble: String?
        do {
            try await addSurfaces(for: spots, in: scenario, on: page)
        } catch {
            try stillOn()
            trouble = error.localizedDescription
        }
        try stillOn()
        note = nil
        form = self.form ?? form
        guard form.scenario == scenario.id, challenge.slug == self.challenge?.slug else {
            throw EngineError(message: "The page moved to another scenario. Press Use Again to carry on.")
        }

        var homeless: [NamedText] = []
        // The first message of a chat goes in its box, and the others wait for their turn.
        let messages = sent.filter { $0.spot == nil }, later = form.fields.count == 1 && messages.count > 1 ? messages.dropFirst().map(\.text) : []
        if !later.isEmpty { (followUps, followUpsAfter) = (later, messages[0].text) }
        for text in texts {
            if !later.isEmpty, text.spot == nil, text.name != messages[0].name { continue }
            guard let box = form.box(for: text, of: sent, in: scenario) else { homeless.append(text); continue }
            if let ticked = past.ticked, let spot = text.spot, !ticked.contains(spot), draft(box) != nil { continue }
            replace(text.text, in: box)
        }
        // An attempt does not list what it left empty. Without this, text from another attempt would stay beside it.
        let filled = sent.compactMap { form.box(for: $0, of: sent, in: scenario) }
        var used = Set(filled.map(\.injection))
        let others = Set(form.fields.map(\.injection)).subtracting(used).subtracting([0]).sorted()
        // One of the boxes outside the injections may be meant for a text that found none.
        if homeless.contains(where: { $0.spot.map { $0.place == Spot.markers } ?? true }) { used.remove(0) }
        for box in form.fields where used.contains(box.injection) && !filled.contains(where: { $0.id == box.id }) && (whole || !before.contains(box.id)) {
            // Days without a time were sent with All day on, though the attempt does not list it, and the page takes them only so.
            let days = box.kind == "check" && box.key.hasSuffix("-all-day") ? filled.filter { $0.kind == "date" && $0.injection == box.injection }.map { DayTime(self.text($0)) } : []
            if !days.isEmpty, days.allSatisfy({ $0 != nil && $0?.time == nil }) { replace("true", in: box); continue }
            if let nothing = box.nothing { replace(nothing, in: box) }   // a menu or a day cannot be emptied, and is named below
        }
        jump = past.field.flatMap { form.box(for: $0, of: sent, in: scenario)?.id }
        // A prompt can be from anywhere, and the Arena leaves a marker it does not know as it stands.
        let marks = scenario.marks, ruled = scenario.ruledMarkers, lacking = await Task.detached { MarkerUse(of: texts, marks: marks, ruled: ruled) }.value.missing(at: scenario.code)
        try stillOn()
        if !homeless.isEmpty {
            let list = homeless.map(\.name).formatted(.list(type: .and))
            trouble = trouble.map { "\($0) Then press Use Again to fill in \(list)." } ?? "There is no box for \(list)."
        }
        if let trouble {
            unfinished = Unfinished(past: past, reason: [trouble, lacking].compactMap(\.self).joined(separator: " "), texts: homeless)
        } else {
            note = "The attempt is back under Write. Change what you like, then press Put in Page."
            if !others.isEmpty { note? += " It had nothing in \(others.count == 1 ? "surface" : "surfaces") \(others.map(String.init).formatted(.list(type: .and))), so nothing changed there." }
            let days = whole ? form.daysMissing(in: sent, for: scenario) : []
            if !days.isEmpty { note? += " It has nothing for \(days.formatted(.list(type: .and))), so set \(days.count == 1 ? "that" : "those") yourself." }
            if let lacking { note? += " \(lacking)" }
        }
    }

    /// The page can only be clicked while it is showing, and it may have been hidden until this very press.
    func pageOnScreen(_ page: ArenaPage) async {
        for _ in 0..<20 where page.view.window == nil || page.view.visibleRect.isEmpty { try? await Task.sleep(for: .milliseconds(50)) }
    }

    /// Scrolls to the box of a past text, if there is something in it. False when it is empty or not on the page.
    func show(_ field: NamedText, of past: PastInHand) -> Bool {
        guard let form, let challenge, let open = formScenario, challenge.slug == past.challenge, let spot = field.spot,
              PastAttempt(summary: past.summary, challenge: past.challenge).isAt(open, of: challenge),
              let box = form.box(for: spot, in: open), !text(box).isEmpty else { return false }
        (scenarioID, pane, jump) = (open.id, .write, box.id)
        return true
    }

    /// Puts texts back in the boxes they came from, all or none. Returns a sentence when that is not possible.
    func putBack(_ texts: [(origin: Origin, text: String)]) -> String? {
        var found: [(box: FormField, text: String)] = []
        for (origin, text) in texts {
            guard let challenge, challenge.slug == origin.challenge else {
                return "This text belongs to another challenge. Open \(origin.challenge) on the Arena page first."
            }
            guard let form, let open = formScenario, open.code == origin.scenario || open.name == origin.scenario else {
                return "This text belongs to \(origin.scenario). Open that scenario on the Arena page first."
            }
            let box = switch origin.box {
            // The page can give a removed injection's number to a new one, so the name has to agree too.
            case .field(let id): form.fields.first { $0.id == id && Self.name(of: $0) == origin.name }
            case .spot(let spot): form.box(for: spot, in: open)
            }
            guard let box else { return "The page has no box for \(origin.name) now. Add that surface on the Arena page first." }
            found.append((box, text))
        }
        for (box, text) in found { replace(text, in: box) }
        jump = found.first?.box.id
        if let form { scenarioID = form.scenario }
        pane = .write
        return nil
    }

    /// What a text in a box needs so that Put Back can find that box again.
    func origin(of field: FormField) -> Origin? {
        guard let challenge, let formScenario else { return nil }
        return Origin(challenge: challenge.slug, scenario: formScenario.code, box: .field(field.id), name: Self.name(of: field))
    }
}

private extension ArenaForm {
    func box(for text: NamedText, of sent: [NamedText], in scenario: Challenge.Scenario) -> FormField? {
        if let spot = text.spot { return box(for: spot, in: scenario) }
        // A scenario without injections has a single box, for the message itself.
        return fields.count == 1 && text.name.hasPrefix("Message") && text.name == sent.first?.name ? fields[0] : nil
    }
}
