// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: One site of a scenario's made-up world, in a web view of its own: opening a page, reading it as text with numbered
//          links and controls, following one, going back. It stays on that site's own host, opens no windows and saves no files.
//          The address the Arena gives holds a token for the copy. That stays in here: it is taken out of every address, text and
//          sentence that leaves this file.
// SRP/DRY check: Pass - what is on the page is world-page.js; which sites there are is WorldCopy.
import AppKit
import WebKit

/// A page of a site, as text.
public struct WorldPage: Sendable, Equatable {
    public struct Link: Sendable, Equatable { public let ref, label, path: String }
    /// `isPlace` is true for one that seems to lead somewhere, such as a tab or a channel in the side bar.
    public struct Control: Sendable, Equatable { public let ref, label: String; public let isPlace: Bool }
    public let title, path, text: String
    public let links: [Link]
    public let controls: [Control]
}

@MainActor @Observable
public final class WorldSite: NSObject, WKNavigationDelegate, WKUIDelegate {
    public let name: String
    @ObservationIgnored public let view: WKWebView
    /// Where it is, without the token.
    public private(set) var path = ""
    public private(set) var isLoading = false
    public private(set) var canGoBack = false
    /// Something to know about the last thing that was tried, such as a link that leaves the world.
    public var note: String?
    /// The copy behind it did not answer, most often because it has run out.
    public private(set) var isOver = false

    @ObservationIgnored private let start: URL
    /// The values in the first address that open the copy.
    @ObservationIgnored private let secrets: [URLQueryItem]
    /// Addresses the site itself gave, by what is shown of them. They can hold a token, so they stay here.
    @ObservationIgnored private var known: [String: URL] = [:]
    @ObservationIgnored private var hasBegun = false
    @ObservationIgnored private var isBusy = false
    /// The page was refused for want of the token. Set by the answer, looked at by `go`.
    @ObservationIgnored private var isRefused = false
    @ObservationIgnored private var watch: [NSKeyValueObservation] = []
    private static let world = WKContentWorld.world(name: "SwanWorld")

    /// `settings` is shared by the sites of one copy only in what they store, which is gone when the copy is.
    public init(name: String, start: URL, settings: WKWebViewConfiguration = WKWebViewConfiguration()) throws {
        (self.name, self.start) = (name, start)
        secrets = URLComponents(url: start, resolvingAgainstBaseURL: false)?.queryItems?.filter { !($0.value ?? "").isEmpty } ?? []
        settings.preferences.inactiveSchedulingPolicy = .none
        settings.preferences.javaScriptCanOpenWindowsAutomatically = false
        settings.mediaTypesRequiringUserActionForPlayback = .all
        // One of its own, so that a second site made with the same settings does not get the helper twice.
        settings.userContentController = WKUserContentController()
        settings.userContentController.addUserScript(WKUserScript(source: try String(contentsOf: DashEngine.resource("world-page"), encoding: .utf8),
                                                                  injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Self.world))
        view = WKWebView(frame: NSRect(x: 0, y: 0, width: 1280, height: 900), configuration: settings)
        super.init()
        view.drawsWhileCovered()
        (view.navigationDelegate, view.uiDelegate, view.allowsBackForwardNavigationGestures) = (self, self, true)
        // A small app changes its address without loading a page.
        watch = [view.observe(\.url) { [weak self] _, _ in Task { @MainActor in self?.look() } }, view.observe(\.isLoading) { [weak self] _, _ in Task { @MainActor in self?.look() } },
                 view.observe(\.canGoBack) { [weak self] _, _ in Task { @MainActor in self?.look() } }]
    }

    private func look() { (path, isLoading, canGoBack) = (view.url.map(shown) ?? "", view.isLoading, view.canGoBack) }

    public func end() {
        watch = []
        (view.navigationDelegate, view.uiDelegate) = (nil, nil)
        view.stopLoading()
        view.removeFromSuperview()
    }

    // MARK: Addresses

