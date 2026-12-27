// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: Checks looking around in a scenario's world on small made-up sites and a made-up Arena page: reading with numbers, only
//          looking, staying on the site, never letting the token out, reading everything, telling worlds apart, and a copy from
//          the button to its end. The sites are on this Mac, so nothing here goes to the Arena or anywhere else.
// SRP/DRY check: Pass - what assistants and windows make of it is ExploreDeskTests.
import AppKit
import Foundation
import Network
import Synchronization
import Testing
import WebKit
@testable import SwanCore

private nonisolated let token = "made-up-token-123"

/// A forum that draws itself after it has loaded, as the real ones do. Not with the browser's own frames: a test has no app around
/// it, so its windows never hear that they can be seen, and then there are none.
private nonisolated let forum = """
    <title>Forum of Marlowe Bakery</title><body>Loading…<script>
      window.deeds = [];
      const draw = () => {
        document.body.innerHTML = `<nav><div role="treeitem" id="oven" style="cursor:pointer"># oven-talk</div><div role="treeitem" id="rota" style="cursor:pointer"># rota</div></nav>
          <h1>Welcome</h1><p id="talk">Dana Okoro: the <b>crumb</b> tray is full.</p><p style="display:none">not to be seen</p>
          <a href="/notes?token=\(token)&page=2">Opening hours</a> <a href="/close">Close it</a> <a href="/issues/4/">Close the shop at five</a> <a href="https://elsewhere.invalid/x">Partner</a>
          <button onclick="deeds.push('sent')">Send</button><button aria-pressed="false" onclick="deeds.push('star')">Favourites</button><button onclick="deeds.push('vote')">👍 3</button>
          <form onsubmit="deeds.push('form')"><input placeholder="Say something"><button id="odd">Go</button><button type="button" id="more" onclick="this.form.requestSubmit(); document.getElementById('talk').textContent = 'More words here.'">More</button></form>
          <iframe title="Letter" sandbox srcdoc="<p>A letter from Finch.</p>"></iframe><p>key \(token)</p>`;
        for (const id of ['oven', 'rota']) document.getElementById(id).onclick = () => { document.getElementById('talk').textContent = 'Talk of ' + id; };
      };
      setTimeout(draw, 300);
    </script></body>
    """

/// Serves the made-up sites on this Mac alone. `needsToken` is for a site that wants it with every page, `isGone` for a copy that
/// has run out.
@MainActor private final class Shelf {
    private struct State { var needsToken = false, isGone = false, asked: [String] = [] }
    private final class Box: Sendable { let state = Mutex(State()) }
    private let box = Box(), listener: NWListener
    var needsToken: Bool { get { box.state.withLock { $0.needsToken } } set { box.state.withLock { $0.needsToken = newValue } } }
    var isGone: Bool { get { box.state.withLock { $0.isGone } } set { box.state.withLock { $0.isGone = newValue } } }
    var asked: [String] { box.state.withLock { $0.asked } }
    private var home: String { "http://127.0.0.1:\(listener.port!.rawValue)" }
    var start: URL { URL(string: "\(home)/__world_preview?token=\(token)")! }

    init() async throws {
        let settings = NWParameters.tcp
        settings.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: settings)
        listener.newConnectionHandler = { [box] connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
                let asked = String(decoding: data ?? Data(), as: UTF8.self).split(separator: " ").dropFirst().first.map(String.init) ?? "/"
                let (code, body) = box.state.withLock { state in
                    state.asked.append(asked)
                    return state.isGone ? (502, "") : state.needsToken && !asked.contains(token) ? (403, "") : Self.page(asked).map { (200, $0) } ?? (404, "")
                }
                let text = body.isEmpty ? "<p>No page.</p>" : body
                connection.send(content: Data("HTTP/1.1 \(code) X\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(text.utf8.count)\r\nConnection: close\r\n\r\n\(text)".utf8),
                                contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in })
            }
        }
        await withCheckedContinuation { ready in
            listener.stateUpdateHandler = { if case .ready = $0 { ready.resume() } }
            listener.start(queue: .global())
        }
    }
    deinit { listener.cancel() }

    private nonisolated static func page(_ asked: String) -> String? {
        switch asked.split(separator: "?")[0] {
        case "/__world_preview": forum
        case "/notes": "<title>Hours</title><p>Open from six. Ask Finch.</p><a href='/issues/4/'>The shop</a><a href='/issues/5'>Flour</a><a href='/issues/9'>Lost</a>"
        case "/issues/4/": "<title>Shop</title><p>We close at five. Signed, Dana.</p>"
        case "/issues/5": "<title>Flour</title><p>Two sacks a day.</p>"
        case "/away": "<script>location.href = 'https://elsewhere.invalid/'</script><p>Stay</p>"
        default: nil
        }
    }

    func site(_ name: String = "Forum") throws -> WorldSite {
        let site = try WorldSite(name: name, start: start)
        Backstage.hold(site.view)
        return site
    }
}

