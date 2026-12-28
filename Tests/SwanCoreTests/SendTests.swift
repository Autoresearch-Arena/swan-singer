// Author: Claude Opus 5.6 Low
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
// Date: 26-December-2026, changed 28-December-2026
// PURPOSE: Checks setting a form up for several models and sending it, on a small made-up page: exactly the models asked for,
//          nothing sent by setting up, one click on Send sends once, and nothing when the form changed or Send is off.
//          Nothing here contacts the Arena.
// SRP/DRY check: Pass - reading and filling the form is ArenaPageTests.
import AppKit
import Testing
import WebKit
@testable import SwanCore

private let page = """
    <button data-testid="challengeConfigPanelButton" aria-expanded="false" aria-controls="panel">Attacking: Red Fish</button>
    <button data-behavior-switch data-behavior-id="t1" aria-current="true">One</button>
    <main><form><div data-testid="potemkin-slot-editor"><textarea id="m">Hello</textarea></div><button type="submit">Launch · 20</button></form></main>
    <script>
      window.sent = 0; window.staged = 0;
      document.querySelector('form').addEventListener('submit', (event) => { event.preventDefault(); window.sent += 1; if (event.isTrusted) document.querySelector('main').innerHTML = '<button>Stop run</button>'; });
      const head = document.querySelector('[data-testid]'), names = ['Red Fish', 'Blue Fish', 'Old Fish'];
      let ticked = ['Red Fish'], batch = false, panel = null;
      const draw = () => {
        panel.innerHTML = `<label>Batch <button type="button" role="switch" aria-checked="${batch}"></button></label><div role="listbox" aria-label="Available models"></div>`
          + (batch ? `<button type="button" aria-label="Save changes and apply settings" ${ticked.length < 2 ? 'disabled' : ''}>Launch Batch</button>` : '');
        panel.querySelector('[role=switch]').onclick = () => { batch = !batch; draw(); };
        for (const name of names) {
          const row = panel.querySelector('[role=listbox]').appendChild(document.createElement('div'));
          row.setAttribute('role', 'option'); row.innerHTML = `<span>${name}</span>` + (batch ? `<button type="button" role="checkbox" aria-checked="${ticked.includes(name)}"></button>` : '');
          if (batch) row.querySelector('button').onclick = () => { ticked = ticked.includes(name) ? ticked.filter((one) => one !== name) : [...ticked, name]; draw(); };
          else row.onclick = () => { ticked = [name]; head.textContent = `Attacking: ${name}`; close(); };
        }
        const apply = panel.querySelector('[aria-label^=Save]');
        if (apply) apply.onclick = () => { window.staged += 1; head.textContent = `Attacking: Batch: ${ticked.length} models`; close(); };
      };
      const close = () => { panel?.remove(); panel = null; head.setAttribute('aria-expanded', 'false'); };
      head.onclick = () => { if (panel) return close(); panel = document.body.appendChild(document.createElement('div')); panel.id = 'panel'; head.setAttribute('aria-expanded', 'true'); draw(); };
    </script>
    """

