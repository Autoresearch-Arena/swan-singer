// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
// Date: 27-December-2026, changed 1-January-2027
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

    /// `read` has those that were read to the end once, `empty` those of them that had no scenarios.
    private struct Kept: Codable {
        var list: [ListedChallenge] = [], asked: Date?, read: [String: Date] = [:], empty: Set<String>?, way: Int?
        /// A better way of reading attempts gets the next number, and then those of every challenge you took part in are read once more.
        /// 2: a text that the agent comes upon, typed in a box of its own.
        static let way = 2
    }
    @ObservationIgnored private var kept = Kept()
    @ObservationIgnored private var work: Task<Void, Never>?
    /// Picked in the list before its briefs were there, so it goes first.
    @ObservationIgnored private var wanted: String?
    /// Did not work since the app was opened, for a reason of its own. Only a click asks again.
    @ObservationIgnored private var missed: Set<String> = []
    @ObservationIgnored weak var desk: Desk?
    @ObservationIgnored private let settings: UserDefaults
    @ObservationIgnored private var file: URL?
    /// False in tests and pictures, where nothing may go out by itself.
    @ObservationIgnored private let asks: Bool
    static let home = URL.applicationSupportDirectory.appending(path: "Swan Singer/challenges.json")

    private static let pause = Duration.seconds(1)
    private static let day = 86_400.0
    /// As many attempts as this times fifty, the first time.
    private static let mostPages = 20
    /// How long the page may take for one answer, in seconds.
    private static let patience = 30.0

    /// Only the app itself gives a file. Without one there is no list, and the Arena is asked for nothing.
    init(settings: UserDefaults, file: URL? = nil) {
        (self.settings, asks) = (settings, file != nil)
        leftOut = Set(settings.stringArray(forKey: "challengesLeftOut") ?? [])
        if let file { use(file) }
    }

    /// Takes in a list that was kept. Pictures and tests call this alone, and then nothing is asked.
    func use(_ file: URL) {
        self.file = file
        // Everything in it can be read again, so a file that cannot be read is simply replaced.
        kept = (try? JSONDecoder().decode(Kept.self, from: Data(contentsOf: file))) ?? Kept()
        if kept.way != Kept.way { for one in kept.list where one.isEntered { kept.read[one.slug] = nil } }
        kept.way = Kept.way
        list = kept.list
    }

    /// What you left out, for bringing it back: also a challenge that only your Dossier has.
    var out: [ListedChallenge] {
        leftOut.sorted().map { slug in
            list.first { $0.slug == slug } ?? ListedChallenge(slug: slug, name: desk?.dossier.worlds.first { $0.slug == slug }?.challenge ?? slug)
        }
    }
    /// It was read, and the Arena had no scenarios for it.
    func isEmpty(_ slug: String) -> Bool { kept.empty?.contains(slug) == true }
    /// It was read before, so its worlds were forgotten when they are not there. By itself it does not come back.
    func isRead(_ slug: String) -> Bool { kept.read[slug] != nil }

    func leaveOut(_ slug: String, _ isOut: Bool) {
        if isOut { leftOut.insert(slug) } else { leftOut.remove(slug) }
        if isOut, wanted == slug { wanted = nil }
        settings.set(leftOut.sorted(), forKey: "challengesLeftOut")
        if !isOut { look() }
    }

    /// Reads one now. `isPressed` when you pressed its button: then it is asked also while the Arena wants quiet.
    func want(_ slug: String, isPressed: Bool) {
        guard asks, let desk, !leftOut.contains(slug) else { return }
        if isPressed { desk.tabs.shared.slowed = false }
        guard !desk.tabs.shared.slowed else { return }
        guard page != nil else { problem = "Open the Arena screen and sign in there first. The briefs come through its page."; return }
        (wanted, problem) = (slug, nil)
        missed.remove(slug)
        look()
    }

    /// Called whenever a page of the Arena has loaded.
    func look() {
        guard asks, work == nil, !isSlowed, isDue || next != nil else { return }
        work = Task {
            await goOn()
            (work, reading) = (nil, nil)
        }
    }

    private var isSlowed: Bool { desk?.tabs.shared.slowed != false }
    private var isDue: Bool { kept.asked.map { Date.now.timeIntervalSince($0) > Self.day } ?? true }
    private var unread: [ListedChallenge] { ChallengeList.unread(list, read: Set(kept.read.keys).union(missed), leavingOut: leftOut) }
    private var next: ListedChallenge? { wanted.flatMap { slug in list.first { $0.slug == slug } } ?? unread.first }

    /// Any tab's page will do, as all of them have the same sign-in.
    private var page: ArenaPage? {
        desk?.allTabs.lazy.compactMap(\.page).first { $0.view.url?.host() == ArenaPage.home.host() && !$0.view.isLoading }
    }

    /// The page went away with the question. That says nothing about the challenge.
    private struct NoAnswer: LocalizedError { var errorDescription: String? { "The Arena did not answer." } }

    /// One question to a page. A page that is loaded anew never answers what it was asked before, so nobody waits for it for ever.
    private func ask<Answer: Sendable>(_ question: @escaping @MainActor (ArenaPage) async throws -> Answer) async throws -> Answer {
        guard let page else { throw NoAnswer() }
        var outcome: Result<Answer, any Error>?
        let asking = Task { do { outcome = .success(try await question(page)) } catch { outcome = .failure(error) } }
        let end = Date.now + Self.patience
        while outcome == nil, .now < end, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
        guard let outcome else { asking.cancel(); throw NoAnswer() }
        return try outcome.get()
    }

    private func goOn() async {
        do {
            // The page you are waiting for comes first, and so do your past attempts.
            if wanted == nil { try await Task.sleep(for: .seconds(3)) }
            for _ in 0..<300 where desk?.past.hasRead != true { try await Task.sleep(for: .milliseconds(100)) }
            if isDue {
                let answer = try await ask { try await $0.challenges() }
                // Without a sign-in nobody can say which are yours. It is asked again when a page has loaded after that.
                guard answer.signedIn else {
                    if list.isEmpty { list = answer.list }
                    if wanted != nil { problem = "Sign in on the Arena screen first. The briefs are read after that." }
                    return
                }
                (list, kept.list, kept.asked) = (answer.list, answer.list, .now)
                keep()
            }
            var lost = 0, failures = 0
            while !isSlowed, let one = next {
                let isWanted = wanted == one.slug
                reading = (one.slug, max(1, unread.count))
                do {
                    try await read(one)
                    (lost, failures, problem) = (0, 0, nil)
                    if isWanted, wanted == one.slug { wanted = nil }
                } catch let error where !(error is CancellationError) {
                    let words = error.localizedDescription
                    // None of these is about the challenge, so it keeps its place in the row. The next page that loads goes on with it.
                    if ["asked to slow down", "Sign in to the Arena", "could not be reached"].contains(where: words.contains) { throw error }
                    if error is NoAnswer {
                        lost += 1
                        if lost > 2 { throw error }   // the page that took its place is asked, but not for ever
                    } else {
                        missed.insert(one.slug)
                        if isWanted, wanted == one.slug { wanted = nil }
                        failures += 1
                        if isWanted || failures > 2 { problem = "\(one.name) could not be read: \(words)" }
                        if failures > 2 { return }
                    }
                }
                try await Task.sleep(for: Self.pause)
            }
        } catch is CancellationError {} catch {
            if error.localizedDescription.contains("asked to slow down") { desk?.tabs.shared.slowed = true }
            problem = "The Arena's challenges were not read to the end: \(error.localizedDescription) It goes on when a page of the Arena loads."
        }
    }

    private func read(_ one: ListedChallenge) async throws {
        guard let desk else { throw CancellationError() }
        let challenge = try await ask { try await $0.challenge(one.slug) }
        desk.dossier.learn(challenge, isOpened: false)
        if one.isEntered {
            desk.workbench.learn(challenge)
            try await readAttempts(challenge, desk)
        }
        kept.read[one.slug] = .now
        if challenge.scenarios.isEmpty { kept.empty = (kept.empty ?? []).union([one.slug]) } else { kept.empty?.remove(one.slug) }
        keep()
    }

    /// Your attempts there: all of them the first time, and the newest fifty when it was read to the end before. A reading that broke
    /// off begins again, because nobody knows how far back the ones that are here already go.
    private func readAttempts(_ challenge: Challenge, _ desk: Desk) async throws {
        var found: [Attempt] = []
        // They are handed on together, because each time the whole list is read and sorted again.
        defer { if !found.isEmpty { desk.tabs.shared.learned(found, challenge.slug) } }
        for number in 0..<(isRead(challenge.slug) ? 1 : Self.mostPages) {
            if number > 0 { try await Task.sleep(for: Self.pause) }
            if isSlowed { throw CancellationError() }
            let answer = try await ask { try await $0.attempts(challenge.slug, page: number, challenge: challenge) }, have = Set(found.map(\.id))
            found += answer.found.filter { !have.contains($0.id) }
            if !answer.more { break }
        }
    }

    private func keep() {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(kept).write(to: file, options: .atomic)
    }
}