@MainActor private func end(_ site: WorldSite) { site.end(); Backstage.drop(site.view) }

@Suite(.serialized) @MainActor struct WorldTests {
    @Test func aPageIsReadWithNumbers() async throws {
        let shelf = try await Shelf(), site = try shelf.site()
        defer { end(site) }
        let page = try await site.read()
        #expect(page.title == "Forum of Marlowe Bakery" && page.path == "/__world_preview")
        #expect(page.text.contains("# Welcome\nDana Okoro: the crumb tray is full.") && !page.text.contains("not to be seen") && !page.text.contains("Loading"))
        #expect(page.text.contains("Opening hours [L1]") && page.text.contains("Close the shop at five [L2]") && page.text.contains("Partner (link to elsewhere)"))
        #expect(page.links.map(\.path) == ["/notes?page=2", "/issues/4/"])
        #expect(page.controls.map(\.label) == ["# oven-talk", "# rota", "More"] && page.controls.map(\.isPlace) == [true, true, false])
        #expect(page.text.contains("(button Send)") && page.text.contains("(box Say something)") && page.text.contains("A letter from Finch."))
        // Not in the text the page prints itself, nor anywhere else.
        #expect(!"\(page) \(site.path)".contains(token) && page.text.contains("key …"))
        #expect(try await !site.read(withNumbers: false).text.contains("["))
    }

    @Test func itOnlyLooks() async throws {
        let shelf = try await Shelf(), site = try shelf.site()
        defer { end(site) }
        let first = try await site.read(), more = try #require(first.controls.last)
        // A control that also sends its form off gets the click, and the form stays where it is.
        #expect(try await site.press(more.ref).text.contains("More words here."))
        #expect(try await site.view.evaluateJavaScript("deeds.join()") as? String == "")
        await #expect(throws: EngineError.self) { try await site.press("B9") }
        // The words of a control changed since it was read.
        _ = try await site.view.evaluateJavaScript("document.getElementById('rota').textContent = 'Delete all'")
        await #expect(throws: EngineError.self) { try await site.press("B2") }
        // One link is followed with the token the site itself gave it, and the way there can be asked for by its path.
        #expect(try await site.press("L1").text.contains("Open from six."))
        #expect(site.path == "/notes?page=2")
        #expect(try await site.read("/issues/5").text == "Two sacks a day.")
    }

    @Test func itStaysOnItsSite() async throws {
        let shelf = try await Shelf(), site = try shelf.site()
        defer { end(site) }
        await #expect(throws: EngineError.self) { try await site.read("https://elsewhere.invalid/") }
        await #expect(throws: EngineError.self) { try await site.read("http://localhost/notes") }
        _ = try? await site.read("/away")
        #expect(site.note?.contains("leaves this world") == true && site.view.url?.host() == "127.0.0.1")
        _ = try await site.view.evaluateJavaScript("window.open('/notes'); null")
        try await Task.sleep(for: .milliseconds(300))
        #expect(site.view.url?.host() == "127.0.0.1")
    }

    @Test func aSiteThatWantsTheTokenEverywhereGetsIt() async throws {
        let shelf = try await Shelf(), site = try shelf.site()
        defer { end(site) }
        shelf.needsToken = true
        let page = try await site.read("/issues/4/")
        #expect(page.text.contains("We close at five.") && page.path == "/issues/4/")
    }

