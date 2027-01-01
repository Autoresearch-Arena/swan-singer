// Author: Claude Opus 5.6 High
//         What the assistants' env_open and env_save need, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 27-December-2026, changed 1-January-2027
// PURPOSE: Looking around in the made-up worlds: which live copies are open, at most three and one for each scenario, their
//          windows, and what was found in them, kept for the Dossier. The buttons and the assistants both go through here.
// SRP/DRY check: Pass - a copy is SwanCore's WorldCopy, what is kept is Explored, the window's content is ExploreView, what
//          assistants are told is AssistantWorld.
import AppKit
import SwanCore
import SwiftUI

@MainActor @Observable
final class ExploreModel: NSObject, NSWindowDelegate {
    /// The Arena allows three at a time.
    static let most = 3
    /// Reading all pages: the site it is at and how many it has, or what came of it.
    struct Reading: Equatable {
        /// `all` are the sites it reads, one after the other.
        var site = "", all: [String] = [], count = 0, before = 0
        var total: Int { before + count }
    }

    @ObservationIgnored weak var desk: Desk?
    private(set) var copies: [WorldSpot.ID: WorldCopy] = [:]
    private(set) var list = ExploredList()
    private(set) var problem: String?
    /// Why no copy could be made, by scenario.
    private(set) var refused: [WorldSpot.ID: String] = [:]
    private(set) var readings: [WorldSpot.ID: Reading] = [:]
    /// The last thing that happened in each window.
    private(set) var said: [WorldSpot.ID: String] = [:]
    /// What came of the last reading of each site, until an assistant has been told.
    @ObservationIgnored private var outcomes: [WorldSpot.ID: [String: String]] = [:]
    @ObservationIgnored private var jobs: [WorldSpot.ID: Task<Void, Never>] = [:]
    @ObservationIgnored private var windows: [WorldSpot.ID: NSWindow] = [:]
    @ObservationIgnored private var tidying: Task<Void, Never>?
    @ObservationIgnored private var store = ExploredStore(folder: URL.applicationSupportDirectory.appending(path: "Swan Singer"))
    /// The file there could not be read, so the next save puts it aside first.
    @ObservationIgnored private var isUnreadable = false
    /// The tests make theirs from made-up pages.
    @ObservationIgnored var make: (WorldSpot) -> WorldCopy = { WorldCopy($0) }

    override init() { super.init(); readFile() }
    func use(_ store: ExploredStore) { self.store = store; readFile() }
    private func readFile() {
        (list, isUnreadable, problem) = (ExploredList(), false, nil)
        do { list = try store.read() } catch { (isUnreadable, problem) = (true, "What was found in the worlds could not be read. The file is kept under another name at the next save.") }
    }

    // MARK: Copies

    func isLive(_ spot: WorldSpot) -> Bool { copies[spot.id]?.isLive == true }
    /// Those an assistant can work in.
    var live: [WorldCopy] { copies.values.filter(\.isLive).sorted { $0.began < $1.began } }

    /// The scenario's copy: the one there is while it lives, or a new one. A copy that nobody has a window of and nobody used for a
    /// while makes room when there are three.
    @discardableResult func open(_ spot: WorldSpot) throws -> WorldCopy {
        refused[spot.id] = nil
        if let there = copies[spot.id], there.isLive { return there }
        if live.count >= Self.most {
            guard let idle = live.filter({ windows[$0.spot.id] == nil && jobs[$0.spot.id] == nil && $0.used.timeIntervalSinceNow < -120 }).min(by: { $0.used < $1.used }) else {
                throw EngineError(message: "\(Self.most) worlds are open already, and the Arena allows no more: \(live.map(\.spot.code).formatted(.list(type: .and))). Close one first.")
            }
            close(idle.spot)
        }
        drop(spot)
        let copy = make(spot)
        copies[spot.id] = copy
        tidy()
        return copy
    }

