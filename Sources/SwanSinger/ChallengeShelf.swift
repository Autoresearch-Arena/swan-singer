// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Fetches the Arena's own list of challenges once a day, and the briefs of each challenge once, so that the tutorials and
//          everything else you can send to are in the Dossier without being opened first. For those you took part in it reads your
//          attempts too, so that the Library has them. It asks through a page of yours that is open and signed in, one thing at a time
//          with a pause between, and stops when the Arena asks to slow down. What you leave out is never asked for. The list is kept in
//          ~/Library/Application Support/Swan Singer/challenges.json.
// SRP/DRY check: Pass - reading is ArenaPage, the worlds are DossierModel's, attempts are kept by PastModel, the groups on the screen are
//          SwanCore's ChallengeList. A challenge that is open in a tab is ArenaModel's and is read there as ever.
import Foundation
import SwanCore

@MainActor @Observable
final class ChallengeShelf {
    private(set) var list: [ListedChallenge] = []
    /// Short names of those you do not want here.
    private(set) var leftOut: Set<String>
    /// The one whose briefs are being read, and how many there still are with it.
    private(set) var reading: (slug: String, left: Int)?
    private(set) var problem: String?

    private struct Kept: Codable { var list: [ListedChallenge] = []; var asked: Date?; var read: [String: Date] = [:] }
    @ObservationIgnored private var kept = Kept()
    @ObservationIgnored private var work: Task<Void, Never>?
    /// Picked in the list before its briefs were there, so it goes first.
    @ObservationIgnored private var wanted: String?
    /// Did not work since the app was opened. Only a click asks again.
    @ObservationIgnored private var missed: Set<String> = []
    @ObservationIgnored weak var desk: Desk?
    @ObservationIgnored private let settings: UserDefaults
    @ObservationIgnored private let file: URL
    /// False in tests and pictures, where nothing may go out by itself.
    @ObservationIgnored private let asks: Bool

    private static let pause = Duration.seconds(1)
    private static let day = 86_400.0
    /// As many attempts as this times fifty, of a challenge that has none here yet.
    private static let mostPages = 20

    init(settings: UserDefaults, asks: Bool, file: URL = .applicationSupportDirectory.appending(path: "Swan Singer/challenges.json")) {
        (self.settings, self.asks, self.file) = (settings, asks, file)
        leftOut = Set(settings.stringArray(forKey: "challengesLeftOut") ?? [])
        // Everything in it can be read again, so a file that cannot be read is simply replaced.
        kept = (try? JSONDecoder().decode(Kept.self, from: Data(contentsOf: file))) ?? Kept()
        list = kept.list
    }

    /// Those the list has and you left out, for bringing them back.
    var out: [ListedChallenge] { list.filter { leftOut.contains($0.slug) } }
    /// It was read, so without worlds there are none.
    func isRead(_ slug: String) -> Bool { kept.read[slug] != nil }

    func leaveOut(_ slug: String, _ isOut: Bool) {
        if isOut { leftOut.insert(slug) } else { leftOut.remove(slug) }
        settings.set(leftOut.sorted(), forKey: "challengesLeftOut")
        if !isOut { look() }
    }

    /// Reads one now, at the press of a button or a click on its name.
    func want(_ slug: String) {
        guard asks else { return }
        guard page != nil else { problem = "Open the Arena screen and sign in there first. The briefs come through its page."; return }
        (wanted, problem) = (slug, nil)
        missed.remove(slug)
        desk?.tabs.shared.slowed = false
        look()
    }

    /// Called whenever a page of the Arena has loaded.
    func look() {
        guard asks, work == nil, desk?.tabs.shared.slowed == false, isDue || next != nil else { return }
        work = Task {
            await goOn()
            (work, reading) = (nil, nil)
        }
    }

    private var isDue: Bool { kept.asked.map { Date.now.timeIntervalSince($0) > Self.day } ?? true }
    private var unread: [ListedChallenge] { ChallengeList.unread(list, read: Set(kept.read.keys).union(missed), leavingOut: leftOut) }
    private var next: ListedChallenge? { wanted.flatMap { slug in list.first { $0.slug == slug } } ?? unread.first }

    /// Any tab's page will do, as all of them have the same sign-in.
    private var page: ArenaPage? {
        desk?.tabs.list.lazy.compactMap(\.page).first { $0.view.url?.host() == ArenaPage.home.host() && !$0.view.isLoading }
    }

    private func goOn() async {
        do {
            // The page you are waiting for comes first, and what was sent before has to be known to tell what is missing.
            if wanted == nil { try await Task.sleep(for: .seconds(3)) }
            for _ in 0..<300 where desk?.past.hasRead != true { try await Task.sleep(for: .milliseconds(100)) }
            if isDue {
                guard let answer = try await page?.challenges() else { return }
                // Without a sign-in nobody can say which are yours. It is asked again when a page has loaded after that.
                guard answer.signedIn else { if list.isEmpty { list = answer.list }; return }
                (list, kept.list, kept.asked) = (answer.list, answer.list, .now)
                keep()
            }
            var failures = 0
            while let one = next {
                let isWanted = wanted == one.slug
                if isWanted { wanted = nil }
                reading = (one.slug, unread.count)
                do {
                    try await read(one)
                    (failures, problem) = (0, nil)
                } catch {
                    if error is CancellationError || error.localizedDescription.contains("asked to slow down") { throw error }
                    missed.insert(one.slug)
                    failures += 1
                    if isWanted || failures > 2 { problem = "\(one.name) could not be read: \(error.localizedDescription)" }
                    if failures > 2 { return }   // most likely it is not about the challenge
                }
                try await Task.sleep(for: Self.pause)
            }
        } catch is CancellationError {} catch {
            if error.localizedDescription.contains("asked to slow down") { desk?.tabs.shared.slowed = true }
            problem = "The Arena's list of challenges was not read to the end: \(error.localizedDescription)"
        }
    }

    private func read(_ one: ListedChallenge) async throws {
        guard let page, let desk else { throw EngineError(message: "Open the Arena on the page first.") }
        let challenge = try await page.challenge(one.slug)
        desk.dossier.learn(challenge, isOpened: false)
        if one.isEntered {
            desk.workbench.learn(challenge)
            try await readAttempts(challenge, from: page, desk)
        }
        kept.read[one.slug] = .now
        keep()
    }

    /// Your attempts there: the newest fifty, or all of them when the app has none yet.
    private func readAttempts(_ challenge: Challenge, from page: ArenaPage, _ desk: Desk) async throws {
        let hasSome = desk.past.attempts.contains { $0.challenge == challenge.slug }
        var found: [Attempt] = []
        // They are handed on together, because each time the whole list is read and sorted again.
        defer { if !found.isEmpty { desk.tabs.shared.learned(found, challenge.slug) } }
        for number in 0..<(hasSome ? 1 : Self.mostPages) {
            if number > 0 { try await Task.sleep(for: Self.pause) }
            let answer = try await page.attempts(challenge.slug, page: number, challenge: challenge), have = Set(found.map(\.id))
            found += answer.found.filter { !have.contains($0.id) }
            if !answer.more { break }
        }
    }

    private func keep() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(kept).write(to: file, options: .atomic)
    }
}
