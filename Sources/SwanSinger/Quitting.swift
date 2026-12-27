// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: Holds a quit for a moment, so that the last words typed on the Arena page can be read before the page is gone. It
//          never holds it for longer than two seconds, whatever a page does.
// SRP/DRY check: Pass - only the waiting; what is read is ArenaTabs.lastLook, and the rest is saved in SwanSingerApp as before.
import AppKit

@MainActor
final class Quitting: NSObject, NSApplicationDelegate {
    var before: (() async -> Void)?
    var most = 2.0
    private var isWaiting = false

    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        guard let before else { return .terminateNow }
        guard !isWaiting else { return .terminateLater }
        isWaiting = true
        Task {
            await before()
            quit(app)
        }
        // A quit that was itself asked for from a task keeps every other task from running, and so the one above. A timer runs all the same.
        let timer = Timer(timeInterval: most, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.quit(app) } }
        for mode in [RunLoop.Mode.common, .modalPanel] { RunLoop.main.add(timer, forMode: mode) }
        return .terminateLater
    }

    /// Once, whoever is first.
    private func quit(_ app: NSApplication) {
        guard isWaiting else { return }
        isWaiting = false
        app.reply(toApplicationShouldTerminate: true)
    }
}