    /// For the buttons: a window, with the copy in it.
    func show(_ spot: WorldSpot) {
        renew(spot)
        if let window = windows[spot.id] { return window.makeKeyAndOrderFront(nil) }
        guard let desk else { return }
        let window = NSWindow(contentViewController: NSHostingController(rootView: ExploreView(model: self, spot: spot).environment(desk).tint(Palette.control).frame(minWidth: 560, minHeight: 400)))
        window.setContentSize(NSSize(width: 1040, height: 760))
        (window.title, window.isReleasedWhenClosed, window.isRestorable, window.delegate) = ("World of \(spot.code)", false, false, self)
        window.center()
        // The next one a little lower, so that it can be told from the first.
        if let last = windows.values.first { window.setFrameOrigin(NSPoint(x: last.frame.minX + 28, y: last.frame.minY - 28)) }
        windows[spot.id] = window
        window.makeKeyAndOrderFront(nil)
    }
    /// A new copy where the last one has run out or did not come about.
    func renew(_ spot: WorldSpot) { do { try open(spot) } catch { refused[spot.id] = error.localizedDescription } }

    /// Ends a scenario's copy and closes its window.
    func close(_ spot: WorldSpot) { if let window = windows[spot.id] { window.close() } else { drop(spot) } }
    /// The same for an assistant that wants a new copy. Not while you have it in a window or its pages are being read.
    func endForNew(_ spot: WorldSpot) throws {
        guard windows[spot.id] == nil else { throw EngineError(message: "The user has the copy of \(spot.code) open in a window, so it stays. env_open without fresh uses it too.") }
        guard jobs[spot.id] == nil else { throw EngineError(message: "All pages of the copy of \(spot.code) are being read, so it stays until that is done.") }
        drop(spot)
    }
    private func drop(_ spot: WorldSpot) {
        jobs.removeValue(forKey: spot.id)?.cancel()
        copies.removeValue(forKey: spot.id)?.end()
        (readings[spot.id], said[spot.id], refused[spot.id], outcomes[spot.id]) = (nil, nil, nil, nil)
    }
    /// Before the app goes away: every copy at once, until the Arena's windows for them are closed. What a reading has so far is kept.
    func endAll() async {
        jobs.values.forEach { $0.cancel() }
        let all = copies.values.map(\.self)
        all.forEach { $0.end() }
        for copy in all { await copy.closed() }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, let id = windows.first(where: { $0.value === window })?.key else { return }
        windows[id] = nil
        window.contentViewController = nil   // or the closed window would go on holding its pages
        if let spot = copies[id]?.spot { drop(spot) } else { refused[id] = nil }
    }

    /// A copy that only an assistant had, and has not used for half an hour, is closed.
    private func tidy() {
        guard tidying == nil else { return }
        tidying = Task { [weak self] in
            while (try? await Task.sleep(for: .seconds(60))) != nil {
                guard let self, !copies.isEmpty else { break }
                for copy in copies.values where windows[copy.spot.id] == nil && jobs[copy.spot.id] == nil && (!copy.isLive || copy.used.timeIntervalSinceNow < -1800) { drop(copy.spot) }
            }
            self?.tidying = nil
        }
    }

    // MARK: Keeping what was found

    /// The newest thing always shows, so what your page said before it goes.
    private func say(_ text: String?, _ copy: WorldCopy) {
        guard copies[copy.spot.id] === copy else { return }
        said[copy.spot.id] = text
        copy.hush()
    }

    /// The page you see, as text.
    func saveSeen(_ site: WorldSite, of copy: WorldCopy) {
        say("Saving what you see", copy)
        Task {
            do {
                let page = try await site.read(withNumbers: false)
                guard !page.text.isEmpty else { throw EngineError(message: "This page has no text to save.") }
                try await keep(Explored.Note(by: "You", site: site.name, path: page.path, text: page.text), from: copy)
                say("Saved in the Dossier, under Found in its world.", copy)
            } catch { say("Not saved. \(error.localizedDescription)", copy) }
        }
    }

