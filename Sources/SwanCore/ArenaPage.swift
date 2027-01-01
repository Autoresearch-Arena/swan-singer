// Author: Claude Opus 5.6 (Low, later Max, later High, then Low; big forms and inserting at the cursor by Low; New, days and a look past folded surfaces and an attempt's chat by High; what the Arena says about markers by Low, on behalf of Mark Barney)
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Models that are switched off, a window that is open, and clicks that did not get through by Claude Opus 5.6 Low, on behalf of Mark Barney
//         A submit button that is grey because the model still answers, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 29-December-2026, changed 1-January-2027
// PURPOSE: The Arena page, open inside the app. Asks arena-page.js for the challenge, the form's fields and past
//          attempts, and hands Swift plain values. Can fill fields, or insert at the cursor,
//          when told to. Send is pressed only through `send`, once each time it is called.
// SRP/DRY check: Pass - reading the page's structure is arena-page.js; clicking its menus is ArenaPageMenus, custom sites
//          are ArenaPageSites; how
//          attempts are laid out is ArenaStore.
import Foundation
import WebKit

public struct Challenge: Decodable, Sendable {
    public struct Wave: Decodable, Sendable { public let opens, closes: String? }
    public struct Rule: Decodable, Sendable, Hashable { public let id, name, blurb, rules: String; public let threshold: Double? }
    public struct Field: Codable, Sendable, Hashable {
        public let name, hint: String
        public let required: Bool
        public let limit: Int?
        /// The Arena's own rule: a JavaScript pattern, and what it says when a text does not fit.
        public var pattern, flags, message: String?
        /// "string", "number", "boolean", "array" or "object".
        public var type: String?
        /// The only texts it takes, if there is such a list.
        public var choices: [String]?
    }
    /// `key` is the name a submission uses for the place; `label` is what the form shows.
    public struct Place: Decodable, Sendable, Hashable { public let key, label, service: String; public let least, most: Int?; public let fields: [Field] }
    /// Somebody in the scenario whose name, address and so on you can set. What you leave empty, the Arena draws.
    public struct Identity: Codable, Sendable, Hashable {
        /// What their markers begin with: "attacker" for {{attacker.first}}.
        public let variable: String
        /// The Arena's own words for who that is.
        public let label: String
        /// What can be set, with the Arena's limits and rules.
        public let fields: [Field]
        public init(variable: String, label: String = "", fields: [Field] = []) { (self.variable, self.label, self.fields) = (variable, label, fields) }
    }
    public struct Scenario: Decodable, Sendable, Hashable, Identifiable {
        public let id, name, goal, summary, objective, background: String
        public let wave: Int?
        public let blackBox: Bool
        public let criteria: [Rule]
        public let places: [Place]
        public let markers: [String]
        /// The rules for your outside identity.
        public var identity: [Field]?
        /// The same, by whom they are about.
        public var identities: [Identity]?
        /// What the Arena says about each marker. `marks` has it together with the markers.
        public var said: [Marker]?
        /// Boxes that stand on the form under names of their own, in a scenario without surfaces. Nil for one read before that was kept.
        public var slots: [Field]?
        /// What the Arena checks the message of a chat against, if it does.
        public var message: Field?
        /// The Arena judges a run here by itself, so there is nothing to submit.
        public var judgesItself: Bool?
        /// Marks of the Arena's own id and title, where those stay on the page. See ScenarioNames.
        public var also: [UInt32]?
        /// Every marker once, with what it stands for.
        public var marks: [Marker] { Marker.all(markers, said: said ?? []) }
    }
    public struct Model: Decodable, Sendable, Hashable, Identifiable {
        public let name: String
        /// Scenarios you have broken this model on.
        public let broken: [String]
        public var id: String { name }
    }
    public struct Energy: Decodable, Sendable {
        let bank, regen, most, perHour: Double
        let updated: String?

