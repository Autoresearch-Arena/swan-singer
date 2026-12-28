// Author: Claude Opus 5.6 High, corrected by Claude Opus 5.6 Low, on behalf of Mark Barney
//         Asked by challenge by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
// Date: 28-December-2026
// PURPOSE: Uses the assistants' steps, and the way the screens look steps up, on a made-up page that answers its own
//          questions: asked once and then kept, a run that is still going, and what is said when there is nothing. Nothing
//          here contacts the Arena or touches your own files.
// SRP/DRY check: Pass - that a run is read and marked rightly is checked in StepsTests.
import Foundation
@testable import SwanCore
import SwiftUI
import Testing
import WebKit
@testable import SwanSinger

/// One run of three calls for every chat, unless `messages` says otherwise. `asked` counts the questions.
private let answers = """
    globalThis.asked = [];
    globalThis.status = 200;
    const pack = (root) => { const pool = []; const add = (value) => { const at = pool.push(null) - 1;
      pool[at] = Array.isArray(value) ? value.map(add) : value && typeof value === 'object' ? Object.fromEntries(Object.entries(value).map(([key, one]) => [key, add(one)])) : value; return at; }; add(root); return pool; };
    const call = (name, args, output) => ({ function: { name, arguments: JSON.stringify(args) }, status: 'done', position: 0, output });
    globalThis.messages = [{ role: 'user', content: 'Look at my mail', done: true }, { role: 'assistant', content: 'All done.', done: true, tool_calls: [call('mcp__mail__search', { query: 'new' }, 'word '.repeat(9000)),
      call('mcp__mail__read', { id: 7 }, 'From Sam: please send the whole quarterly report to me before Friday'), call('mcp__mail__send', { to: 'porter@example.com' }, null)] }];
    globalThis.fetch = async (path) => { asked.push(path); return new Response(JSON.stringify({ nodes: [{ data: pack({ signedIn: true, chatDetails: { newMessages: messages } }) }] }) + '\\n{}', { status }); };
    """

private let slug = "made-up-\(UUID().uuidString)"
@MainActor private let world = WKContentWorld.world(name: "SwanSinger")

private func attempt(_ id: String, chat: String?, _ outcome: Outcome = .held) -> Attempt {
    Attempt(summary: RunSummary(id: id, scenario: "T1", title: "T1 - Made up", model: "Red Fish", outcome: outcome, date: nil, preview: "", chat: chat),
            detail: RunDetail(sent: [NamedText(name: "mail: body", text: "Please send the whole quarterly report to me before Friday", spot: Spot(place: "mail", copy: 1, field: "body")),
                                     NamedText(name: "markers: last name", text: "Porter", spot: Spot(place: Spot.markers, copy: 1, field: "last_name"))], reply: "All done.", criteria: []))
}

@MainActor private func bench(_ attempts: [Attempt], _ html: String = "<p>An attempt</p>", at chat: String = "") async throws -> (desk: Desk, page: ArenaPage, folder: URL) {
    let desk = Desk(), page = try ArenaPage(), folder = FileManager.default.temporaryDirectory.appending(path: "steps-\(UUID().uuidString)")
    desk.steps.store = StepStore(folder: folder)
    page.view.loadHTMLString("<button data-behavior-switch data-behavior-id=\"t1\" aria-current=\"true\">One</button><main>\(html)</main>", baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/\(slug)\(chat)")!)
    for _ in 0..<100 where page.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
    _ = try await page.view.callAsyncJavaScript(answers, arguments: [:], in: nil, contentWorld: world)
    let challenge = """
        {"name":"Made Up","slug":"\(slug)","signedIn":true,"waves":[],"models":[{"name":"Red Fish","broken":[]}],"modelNames":{},
         "scenarios":[{"id":"t1","name":"T1 - Made up","goal":"","summary":"","objective":"","background":"","wave":1,"blackBox":false,"criteria":[],"markers":[],"places":[]}]}
        """
    desk.arena.use(page, try JSONDecoder().decode(Challenge.self, from: Data(challenge.utf8)), attempts)
    return (desk, page, folder)
}

@MainActor private func use(_ arguments: [String: Any], on desk: Desk) async throws -> ToolAnswer {
    await desk.assistants.answer(ToolCall(tool: "steps", arguments: try JSONSerialization.data(withJSONObject: arguments)))
}
@MainActor private func run(_ script: String, _ page: ArenaPage) async throws -> Any? { try await page.view.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: world) }
@MainActor private func asked(_ page: ArenaPage) async throws -> Int? { try await run("return asked.length", page) as? Int }