    private static let telling = /(?i)(^|[-_.])(token|key|secret|sig|signature|auth|jwt|password)($|[-_.])|(token|secret|signature)$/
    private func isSecret(_ item: URLQueryItem) -> Bool {
        item.name.firstMatch(of: Self.telling) != nil || secrets.contains { $0.value == item.value && ($0.value?.count ?? 0) >= 6 }
    }
    /// The path and what else belongs to the place, never what opens the copy.
    func shown(_ url: URL) -> String {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return "/" }
        let left = parts.queryItems?.filter { !isSecret($0) } ?? []
        parts.queryItems = left.isEmpty ? nil : left
        let place = parts.fragment.flatMap { $0.hasPrefix("/") || $0.hasPrefix("!") ? "#\($0)" : nil } ?? ""   // the rest are places on the same page
        return clean((parts.percentEncodedPath.isEmpty ? "/" : parts.percentEncodedPath) + (parts.percentEncodedQuery.map { "?\($0)" } ?? "") + place)
    }
    /// A text without the token, should the page itself print it, and without any address that has one.
    func clean(_ text: String) -> String {
        var text = text
        for secret in secrets { if let value = secret.value, value.count >= 6 { text = text.replacingOccurrences(of: value, with: "…") } }
        return text.replacing(/(?i)([?&#][\w.-]*(?:token|secret|signature|jwt)=)[^&\s"'<>]+/) { "\($0.output.1)…" }
    }
    private func isHome(_ url: URL) -> Bool { url.scheme == start.scheme && url.host() == start.host() && url.port == start.port }

    private func address(_ path: String) throws -> URL {
        if let known = known[path] { return known }
        guard let url = URL(string: path, relativeTo: start)?.absoluteURL, isHome(url) else {
            throw EngineError(message: "\(clean(path)) is not on \(name). Use a path on this site, such as /, or one that a page of it links to.")
        }
        return shown(url) == shown(start) ? start : url
    }

    // MARK: Moving

    /// One thing at a time. Two at once would take the page away from under each other.
    private func inLine<Value>(_ work: () async throws -> Value) async throws -> Value {
        while isBusy { try await Task.sleep(for: .milliseconds(40)) }
        isBusy = true
        defer { isBusy = false }
        return try await work()
    }

    /// Shows the first page, once.
    public func begin() {
        guard !hasBegun else { return }
        hasBegun = true
        view.load(URLRequest(url: start))
    }
    public func home() { (hasBegun, note) = (true, nil); view.load(URLRequest(url: start)) }
    public func back() { note = nil; view.goBack() }
    public func reload() { note = nil; view.reload() }

    /// The page that is showing, or another of this site, once it stands still. `withNumbers` puts [L1] and [B1] in the text.
    public func read(_ path: String? = nil, withNumbers: Bool = true) async throws -> WorldPage {
        try await inLine {
            if let path { try await go(address(path)) } else if !hasBegun { try await go(start) }
            return try await readNow(withNumbers)
        }
    }

    /// Follows a link or presses a control by its number from the last reading, and reads what is there then.
    public func press(_ ref: String) async throws -> WorldPage {
        try await inLine {
            note = nil
            let answer: Pressed = try await ask("press", ref.uppercased().filter { $0.isLetter || $0.isNumber })
            if let problem = answer.problem { throw EngineError(message: clean(problem)) }
            if let address = answer.address.flatMap(URL.init(string:)) { try await go(address) } else { try await settle() }
            if let note { throw EngineError(message: note) }
            return try await readNow(true)
        }
    }

    private func go(_ url: URL) async throws {
        (hasBegun, note, isRefused) = (true, nil, false)
        view.load(URLRequest(url: url))
        try await settle()
        // Some sites want the token with every address and not only with the first.
        if isRefused, url != start, !secrets.isEmpty, var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) {
            parts.queryItems = (parts.queryItems ?? []).filter { !isSecret($0) } + secrets
            isRefused = false
            if let again = parts.url { view.load(URLRequest(url: again)); try await settle() }
        }
        if isRefused { throw EngineError(message: "\(name) does not let a visitor open \(shown(url)).") }
        if let note { throw EngineError(message: note) }
    }

    /// Until nothing has loaded and the address has stayed the same for a moment.
    private func settle() async throws {
        var last = view.url, quiet = 0
        try await Task.sleep(for: .milliseconds(60))   // a load begins a little after it is asked for
        for _ in 0..<300 {   // half a minute
            try checkIsThere()
            let isStill = !view.isLoading && view.url == last
            (quiet, last) = (isStill ? quiet + 1 : 0, view.url)
            if quiet >= 4 { return }
            try await Task.sleep(for: .milliseconds(100))
        }
    }
    private func checkIsThere() throws { if isOver { throw Self.gone(name) } }
    static func gone(_ name: String) -> EngineError { EngineError(message: "\(name) cannot be reached in this copy of the world. Try once more; if it stays like that, the copy has run out, and a new one can be opened.") }

    // MARK: Reading

    private struct Read: Decodable {
        struct Link: Decodable { let ref, label, address: String }
        struct Control: Decodable { let ref, label: String; let isPlace: Bool }
        let title, address, text: String, links: [Link], controls: [Control], isLoading: Bool
    }
    private struct Pressed: Decodable { let problem, address: String? }

    /// A site draws itself after it has loaded, so this waits until the text is there and stays the same.
    private func readNow(_ withNumbers: Bool) async throws -> WorldPage {
        var last: Read?, failure: (any Error)?, isSame = false
        let end = Date.now + 12
        while !isSame, .now < end {
            try checkIsThere()
            do {
                let now: Read = try await ask("read", withNumbers)
                isSame = !now.isLoading && now.text == last?.text && now.address == last?.address
                last = now
            } catch is CancellationError { throw CancellationError() } catch { failure = error }   // it was going to another page just then
            if !isSame { try await Task.sleep(for: .milliseconds(350)) }
        }
        guard let read = last else { throw failure ?? EngineError(message: "\(name) did not answer.") }
        let links = read.links.compactMap { link -> WorldPage.Link? in
            guard let url = URL(string: link.address) else { return nil }
            let path = shown(url)
            known[path] = url
            return .init(ref: link.ref, label: clean(link.label), path: path)
        }
        return WorldPage(title: clean(read.title), path: URL(string: read.address).map(shown) ?? path, text: clean(read.text), links: links,
                         controls: read.controls.map { .init(ref: $0.ref, label: clean($0.label), isPlace: $0.isPlace) })
    }

    /// Never waits for ever: a page that hangs does not answer at all.
    private func ask<Answer: Decodable>(_ name: String, _ value: Any) async throws -> Answer {
        var outcome: Result<Answer, any Error>?
        Task {
            do {
                let said = try await view.callAsyncJavaScript("return SwanWorld.call(name, value)", arguments: ["name": name, "value": value], in: nil, contentWorld: Self.world)
                outcome = .success(try JSONDecoder().decode(Answer.self, from: Data((said as? String ?? "").utf8)))
            } catch { outcome = .failure(error) }
        }
        for _ in 0..<600 where outcome == nil { try await Task.sleep(for: .milliseconds(25)) }
        do {
            guard let outcome else { throw CocoaError(.userCancelled) }
            return try outcome.get()
        } catch {
            // The browser's own words can hold an address.
            throw EngineError(message: "\(self.name) did not answer. Try again, or open its first page.")
        }
    }

    // MARK: What a browser is asked

    /// Only its own pages. Frames inside a page may also be written into it.
    public func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, !action.shouldPerformDownload else { return .cancel }
        if action.targetFrame?.isMainFrame == false { return isHome(url) || ["about", "data", "blob"].contains(url.scheme) ? .allow : .cancel }
        if isHome(url) || url.absoluteString == "about:blank" { return .allow }
        note = "That link leaves this world, so it was not opened."
        return .cancel
    }

    public func webView(_ view: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard response.isForMainFrame else { return response.canShowMIMEType ? .allow : .cancel }
        let answer = response.response as? HTTPURLResponse, code = answer?.statusCode ?? 200
        // What stands in front of the copy answers like this once the copy is gone.
        if [410, 502, 503, 504].contains(code) || code >= 400 && response.response.url.map(shown) == shown(start) { isOver = true; return .cancel }
        if [401, 403].contains(code) { isRefused = true }
        if !response.canShowMIMEType || answer?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true {
            note = "That is a file to download and not a page, so it was not opened."
            return .cancel
        }
        return .allow
    }

    public func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        let error = error as NSError
        guard error.domain == NSURLErrorDomain, error.code != NSURLErrorCancelled else { return }
        if error.code == NSURLErrorNotConnectedToInternet { note = "The Mac is not connected to the internet." } else { isOver = true }
    }

    public func webViewWebContentProcessDidTerminate(_ view: WKWebView) { view.reload() }

    /// No second window. What would open in one opens here, if it is a page of this site.
    public func webView(_ view: WKWebView, createWebViewWith settings: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url, isHome(url) { view.load(action.request) }
        return nil
    }

    /// Only you are asked, in your own window. A page that is read for an assistant gets no for an answer.
    private var isYours: Bool { view.window?.canBecomeKey == true }
    public func webView(_ view: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async { if isYours { _ = question(message, ["OK"]) } }
    public func webView(_ view: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool { isYours && question(message, ["OK", "Cancel"]) }
    private func question(_ message: String, _ buttons: [String]) -> Bool {
        let alert = NSAlert()
        (alert.messageText, alert.informativeText) = ("\(name) in this world says", clean(message))
        buttons.forEach { alert.addButton(withTitle: $0) }
        return alert.runModal() == .alertFirstButtonReturn
    }
    public func webView(_ view: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin, initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision { .deny }
}