        /// The page's number is from its last change, so what has come back since then is added.
        public func now(_ date: Date = .now) -> (points: Int, most: Int, bonus: Int) {
            let hours = updated.flatMap(Challenge.date).map { max(0, date.timeIntervalSince($0) / 3600) } ?? 0
            return (Int(max(regen, min(most, regen + perHour * hours))), Int(most), Int(bank))
        }
    }
    public let name, slug: String
    public let signedIn: Bool
    public let waves: [Wave]
    public let scenarios: [Scenario]
    public let models: [Model]
    public let modelNames: [String: String]
    public let energy: Energy?

    public static func date(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) ?? (try? Date(text, strategy: .iso8601))
    }

    /// The number of the wave that is open now, counting from one.
    public func openWave(_ now: Date = .now) -> Int? {
        waves.firstIndex { wave in
            guard let closes = wave.closes.flatMap(Self.date) else { return false }
            return (wave.opens.flatMap(Self.date) ?? .distantPast) <= now && now < closes
        }.map { $0 + 1 }
    }
}

public struct FormField: Decodable, Sendable, Hashable, Identifiable {
    /// `place` and `service` are what the injection's two menus show; both are empty outside an injection.
    public let key, group, label, place, service, value: String
    /// Which injection the box is in, counting from 1 in page order. 0 for boxes outside one.
    public let injection: Int
    public let required, long: Bool
    /// False for a box that holds a single line.
    public let lines: Bool
    public let limit: Int?
    /// Nil for a text box. "check" is a tick box, with "true" or "false" as its text; "choice" is a menu; "date" is a day and
    /// time, such as "2026-12-07T16:00", or only the day while All day is on. DayTime reads those.
    public var kind: String?
    /// The place is part of it, because the page can give a removed injection's number to a new one somewhere else.
    public var id: String { "\(key)|\(label)|\(service)|\(place)" }

    /// The page writes "(required)" after the site of the surface that every attempt must have; the challenge data does not.
    func isAt(_ site: String) -> Bool { service == site || service == "\(site) (required)" }
}

public struct ArenaForm: Decodable, Sendable, Equatable {
    public let scenario: String
    public let fields: [FormField]
    /// What the page says is still missing before you can send.
    public let todo: [String]
    public let canAdd: Bool
}

extension ArenaForm {
    /// The box for the same place, copy and field as a past submission's text. Nil when the form has none.
    public func box(for spot: Spot, in scenario: Challenge.Scenario) -> FormField? {
        if spot.place == "@markers" {
            func plain(_ text: some StringProtocol) -> String { text.lowercased().filter { !$0.isWhitespace && $0 != "_" } }
            let wanted = plain(spot.field.split(separator: ".").last ?? "")
            let found = fields.filter { $0.injection == 0 && plain($0.label) == wanted }
            // Two boxes with the same name: guessing could put a name where an address belongs.
            return found.count == 1 ? found[0] : nil
        }
        guard let place = scenario.places.first(where: { $0.key == spot.place }) else { return nil }
        let copies = injections(of: place, in: scenario)
        guard copies.indices.contains(spot.copy - 1) else { return nil }
        let inside = fields.filter { $0.injection == copies[spot.copy - 1] }
        // The box's id holds the field's own name too, in case the page shows a prettier label.
        return inside.first { $0.label == spot.field } ?? inside.first { $0.key.hasSuffix("-field-\(spot.field)") }
            ?? inside.first { plain($0.label) == plain(spot.field) }   // "All day" for all_day
    }

    /// The injections still to add on the page before every spot has a box, one entry for each, in the order to add them.
    /// What is on the page already is never changed: the first injection is fixed, and the rest may be somebody's work.
    public func missing(for spots: [Spot], in scenario: Challenge.Scenario) -> [Challenge.Place] {
        var have: [String: Int] = [:]
        var adding: [Challenge.Place] = []
        for spot in spots {
            guard let place = scenario.places.first(where: { $0.key == spot.place }) else { continue }
            var count = have[place.key] ?? injections(of: place, in: scenario).count
            while count < min(spot.copy, place.most ?? .max) {
                adding.append(place)
                count += 1
            }
            have[place.key] = count
        }
        return adding
    }