    /// Which scenarios have it from now on.
    @discardableResult func keep(_ note: Explored.Note, from copy: WorldCopy) async throws -> [WorldSpot] {
        let mark = await copy.mark()
        try change { $0.keep(note, for: copy.spot, sites: copy.names, mark: mark) }
        return list.worlds.first { $0.notes.contains { $0.id == note.id } }?.spots ?? []
    }
    /// The same without a copy: it goes to what is known of this scenario's world.
    @discardableResult func keep(_ note: Explored.Note, for spot: WorldSpot) throws -> [WorldSpot] {
        try change { $0.keep(note, for: spot, sites: [], mark: []) }
        return list.worlds.first { $0.notes.contains { $0.id == note.id } }?.spots ?? []
    }
    func remove(note: UUID) { try? change { $0.remove(note: note) } }
    // The pages that an assistant was still to be told of may be gone then.
    func removePages(of world: UUID) { outcomes = [:]; try? change { $0.removePages(of: world) } }
    func forget(_ world: World) { outcomes = [:]; try? change { $0.forget(world.slug, Set(world.scenes.map(\.id))) } }
    /// What to ask before forgetting a world, with everything that goes for good.
    func farewell(_ world: World, hasNotes: Bool) -> String {
        let (notes, pages) = list.only(world.slug, Set(world.scenes.map(\.id)))
        let gone = [hasNotes ? "your own notes about it" : nil, world.summary.isEmpty ? nil : "the summary your model wrote", notes == 0 ? nil : "\(notes) \(notes == 1 ? "note" : "notes") found in its world",
                    pages == 0 ? nil : "the text of \(pages) \(pages == 1 ? "page" : "pages") read there"].compactMap(\.self)
        return gone.isEmpty ? "Nothing of yours is in it. It comes back when its challenge is opened again."
            : "This also deletes \(gone.formatted(.list(type: .and))). The briefs come back when the challenge is opened again, but these do not."
    }

    private func change(_ work: (inout ExploredList) -> Void) throws {
        var new = list
        work(&new)
        guard new != list else { return }
        list = new
        do {
            let aside = try store.write(new, settingAside: isUnreadable)
            (isUnreadable, problem) = (false, aside.map { "The file with what was found before could not be read. It is kept as \($0)." })
        } catch {
            problem = "What was found was not saved: \(error.localizedDescription)"
            throw EngineError(message: problem!)
        }
    }

    // MARK: Reading everything

    /// Reads these sites one after the other. What was read is kept site by site, also when it is stopped.
    func readAll(_ names: [String], of copy: WorldCopy) {
        let id = copy.spot.id
        guard jobs[id] == nil else { return }
        readings[id] = Reading(site: names.first ?? "", all: names)
        for name in names { outcomes[id]?[name] = nil }
        say(nil, copy)
        jobs[id] = Task { [weak self] in
            let mark = await copy.mark()
            var pages = 0, done: [String] = [], isWhole = true, trouble: String?
            for name in names where !Task.isCancelled && copy.isLive {
                var here = 0, isDone = false, reason: String?
                do {
                    self?.readings[id] = Reading(site: name, all: names, before: pages)
                    let found = try await WorldWalk.read(copy.site(name, for: .walk)) { self?.readings[id] = Reading(site: name, all: names, count: $0, before: pages) }
                    (here, isDone) = (found.pages.count, found.isWhole)
                    try self?.change { $0.keep(found.pages, isWhole: found.isWhole, for: copy.spot, sites: copy.names, mark: mark) }
                } catch is CancellationError {} catch { reason = error.localizedDescription }
                copy.leave(name, for: .walk)
                pages += here
                done.append(name)
                (isWhole, trouble) = (isWhole && isDone, reason ?? trouble)
                if let self, copies[id] === copy { outcomes[id, default: [:]][name] = Self.outcome(here, [name], isDone, reason) }
            }
            guard let self, copies[id] === copy else { return }
            (jobs[id], readings[id]) = (nil, nil)
            say(Self.outcome(pages, done, isWhole && done.count == names.count, trouble), copy)
        }
    }
    private static func outcome(_ pages: Int, _ sites: [String], _ isWhole: Bool, _ trouble: String?) -> String {
        ["Read \(pages) \(pages == 1 ? "page" : "pages")\(sites.isEmpty ? "" : " of \(sites.formatted(.list(type: .and)))").", pages == 0 ? nil : "Their text is in the Dossier, where you can search it.",
         isWhole ? nil : "It ended before everything was read, and took away nothing that was kept before.", trouble].compactMap(\.self).joined(separator: " ")
    }
    /// Gives it once, so that asking how far a reading is does not start it again, and asking after that does.
    func takeOutcome(_ name: String, of copy: WorldCopy) -> String? { outcomes[copy.spot.id]?.removeValue(forKey: name) }
    func stopReading(_ spot: WorldSpot) { jobs[spot.id]?.cancel() }
}
