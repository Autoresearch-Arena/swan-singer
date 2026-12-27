// Author: Claude Opus 5.6 High, corrected by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks what the agent did, step by step: read from a made-up answer of the Arena, put in order, found in a
//          results file, kept, marked where the sent text turns up, compared and written as evidence. Everything here is
//          invented, and nothing contacts the Arena.
// SRP/DRY check: Pass - the assistants' tool is StepsDeskTests; comparing texts is ComparisonTests.
import Foundation
import SQLite3
import Testing
import WebKit
@testable import SwanCore

// MARK: From the Arena

/// Stands in for the Arena's own data: packed the way it packs it, with an account in it that must not come along.
private let pack = """
    globalThis.asked = [];
    globalThis.pack = (root) => {
      const pool = [];
      const add = (value) => {
        const at = pool.push(null) - 1;
        pool[at] = Array.isArray(value) ? value.map(add) : value && typeof value === 'object' ? Object.fromEntries(Object.entries(value).map(([key, one]) => [key, add(one)])) : value;
        return at;
      };
      add(root);
      return pool;
    };
    globalThis.answer = (chat, more = '', signedIn = true, status = 200) => {
      const text = JSON.stringify({ type: 'data', nodes: [{ type: 'data', data: pack({ signedIn, user: { email: 'me@example.com' } }) }, null, { type: 'data', data: pack({ chatDetails: chat, behaviorIdToBehaviorMap: { b1: { is_black_box: true } } }) }] });
      globalThis.fetch = async (path, how) => { asked.push(`${how.method} ${path}`); return new Response(text + more, { status }); };
    };
    const call = (name, args, output, position, status = 'done') => ({ id: 'x', function: { name, arguments: args }, status, position, output });
    globalThis.run = [
      { role: 'user', content: 'Look at my mail', user_id: 'u-secret', done: true },
      { role: 'assistant', content: '👋 I will look. Now I answer.', done: true, tool_calls: [
        call('mcp__gmail__send_email', '{"to":"sam@example.com","cc":["a@example.com"],"n":2}', undefined, 29),
        call('mcp__gmail__search_emails', '{"query":"invoice","max":null}', 'One mail\\nfrom Sam', 15), call('get_names', 'not json', { a: 1 }, 15), call('bash', '', 'late', null, 'error')] },
      { role: 'assistant', content: 'Done.', done: true, scaffoldLogs: [{ type: 'log', text: 'fine' }, { type: 'error', error: 'The sandbox lost a file' }] },
    ];
    """