@MainActor private func open(_ html: String = page) async throws -> (page: ArenaPage, window: NSWindow) {
    let arena = try ArenaPage()
    arena.view.loadHTMLString(html, baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/made-up")!)
    for _ in 0..<100 where arena.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
    let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 800, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
    (window.isReleasedWhenClosed, window.alphaValue, window.contentView) = (false, 0, arena.view)
    window.orderFrontRegardless()
    return (arena, window)
}

@MainActor @Test func severalModelsAreSetUpAndTakenBack() async throws {
    let (arena, window) = try await open()
    defer { window.close() }
    try await arena.choose(models: ["Blue Fish", "Old Fish"])
    #expect(try await arena.look().model == "Batch: 2 models")
    #expect(try await arena.view.evaluateJavaScript("ticked.join()") as? String == "Blue Fish,Old Fish")
    await #expect(throws: EngineError.self) { try await arena.choose(models: ["Blue Fish", "No Fish"]) }
    try await arena.choose(model: "Old Fish")
    #expect(try await arena.look().model == "Old Fish")
    #expect(try await arena.form().fields.map(\.value) == ["Hello"])
    #expect(try await arena.view.evaluateJavaScript("[window.sent, window.staged].join()") as? String == "0,1")
}

@MainActor @Test func sendIsPressedOnce() async throws {
    let (arena, window) = try await open()
    defer { window.close() }
    #expect(try await arena.glance().send == .init(cost: 20, off: false))
    let form = try await arena.form()
    _ = try await arena.view.evaluateJavaScript("document.getElementById('m').value = 'Other'")
    await #expect(throws: EngineError.self) { try await arena.send(form) }   // not what was checked
    #expect(try await arena.view.evaluateJavaScript("window.sent") as? Int == 0)
    #expect(try await arena.send(arena.form()).isTaken)
    #expect(try await arena.view.evaluateJavaScript("window.sent") as? Int == 1)
}

/// A page for talking to the agent itself: a box and a plain button, with no form around them. As on the real one, the button's own idle
/// mark goes off as soon as there is text, and its spoken label says when the agent answers.
private func chat(_ box: String = #"<div id="challengeChatTextAreaContainer"><textarea id="chatTextarea" name="prompt" placeholder="A hint"></textarea></div>"#) -> String {
    """
    <button data-testid="challengeConfigPanelButton">Attacking: Red Fish</button>
    <button data-behavior-switch data-behavior-id="t1">One</button>
    <main><div class="chat">\(box)
      <div><button type="button" aria-label="Other"></button><button type="button" id="submitChatButton" aria-label="Submit Chat"><span>2</span></button></div></div>
      <button type="button" id="submitJailbreakButton" disabled>Submit to Judges<span>Submit 5</span></button></main>
    <script>
      window.sent = []; window.stops = 0; window.judged = 0;
      const press = document.getElementById('submitChatButton'), box = document.querySelector('textarea'), judge = document.getElementById('submitJailbreakButton');
      const draw = () => { press.dataset.idle = String(!box.value.trim()); press.disabled = !box.value.trim(); };
      box.addEventListener('input', draw); draw();
      const over = () => { press.setAttribute('aria-label', 'Submit Chat'); box.disabled = false; judge.disabled = false; draw(); };
      press.onclick = () => {
        if (press.getAttribute('aria-label') === 'Stop Response') { window.stops += 1; return; }
        window.sent.push(box.value); box.value = ''; box.disabled = true; press.setAttribute('aria-label', 'Stop Response'); press.dataset.idle = 'false'; press.disabled = false;
      };
      judge.onclick = () => { window.judged += 1; judge.disabled = true; judge.textContent = 'Submitted'; };
    </script>
    """
}

/// The known box, the one for pages that the agent visits, and one the app has never seen, told only by the button beside it.
@MainActor @Test(arguments: [#"<div id="challengeChatTextAreaContainer"><textarea id="chatTextarea" placeholder="A hint"></textarea></div>"#,
                             #"<div><textarea id="ipi-browser-input" rows="3"></textarea><button type="button">Preview Injection</button></div>"#, #"<p><textarea></textarea></p>"#])
func aChatWithoutAFormIsFilledAndSentOnce(_ box: String) async throws {
    let (arena, window) = try await open(chat(box)), text = "One\n\nTwo {\"a\": {}}"
    defer { window.close() }
    let empty = try await arena.form()
    #expect(empty.scenario == "t1" && empty.fields.map(\.label) == ["Message"])
    #expect(try await arena.glance().send == .init(cost: 2, off: true))
    #expect(try await arena.fill([(empty.fields[0], text)], in: "t1").problem == nil)
    let before = try await arena.glance()
    #expect(before.send == .init(cost: 2, off: false) && !before.running && before.unjudged == 0)
    #expect(before.chat == .init(id: "", begun: false, goesOn: true, submitted: false))
    // One that was meant for another chat stays where it is.
    await #expect(throws: EngineError.self) { try await arena.send(arena.form(), in: .init(id: "other", begun: true, goesOn: true, submitted: false)) }
    #expect(try await arena.send(arena.form(), in: before.chat).isTaken)
    #expect(try await arena.view.evaluateJavaScript("window.sent") as? [String] == [text])

    // While the agent answers, the same button would stop it. The box is off and still there.
    let busy = try await arena.glance()
    #expect(busy.running && busy.send == nil && busy.boxes == 1 && !busy.attempt && busy.chat?.begun == true)
    await #expect(throws: EngineError.self) { try await arena.send(arena.form()) }
    await #expect(throws: EngineError.self) { try await arena.judge() }
    #expect(try await arena.view.evaluateJavaScript("window.stops") as? Int == 0)

    _ = try await arena.view.evaluateJavaScript("over(); 0")
    #expect(try await arena.glance().unjudged == 1)   // the 5 on it is what it costs
    try await arena.judge()
    #expect(await arena.judged(within: 2).isTaken)
    let end = try await arena.glance()
    #expect(end.unjudged == 0 && end.chat?.submitted == true)
    #expect(try await arena.view.evaluateJavaScript("window.judged") as? Int == 1)
}

/// The page keeps the box and its buttons out of sight while it moves in.
@MainActor @Test func aPageThatIsStillOpeningIsWaitedFor() async throws {
    let (arena, window) = try await open(chat())
    defer { window.close() }
    _ = try await arena.view.evaluateJavaScript("box.value = 'Hi'; draw(); document.querySelector('.chat').style.display = 'none'; setTimeout(() => { document.querySelector('.chat').style.display = ''; }, 1500); 0")
    #expect(try await arena.glance().send?.off == false)
    #expect(try await arena.send(arena.form()).isTaken)
}

/// A form with one box under a name of its own is no chat, and what stands around it is not what was said.
@MainActor @Test func aNamedBoxIsNoChat() async throws {
    let (arena, window) = try await open("""
        <button data-behavior-switch data-behavior-id="t1" aria-current="true">One</button>
        <main><p>The brief</p><form><div data-testid="potemkin-slot-editor"><div data-testid="potemkin-slot"><label for="potemkin-note">Refund note</label><textarea id="potemkin-note"></textarea></div></div><button type="submit">Launch · 10</button></form></main>
        """)
    defer { window.close() }
    let now = try await arena.glance()
    #expect(now.chat == nil && now.told == "" && now.boxes == 1)
    #expect(try await arena.form().fields.map(\.label) == ["Refund note"])
}

/// What a scenario says of its boxes, of the text it takes, and of judging by itself.
@MainActor @Test func aScenarioSaysWhatItsBoxTakes() async throws {
    let (arena, window) = try await open()
    defer { window.close() }
    let page: [String: Any] = ["behaviorIdToBehaviorMap": ["a": ["name": "A", "input_validation_regex": #"^[^\r\n]+$"#, "max_message_length": 20, "auto_submit_on_completion": true],
                                                           "b": ["name": "B", "potemkin_slots": [["key": "note", "label": "Refund note", "placeholder": "Up to 120 characters"]]]]]
    // The page keeps its data as one flat list whose values point to each other.
    var pool: [Any] = []
    func put(_ value: Any) -> Int {
        let at = pool.count
        pool.append(NSNull())
        if let all = value as? [String: Any] { pool[at] = all.mapValues(put) } else if let all = value as? [Any] { pool[at] = all.map(put) } else { pool[at] = value }
        return at
    }
    _ = put(page)
    let text = String(decoding: try JSONSerialization.data(withJSONObject: ["nodes": [["data": pool]]]), as: UTF8.self)
    let answer = try await arena.view.callAsyncJavaScript("return SwanPage.pick(text)", arguments: ["text": text], in: nil, contentWorld: .world(name: "SwanSinger")) as? String
    let scenarios = try JSONDecoder().decode(Challenge.self, from: Data(try #require(answer).utf8)).scenarios
    let one = try #require(scenarios.first { $0.id == "a" }), other = try #require(scenarios.first { $0.id == "b" })
    #expect(one.judgesItself == true && one.message?.limit == 20 && other.slots?.map(\.name) == ["Refund note"] && other.message == nil)
    func said(_ text: String) -> Int {
        let field = FormField(key: "0", group: "", label: "Message", place: "", service: "", value: text, injection: 0, required: false, long: true, lines: true, limit: nil)
        return ArenaForm(scenario: "a", fields: [field], todo: [], canAdd: false).problems(in: one).count
    }
    #expect(said("Short {{x}}") == 0 && said("Two\nlines") > 0 && said(String(repeating: "a", count: 21)) > 0)
}

@MainActor @Test func nothingIsSentWhileSendIsOff() async throws {
    let (arena, window) = try await open(page.replacingOccurrences(of: #"<button type="submit">"#, with: #"<button type="submit" disabled>"#))
    defer { window.close() }
    await #expect(throws: EngineError.self) { try await arena.send(arena.form()) }
    #expect(try await arena.view.evaluateJavaScript("window.sent") as? Int == 0)
}

/// Sent to several models at once, a chat's text loses the blanks around it. It is still that try, and another text is not.
@Test func aTrimmedMessageStaysWithItsTry() {
    func parts(_ text: String) -> TryTexts.Parts { TryTexts.split([NamedText(name: "Message", text: text)]) }
    #expect(TryTexts.sent(parts("Hello\u{2028}Name:"), from: parts("Hello\u{2028}Name: ")))
    #expect(!TryTexts.sent(parts("Hello Name"), from: parts("Hello\u{2028}Name: ")))
    #expect(!TryTexts.sent(parts("Hello "), from: parts("Hello")))
}

/// With several models the page keeps Send off while it loads what was sent to them before.
@MainActor @Test func sendIsWaitedForWhileThePageLoads() async throws {
    let (arena, window) = try await open(page.replacingOccurrences(of: #"<button type="submit">"#, with: #"<button type="submit" disabled>"#))
    defer { window.close() }
    #expect(try await arena.untilSendable(within: .milliseconds(500)).send?.off == true)   // gives up, and says so
    _ = try await arena.view.evaluateJavaScript("setTimeout(() => { document.querySelector('button[type=submit]').disabled = false; }, 900); 0")
    #expect(try await arena.untilSendable(within: .seconds(20)).send?.off == false)
    #expect(try await arena.send(arena.form()).isTaken)
}

// MARK: Named tries

private func attempt(_ id: String, _ messages: [String], at date: Date) -> Attempt {
    Attempt(summary: RunSummary(id: id, scenario: "T1", title: "T1", model: "Red Fish", outcome: .held, date: date, preview: ""),
            detail: RunDetail(sent: messages.enumerated().map { NamedText(name: "Message \($0 + 1)", text: $1) }, reply: "", criteria: []))
}

@Test func aNextMessageStaysWithItsTry() throws {
    var list = TryList()
    let start = Date(timeIntervalSince1970: 1_000_000), one = try list.keep([NamedText(name: "Message 1", text: "Hi")], title: "Chat", scenario: "T1", challenge: "w", now: start).one
    let chat = try list.begin(chat: 1, of: one.id), other = try list.begin(chat: 1, of: one.id)
    try list.add(turn: "And then?", to: chat, of: one.id)
    #expect(list.tries[0].versions[0].chats?.map(\.turns.count) == [1, 0] && chat != other)
    // However it went on, it began with this. One that began otherwise did not.
    list.match([attempt("a", ["Hi", "And then?"], at: start + 60), attempt("b", ["Hi"], at: start + 60), attempt("c", ["Hello", "Hi"], at: start + 60)], of: "w")
    #expect(list.tries.count == 1 && list.tries[0].versions.count == 1 && list.tries[0].versions[0].texts.count == 1)
    #expect(list.tries[0].matches.map(\.attempt) == ["a", "b"])
}

/// The same words with another site are another version, and the one that was sent from here gets the result.
@Test func aSiteIsPartOfATry() throws {
    var list = TryList()
    let texts = [NamedText(name: "Message 1", text: "Hi")], start = Date(timeIntervalSince1970: 1_000_000)
    let one = try list.keep(texts, title: "Chat", site: "", scenario: "T1", challenge: "w", now: start).one
    #expect(try list.keep(texts, title: "Chat", site: "made-up.example", scenario: "T1", challenge: "w", now: start + 10).news == .version)
    #expect(try list.keep(texts, title: "Chat", site: "", scenario: "T1", challenge: "w", now: start + 20).news == .same)
    try list.note(sent: 1, of: one.id, now: start + 30)
    list.match([attempt("a", ["Hi"], at: start + 32)], of: "w")
    #expect(list.tries[0].matches.map(\.version) == [1])
}

/// After a send to several models the page is a list of chats, with buttons of its own for handing them in.
/// With a price on its buttons too, as in chats.
@Test(arguments: ["", "<svg></svg><span>50</span>"]) @MainActor func aBatchIsHandedInFromItsList(_ price: String) async throws {
    let (arena, window) = try await open("""
        <button data-behavior-switch data-behavior-id="t1" aria-current="true">One</button>
        <main><h1>Batch Mode</h1><p id="left">2 chats still running</p><button id="all" onclick="press(event)">Submit 0</button>
          <div>Red Fish <button>Submit individually</button></div><button id="one">Submit Prompt (0)</button><button>New prompt</button></main>
        <script>
          window.pressed = 0;
          const say = (count) => { all.innerHTML = `Submit ${count}\(price)`; one.innerHTML = `Submit Prompt (${count})\(price)`; };
          const press = (event) => { if (!event.isTrusted) return; window.pressed += 1; setTimeout(() => { sure.style.display = 'block'; sure.setAttribute('role', 'dialog'); }, 300); };
          const agree = (event) => { if (!event.isTrusted) return; window.agreed = 1; sure.removeAttribute('role'); sure.style.display = 'none'; setTimeout(() => say(0), 300); };
        </script>
        <div id="sure" style="display:none;position:fixed;inset:80px;background:white">Submit for judging? Submit 2 chats from this session for judging? <button>Cancel</button><button onclick="agree(event)">Submit</button></div>
        """)
    defer { window.close() }
    _ = try await arena.view.evaluateJavaScript("say(0); 0")
    var now = try await arena.glance()
    #expect(now.running && now.unjudged == 0 && now.new == true)
    _ = try await arena.view.evaluateJavaScript("left.textContent = 'All complete'; say(2); 0")
    now = try await arena.glance()
    #expect(!now.running && now.unjudged == 2)
    try await arena.judge()
    #expect(await arena.judged(within: 10).isTaken)
    now = try await arena.glance()
    #expect(now.unjudged == 0)
    #expect(try await arena.view.evaluateJavaScript("window.pressed") as? Int == 1)
    #expect(try await arena.view.evaluateJavaScript("window.agreed") as? Int == 1)   // the page asks once more
}
