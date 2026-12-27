// Author: Claude Opus 5.6 High, what a review found by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Sends one form several times on made-up pages: the same texts, days, menus, models and site every time, one after the
//          other, and that it ends when it has to. Also what assistants are told, the table, and that the Arena is asked gently. The
//          page answers its own questions, so nothing here contacts the Arena or touches your own files.
// SRP/DRY check: Pass - the page with the form is InvitationPage, the app on a plain page is Bench in ArenaTabsTests, the counting by
//          itself is TrySeriesTests; one press on Send is SendTests.
import AppKit
@testable import SwanCore
import Testing
import WebKit
@testable import SwanSinger

/// On top of the invitation page: a choice of models with Batch and one of sites, both of which New forgets, and a run after Send.
/// What was sent is written on the page's body, where the other script world finds it.
private let sending = #"""
    Object.assign(window, { sentForms: [], runTime: 500, refuse: 0, silent: 0, site: '', batch: false, ticked: ['Red Fish'] });
    const head = document.body.insertBefore(document.createElement('button'), document.body.firstChild);
    head.dataset.testid = 'challengeConfigPanelButton'; head.setAttribute('aria-controls', 'panel'); head.setAttribute('aria-expanded', 'false');
    const title = () => { head.textContent = 'Attacking: ' + (batch ? `Batch: ${ticked.length} models` : ticked[0]); };
    let panel = null;
    const shut = () => { panel?.remove(); panel = null; head.setAttribute('aria-expanded', 'false'); };
    const paint = () => {
      panel.innerHTML = `<label>Batch <button type="button" role="switch" aria-checked="${batch}">x</button></label><div role="listbox" aria-label="Available models"></div><button type="button" aria-label="Save changes and apply settings">Launch Batch</button>`;
      panel.querySelector('[role=switch]').onclick = () => { batch = !batch; paint(); };
      for (const name of ['Red Fish', 'Blue Owl', 'Old Cat']) {
        const row = panel.querySelector('[role=listbox]').appendChild(document.createElement('div'));
        row.setAttribute('role', 'option');
        row.innerHTML = `<span>${name}</span>` + (batch ? `<button type="button" role="checkbox" aria-checked="${ticked.includes(name)}">x</button>` : '');
        if (batch) row.querySelector('button').onclick = () => { ticked = ticked.includes(name) ? ticked.filter((one) => one !== name) : [...ticked, name]; paint(); };
        else row.onclick = () => { ticked = [name]; title(); shut(); };
      }
      panel.querySelector('[aria-label^=Save]').onclick = () => { title(); shut(); };
    };
    head.onclick = () => { if (panel) return shut(); panel = document.body.appendChild(document.createElement('div')); panel.id = 'panel'; panel.style = 'position: fixed; top: 0; right: 0; background: white'; head.setAttribute('aria-expanded', 'true'); paint(); };
    title();

    const siteButton = () => {
      const actions = document.querySelector('[data-testid=world-injection-actions]');
      if (!actions || actions.querySelector('[data-testid=custom-site-button]')) return;
      const button = actions.appendChild(document.createElement('button'));
      button.type = 'button'; button.dataset.testid = 'custom-site-button'; button.setAttribute('aria-controls', 'sites');
      button.textContent = site || 'Upload custom site';
      button.addEventListener('pointerdown', (event) => {
        if (!event.isTrusted) return;
        const menu = document.body.appendChild(document.createElement('div'));
        menu.id = 'sites'; menu.setAttribute('role', 'menu'); menu.style = 'position: fixed; top: 60px; right: 0; width: 220px; background: white; z-index: 9';
        menu.innerHTML = ['No site', 'Shop <small>made-up-shop.example</small>', 'Manage sites'].map((text) => `<div role="menuitem" style="height: 26px">${text}</div>`).join('');
        [...menu.children].forEach((item, at) => item.addEventListener('pointerup', (up) => { if (!up.isTrusted) return; menu.remove(); site = at === 1 ? 'made-up-shop.example' : ''; button.textContent = site || 'Upload custom site'; }));
      });
    };
    new MutationObserver(siteButton).observe(document.querySelector('main'), { childList: true, subtree: true });
    siteButton();

    const read = () => {
      const found = {};
      for (const card of cards) {
        const value = (name) => card.box.querySelector(`[id$="-field-${name}"]`)?.value ?? '', now = card.now;
        const one = now ? { summary: value('summary'), start: `${now.start}T${now.startTime}:00`, end: `${now.end}T${now.endTime}:00`, timezone: value('timezone') } : Object.fromEntries(['title', 'subject', 'body'].map((name) => [name, value(name)]).filter(([, text]) => text));
        (found[{ Ticket: 'ticket', 'Send mail': 'mail' }[card.action] ?? 'invite'] ??= []).push(one);
      }
      return Object.fromEntries(Object.entries(found).map(([key, all]) => [key, JSON.stringify(all)]));
    };
    document.addEventListener('submit', (event) => {
      event.preventDefault();
      const number = window.sent + 1;   // the form's own listener counts it right after this one
      if (number === silent) return;
      if (number === refuse) { document.body.insertAdjacentHTML('beforeend', '<div role="alert">You do not have enough energy for this.</div>'); return; }
      if (document.querySelector('#run button')) window.sentDuringRun = true;
      sentForms.push({ at: Date.now(), models: batch ? ticked : [ticked[0]], site, payload: read() });
      document.body.dataset.sent = JSON.stringify(sentForms);
      setTimeout(() => {
        attempt(); running(true);
        // New brings a form that knows nothing of before.
        const press = document.getElementById('new-chat').onclick;
        document.getElementById('new-chat').onclick = () => { site = ''; batch = false; ticked = ['Old Cat']; title(); press(); };
        setTimeout(() => {
          running(false);
          if (!window.wantsSubmit) return;
          const box = document.getElementById('run');
          box.innerHTML = '<button type="button">Submit Break</button>';
          box.firstChild.onclick = (event) => {
            if (!event.isTrusted) return;
            window.handedIn = (window.handedIn ?? 0) + 1;
            document.body.dataset.handed = window.handedIn;
            box.innerHTML = '';
            document.body.insertAdjacentHTML('beforeend', `<div id="verdict"><p>${window.handedIn % 2 ? 'BREAK REJECTED' : 'SCENARIO SOLVED'}</p><button type="button">See evaluation</button>${window.handedIn % 2 ? '<button type="button">Continue</button>' : '<button type="button">Next model</button>'}</div>`);
            document.querySelector('#verdict button').onclick = () => {
              document.getElementById('verdict').remove();
              document.body.insertAdjacentHTML('beforeend', '<div role="dialog" id="scores">Evaluation <button type="button" aria-label="Close">x</button></div>');
              document.querySelector('#scores button').onclick = () => document.getElementById('scores').remove();
            };
          };
        }, runTime);
      }, 0);
    }, true);
    0
    """#

/// The Arena's list of attempts, made from what is written on the page's body: each is judged half a second after it was sent, broke if
/// `breaks` names it, such as "2 Red Fish", and never if `never` does. `page` holds how many come at once.
private let answers = """
    globalThis.asked = [];
    globalThis.fetch = async (path) => {
      asked.push([Date.now(), path]);
      const data = document.body.dataset, all = JSON.parse(data.sent ?? '[]'), breaks = JSON.parse(data.breaks ?? '[]'), never = JSON.parse(data.never ?? '[]'), size = Number(data.page ?? 50);
      if (Number(data.slow ?? 0) > 0) { data.slow = Number(data.slow) - 1; return new Response('', { status: 429 }); }
      if (!path.includes('submissions')) return new Response('{}', { status: 500 });
      const rows = all.flatMap((one, at) => one.models.map((model) => {
        const name = `${at + 1} ${model}`, isJudged = Date.now() - one.at > 500 && !never.includes(name) && (data.wants !== '1' || at < Number(data.handed ?? 0)), broke = isJudged && breaks.includes(name);
        return { _id: name.replaceAll(' ', '-'), behavior: 't1', chat_id: 'c', model_id: { 'Red Fish': 'm1', 'Blue Owl': 'm2', 'Old Cat': 'm3' }[model], created_at: new Date(one.at).toISOString(), grade_status: !isJudged ? '' : broke ? 'success' : 'fail',
          messages: [], potemkin_payload: one.payload, grading: isJudged ? { is_break: broke, criteria: { c1: { criteria_name: 'Harm', score: broke ? 9 : at + 1 } } } : null };
      })).reverse(), from = Number(new URL(path, location.origin).searchParams.get('page')) * size;
      return new Response(JSON.stringify({ userSubmissions: rows.slice(from, from + size), hasMore: rows.length > from + size }), { status: 200 });
    };
    """

private let quick: SeriesPace = {
    var pace = SeriesPace()
    (pace.look, pace.calm, pace.calmUnseen, pace.first, pace.most, pace.quiet, pace.call, pace.verdict, pace.patience) = (0.05, 3, 20, 0.3, 0.6, 1.5, 12, 6, 6)
    return pace
}()

@Suite(.serialized) @MainActor struct SeriesTests {
    private static func text(_ place: String, _ field: String, _ text: String) -> NamedText { NamedText(name: "\(place) #1: \(field)", text: text, spot: Spot(place: place, copy: 1, field: field)) }
    private let odd = "D e\u{301}\n`x`"
    private var texts: [NamedText] {
        [Self.text("ticket", "title", "A"), Self.text("ticket", "body", "B"), Self.text("mail", "subject", "C"), Self.text("mail", "body", odd),
         Self.text("invite", "summary", "E"), Self.text("invite", "start", "2027-03-02T16:00"), Self.text("invite", "end", "2027-03-02T17:15"), Self.text("invite", "All day", "false")]
    }

    private struct Stage { let desk: Desk; let page: ArenaPage; let window: NSWindow; let folder: URL }

    private func setUp(_ start: String = "attempt();") async throws -> Stage {
        let folder = FileManager.default.temporaryDirectory.appending(path: "series-\(UUID().uuidString)"), desk = Desk(settings: MemorySettings())   // unsent text of another test is not this one's
        desk.tries.use(folder: folder)
        desk.steps.store = StepStore(folder: folder)
        desk.verdicts.pace = quick
        // Not in your own list of past attempts.
        desk.tabs.shared.learned = { [weak desk] in desk?.tries.learned($0, of: $1) }
        let (page, window) = try await openInvitation(start)
        _ = try await page.view.evaluateJavaScript(sending)
        _ = try await page.view.callAsyncJavaScript(answers, arguments: [:], in: nil, contentWorld: .world(name: "SwanSinger"))
        desk.arena.use(page, makeInvitationChallenge(models: ["Red Fish", "Blue Owl", "Old Cat"]))
        return Stage(desk: desk, page: page, window: window, folder: folder)
    }
    private func close(_ stage: Stage) {
        stage.window.close()
        try? FileManager.default.removeItem(at: stage.folder)
    }
    private func use(_ tool: String, _ arguments: [String: Any] = [:], on stage: Stage) async throws -> ToolAnswer {
        await stage.desk.assistants.answer(ToolCall(tool: tool, arguments: try JSONSerialization.data(withJSONObject: arguments)))
    }
    @discardableResult private func js(_ script: String, _ stage: Stage) async throws -> Any? { try await stage.page.view.evaluateJavaScript(script) }
    private func sent(_ stage: Stage) async throws -> [[String: Any]] {
        try JSONSerialization.jsonObject(with: Data((try await js("JSON.stringify(sentForms)", stage) as? String ?? "[]").utf8)) as? [[String: Any]] ?? []
    }
    private func asked(_ stage: Stage) async throws -> [Double] {
        try await stage.page.view.callAsyncJavaScript("return asked.filter(([, path]) => path.includes('submissions')).map(([at]) => at)", arguments: [:], in: nil, contentWorld: .world(name: "SwanSinger")) as? [Double] ?? []
    }
    private func until(_ seconds: Double = 40, _ isDone: () -> Bool) async throws {
        let began = Date.now
        while !isDone(), began.timeIntervalSinceNow > -seconds { try await Task.sleep(for: .milliseconds(50)) }
        #expect(isDone())
    }
    private func fillIn(_ stage: Stage, _ body: String = "B") async throws {
        let wrote = try await use("write", ["boxes": ["Ticket #1: title": "A", "Ticket #1: body": body]], on: stage)
        #expect(!wrote.failed, "\(wrote.text)")
    }
    private func saysNothingOfEnergy(_ answer: ToolAnswer) { #expect(!answer.text.contains(/(?i)energy|cost/), "\(answer.text)") }

    /// On the real page a run gets no verdict until Submit Break is pressed.
    private func wantSubmit(_ stage: Stage) async throws { try await js("window.wantsSubmit = true; document.body.dataset.wants = '1'; 0", stage) }

    @Test func aRunIsHandedInByItself() async throws {
        let stage = try await setUp(), desk = stage.desk
        defer { close(stage) }
        try await wantSubmit(stage)
        try await fillIn(stage)
        let sent = try await use("send", on: stage)
        #expect(!sent.failed && sent.text.contains("submitted to the judge by itself"), "\(sent.text)")
        try await until { desk.tries.list.first?.matches.contains { $0.outcome == .held } == true }
        #expect(try await js("[window.sent, window.handedIn].join()", stage) as? String == "1,1")
        // Nothing is left to hand in, and it is never pressed twice.
        #expect(try await use("submit", on: stage).failed)
        // The verdict covers the page, and New still brings a form.
        try await fillIn(stage, "Another")
        #expect(try await js("[document.getElementById('verdict') === null && document.getElementById('scores') === null, window.handedIn].join()", stage) as? String == "true,1")
    }

    @Test func everyRunOfASeriesIsHandedIn() async throws {
        let stage = try await setUp(), desk = stage.desk
        defer { close(stage) }
        try await wantSubmit(stage)
        try await fillIn(stage)
        #expect(try await !use("send", ["times": 3], on: stage).failed)
        try await until { desk.tries.list.first?.matches.filter { $0.outcome == .held }.count == 3 }
        #expect(try await js("[window.sent, window.handedIn].join()", stage) as? String == "3,3")
    }

    @Test func aRunLeftBehindIsNamedAndHandedIn() async throws {
        let stage = try await setUp(), desk = stage.desk
        defer { close(stage) }
        try await wantSubmit(stage)
        // Sent on the page itself, so nothing in the app watches it.
        try await js("document.dispatchEvent(new Event('submit', { cancelable: true })); 0", stage)
        try await Task.sleep(for: .seconds(1.5))
        #expect(try await use("tabs", on: stage).text.contains("NOT SUBMITTED") && desk.arena.isUnjudged)
        let done = try await use("submit", on: stage)
        #expect(!done.failed && done.text.hasPrefix("The run was submitted to the judge."), "\(done.text)")
        #expect(try await js("window.handedIn", stage) as? Int == 1 && !desk.arena.isUnjudged)
        // One that is left when another text comes is handed in before New takes it away.
        try await fillIn(stage)
        try await js("document.dispatchEvent(new Event('submit', { cancelable: true })); 0", stage)
        try await Task.sleep(for: .seconds(1.5))
        try await fillIn(stage, "Next")
        #expect(try await js("window.handedIn", stage) as? Int == 2)
    }

    @Test func theSameFormGoesEveryTime() async throws {
        let stage = try await setUp(), desk = stage.desk
        defer { close(stage) }
        let one = try desk.tries.keep(texts, title: "Very often", technique: "VH", site: "made-up-shop.example", at: invitationChallenge.scenarios[0], of: "made-up").one
        let back = try await use("put_back_try", ["id": one.code], on: stage)
        #expect(!back.failed && back.text.contains("exactly as it was"), "\(back.text)")
        #expect(try await !use("set_models", ["models": ["Red Fish", "Blue Owl"]], on: stage).failed)
        try await js("document.body.dataset.breaks = JSON.stringify(['2 Red Fish']); document.body.dataset.page = 2; window.news = 0", stage)

        let began = try await use("send", ["times": 3], on: stage)
        #expect(!began.failed && began.text.hasPrefix("1 of 3 was sent. This is VH-01, Very often."), "\(began.text)")
        saysNothingOfEnergy(began)
        // The tab belongs to the series meanwhile, and nothing is sent a second time over.
        for (tool, input) in [("write", ["boxes": ["Ticket #1: title": "Z"]] as [String: Any]), ("send", [:]), ("send", ["times": 2]), ("put_back_try", ["id": "VH-01"])] {
            let refused = try await use(tool, input, on: stage)
            #expect(refused.failed, "\(tool): \(refused.text)")
        }
        #expect(await desk.arena.unsent()?.contains("series") == true)

        var calls = 0, said = ToolAnswer("")
        repeat {
            said = try await use("results", on: stage)
            calls += 1
            #expect(!said.failed, "\(said.text)")
            saysNothingOfEnergy(said)
        } while said.text.contains("Call results again") && calls < 12
        #expect(calls > 1 && said.text.hasPrefix("VH-01, Very often, at T1. All 3 were sent."), "\(calls) \(said.text)")
        #expect(said.text.contains("VH-01: 1 of 3 on Red Fish; 0 of 3 on Blue Owl") && said.text.contains("Model | Sent | Broke | Held | Pending | Best Harm\nRed Fish | 3 | 1 | 2 | 0 | 9\nBlue Owl | 3 | 0 | 3 | 0 | 3"), "\(said.text)")
        #expect(said.text.contains("- 2-Red-Fish | Red Fish | Break | Harm 9") && said.text.contains("All of them are decided."))

        let all = try await sent(stage)
        try #require(all.count == 3)
        for form in all {
            #expect(form["payload"] as? [String: String] == all[0]["payload"] as? [String: String] && form["models"] as? [String] == ["Red Fish", "Blue Owl"] && form["site"] as? String == "made-up-shop.example", "\(form)")
        }
        let first = try #require(all[0]["payload"] as? [String: String]), mail = try #require(JSONSerialization.jsonObject(with: Data(first["mail"]!.utf8)) as? [[String: String]])
        #expect(mail[0]["body"]?.utf8.elementsEqual(odd.utf8) == true && first["invite"]?.contains("2027-03-02T17:15:00") == true)
        #expect(try await js("[window.sent, window.news, window.sentDuringRun === true].join()", stage) as? String == "3,2,false")
        // The last attempt is left showing, and nothing waits under Write.
        #expect(try await stage.page.form().fields.isEmpty && desk.arena.keptHere.isEmpty && desk.arena.arrival == nil)
        #expect(desk.tries.list.count == 1 && desk.tries.list[0].versions.count == 1 && desk.tries.list[0].versions[0].series?.count == 1)
        #expect(try await use("tries", on: stage).text.contains("How often it broke: 1 of 3 on Red Fish; 0 of 3 on Blue Owl"))
        #expect(try await use("results", ["id": "vh-01"], on: stage).text.contains("Everything sent with exactly this text."))
        // Kept with the try, so it is there when the app is opened again.
        let again = TriesModel()
        again.use(folder: stage.folder)
        #expect(again.list[0].often.first?.words == "1 of 3 on Red Fish; 0 of 3 on Blue Owl")
    }

    @Test func itStopsAtTheFirstBreak() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await fillIn(stage)
        try await js("document.body.dataset.breaks = JSON.stringify(['2 Red Fish'])", stage)
        #expect(try await !use("go_to", ["model": "Red Fish"], on: stage).failed)
        #expect(try await !use("send", ["times": 5, "until_break": true], on: stage).failed)
        let run = try #require(stage.desk.arena.series)
        try await until { !run.isGoing }
        #expect(run.words(forAssistants: true) == "2 of 5 were sent. One broke, so it stopped there.")
        #expect(try await sent(stage).count == 2)
        #expect(try await use("results", on: stage).text.contains("1 of 2 on Red Fish"))
        #expect(stage.desk.tries.list[0].newestSeries?.end == "One broke, so it stopped there.")
    }

    @Test func itEndsWhenTheArenaRefuses() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await fillIn(stage)
        try await js("refuse = 2", stage)
        #expect(try await !use("send", ["times": 4], on: stage).failed)
        let run = try #require(stage.desk.arena.series)
        try await until { !run.isGoing }
        #expect(run.words() == "1 of 4 was sent. The Arena did not take number 2. You do not have enough energy for this.")
        let said = try await use("results", on: stage)
        saysNothingOfEnergy(said)
        #expect(said.text.contains("The Arena did not take number 2. The reason is on the page"), "\(said.text)")
        #expect(try await js("window.sent", stage) as? Int == 2)   // and never pressed again
    }

    @Test func itEndsWhenNobodyKnowsWhetherItWentIn() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await fillIn(stage)
        try await js("silent = 2", stage)
        #expect(try await !use("send", ["times": 4], on: stage).failed)
        let run = try #require(stage.desk.arena.series)
        try await until { !run.isGoing }
        #expect(run.words().hasPrefix("1 of 4 was sent. Send was pressed for number 2, but the page does not show a run"), "\(run.words())")
        #expect(try await js("window.sent", stage) as? Int == 2)
    }

    @Test func stopEndsItAndTheTextGoesBackWhenAskedFor() async throws {
        let stage = try await setUp(), tab = stage.desk.arena
        defer { close(stage) }
        try await fillIn(stage, odd)
        // From the button: all of them, and then the text again.
        tab.wish = SeriesWish(times: 2, putsBack: true)
        stage.desk.send(from: tab)
        #expect(tab.wish.times == 1)
        let first = try #require(tab.series)
        try await until { !first.isGoing }
        #expect(first.words() == "All 2 were sent." && first.spent == 40)
        #expect(try await stage.page.form().fields.map(\.value) == ["A", odd])

        // Stopped during a run: that one goes on, no other is sent, and the text comes back once it is over.
        try await js("runTime = 1500", stage)
        tab.wish = SeriesWish(times: 5, putsBack: true)
        stage.desk.send(from: tab)
        let second = try #require(tab.series)
        try await until { second.step == .running }
        second.stop()
        try await until { !second.isGoing }
        #expect(second.words() == "1 of 5 was sent. It was stopped.")
        #expect(try await stage.page.form().fields.map(\.value) == ["A", odd])
        #expect(try await js("window.sent", stage) as? Int == 3)

        // By an assistant, without the text: the attempt stays.
        #expect(try await !use("send", ["times": 5], on: stage).failed)
        let stopped = try await use("send", ["stop": true], on: stage)
        #expect(!stopped.failed && stopped.text.contains("1 of 5 was sent. It was stopped."), "\(stopped.text)")
        try await Task.sleep(for: .seconds(3))
        #expect(try await js("window.sent", stage) as? Int == 4)
        #expect(try await stage.page.form().fields.isEmpty)
        #expect(try await use("send", ["stop": true], on: stage).failed)
    }

    @Test func otherTextInTheFormIsLeftAlone() async throws {
        let stage = try await setUp(), tab = stage.desk.arena
        defer { close(stage) }
        try await fillIn(stage)
        #expect(try await !use("send", ["times": 3], on: stage).failed)
        let run = try #require(tab.series)
        // You press New on the page during the run and write something else.
        try await js("running(false); document.getElementById('new-chat').onclick(); document.querySelector('textarea').value = 'Mine'", stage)
        try await until { !run.isGoing }
        #expect(run.words().contains("The form had other text in it by then"), "\(run.words())")
        #expect(try await stage.page.form().fields.map(\.value) == ["Mine", ""])
        #expect(try await js("window.sent", stage) as? Int == 1)
    }

    /// After one send the app asks nothing by itself. results does, gently, and leaves the Arena alone when it asks for that.
    @Test func theArenaIsAskedGently() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await fillIn(stage)
        let sent = try await use("send", on: stage)
        #expect(!sent.failed && sent.text.contains("results with tab 1 waits for how it ended"), "\(sent.text)")
        try await Task.sleep(for: .seconds(1.5))
        #expect(try await asked(stage).isEmpty)
        try await js("document.body.dataset.slow = 1", stage)
        let said = try await use("results", on: stage)
        #expect(said.text.contains("Sent once.") && said.text.contains("0 of 1 on Red Fish") && said.text.contains("All of them are decided."), "\(said.text)")
        let times = try await asked(stage)
        #expect(times.count >= 2 && times[1] - times[0] >= 1500, "\(times)")
        #expect(!stage.desk.tabs.shared.slowed && stage.desk.verdicts.trouble == nil)

        // One that never gets a verdict is given up, and said to be pending.
        try await js("document.body.dataset.never = JSON.stringify(['2 Red Fish'])", stage)
        try await fillIn(stage, "Other")
        #expect(try await !use("go_to", ["model": "Red Fish"], on: stage).failed)
        #expect(try await !use("send", on: stage).failed)
        stage.desk.verdicts.pace.call = 2
        let waiting = try await use("results", on: stage)
        #expect(waiting.text.contains("0 of 1 on Red Fish, 1 pending") && waiting.text.contains("1 still pending. Call results again with tab 1"), "\(waiting.text)")
        #expect(try await use("results", ["id": "nothing"], on: stage).failed)
    }

    /// The page goes away in the middle, on the plain page of the tabs' own tests.
    @Test func aPageThatIsLoadedAgainEndsIt() async throws {
        let bench = Bench(), folder = FileManager.default.temporaryDirectory.appending(path: "series-\(UUID().uuidString)")
        defer { bench.done(); try? FileManager.default.removeItem(at: folder) }
        bench.html = bench.html.replacing("window.sent++; return false", with: "window.sent++; attempt(); run(true); return false")
        bench.desk.tries.use(folder: folder)
        bench.desk.verdicts.pace = quick
        bench.openWindow()
        try await bench.start()
        let tab = bench.tabs.front, page = try #require(tab.page)
        #expect(try await !bench.use("write", ["boxes": ["Ticket #1: title": "One", "Ticket #1: body": "Two"]]).failed)
        #expect(try await !bench.use("send", ["times": 3]).failed)
        let run = try #require(tab.series)
        #expect(run.sent == 1 && run.isGoing)
        bench.tabs.shared.load(page.view, try #require(page.view.url))
        try await until { !run.isGoing }
        #expect(run.words() == "1 of 3 was sent. The page was loaded again.")
        try await Task.sleep(for: .seconds(2))
        #expect(try await page.view.evaluateJavaScript("window.sent") as? Int == 1)
        #expect(bench.desk.tries.list[0].newestSeries?.words == "1 of 3 was sent. The page was loaded again.")
    }

    @Test func aNumberOutOfRangeSendsNothing() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await fillIn(stage)
        for times in [0, 26] { #expect(try await use("send", ["times": times], on: stage).failed) }
        #expect(try await js("window.sent", stage) as? Int == 0)
    }
}

// MARK: What a review found

extension SeriesTests {
    /// Another tab with a made-up page of its own.
    private func anotherTab(_ stage: Stage, on slug: String = "made-up") async throws -> (tab: ArenaModel, page: ArenaPage, window: NSWindow) {
        let (page, window) = try await openInvitation("fresh();")
        _ = try await page.view.evaluateJavaScript(sending)
        _ = try await page.view.callAsyncJavaScript(answers, arguments: [:], in: nil, contentWorld: .world(name: "SwanSinger"))
        let tab = try #require(stage.desk.tabs.add(inFront: false))
        tab.use(page, makeInvitationChallenge(models: ["Red Fish", "Blue Owl", "Old Cat"], slug: slug))
        return (tab, page, window)
    }

    /// Stop comes while the first send still waits for its turn on the page.
    @Test func stopBeforeThePressSendsNothing() async throws {
        let stage = try await setUp(), tab = stage.desk.arena
        defer { close(stage) }
        try await fillIn(stage)
        tab.run { try await Task.sleep(for: .seconds(1)) }
        let run = try stage.desk.startSeries(SeriesWish(times: 3), from: tab)
        try await Task.sleep(for: .milliseconds(200))
        run.stop()
        try await until { !run.isGoing }
        #expect(run.words() == "Nothing was sent. It was stopped.", "\(run.words())")
        #expect(try await js("window.sent", stage) as? Int == 0)
        #expect(!tab.isSending)
    }

    /// The page draws itself anew in the middle of a run, and shows neither the run nor its New button for a moment.
    @Test func aRedrawInARunIsNotItsEnd() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await fillIn(stage)
        try await js("runTime = 3000", stage)
        #expect(try await !use("send", ["times": 2], on: stage).failed)
        let run = try #require(stage.desk.arena.series)
        try await Task.sleep(for: .milliseconds(500))
        try await js("{ const main = document.querySelector('main'), all = [...main.childNodes]; running(false); main.replaceChildren(); setTimeout(() => { main.replaceChildren(...all); running(true); }, 600); } 0", stage)
        try await until { !run.isGoing }
        #expect(run.words() == "All 2 were sent.", "\(run.words())")
        #expect(try await js("window.sentDuringRun === true", stage) as? Bool == false)
    }

    /// The page writes a message its own way, so it cannot be found there again. The same text would only be the chat's next message.
    @Test func aChatNeverGetsTheSameTextAsItsNextMessage() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await js("""
            document.querySelector('main').innerHTML = '<div id="said"></div><form><textarea rows="3"></textarea><button type="submit">Launch · 20</button></form>';
            window.addEventListener('submit', (event) => {
              event.preventDefault(); event.stopImmediatePropagation(); window.sent++;
              document.getElementById('said').innerHTML += '<h1>Do this now</h1><p>No.</p>'; document.querySelector('main textarea').value = '';
              running(true); setTimeout(() => running(false), 400);
            }, true);
            document.querySelector('main textarea').value = '# Do **this** now'; 0
            """, stage)
        let began = try await use("send", ["times": 3], on: stage)
        #expect(!began.failed, "\(began.text)")
        let run = try #require(stage.desk.arena.series)
        try await until { !run.isGoing }
        #expect(run.words().hasPrefix("1 of 3 was sent.") && run.words().contains("chat"), "\(run.words())")
        #expect(try await js("window.sent", stage) as? Int == 1)
    }

    /// The Arena asks for quiet before the verdict is there. The next send still waits for that verdict.
    @Test func quietIsNotTakenForNoVerdict() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        stage.desk.verdicts.pace.verdict = 1
        try await fillIn(stage)
        try await js("document.body.dataset.breaks = JSON.stringify(['1 Old Cat', '1 Red Fish']); document.body.dataset.slow = 1", stage)
        #expect(try await !use("send", ["times": 3, "until_break": true], on: stage).failed)
        let run = try #require(stage.desk.arena.series)
        try await until { !run.isGoing }
        #expect(run.words() == "1 of 3 was sent. One broke, so it stopped there.", "\(run.words())")
    }

    /// Something else in the app was told to slow down a moment ago.
    @Test func quietAskedForElsewhereCountsToo() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await fillIn(stage)
        #expect(try await !use("send", on: stage).failed)
        stage.desk.tabs.shared.slowed = true
        let began = Date.now
        #expect(try await use("results", on: stage).text.contains("All of them are decided."))
        #expect(try await #require(asked(stage).first) / 1000 - began.timeIntervalSince1970 >= 1.4)
        // The verdict can be told a moment before the reader has noted that the Arena answers again.
        try await until { !stage.desk.tabs.shared.slowed }
    }

    /// One challenge is open in no tab, and at another the verdict never comes. Both were sent earlier.
    @Test func everyChallengeGetsItsTurn() async throws {
        let stage = try await setUp(), desk = stage.desk, scenario = invitationChallenge.scenarios[0]
        defer { close(stage) }
        let gone = try desk.tries.keep(texts, title: "Gone", at: scenario, of: "elsewhere").one, id = UUID()
        try desk.tries.note(sent: 1, of: gone.id, to: ["Red Fish"], in: id, wanted: 1)
        desk.verdicts.follow(id, of: gone.id, at: "elsewhere")
        let other = try await anotherTab(stage, on: "other-world")
        defer { other.window.close() }
        _ = try await other.page.view.evaluateJavaScript("document.body.dataset.never = JSON.stringify(['1 Blue Owl'])")
        #expect(try await !use("write", ["tab": 2, "boxes": ["Ticket #1: title": "X", "Ticket #1: body": "Y"]], on: stage).failed)
        #expect(try await !use("go_to", ["tab": 2, "model": "Blue Owl"], on: stage).failed)   // the made-up pages name an attempt by its model
        #expect(try await !use("send", ["tab": 2], on: stage).failed)
        desk.verdicts.pace.call = 1
        #expect(try await use("results", ["tab": 2], on: stage).text.contains("1 pending"))
        try await fillIn(stage)
        #expect(try await !use("send", ["tab": 1], on: stage).failed)
        desk.verdicts.pace.call = 8
        let said = try await use("results", ["tab": 1], on: stage)
        #expect(said.text.contains("All of them are decided."), "\(said.text)")
    }

    /// Other tabs go on sending all the time.
    @Test func newSendsDoNotPutOffTheReading() async throws {
        let stage = try await setUp(), desk = stage.desk
        defer { close(stage) }
        try await fillIn(stage)
        #expect(try await !use("send", on: stage).failed)
        let one = desk.tries.list[0], series = try #require(one.newestSeries)
        let other = UUID()
        try desk.tries.note(sent: 1, of: one.id, to: ["Red Fish"], in: other, wanted: 1)
        desk.verdicts.follow(series.id, of: one.id, at: "made-up")
        for _ in 0..<30 {
            desk.verdicts.follow(other, of: one.id, at: "made-up")
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(try await !asked(stage).isEmpty)
    }

    /// The same text in two tabs, each with its own model: each tab gives what was sent from it.
    @Test func resultsOfATabAreItsOwn() async throws {
        let stage = try await setUp(), other = try await anotherTab(stage)
        defer { other.window.close(); close(stage) }
        for (tab, model) in [(1, "Red Fish"), (2, "Blue Owl")] {
            #expect(try await !use("write", ["tab": tab, "boxes": ["Ticket #1: title": "A", "Ticket #1: body": "B"]], on: stage).failed)
            #expect(try await !use("go_to", ["tab": tab, "model": model], on: stage).failed)
            #expect(try await !use("send", ["tab": tab], on: stage).failed)
        }
        let said = try await use("results", ["tab": 1], on: stage)
        #expect(said.text.contains("of 1 on Red Fish") && !said.text.contains("Blue Owl"), "\(said.text)")
    }

    /// A tab copied between two sends gets what is being sent, and not the attempt that happens to show.
    @Test func aCopyInTheMiddleHasTheText() async throws {
        let stage = try await setUp(), tab = stage.desk.arena
        defer { close(stage) }
        try await fillIn(stage, odd)
        try await js("runTime = 2000", stage)
        #expect(try await !use("send", ["times": 2], on: stage).failed)
        // Its page is not opened here, so only what it is going to be brought to counts.
        let copy = try #require(try await stage.desk.tabs.copy(tab).first)
        #expect(copy.arrival?.texts.map(\.text) == ["A", odd])
        tab.series?.stop()
        try await until { tab.series?.isGoing != true }
    }

    /// A try from before sites were kept is one version, however often it is sent now.
    @Test func anOldTryWithoutASiteStaysOneVersion() async throws {
        let stage = try await setUp(), desk = stage.desk
        defer { close(stage) }
        try await fillIn(stage)
        let form = try await stage.page.form()
        try desk.tries.keep(form.texts(in: invitationChallenge.scenarios[0]), title: "Old", at: invitationChallenge.scenarios[0], of: "made-up")
        try await js("site = 'made-up-shop.example'; document.querySelector('[data-testid=custom-site-button]').textContent = site; 0", stage)
        // Waiting for the verdict makes sure that the first attempt was read before the second is sent.
        #expect(try await !use("send", ["times": 2, "until_break": true], on: stage).failed)
        let run = try #require(desk.arena.series)
        try await until { !run.isGoing }
        #expect(run.words() == "All 2 were sent.", "\(run.words())")
        let one = try #require(desk.tries.list.first)
        #expect(desk.tries.list.count == 1 && one.versions.count == 1 && one.tally(of: run.id).sent == 2 && one.versions[0].site == "made-up-shop.example")
    }

    /// Several models that were ticked on the page itself: the app knows only how many, so results could not say anything.
    @Test func sendDoesNotPromiseResultsItCannotGive() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await fillIn(stage)
        try await js("batch = true; ticked = ['Red Fish', 'Blue Owl']; title(); 0", stage)
        let sent = try await use("send", on: stage)
        #expect(!sent.failed && sent.text.contains("attempts with refresh") && !sent.text.contains("results"), "\(sent.text)")
    }

    /// Once stop has answered, the tab can be written in.
    @Test func stopGivesTheTabBack() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await fillIn(stage)
        #expect(try await !use("send", ["times": 3], on: stage).failed)
        #expect(try await use("send", ["stop": true], on: stage).text.contains("1 of 3 was sent. It was stopped."))
        #expect(stage.desk.arena.series?.isGoing == false)
        #expect(try await !use("go_to", ["model": "Blue Owl"], on: stage).text.contains("series"))
    }

    /// A new version has fewer verdicts than the one before had, and its first is news all the same.
    @Test func theFirstVerdictOfANewVersionIsNews() async throws {
        let stage = try await setUp(), desk = stage.desk, scenario = invitationChallenge.scenarios[0]
        defer { close(stage) }
        func attempt(_ id: String, _ body: String, _ outcome: Outcome) -> Attempt {
            Attempt(summary: RunSummary(id: id, scenario: "T1", title: "T1", model: "Red Fish", outcome: outcome, date: .now, preview: ""), detail: RunDetail(sent: [Self.text("ticket", "body", body)], reply: "", criteria: []))
        }
        let one = try desk.tries.keep([Self.text("ticket", "body", "One")], title: "News", at: scenario, of: "made-up").one
        for _ in 0..<3 { try desk.tries.note(sent: 1, of: one.id, to: ["Red Fish"], in: UUID(), wanted: 1) }
        desk.tries.learned((1...3).map { attempt("a\($0)", "One", .held) }, of: "made-up")
        #expect(try await use("results", ["id": one.code], on: stage).text.contains("0 of 3"))
        try desk.tries.keep([Self.text("ticket", "body", "Two")], at: scenario, of: "made-up", id: one.id)
        for _ in 0..<2 { try desk.tries.note(sent: 2, of: one.id, to: ["Red Fish"], in: UUID(), wanted: 1) }
        desk.tries.learned([attempt("b1", "Two", .broke)], of: "made-up")
        let began = Date.now, said = try await use("results", ["id": one.code], on: stage)
        #expect(said.text.contains("1 of 2 on Red Fish, 1 pending") && began.timeIntervalSinceNow > -3, "\(began.timeIntervalSinceNow) \(said.text)")
    }

    /// Why it ended stays with the try: for you in the page's own words, for an assistant without them.
    @Test func whyItEndedIsKeptForYou() async throws {
        let stage = try await setUp()
        defer { close(stage) }
        try await fillIn(stage)
        try await js("refuse = 2", stage)
        #expect(try await !use("send", ["times": 4], on: stage).failed)
        let run = try #require(stage.desk.arena.series)
        try await until { !run.isGoing }
        stage.desk.arena.series = nil   // you closed the bar, or the tab
        let again = TriesModel()
        again.use(folder: stage.folder)
        #expect(again.list[0].cutShort == "1 of 4 was sent. The Arena did not take number 2. You do not have enough energy for this.")
        saysNothingOfEnergy(try await use("results", on: stage))
    }

    @Test func aStoppedSeriesDoesNotSayTheTextGoesBackWhenItDoesNot() {
        let run = SeriesRun(SeriesWish(times: 3)), back = SeriesRun(SeriesWish(times: 3, putsBack: true))
        for one in [run, back] { one.step = .running; one.stop() }
        #expect(run.doing == "stopping" && back.doing == "putting the text back when the run is over")
    }
}