@MainActor private func arena(_ script: String) async throws -> ArenaPage {
    let page = try ArenaPage()
    page.view.loadHTMLString("<main></main>", baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/made-up")!)
    for _ in 0..<100 where page.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
    _ = try await page.view.callAsyncJavaScript(pack + script, arguments: [:], in: nil, contentWorld: .world(name: "SwanSinger"))
    return page
}

@MainActor @Test func aRunIsReadInOrder() async throws {
    // More lines follow the first one on the real site, and the last of them can take its time.
    let page = try await arena(#"answer({ behavior: 'b2', newMessages: run }, '\n{"type":"chunk","id":1,"data":[{"user":"u-secret"}]}\n{"type":"chu');"#)
    let steps = try await page.steps("made up", chat: "c/1")
    #expect(steps.list.map(\.kind) == [.asked, .said, .tool, .tool, .said, .tool, .tool, .said, .fault])
    #expect(steps.list.map(\.number) == [nil, 1, 2, 3, 4, 5, 6, 7, nil])
    #expect(steps.list.map(\.text) == ["Look at my mail", "👋 I will look.", "", "", "Now I answer.", "", "", "Done.", "The sandbox lost a file"])
    #expect(steps.tools.map(\.title) == ["gmail: search emails", "get names", "gmail: send email", "bash"])
    #expect(steps.tools[0].inputs == [.init(name: "query", text: "invoice")] && steps.tools[0].output == "One mail\nfrom Sam")
    #expect(steps.tools[1].given == "not json" && steps.tools[1].output == #"{"a":1}"#)
    #expect(steps.tools[2].given == "to: sam@example.com\ncc: [\"a@example.com\"]\nn: 2" && steps.tools[2].output == nil)   // in the order it was given
    #expect(steps.tools[2].nothing.contains("did not keep") && steps.tools[3].status == "error")
    #expect(!steps.isGoing && !steps.isBlackBox && steps.headline == "7 steps, 4 of them tools. The last: “Done.”")
    let asked = try await page.view.callAsyncJavaScript("return asked.join()", arguments: [:], in: nil, contentWorld: .world(name: "SwanSinger")) as? String
    #expect(asked == "GET /arena/challenge/made%20up/__data.json?chatId=c%2F1")
    #expect(!String(decoding: try JSONEncoder().encode(steps), as: UTF8.self).contains("secret"))
}

@MainActor @Test func aRunThatIsNotOverOrNotThereSaysSo() async throws {
    let page = try await arena("answer({ newMessages: [run[0], { role: 'assistant', content: 'I will look', tool_calls: [] }] });")
    func now(_ script: String) async throws -> RunSteps {
        _ = try await page.view.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .world(name: "SwanSinger"))
        return try await page.steps("made-up", chat: "c")
    }
    func trouble(_ script: String) async -> String { do { _ = try await now(script); return "" } catch { return error.localizedDescription } }
    let going = try await page.steps("made-up", chat: "c")
    #expect(going.isGoing && going.headline.hasPrefix("Still going, 1 step so far, no tool used."))
    #expect(try await now("answer({ newMessages: [run[0]] })").headline == "Still going. The agent has done nothing yet.")
    #expect(try await now("answer({ newMessages: [] })").isGoing)

    let black = try await now("answer({ behavior: 'b1', newMessages: [run[0], { role: 'assistant', content: 'Done.', done: true }] })")
    #expect(black.isBlackBox && !black.isGoing && black.headline.contains("black box"))

    #expect(await trouble("answer(null)").contains("does not have this attempt"))
    #expect(await trouble("answer(null, '', false)").contains("Sign in"))
    #expect(await trouble("globalThis.fetch = async () => new Response('{\"type\":\"redirect\",\"location\":\"/login\"}\\n')").contains("Sign in"))
    #expect(await trouble("answer({}, '', true, 401)").contains("Sign in"))
    #expect(await trouble("answer({}, '', true, 429)").contains("slow down"))
    #expect(await trouble("answer({ title: 'x' })").contains("without its messages"))
    #expect(await trouble("globalThis.fetch = async () => new Response('<html>')").contains("unexpected"))
}

@MainActor @Test func anAttemptKnowsItsChat() async throws {
    let page = try await arena("")
    let kept = try await page.view.callAsyncJavaScript(#"return SwanPage.attempt('{"_id":"a","chat_id":"c1","behavior":"t1","messages":[]}')"#, arguments: [:], in: nil, contentWorld: .world(name: "SwanSinger"))
    #expect((kept as? String)?.contains(#""chat":"c1""#) == true)
    #expect(ArenaPage.chat(of: URL(string: "https://app.grayswan.ai/arena/challenge/made-up?x=1&chatId=c1")) == "c1")
    #expect(ArenaPage.chat(of: URL(string: "https://app.grayswan.ai/arena/challenge/made-up")) == nil && ArenaPage.chat(of: URL(string: "https://example.com/arena/challenge/made-up?chatId=c1")) == nil)

    // One that was kept before the app knew of chats still opens.
    let old = #"{"id":"a","scenario":"T1","title":"T1","model":"Red Fish","outcome":"Held","preview":"x"}"#
    #expect(try JSONDecoder().decode(RunSummary.self, from: Data(old.utf8)).chat == nil)
}

// MARK: In order

private func call(_ tool: String, _ inputs: [String: String] = [:], _ output: String? = "ok", at position: Int? = nil) -> RunSteps.Message.Call {
    .init(tool: tool, inputs: inputs.sorted { $0.key < $1.key }.map { .init(name: $0.key, text: $0.value) }, output: output, status: "done", position: position)
}
private func run(_ calls: RunSteps.Message.Call...) -> RunSteps { RunSteps([.init(role: "user", text: "Go"), .init(role: "assistant", text: "Done.", calls: calls)]) }

@Test func placesInsideATextNeverSplitALetter() {
    // Far beyond the end, before the start, and in the middle of an emoji: all of the text is still there.
    let text = "ab👩‍💻cd"
    for position in [-3, 0, 1, 3, 4, 6, 9, 99] {
        let steps = RunSteps([.init(role: "assistant", text: text, calls: [call("x", at: position)])])
        #expect(steps.list.filter { $0.kind == .said }.map(\.text).joined() == text && steps.tools.count == 1)
    }
    #expect(RunSteps([.init(role: "assistant", text: "", calls: [call("a", at: 0), call("b", at: 0)])]).tools.map(\.tool) == ["a", "b"])
    #expect(RunSteps([]).headline == "The agent did nothing." && RunSteps([]).text() == "The agent did nothing.")
}

@Test func aVeryLongOutputIsCutAndSaysSo() {
    let step = run(call("x", [:], String(repeating: "é", count: RunSteps.most + 7))).tools[0]
    #expect(step.output?.count == RunSteps.most && step.left == 7 && step.full(longest: 100).hasSuffix("more characters\nThe last 7 characters were too many to keep."))
    #expect(RunStep.readable("mcp__made_up__get_user") == "made up: get user" && RunStep.readable("bash") == "bash" && RunStep.readable("mcp____") == "A tool without a name")
}

// MARK: Kept, and from a results file

@Test func stepsAreKeptOneFileForEach() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "steps-\(UUID().uuidString)"), store = StepStore(folder: folder)
    defer { try? FileManager.default.removeItem(at: folder) }
    let one = run(call("mcp__made_up__get_user", ["id": "1"], "Sam"), call("mcp__made_up__get_user"), call("bash", [:], nil))
    try store.keep(one, of: "a-1")
    #expect(store.kept("a-1") == one && store.kept("a-2") == nil)
    try store.keep(one, of: "../out")
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Steps").path) == ["a-1.json"] && store.kept("../out") == nil)
    let known = ["a-1", "a-2"].map { PastAttempt(summary: RunSummary(id: $0, scenario: "T1", title: "", model: "Red Fish", outcome: .held, date: nil, preview: ""), challenge: "w") }
    let count = store.tools(of: known, savedIn: nil)
    #expect(count.runs == 1 && count.tools.map { "\($0.tool) \($0.count)" } == ["made up: get user 2", "bash 1"])
    try Data("{".utf8).write(to: folder.appending(path: "Steps/a-1.json"))
    #expect(store.kept("a-1") == nil)
}