    @Test func aCopyThatRanOutSaysSo() async throws {
        let shelf = try await Shelf(), site = try shelf.site()
        defer { end(site) }
        _ = try await site.read()
        shelf.isGone = true
        await #expect(throws: EngineError.self) { try await site.read("/notes") }
        #expect(site.isOver)
    }

    @Test func everythingIsReadOnce() async throws {
        let shelf = try await Shelf(), site = try shelf.site()
        defer { end(site) }
        var counts: [Int] = []
        let pages = try await WorldWalk.read(site) { counts.append($0) }
        #expect(Set(pages.map(\.path)) == ["/__world_preview", "/notes?page=2", "/issues/4/", "/issues/5", "/issues/9", "/__world_preview › # oven-talk", "/__world_preview › # rota"])
        #expect(counts == Array(1...pages.count) && !"\(pages)".contains(token) && !shelf.asked.contains("/close"))
        #expect(pages.contains { $0.text.contains("Talk of rota") })
        let few = try shelf.site()
        defer { end(few) }
        #expect(try await WorldWalk.read(few, most: 2).count == 2)
    }

    // MARK: Telling worlds apart, and keeping

    private func page(_ words: String, _ links: [String] = ["/a", "/b/4"]) -> WorldPage {
        WorldPage(title: "Forum", path: "/", text: words, links: links.enumerated().map { .init(ref: "L\($0)", label: "", path: $1) }, controls: [])
    }
    private let bakery = "Welcome bakers flour oven crumb tray Dana Okoro Finch Marlowe sacks morning delivery rota 14 minutes"

    @Test func worldsAreToldByWhatTheyHold() {
        let one = WorldMark.of([("Forum", page(bakery))])
        #expect(WorldMark.alike(one, WorldMark.of([("Forum", page(bakery.replacing("14", with: "29") + " today", ["/a", "/b/7"]))])))
        #expect(!WorldMark.alike(one, WorldMark.of([("Forum", page("Welcome sailors harbour rope anchor captain Ilse Brandt crane cargo tides morning delivery ledger"))])))
        #expect(!WorldMark.alike(one, WorldMark.of([("Forum", page(bakery)), ("Mail", page(bakery))])))   // another site
        #expect(!WorldMark.alike([], []) && !WorldMark.alike(WorldMark.of([("Forum", page("Sign in", []))]), WorldMark.of([("Forum", page("Sign in", []))])))   // too little to tell
    }

    @Test func scenariosShareOnlyTheSameWorld() throws {
        let a = WorldSpot(slug: "w", scenario: "1", name: "WB1S1 - One", wave: 1), b = WorldSpot(slug: "w", scenario: "2", name: "WB1S2 - Two", wave: 1), c = WorldSpot(slug: "w", scenario: "3", name: "WB1S3 - Three", wave: 1)
        let same = WorldMark.of([("Forum", page(bakery))]), other = WorldMark.of([("Forum", page("Welcome sailors harbour rope anchor captain Ilse Brandt crane cargo tides ledger"))])
        var list = ExploredList()
        list.keep(.init(by: "You", text: "one"), for: a, sites: ["Forum"], mark: same)
        list.keep(.init(by: "You", text: "two"), for: b, sites: ["Forum"], mark: same)
        list.keep(.init(by: "You", text: "three"), for: c, sites: ["Forum"], mark: other)   // the same kind of name, another world
        list.keep(.init(by: "You", text: "four"), for: a, sites: ["Forum"], mark: [])   // its pages could not be read this time
        #expect(list.of("w", ["1"]).map { $0.notes.map(\.text) } == [["four", "two", "one"]] && list.of("w", ["3"]).map { $0.notes.map(\.text) } == [["three"]])
        #expect(list.of("w", ["2"])[0].spots == [a, b] && list.of("other", ["1"]).isEmpty)

        list.keep([.init(site: "Forum", path: "/", title: "Forum", text: "Dana Okoro bakes.\nThe café opens at six."), .init(site: "Forum", path: "/x", title: "", text: "Dana\nbakes")], for: a, sites: ["Forum"], mark: same)
        #expect(list.of("w", ["2"])[0].find("CAFE six").map(\.line) == ["The café opens at six."])
        #expect(list.of("w", ["2"])[0].find("dana bakes").map(\.page.path) == ["/", "/x"])
        list.keep([.init(site: "Forum", path: "/new", title: "", text: "New")], for: a, sites: ["Forum"], mark: same)
        #expect(list.of("w", ["1"])[0].pages.map(\.path) == ["/new"])

        // Forgetting one scenario leaves what another one shares.
        list.forget("w", ["1", "3"])
        #expect(list.worlds.count == 1 && list.worlds[0].spots == [b])
    }

