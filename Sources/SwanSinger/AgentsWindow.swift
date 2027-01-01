// Author: Claude Opus 5.6, on behalf of Mark Barney
// Date: 1-January-2027
// PURPOSE: The agents' window: a second window with the tabs that assistants work in, so that they and the owner never share a
//          page, a strip of tabs or a click. It opens by itself when an assistant first needs it, on the main display, which is the
//          one with the menu bar, and after that wherever you put it. It never takes the keyboard and never brings the app to the
//          front by itself; it may stand behind other windows, as the pages in it go on working there. Click in it and it is a
//          window like any other. Made with AppKit and not as a scene, because opening a scene brings the app to the front.
//          Keeps its place in the settings under agentsWindowFrame, once you have moved it.
// SRP/DRY check: Pass - only the window and what stands in it; the tabs are ArenaTabs, their row ArenaTabRow, a page PagePane.
//          Backstage is another thing: an unseen place for the copies of worlds.
import AppKit
import SwiftUI

@MainActor
final class AgentsWindow: NSObject, NSWindowDelegate {
    weak var desk: Desk?
    /// Nil until it was opened once.
    private(set) var window: NSWindow?
    private static let place = "agentsWindowFrame"
    /// It is being put somewhere by the app or the Mac, and not by you.
    private var isPlacing = false
    private var keeping: Task<Void, Never>?

    /// Puts it on the screen, if it is not there, without taking the keyboard. One that is there stays where it is, also behind others.
    func open() {
        guard let desk else { return }
        let window = window ?? make(desk)
        guard !window.isVisible else { return }
        settle(window)
        window.orderFront(nil)
        // Should the Mac not do that for an app that is behind, it is told to. This takes no keyboard either.
        if !window.isVisible { window.orderFrontRegardless() }
    }

    /// You asked to see it.
    func show() {
        open()
        if let now = desk?.agents.current { desk?.agents.show(now) }   // its page may not be open yet
        NSApp.activate()
        (window as? Window)?.invite()
    }

    private func make(_ desk: Desk) -> NSWindow {
        // Without a button to minimize it: a page in the Dock cannot be clicked. Closing it is fine, as it opens again when it is needed.
        let made = Window(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 860), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        made.title = "Agents"
        (made.isReleasedWhenClosed, made.tabbingMode, made.delegate) = (false, .disallowed, self)
        // Hidden along with the app, its pages could not be clicked either.
        made.canHide = false
        made.minSize = NSSize(width: 640, height: 420)
        let content = NSHostingView(rootView: AgentsView(desk: desk).environment(desk).tint(Palette.control))
        content.sizingOptions = []   // its size is yours, whatever is in it
        made.contentView = content
        window = made
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        return made
    }

    // MARK: Its place

    /// Where you put it last, if that is still on a screen, and otherwise in the middle of the main display.
    private func settle(_ window: NSWindow) {
        isPlacing = true
        defer { isPlacing = false }
        if let kept = UserDefaults.standard.string(forKey: Self.place).map(NSRectFromString), kept.width > 100,
           NSScreen.screens.contains(where: { $0.visibleFrame.intersection(kept).width > 100 && $0.visibleFrame.intersection(kept).height > 100 }) {
            window.setFrame(kept, display: false)
            return
        }
        // The first one has the menu bar. NSScreen.main is the one you are typing on, which is just where this must not go.
        guard let room = NSScreen.screens.first?.visibleFrame else { return }
        let size = NSSize(width: min(1200, room.width), height: min(860, room.height))
        window.setFrame(NSRect(x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width, height: size.height), display: false)
    }

    /// Another display is the main one now, or one has gone. The Mac moves windows about then, and that is not your choice.
    @objc private func screensChanged() {
        keeping?.cancel()
        if let window, window.isVisible { settle(window) }
    }

    func windowDidMove(_ notification: Notification) { keepPlace() }
    func windowDidResize(_ notification: Notification) { keepPlace() }

    private func keepPlace() {
        guard !isPlacing else { return }
        keeping?.cancel()
        // A moment later, so that a move which comes with a change of displays is not taken for yours.
        keeping = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(1))) != nil, let window = self?.window, window.isVisible else { return }
            UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: Self.place)
        }
    }

    /// Takes the keyboard only after you clicked in it, or asked for it. Otherwise the Mac would hand it the keyboard whenever another
    /// window of the app closes. The clicks of the agents go straight to the page and not through here.
    private final class Window: NSWindow {
        private var isInvited = false
        override var canBecomeKey: Bool { isInvited }
        override var canBecomeMain: Bool { isInvited }

        func invite() {
            isInvited = true
            makeKeyAndOrderFront(nil)
        }
        override func sendEvent(_ event: NSEvent) {
            if [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type), !isKeyWindow { invite() }
            super.sendEvent(event)
        }
        override func resignKey() {
            super.resignKey()
            // A question on it has the keyboard for now, and gives it back.
            if attachedSheet == nil { isInvited = false }
        }
    }
}

/// What stands in the window: the agents' tabs, and the page of the one in front or of the one that is being clicked.
private struct AgentsView: View {
    let desk: Desk

    var body: some View {
        let agents = desk.agents
        VStack(spacing: 0) {
            if let shown = agents.clicking ?? agents.current {
                ArenaTabRow(tabs: agents)
                PagePane(model: shown)
            } else {
                EmptyPane(emoji: Emoji.tool, title: "No agent has a tab open", text: "The tabs that assistants work in are here, apart from yours.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.panel)
        // What the page in front has read goes to the Dossier and the workbench, as it does from your own.
        .onChange(of: agents.current?.challenge?.scenarios, initial: true) { if let challenge = agents.current?.challenge { desk.dossier.learn(challenge); desk.workbench.learn(challenge) } }
    }
}
