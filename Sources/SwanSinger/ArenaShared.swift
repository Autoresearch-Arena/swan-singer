// Author: Claude Opus 5.6 Low, one place more by High, when attempts were read and which names stay by Low on behalf of Mark Barney
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
//         The way to the list of sent runs, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 27-December-2026, changed 1-January-2027
// PURPOSE: What the tabs on the Arena screen have in common. ArenaChallenge is what belongs to a challenge: its data and your
//          attempts, read from the Arena once however many tabs have it open. ArenaShared is what belongs to all tabs: how the
//          screen is laid out, whether the Arena asked to slow down, which names you left standing in your texts, and who wants
//          to hear of new attempts.
// SRP/DRY check: Pass - the list of tabs is ArenaTabs, what belongs to one page is ArenaModel. Nothing here asks the Arena.
import Foundation
import SwanCore
import WebKit

@MainActor @Observable
final class ArenaChallenge {
    /// Its short name, as in the page's address.
    let slug: String
    var challenge: Challenge?
    var attempts: [Attempt] = []
    var moreAttempts = true
    @ObservationIgnored var attemptPages = 0
    /// Set once the newest attempts have been asked for without a button, whatever the answer was.
    @ObservationIgnored var askedByItself = false
    /// When the newest attempts were last asked for with an answer.
    @ObservationIgnored var readAt = Date.distantPast

    /// The tab that is asking the Arena about this challenge right now.
    private struct Reader { weak var model: ArenaModel?; let turn: Int }
    @ObservationIgnored private var reader: Reader?

    init(_ slug: String) { self.slug = slug }

    /// Waits until no other tab is asking, then it is this one's turn. Without this, tabs that open together would all ask.
    func claim(for model: ArenaModel) async throws {
        let mine = model.turn
        // A tab whose page was replaced never gets its answer. Its turn has gone up then, so nobody waits for it.
        while let reader, let other = reader.model, other !== model, other.busy, other.turn == reader.turn { try await Task.sleep(for: .milliseconds(50)) }
        guard mine == model.turn else { throw CancellationError() }
        reader = Reader(model: model, turn: mine)
    }
    func release(_ model: ArenaModel) { if reader?.model === model { reader = nil } }
}

@MainActor @Observable
final class ArenaShared {
    /// Where tabs and unsent text are kept. The tests have one of their own.
    @ObservationIgnored let settings: UserDefaults
    /// Where the text in the pages' forms is kept. Nil keeps it nowhere, as in the tests and in pictures of a screen.
    @ObservationIgnored let forms: FormStore?
    var showPage = true
    var simple: Bool {
        didSet { settings.set(simple, forKey: "arenaSimple"); all.forEach { $0.hidePanels() } }
    }
    /// Names you left standing though a marker stands for them, by challenge and scenario. Kept between launches and for every tab: who
    /// tests a literal name uses it again in the next try, and is not to be asked each time.
    var namesLeft: [String: [String]] { didSet { if namesLeft != oldValue { settings.set(namesLeft, forKey: "arenaNamesLeft") } } }
    @ObservationIgnored let drawer: DrawerMemory
    /// The Arena said there were too many requests. Only a button asks it for anything again.
    @ObservationIgnored var slowed = false { didSet { if slowed { slowedAt = .now } } }
    @ObservationIgnored private(set) var slowedAt = Date.distantPast
    /// Told about every batch of attempts read from the page, with the challenge's short name, so they can be kept.
    @ObservationIgnored var learned: ([Attempt], String) -> Void = { _, _ in }
    /// Told when a tab's page has loaded something of the Arena, whether a challenge or not.
    @ObservationIgnored var arrived: () -> Void = {}
    /// Opens an address in a tab's page. The tests put a made-up page there instead.
    @ObservationIgnored var load: (WKWebView, URL) -> Void = { $0.load(URLRequest(url: $1)) }
    /// The tab each chat asked its last question in. Its answer fills that one, whichever is in front by then.
    @ObservationIgnored var asked: [UUID: UUID] = [:]
    /// Your strip of tabs, and the agents'.
    @ObservationIgnored weak var tabs: ArenaTabs?
    @ObservationIgnored weak var agents: ArenaTabs?
    /// Every run that was sent. Nil only outside of the app itself, as in some tests.
    @ObservationIgnored weak var runs: RunKeeper?
    /// Every tab there is, yours first.
    var all: [ArenaModel] { (tabs?.list ?? []) + (agents?.list ?? []) }
    /// How long the page may take to show a verdict, in seconds.
    @ObservationIgnored var verdictTime = 60.0
    /// How patient a tab is with a run of its own. The tests have less.
    @ObservationIgnored var pace = SeriesPace()

    /// Kept only while a tab has it open, so a challenge you left and come back to is read afresh, as ever.
    private struct Known { weak var it: ArenaChallenge? }
    @ObservationIgnored private var known: [String: Known] = [:]

    init(settings: UserDefaults = .standard, forms: FormStore? = nil) {
        (self.settings, self.forms) = (settings, forms)
        simple = settings.object(forKey: "arenaSimple") as? Bool ?? true
        namesLeft = settings.dictionary(forKey: "arenaNamesLeft") as? [String: [String]] ?? [:]
        drawer = DrawerMemory(settings: settings)
    }

    func challenge(_ slug: String) -> ArenaChallenge {
        if let there = known[slug]?.it { return there }
        let new = ArenaChallenge(slug)
        known[slug] = Known(it: new)
        return new
    }
}