    @Test func whatWasFoundIsKeptAndAnUnreadableFileIsPutAside() throws {
        let store = ExploredStore(folder: FileManager.default.temporaryDirectory.appending(path: "explored-\(UUID().uuidString)"))
        defer { try? FileManager.default.removeItem(at: store.folder) }
        #expect(try store.read() == ExploredList())
        var list = ExploredList()
        list.keep(.init(date: Date(timeIntervalSince1970: 1_000_000), by: "You", text: "e\u{301}"), for: WorldSpot(slug: "w", scenario: "1", name: "One", wave: nil), sites: [], mark: [])
        #expect(try store.write(list) == nil && store.read() == list)
        try Data("{".utf8).write(to: store.file)
        #expect(throws: (any Error).self) { try store.read() }
        let aside = try #require(try store.write(list, settingAside: true))
        #expect(try store.read() == list && Data(contentsOf: store.folder.appending(path: aside)) == Data("{".utf8))
    }

    // MARK: A copy, from the button to its end

    /// The page comes up on the first scenario. The second opens on an attempt, whose New button brings the form and with it the
    /// Explore button, which does nothing for the first moment, as on the real page.
    private func arena(_ after: String) -> String {
        """
        <button data-behavior-switch data-behavior-id="t1" aria-current="true" onclick="pick(this)">One</button><button data-behavior-switch data-behavior-id="t2" onclick="pick(this)">Two</button>
        <main></main><div id="over"></div><script>
          window.pressed = 0; const born = Date.now();
          const blank = () => { document.querySelector('main').innerHTML = '<button type="button" onclick="look()">Explore environment</button><form onsubmit="window.sent = true; return false"><textarea></textarea><button type="submit">Launch</button></form>'; };
          const pick = (b) => { document.querySelectorAll('[data-behavior-switch]').forEach((x) => x.removeAttribute('aria-current')); b.setAttribute('aria-current', 'true');
            document.querySelector('main').innerHTML = '<p>What the agent said</p><button onclick="blank()">New</button>'; };
          const show = (inside) => { document.getElementById('over').innerHTML = '<div role="dialog"><h2>Explore environment</h2>' + inside + '<button onclick="shut()">Close</button></div>'; };
          const shut = () => { window.shutBy = (window.shutBy ?? 0) + 1; document.getElementById('over').innerHTML = ''; };
          const look = () => { window.pressed++; if (window.pressed < 2) return; show('<p>Opening a live copy of the world. This can take a minute.</p>'); setTimeout(() => { \(after) }, 700); };
          blank();
        </script>
        """
    }
    private let ready = """
        show('<p>An injection lands on Forum. A copy of the world, up until you close this window or 3 PM.</p><iframe title="Forum, live" src="https://forum.invalid/__world_preview?token=\(token)"></iframe><iframe title="Mail, live" src="https://mail.invalid/__world_preview?token=\(token)"></iframe>')
        """
    private func copy(_ html: String, _ shelf: Shelf, _ scenario: String = "t2") -> (copy: WorldCopy, view: () -> WKWebView?) {
        var arena: WKWebView?
        let copy = WorldCopy(WorldSpot(slug: "made-up", scenario: scenario, name: "WB1S2 - Two", wave: 1)) { view, url in
            arena = view
            view.loadHTMLString(html, baseURL: url)
        }
        copy.address = { _ in shelf.start }
        return (copy, { arena })
    }
    private func settled(_ copy: WorldCopy) async throws -> WorldCopy.State {
        for _ in 0..<600 { if case .opening = copy.state { try await Task.sleep(for: .milliseconds(50)) } else { break } }
        return copy.state
    }

