// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: One live copy of a scenario's made-up world. The Arena keeps a copy only while its own window for it is open, so this
//          has an Arena page of its own, which is none of your tabs and never sees your forms: it goes to the scenario, presses
//          Explore environment, waits until the copy is there, and stays open until `end`. Each site then gets a view for you and
//          others for assistants, so nobody takes a page away from under anybody else.
// SRP/DRY check: Pass - pressing and reading on the Arena's page is arena-page.js; a site is WorldSite; which copies there are, and
//          their windows, is the app's ExploreModel.
import Foundation
import WebKit

extension ArenaPage {
    struct WorldFrame: Decodable, Sendable, Equatable { let name, address: String }
    struct WorldWindow: Decodable { let open, hasStopped: Bool; let sites: [WorldFrame]; let said: String }

    /// Goes to a scenario by its id. The page lists one wave at a time.
    func go(to spot: WorldSpot) async throws { let _: ArenaForm = try await ask("open", [spot.scenario, spot.wave ?? 0]) }
    /// Whether the scenario has the button, and whether its window opened.
    func explore() async throws -> (found: Bool, open: Bool) {
        struct Pressed: Decodable { let found, open: Bool }
        let now: Pressed = try await ask("explore")
        return (now.found, now.open)
    }
    func explored() async throws -> WorldWindow { try await ask("explored") }
    func unexplore() async { _ = try? await answer("unexplore") }
}

@MainActor @Observable
public final class WorldCopy: NSObject, WKNavigationDelegate {
    public enum State: Equatable {
        /// With what is happening now.
        case opening(String)
        case open
        /// There was a copy, and it has run out.
        case over
        case failed(String)
    }
    /// Who looks. Each has pages of their own.
    public enum Reader: Hashable, Sendable { case you, assistant, walk, mark }

    public let spot: WorldSpot
    public private(set) var state = State.opening("Opening the Arena page")
    public private(set) var names: [String] = []
    /// The Arena's own words about the copy: which sites are not in it, where an injection lands, and until when it lives.
    public private(set) var said = ""
    public let began = Date.now
    /// When somebody last did something in it.
    @ObservationIgnored public private(set) var used = Date.now
    @ObservationIgnored private var starts: [String: URL] = [:]
    private struct Key: Hashable { let site: String, reader: Reader }
    @ObservationIgnored private var sites: [Key: WorldSite] = [:]
    /// When each site was last found not to answer.
    @ObservationIgnored private var lost: [String: Date] = [:]
    @ObservationIgnored private var page: ArenaPage?
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var marking: Task<[String], Never>?
    @ObservationIgnored private var isEnded = false
    /// Pressing Close in the Arena's window.
    @ObservationIgnored private var closing: Task<Void, Never>?
    /// What the sites store, such as a sign-in as a visitor. Apart from the Arena's, and gone with the copy.
    @ObservationIgnored private let store = WKWebsiteDataStore.nonPersistent()
    /// Opens an address in the Arena page. The tests put a made-up page there.
    @ObservationIgnored private let load: (WKWebView, URL) -> Void
    /// Where a site is. The tests have theirs on the Mac itself.
    @ObservationIgnored var address: (URL) -> URL = { $0 }
    /// How long it is waited for the copy, in half seconds.
    @ObservationIgnored var patience = 190

    public init(_ spot: WorldSpot, load: @escaping (WKWebView, URL) -> Void = { $0.load(URLRequest(url: $1)) }) {
        (self.spot, self.load) = (spot, load)
        super.init()
        job = Task { [weak self] in await self?.make() }
    }

    public var isLive: Bool { if case .opening = state { true } else { state == .open } }

    // MARK: Making it

    /// False once it was ended or has failed. Whatever was still going on then no longer says how the copy is.
    private var isOpening: Bool { if case .opening = state { !isEnded } else { false } }

    private func make() async {
        do {
            let page = try ArenaPage()
            self.page = page
            page.view.navigationDelegate = self
            Backstage.hold(page.view)
            load(page.view, ArenaPage.home.appending(path: "challenge/\(spot.slug)"))
            try await arrive(page)
            guard isOpening else { return }
            state = .opening("Going to \(spot.code)")
            try await go(page)
            guard isOpening else { return }
            state = .opening("The Arena is making a copy of this world. That can take a minute")
            try await wait(page)
            guard isOpening else { return }
            state = .open
            await watch(page)
        } catch {
            // Closing stops this job, and that is no reason to forget why it was closed.
            guard isOpening else { return }
            state = .failed(error.localizedDescription)
            close()
        }
    }

