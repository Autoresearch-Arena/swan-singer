// Author: Claude Opus 5.6 (Low, later Max, then Low)
//         What an agent's page opens stays at the agents' window, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 1-January-2027
// PURPOSE: What a browser does around a page: sign-in windows, links that open elsewhere, the page's own
//          questions, and choosing a file to upload. Every answer comes from you.
//          For a page in the agents' window all of these open at that window. They do not take your keyboard, and your own window
//          goes on working while one waits for an answer.
// SRP/DRY check: Pass - nothing here reads or changes the Arena page.
import AppKit
import SwanCore
import WebKit

@MainActor
final class ArenaWindows: NSObject, WKNavigationDelegate, WKUIDelegate {
    private let began, loaded: () -> Void
    private let failed: (String, URL?) -> Void
    /// The agents' window, for a page that is in it. Nil for a page of yours.
    private let agents: () -> NSWindow?
    private var windows: [WKWebView: NSWindow] = [:]
    /// Questions that hang on the agents' window and wait for an answer.
    private var sheets: [NSWindow] = []
    init(began: @escaping () -> Void, loaded: @escaping () -> Void, failed: @escaping (String, URL?) -> Void, agents: @escaping () -> NSWindow? = { nil }) {
        (self.began, self.loaded, self.failed, self.agents) = (began, loaded, failed, agents)
    }

    func webView(_ view: WKWebView, didCommit navigation: WKNavigation!) { if windows[view] == nil { began() } }

    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
        if let window = windows[view] { window.title = view.url?.host() ?? "" } else { loaded() }
    }

    /// The page never arrived. Without this the space would just stay blank.
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let error = error as NSError
        // Going somewhere else before the first page arrives also lands here, and is no problem.
        guard windows[view] == nil, error.domain == NSURLErrorDomain, error.code != NSURLErrorCancelled else { return }
        failed(error.localizedDescription, error.userInfo[NSURLErrorFailingURLErrorKey] as? URL)
    }

    func webViewWebContentProcessDidTerminate(_ view: WKWebView) { view.reload() }

    /// A page asking for a new window. Sign-in needs a real one; an ordinary link goes to your usual browser.
    func webView(_ view: WKWebView, createWebViewWith settings: WKWebViewConfiguration, for action: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.navigationType == .linkActivated, let url = action.request.url, ["https", "http"].contains(url.scheme) {
            if url.host() == ArenaPage.home.host() { view.load(action.request) } else {
                let settings = NSWorkspace.OpenConfiguration()
                settings.activates = agents() == nil   // for an agent the browser stays behind
                NSWorkspace.shared.open(url, configuration: settings)
            }
            return nil
        }
        let popup = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 680), configuration: settings)
        (popup.uiDelegate, popup.navigationDelegate) = (self, self)
        let window = NSWindow(contentRect: popup.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = action.request.url?.host() ?? "Sign in"   // so you can see whose page is asking
        window.contentView = popup
        if let agents = agents() {
            window.setFrameOrigin(NSPoint(x: agents.frame.midX - window.frame.width / 2, y: agents.frame.midY - window.frame.height / 2))
            window.canHide = false
            window.orderFront(nil)
        } else {
            window.center()
            window.makeKeyAndOrderFront(nil)
        }
        windows[popup] = window
        return popup
    }

    /// The tab they belong to is closing.
    func closeAll() {
        windows.values.forEach { $0.close() }
        windows = [:]
        for sheet in sheets { sheet.sheetParent?.endSheet(sheet, returnCode: .cancel) }
    }

    func webViewDidClose(_ view: WKWebView) { windows.removeValue(forKey: view)?.close() }

    // Without these three, the page's questions would be answered "no" without you seeing them.

    func webView(_ view: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        _ = await ask(message, frame, buttons: ["OK"])
    }

    func webView(_ view: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await ask(message, frame, buttons: ["OK", "Cancel"]) == .alertFirstButtonReturn
    }

    func webView(_ view: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        let said = if let window = agents() { await hang(panel, on: window) { panel.beginSheetModal(for: window, completionHandler: $0) } } else { panel.runModal() }
        return said == .OK ? panel.urls : nil
    }

    private func ask(_ message: String, _ frame: WKFrameInfo, buttons: [String]) async -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = "\(frame.securityOrigin.host) says"
        alert.informativeText = message
        buttons.forEach { alert.addButton(withTitle: $0) }
        guard let window = agents() else { return alert.runModal() }
        return await hang(alert.window, on: window) { alert.beginSheetModal(for: window, completionHandler: $0) }
    }

    /// Hangs a question on the agents' window and waits for the answer. Should it have taken the keyboard, you get that back.
    private func hang(_ sheet: NSWindow, on window: NSWindow, _ begin: (@escaping (NSApplication.ModalResponse) -> Void) -> Void) async -> NSApplication.ModalResponse {
        let yours = NSApp.keyWindow
        sheets.append(sheet)
        defer { sheets.removeAll { $0 === sheet } }
        return await withCheckedContinuation { answer in
            begin { answer.resume(returning: $0) }
            if let yours, yours !== window, NSApp.keyWindow !== yours { yours.makeKey() }
        }
    }
}
