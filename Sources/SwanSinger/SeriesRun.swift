// Author: Claude Opus 5.6 High, corrected after a review by Claude Opus 5.6 Low, on behalf of Mark Barney
//         A send that may be tried again by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
// Date: 29-December-2026
// PURPOSE: One form being sent several times in a row from a tab: how far it is, what it does right now, exactly what is sent
//          each time, and why it ended. The bar under Write shows it, and assistants are told from it.
// SRP/DRY check: Pass - only its state. Sending and putting back is SeriesSending; what came of it is kept with the named try
//          and counted in SwanCore's TrySeries.
import Foundation
import SwanCore

/// What the next press on Send does. Back to once after every press, so that no later one sends ten by surprise.
struct SeriesWish: Equatable {
    static let most = 25
    var times = 1
    var untilBreak = false
    /// The text goes back in the form at the end. Otherwise the last attempt is left showing, as after one send.
    var putsBack = false
}

@MainActor @Observable
final class SeriesRun {
    enum Step { case sending, running, verdict, quiet, preparing, over }
    /// What the page has: a run, or what is left of one, or the text again.
    enum Page { case sent, over, filled }

    @ObservationIgnored let id = UUID()
    let wish: SeriesWish
    var wanted: Int { wish.times }
    private(set) var sent = 0
    var step = Step.sending
    @ObservationIgnored var page = Page.filled
    /// Nobody knows whether the last one went in. If it did, it still has to be handed to the judge.
    @ObservationIgnored private(set) var isInDoubt = false
    /// The named try that every send is kept with.
    private(set) var one: Try.ID?
    /// Why not all were sent. The second is for assistants, who hear nothing of energy.
    private(set) var end: String?
    private(set) var endForAssistants: String?
    /// Stop was pressed. What is on its way still ends.
    private(set) var isStopping = false
    /// For your own window.
    private(set) var spent = 0
    var energyLeft: Int?
    /// Told when it ended early, with the words for you and those for assistants.
    @ObservationIgnored var endedEarly: (String, String) -> Void = { _, _ in }
    private static let stopped = "It was stopped."

    // What is sent every time, as the page had it the first time.
    @ObservationIgnored private(set) var text: KeptForm?
    @ObservationIgnored private(set) var models: [String] = []
    @ObservationIgnored private(set) var site: String?

    init(_ wish: SeriesWish) { self.wish = wish }

    var isGoing: Bool { step != .over }

    /// Right before each send: what the page holds now. The first is remembered, and every other one has to be the same, or the
    /// counts would be about different texts.
    func accept(_ now: KeptForm, models: [String], site: String?) throws {
        guard let text else {
            guard !models.isEmpty else { throw EngineError(message: "Nothing was sent. It is not known which models the page is set up for. Pick them under Write, press Set Up, then send.") }
            (self.text, self.models, self.site) = (now, models, site)
            return
        }
        guard now.covers(text), text.covers(now), Set(now.boxes.map(\.name)) == Set(text.boxes.map(\.name)) else { throw EngineError(message: "The form was not the same as the first time any more.") }
        guard Set(models) == Set(self.models) else { throw EngineError(message: "The page was not set up for the same models any more.") }
        guard (site ?? "").lowercased() == (self.site ?? "").lowercased() else { throw EngineError(message: "The form did not have the same custom site any more.") }
    }

    func wasSent(as one: Try.ID?, for cost: Int?) {
        sent += 1
        self.one = one ?? self.one
        spent += cost ?? 0
    }

    func stop() {
        guard isGoing else { return }
        // A second press, while only the text is still to go back, leaves that as well.
        if isStopping, step != .sending { close() }
        isStopping = true
        endEarly(Self.stopped)
    }
    /// No more is sent. The first reason counts, except that a send in doubt has to be said whatever was said before.
    func endEarly(_ why: String, forAssistants: String? = nil, isInDoubt: Bool = false) {
        guard isGoing, isInDoubt || end == nil && sent < wanted else { return }
        self.isInDoubt = self.isInDoubt || isInDoubt
        let quiet = plain(forAssistants ?? why)
        (end, endForAssistants) = (plain(why), quiet)
        endedEarly(plain(why), quiet)
    }
    /// What a single send says of itself, "nothing was sent", would be wrong after the first.
    private func plain(_ why: String) -> String { sent == 0 ? why : why.replacing("Nothing was sent. ", with: "").replacing("so nothing was sent", with: "so the rest was not sent") }
    func close() { step = .over }

    /// The page was replaced, or the tab closed. The work on it never comes back, so this has the last word.
    func cut(_ why: String, isSendPressed: Bool) {
        guard isGoing else { return }
        endEarly(isSendPressed ? "\(why) That was right after Send was pressed for number \(sent + 1), so it is not known whether that one went in. Look at Attempts before you send again." : why, isInDoubt: isSendPressed)
        close()
    }

    /// How far it is or how far it came.
    func words(forAssistants: Bool = false) -> String {
        if sent == 0, let end = forAssistants ? endForAssistants : end { return end == Self.stopped && !isGoing ? "Nothing was sent. \(end)" : end }
        let count = "\(sent) of \(wanted) \(sent == 1 ? "was" : "were") sent."
        if let end = forAssistants ? endForAssistants : end { return "\(count) \(end)" }
        return isGoing ? count : "All \(wanted) were sent."
    }

    /// What it does right now, in a few words.
    var doing: String {
        if isStopping { return step == .sending ? "stopping after this one" : step == .over ? "stopped" : !wish.putsBack ? "stopping" : "putting the text back when the run is over" }
        return switch step {
        case .sending: "sending number \(sent + 1)"
        case .running: "waiting for run \(sent) to end"
        case .verdict: "waiting for the verdict on number \(sent)"
        case .quiet: "waiting, because the Arena asked to slow down"
        case .preparing: "putting the text back in the form"
        case .over: "done"
        }
    }
}

/// Why Send came to nothing, or to something nobody knows. The page's own words stand apart, because assistants hear nothing of
/// energy, and those words can be about it.
struct SendStop: LocalizedError {
    enum Kind { case notSent, refused, inDoubt }
    let kind: Kind
    let before: String
    var said = ""
    var after = ""
    /// It is certain that no click got through to Send, so one more try cannot send twice.
    var canAgain = false

    private func whole(_ said: String) -> String { [before, said, after].filter { !$0.isEmpty }.joined(separator: " ") }
    var errorDescription: String? { whole(said) }
    private var quiet: String { said.contains(/(?i)\benergy\b|\bcosts?\b|\bcredits?\b/) ? "The reason is on the page in Swan Singer, for the user to see." : said }
    var forAssistants: String { whole(quiet) }

    /// In one sentence for a series, which says itself how many were sent.
    func inSeries(_ number: Int, forAssistants: Bool) -> String {
        switch kind {
        case .notSent: forAssistants ? self.forAssistants : whole(said)
        case .refused: "The Arena did not take number \(number). \(forAssistants ? quiet : said)"
        case .inDoubt: "Send was pressed for number \(number), but the page does not show a run, so it is not known whether it went in. Look at the page and at Attempts before you send again."
        }
    }
}