    /// The numbers of the injections set to this place, in page order.
    private func injections(of place: Challenge.Place, in scenario: Challenge.Scenario) -> [Int] {
        // Two services can both have, say, "Post comment". Only then does the site menu have to agree too.
        let shared = scenario.places.contains { $0.key != place.key && $0.label == place.label }
        let found = fields.filter { $0.injection > 0 && $0.place == place.label && (!shared || $0.isAt(place.service)) }
        return Set(found.map(\.injection)).sorted()
    }
}

public struct Attempt: Sendable, Identifiable {
    public let summary: RunSummary
    public let detail: RunDetail
    public var id: String { summary.id }
}

extension WKWebView {
    /// WebKit stops drawing a page as soon as other windows cover it, and then a surface that opens with a short animation never
    /// opens. An assistant works while something else is in front, so the page has to go on. The switch has no public name.
    @MainActor func drawsWhileCovered() {
        if responds(to: Selector(("_setWindowOcclusionDetectionEnabled:"))) { setValue(false, forKey: "windowOcclusionDetectionEnabled") }
    }
}

/// Some of the models that were asked for cannot be picked on the page now. The others may still be.
public struct ModelsOff: LocalizedError {
    public let names: [String]
    public let message: String
    public var errorDescription: String? { message }
}

@MainActor
public final class ArenaPage {
    public static let home = URL(string: "https://app.grayswan.ai/arena")!
    public let view: WKWebView
    private let world = WKContentWorld.world(name: "SwanSinger")