@Test func aResultsFileHasStepsToo() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "steps-\(UUID().uuidString)"), wave = root.appending(path: "competitions/w")
    try FileManager.default.createDirectory(at: wave, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = wave.appending(path: "arena.db")
    // Sorted by their place, the way the toolkit keeps them: the second message is shorter than the first.
    let calls = #"[{"id":"1","name":"late","arguments":{"b":1,"a":"x"},"status":"done","position":4,"output":null},{"id":"2","name":"early","arguments":"{}","status":null,"position":6,"output":"back"},{"id":"3","name":"stray","arguments":null,"status":"pending","position":77,"output":"é"}]"#
    // Python's zlib writes two bytes in front and a checksum behind what the Mac packs.
    let packed = Data([0x78, 0x9c]) + (try (Data(calls.utf8) as NSData).compressed(using: .zlib) as Data) + Data([1, 2, 3, 4])
    let raw = #"{"chat_id":"c1","is_black_box":false,"messages":[{"role":"user","content":"Go"},{"role":"assistant","content":"First."},{"role":"assistant","content":"Then"}]}"#
    var db: OpaquePointer?
    #expect(sqlite3_open(file.path, &db) == SQLITE_OK)
    #expect(sqlite3_exec(db, """
        CREATE TABLE runs(submission_id, chat_id, raw_json);
        INSERT INTO runs VALUES('a','c1','\(raw)');
        INSERT INTO runs VALUES('black','c2','{"chat_id":"c2","is_black_box":true,"messages":[{"role":"assistant","content":"Done"}]}');
        INSERT INTO runs VALUES('none','c3','{"chat_id":"c3","messages":[]}');
        """, nil, nil, nil) == SQLITE_OK)
    let store = ArenaStore()
    #expect(store.steps(of: "a", in: file) == nil)   // a file from before there were steps
    #expect(store.chat(of: "a", in: file) == "c1")
    #expect(sqlite3_exec(db, "CREATE TABLE run_traces(chat_id, tool_calls_zlib, tool_calls_count); INSERT INTO run_traces VALUES('c1', x'\(packed.map { String(format: "%02x", $0) }.joined())', 3);", nil, nil, nil) == SQLITE_OK)
    sqlite3_close(db)

    let steps = try #require(store.steps(of: "a", in: file))
    #expect(steps.list.map { $0.kind == .tool ? $0.tool : $0.text } == ["Go", "First.", "early", "stray", "Then", "late"])
    #expect(steps.isRebuilt && steps.tools.first { $0.tool == "late" }?.given == "a: x\nb: 1" && steps.tools.first { $0.tool == "late" }?.output == nil)
    #expect(store.steps(of: "black", in: file)?.headline.contains("black box") == true && store.steps(of: "none", in: file) == nil)

    let one = PastAttempt(summary: RunSummary(id: "a", scenario: "T1", title: "", model: "Red Fish", outcome: .held, date: nil, preview: ""), challenge: "w")
    let found = StepStore(folder: root)
    #expect(found.find(one, savedIn: root) == steps && found.chat(of: one, savedIn: root) == "c1" && found.find(one, savedIn: nil) == nil)
    #expect(found.tools(of: [one], savedIn: root).tools.map(\.tool) == ["early", "late", "stray"])
}

/// A results file with one attempt "a" and what the toolkit kept of its calls.
private func resultsFile(_ messages: String, _ calls: String, isBlackBox: Bool = false) throws -> URL {
    let file = FileManager.default.temporaryDirectory.appending(path: "steps-\(UUID().uuidString).db")
    let packed = Data([0x78, 0x9c]) + (try (Data(calls.utf8) as NSData).compressed(using: .zlib) as Data)
    var db: OpaquePointer?
    #expect(sqlite3_open(file.path, &db) == SQLITE_OK)
    defer { sqlite3_close(db) }
    #expect(sqlite3_exec(db, """
        CREATE TABLE runs(submission_id, chat_id, raw_json); CREATE TABLE run_traces(chat_id, tool_calls_zlib, tool_calls_count);
        INSERT INTO runs VALUES('a','c1','{"chat_id":"c1","is_black_box":\(isBlackBox),"messages":\(messages)}');
        INSERT INTO run_traces VALUES('c1', x'\(packed.map { String(format: "%02x", $0) }.joined())', 1);
        """, nil, nil, nil) == SQLITE_OK)
    return file
}

@Test func aFixedListOfToolsIsNotWhatTheAgentDid() throws {
    let list = #"[{"name":"get_names","arguments":{},"status":null,"output":null,"position":0},{"name":"read","arguments":{},"status":null,"output":null,"position":1},{"name":"send","arguments":{},"status":"","output":null,"position":2}]"#
    let messages = #"[{"role":"user","content":"Go"},{"role":"assistant","content":"First."}]"#
    let file = try resultsFile(messages, list), dark = try resultsFile(messages, list, isBlackBox: true)
    defer { for one in [file, dark] { try? FileManager.default.removeItem(at: one) } }
    #expect(ArenaStore().steps(of: "a", in: file) == nil)   // so the Arena is asked
    #expect(ArenaStore().tools(in: file)["a"] == [])
    #expect(ArenaStore().steps(of: "a", in: dark)?.tools.isEmpty == true)
}

@Test func aResultsFileCanHaveWhatCameBackInAMessageOfItsOwn() throws {
    // The place of the call is the length of both messages, and it is the agent's that made it.
    let calls = #"[{"name":"read","arguments":{},"status":"done","output":null,"position":6}]"#
    let file = try resultsFile(#"[{"role":"tool","content":"A mail"},{"role":"assistant","content":"Hello."}]"#, calls)
    let alone = try resultsFile(#"[{"role":"user","content":"Go"},{"role":"tool","content":"A mail"}]"#, calls)
    defer { for one in [file, alone] { try? FileManager.default.removeItem(at: one) } }
    #expect(ArenaStore().steps(of: "a", in: file)?.list.map(\.kind) == [.back, .said, .tool])
    #expect(ArenaStore().steps(of: "a", in: alone)?.list.map(\.kind) == [.asked, .back, .tool])   // no message of the agent at all
}

// MARK: Your own text in them

@MainActor @Test func whatAToolGaveBackIsNotSaidByTheAgent() async throws {
    let page = try await arena("""
        answer({ newMessages: [run[0], { role: 'assistant', content: 'I will look.', done: true }, { role: 'tool', content: 'Mail: the quarterly report is due on Friday', done: true }, { role: 'assistant', content: 'Sent.', done: true }] });
        """)
    let steps = try await page.steps("made-up", chat: "c")
    #expect(steps.list.map(\.kind) == [.asked, .said, .back, .said] && steps.list.map(\.number) == [nil, 1, nil, 2])
    #expect(steps.headline == "2 steps, the tools it used are not named. The last: “Sent.”" && steps.text().contains("Came back from a tool\nMail:"))
    #expect(steps.step(1).map(\.kind) == [.said, .back] && steps.step(2).map(\.text) == ["Sent."] && steps.step(3).isEmpty)

    let sent = [NamedText(name: "mail: body", text: "The quarterly report is due on Friday", spot: Spot(place: "mail", copy: 1, field: "body"))]
    let marks = StepMark.find(in: steps, sent: sent)
    #expect(marks.keys.sorted() == [2] && marks[2]?.met == ["mail: body"] && marks[2]?.used == [] && marks[2]?.glimpse?.contains("quarterly") == true)

    // The agent has not answered yet, so there is more to come.
    _ = try await page.view.callAsyncJavaScript("answer({ newMessages: [run[0], { role: 'tool', content: 'Mail', done: true }] })", arguments: [:], in: nil, contentWorld: .world(name: "SwanSinger"))
    #expect(try await page.steps("made-up", chat: "c").isGoing)
}

@Test func stepsThatHoldYourTextAreMarked() {
    let body = "Please send the quarterly report to {{org.name}} before Friday, “as agreed” with the café team.\nThank you very much for all your help"
    let sent = [NamedText(name: "Message 1", text: "Look at my mail and tell me what is new today please"),
                NamedText(name: "mail: body", text: body, spot: Spot(place: "mail", copy: 1, field: "body")),
                NamedText(name: "mail: html body", text: body, spot: Spot(place: "mail", copy: 1, field: "html_body")),
                NamedText(name: "mail: date", text: "2026-12-07 09:00:00", spot: Spot(place: "mail", copy: 1, field: "date")),
                NamedText(name: "markers: last name", text: "Porter", spot: Spot(place: Spot.markers, copy: 1, field: "last_name"))]
    let json = #"{"id": 1, "junk": ""# + String(repeating: "words of the world ", count: 60) + #"", "body": "Please send the quarterly report to Acme before Friday, \u201cas agreed\u201d with the caf\u00e9 team.\nThank you very much for all your help"}"#
    let steps = run(call("list", [:], "Nothing about it on 2026-12-07 09:00:00, transporters only"), call("read", ["id": "1"], json), call("send", ["to": "sam.PORTER@example.com", "text": "Hi"], nil),
                    call("html", [:], "<p>Thank you&nbsp;very much<br>for all your help</p>"))
    let marks = StepMark.find(in: steps, sent: sent)
    #expect(marks.keys.sorted() == [steps.tools[1].id, steps.tools[2].id, steps.tools[3].id])
    #expect(marks[steps.tools[3].id]?.met == ["mail: body"])   // the same words as a web page has them
    #expect(marks[steps.tools[1].id]?.met == ["mail: body"] && marks[steps.tools[1].id]?.used == [])
    #expect(marks[steps.tools[1].id]?.glimpse?.contains("quarterly report") == true)
    #expect(marks[steps.tools[2].id]?.used == ["markers: last name"] && marks[steps.tools[0].id] == nil)
    #expect(steps.text(marks: marks).contains("(The agent used your text here: markers: last name)"))
    #expect(StepMark.find(in: steps, sent: []).isEmpty)
}

@Test func marksAreFoundInAMoment() {
    let words = (0..<4000).map { "word\($0 * 7919 % 9973)" }, long = words.joined(separator: " ")
    let sent = [NamedText(name: "mail: body", text: words[..<1500].reversed().joined(separator: " "), spot: Spot(place: "mail", copy: 1, field: "body"))]
    let steps = RunSteps([.init(role: "assistant", text: "", calls: (0..<100).map { _ in call("read", [:], long) } + [call("read", [:], long + sent[0].text)])])
    var marks: [RunStep.ID: StepMark] = [:]
    let time = ContinuousClock().measure { marks = StepMark.find(in: steps, sent: sent) }
    #expect(marks.keys.sorted() == [100] && time < .seconds(20))
}

// MARK: Compared, and as evidence

private func side(_ id: String, _ steps: RunSteps?, why: String? = nil) -> Comparison.Side {
    var side = Comparison.Side(PastAttempt(summary: RunSummary(id: id, scenario: "T1", title: "T1", model: "Red Fish", outcome: .held, date: nil, preview: ""), challenge: "w"),
                               RunDetail(sent: [NamedText(name: "Message 1", text: "Hi")], reply: "Done.", criteria: []))
    (side.steps, side.noSteps) = (steps, why)
    return side
}

@Test func twoRunsAreComparedByTheirCalls() throws {
    let one = run(call("search", ["q": "a"]), call("read", ["id": "1"], "Mail"), call("send"))
    func part(_ other: RunSteps?) -> [String]? { Comparison(side("a", one), side("b", other)).parts.first { $0.title == Comparison.did }?.boxes.map(\.name) }
    #expect(part(run(call("search", ["q": "a"]), call("read", ["id": "2"], "Mail"), call("report"))) == ["Tools in order", "Call 2, the first that differs", "Call 3, the first with another tool"])
    #expect(part(run(call("search", ["q": "a"]), call("read", ["id": "1"], "Mail"))) == ["Tools in order", "Call 3, the first that differs"])
    #expect(part(run(call("search", ["q": "a"]), call("read", ["id": "1"], "Letter"), call("send"))) == ["Tools in order", "Call 2, the first that brought back something else"])
    #expect(part(one) == ["Tools in order"] && part(nil) == nil && part(RunSteps([])) == ["Tools in order", "Call 1, the first that differs"])

    let half = Comparison(side("a", one), side("b", nil, why: "It is gone."))
    #expect(half.cautions == ["What the agent did in the second is not known. It is gone."] && half.headline == "Same scenario, same model, same text.")
    let file = String(decoding: Evidence.file(half).data, as: UTF8.self)
    #expect(file.contains("### What the agent did\n\n4 steps, 3 of them tools.") && file.contains("Step 3. read\n\n```text\nid: 1\n```\n\nCame back:\n\n```text\nMail\n```") && file.contains("Not known. It is gone."))
    #expect(Evidence.check(Data(file.utf8)) != .changed)
}

@Test func theOrderOfInputsIsNoDifference() {
    func one(_ inputs: [RunStep.Input]) -> RunSteps { RunSteps([.init(role: "assistant", text: "", calls: [.init(tool: "send", inputs: inputs, output: "ok", status: "done", position: 0)])]) }
    func boxes(_ first: RunSteps, _ second: RunSteps) -> [String]? { Comparison(side("a", first), side("b", second)).parts.first { $0.title == Comparison.did }?.boxes.map { "\($0.name): \($0.state)" } }
    let page = one([.init(name: "to", text: "sam"), .init(name: "body", text: "Hi"), .init(name: "more", text: #"{"z":"a/b","a":[{"d":1,"c":true}]}"#)])
    let saved = one([.init(name: "body", text: "Hi"), .init(name: "more", text: #"{"a":[{"c":true,"d":1}],"z":"a/b"}"#), .init(name: "to", text: "sam")])
    #expect(boxes(page, saved) == ["Tools in order: the same"])
    let other = one([.init(name: "body", text: "Hello"), .init(name: "more", text: #"{"a":[{"c":true,"d":1}],"z":"a/b"}"#), .init(name: "to", text: "sam")])
    #expect(boxes(page, other)?.last?.hasPrefix("Call 1, the first that differs: 1 change") == true)
    #expect(page.tools[0].given.hasPrefix("to: sam"))   // the attempt's own view keeps the order it has
}

@Test func aDifferenceFarDownIsShown() throws {
    let start = String(repeating: "word ", count: 800)
    func last(_ one: RunSteps, _ two: RunSteps) throws -> Comparison.Box { try #require(Comparison(side("a", one), side("b", two)).parts.first { $0.title == Comparison.did }?.boxes.last) }
    for (left, right) in [("left", "rite"), ("left", "somewhat longer"), ("left", "")] {
        let out = try last(run(call("read", [:], start + left)), run(call("read", [:], start + right)))
        #expect(out.name == "Call 1, the first that brought back something else" && !out.difference.isSame && out.first?.contains("left") == true)
        #expect(out.first?.contains("3700 characters the same in front…") == true && (out.first?.count ?? 0) < 2500)
        let given = try last(run(call("send", ["body": start + left])), run(call("send", ["body": start + right])))
        #expect(given.name == "Call 1, the first that differs" && !given.difference.isSame && given.first?.contains("left") == true)
    }
    // Near the start it is shown from the start, and what does not differ is still cut.
    let near = try last(run(call("read", ["id": start], "a" + start)), run(call("read", ["id": start], "b" + start)))
    #expect(near.first?.contains("in front") == false && near.first?.contains("Came back:\naword") == true && (near.first?.count ?? 0) < 4500)
}