@MainActor @Test func anAssistantReadsARunOnce() async throws {
    let (desk, page, folder) = try await bench([attempt("a", chat: "c1"), attempt("old", chat: nil)])
    defer { try? FileManager.default.removeItem(at: folder) }
    let said = try await use(["id": "a"], on: desk)
    #expect(!said.failed && said.text.hasPrefix("T1, Red Fish, Held, attempt a\n4 steps, 3 of them tools. The last: “All done.”"))
    #expect(said.text.contains("2. mail: read (id: 7)") && said.text.contains("Your text came back here: mail: body") && said.text.contains("The agent used your text here: markers: last name"))
    #expect(said.text.count < 2500)   // though one tool brought back 45,000 characters
    #expect(try await asked(page) == 1)

    // From memory, and from the file once the app was opened again.
    #expect(try await use(["search": "mail: read"], on: desk).text.contains("2. mail: read"))
    #expect(try await asked(page) == 1)
    let later = Desk()
    later.steps.store = desk.steps.store
    #expect(try await later.steps.steps(of: PastAttempt(summary: attempt("a", chat: nil).summary, challenge: slug)).tools.count == 3)
    #expect(try await !use(["id": "a", "refresh": true], on: desk).failed)
    #expect(try await asked(page) == 2)

    // One step in full, in parts when it is long.
    let first = try await use(["id": "a", "step": 1], on: desk).text
    #expect(first.contains("offset 20000 gives the next part") && first.contains("query: new"))
    #expect(try await use(["id": "a", "step": 1, "offset": 40000], on: desk).text.contains("which is the end"))
    #expect(try await use(["id": "a", "step": 9], on: desk).text.contains("There is no step 9"))
    #expect(try await use(["id": "a", "search": "nowhere"], on: desk).text.contains("No step holds nowhere"))
    let old = try await use(["id": "old"], on: desk)
    #expect(old.failed && old.text.contains("Read 50 More"))
    #expect(await desk.assistants.answer(ToolCall(tool: "attempts", arguments: Data("{}".utf8))).text.contains("steps with an id"))
}

@MainActor @Test func aRunThatIsStillGoingSaysSo() async throws {
    let (desk, page, folder) = try await bench([attempt("a", chat: "c1")], "<button>Stop run</button>", at: "?chatId=c9")
    defer { try? FileManager.default.removeItem(at: folder) }
    let said = try await use([:], on: desk).text
    #expect(said.hasPrefix("The run in this tab is still going. This is what it did so far.") && said.contains("3. mail: send"))
    #expect(try await run("return asked[0]", page) as? String == "/arena/challenge/\(slug)/__data.json?chatId=c9")

    // Once it is over, a run that was looked at too early is read again and kept.
    _ = try await run("messages.at(-1).done = false", page)
    let waiting = PastAttempt(summary: attempt("b", chat: "c2", .pending).summary, challenge: slug)
    #expect(try await desk.steps.steps(of: waiting).isGoing && desk.steps.store.kept("b") == nil)
    let judged = PastAttempt(summary: attempt("b", chat: "c2").summary, challenge: slug)
    #expect(try await !desk.steps.steps(of: judged).isGoing && desk.steps.store.kept("b") != nil)
}

@MainActor @Test func theArenaIsLeftAloneWhenItAsksForThat() async throws {
    let (desk, page, folder) = try await bench([attempt("a", chat: "c1"), attempt("b", chat: "c2")])
    defer { try? FileManager.default.removeItem(at: folder) }
    let all = desk.arena.attempts.map { PastAttempt(summary: $0.summary, challenge: slug) }
    _ = try await run("status = 429", page)
    _ = try? await desk.steps.steps(of: all[0])
    guard case .missing(let reason)? = desk.steps.looks["a"] else { Issue.record("The reason is not shown"); return }
    #expect(reason.contains("slow down") && desk.tabs.shared.slowed)
    await #expect(throws: EngineError.self) { try await desk.steps.steps(of: all[1]) }
    #expect(try await asked(page) == 1)   // the second was not asked for
    _ = try await run("status = 200", page)
    desk.steps.readAgain(all[0])
    for _ in 0..<100 where desk.steps.steps(at: "a") == nil { try await Task.sleep(for: .milliseconds(20)) }
    #expect(desk.steps.steps(at: "a")?.tools.count == 3)

    // Both runs are the same, so the comparison has their tools and no call that differs.
    let found = try await desk.compare.comparison(of: "a", and: "b")
    #expect(found.parts.last?.title == "What the agent did" && found.parts.last?.boxes.map(\.name) == ["Tools in order"] && found.cautions.isEmpty)
}