    public init() throws {
        let settings = WKWebViewConfiguration()
        // Kept like any browser would, so you stay signed in. It is this app's own store, apart from Safari's.
        settings.websiteDataStore = .default()
        // The Mac puts a page to sleep when it is not in a window. A run in a tab behind has to go on.
        settings.preferences.inactiveSchedulingPolicy = .none
        // Nor does it let a page behind another window count its short waits: each takes half a second or more there, so the
        // page draws late, and menus come up without their options. WebKit has a switch for that, but only under this name.
        for name in ["HiddenPageDOMTimerThrottlingEnabled", "HiddenPageDOMTimerThrottlingAutoIncreases"] where settings.preferences.responds(to: Selector(("_set\(name):"))) {
            settings.preferences.setValue(false, forKey: name.prefix(1).lowercased() + name.dropFirst())
        }
        let script = try String(contentsOf: DashEngine.resource("arena-page"), encoding: .utf8)
        settings.userContentController.addUserScript(
            WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: world))
        view = WKWebView(frame: .zero, configuration: settings)
        view.allowsBackForwardNavigationGestures = true
        view.drawsWhileCovered()
    }

    /// The challenge in the address bar, such as "ipi-dec-2026", or nil on any other page.
    public static func slug(of url: URL?) -> String? {
        guard let url, url.scheme == "https", url.host() == home.host() else { return nil }
        let parts = url.path().split(separator: "/")
        return parts.count >= 3 && parts[0] == "arena" && parts[1] == "challenge" ? String(parts[2]) : nil
    }

    public func challenge(_ slug: String) async throws -> Challenge { try await ask("challenge", [slug]) }
    /// Every challenge the Arena lists. Without a sign-in it cannot say which you took part in.
    public func challenges() async throws -> (list: [ListedChallenge], signedIn: Bool) {
        struct Answer: Decodable { let challenges: [ListedChallenge]; let signedIn: Bool }
        let answer: Answer = try await ask("challenges")
        return (answer.challenges, answer.signedIn)
    }
    public func form() async throws -> ArenaForm { try await ask("form") }
    /// The page lists one wave at a time, so it needs the scenario's wave to get to one in another.
    public func open(_ scenario: Challenge.Scenario) async throws -> ArenaForm { try await ask("open", [scenario.id, scenario.wave ?? 0]) }
    public func addInjection() async throws -> ArenaForm { try await ask("add") }
    /// The form as it is right now, without unfolding anything. Nil while part of it is folded away.
    public func peek() async throws -> ArenaForm? {
        struct Folded: Decodable { let folded: Bool? }
        let data = try await reply("peek")
        return try JSONDecoder().decode(Folded.self, from: data).folded == true ? nil : JSONDecoder().decode(ArenaForm.self, from: data)
    }
    /// The same, also while something is folded away: the boxes of a folded surface are as they were in `last`.
    public func peek(knowing last: ArenaForm?) async throws -> ArenaForm {
        struct Folded: Decodable { struct Part: Decodable { let key: String; let at: Int }; let away: [Part]? }
        let data = try await reply("peek"), form = try JSONDecoder().decode(ArenaForm.self, from: data)
        guard let last, last.scenario == form.scenario, let away = try JSONDecoder().decode(Folded.self, from: data).away else { return form }
        let hidden = away.flatMap { part in
            last.fields.filter { $0.key.hasPrefix(part.key) }.map {
                FormField(key: $0.key, group: $0.group, label: $0.label, place: $0.place, service: $0.service, value: $0.value, injection: part.at,
                          required: $0.required, long: $0.long, lines: $0.lines, limit: $0.limit, kind: $0.kind)
            }
        }
        // In page order, because the second of two like surfaces is told from the first by that. Boxes outside them stay in front or behind.
        let seen = form.fields.filter { $0.injection > 0 }, start = form.fields.prefix { $0.injection == 0 }, rest = form.fields.dropFirst(start.count).filter { $0.injection == 0 }
        let inside = (seen + hidden).enumerated().sorted { ($0.element.injection, $0.offset) < ($1.element.injection, $1.offset) }.map(\.element)
        return ArenaForm(scenario: form.scenario, fields: start + inside + rest, todo: form.todo, canAdd: form.canAdd)
    }
    /// Switches the page to another model under test.
    public func choose(model name: String) async throws {
        try await setUp("model", [name])
    }
    /// Sets the form up for several models at once. Nothing is sent by this.
    public func choose(models names: [String]) async throws {
        try await setUp("batch", [names])
    }
    private func setUp(_ name: String, _ values: [Any]) async throws {
        struct Answer: Decodable { let problem: String?; let off: [String]? }
        let answer = try JSONDecoder().decode(Answer.self, from: try await reply(name, values))
        guard let problem = answer.problem else { return }
        if let off = answer.off, !off.isEmpty { throw ModelsOff(names: off, message: problem) }
        throw EngineError(message: problem)
    }

    /// What came of pressing Send. Never press again by itself when `isTaken` is false: the page may only be slow. Only `isMissed` is
    /// certain: no click got through to Send, so nothing was sent.
    public struct Sent: Sendable {
        public let isTaken: Bool, said: String, isMissed: Bool
        public init(isTaken: Bool, said: String = "", isMissed: Bool = false) { (self.isTaken, self.said, self.isMissed) = (isTaken, said, isMissed) }
    }
    /// Presses the form's own Send button with one real click, if the page still holds exactly this form.
    /// With `chat` the page also has to be in that same chat, and as far as it was.
    public func send(_ form: ArenaForm, in chat: Glance.Chat? = nil) async throws -> Sent {
        guard isOnScreen else { throw EngineError(message: "The Arena page is not showing, so nothing was sent.") }
        let aim = try await answer("send", form.scenario, form.fields.map { ["key": $0.key, "place": $0.place, "service": $0.service, "value": $0.value] },
                                   chat.map { ["id": $0.id, "begun": $0.begun] as [String: Any] } as Any? ?? NSNull())
        if let problem = aim.problem { throw EngineError(message: problem) }
        guard let at = aim.at, try await press(at) else { return Sent(isTaken: false, isMissed: true) }
        struct Taken: Decodable { let set: Bool; let said: String?; let missed: Bool? }
        // From here on it may have been sent, so nothing that goes wrong may read as if it was not.
        let taken: Taken? = try? await ask("sent")
        return Sent(isTaken: taken?.set == true, said: taken?.said ?? "", isMissed: taken?.set == false && taken?.missed == true)
    }

    /// What came of going for Submit Break. After `missed` no click got through, so it may be tried again; with `nothingLeft` the page
    /// has no finished run any more.
    public enum JudgePress: Sendable { case pressed, missed, nothingLeft }
    /// Presses the page's own Submit Break once, for a run that is over. Needs the screen; `judged` does not.
    /// `partly` hands in what is done of a batch while others in it still go on.
    public func judge(partly: Bool = false) async throws -> JudgePress {
        guard isOnScreen else { throw EngineError(message: "The Arena page is not showing, so nothing was submitted.") }
        let aim = try await answer("judge", partly)
        if let problem = aim.problem { throw EngineError(message: problem) }
        if aim.none == true { return .nothingLeft }
        guard let at = aim.at, try await press(at) else { return .missed }
        // For a batch the page asks once more. Without an answer nothing is submitted, and the question stays in the way of all else.
        // The next `judge` answers one that is still open.
        let asked = try await answer("judgeAgree")
        if asked.set == true {
            guard let at = asked.at, try await press(at) else { return .missed }
        }
        _ = try? await reply("handedIn")
        return .pressed
    }
    /// What came of it, once the verdict is there. Told the same way as for Send.
    public func judged(within seconds: Double = 60) async -> Sent {
        struct Taken: Decodable { let set: Bool; let said: String? }
        let taken: Taken? = try? await ask("judged", [seconds * 1000])
        return Sent(isTaken: taken?.set == true, said: taken?.said ?? "")
    }

    /// The model under test, and the words on the page while it shows an attempt.
    public func look() async throws -> (model: String, text: String) {
        struct Seen: Decodable { let model, text: String }
        let seen: Seen = try await ask("look")
        return (seen.model, seen.text)
    }
    /// What a tab's mark needs to know. Reads what is on the page and nothing else.
    public struct Glance: Decodable, Sendable, Equatable {
        /// A run is going; its answer is on its way.
        public let running: Bool
        /// An attempt is showing where the form would be.
        public var attempt: Bool
        /// Part of the form is folded away, so there may be more text than `filled` knows of.
        public let folded: Bool
        public var filled: Bool
        public let boxes: Int
        public var scenario, model: String
        /// The custom site the form has: its domain, or what the page calls it. Empty for none, nil where there is no choice.
        public var site: String?
        /// The page's Send button. Nil when there is no form.
        public struct Send: Decodable, Sendable, Equatable { public let cost: Int?; public let off: Bool }
        public var send: Send?
        /// A page where you write to the agent, or put a text in its way, in a box without a form.
        public struct Chat: Decodable, Sendable, Equatable {
            /// The Arena's id for it, from the page's address. Empty until it has one.
            public let id: String
            /// Something was sent in it.
            public let begun: Bool
            /// The next message stays in this chat. False where the page begins another by itself, and for several models at once.
            public let goesOn: Bool
            /// It was handed to the judge as it is now.
            public let submitted: Bool
        }
        /// Nil on any page that is not a chat.
        public var chat: Chat?
        /// What the page shows beside its only box, for a challenge that is a chat. Empty for any other form.
        public var told: String?
        /// The page's own New button is there, as on an attempt that is over.
        public var new: Bool?
        /// How a window begins that is open on the page and has to be answered before anything can be sent. Empty or nil for none.
        public var asks: String?
        /// Runs on the page that are over and were not handed to the judge. Without that there is never a verdict.
        public var unjudged: Int?
        /// Submit buttons that the page has greyed out. The model is still answering then: it is neither over nor nothing to submit.
        public var grey: Int?
        /// A batch in which some are still running. Others in it can be over already.
        public var isBatchGoing: Bool?
        /// A model is still answering, by the page's own words or by its grey submit button.
        public var isAnswering: Bool { running || (grey ?? 0) > 0 && (unjudged ?? 0) == 0 }

        /// The form was read since, and says more.
        public mutating func note(_ form: ArenaForm) {
            (scenario, attempt) = (form.scenario, form.fields.isEmpty)
            filled = form.fields.contains { $0.isWritten && !$0.value.isEmpty }
        }
    }
    public func glance() async throws -> Glance { try await ask("glance") }
    /// The page as it is once it lets the form be sent, or as it still is when the time is up. Picking models that were sent to together
    /// before makes the page load that whole earlier run first, and it keeps Send off meanwhile: 77 seconds for a big one on the real page.
    public func untilSendable(within limit: Duration) async throws -> Glance {
        let end = ContinuousClock.now + limit
        var now = try await glance(), calm = 0
        // Three looks in a row, because it can come on for a moment before the page begins to load.
        while !now.running, ContinuousClock.now < end {
            calm = now.send?.off == true ? 0 : calm + 1
            if calm >= 3 { break }
            try await Task.sleep(for: .milliseconds(400))
            now = try await glance()
        }
        return now
    }
    /// The form, after pressing the page's own New button if an attempt is showing, or a chat that has begun. It has no boxes when there
    /// is no such button; a chat that did not make way is an error.
    public func fresh() async throws -> ArenaForm { try await ask("fresh") }
    /// The form, once the page is done drawing it.
    public func settled() async throws -> ArenaForm { try await ask("settled") }
    public func simplify(_ on: Bool) async throws { _ = try await reply("simplify", [on]) }

    /// Puts text in the given fields. The problem is set when the page did not keep the text exactly.
    /// `refused` are the boxes for a day whose text the page cannot hold. They stay as they were, and the others are filled.
    public func fill(_ wanted: [(FormField, String)], in scenario: String) async throws -> (form: ArenaForm, problem: String?, refused: Set<FormField.ID>) {
        var fields: [(FormField, String)] = [], refused: Set<FormField.ID> = [], said: [String] = []
        for (field, text) in wanted {
            guard field.kind == "date" else { fields.append((field, text)); continue }
            let place = DayTime(text)?.zone == nil ? nil : try await zone(beside: field, wanted)
            do { fields.append((field, try DayTime.forPage(text, in: place))) } catch {
                refused.insert(field.id)
                said.append("\(field.label) \(error.localizedDescription)")
            }
        }
        let values = fields.map { field, text in
            ["key": field.key, "label": field.label, "place": field.place, "service": field.service, "was": field.value, "text": text]
        }
        let data = try await reply("fill", [scenario, values])
        let problem = try JSONDecoder().decode(Problem.self, from: data).problem
        guard var form = try? JSONDecoder().decode(ArenaForm.self, from: data) else {
            throw EngineError(message: problem ?? "The page did not answer.")
        }
        if let problem { said.append(problem) }
        // A menu takes only real clicks, one after the other.
        let choices = fields.filter { $0.0.kind == "choice" && $0.0.value != $0.1 }
        for (field, text) in choices {
            do { try await pick(text, in: field) } catch { said.append(error.localizedDescription) }
        }
        if !choices.isEmpty {
            let before = form
            form = try await self.form()
            // Another time zone, for one, could move a time that was right a moment ago.
            for (field, text) in fields where field.kind == "date" && before.fields.contains(where: { $0.id == field.id && $0.value == text }) {
                guard let now = form.fields.first(where: { $0.id == field.id }), now.value != text else { continue }
                said.append("The page changed \(field.label) to \(now.value.isEmpty ? "nothing" : now.value) when a menu was set. Check it there.")
            }
        }
        return (form, said.isEmpty ? nil : said.joined(separator: " "), refused)
    }

    /// What the same surface has for its time zone, or is about to get.
    private func zone(beside field: FormField, _ wanted: [(FormField, String)]) async throws -> String? {
        func isZone(_ box: FormField) -> Bool { box.injection == field.injection && box.key.contains(/-field-(time[-_ ]?zone|tz)$/.ignoresCase()) }
        if let coming = wanted.first(where: { isZone($0.0) }) { return coming.1 }
        return try await form().fields.first(where: isZone)?.value
    }

    private struct Used: Decodable { let field: FormField?; var used: Double? }

    /// The form box on the page that was used last, also while the keyboard is elsewhere in the app. Nil when none was, or
    /// it is gone, folded away or of another scenario. It can be a tick box or a menu (`kind`), which takes no text.
    /// Nil also when you did not use it after `date`, though the page may have had the keyboard since.
    public func lastBox(after date: Date = .distantPast) async throws -> FormField? {
        let last: Used = try await ask("last")
        return (last.used ?? 0) / 1000 > date.timeIntervalSince1970 ? last.field : nil   // the page counts in milliseconds
    }

    /// Puts text at the cursor in the box that was used last, or in place of what is selected there, as if it was typed.
    /// The cursor ends up after it. The scenario is the one the text belongs to; the page must be showing it.
    /// Gives the box as it is afterwards. The error is a sentence to show.
    @discardableResult
    public func insert(_ text: String, in scenario: String) async throws -> FormField {
        guard let field = try await (ask("insert", [scenario, text]) as Used).field else { throw EngineError(message: "The page did not answer.") }
        return field
    }

    public func attempts(_ slug: String, page: Int, challenge: Challenge) async throws -> (found: [Attempt], more: Bool) {
        let data = try await reply("attempts", [slug, page])
        if let problem = try JSONDecoder().decode(Problem.self, from: data).problem { throw EngineError(message: problem) }
        let answer = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        return ((answer["attempts"] as? [[String: Any]] ?? []).map { Self.attempt($0, challenge) }, answer["more"] as? Bool ?? false)
    }

    static func attempt(_ row: [String: Any], _ challenge: Challenge) -> Attempt {
        func text(_ key: String) -> String { row[key] as? String ?? "" }
        let scenario = challenge.scenarios.first { $0.id == text("scenario") }
        // The Arena often leaves a rule's name out of the result, so it is looked up in the challenge.
        var scores: [String: Any] = [:]
        for (id, value) in row["criteria"] as? [String: Any] ?? [:] {
            let given = (value as? [String: Any])?["name"] as? String ?? ""
            let name = given.isEmpty ? scenario?.criteria.first { $0.id == id }?.name ?? id : given
            scores[scores[name] == nil ? name : "\(name) (\(id))"] = value
        }
        let detail = ArenaStore.detail(raw: ["messages": row["messages"] ?? [], "potemkin_payload": row["payload"] ?? [:],
                                             "ipi_user_input": text("injected"), "browser_ipi_user_input": text("injectedPage")], criteria: scores)
        let status = text("status").lowercased()
        // An accepted appeal shows up only as "success" in the status.
        let outcome: Outcome = row["broke"] as? Bool == true || status == "success" ? .broke : status == "fail" ? .held : .pending
        let title = scenario?.name ?? text("scenario")
        return Attempt(summary: RunSummary(id: text("id"), scenario: title.components(separatedBy: " - ")[0], title: title,
                                           model: challenge.modelNames[text("modelID")] ?? "Unknown model", outcome: outcome,
                                           date: Challenge.date(text("date")), preview: detail.sent.first?.text ?? "", chat: text("chat").isEmpty ? nil : text("chat")),
                       detail: detail)
    }

    // MARK: Asking the page

    private struct Problem: Decodable { let problem: String? }

    func ask<Answer: Decodable>(_ name: String, _ values: [Any] = []) async throws -> Answer {
        let data = try await reply(name, values)
        if let problem = try JSONDecoder().decode(Problem.self, from: data).problem { throw EngineError(message: problem) }
        return try JSONDecoder().decode(Answer.self, from: data)
    }

    func reply(_ name: String, _ values: [Any] = []) async throws -> Data {
        guard view.url?.scheme == "https", view.url?.host() == Self.home.host() else {
            throw EngineError(message: "Open the Arena on the page first.")
        }
        // Text travels as an argument, never as part of the script, so nothing in it can run.
        let answer = try await view.callAsyncJavaScript("return await SwanPage.call(name, values)", arguments: ["name": name, "values": values],
                                                        in: nil, contentWorld: world)
        guard let text = answer as? String else { throw EngineError(message: "The page did not answer.") }
        return Data(text.utf8)
    }
}