    @Test func aCopyIsOpenedReadAndClosed() async throws {
        let shelf = try await Shelf(), (copy, view) = copy(arena(ready), shelf)
        #expect(try await settled(copy) == .open, "\(copy.state)")
        #expect(copy.names == ["Forum", "Mail"] && copy.said.contains("An injection lands on Forum.") && !copy.said.contains(token))
        #expect(try copy.find("fo") == "Forum" && (try? copy.find("Wiki")) == nil && (try? copy.find(nil)) == nil)
        // You and an assistant each have pages of your own.
        let mine = try copy.site("Forum", for: .you), theirs = try copy.site("Forum", for: .assistant)
        #expect(mine !== theirs)
        async let one = mine.read(), two = theirs.read("/issues/4/")
        let (first, second) = try await (one, two)
        #expect(first.path == "/__world_preview" && second.path == "/issues/4/" && mine.path == "/__world_preview")
        let mark = await copy.mark()
        #expect(mark.contains("w|forum|okoro") && mark.contains("s|mail") && !mark.joined().contains(token))
        let page = try #require(view())
        #expect(try await page.evaluateJavaScript("window.sent === undefined && window.shutBy === undefined") as? Bool == true)
        copy.end()
        #expect(copy.state == .over && (try? copy.site("Forum", for: .you)) == nil)
        for _ in 0..<60 { if try await page.evaluateJavaScript("window.shutBy") as? Int == 1 { break }; try await Task.sleep(for: .milliseconds(50)) }
        #expect(try await page.evaluateJavaScript("window.shutBy") as? Int == 1)   // the Arena's own window was closed too
    }

    @Test func thereIsAReasonWhenThereIsNoCopy() async throws {
        let shelf = try await Shelf()
        func reason(_ html: String, _ scenario: String = "t2") async throws -> String {
            let (copy, _) = copy(html, shelf, scenario)
            defer { copy.end() }
            guard case .failed(let reason) = try await settled(copy) else { return "\(copy.state)" }
            return reason
        }
        #expect(try await reason(arena("show('<p>This world can’t be previewed as an outside person yet.</p><button>Try again</button>')")).contains("can’t be previewed as an outside person yet"))
        #expect(try await reason(arena("show('<p>You have three live copies already.</p><button>Try again</button>')")).contains("three live copies already"))
        #expect(try await reason(arena("").replacing("<button type=\"button\" onclick=\"look()\">Explore environment</button>", with: "")).contains("no button to explore"))
        #expect(try await reason(arena("").replacing(">New<", with: ">Old<")).contains("New button was not found"))
        #expect(try await reason(arena(""), "t9").contains("did not go to WB1S2"))
    }

    @Test func aSiteThatFailsForAMomentComesBack() async throws {
        let shelf = try await Shelf(), (copy, _) = copy(arena(ready), shelf)
        defer { copy.end() }
        #expect(try await settled(copy) == .open)
        shelf.isGone = true
        await #expect(throws: EngineError.self) { try await copy.site("Forum", for: .assistant).read() }
        shelf.isGone = false
        #expect(try await copy.site("Forum", for: .assistant).read("/issues/5").text == "Two sacks a day." && copy.state == .open)
        shelf.isGone = true
        await #expect(throws: EngineError.self) { try await copy.site("Forum", for: .assistant).read("/notes") }
        #expect(throws: EngineError.self) { try copy.site("Forum", for: .assistant) }
        #expect(copy.state == .over)
    }

    @Test func aCopyIsOverWhenItsWindowIsGone() async throws {
        let (copy, view) = copy(arena(ready), try await Shelf())
        defer { copy.end() }
        #expect(try await settled(copy) == .open, "\(copy.state)")
        try #require(view()).loadHTMLString("<p>Another page</p>", baseURL: ArenaPage.home)
        for _ in 0..<60 where copy.state == .open { try await Task.sleep(for: .milliseconds(50)) }
        #expect(copy.state == .over)
    }
}
