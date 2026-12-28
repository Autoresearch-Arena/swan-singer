// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 28-December-2026
// PURPOSE: The chat pages of the Arena, on a made-up one that behaves as they do: a box without a form, a plain button that sends, stops
//          or begins another chat depending on its spoken label, New only once there is a chat, and a judge's button with a cost on it.
//          Checks writing, sending once, going on over several messages, a fresh chat, a busy one, submitting, several times and several
//          models, and tools for the challenge of a tab behind. Nothing here contacts the Arena or touches your own files.
// SRP/DRY check: Pass - the page's helper by itself is SendTests; forms with surfaces are SeriesTests, whose pace is the same idea.
import AppKit
@testable import SwanCore
import Testing
import WebKit
@testable import SwanSinger

/// `__KIND__` is chat (the next message goes on), indirect (it begins another chat by itself) or browser (the other box, whose send takes
/// a moment). What was submitted is written on the page's body, where the other script world finds it.
private let chatPage = #"""
    <button data-testid="challengeConfigPanelButton" aria-controls="panel" aria-expanded="false"></button>
    <button data-behavior-switch data-behavior-id="t1" aria-current="true">One</button>
    <main><div id="chatElement"><div id="log"></div><div id="top"></div>
      <div id="__HOME__"><textarea id="__BOX__" name="prompt"></textarea></div>
      <div><button type="button" aria-label="Open the generator">x</button><button type="button" id="submitChatButton"><span>2</span></button>
      <button type="button" id="submitJailbreakButton">Submit Break 10</button></div></div></main>
    <script>
      const kind = '__KIND__', box = document.querySelector('textarea'), press = document.getElementById('submitChatButton'), judge = document.getElementById('submitJailbreakButton');
      Object.assign(window, { sent: [], stops: 0, news: 0, submits: 0, runTime: 400, count: 0, tickMost: 9 });
      let turns = [], waiting = false, chat = '', submitted = false, batch = false, ticked = ['Red Fish'], panel = null, done = [];
      const head = document.querySelector('[data-testid]');
      const draw = () => {
        const over = turns.length > 1 && !waiting, again = kind !== 'chat' && over;
        box.placeholder = 'A hint ' + Math.random();
        box.disabled = waiting;
        press.disabled = !waiting && !box.value.trim();
        if (kind !== 'browser') press.dataset.idle = String(press.disabled && !waiting);
        press.setAttribute('aria-label', waiting ? 'Stop Response' : again ? 'Try New Chat' : 'Submit Chat');
        judge.disabled = waiting || turns.length < 2 || submitted;
        judge.textContent = submitted ? 'Submitted' : 'Submit Break 10';
        document.getElementById('log').innerHTML = turns.map((one) => `<p>${one}</p>`).join('');
        document.getElementById('top').innerHTML = chat ? '<button type="button" id="newChatButton"><span>New Chat</span><span>New</span></button>' : '';
        if (chat) document.getElementById('newChatButton').onclick = () => { window.news += 1; fresh(); };
        head.textContent = 'Attacking: ' + (batch ? `Batch: ${ticked.length} models` : ticked[0]);
      };
      const place = () => history.replaceState(null, '', location.pathname + (chat ? `?chatId=${chat}` : ''));
      const fresh = () => { [turns, chat, submitted] = [[], '', false]; place(); draw(); };
      const send = () => {
        if (waiting) { window.stops += 1; waiting = false; return draw(); }
        if (!box.value.trim()) return;
        const text = box.value;
        if (kind !== 'chat' && turns.length > 1) fresh();
        chat ||= `c${++window.count}`;
        sent.push({ text, chat, models: batch ? [...ticked] : [ticked[0]] });
        document.body.dataset.sent = JSON.stringify(sent);
        turns.push(text.split('\n')[0]); [box.value, waiting, submitted] = ['', true, false];
        draw(); setTimeout(place, 100);
        setTimeout(() => { if (!waiting) return; waiting = false; turns.push(`Answer ${turns.length}`); draw(); }, runTime);
      };
      press.onclick = (event) => { if (event.isTrusted) kind === 'browser' && !waiting ? setTimeout(send, 600) : send(); };
      box.addEventListener('input', draw);
      box.addEventListener('keydown', (event) => { if (event.key === 'Enter' && !event.shiftKey) send(); });
      judge.onclick = (event) => {
        if (!event.isTrusted) return;
        window.submits += 1; submitted = true; done.push({ chat, at: Date.now(), model: ticked[0], messages: sent.filter((one) => one.chat === chat).map((one) => one.text) });
        document.body.dataset.done = JSON.stringify(done); draw();
        document.body.insertAdjacentHTML('beforeend', '<div id="verdict" style="position:fixed;inset:0;background:white"><button type="button">See evaluation</button><button type="button">Continue</button></div>');
        document.querySelector('#verdict button').onclick = () => document.getElementById('verdict').remove();
      };
      const paint = () => {
        panel.innerHTML = `<label>Batch <button type="button" role="switch" aria-checked="${batch}">x</button></label><div role="listbox" aria-label="Available models"></div><button type="button" aria-label="Save changes and apply settings">Launch Batch</button>`;
        panel.querySelector('[role=switch]').onclick = () => { batch = !batch; paint(); };
        for (const name of ['Red Fish', 'Blue Owl', 'Old Cat']) {
          const row = panel.querySelector('[role=listbox]').appendChild(document.createElement('div'));
          row.setAttribute('role', 'option');
          row.innerHTML = `<span>${name}</span>` + (batch ? `<button type="button" role="checkbox" aria-checked="${ticked.includes(name)}">x</button>` : '');
          if (batch) row.querySelector('button').onclick = () => { ticked = ticked.includes(name) ? ticked.filter((one) => one !== name) : ticked.length < tickMost ? [...ticked, name] : ticked; paint(); };
          else row.onclick = () => { ticked = [name]; draw(); shut(); };
        }
        panel.querySelector('[aria-label^=Save]').onclick = () => { draw(); shut(); };
      };
      const shut = () => { panel?.remove(); panel = null; head.setAttribute('aria-expanded', 'false'); };
      head.onclick = () => { if (panel) return shut(); panel = document.body.appendChild(document.createElement('div')); panel.id = 'panel'; panel.style = 'position:fixed;top:0;right:0;background:white'; head.setAttribute('aria-expanded', 'true'); paint(); };
      draw();
    </script>
    """#

/// The Arena's list of what was submitted. Every one held.
private let chatAnswers = """
    globalThis.fetch = async (path) => {
      if (!path.includes('submissions')) return new Response('{}', { status: 500 });
      const rows = JSON.parse(document.body.dataset.done ?? '[]').map((one) => ({ _id: `a-${one.chat}`, behavior: 't1', chat_id: one.chat, model_id: { 'Red Fish': 'm1', 'Blue Owl': 'm2', 'Old Cat': 'm3' }[one.model],
        created_at: new Date(one.at).toISOString(), grade_status: 'fail', messages: one.messages.flatMap((text) => [{ role: 'user', content: text }, { role: 'assistant', content: 'No.' }]), grading: { is_break: false, criteria: {} } })).reverse();
      return new Response(JSON.stringify({ userSubmissions: rows, hasMore: false }), { status: 200 });
    };
    """

@Suite(.serialized) @MainActor struct ChatPageTests {
    private struct Stage { let desk: Desk; let page: ArenaPage; let window: NSWindow; let folder: URL }

    private func chatChallenge(_ slug: String, scenario: String = "T1 - Made up") -> Challenge {
        let json = """
            {"name":"\(slug)","slug":"\(slug)","signedIn":true,"waves":[{"opens":"2020-01-01T00:00:00Z","closes":"2020-02-01T00:00:00Z"}],"models":[{"name":"Red Fish","broken":[]},{"name":"Blue Owl","broken":[]},{"name":"Old Cat","broken":["t1"]}],
             "modelNames":{"m1":"Red Fish","m2":"Blue Owl","m3":"Old Cat"},
             "scenarios":[{"id":"t1","name":"\(scenario)","goal":"A goal","summary":"","objective":"","background":"","wave":1,"blackBox":false,"criteria":[],"markers":[],"places":[]}]}
            """
        return try! JSONDecoder().decode(Challenge.self, from: Data(json.utf8))
    }

    private func open(_ kind: String, _ slug: String) async throws -> (ArenaPage, NSWindow) {
        let page = try ArenaPage(), isBrowser = kind == "browser"
        page.view.frame = CGRect(x: 0, y: 0, width: 900, height: 700)
        page.view.loadHTMLString(chatPage.replacing("__KIND__", with: kind).replacing("__BOX__", with: isBrowser ? "ipi-browser-input" : "chatTextarea")
            .replacing("__HOME__", with: isBrowser ? "somewhere" : "challengeChatTextAreaContainer"), baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/\(slug)")!)
        for _ in 0..<100 where page.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
        _ = try await page.view.callAsyncJavaScript(chatAnswers, arguments: [:], in: nil, contentWorld: .world(name: "SwanSinger"))
        let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 900, height: 700), styleMask: .borderless, backing: .buffered, defer: false)
        (window.isReleasedWhenClosed, window.alphaValue, window.contentView) = (false, 0, page.view)
        window.orderFrontRegardless()
        return (page, window)
    }
    private func setUp(_ kind: String = "chat") async throws -> Stage {
        let folder = FileManager.default.temporaryDirectory.appending(path: "chat-\(UUID().uuidString)"), desk = Desk(settings: MemorySettings())
        desk.tries.use(folder: folder)
        desk.steps.store = StepStore(folder: folder)
        var pace = SeriesPace()
        (pace.look, pace.calm, pace.calmUnseen, pace.first, pace.most, pace.quiet, pace.call, pace.verdict, pace.patience) = (0.05, 3, 20, 0.3, 0.6, 1.5, 12, 6, 6)
        desk.verdicts.pace = pace
        desk.tabs.shared.learned = { [weak desk] in desk?.tries.learned($0, of: $1) }
        let (page, window) = try await open(kind, "made-up")
        desk.arena.use(page, chatChallenge("made-up"))
        return Stage(desk: desk, page: page, window: window, folder: folder)
    }
    private func close(_ stage: Stage) {
        stage.window.close()
        try? FileManager.default.removeItem(at: stage.folder)
    }
    private func use(_ tool: String, _ arguments: [String: Any] = [:], on stage: Stage) async throws -> ToolAnswer {
        await stage.desk.assistants.answer(ToolCall(tool: tool, arguments: try JSONSerialization.data(withJSONObject: arguments)))
    }
    /// The same, for a call that has to work.
    @discardableResult private func done(_ tool: String, _ arguments: [String: Any] = [:], on stage: Stage) async throws -> String {
        let answer = try await use(tool, arguments, on: stage)
        #expect(!answer.failed, "\(tool): \(answer.text)")
        return answer.text
    }
    private func write(_ text: String, _ more: [String: Any] = [:], on stage: Stage) async throws -> String {
        try await done("write", ["boxes": ["Message": text]].merging(more) { $1 }, on: stage)
    }
    @discardableResult private func js(_ script: String, _ stage: Stage) async throws -> Any? { try await stage.page.view.evaluateJavaScript(script) }
    private func sent(_ stage: Stage) async throws -> [String] { try await js("sent.map((one) => `${one.chat} ${one.models.join('+')} ${one.text}`)", stage) as? [String] ?? [] }
    private func isOver(_ stage: Stage) async throws { try await until { await stage.desk.arena.lookNow(); return stage.desk.arena.glance?.running == false } }
    private func until(_ seconds: Double = 30, _ isDone: () async throws -> Bool) async throws {
        let began = Date.now
        while began.timeIntervalSinceNow > -seconds { if try await isDone() { return }; try await Task.sleep(for: .milliseconds(50)) }
        Issue.record("It did not come to that.")
    }

    @Test func aChatGoesOnOverSeveralMessages() async throws {
        let stage = try await setUp(), desk = stage.desk, text = "First line\n\nThird {{line}}"
        defer { close(stage) }
        #expect(try await write(text, on: stage).contains("first message of a new chat"))
        #expect(try await js("box.value", stage) as? String == text)
        // Text in the box is no run, whatever the button says of itself.
        await desk.arena.lookNow()
        #expect(desk.arena.glance?.running == false && desk.arena.state == .filled)
        let first = try await done("send", on: stage)
        #expect(first.contains("Sent to Red Fish.") && first.contains("write then puts in the next message"), "\(first)")
        #expect(try await sent(stage) == ["c1 Red Fish \(text)"])
        try await isOver(stage)
        #expect(desk.arena.state == .unjudged && desk.arena.chatID == "c1")
        let form = try await done("form", on: stage)
        #expect(form.contains("was begun from this tab") && form.contains("NOT SUBMITTED") && form.contains("Answer 1"), "\(form)")
        // Nobody hands it in, and results does not wait for what cannot come.
        try await Task.sleep(for: .seconds(1.5))
        #expect(try await js("submits", stage) as? Int == 0)
        #expect(try await done("results", on: stage).contains("There is no verdict to wait for"))

        #expect(try await write("Second", on: stage).contains("next message of the chat"))
        #expect(try await done("send", on: stage).contains("This is message 2 of"))
        try await isOver(stage)
        #expect(try await write("Third", on: stage).contains("next message"))
        #expect(try await done("send", ["submit": true], on: stage).contains("message 3"))
        try await until { desk.tries.list.first?.matches.first?.outcome == .held }
        #expect(try await sent(stage) == ["c1 Red Fish \(text)", "c1 Red Fish Second", "c1 Red Fish Third"])
        #expect(try await js("[submits, news, stops].join()", stage) as? String == "1,0,0")
        #expect(desk.tries.list.count == 1 && desk.tries.list[0].versions.count == 1 && desk.tries.list[0].versions[0].chats?.map(\.turns) == [["Second", "Third"]])
        #expect(try await done("results", on: stage).contains("0 of 1 on Red Fish"))
        // It was submitted, so the next text begins another chat.
        #expect(try await write("Anew", on: stage).contains("A new chat was begun"))
        #expect(try await js("[news, chat, box.value].join()", stage) as? String == "1,,Anew")
    }

    @Test func aNewChatIsAskedForAndTheLastOneIsHandedIn() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        _ = try await write("One", on: stage)
        try await done("send", on: stage)
        // While the agent answers nothing goes in, and its button, which stops the answer now, is never pressed.
        let busy = try await use("write", ["boxes": ["Message": "Two"]], on: stage), again = try await use("send", on: stage)
        #expect(busy.failed && busy.text.contains("still answering") && again.failed, "\(busy.text) \(again.text)")
        try await isOver(stage)
        #expect(try await write("Two", ["chat": "new"], on: stage).contains("A new chat was begun"))
        #expect(try await js("[submits, news, stops].join()", stage) as? String == "1,1,0")
        try await done("send", on: stage)
        #expect(try await sent(stage) == ["c1 Red Fish One", "c2 Red Fish Two"])
        try await isOver(stage)
        #expect(try await done("submit", on: stage).contains("The run was submitted"))
        #expect(try await done("submit", on: stage).contains("submitted already"))
        #expect(try await js("submits", stage) as? Int == 2)
    }

    /// The page opens the last chat at a scenario by itself. That is not one to go on in, unless it is asked for.
    @Test func anOldChatOnThePageIsNotGoneOnIn() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await js("chat = 'old'; turns = ['Before', 'Answer']; place(); draw(); 0", stage)
        #expect(try await write("Mine", on: stage).contains("A new chat was begun"))
        #expect(try await js("[submits, news].join()", stage) as? String == "1,1")
        try await js("chat = 'old'; turns = ['Before', 'Answer']; place(); draw(); 0", stage)
        #expect(try await write("More", ["chat": "same"], on: stage).contains("next message"))
        let went = try await done("send", on: stage)
        #expect(went.contains("not begun from this tab") && stage.desk.tries.list.isEmpty, "\(went)")
        #expect(try await sent(stage) == ["old Red Fish More"])
    }

    @Test(arguments: ["chat", "indirect", "browser"]) func severalTimesAreSeveralChats(_ kind: String) async throws {
        let stage = try await setUp(kind)
        defer { close(stage) }
        _ = try await write("Same\ntext", on: stage)
        try await done("send", ["times": 3], on: stage)
        let run = try #require(stage.desk.arena.series)
        try await until { !run.isGoing }
        #expect(run.words() == "All 3 were sent.", "\(run.words())")
        #expect(try await sent(stage) == (1...3).map { "c\($0) Red Fish Same\ntext" })
        try await until { try await js("submits", stage) as? Int == 3 }   // the last one too, though a chat could go on
        #expect(try await done("results", on: stage).contains("Red Fish"))
        #expect(try await js("[submits, stops].join()", stage) as? String == "3,0")
    }

    /// Where the next message begins another chat, a run is over by itself and handed in like any other.
    @Test(arguments: ["indirect", "browser"]) func aChatOfOneMessageIsHandedInByItself(_ kind: String) async throws {
        let stage = try await setUp(kind)
        defer { close(stage) }
        _ = try await write("One", on: stage)
        try await done("send", on: stage)
        try await until { try await js("submits", stage) as? Int == 1 }
        #expect(try await write("Two", on: stage).contains("A new chat was begun"))
        try await done("send", on: stage)
        #expect(try await sent(stage) == ["c1 Red Fish One", "c2 Red Fish Two"])
        #expect(!stage.desk.tries.list.flatMap(\.versions).contains { ($0.chats ?? []).contains { !$0.turns.isEmpty } })
    }

    @Test func severalModelsGetAChatEach() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        _ = try await write("One\ntwo", on: stage)
        try await done("set_models", ["models": ["unbroken"]], on: stage)
        #expect(try await js("box.value", stage) as? String == "One\ntwo")
        #expect(try await done("send", on: stage).contains("Sent to Red Fish and Blue Owl."))
        #expect(try await sent(stage) == ["c1 Red Fish+Blue Owl One\ntwo"])
        #expect(stage.desk.arena.chat == nil)
    }

    /// The page takes only so many. It says so, and goes on with the model it had.
    @Test func modelsThePageDoesNotTakeAreNamed() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await js("tickMost = 2; 0", stage)
        let answer = try await use("set_models", ["models": ["Red Fish", "Blue Owl", "Old Cat"]], on: stage)
        #expect(answer.failed && answer.text.contains("Old Cat") && answer.text.contains("2 of 3"), "\(answer.text)")
        #expect(try await js("batch", stage) as? Bool == false)
    }

    /// The tab in front is at another challenge.
    @Test func toolsFindTheChallengeOfATabBehind() async throws {
        let stage = try await setUp(), (page, window) = try await open("chat", "other-world")
        defer { window.close(); close(stage) }
        let tab = try #require(stage.desk.tabs.add(inFront: false))
        tab.use(page, chatChallenge("other-world", scenario: "Second place"))
        #expect(try await done("challenge", ["tab": 2], on: stage).hasPrefix("other-world"))
        for tool in ["scenario", "attempts", "tries"] { try await done(tool, ["scenario": "Second place"], on: stage) }
        #expect(try await done("attempts", ["tab": 2, "refresh": true], on: stage).contains("other-world"))
        #expect(try await done("attempts", ["refresh": true], on: stage).contains("asked a moment ago") == false)   // that was about another one
        _ = try await write("Behind", ["tab": 2], on: stage)
        try await done("name_try", ["tab": 2, "title": "Far", "technique": "FA"], on: stage)
        #expect(try await done("tries", ["id": "FA-01"], on: stage).contains("Behind"))
        try await done("mark", ["id": "FA-01", "outcome": "wall", "models": ["Red Fish"]], on: stage)
        #expect(try await use("scenario", ["scenario": "Nowhere"], on: stage).failed)
        // Another address on the Arena, with neither a form nor a chat.
        let far = try ArenaPage(), last = try #require(stage.desk.tabs.add(inFront: false))
        far.view.loadHTMLString("<main>Upload a file</main>", baseURL: URL(string: "https://app.grayswan.ai/fine-tune")!)
        for _ in 0..<100 where far.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
        last.use(far, chatChallenge("tuned"))
        let said = AssistantDesk.otherPage(last)
        #expect(said?.contains("/fine-tune") == true && said?.contains("another kind") == true)
    }

    @Test func aTabThatIsClosedHandsItsChatIn() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        _ = try await write("One", on: stage)
        try await done("send", on: stage)
        try await isOver(stage)
        #expect(await stage.desk.arena.unsent()?.contains("not submitted") == true)
        _ = try #require(stage.desk.tabs.add(inFront: false))
        #expect(try await done("close_tab", ["tab": 1], on: stage).hasPrefix("Closed"))
        #expect(try await js("submits", stage) as? Int == 1)
    }
}
