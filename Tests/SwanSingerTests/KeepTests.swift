// Author: Claude Opus 5.6 High; what can go wrong on the way by Claude Opus 5.6 Low, on behalf of Mark Barney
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

// MARK: What can go wrong on the way

/// Runs `script` before every question for the attempts, such as a wait, or an answer of its own.
private func onAttempts(_ script: String) -> String {
    """
    { let real; Object.defineProperty(globalThis, 'fetch', { configurable: true, get: () => real, set: (next) => {
      real = async (path) => { if (path.includes('__data.json')) return next(path); const answer = await next(path); \(script); return answer; }; } }); }
    """
}
private let oneTwo = ["Ticket #1: title": "One", "Ticket #1: body": "Two"]
/// The page as it is when the attempt at T3 is still running.
@MainActor private func stillRunning(_ bench: Bench) {
    bench.html = bench.html.replacing("b.dataset.behaviorId === 't3' ? attempt() : form();", with: "if (b.dataset.behaviorId === 't3') { attempt(); run(true); } else { run(false); form(); }")
}
/// The front tab at T3, with this typed in an empty form there.
@MainActor private func typeAtThree(_ title: String, _ body: String, _ bench: Bench) async throws {
    let tab = bench.tabs.front
    if tab.scenarioID != "t3" {
        tab.pick("t3")
        try await quiet(tab)
    }
    try await js(tab, "run(false); form()")
    try await type(title, body, on: tab)
    await tab.lookNow()
}

/// The start goes on for a while after the text is back. If the app goes away then, the text is still kept.
@MainActor @Test func textIsKeptWhileTheStartGoesOn() async throws {
    let bench = bench()
    defer { end(bench) }
    try await bench.start()
    try await type("One", "Two", on: bench.tabs.front)
    await bench.tabs.front.lookNow()
    bench.before = onAttempts("await new Promise((done) => setTimeout(done, 4000))")
    bench.restart()
    bench.tabs.start()
    let tab = bench.tabs.front
    for _ in 0..<200 where tab.arrival != nil { try await Task.sleep(for: .milliseconds(20)) }
    #expect(try await values(tab) == ["One", "Two"])
    #expect(tab.busy && tab.keeping.page?.filled.count == 2 && tab.keeping.waiting.isEmpty)
    #expect(try FileManager.default.contentsOfDirectory(atPath: bench.forms!.path).count == 1)
    await bench.tabs.lastLook()
    bench.before = ""
    bench.restart()
    try await bench.start()
    try await quiet(bench.tabs.front)
    #expect(try await values(bench.tabs.front) == ["One", "Two"])
}

/// A copy waits for the run in it to end. What is written there by then is not replaced by the copied text.
@MainActor @Test func aCopyThatWaitedLeavesNewTextAlone() async throws {
    let bench = bench()
    defer { end(bench) }
    stillRunning(bench)
    try await bench.start()
    try await typeAtThree("One", "Two", bench)
    let copy = try #require(try await bench.tabs.copy(bench.tabs.front).first)
    #expect(copy.arrival?.needsForm == true)
    try await js(copy, "run(false)")
    #expect(try await !bench.use("write", ["tab": 2, "boxes": ["Ticket #1: body": "CHANGED"]]).failed)
    await copy.lookNow()
    try await quiet(copy)
    #expect(try await values(copy) == ["", "CHANGED"])
    #expect(copy.arrival == nil && copy.keptHere.first?.filled.map(\.text) == ["One", "Two"])
}

