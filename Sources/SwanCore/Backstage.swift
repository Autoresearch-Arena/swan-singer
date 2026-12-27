// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: Keeps web pages awake that nobody is looking at. The Mac slows a page down and stops drawing it when it is in no window,
//          off the screen or behind another window: its timers tick once a second and nothing that moves ever arrives. The live
//          copy of a world and the small apps in it need both. So such pages stand in one window that is on the screen, clear, and
//          lets every click through. Measured on macOS 27 on 27 December 2026: only that keeps a page at full speed.
// SRP/DRY check: Pass - only where a page stands; the tabs behind yours only hold a form and do without it.
import AppKit
import WebKit

@MainActor
public final class Backstage {
    private static var window: NSWindow?

    /// A view that is already on its way into another window is taken from there.
    public static func hold(_ view: WKWebView) {
        let stage = window ?? make()
        view.frame = NSRect(x: 0, y: 0, width: 1280, height: 900)
        view.autoresizingMask = []
        stage.contentView?.addSubview(view)
        stage.orderFrontRegardless()
    }

    /// Takes a view away, if it still stands here. The window goes with the last one.
    public static func drop(_ view: WKWebView) {
        guard let window, let stage = window.contentView else { return }
        if view.superview === stage { view.removeFromSuperview() }
        if stage.subviews.isEmpty { window.close(); self.window = nil }
    }

    private static func make() -> NSWindow {
        // A corner on the screen is enough, and leaves the least in the way of anything. Clear of the Dock, which could cover it.
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 900), size = NSSize(width: 1280, height: 900)
        let made = NSPanel(contentRect: NSRect(x: screen.minX - size.width + 10, y: screen.minY - size.height + 10, width: size.width, height: size.height),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        (made.isReleasedWhenClosed, made.hidesOnDeactivate, made.isExcludedFromWindowsMenu) = (false, false, true)
        (made.alphaValue, made.ignoresMouseEvents, made.level) = (0, true, .floating)
        made.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        // Hidden with the app, the pages would all but stand still, and putting the next one here would bring the whole app back.
        made.canHide = false
        made.setAccessibilityElement(false)
        window = made
        return made
    }
}