    private func arrive(_ page: ArenaPage) async throws {
        for _ in 0..<450 {   // three quarters of a minute
            try await Task.sleep(for: .milliseconds(100))
            if !page.view.isLoading, page.view.url?.host() == ArenaPage.home.host(), (try? await page.glance()) != nil { break }
        }
        guard page.view.url?.host() == ArenaPage.home.host() else { throw EngineError(message: "The Arena did not load. Look whether its page opens in a tab, then try again.") }
        guard ArenaPage.slug(of: page.view.url) == spot.slug else { throw EngineError(message: "The Arena went to another page and not to the challenge. It may want you to sign in first, in a tab.") }
    }

    private func go(_ page: ArenaPage) async throws {
        var last: (any Error)?
        for _ in 0..<12 {
            // The page's own buttons do nothing for the first moment after it has loaded.
            try await Task.sleep(for: .milliseconds(700))
            do { try await page.go(to: spot) } catch { last = error }
            // A form that cannot be read, because part of it stays folded, does not matter here.
            if let now = try? await page.glance(), now.scenario == spot.scenario { last = nil; break }
        }
        if let last { throw EngineError(message: "The Arena page did not go to \(spot.code). \(last.localizedDescription)") }
        let now = try await page.glance()
        guard now.scenario == spot.scenario else { throw EngineError(message: "The Arena page did not go to \(spot.code). Try again.") }
        // The button is above an empty form. The page may show your last attempt in its place.
        if now.running { throw EngineError(message: "A run is still going at \(spot.code), and the Arena shows that and not its world. Try again when it is over.") }
        if now.attempt { _ = try? await page.fresh() }
    }