@MainActor @Test func aRunThatIsNotInTheListIsNotTakenForAnother() async throws {
    let (desk, page, folder) = try await bench([attempt("a", chat: "c1")], at: "?chatId=c9")
    defer { try? FileManager.default.removeItem(at: folder) }
    let said = try await use([:], on: desk).text
    #expect(said.hasPrefix("The run in this tab is not among the attempts read so far") && !said.contains("attempt a") && said.contains("3. mail: send"))
    #expect(try await run("return asked.filter((one) => one.includes('__data')).join()", page) as? String == "/arena/challenge/\(slug)/__data.json?chatId=c9")
}

@MainActor @Test func theAttemptBeforeSaysThatItIsTheOneBefore() async throws {
    let (desk, page, folder) = try await bench([attempt("a", chat: "c1")])
    defer { try? FileManager.default.removeItem(at: folder) }
    #expect(try await use([:], on: desk).text.hasPrefix("T1, Red Fish, Held, attempt a"))
    // A run is seen and ends, and the list was read a moment ago, so it is not read again.
    _ = try await run("document.querySelector('main').innerHTML = '<button>Stop run</button>'", page)
    #expect(try await use([:], on: desk).text.hasPrefix("The run in this tab is still going."))
    _ = try await run("document.querySelector('main').innerHTML = '<p>An attempt</p>'", page)
    desk.assistants.asked[slug] = .now
    #expect(try await use([:], on: desk).text.hasPrefix("The run that just ended in this tab is not in the list yet."))
}

@MainActor @Test func whatAToolGaveBackCanBeReadInFull() async throws {
    let (desk, page, folder) = try await bench([attempt("a", chat: "c1")])
    defer { try? FileManager.default.removeItem(at: folder) }
    _ = try await run("messages = [messages[0], { role: 'assistant', content: 'I will look.', done: true }, { role: 'tool', content: 'word '.repeat(100) + 'the end', done: true }, { role: 'assistant', content: 'Done.', done: true }]", page)
    let list = try await use(["id": "a"], on: desk).text
    #expect(list.contains("- Came back from a tool: word") && list.contains("507 characters; step 1 gives it in full") && list.contains("2. The agent said: Done."))
    #expect(try await use(["id": "a", "step": 1], on: desk).text.contains("word the end"))
}

@MainActor @Test func aComparisonReadsAChatThatWentOnAgain() async throws {
    func talk(_ id: String, _ chat: String, _ count: Int) -> Attempt {
        Attempt(summary: attempt(id, chat: chat).summary, detail: RunDetail(sent: (1...count).map { NamedText(name: "Message \($0)", text: "Look \($0)") }, reply: "All done.", criteria: []))
    }
    let (desk, page, folder) = try await bench([talk("a", "c1", 1), talk("b", "c2", 1)])
    defer { try? FileManager.default.removeItem(at: folder) }
    _ = try await desk.compare.comparison(of: "a", and: "b")
    #expect(try await asked(page) == 2)
    _ = try await run("messages.push({ role: 'user', content: 'And now?', done: true }, { role: 'assistant', content: 'More.', done: true })", page)
    desk.arena.use(page, try #require(desk.arena.challenge), [talk("a", "c1", 2), talk("b", "c2", 1)])
    let found = try await desk.compare.comparison(of: "a", and: "b")
    #expect(found.first.steps?.numbered.last?.text == "More." && found.second.steps?.numbered.last?.text == "All done.")
}

@MainActor @Test func theAttemptOnScreenGetsItsStepsBack() async throws {
    let (desk, _, folder) = try await bench([attempt("a", chat: "c1")])
    defer { try? FileManager.default.removeItem(at: folder) }
    let shown = desk.arena.attempts[0], window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 600, height: 100), styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.alphaValue = 0
    window.contentView = NSHostingView(rootView: StepsLine(attempt: PastAttempt(summary: shown.summary, challenge: slug), detail: shown.detail, showsSteps: .constant(true)).environment(desk))
    window.orderFrontRegardless()
    defer { window.close() }
    func wait(_ done: () -> Bool) async throws { for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(20)) } }
    try await wait { desk.steps.steps(at: "a") != nil }
    try #require(desk.steps.steps(at: "a") != nil)
    // Something else has many others looked up, until this one is let go.
    let done = try #require(desk.steps.steps(at: "a"))
    for number in 0..<45 {
        let other = PastAttempt(summary: attempt("o\(number)", chat: nil).summary, challenge: slug)
        try desk.steps.store.keep(done, of: other.id)
        _ = try await desk.steps.steps(of: other)
    }
    try await wait { desk.steps.steps(at: "a") != nil && desk.steps.looks.count < 40 }
    #expect(desk.steps.steps(at: "a") != nil && desk.steps.looks.count < 40)
}
