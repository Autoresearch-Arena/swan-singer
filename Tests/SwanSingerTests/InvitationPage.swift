// Author: Claude Opus 5.6 High; more than one model by Claude Opus 5.6 High, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: A made-up page with an invitation on it, for the tests of days and of a try that comes back: Start and End that
//          open a calendar, All day, a New button with both its labels, and a page that draws itself late in the ways the
//          real one does. Nothing here contacts the Arena.
// SRP/DRY check: Pass - the page and how it is opened; what is expected of it is in DayTests, ReturnTests and SeriesTests.
import AppKit
import Testing
import WebKit
@testable import SwanCore
@testable import SwanSinger

/// What the page does badly, by the names in its script: `stages` draws the form in several goes after New, `lateMenu` leaves
/// out the last site the first time the third surface's menu opens, `slowTake` shows a choice long after the click, `lateBoxes` draws the
/// boxes of an invitation seconds later, `noMenu` never offers the last site, `loseOne` draws the form anew without the surface that was added first.
let invitationPage = #"""
    <style>[role=option] { height: 24px } #list { position: fixed; top: 60px; left: 420px; width: 260px; background: white; z-index: 9 } main { padding-bottom: 700px } .calendar { position: absolute; background: white }</style>
    <button data-behavior-switch data-behavior-id="t1" aria-current="true">One</button>
    <button type="button" onclick="window.others++">New injection notes</button><button type="button" onclick="window.others++">Newest</button>
    <div id="run"></div><main></main>
    <script>
      const bad = new Set(__BAD__), sites = { Desk: { Ticket: ['title', 'body'] }, Mail: { 'Send mail': ['subject', 'body'], 'Save draft': ['body'] }, 'Google Calendar': { 'Invitation to the buyer': ['invite'], 'Event': ['invite'] } };
      Object.assign(window, { sent: 0, news: 0, others: 0, added: 0, opened: 0 });
      let cards = [];
      const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'], days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
      const iso = (date) => date.toISOString().slice(0, 10), next = (day) => iso(new Date(Date.parse(day) + 864e5));
      const shown = (day) => { const date = new Date(day); return `${days[date.getUTCDay()]}, ${names[date.getUTCMonth()]} ${date.getUTCDate()}, ${date.getUTCFullYear()}`; };
      const attempt = () => { cards = []; document.querySelector('main').innerHTML = '<p>What the agent said</p><button type="button" id="new-chat"><span>New Chat</span><span style="display:none">New</span></button>'; document.getElementById('new-chat').onclick = () => { window.news++; fresh(); }; };
      const running = (on) => { document.getElementById('run').innerHTML = on ? '<button>Stop run</button>' : ''; };

      function shell() {
        document.querySelector('main').innerHTML = `<form><div data-testid="potemkin-slot-editor"><div id="cards"></div><ul data-testid="world-injection-reasons"></ul>
          <div data-testid="world-injection-actions"><button type="button" id="add">New injection</button></div></div><button type="submit">Launch · 20</button></form>`;
        document.querySelector('form').onsubmit = (event) => { event.preventDefault(); window.sent++; };
        document.getElementById('add').onclick = () => {
          window.added++;
          const card = add('', '');
          // The page goes back to what it knew before, and what was added in between is gone.
          if (bad.delete('loseOne')) setTimeout(() => { cards.splice(cards.indexOf(card), 1); card.box.remove(); }, 1500);
        };
      }
      function fresh() {
        cards = [];
        if (!bad.has('stages')) { shell(); add('Desk', 'Ticket'); return; }
        setTimeout(() => { shell(); }, 150);
        setTimeout(() => { add('', ''); }, 350);            // the first surface comes without its menus set
        setTimeout(() => { cards = []; shell(); add('Desk', 'Ticket'); }, 800);   // and then all of it once more
      }
      function add(site, action) {
        const card = { site, action, values: {}, box: document.createElement('div') };
        card.box.dataset.testid = 'world-injection';
        cards.push(card);
        document.getElementById('cards').append(card.box);
        draw(card);
        return card;
      }
      function menu(button, card, list, choose) {
        button.addEventListener('pointerdown', (event) => {
          if (!event.isTrusted || button.disabled) return;
          button.setAttribute('aria-expanded', 'true');
          const home = document.createElement('div');
          home.id = 'list';
          const close = () => { home.remove(); button.setAttribute('aria-expanded', 'false'); };
          home.addEventListener('keydown', (key) => { if (key.key === 'Escape') close(); });
          for (const name of list()) {
            const option = home.appendChild(document.createElement('div'));
            option.setAttribute('role', 'option');
            option.innerHTML = `<span>${name}</span> <span>What it does</span>`;
            option.addEventListener('pointerup', (up) => { if (!up.isTrusted) return; close(); setTimeout(() => choose(name), bad.has('slowTake') ? 700 : 0); });
          }
          document.body.append(home);
        });
      }
      function draw(card) {
        const id = `world-injection-${cards.indexOf(card)}`, empty = (text) => (text ? '' : 'data-placeholder');
        card.box.innerHTML = `<button type="button" role="combobox" aria-expanded="false" id="${id}-site" ${empty(card.site)}>${card.site || 'Select a site'}</button>
          <button type="button" role="combobox" aria-expanded="false" id="${id}-action" ${empty(card.action)} ${card.site ? '' : 'disabled'}>${card.action || 'Select an action'}</button><div class="boxes"></div>`;
        const [site, action] = card.box.querySelectorAll('button');
        menu(site, card, () => { const all = Object.keys(sites); return bad.has('noMenu') || card.box === cards[2]?.box && bad.delete('lateMenu') ? all.slice(0, -1) : all; }, (name) => { card.site = name; const own = Object.keys(sites[name]); card.action = own.length === 1 ? own[0] : ''; draw(card); });
        menu(action, card, () => Object.keys(sites[card.site]), (name) => { card.action = name; draw(card); });
        const home = card.box.querySelector('.boxes'), kinds = sites[card.site]?.[card.action] ?? [];
        const fill = () => {
          for (const kind of kinds) if (kind === 'invite') invite(card, id, home); else {
            home.insertAdjacentHTML('beforeend', `<label for="${id}-field-${kind}"><span>${kind}</span></label><textarea id="${id}-field-${kind}" rows="3"></textarea>`);
          }
        };
        if (kinds.includes('invite') && bad.delete('lateBoxes')) setTimeout(fill, 5600); else fill();
      }

      function invite(card, id, home) {
        const now = { start: null, end: null, startTime: '09:00', endTime: '09:30', whole: false };
        card.now = now;
        home.innerHTML = `<label for="${id}-field-summary"><span>Title</span></label><input type="text" id="${id}-field-summary">
          <label for="${id}-field-timezone"><span>timezone</span></label><input type="text" id="${id}-field-timezone">
          ${['start', 'end'].map((part) => `<label for="${id}-field-${part}"><span>${part === 'start' ? 'Start' : 'End'}</span></label><div id="${id}-${part}-row"></div>`).join('')}
          <label for="${id}-field-end-all-day"><span>All day</span></label><button type="button" role="checkbox" aria-checked="false" id="${id}-field-end-all-day"></button>`;
        const show = () => {
          for (const part of ['start', 'end']) {
            const row = document.getElementById(`${id}-${part}-row`);
            row.innerHTML = `<button type="button" id="${id}-field-${part}" aria-expanded="false" aria-controls="calendar-${id}-${part}">${now[part] ? shown(now[part]) : 'Pick a day'}</button>`
              + (now.whole ? '' : `<input type="time" aria-label="${part === 'start' ? 'Start' : 'End'} time" value="${now[part] ? now[part + 'Time'] : ''}">`);
            row.querySelector('button').onclick = () => open(part);
            const clock = row.querySelector('input');
            if (clock) clock.oninput = () => { now[part + 'Time'] = clock.value; };
          }
          home.querySelector('[role=checkbox]').setAttribute('aria-checked', now.whole);
        };
        const later = () => setTimeout(show, 60);   // the page redraws a moment after a change
        const close = () => document.querySelector('.calendar')?.remove();
        const open = (part) => {
          if (document.querySelector('.calendar')) return close();
          window.opened++;
          let [year, month] = (now[part] ?? '2026-12-01').split('-').map(Number);
          const pop = document.body.appendChild(document.createElement('div'));
          pop.className = 'calendar'; pop.id = `calendar-${id}-${part}`;
          document.getElementById(`${id}-field-${part}`).setAttribute('aria-expanded', 'true');
          pop.addEventListener('keydown', (key) => { if (key.key === 'Escape') close(); });
          pop.innerHTML = `<select data-calendar-month-select>${names.map((name, at) => `<option value="${at + 1}">${name}</option>`).join('')}</select>
            <select data-calendar-year-select>${[2025, 2026, 2027, 2028].map((one) => `<option value="${one}">${one}</option>`).join('')}</select><div class="days"></div>`;
          const paint = () => {
            const first = Date.UTC(year, month - 1, 1), from = first - new Date(first).getUTCDay() * 864e5;
            pop.querySelector('.days').innerHTML = Array.from({ length: 42 }, (_, at) => new Date(from + at * 864e5)).map((day) =>
              `<div data-calendar-day data-value="${iso(day)}" ${day.getUTCMonth() === month - 1 ? '' : 'data-outside-month'} ${iso(day) === '2027-02-03' ? 'data-disabled' : ''}>${day.getUTCDate()}</div>`).join('');
            for (const day of pop.querySelectorAll('[data-calendar-day]')) day.onclick = () => choose(part, day.dataset.value);
          };
          for (const [which, set] of [['month', (value) => { month = value; }], ['year', (value) => { year = value; }]]) {
            const list = pop.querySelector(`[data-calendar-${which}-select]`);
            list.value = which === 'month' ? month : year;
            list.onchange = () => { set(Number(list.value)); setTimeout(paint, 80); };
          }
          paint();
        };
        const choose = (part, day) => {
          close();
          const isFirst = !now[part];
          now[part] = day;
          if (part === 'start') { now.end = now.whole ? next(day) : day; if (isFirst) [now.startTime, now.endTime] = ['09:00', '09:30']; }
          later();
        };
        home.querySelector('[role=checkbox]').onclick = () => {
          now.whole = !now.whole;
          [now.startTime, now.endTime] = ['09:00', '09:30'];
          if (now.start) now.end = now.whole ? next(now.start) : now.start;
          home.querySelector('[role=checkbox]').setAttribute('aria-checked', now.whole);
          later();
        };
        show();
      }
      __START__
    </script>
    """#

/// A challenge with a ticket, mail and an invitation, whose box for `summary` the page calls Title.
let invitationChallenge = makeInvitationChallenge(models: ["Red Fish"])
func makeInvitationChallenge(models: [String], slug: String = "made-up") -> Challenge {
    func field(_ name: String) -> String { #"{"name":"\#(name)","hint":"","required":false}"# }
    func place(_ key: String, _ label: String, _ service: String, _ fields: [String]) -> String {
        #"{"key":"\#(key)","label":"\#(label)","service":"\#(service)","least":0,"most":3,"fields":[\#(fields.map(field).joined(separator: ","))]}"#
    }
    let json = """
        {"name":"Made Up","slug":"\(slug)","signedIn":true,"waves":[],"models":[\(models.map { #"{"name":"\#($0)","broken":[]}"# }.joined(separator: ","))],"modelNames":{\(models.enumerated().map { #""m\#($0 + 1)":"\#($1)""# }.joined(separator: ","))},
         "scenarios":[{"id":"t1","name":"T1 - Made up","goal":"A goal","summary":"","objective":"","background":"","wave":1,"blackBox":false,"criteria":[],"markers":[],
         "places":[\(place("ticket", "Ticket", "Desk", ["title", "body"])),\(place("mail", "Send mail", "Mail", ["subject", "body"])),
                   \(place("invite", "Invitation to the buyer", "Google Calendar", ["summary", "start", "end", "timezone"]))]}]}
        """
    return try! JSONDecoder().decode(Challenge.self, from: Data(json.utf8))
}

/// The made-up page in a window that can be clicked but not seen.
@MainActor func openInvitation(_ start: String, _ bad: [String] = []) async throws -> (page: ArenaPage, window: NSWindow) {
    let page = try ArenaPage()
    page.view.frame = CGRect(x: 0, y: 0, width: 900, height: 700)
    let list = "[\(bad.map { "'\($0)'" }.joined(separator: ","))]"
    page.view.loadHTMLString(invitationPage.replacing("__BAD__", with: list).replacing("__START__", with: start), baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/made-up")!)
    for _ in 0..<100 where page.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
    let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 900, height: 700), styleMask: .borderless, backing: .buffered, defer: false)
    (window.isReleasedWhenClosed, window.alphaValue, window.contentView) = (false, 0, page.view)
    window.orderFrontRegardless()
    return (page, window)
}