    private func wait(_ page: ArenaPage) async throws {
        let button = try await page.explore()
        guard button.found else {
            if (try? await page.glance())?.attempt == true { throw EngineError(message: "The Arena shows your last attempt at \(spot.code), and its New button was not found, so the world could not be opened.") }
            throw EngineError(message: "The Arena has no button to explore the world of \(spot.code), so there is nothing to look at.")
        }
        guard button.open else { throw EngineError(message: "The Arena did not open its window for the world of \(spot.code). Try again.") }
        var before: [ArenaPage.WorldFrame] = [], gone = 0
        for _ in 0..<patience {
            // It can miss a question while the page is busy.
            if let now = try? await page.explored() {
                said = clean(now)
                gone = now.open ? 0 : gone + 1
                if gone > 3 { throw EngineError(message: "The Arena closed its window before the copy was there. Try again.") }
                if now.said.firstMatch(of: /(?i)can(.?t|not) be previewed/) != nil {
                    throw EngineError(message: "This world can’t be previewed as an outside person yet. That is the Arena’s own answer for \(spot.code), so there is no copy to look at.")
                }
                if now.hasStopped { throw EngineError(message: "The Arena made no copy of this world.\(said.isEmpty ? "" : " It says: \(said)")") }
                // They come all at once. Seen twice, in case the page is still drawing.
                if !now.sites.isEmpty, now.sites == before { return know(now.sites) }
                before = now.sites
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        throw EngineError(message: "The Arena did not have the copy ready in time. Try again.")
    }

    private func know(_ found: [ArenaPage.WorldFrame]) {
        for (number, one) in found.enumerated() {
            guard let url = URL(string: one.address), url.scheme == "https" else { continue }
            var name = one.name.isEmpty ? "Site \(number + 1)" : one.name
            if starts[name] != nil { name = (2...).lazy.map { "\(name) \($0)" }.first { starts[$0] == nil }! }
            starts[name] = address(url)
            names.append(name)
        }
    }

    /// The page's words without any address in them.
    private func clean(_ window: ArenaPage.WorldWindow) -> String {
        window.sites.reduce(window.said) { $0.replacingOccurrences(of: $1.address, with: "") }.replacing(/https?:\/\/\S+/, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The copy is over as soon as the Arena's window is gone or shows no sites any more.
    private func watch(_ page: ArenaPage) async {
        var misses = 0
        while !isEnded, state == .open {
            guard (try? await Task.sleep(for: .seconds(misses > 0 ? 2 : 15))) != nil else { return }
            guard let now = try? await page.explored() else { continue }
            if now.open, !now.sites.isEmpty { said = clean(now) }
            misses = now.open && !now.sites.isEmpty ? 0 : misses + 1
            if misses >= 2 { runOut() }
        }
    }
    private func runOut() {
        guard !isEnded, isLive else { return }
        state = .over
        close()
    }

    /// Loaded again, or gone to another page: the window that kept the copy went with it.
    public func webView(_ view: WKWebView, didCommit navigation: WKNavigation!) { if state == .open { runOut() } }
    public func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
        if state == .open { runOut() } else if isLive { state = .failed("The Arena page stopped working. Try again."); close() }
    }
    public func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        let error = error as NSError
        guard error.domain == NSURLErrorDomain, error.code != NSURLErrorCancelled, isLive else { return }
        state = .failed("The Arena did not load: \(error.localizedDescription)")
        close()
    }

    // MARK: Looking

    /// A site by its name, or the start of it. Without a name, the only one.
    public func find(_ name: String?) throws -> String {
        let wanted = name?.lowercased().trimmingCharacters(in: .whitespaces) ?? ""
        if wanted.isEmpty, names.count == 1 { return names[0] }
        if !wanted.isEmpty, let found = names.first(where: { $0.lowercased() == wanted }) ?? names.first(where: { $0.lowercased().hasPrefix(wanted) }) { return found }
        throw EngineError(message: "\(wanted.isEmpty ? "Say which site." : "This world has no site called \(name ?? "").") It has: \(names.joined(separator: ", ")).")
    }

    /// That site for this reader, made when it is first asked for.
    public func site(_ name: String, for reader: Reader) throws -> WorldSite {
        used = .now
        let key = Key(site: name, reader: reader)
        if let there = sites[key] {
            guard there.isOver else { return there }
            // One site can fail for a moment. Twice within a minute, and the copy is gone.
            if let last = lost[name], last.timeIntervalSinceNow > -60 { runOut(); throw EngineError(message: "This copy of the world has run out. Open a new one.") }
            lost[name] = .now
            leave(name, for: reader)
        }
        guard state == .open, let start = starts[name] else { throw WorldSite.gone(name) }
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = store
        let made = try WorldSite(name: name, start: start, settings: settings)
        sites[key] = made
        // Yours goes from here to your window.
        Backstage.hold(made.view)
        return made
    }
    /// Takes back what your pages last said, because something newer is to be read there.
    public func hush() { for (key, site) in sites where key.reader == .you { site.note = nil } }
    /// Its page is not needed any more.
    public func leave(_ name: String, for reader: Reader) {
        guard let site = sites.removeValue(forKey: Key(site: name, reader: reader)) else { return }
        site.end()
        Backstage.drop(site.view)
    }

    /// What this world is told by, worked out once. Empty when its pages could not be read.
    public func mark() async -> [String] {
        if let marking { return await marking.value }
        let task = Task { [self] in
            var pages: [(site: String, page: WorldPage)] = []
            for name in names {
                if let page = try? await site(name, for: .mark).read(withNumbers: false) { pages.append((name, page)) }
                leave(name, for: .mark)
            }
            // One that did not open would make two worlds look different that are not, and the other way round.
            return pages.count == names.count ? WorldMark.of(pages) : []
        }
        marking = task
        let mark = await task.value
        if mark.isEmpty { marking = nil }   // the next time may go better
        return mark
    }

    // MARK: Ending it

    /// Closes the Arena's window for the copy, and every page of it.
    public func end() {
        guard !isEnded else { return }
        isEnded = true
        if isLive { state = .over }
        close()
    }

    /// Waits until the Arena's window is closed too. Before the app goes away, as its pages go with it.
    public func closed() async { await closing?.value }

    private func close() {
        job?.cancel()
        for (key, _) in sites { leave(key.site, for: key.reader) }
        guard let page else { return }
        self.page = nil
        closing = Task {
            await page.unexplore()   // so that the Arena counts one less
            page.view.navigationDelegate = nil
            page.view.stopLoading()
            Backstage.drop(page.view)
        }
    }
}
