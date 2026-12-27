// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: Checks that text in the page's own form is there again after the app or the page was gone, in its own tab, and only
//          then: not after it was sent, emptied or closed, and never over other text. On the made-up page of ArenaTabsTests, with a
//          folder of its own for each test, so nothing here touches the app's own files or the Arena.
// SRP/DRY check: Pass - what is kept, and its file, are KeptFormTests; the page and the app without its windows are ArenaTabsTests.
import Foundation
import SwanCore
import Testing
import WebKit
@testable import SwanSinger

private let odd = "e\u{301} é 🧑🏽‍🎤\n{{org.name}} `x`"

@MainActor private func bench() -> Bench { Bench(forms: FileManager.default.temporaryDirectory.appending(path: "swan-keep-\(UUID().uuidString)")) }
@MainActor private func end(_ bench: Bench) {
    bench.done()
    try? FileManager.default.removeItem(at: bench.forms!)
}
@MainActor private func values(_ tab: ArenaModel) async throws -> [String] { try await #require(tab.page).form().fields.map(\.value) }
@MainActor @discardableResult private func js(_ tab: ArenaModel, _ text: String) async throws -> Any? { try await #require(tab.page).view.evaluateJavaScript(text) }
/// As if typed on the page: the app is told nothing.
@MainActor private func type(_ title: String, _ body: String, on tab: ArenaModel) async throws {
    _ = try await #require(tab.page).view.callAsyncJavaScript("document.querySelector('input').value = title; document.querySelector('textarea').value = body", arguments: ["title": title, "body": body], in: nil, contentWorld: .page)
}
/// Until nothing is going on and nothing is still to come.
@MainActor private func quiet(_ tab: ArenaModel) async throws {
    for _ in 0..<200 where tab.busy || tab.form == nil || tab.arrival.map({ !$0.needsForm && !$0.needsScreen }) == true { try await Task.sleep(for: .milliseconds(50)) }
}

@MainActor @Test func typedTextIsBackAfterTheAppWasGone() async throws {
    let bench = bench()
    defer { end(bench) }
    try await bench.start()
    let first = bench.tabs.front, second = try #require(bench.tabs.add(named: "Behind", at: "t2", inFront: false)), third = try #require(bench.tabs.add(at: "t2", inFront: false))
    try await bench.tabs.ready(second)
    second.start()
    try await quiet(second)
    try await type("Hello", odd, on: first)
    try await type("Two", "Behind", on: second)
    await first.lookNow()
    await second.lookNow()
    // Unsent text of the app's own beside it, in a box that has other text on the page.
    first.readForm()
    try await quiet(first)
    first.write("Draft", in: try #require(first.form?.fields[0]))

    bench.restart()   // as after a crash: nothing was said to anybody
    let tabs = bench.tabs, front = tabs.front
    #expect(front.arrival?.kept != nil && tabs.list[1].state == .changed && tabs.list[2].arrival?.kept == nil)
    let list = try await bench.use("tabs").text
    #expect(list.contains("2. Behind | T2 | Red Fish | page not open yet | holds text in 2 boxes from before, which goes back in the form by itself"), "\(list)")
    #expect(await tabs.list[1].unsent() != nil)
    try await bench.start()
    try await quiet(front)
    let now = try await values(front)
    #expect(now[0] == "Hello" && now[1].utf8.elementsEqual(odd.utf8) && front.problem == nil, "\(now) \(front.problem ?? "")")
    let box = try #require(front.form?.fields[0])
    #expect(front.text(box) == "Draft" && !front.clashes(box) && front.drafts.count == 1 && front.replacedHere.isEmpty)
    // The one behind gets its own by itself. The one without text stays closed.
    for _ in 0..<200 where tabs.list[1].page == nil || tabs.list[1].arrival != nil { try await Task.sleep(for: .milliseconds(50)) }
    #expect(try await values(tabs.list[1]) == ["Two", "Behind"])
    #expect(tabs.list[2].tab == third.tab && tabs.list[2].page == nil && tabs.front === front)
    #expect(front.keptHere.isEmpty && front.keeping.waiting.isEmpty && front.keeping.page != nil)
    #expect(try await js(front, "window.sent") as? Int == 0)
}

@MainActor @Test func theLastWordsBeforeAQuitCount() async throws {
    let bench = bench()
    defer { end(bench) }
    try await bench.start()
    try await type("Late", "Words", on: bench.tabs.front)
    let began = Date.now
    await bench.tabs.lastLook()
    #expect(began.timeIntervalSinceNow > -2)
    bench.restart()
    try await bench.start()
    try await quiet(bench.tabs.front)
    #expect(try await values(bench.tabs.front) == ["Late", "Words"])
    // Emptied by hand: gone, also next time.
    try await type("", "", on: bench.tabs.front)
    await bench.tabs.front.lookNow()
    #expect(bench.tabs.front.keeping.isEmpty)
    bench.restart()
    #expect(bench.tabs.front.arrival?.kept == nil)
    #expect(try FileManager.default.contentsOfDirectory(atPath: bench.forms!.path).isEmpty)
}

@MainActor @Test func aPageThatIsLoadedAgainGetsItsTextBack() async throws {
    let bench = bench(), tabs = bench.tabs
    defer { end(bench) }
    try await bench.start()
    let tab = tabs.front, page = try #require(tab.page)
    try await type("One", "Two", on: tab)
    await tab.lookNow()
    tabs.shared.load(page.view, try #require(page.view.url))
    for _ in 0..<100 where tab.arrival == nil { try await Task.sleep(for: .milliseconds(20)) }
    try await quiet(tab)
    #expect(try await values(tab) == ["One", "Two"])
    #expect(tab.arrival == nil && tab.keeping.waiting.isEmpty)
}

/// Sent text never comes back, whether the app pressed Send or you did, on the page.
@MainActor @Test func sentTextDoesNotComeBack() async throws {
    let bench = bench()
    defer { end(bench) }
    bench.html = bench.html.replacing("window.sent++; return false", with: "window.sent++; attempt(); run(true); return false")
    bench.desk.tries.use(folder: bench.forms!.appending(path: "Tries"))
    bench.openWindow()
    try await bench.start()
    let tab = bench.tabs.front
    #expect(try await !bench.use("write", ["boxes": ["Ticket #1: title": "One", "Ticket #1: body": "Two"]]).failed)
    #expect(tab.keeping.page != nil)
    let status = try await bench.use("status").text
    #expect(status.contains("The page lets the form be sent.") && !status.lowercased().contains("energy") && !status.lowercased().contains("cost"))
    let sent = try await bench.use("send")
    #expect(!sent.failed && sent.text.hasPrefix("Sent to Red Fish.") && !sent.text.lowercased().contains("energy") && !sent.text.lowercased().contains("cost"), "\(sent.text)")
    #expect(try await js(tab, "window.sent") as? Int == 1)
    #expect(tab.keeping.isEmpty && tab.arrival == nil)
    await tab.lookNow()
    bench.restart()
    #expect(bench.tabs.front.arrival?.kept == nil)

    // On the page itself.
    try await bench.start()
    let again = bench.tabs.front
    try await type("Three", "Four", on: again)
    await again.lookNow()
    #expect(again.keeping.page != nil)
    try await js(again, "document.querySelector('form').requestSubmit()")
    await again.lookNow()
    #expect(again.keeping.isEmpty)

    // The app was gone between the press and the answer: nobody knows, so it is in reach and does not go in by itself.
    try await js(again, "run(false); form()")
    try await type("Five", "Six", on: again)
    again.willSend(try await #require(again.page).form())
    bench.restart()
    try await bench.start()
    try await quiet(bench.tabs.front)
    #expect(try await values(bench.tabs.front) == ["", ""])
    #expect(bench.tabs.front.keptHere.first?.why?.contains("Look at Attempts") == true)
}

/// An old attempt in the form's place is not a send. The text stays in reach, but does not come back by itself.
@MainActor @Test func aFormThatWasLeftIsStillInReach() async throws {
    let bench = bench()
    defer { end(bench) }
    try await bench.start()
    let tab = bench.tabs.front
    try await type("One", "Two", on: tab)
    await tab.lookNow()
    try await js(tab, "attempt()")
    await tab.lookNow()
    #expect(tab.keeping.page != nil)   // it may be a run that does not show yet
    await tab.lookNow()
    #expect(tab.keeping.page == nil && tab.keptHere.count == 1)
    tab.bringBack(try #require(tab.keptHere.first))
    try await quiet(tab)
    #expect(try await values(tab) == ["One", "Two"])
    #expect(tab.keptHere.isEmpty)

    // The same for another scenario: it shows only at its own.
    tab.pick("t2")
    try await quiet(tab)
    #expect(tab.keeping.waiting.count == 1 && tab.keptHere.isEmpty)
    #expect(await tab.unsent() != nil)
    tab.pick("t1")
    try await quiet(tab)
    #expect(try await values(tab) == ["", ""])
    #expect(tab.keptHere.count == 1)
    #expect(try await bench.use("form").text.contains("Ticket #1: body\n```text\nTwo\n```"))
    #expect(try await !bench.use("write", ["boxes": ["Ticket #1: title": "One", "Ticket #1: body": "Two"]]).failed)
    #expect(tab.keptHere.isEmpty)
}

@MainActor @Test func textThatThePageHasItselfWins() async throws {
    let bench = bench()
    defer { end(bench) }
    try await bench.start()
    try await type("Mine", "Mine", on: bench.tabs.front)
    await bench.tabs.front.lookNow()
    let own = bench.html.replacing("form();\n</script>", with: "form(); document.querySelector('textarea').value = 'The page';\n</script>")
    #expect(own != bench.html)
    bench.html = own
    bench.restart()
    try await bench.start()
    let tab = bench.tabs.front
    try await quiet(tab)
    #expect(try await values(tab) == ["", "The page"])
    #expect(tab.keptHere.first?.filled.count == 2 && tab.keptHere.first?.why != nil && tab.note != nil)
    tab.bringBack(try #require(tab.keptHere.first))
    try await quiet(tab)
    #expect(try await values(tab) == ["Mine", "Mine"])
    #expect(tab.keptHere.isEmpty && tab.replacedHere.map(\.text) == ["The page"])
}

/// The page opens your last attempt at a scenario. New brings the form; without that button the text waits, also over another start.
@MainActor @Test func anAttemptMakesWayOrTheTextWaits() async throws {
    let bench = bench()
    defer { end(bench) }
    try await bench.start()
    bench.tabs.front.pick("t3")
    try await quiet(bench.tabs.front)
    try await js(bench.tabs.front, "form()")
    try await type("One", "Two", on: bench.tabs.front)
    await bench.tabs.front.lookNow()
    let html = bench.html
    bench.html = html.replacing(">New</button>", with: ">Again</button>")
    for _ in 0..<2 {
        bench.restart()
        try await bench.start()
        try await quiet(bench.tabs.front)
        #expect(bench.tabs.front.arrival?.needsForm == true && bench.tabs.front.scenarioID == "t3")
        await bench.tabs.lastLook()
    }
    bench.html = html
    bench.restart()
    try await bench.start()
    try await quiet(bench.tabs.front)
    #expect(try await values(bench.tabs.front) == ["One", "Two"])
    #expect(bench.tabs.front.arrival == nil)
}

/// A surface that has to be added needs the page on the screen. After a start the tab behind waits with it until it is used.
@MainActor @Test func aTabBehindNeverTakesTheScreenByItself() async throws {
    let bench = bench()
    defer { end(bench) }
    bench.openWindow()
    try await bench.start()
    #expect(try await !bench.use("new_tab", ["scenario": "T2"]).failed)
    #expect(try await !bench.use("write", ["tab": 2, "boxes": ["Ticket #1: title": "One", "Comment #1: body": odd]]).failed)
    bench.restart()
    bench.openWindow()
    let tabs = bench.tabs, behind = tabs.list[1]
    var shown: Set<UUID> = []
    let watching = Task { while !Task.isCancelled { shown.insert(tabs.shown.tab); try? await Task.sleep(for: .milliseconds(20)) } }
    try await bench.start()
    for _ in 0..<200 where behind.arrival?.needsScreen != true { try await Task.sleep(for: .milliseconds(50)) }
    watching.cancel()
    #expect(shown == [tabs.front.tab] && behind.arrival?.needsScreen == true && behind.keeping.waiting.count == 1)
    let form = try await bench.use("form", ["tab": 2])
    #expect(!form.failed && form.text.contains("Comment #1: body"), "\(form.text)")
    let now = try await values(behind)
    #expect(now[0] == "One" && now[3].utf8.elementsEqual(odd.utf8) && behind.arrival == nil && behind.keeping.waiting.isEmpty)
}

@MainActor @Test func aClosedTabKeepsNothingAndACopyIsKeptAtOnce() async throws {
    let bench = bench(), tabs = bench.tabs
    defer { end(bench) }
    try await bench.start()
    let first = tabs.front
    try await type("One", odd, on: first)
    let copy = try #require(try await tabs.copy(first).first)
    #expect(copy.keeping.page?.filled.count == 2 && copy.keeping.waiting.isEmpty && copy.problem == nil)
    #expect(try FileManager.default.contentsOfDirectory(atPath: bench.forms!.path).count == 2)
    tabs.drop(copy.tab)
    #expect(try FileManager.default.contentsOfDirectory(atPath: bench.forms!.path) == ["\(first.tab).json"])
}

@MainActor @Test func aFileThatCannotBeReadStaysAndIsSaid() async throws {
    let bench = bench()
    defer { end(bench) }
    try await bench.start()
    try await type("One", "Two", on: bench.tabs.front)
    await bench.tabs.front.lookNow()
    let file = bench.forms!.appending(path: "\(bench.tabs.front.tab).json"), folder = bench.forms!.path
    try Data("not a form".utf8).write(to: file)
    bench.restart()
    #expect(bench.tabs.front.keepTrouble != nil)
    try await bench.start()
    try await type("Three", "", on: bench.tabs.front)
    await bench.tabs.front.lookNow()
    let aside = try FileManager.default.contentsOfDirectory(atPath: folder).first { $0.hasPrefix("unreadable") }
    #expect(try Data(contentsOf: bench.forms!.appending(path: try #require(aside))) == Data("not a form".utf8))
    #expect(bench.tabs.front.keepTrouble?.contains(aside ?? "-") == true && bench.tabs.front.keeping.page != nil)
}