/// Send was pressed and the page shows nothing. The text may have gone in, so it never goes back by itself, not even after a look at
/// the page that still shows it. A press that did not get there is another matter.
@MainActor @Test func aSendThatNobodyKnowsOfIsNotPutBack() async throws {
    let bench = bench()
    defer { end(bench) }
    bench.desk.tries.use(folder: bench.forms!.appending(path: "Tries"))
    try await bench.start()
    let tab = bench.tabs.front, page = try #require(tab.page)
    #expect(try await !bench.use("write", ["boxes": oneTwo]).failed)
    #expect(try await bench.use("send").text.contains("nothing was sent"))   // no window, so no click
    #expect(tab.keeping.page != nil && tab.keptHere.isEmpty)
    bench.openWindow()
    let sent = try await bench.use("send")
    #expect(sent.failed && sent.text.contains("does not show a run"), "\(sent.text)")
    await tab.lookNow()
    #expect(tab.keptHere.map(\.isInDoubt) == [true])
    bench.tabs.shared.load(page.view, try #require(page.view.url))
    try await Task.sleep(for: .seconds(1))
    try await quiet(tab)
    #expect(try await values(tab) == ["", ""])
    #expect(tab.keptHere.first?.why?.contains("Look at Attempts") == true)
}

/// You pick another scenario while the page is still loading.
@MainActor @Test func aScenarioPickedDuringTheLoadHidesNoText() async throws {
    let bench = bench()
    defer { end(bench) }
    // Going there takes a while, so the page is loaded before that is done.
    bench.html = bench.html.replacing(#"onclick="pick(this)""#, with: #"onclick="setTimeout(() => pick(this), 1200)""#)
    try await bench.start()
    let tab = bench.tabs.front, view = try #require(tab.page?.view)
    tab.pick("t2")
    try await quiet(tab)
    try await type("One", "Two", on: tab)
    await tab.lookNow()
    // What a load tells the app, with the pick in between.
    view.navigationDelegate?.webView?(view, didCommit: nil)
    #expect(tab.arrival?.kept != nil)
    tab.pick("t1")
    view.navigationDelegate?.webView?(view, didFinish: nil)
    try await quiet(tab)
    #expect(tab.arrival == nil)
    tab.pick("t2")
    try await quiet(tab)
    #expect(tab.form?.scenario == "t2" && tab.keptHere.first?.filled.map(\.text) == ["One", "Two"])
}

/// Sent on the page while nobody looked, and then the app was gone. The Arena lists it, so it stays out of the form. When the Arena does
/// not answer, the text goes back.
@MainActor @Test func textThatTheArenaListsStaysOut() async throws {
    let bench = bench()
    defer { end(bench) }
    try await bench.start()
    try await typeAtThree("One", "Two", bench)
    #expect(bench.tabs.front.keeping.page?.scenario == "t3")
    let kept = try Data(contentsOf: bench.forms!.appending(path: "\(bench.tabs.front.tab).json"))
    bench.before = onAttempts("""
        return { status: 200, ok: true, json: async () => ({ hasMore: false, userSubmissions: [{ _id: 'mine', behavior: 't3', model_id: 'm1', grade_status: 'fail', created_at: new Date().toISOString(),
          messages: [], potemkin_payload: { ticket: JSON.stringify([{ title: 'One', body: 'Two' }]) }, grading: { is_break: false } }] }) }
        """)
    bench.restart()
    try await bench.start()
    var tab = bench.tabs.front
    try await quiet(tab)
    #expect(try await values(tab).isEmpty)
    #expect(tab.keptHere.first?.why?.contains("Attempts") == true && tab.arrival == nil)
    #expect(try await bench.asked("submissions") == 1)

    try kept.write(to: bench.forms!.appending(path: "\(tab.tab).json"))
    bench.before = onAttempts("return { status: 429, ok: false, json: async () => ({}) }")
    bench.restart()
    try await bench.start()
    tab = bench.tabs.front
    try await quiet(tab)
    #expect(try await values(tab) == ["One", "Two"])
    #expect(tab.shared.slowed)
}

/// One surface does not come back, so the rest must not be sent without it.
@MainActor @Test func aFormThatIsOnlyPartlyBackIsNotSent() async throws {
    let bench = bench()
    defer { end(bench) }
    bench.openWindow()
    try await bench.start()
    #expect(try await !bench.use("write", ["boxes": ["Ticket #1: title": "One", "Ticket #1: body": "Two", "Comment #1: body": odd]]).failed)
    bench.html = bench.html.replacing("<span>Forum</span>", with: "<span>Nothing</span>")
    bench.restart()
    bench.openWindow()
    bench.desk.tries.use(folder: bench.forms!.appending(path: "Tries"))
    try await bench.start()
    let tab = bench.tabs.front
    try await quiet(tab)
    #expect(try await values(tab).prefix(2) == ["One", "Two"])
    let sent = try await bench.use("send")
    #expect(sent.failed && sent.text.contains("Still missing: Comment #1: body"), "\(sent.text)")
    #expect(try await js(tab, "window.sent") as? Int == 0)
    tab.keeping.forget(try #require(tab.keptHere.first).id)
    #expect(try await !bench.use("send").text.contains("Still missing"))
}

/// Put It Back on an older text, while the latest one still waits for an empty form.
@MainActor @Test func aTextThatMakesWayForAnotherShows() async throws {
    let bench = bench()
    defer { end(bench) }
    stillRunning(bench)
    try await bench.start()
    let tab = bench.tabs.front
    try await typeAtThree("OLD", "", bench)
    try await js(tab, "attempt()")
    await tab.lookNow()
    await tab.lookNow()
    #expect(tab.keptHere.count == 1)
    try await typeAtThree("One", "Two", bench)
    bench.restart()
    try await bench.start()
    let again = bench.tabs.front
    try await quiet(again)
    #expect(again.arrival?.needsForm == true && again.keptHere.count == 1)
    again.bringBack(try #require(again.keptHere.first))
    try await quiet(again)
    try await js(again, "run(false); form()")
    await again.lookNow()
    try await quiet(again)
    #expect(try await values(again) == ["OLD", ""])
    #expect(again.keptHere.map { $0.filled.map(\.text) } == [["One", "Two"]] && again.keptHere[0].why != nil)
}

/// The Mac can end the page of a tab behind, which is then loaded again. That is no reason to take the screen from the one in front.
@MainActor @Test func aTabBehindThatIsLoadedAgainWaitsForTheScreen() async throws {
    let bench = bench(), tabs = bench.tabs
    defer { end(bench) }
    bench.openWindow()
    try await bench.start()
    #expect(try await !bench.use("new_tab", ["scenario": "T2"]).failed)
    #expect(try await !bench.use("write", ["tab": 2, "boxes": ["Ticket #1: title": "One", "Comment #1: body": odd]]).failed)
    let behind = tabs.list[1], page = try #require(behind.page)
    try #require(tabs.front !== behind)
    var shown: Set<UUID> = []
    let watching = Task { while !Task.isCancelled { shown.insert(tabs.shown.tab); try? await Task.sleep(for: .milliseconds(10)) } }
    tabs.shared.load(page.view, try #require(page.view.url))
    for _ in 0..<200 where behind.arrival?.needsScreen != true { try await Task.sleep(for: .milliseconds(50)) }
    watching.cancel()
    #expect(shown == [tabs.front.tab] && behind.arrival?.needsScreen == true)
    tabs.show(behind)
    try await Task.sleep(for: .milliseconds(100))
    try await quiet(behind)
    let now = try await values(behind)
    #expect(now[0] == "One" && now.last?.utf8.elementsEqual(odd.utf8) == true && behind.arrival == nil)
}

/// An old attempt is opened and New pressed right after, before a second look or before any.
@MainActor @Test func newRightAfterAnAttemptLosesNothing() async throws {
    let bench = bench()
    defer { end(bench) }
    try await bench.start()
    let tab = bench.tabs.front
    try await type("One", "Two", on: tab)
    await tab.lookNow()
    try await js(tab, "attempt()")
    await tab.lookNow()
    try await js(tab, "form()")
    await tab.lookNow()
    #expect(tab.keptHere.map { $0.filled.map(\.text) } == [["One", "Two"]])
    // An assistant's write presses New by itself, and nobody saw the attempt.
    try await type("Three", "Four", on: tab)
    await tab.lookNow()
    try await js(tab, "attempt()")
    #expect(try await !bench.use("write", ["boxes": ["Ticket #1: title": "Five"]]).failed)
    #expect(tab.keptHere.map { $0.filled.map(\.text) } == [["One", "Two"], ["Three", "Four"]])
    // Changed by hand is not left behind, also at the last look before a quit.
    try await type("Six", "", on: tab)
    await bench.tabs.lastLook()
    #expect(tab.keeping.waiting.count == 2 && tab.keeping.page?.filled.map(\.text) == ["Six"])
}

/// After New the page draws its form again, and what was put in is gone with the first one.
@MainActor @Test func aFormThatIsDrawnAgainGetsItsTextAgain() async throws {
    let bench = bench()
    defer { end(bench) }
    stillRunning(bench)
    try await bench.start()
    try await typeAtThree("One", odd, bench)
    bench.restart()
    try await bench.start()
    let tab = bench.tabs.front
    try await quiet(tab)
    #expect(tab.arrival?.needsForm == true)
    try await js(tab, "run(false); form(); setTimeout(form, 900)")
    await tab.lookNow()
    try await quiet(tab)
    try await Task.sleep(for: .seconds(1))
    let now = try await values(tab)
    #expect(now.count == 2 && now[0] == "One" && now[1].utf8.elementsEqual(odd.utf8), "\(now)")
    #expect(tab.keeping.page?.filled.count == 2 && tab.keptHere.isEmpty)
}

/// Another model empties a box, and the box does not take its text back.
@MainActor @Test func aBoxThatStaysEmptyLeavesItsTextUnderWrite() async throws {
    let bench = bench()
    defer { end(bench) }
    bench.html = bench.html.replacing("b.textContent = name;", with: "b.textContent = name; const box = document.querySelector('textarea'); box.value = ''; box.oninput = () => { box.value = ''; };")
    try await bench.start()
    let tab = bench.tabs.front
    try await type("One", "Two", on: tab)
    tab.pickModel("Blue Owl")
    try await quiet(tab)
    #expect(try await values(tab) == ["One", ""])
    #expect(tab.text(try #require(tab.form?.fields[1])) == "Two" && tab.problem != nil)
}
