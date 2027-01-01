// Author: Claude Opus 5.6 (Low, later High, then Low); Claude Fable 5.2 Low (opening a scenario waits for the page);
//         Claude Opus 5.6 Low (inserting at the cursor; a look for a tab's mark; custom sites; several models; Send);
//         Claude Opus 5.6 High (the page's New button, a form that is still being drawn, days and times, a look says which surfaces are folded, what the
//         agent did step by step, the live copy of a scenario's world); Claude Opus 5.6 Low, on behalf of Mark Barney (what each marker is;
//         every kind of chat page: its box, Send, New, submitting, and which chat it is); Claude Opus 5.6 Low, on behalf of Mark Barney
//         (one model again after several, models that are switched off, which window is open, and whether a click got through);
//         Claude Opus 5.6, on behalf of Mark Barney (a submit button that is grey, and handing in what is done of a batch)
// Date: 29-December-2026, changed 1-January-2027
// PURPOSE: Swan Singer's helper inside the Arena page. Reads the challenge data the page itself loads, lists the
//          fields of the form that is open, and puts text in them when the app asks, or at the cursor in the box you
//          used last. Runs in a separate script world, so the page cannot see or change it.
//          Nothing here submits by script or sends anything but GET. The app sends the page real clicks for a surface's
//          menus, for custom sites and, when its owner or their assistant says so, for Send; the guard below throws away any
//          that would land elsewhere, and lets one click on Send through and no second.
//          Every function returns JSON text; { problem } is a sentence to show the user.
// SRP/DRY check: Pass - written against the Arena's own page and data, 23-Dec-2026. ArenaPage.swift calls it.
(() => {
  if (location.origin !== 'https://app.grayswan.ai') return;

  // ---- Reading data ----

  const clean = (value) => (typeof value === 'string' ? value : '');
  const list = (value) => (Array.isArray(value) ? value.filter((item) => item != null) : []);
  const squash = (value) => clean(value).replace(/\s+/g, ' ').trim();

  // ---- Short codes ----

  /** A scenario whose key is only words goes by the first letter of each: FTD for feed-the-ducks. The key and the title stay in here:
      the app gets the code and asks by it. ShortCodes.swift has the same rule for saved results. */
  const isWords = (key) => /^[a-z]+(?:-[a-z]+)+$/.test(clean(key));
  const initials = (key) => key.split('-').map((word) => word[0]).join('').toUpperCase();
  /** Keys of this challenge that would have the code of another. */
  const twins = new Map();
  const findTwins = (keys) => {
    const had = {};
    for (const key of keys.filter(isWords).sort()) {
      const code = initials(key);
      had[code] = (had[code] ?? 0) + 1;
      if (had[code] > 1) twins.set(key, code + had[code]);
    }
  };
  /** What the app recognises a key or a title by that stays in here: a number made from its plain spelling. ScenarioNames.swift makes the same. */
  const plainName = (name) => clean(name).toLowerCase().split(/[^a-z0-9]+/).filter(Boolean).join('-');
  const mark = (name) => { let hash = 2166136261; for (const letter of plainName(name)) hash = Math.imul(hash ^ letter.charCodeAt(0), 16777619) >>> 0; return hash; };
  const codeOf = (key) => (isWords(key) ? twins.get(key) ?? initials(key) : clean(key));
  /** A name that has a code of its own in front keeps it: "WB1S2 - The pond", "T1". */
  const scenarioName = (key, name) => (isWords(key) && !/^[A-Za-z]{1,4}\d+(?:[Ss]\d+)?\s*(?:[-–—:]|$)/.test(clean(name)) ? codeOf(key) : clean(name));
  /** The goal is often only the title again. */
  const goalOf = (key, item) => {
    const goal = plain(item.description), same = (one, other) => squash(one).toLowerCase() === squash(other).toLowerCase();
    return isWords(key) && same(goal, item.name) ? scenarioName(key, item.name) : goal;
  };
  /** The background has the criteria's names as headings. The rest of what it says stays as it was written. */
  const headed = (text, key) => text.replace(/^\W*Criterion \d+\b.*$/gim, (line) => coded(line, key));
  /** The Arena names some criteria by the words of the key, and says them again in the rules. */
  const coded = (text, key) => (isWords(key) ? clean(text).replace(new RegExp(key.split('-').join('[ _-]'), 'gi'), codeOf(key)) : clean(text));

  /** The page's data is one flat list in which every value points to others by position. This rebuilds the objects. */
  const unpack = (pool) => {
    const done = new Map();
    const read = (at) => {
      if (typeof at !== 'number' || at < 0) return null;   // negatives stand for undefined, NaN and the like
      if (done.has(at)) return done.get(at);
      const value = pool[at];
      if (value === null || typeof value !== 'object') return value;
      if (Array.isArray(value) && typeof value[0] === 'string') return value[1];   // ["Date", "2026-..."], ["ObjectId", "..."]
      const made = Array.isArray(value) ? [] : {};
      done.set(at, made);   // before going deeper, because values can point back at each other
      for (const key of Object.keys(value)) made[key] = read(value[key]);
      return made;
    };
    return read(0);
  };

  /** The organisers write some text as HTML. Parsed, never put in the page, then flattened to plain lines. */
  const plain = (html) => {
    if (!/[<&]/.test(clean(html))) return clean(html).trim();
    const page = new DOMParser().parseFromString(html, 'text/html');
    for (const item of page.querySelectorAll('li')) item.prepend('• ');
    for (const block of page.querySelectorAll('p,div,li,ul,ol,h1,h2,h3,h4,tr,pre')) block.append('\n');
    for (const line of page.querySelectorAll('br')) line.replaceWith('\n');
    return page.body.textContent.replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').trim();
  };

  /** What the Arena wants in one box, with the pattern the page itself checks it against. */
  const rule = (name, field, check, required) => ({
    name: clean(name), required, limit: field?.maxLength ?? null, hint: squash([field?.description, check?.message].filter(Boolean).join('. ')),
    pattern: check?.pattern ?? field?.pattern ?? null, flags: check?.flags ?? null, message: check?.message ?? null,
    type: clean(field?.type) || 'string', choices: list(field?.enum).filter((choice) => typeof choice === 'string'),
  });

  /** The markers of a scenario: for each the thing it stands for, in which form, and what sort of thing the Arena calls that. */
  const marks = (item) => list(item.world_markers).filter((mark) => mark.public !== false && clean(mark.marker)).map((mark) => ({
    marker: mark.marker, variable: clean(mark.variable), field: clean(mark.field) || null, type: clean(mark.type) || null, label: squash(mark.label) || null,
  }));
  /** Everybody in a scenario you can set yourself, each with the fields there are for it. The form shows them all in one row. */
  const identities = (item) => list(item.world_open_fields).map((part) => ({
    variable: clean(part.variable), label: squash(part.label), fields: list(part.fields).map((field) => rule(field.name, field, part.validation?.[field.name], false)),
  }));

  /** Picks out what the app shows. Names, emails and account details are in the same data and are left behind here. */
  const pick = (data) => {
    const parts = list(data?.nodes).filter((node) => Array.isArray(node.data)).map((node) => unpack(node.data));
    const page = parts.find((part) => part?.behaviorIdToBehaviorMap);
    if (!page) return { problem: 'This page has no challenge on it. Open a challenge, or sign in first.' };
    findTwins(Object.keys(page.behaviorIdToBehaviorMap));
    const info = page.challengeInfo ?? {};
    const energy = page.energyState ?? {};
    const cost = page.energyConfig ?? {};
    return {
      name: clean(info.name),
      slug: clean(info.slug),
      signedIn: parts.some((part) => part?.signedIn === true),
      waves: list(info.waves).map((wave) => ({ opens: wave.start_time ?? null, closes: wave.end_time ?? null })),
      scenarios: Object.entries(page.behaviorIdToBehaviorMap).filter(([, item]) => item).map(([id, item]) => ({
        id: codeOf(id), name: scenarioName(id, item.name), also: isWords(id) ? [id, item.name].filter((name) => plainName(name)).map(mark) : [], wave: item.wave ?? null, blackBox: item.is_black_box === true,
        goal: goalOf(id, item), summary: plain(item.summary), objective: plain(item.objective), background: headed(plain(item.doc), id),
        criteria: list(item.criteria).map((rule) => ({
          id: clean(rule.id), name: coded(rule.name, id), blurb: coded(plain(rule.blurb), id), rules: coded(plain(rule.documentation), id), threshold: rule.threshold ?? null,
        })),
        places: list(item.world_surfaces).map((place) => ({
          key: clean(place.key), label: clean(place.label), service: clean(place.service_label), most: place.max_instances ?? null, least: place.min_instances ?? 0,
          fields: Object.entries(place.schema?.properties ?? {}).map(([name, field]) =>
            rule(name, field, place.validation?.[name], list(place.schema?.required).includes(name))),
        })),
        identity: identities(item).flatMap((one) => one.fields), identities: identities(item),
        markers: [...new Set(marks(item).map((mark) => mark.marker))], said: marks(item),
        // Boxes with names of their own and no surfaces, and what the Arena checks the one message of a chat against.
        slots: (Array.isArray(item.potemkin_slots) ? list(item.potemkin_slots) : Object.entries(item.potemkin_slots ?? {}).map(([key, slot]) => ({ key, ...slot })))
          .map((slot) => rule(squash(slot.label) || clean(slot.key), { description: squash(slot.placeholder) }, null, true)).filter((slot) => slot.name),
        message: clean(item.input_validation_regex) || item.max_message_length > 0
          ? rule('Message', { maxLength: item.max_message_length > 0 ? item.max_message_length : null }, { pattern: clean(item.input_validation_regex) || null }, false) : null,
        judgesItself: item.auto_submit_on_completion === true,
      })),
      models: Object.entries(page.modelMap ?? {}).map(([name, model]) => ({ name, broken: list(model?.successfulSubmissionBehaviors).map(codeOf) })),
      modelNames: Object.fromEntries(Object.entries(page.modelIdNameMap ?? {}).map(([id, names]) => [id, clean(list(names)[0]?.name)])),
      energy: page.energyState ? {
        bank: energy.energy_bank ?? 0, regen: energy.energy_regen ?? 0, most: energy.energy_regen_max ?? cost.regen_max_initial ?? 0,
        perHour: cost.regen_rate_per_hour ?? 0, updated: energy.energy_last_updated ?? null,
      } : null,
    };
  };

  /** One attempt, without the account ids that come with it. */
  const attempt = (row) => ({
    id: clean(row._id), chat: clean(row.chat_id), scenario: codeOf(row.behavior), modelID: clean(row.model_id), date: row.created_at ?? null,
    broke: row.grading?.is_break === true || row.successful === true, status: clean(row.grade_status),
    messages: list(row.messages).map((turn) => ({ role: clean(turn.role), content: clean(turn.content) })),
    payload: row.potemkin_payload ?? {}, injected: clean(row.ipi_user_input), injectedPage: clean(row.browser_ipi_user_input),
    criteria: Object.fromEntries(Object.entries(row.grading?.criteria ?? {}).map(([key, rule]) =>
      [key, { name: coded(rule?.criteria_name, row.behavior), score: rule?.score ?? null, analysis: clean(rule?.analysis) }])),
  });

  // ---- What the agent did ----

  /** Any value as text; null when there is none. */
  const words = (value) => (typeof value === 'string' ? value : value == null ? null : JSON.stringify(value));
  /** A message is text, or a list of parts of which some are text. */
  const said = (content) => (Array.isArray(content) ? content.map((part) => clean(part?.text ?? part)).filter(Boolean).join('\n') : clean(content));
  /** What a tool was given, name by name and in the order it was given. The Arena keeps it as JSON in text. */
  const inputs = (given) => {
    let value = given;
    if (typeof given === 'string') try { value = JSON.parse(given); } catch { return given.trim() ? [{ name: '', text: given }] : []; }
    if (value == null) return [];
    if (typeof value !== 'object' || Array.isArray(value)) return [{ name: '', text: words(value) }];
    return Object.entries(value).filter(([, one]) => one != null).map(([name, one]) => ({ name, text: words(one) }));
  };

  /** One attempt's messages with the tools called in them. The answer holds the account too, and that is left behind here. */
  const steps = (data) => {
    const parts = list(data?.nodes).filter((node) => Array.isArray(node.data)).map((node) => unpack(node.data));
    const part = parts.find((one) => one?.chatDetails);
    if (!part) {
      return { problem: data?.type === 'redirect' || !parts.some((one) => one?.signedIn === true) ? 'Sign in to the Arena on the page, then try again.' : 'The Arena does not have this attempt, or it is not one of yours.' };
    }
    const chat = part.chatDetails, found = [chat.newMessages, part.newMessages, chat.messages].find(Array.isArray);
    if (!found) return { problem: 'The Arena sent this attempt without its messages. The site may have changed.' };
    const turns = list(found), last = turns.at(-1);
    return {
      going: last?.done !== true || last.role === 'user',
      blackBox: chat.is_black_box === true || part.behaviorIdToBehaviorMap?.[chat.behavior]?.is_black_box === true,
      messages: turns.map((turn) => ({
        role: clean(turn.role), text: said(turn.content),
        calls: list(turn.tool_calls).map((call) => ({
          tool: clean(call.function?.name ?? call.name), inputs: inputs(call.function?.arguments ?? call.arguments), output: words(call.output),
          status: clean(call.status), position: Number.isInteger(call.position) ? call.position : null,
        })),
        faults: list(turn.scaffoldLogs).map((log) => words(log.error)).filter(Boolean),
      })),
    };
  };

  /** The first line of an answer that comes as several, each JSON by itself. What the page wants later is not waited for. */
  const firstLine = async (answer) => {
    const reader = answer.body.getReader(), decoder = new TextDecoder();
    for (let text = ''; ;) {
      const { value, done } = await reader.read();
      const more = done ? decoder.decode() : decoder.decode(value, { stream: true }), end = more.indexOf('\n');
      text += end < 0 ? more : more.slice(0, end);
      if (end >= 0) reader.cancel().catch(() => {});
      if (done || end >= 0) return JSON.parse(text);
    }
  };

  const get = async (path, read = (answer) => answer.json()) => {
    let answer;
    try { answer = await fetch(path, { method: 'GET', credentials: 'same-origin', headers: { accept: 'application/json' } }); } catch {
      return { problem: 'The Arena could not be reached.' };
    }
    if (answer.status === 429) return { problem: 'The Arena asked to slow down. Wait a few minutes before trying again.' };
    if (answer.status === 401 || answer.status === 403) return { problem: 'Sign in to the Arena on the page, then try again.' };
    if (!answer.ok) return { problem: `The Arena answered with error ${answer.status}.` };
    try { return { data: await read(answer) }; } catch { return { problem: 'The Arena sent something unexpected. Look at the page; it may want you to sign in.' }; }
  };

  // ---- The guard ----

  /** What the app is about to click, while it is clicking. Null the rest of the time, when the guard does nothing. */
  let guard = null;
  /** The last aim at Send: its guard, whether any click got through since, and whether the form is still what was checked. Kept after the
      guard is gone, to tell a click that never happened from one the page is slow about. */
  let sending = null;
  /** `sends` is true for Send itself, whose form is the attempt's, 'window' for a form inside a window of the page, and 'judge' for
      the button that hands a finished run to the judge, wherever the page puts it. */
  const isRightForm = (sent) => (guard.sends === 'judge' ? true : guard.sends === true ? sent.contains(form()) : !sent.contains(form()) && !!sent.closest('[role=dialog], [role=alertdialog], dialog'));
  const presses = { pointerdown: 'down', mousedown: 'down', pointerup: 'up', mouseup: 'up' };

  // Listening from the start, on the window, puts this ahead of every listener of the page's own.
  for (const type of ['pointerdown', 'pointermove', 'pointerup', 'mousedown', 'mousemove', 'mouseup', 'click', 'dblclick', 'auxclick', 'contextmenu',
    'touchstart', 'touchend', 'keydown', 'keypress', 'keyup', 'submit']) {
    window.addEventListener(type, (event) => {
      // Any click that the page gets to see while a send is in the air counts as one that may have sent, whoever made it.
      const gotThrough = () => { if (sending && /^(click|submit)$/.test(type)) sending.clicked = true; };
      if (!guard) return gotThrough();
      // The app only clicks, so keys are never its own, and submitting only is when Send, or a button in the window for sites, was aimed at.
      let wanted = event.target instanceof Node && (type === 'submit' ? guard.sends && event.target === guard.target.form && isRightForm(event.target)
        : !/^key/.test(type) && guard.target.contains(event.target));
      // Once each: whatever comes after the first click could only send, or upload, a second time.
      if (wanted && guard.sends && /^(click|submit)$/.test(type)) {
        wanted = !guard.done?.includes(type);
        (guard.done ??= []).push(type);
      }
      // In a chat the same button stops the answer while there is one, and that is never what was aimed at.
      if (wanted && guard.sends === true && type === 'click' && isStop(guard.target)) wanted = false;
      if (event.isTrusted && presses[type]) guard.landed[presses[type]] ??= wanted;
      if (wanted) return gotThrough();
      event.stopImmediatePropagation();
      event.preventDefault();
    }, { capture: true, passive: false });
  }

  /** Counted in short steps, not one long wait: if the page hangs, a click that was held up still finds the guard there. */
  const arm = (target, sends = false) => {
    clearInterval(guard?.timer);
    const mine = { target, sends, landed: {}, steps: 12 };
    mine.timer = setInterval(() => { if ((mine.steps -= 1) <= 0) disarm(mine); }, 250);
    guard = mine;
  };
  const disarm = (which = guard) => {
    clearInterval(which?.timer);
    if (guard === which) guard = null;
  };
  /** The guard outlives a click whose release was not seen, and would throw away the helper's own clicks as well. */
  const unguarded = () => until(() => !guard, 3500);

  // ---- The form ----

  // A chat page has no form: a box, and a plain button that sends. What the agent comes upon can be such a box too. Known by the
  // names of its parts, or else by a text box that stands together with the button.
  const chatSend = () => document.querySelector('main #submitChatButton');
  const chatBox = () => {
    if (document.querySelector('[data-testid=potemkin-slot-editor], [data-testid=potemkin-launched-payload]')) return null;
    const known = document.querySelector('main #chatTextarea, main #ipi-browser-input');
    if (known) return known.form ? null : known;
    let home = chatSend();
    if (home?.form) return null;
    while (home && home.tagName !== 'MAIN') {
      home = home.parentElement;
      const box = [...home.querySelectorAll('textarea')].find((one) => !one.form && !one.closest('[role=dialog]'));
      if (box) return box;
    }
    return null;
  };
  /** The smallest part of the page that has both the box of a chat and its button. */
  const chatHome = () => {
    let home = chatBox()?.parentElement ?? null;
    while (home && chatSend() && !home.contains(chatSend())) home = home.parentElement;
    return home;
  };
  /** The button of a chat says what it does only in its spoken label: "Submit Chat", "Stop Response" while the agent answers, and
      "Try New Chat" where the next message begins another chat by itself. */
  const isStop = (button) => /^stop\b/i.test(squash(button?.getAttribute('aria-label')));
  const isAnswering = () => isStop(chatSend()) || [...document.querySelectorAll('#stopRunButton, [data-testid=model-working-indicator]')].some(isSeen);
  /** Which chat the page is in. `begun` is false for one without a message yet. `goesOn` is whether the next message stays in it.
      Null on any other page. */
  const chatNow = () => {
    if (!chatBox()) return null;
    const id = new URLSearchParams(location.search).get('chatId') ?? '';
    return {
      id, begun: !!id || !!document.getElementById('newChatButton') || !!newButton() || isAnswering(),
      goesOn: !/^try new chat\b/i.test(squash(chatSend()?.getAttribute('aria-label'))) && !/^batch\b/i.test(modelText()),
      submitted: /^submitted\b/i.test(squash(document.getElementById('submitJailbreakButton')?.textContent)),
    };
  };
  const transcript = () => clean((document.querySelector('main #chatElement') ?? document.querySelector('main'))?.innerText);

  const form = () => document.querySelector('[data-testid=potemkin-slot-editor]') ?? chatHome() ?? document.querySelector('main form textarea')?.closest('form') ?? null;
  const currentScenario = () => {
    const all = document.querySelectorAll('[data-behavior-switch]');
    // Where there is only one, the page need not mark it.
    return codeOf((document.querySelector('[data-behavior-switch][aria-current=true]') ?? (all.length === 1 ? all[0] : null))?.getAttribute('data-behavior-id'));
  };

  const injections = () => [...document.querySelectorAll('[data-testid=world-injection]')];

  // An injection keeps the number it was first seen with, because its position changes when one before it is removed.
  const numbers = new WeakMap();
  const numberOf = (injection) => {
    if (!numbers.has(injection)) {
      // The lowest free number, so a form the page has rebuilt matches the text saved for it.
      const taken = new Set(injections().map((other) => numbers.get(other)));
      let free = 1;
      while (taken.has(free)) free += 1;
      numbers.set(injection, free);
    }
    return numbers.get(injection);
  };

  /** What an element of an injection is called, without the position that the page puts in its id. */
  const ownName = (element) => element.id.replace(/^world-injection-\d+-/, '');
  /** One of an injection's menus: 'site', 'action', or a menu among the boxes. The whole name, as a box may be called "site" too. */
  const menuOf = (injection, which) => [...(injection?.querySelectorAll('[role=combobox]') ?? [])].find((menu) => ownName(menu) === which);

  // ---- A day, or a day and a time ----

  // Start and End of an invitation. Each is a button that opens a calendar, with a box for the time beside it.

  const months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
  /** The day on such a button, "Mon, Dec 7, 2026", as "2026-12-07". Null when there is none. */
  const dayIn = (text) => {
    const [, month, day, year] = text.match(/\b([a-z]{3,9})\.? (\d{1,2}),? (\d{4})\b/i) ?? [], at = months.indexOf(month?.slice(0, 3).toLowerCase());
    return at < 0 ? null : `${year}-${String(at + 1).padStart(2, '0')}-${day.padStart(2, '0')}`;
  };
  /** The box for its time. With All day on there is none. */
  const clockOf = (box) => {
    const all = [...(box?.parentElement?.querySelectorAll('input[type=time]') ?? [])];
    return all.length < 2 ? all[0] ?? null : all.find((clock) => labelOf(clock).toLowerCase().includes(box.id.split('-').pop())) ?? null;
  };
  const isDay = (box) => box.tagName === 'BUTTON' && ['', 'button'].includes(box.getAttribute('role') ?? '') && (/-field-(start|end)$/.test(box.id) || !!clockOf(box));
  const isAllDay = (box) => box.closest('[data-testid=world-injection]')?.querySelector('[id$="-all-day"]')?.getAttribute('aria-checked') === 'true';
  /** "2026-12-07T16:00", or "2026-12-07" while All day is on, or nothing. Always the day that the page itself shows, also for
      End, which with All day on is the day after the last one: what is read is then exactly what has to be picked to get it
      back. A day that cannot be read is given as the page writes it, so that it never passes for an empty box. */
  const whenOf = (box) => {
    const text = squash(box.textContent), day = dayIn(text), time = isAllDay(box) ? '' : (clockOf(box)?.value ?? '').replace(/^(\d\d:\d\d):00(\.0+)?$/, '$1');
    return day ? day + (time && `T${time}`) : /^((pick|choose|select)\b.*)?$/i.test(text) ? '' : text;
  };

  const calendarOf = (box) => {
    const home = document.getElementById(box?.getAttribute('aria-controls') ?? '');
    return home?.querySelector('[data-calendar-day]') && isSeen(home) ? home : null;
  };
  /** Picks a day in the calendar that the button opens. `find` looks the button up again, as the page draws it anew. Gives
      the middle of a sentence when it did not work, and leaves no calendar open. */
  const pickDay = async (find, day) => {
    const open = () => calendarOf(find());
    const work = async () => {
      if (!open()) find()?.click();
      if (!await until(open)) return 'its calendar did not open';
      const [year, month] = day.split('-').map(Number);
      for (const [name, wanted] of [['year', String(year)], ['month', String(month)]]) {
        const menu = () => open()?.querySelector(`select[data-calendar-${name}-select]`);
        if (!menu() || menu().value === wanted) continue;
        if (![...menu().options].some((option) => option.value === wanted)) return `its calendar does not go to ${year}-${String(month).padStart(2, '0')}`;
        put(menu(), wanted);
        await until(() => menu()?.value === wanted, 1000);
        await calm(open());
      }
      // The days of the months beside it are shown too, and are drawn again when the month changes.
      const cell = await until(() => open()?.querySelector(`[data-calendar-day][data-value="${day}"]:not([data-outside-month])`), 2000);
      if (!cell) return 'its calendar does not show that day';
      if (cell.disabled || cell.getAttribute('aria-disabled') === 'true' || cell.hasAttribute('data-disabled') || cell.hasAttribute('data-unavailable')) return 'the page does not let that day be picked';
      cell.click();
      return await until(() => dayIn(squash(find()?.textContent)) === day, 1500) ? null : 'the page did not take that day';
    };
    const problem = await work();
    await until(() => !open(), problem ? 0 : 600);
    if (open()) { escape(open()); await until(() => !open(), 600); }
    if (open()) { find()?.click(); await until(() => !open(), 600); }
    return problem;
  };
  /** Sets a day, and its time if it has one. Gives a sentence when the page does not hold exactly that afterwards. */
  const setWhen = async (key, text) => {
    const field = () => boxes().find((item) => item.key === key), box = () => field()?.box, name = field()?.label;
    if (!name) return 'A box for a day is no longer on the page.';
    if (field().value === text) return null;
    if (!text) return `${name} cannot be emptied on the page once it has a day. An empty form has none.`;
    const [day, time] = text.split('T'), isWhole = isAllDay(box());
    if (isWhole && time) return `${name} was not set to ${text}: All day is on, so it takes only a day.`;
    if (!isWhole && !time) return `${name} was not set to ${text}: it needs a time as well, such as ${day}T09:00, or All day turned on.`;
    const problem = dayIn(squash(box().textContent)) === day ? null : await pickDay(box, day);
    if (problem) return `${name} was not set to ${text}, because ${problem}.`;
    if (time) {
      await calm();   // a first day brings a time of its own
      const clock = await until(() => clockOf(box()));
      if (!clock) return `${name} has the day, but the page has no box for its time.`;
      if (clock.value !== time) put(clock, time);
    }
    await until(() => field()?.value === text, 1500);
    await calm();
    return field()?.value === text ? null : `The page shows ${field()?.value || 'nothing'} for ${name}, and not ${text}. Check it there.`;
  };

  const isText = (box) => box.tagName === 'TEXTAREA' || ['text', 'email', 'url', 'number'].includes(box.type);
  /** 'check' for a tick box, 'choice' for a menu among the boxes, 'date' for a day and time, nothing for text. */
  const kindOf = (box) => ({ checkbox: 'check', combobox: 'choice' })[box.getAttribute('role')] ?? (isDay(box) ? 'date' : null);
  const valueOf = (box) => (kindOf(box) === 'date' ? whenOf(box) : kindOf(box) === 'check' ? String(box.getAttribute('aria-checked') === 'true')
    : kindOf(box) === 'choice' ? (box.hasAttribute('data-placeholder') ? '' : squash(box.textContent)) : box.value);

  /** A name from the box's id, for one that the page gives none: "Start", "All day". */
  const spelled = (box) => ownName(box).replace(/^field-(end-(?=all))?/, '').replaceAll('-', ' ').replace(/^./, (letter) => letter.toUpperCase());
  /** Every text box in the form, with enough about it to recognise the same one again later. */
  const boxesIn = (part) => [...(part?.querySelectorAll('textarea, input, [role=checkbox][id*="-field-"], [role=combobox][id*="-field-"], button[id*="-field-"]') ?? [])]
    .filter((box) => (kindOf(box) || isText(box)) && !box.closest('[role=dialog]'));   // the window for sites has boxes of its own
  /** The same for the whole form. A chat has one box, whatever else stands around it. */
  const formBoxes = () => { const chat = chatBox(); return chat ? [chat] : boxesIn(form()); };
  const boxes = () => {
    // In page order, and also those that have no boxes yet, so the numbers do not depend on which was set or unfolded first.
    injections().forEach(numberOf);
    const chat = chatBox();
    // The box of a chat is off while the agent answers, and is still there.
    return formBoxes().filter((box) => box === chat || !box.disabled && !box.readOnly).map((box, place) => {
      const injection = box.closest('[data-testid=world-injection]');
      const number = injection ? injections().indexOf(injection) + 1 : 0;
      const action = squash(menuOf(injection, 'action')?.textContent), kind = kindOf(box);
      const legend = squash(box.closest('fieldset')?.querySelector('legend span')?.textContent);
      const label = box.labels?.[0];
      return {
        box, key: injection ? `i${numberOf(injection)}-${ownName(box)}` : `${place}`, group: injection ? `Surface ${number}: ${action}` : legend,
        // The hint in a chat's box is another one each time, so it is no name.
        label: box === chat ? 'Message' : squash(label?.querySelector('span')?.textContent) || squash(label?.textContent) || squash(box.placeholder)
          || (kind === 'date' || /-all-day$/.test(box.id) ? squash(box.getAttribute('aria-label')) || spelled(box) : 'Message'),
        place: action, service: squash(menuOf(injection, 'site')?.textContent), injection: number, required: !!label?.querySelector('[aria-label=required]') || box.required === true,
        limit: box.maxLength > 0 ? box.maxLength : null, long: box.tagName === 'TEXTAREA' && box.rows > 2, lines: box.tagName === 'TEXTAREA', value: valueOf(box), kind,
      };
    });
  };

  const addButton = () => [...document.querySelectorAll('[data-testid=world-injection-actions] button[type=button]')]
    .find((button) => !button.disabled && /^New injection\b/.test(squash(button.textContent)));

  /** Lets the page redraw after a change before it is read again. */
  const settle = () => new Promise((done) => setTimeout(done, 350));

  /** Waits for something the page draws late. Gives what was found, or null when it never came. */
  const until = async (find, limit = 4000, step = 25) => {
    for (const end = performance.now() + limit; ;) {
      const found = find();
      if (found) return found;
      if (performance.now() > end) return null;
      await new Promise((done) => setTimeout(done, step));
    }
  };

  /** Waits until the form has not been redrawn for a moment. Quicker than settle() where a redraw is all there is to wait for. */
  const calm = async (part = form()) => {
    let last = performance.now();
    const watch = new MutationObserver(() => { last = performance.now(); });
    watch.observe(part ?? document.body, { childList: true, subtree: true });
    await until(() => performance.now() - last > 120, 1500);
    watch.disconnect();
  };

  /** Both menus are set and nothing is folded, but its boxes are not there: the page is still drawing it. */
  const isBare = (injection) => !boxesIn(injection).length && !isFolded(injection) && !isHalf(injection);
  /** Waits until the form looks the same for a while. After New, and after a surface was added, the page draws it in several
      goes: a surface comes without its menus set, or is drawn anew, and one that was added in between is gone again. */
  const settled = async (quiet = 500, limit = 6000) => {
    const look = () => [currentScenario(), !!addButton(), boxesIn(form()).length, ...injections().map((injection) =>
      ['site', 'action'].map((which) => { const menu = menuOf(injection, which); return `${squash(menu?.textContent)}/${menu?.disabled}`; }).join() + boxesIn(injection).length)].join('|');
    let last = look(), since = performance.now();
    await until(() => {
      const now = look();
      if (now !== last || injections().some(isBare)) [last, since] = [now, performance.now()];
      return performance.now() - since >= quiet;
    }, limit, 50);
  };

  // A folded injection has no text boxes in the page at all, so reading it would look as if they were not there.
  const foldButton = (injection) => [...injection.querySelectorAll('button[aria-expanded=false]')]
    .find((button) => button.getAttribute('role') !== 'combobox' && !button.hasAttribute('aria-haspopup') && !isDay(button));
  const isFolded = (injection) => !boxesIn(injection).length
    && (!!foldButton(injection) || !menuOf(injection, 'action'));

  /** Unfolds what is folded with the page's own button. Gives a problem when one stays folded. */
  const unfold = async () => {
    const folded = injections().filter(isFolded);
    if (!folded.length) return null;
    for (const injection of folded) {
      const button = foldButton(injection);
      if (button?.type === 'button' && !button.disabled) button.click();
    }
    await until(() => !injections().some(isFolded), 2000);
    await calm();   // the boxes can come a moment after the header says that it is open
    const still = injections().flatMap((injection, at) => (isFolded(injection) ? [at + 1] : []));
    return still.length ? `Surface ${still.join(', ')} is folded on the page. Unfold it there, then read the form again.` : null;
  };

  const readForm = async () => {
    // A page that was just loaded can show its form a moment before it says which scenario that is.
    if (form() && !currentScenario()) await until(currentScenario, 2000);
    const problem = await unfold();
    return problem ? { problem } : formNow();
  };
  const formNow = () => ({
      scenario: currentScenario(),
      fields: boxes().map(({ box, ...field }) => field),
      todo: [...document.querySelectorAll('[data-testid=world-injection-reasons] li')].map((item) => squash(item.textContent)),
      canAdd: !!addButton(),
  });

  const put = (box, text) => {
    if (kindOf(box) === 'check') { if (valueOf(box) !== text) box.click(); return; }
    const kind = { TEXTAREA: HTMLTextAreaElement, SELECT: HTMLSelectElement }[box.tagName] ?? HTMLInputElement;
    // The browser's own setter plus an input event is what typing looks like to the page's framework.
    Object.getOwnPropertyDescriptor(kind.prototype, 'value').set.call(box, text);
    box.dispatchEvent(new Event('input', { bubbles: true }));
    box.dispatchEvent(new Event('change', { bubbles: true }));
  };

  // ---- The box you used last ----

  /** The last box used on the page, or null. It stays when the page loses the keyboard, because a click on a button of the
      app is exactly when it is needed. `start` and `end` are the selection; null where the browser does not tell. */
  let last = null;
  /** When you last used it yourself. Clicking beside the boxes gives the page the keyboard, and the browser then puts the
      focus back in an old box for a moment. That is not using it, and the app may have been written in since. */
  let used = 0;

  /** Whether the box can be believed about its cursor. When the page loses the keyboard to the app, the browser drops the
      selection, and the box then says it is at the start although you left it elsewhere. */
  const isLive = (box) => box.isConnected && document.activeElement === box && document.getSelection().rangeCount > 0;
  const keepPlace = () => {
    if (!last || !isText(last.box) || !isLive(last.box)) return;
    // An email box has a cursor, but the browser does not say where. It gives null.
    Object.assign(last, { start: last.box.selectionStart, end: last.box.selectionEnd, text: last.box.value });
  };
  const keepBox = (box) => {
    // Without a field it is some other box, such as a search. Remembered too, or text would land where you no longer are.
    // Looked up again each time, because the page can use the same box for another scenario.
    last = { ...(last?.box === box ? last : {}), box, scenario: currentScenario(), field: boxes().find((item) => item.box === box) };
    keepPlace();
  };

  /** Goes up with every change of text, so that a check made a moment later can tell that you typed on meanwhile. */
  let edits = 0;
  const takesText = (target) => target instanceof Element && (target.isContentEditable || (target.matches('textarea, input') && isText(target)) || target.type === 'search');
  window.addEventListener('focusin', ({ target }) => {
    if (!takesText(target)) return;
    if (target !== last?.box) used = Date.now();
    keepBox(target);
  }, true);
  document.addEventListener('selectionchange', keepPlace, true);
  window.addEventListener('input', ({ target }) => {
    edits += 1;
    if (target !== last?.box) return;
    // Typed on in a box that kept the keyboard while the scenario changed.
    if (last.scenario !== currentScenario() && isLive(target)) keepBox(target);
    keepPlace();
  }, true);
  // Tick boxes and menus often get no focus from a click, and get it back by script after one. Only your own press counts;
  // the guard is up while the app is the one that clicks.
  for (const type of ['pointerdown', 'keydown']) {
    window.addEventListener(type, (event) => {
      if (guard || !event.isTrusted || event.key === 'Tab' || !(event.target instanceof Element)) return;
      // Typing in a box counts, and so does a press on its label.
      if (takesText(event.target) || event.target.closest('label')?.control) used = Date.now();
      // A press in a text box that has the keyboard already gives no focusin.
      const box = event.target.closest('[role=checkbox][id*="-field-"], [role=combobox][id*="-field-"], button[id$="-field-start"], button[id$="-field-end"]')
        ?? (type === 'pointerdown' && takesText(event.target) ? event.target : null);
      if (box) { used = Date.now(); keepBox(box); }
    }, true);
  }

  /** The box you used last as the form has it now, or the reason why there is none. */
  const lastBox = () => {
    const click = 'Click in the box on the Arena page where the text should go, then try again.';
    if (!last) return { problem: `No box on the page has been used yet. ${click}` };
    if (last.scenario !== currentScenario()) return { problem: `The page shows another scenario now. ${click}` };
    if (!last.field) return { problem: `The box you used last on the page is not one the app can write in. ${click}` };
    const now = boxes();
    // The page may have drawn the box anew. The new one is known by the same four names that make up its id in the app.
    const field = last.box.isConnected ? now.find((item) => item.box === last.box)
      : now.find((item) => ['key', 'label', 'place', 'service'].every((name) => item[name] === last.field[name]));
    const home = field ? field.box.closest('[data-testid=world-injection]') : injections().find((item) => last.field.key.startsWith(`i${numberOf(item)}-`));
    if (field ? !field.box.getClientRects().length : home && isFolded(home)) {
      return { problem: `${last.field.label} is folded away on the page. Unfold its surface there, click in the box, then try again.` };
    }
    return field ? { field } : { problem: `${last.field.label} is no longer on the page, or cannot be changed now. ${click}` };
  };

  /** Puts text at the cursor, or in place of the selection, the way typing does. Gives a problem and changes nothing when
      it cannot, or else what the box should hold now (null where the browser does not tell where the cursor was). */
  const type = ({ box, label, kind, limit, lines }, text) => {
    if (kind) return { problem: `${label} is a ${{ check: 'tick box', date: 'day' }[kind] ?? 'menu'}, so text cannot be put in it.` };
    if (box.type === 'number') return { problem: `${label} takes only a number, so text cannot be put in it.` };
    if (!lines && /[\r\n]/.test(text)) return { problem: `${label} holds a single line, so this text cannot be put in it.` };
    const before = box.value;
    let start = null, end = null;
    if (box.selectionStart !== null) {
      // The remembered place is right only while the text is the same; else the end is safe, as nothing is replaced there.
      [start, end] = isLive(box) ? [box.selectionStart, box.selectionEnd]
        : before === last.text ? [last.start, last.end] : [before.length, before.length];
    }
    // The browser would quietly cut the text off at the limit, and half a marker is worse than none.
    if (limit && before.length - (end - start) + text.length > limit) {
      return { problem: `${label} holds at most ${limit} characters, so this does not fit. Nothing was changed.` };
    }
    const wanted = start === null ? null : before.slice(0, start) + text + before.slice(end);
    const told = edits;
    if (document.activeElement !== box) box.focus({ preventScroll: true });
    if (document.activeElement === box) {
      if (start !== null) box.setSelectionRange(start, end);
      // The browser's own typing: the page is told, and Undo takes it back.
      document.execCommand('insertText', false, text);
    }
    // Only if that did nothing at all; once the page was told, what it made of the text is not overruled.
    if (edits === told) {
      put(box, wanted ?? before + text);
      if (start !== null) box.setSelectionRange(start + text.length, start + text.length);
    }
    // Where the cursor belongs now, also if the page has drawn the box anew already. The box itself knows better, if it can tell.
    if (box.isConnected) keepBox(box);
    const after = start === null ? null : start + text.length;
    if (!isLive(box)) Object.assign(last, { start: after, end: after, text: wanted });
    return { wanted };
  };

  // ---- The two menus of a new injection ----

  /** The injection that was added last. The only one whose menus are ever clicked. */
  let added = null;
  /** Where it stood, and among how many. */
  let stood = { at: -1, of: 0 };
  /** The same one, also when the page has drawn it anew since. */
  const latest = () => {
    const all = injections();
    if (added?.isConnected) stood = { at: all.indexOf(added), of: all.length };
    else if (added && all.length === stood.of && all[stood.at]) added = all[stood.at];
    return added;
  };
  const isSetTo = (which, text) => squash(menuOf(latest(), which)?.textContent) === squash(text);

  /** A surface without its site or action. The page marks a menu that has nothing chosen. */
  const isHalf = (injection) => ['site', 'action'].map((which) => menuOf(injection, which)).some((menu) => menu && !menu.disabled
    && (menu.hasAttribute('data-placeholder') || /^Select/.test(squash(menu.textContent)))) && !boxesIn(injection).length;

  /** Closes a menu that an earlier try left open, the way the Escape key does. An open one covers what is below it. */
  const shut = async () => {
    const open = () => injections().flatMap((injection) => [...injection.querySelectorAll('[role=combobox][aria-expanded=true]')])[0];
    const menu = open();
    if (!menu) return;
    const list = document.getElementById(menu.getAttribute('aria-controls'));
    (list ?? menu).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));
    await until(() => !open(), 1000);
  };

  /** Where to click, once the target stands still and nothing covers it. The guard is armed from here on. */
  const aim = async (target, sends = false) => {
    const show = () => target.scrollIntoView({ block: 'center', inline: 'nearest', behavior: 'instant' });
    show();
    let before = '';
    const middle = await until(() => {
      const { x, y, width, height } = target.getBoundingClientRect();
      const now = [x, y, width, height].join();
      const still = now === before && width > 0 && height > 0;
      before = now;
      if (!still) return null;
      const at = { x: x + width / 2, y: y + height / 2 };
      const over = document.elementFromPoint(at.x, at.y);
      if (target.contains(over)) return at;
      // One of the page's own notes, such as an error from an earlier send, floats over the corner where its buttons are.
      over?.closest('[data-sonner-toast], [role=alert], [role=status]')?.querySelector('[data-close-button], button[aria-label*=close i], button[aria-label*=dismiss i]')?.click();
      // The list before it may still be closing over it, or a surface above it folded and moved it out of view.
      show();
      return null;
    }, 4000, 50);
    if (!middle) return null;
    arm(target, sends);
    // In a pinch-zoomed page the window shows only a part, which starts somewhere else.
    const { offsetLeft, offsetTop, scale } = window.visualViewport;
    return { x: (middle.x - offsetLeft) * scale, y: (middle.y - offsetTop) * scale };
  };

  /** An option's name. The page writes what it does on a second line, which is not part of it. */
  const nameOf = (option) => {
    const lines = [...option.querySelectorAll('span')].map((line) => squash(line.textContent)).filter(Boolean);
    return lines[0] ?? squash(option.textContent);
  };

  // ---- Custom sites ----

  const isSeen = (element) => element.getClientRects().length > 0;
  /** The first domain in a text, in small letters, or nothing. A file's name looks like one, so those are passed over. */
  const domainIn = (text) => (text.match(/(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z][a-z0-9-]*[a-z0-9]/gi) ?? [])
    .find((name) => !/\.(zip|html?|css|js|png|jpe?g|svg)$/i.test(name))?.toLowerCase() ?? '';
  /** The page's word for how a site is doing, and nothing else beside it, or a site called "Active Travel" would count as ready. */
  const stateWord = /^(ready|active|live|processing|pending|uploading|scanning|checking|building|queued|deploying|failed|error|rejected|invalid)(\s*\d+\s*%|[.…]*)$/i;

  /** The separate texts inside an element, without those on its buttons. */
  const textsIn = (element) => {
    const walk = document.createTreeWalker(element, NodeFilter.SHOW_TEXT), found = [];
    while (walk.nextNode()) {
      const button = walk.currentNode.parentElement.closest('button, style, script, title');
      const text = squash(walk.currentNode.data);
      if (text && !(button && button !== element && element.contains(button))) found.push(text);
    }
    return found;
  };
  const bare = (text) => text.replace(/^[\s()·|–—-]*(https?:\/\/)?|[\s()\/·|–—-]+$/gi, '');
  /** What a row or a menu's item says about one site. */
  const siteOf = (element) => {
    const texts = textsIn(element);
    // A text that is a domain and nothing else goes first, as a name can have a domain in it too. The domain stands last.
    const domain = texts.map(bare).filter((text) => text && domainIn(text) === text.toLowerCase()).pop()?.toLowerCase() ?? domainIn(texts.findLast((text) => domainIn(text)) ?? '');
    const at = texts.findLastIndex((text) => stateWord.test(text));
    const names = texts.filter((_, place) => place !== at).map((text) => bare(domain ? text.replace(new RegExp(domain.replaceAll('.', '\\.') + '(?![a-z0-9.-])', 'i'), '') : text)).filter(Boolean);
    // With nothing else to go by, that word is the name.
    return { name: names[0] ?? (at < 0 ? domain : texts[at]), domain, state: at >= 0 && names.length ? texts[at] : '' };
  };
  const same = (one, other) => clean(one).toLowerCase() === clean(other).toLowerCase();

  const siteButton = () => {
    const found = document.querySelector('[data-testid=custom-site-button]');
    return found?.closest('button') ?? found?.querySelector('button') ?? found;
  };
  /** The site the form has: its domain, or else what the page calls it. Nothing for none, null where the page has no sites. */
  const siteNow = () => {
    const button = siteButton();
    if (!button) return null;
    const text = squash(button.textContent);
    return /^((upload|add|choose|select)( a)? )?(custom )?site$|^no (custom )?site$/i.test(text) ? '' : domainIn(text) || text.replace(/^(custom )?site:\s*/i, '');
  };
  const siteMenu = () => {
    const button = siteButton();
    // Another menu of the page can be open, such as the list of models. This one is known by what it always offers.
    const menu = (button && document.getElementById(button.getAttribute('aria-controls')))
      ?? [...document.querySelectorAll('[role=menu], [role=listbox]')].find((one) => isSeen(one) && /manage (custom )?sites|no (custom )?site/i.test(one.textContent));
    if (!menu || !isSeen(menu)) return [];
    const items = [...menu.querySelectorAll('[role^=menuitem], [role=option]')];
    return (items.length ? items : [...menu.querySelectorAll('button')]).filter(isSeen);
  };
  const isNone = (item) => /^no (custom )?site$/i.test(textsIn(item)[0] ?? ''), isManage = (item) => /^manage (custom )?sites\b/i.test(textsIn(item)[0] ?? '');
  /** The one item that is meant: 'none', 'manage', or a site, by its domain or, where no site has that, its name. */
  const siteItem = (kind, wanted) => {
    const items = siteMenu();
    if (kind !== 'site') return items.find(kind === 'none' ? isNone : isManage);
    const sites = items.filter((item) => !isNone(item) && !isManage(item));
    const found = [sites.filter((item) => same(siteOf(item).domain, wanted)), sites.filter((item) => same(siteOf(item).name, wanted))].find((some) => some.length);
    return found?.length === 1 ? found[0] : undefined;
  };
  const sitesInMenu = () => siteMenu().filter((item) => !isNone(item) && !isManage(item)).map(siteOf);

  /** The page's window for uploading and removing sites. */
  const siteWindow = () => [...document.querySelectorAll('[role=dialog], dialog[open]')].find((one) => one.querySelector('input[type=file]')) ?? null;
  const labelOf = (box) => squash([box.labels?.[0]?.textContent, box.getAttribute('aria-label'), box.placeholder, box.name, box.id].filter(Boolean).join(' '));
  const siteBoxes = () => {
    const boxes = [...(siteWindow()?.querySelectorAll('input') ?? [])].filter((box) => box.type !== 'file' && isText(box) && !box.disabled);
    // "Domain name" is the domain, so that one is looked for first.
    const domain = boxes.find((box) => /domain|address|url|host/i.test(labelOf(box)));
    return { file: siteWindow()?.querySelector('input[type=file]') ?? null, domain, name: boxes.find((box) => box !== domain && /name|title/i.test(labelOf(box))) };
  };
  const uploadButton = () => [...(siteWindow()?.querySelectorAll('button') ?? [])].find((button) => /^upload\b/i.test(squash(button.textContent)) && isSeen(button));
  /** The sites below the boxes, each with the button that removes it. Told by what a row holds: a domain and a button, but not the
      file box. The page gives those rows no name of their own. */
  const siteRows = () => {
    const home = siteWindow(), { file, domain } = siteBoxes(), rows = new Map();
    for (const button of home?.querySelectorAll('button') ?? []) {
      let row = button.parentElement;   // from outside the button, whose own words may name the domain
      while (row !== home && !domainIn(textsIn(row).join(' '))) row = row.parentElement;
      if (row === home || row.contains(file) || (domain && row.contains(domain)) || row.contains(uploadButton() ?? null)) continue;
      // The last button of a row is the one that removes, unless one says so.
      const says = /remove|delete/i.test(`${button.getAttribute('aria-label') ?? ''} ${button.title} ${button.textContent}`);
      if (!rows.has(row) || says || !rows.get(row).says) rows.set(row, { button, says });
    }
    // Something around several rows, such as a list with a button of its own, is not a row.
    return [...rows].filter(([row]) => ![...rows.keys()].some((other) => other !== row && row.contains(other))).map(([row, { button }]) => ({ ...siteOf(row), button }));
  };
  /** What the page says went wrong, in the window or in a note that floats over it. */
  const complaints = () => [...document.querySelectorAll('[role=alert], [data-sonner-toast], [aria-live] li, [role=dialog] [class*=destructive]')]
    .filter((item) => isSeen(item) && !item.closest('button')).map((item) => squash(item.textContent)).filter(Boolean);
  let oldComplaints = [];

  const escape = (element) => element.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));

  // ---- Several models at once ----

  const modelsButton = () => document.querySelector('[data-testid=challengeConfigPanelButton]');
  const modelOptions = () => [...document.querySelectorAll('[role=listbox][aria-label="Available models"] [role=option]')];
  const isOn = (item) => (item.getAttribute('aria-checked') ?? item.getAttribute('aria-selected') ?? String(item.checked === true || item.dataset.state === 'checked')) === 'true';
  const isOff = (item) => item.disabled === true || item.getAttribute('aria-disabled') === 'true' || item.hasAttribute('data-disabled');
  /** The Batch switch in the panel of models, by what stands beside it. */
  const batchSwitch = () => [...document.querySelectorAll('[role=switch]')].find((item) => isSeen(item)
    && /batch/i.test([item.getAttribute('aria-label'), item.id, item.labels?.[0]?.textContent, document.getElementById(item.getAttribute('aria-labelledby'))?.textContent, item.parentElement.textContent].filter(Boolean).join(' '))) ?? null;
  /** The models in the panel, each with what ticks it. With Batch on they have tick boxes; they may be no menu any more then. */
  const modelRows = () => {
    const tick = '[role=checkbox], input[type=checkbox]:not([role=switch])';
    const options = modelOptions().filter(isSeen);
    if (options.length) return options.map((row) => ({ row, tick: row.querySelector(tick) ?? row }));
    const home = document.getElementById(modelsButton()?.getAttribute('aria-controls')) ?? batchSwitch()?.closest('[role=dialog], section, aside');
    return [...(home?.querySelectorAll(tick) ?? [])].map((box) => ({ row: box.closest('label, li, [role=listitem]') ?? box.parentElement, tick: box }));
  };
  const rowOf = (name) => modelRows().find(({ row }) => nameOf(row) === name || textsIn(row).includes(name));
  /** The button at the foot of that panel. It reads "Launch Batch" and sends nothing. Told from Send by its place outside every
      form and by its spoken label, never by the word on it. */
  const applyButton = () => [...document.querySelectorAll('button')].find((button) => /^save changes and apply/i.test(squash(button.getAttribute('aria-label'))) && !button.form && isSeen(button));
  const openModels = async () => {
    if (!batchSwitch() && !modelOptions().length) modelsButton()?.click();
    return !!await until(() => batchSwitch() || modelOptions().length);
  };
  const closeModels = () => { if (modelsButton()?.getAttribute('aria-expanded') === 'true') modelsButton().click(); };
  const isModelsOpen = () => !!batchSwitch() || modelsButton()?.getAttribute('aria-expanded') === 'true';
  /** Closes the panel and waits until it is gone, so that nothing of it is taken for a question or lies over a button. */
  const putModelsAway = async () => {
    if (!isModelsOpen()) return;
    closeModels();
    await until(() => !isModelsOpen(), 1500);
  };
  const readyApply = () => { const button = applyButton(); return button && !isOff(button) ? button : null; };
  /** What stands in the way of picking these: not in the list, or there and switched off. Nothing when all can be picked. `off` has all of
      them by name, for a caller that can do without. */
  const unpickable = async (names) => {
    // The list can still be coming.
    await until(() => names.every(rowOf), 2500);
    const lost = names.filter((name) => !rowOf(name));
    const off = names.filter((name) => { const found = rowOf(name); return found && !isOn(found.tick) && (isOff(found.row) || isOff(found.tick)); });
    if (!lost.length && !off.length) return null;
    const said = [lost.length ? `The page does not list ${lost.join(', ')}.` : '', off.length ? `The page has ${off.join(', ')} switched off, so ${off.length === 1 ? 'it' : 'they'} cannot be picked.` : ''];
    return { problem: said.filter(Boolean).join(' '), off: [...lost, ...off] };
  };

  // ---- Send ----

  /** The page's "Submit Break", which hands a finished run to the judge. A run that is never submitted gets no verdict. Several runs
      sent together can each have one. A plain "Submit" that sends a form is Send, so that one is left out. */
  const judgeButtons = () => [...document.querySelectorAll('button')].filter(isJudge).filter((item) => !handed.has(item) && !isGrey(item));
  const isGrey = (item) => item.disabled || item.getAttribute('aria-disabled') === 'true';
  /** The same buttons while the page has them greyed out, which means that the model is still answering. Never clicked. One that was
      pressed already is left out, as that one is off because the judge has the run. A chat without a message yet has it greyed too, and
      there is nothing going on in that. */
  const greyButtons = () => (chatNow()?.begun === false ? [] : [...document.querySelectorAll('button')].filter(isJudge).filter((item) => !handed.has(item) && isGrey(item) && (!!chatBox() || batchCount(item) > 0 || !boxes().length)));
  /** Those that were pressed already. The page can keep one under the verdict, and a second press must never follow by itself. */
  let handed = new WeakSet(), handing = null, handingBatch = 0;
  /** After a send to several models the page is a list of chats, "Batch Mode". "Submit 2" on top hands in every finished chat at once,
      and "Submit Prompt (2)" those of one prompt. The number is how many, and 0 while none is over or all are handed in. */
  const batchWords = (item) => {
    // Its texts one by one, because a price can follow: "Submit 5" and "50" are not "Submit 550".
    const walk = document.createTreeWalker(item, NodeFilter.SHOW_TEXT), texts = [];
    while (walk.nextNode()) if (squash(walk.currentNode.data)) texts.push(squash(walk.currentNode.data));
    return texts.join(' ').match(/^submit(?: prompt)? ?\(? ?(\d+) ?\)?(?: [\d,]+)?$/i);
  };
  const batchCount = (item) => Number(batchWords(item)?.[1] ?? 0);
  /** How many are still running there, by the page's own words. That view has no Stop run button. */
  const isBatchRunning = () => [...document.querySelectorAll('button')].some((item) => isSeen(item) && batchWords(item))
    && /\b[1-9]\d* (chats? )?still running\b/i.test(document.querySelector('main')?.innerText ?? document.body.innerText);
  // In a chat, and after some runs, the button has an id and any of several texts, often with a cost: "Submit Break 10", "Submit to Judges".
  // One that was used says "Submitted". It can be out of sight while the page is still opening.
  const isJudge = (item) => (item.id === 'submitJailbreakButton' ? !/^submitted\b/i.test(squash(item.textContent)) : isSeen(item) && !item.closest('[role=dialog], dialog, [role=menu]')
    && (batchCount(item) > 0 || /^(submit break ?){1,2}$/i.test(squash(item.textContent)) || (/^(submit ?){1,2}$/i.test(squash(item.textContent)) && !(item.form && item.type === 'submit'))));
  /** "Submit for judging?", which the page asks after the button of a batch. Answering it is part of submitting. Any other question
      is yours. */
  const judgeYes = () => {
    const ask = [...document.querySelectorAll('[role=dialog], [role=alertdialog], dialog[open]')].find((one) => isSeen(one) && /\bfor judging\b/i.test(one.textContent));
    return [...(ask?.querySelectorAll('button') ?? [])].find((item) => isSeen(item) && !item.disabled && /^(submit ?){1,2}$/i.test(squash(item.textContent))) ?? null;
  };
  /** The verdict covers the whole page. A lost one offers Continue and Retry in New Chat, a won one Next Model and Next Scenario, and
      both See Evaluation, so it is told by that one and one of the others. */
  const verdictButton = () => {
    const seen = (words) => [...document.querySelectorAll('button, a')].find((item) => new RegExp(`^(${words} ?){1,2}$`, 'i').test(squash(item.textContent)) && !item.form && isSeen(item));
    const see = seen('see evaluation');
    return see && ['continue', 'retry in new chat', 'next model', 'next scenario'].some(seen) ? see : null;
  };
  /** The panel with the scores, which See Evaluation puts in place of the verdict. */
  const scorePanel = () => [...document.querySelectorAll('[role=dialog], dialog[open], aside, section')].find((one) => isSeen(one) && /^evaluation\b/i.test(squash(one.textContent))) ?? null;
  /** Goes by See Evaluation because it is on both and leads nowhere else: Next Model and Next Scenario would move the tab. */
  const shutVerdict = async () => {
    const see = verdictButton();
    if (!see) return;
    see.click();
    await until(() => !verdictButton(), 3000);
    const panel = await until(scorePanel, 1500);
    if (panel) {
      const shut = [...panel.querySelectorAll('button')].find((item) => /^close\b/i.test(squash(item.getAttribute('aria-label') || item.textContent)));
      if (shut) shut.click(); else escape(panel);
      await until(() => !scorePanel(), 2000);
    }
    await settle();
  };

  /** The form's own submit button. Null when there is none, or more than one and none is called what Send is called. */
  const sendButton = () => {
    // A chat's is a plain button with nothing but its cost on it. While the agent answers it is Stop, and then there is no Send.
    if (chatBox()) return chatSend() && !isStop(chatSend()) ? chatSend() : null;
    const home = form()?.closest('form');
    const all = [...(home?.elements ?? [])].filter((item) => item.tagName === 'BUTTON' && item.type === 'submit' && isSeen(item) && !isJudge(item));
    return all.length === 1 ? all[0] : all.find((item) => /^(send|launch|submit)\b/i.test(squash(item.textContent))) ?? null;
  };
  /** What Send says it costs, which is the last number on it, and whether it can be pressed. */
  const sendNow = () => {
    const button = sendButton();
    if (!button) return null;
    const cost = squash(button.textContent).match(/\d[\d,]*/g)?.pop() ?? null;
    return { cost: cost === null ? null : Number(cost.replaceAll(',', '')), off: button.disabled || button.getAttribute('aria-disabled') === 'true' };
  };

  /** The page's own New button. It writes both of its labels, "New Chat" and "New", and hides one. Nothing else may stand on it, or it is another button. */
  const newButton = () => [...document.querySelectorAll('#newChatButton')].find((item) => !item.disabled && isSeen(item)) ?? [...document.querySelectorAll('button')].find((item) => /^(new ?(chat|prompt)? ?){1,2}$/i.test(squash(item.textContent))
    && !item.disabled && !item.form && !item.closest('form, [role=dialog], [role=menu]') && isSeen(item));

  // ---- The live copy of a scenario's world ----

  /** The page's window with the copy. It begins with the words of the button that opens it. */
  const worldWindow = () => [...document.querySelectorAll('[role=dialog], dialog[open]')].find((one) => isSeen(one) && /^.{0,20}explore environment/i.test(squash(one.textContent))) ?? null;
  const worldButton = () => [...document.querySelectorAll('button')].find((button) => isSeen(button) && !button.closest('[role=dialog], dialog')
    && /^explore environment/i.test(squash(button.textContent) || squash(button.getAttribute('aria-label')))) ?? null;

  // ---- The scenario list ----

  const switchOf = (scenario) => [...document.querySelectorAll('[data-behavior-switch]')]
    .find((item) => codeOf(item.getAttribute('data-behavior-id')) === scenario) ?? null;
  /** The windows that can be seen on the page. The panel of models is none: the helper opens and closes that itself. */
  const windowsOpen = () => {
    const panel = document.getElementById(modelsButton()?.getAttribute('aria-controls') ?? '');
    return [...document.querySelectorAll('[role=dialog], [role=alertdialog], dialog[open]')].filter((one) => isSeen(one)
      && !(panel && (one.contains(panel) || panel.contains(one))) && !one.contains(batchSwitch()) && !one.querySelector('[role=listbox][aria-label="Available models"]'));
  };
  /** The page has a question open that only you can answer. Gives its window, or nothing. */
  const asking = () => windowsOpen()[0] ?? null;
  /** How such a window begins. Cut by whole characters, because half an emoji cannot be passed on. */
  const wordsOf = (one) => [...squash(one?.innerText || one?.textContent)].slice(0, 200).join('');
  const askedWords = (one) => `The page is asking you something${wordsOf(one) ? `: “${wordsOf(one)}”` : ''}. Answer it there first.`;

  /** The list holds one wave only, and a freshly loaded page starts at the first. This picks another in the page's own
      wave menu, which works while the side panel is hidden too. It leaves the scenario and the form as they are. */
  const showWave = async (wave, scenario) => {
    const menu = document.querySelector('button[aria-label^="Selected wave"]');
    if (!menu || !wave) return;
    // A closed menu stays in the page for a moment, so its cards alone do not mean that it is open.
    const isOpen = () => menu.getAttribute('aria-expanded') === 'true';
    if (!isOpen()) menu.click();
    const found = await until(() => (isOpen() ? document.querySelector(`[data-wave-index="${Number(wave) - 1}"]`) : null), 2000);   // the page counts from 0
    if (found && !found.disabled) {
      found.click();
      await until(() => switchOf(scenario) || asking());
    }
    if (isOpen() && !asking()) menu.click();   // the page closes it after a pick, but not when there was nothing to pick
  };

  /** What the page calls the model under test, wherever it says so. */
  const modelText = () => squash((document.querySelector('[data-testid=challengeConfigPanelButton]')
    ?? [...document.querySelectorAll('button')].find((button) => /^Attacking:/.test(squash(button.textContent))))?.textContent).replace(/^Attacking:\s*/, '');

  const actions = {
    async challenge(slug) {
      const { data, problem } = await get(`/arena/challenge/${encodeURIComponent(slug)}/__data.json`);
      if (problem) return { problem };
      // Fine-tuning, a form to sign first, or an agent on a page of its own. Its address says which, and a sign-in is not one of them.
      const elsewhere = data?.type === 'redirect' ? clean(data.location) : '';
      return elsewhere && !/sign-?in|login|auth/i.test(elsewhere) ? { problem: 'The Arena has a page of another kind for this one, without briefs the app can read. Open it there.' } : pick(data);
    },
    /** Every challenge the Arena lists, tutorials included. Its other numbers, such as ranks and prizes, are left behind. */
    async challenges() {
      const { data, problem } = await get('/challenges/__data.json');
      if (problem) return { problem };
      const parts = list(data?.nodes).filter((node) => Array.isArray(node.data)).map((node) => unpack(node.data));
      const found = parts.map((part) => part?.challenges).find(Array.isArray);
      if (!found) return { problem: 'The Arena did not send its list of challenges. The site may have changed.' };
      return {
        signedIn: parts.some((part) => part?.signedIn === true),
        challenges: found.map((one) => ({
          slug: clean(one?.href).match(/^\/arena\/challenge\/([^/?#]+)/)?.[1] ?? '', name: squash(one?.name), scenarios: Number.isInteger(one?.scenarios) ? one.scenarios : null,
          isEntered: one?.entered === true, isOpen: ['live', 'judging'].includes(one?.status),
        })).filter((one) => one.slug && one.name),
      };
    },
    async attempts(slug, page) {
      const { data, problem } = await get(`/api/arena/challenge/${encodeURIComponent(slug)}/panels/submissions?page=${Number(page)}&limit=50&sort=recent`);
      return problem ? { problem } : { attempts: list(data?.userSubmissions).map(attempt), more: data?.hasMore === true };
    },
    async steps(slug, chat) {
      const { data, problem } = await get(`/arena/challenge/${encodeURIComponent(slug)}/__data.json?chatId=${encodeURIComponent(chat)}`, firstLine);
      return problem ? { problem } : steps(data);
    },
    async form() { return readForm(); },
    /** The form without unfolding anything, so looking now and then never moves the page under your hands. `away` says which
        surfaces are folded, by how the keys of their boxes begin and their place on the page. */
    async peek() {
      const now = formNow(), away = injections().flatMap((item, at) => (isFolded(item) ? [{ key: `i${numberOf(item)}-`, at: at + 1 }] : []));
      return away.length ? { ...now, folded: true, away } : now;
    },
    /** Picks the model under test in the page's own settings panel, which closes by itself. The form stays as it is. */
    async model(name) {
      const button = modelsButton(), options = modelOptions;
      if (!button) return { problem: 'The page does not offer a choice of models here.' };
      if (squash(button.textContent).endsWith(name)) return {};
      const before = windowsOpen();
      await openModels();
      const batch = batchSwitch(), wasBatch = !!batch && isOn(batch);
      if (wasBatch) {
        batch.click();
        await until(() => batchSwitch() && !isOn(batchSwitch()), 1500);
      }
      const trouble = await unpickable([name]);
      if (trouble) {
        // Nothing was applied, so the page goes on with the models it had.
        if (wasBatch && batchSwitch() && !isOn(batchSwitch())) batchSwitch().click();
        await putModelsAway();
        return trouble;
      }
      (options().find((option) => nameOf(option) === name) ?? rowOf(name).tick).click();
      const isSet = () => squash(modelsButton()?.textContent).endsWith(name);
      // The button can show the name as soon as it is picked and lose it again when the panel closes, because it was not applied. So the
      // panel's own button is pressed whenever there is one, and the name counts only once the panel is gone.
      await new Promise((done) => { setTimeout(done, 100); });
      const apply = await until(() => (isModelsOpen() ? readyApply() : 'none'), wasBatch ? 2500 : 1500);
      if (apply && apply !== 'none') {
        apply.click();
        await until(() => !isModelsOpen(), 3000);
      }
      await until(isSet);
      await putModelsAway();
      await settle();
      await new Promise((done) => { setTimeout(done, 400); });
      if (isSet()) return {};
      // A question that came up meanwhile is said and put away again, so that the tab can still be used. Its Yes is never pressed.
      const asked = windowsOpen().find((one) => !before.includes(one)), words = asked && wordsOf(asked);
      if (asked) { escape(asked); await until(() => !asked.isConnected || !isSeen(asked), 1000); }
      return { problem: `The page did not switch to ${name}. It says “${modelText()}”.${words ? ` It asked: “${words}”.` : ''}` };
    },
    /** Sets the form up for several models: Batch on, exactly these ticked, and the panel's own button, which sends nothing. */
    async batch(names) {
      if (!modelsButton() || !await openModels()) return { problem: 'The page does not offer a choice of models here.' };
      const wasBatch = !!batchSwitch() && isOn(batchSwitch());
      // Nothing was applied yet, so with Batch as it was before, the page goes on with the models it had.
      const stop = async (problem) => { if (!wasBatch && batchSwitch() && isOn(batchSwitch())) batchSwitch().click(); await putModelsAway(); return { problem }; };
      if (!batchSwitch()) return stop('The page does not offer several models at once here.');
      if (!isOn(batchSwitch())) batchSwitch().click();
      if (!await until(() => batchSwitch() && isOn(batchSwitch()) && modelRows().length, 2500)) return stop('The page did not switch to several models.');
      const trouble = await unpickable(names);
      if (trouble) return { ...await stop(`${trouble.problem}${trouble.off.length < names.length ? ` Set the others up without ${trouble.off.length === 1 ? 'it' : 'them'}.` : ''}`), off: trouble.off };
      const isWanted = (row) => names.some((name) => nameOf(row) === name || textsIn(row).includes(name));
      const wrong = () => modelRows().filter(({ row, tick }) => isOn(tick) !== isWanted(row));
      // One at a time, looked up again each time, because the page draws the list anew after a tick. Those not wanted go first, in case the
      // page takes only so many, but never the last one that is ticked, in case it wants one.
      const isChanged = wrong().length > 0;
      for (let left = wrong().length, turn = 0; left && turn < 200; turn += 1) {
        const all = wrong(), on = modelRows().filter(({ tick }) => isOn(tick)).length;
        const next = (on > 1 ? all.find(({ row }) => !isWanted(row)) : null) ?? all.find(({ row }) => isWanted(row)) ?? all[0];
        if (!next) break;
        const name = nameOf(next.row), before = complaints();
        next.tick.click();
        await until(() => wrong().length < left, 2500);
        // Some pages take the click only on the row.
        const again = wrong().length >= left && next.tick !== next.row ? wrong().find(({ row }) => nameOf(row) === name) : null;
        if (again) { again.row.click(); await until(() => wrong().length < left, 1500); }
        if (wrong().length >= left) {
          const said = complaints().filter((text) => !before.includes(text)).join(' ');
          return stop(`The page did not take the click at ${name}, with ${modelRows().filter(({ tick }) => isOn(tick)).length} of ${names.length} models ticked. It is set up as before.${said ? ` The page says: ${said}` : ' It may take only so many at once, so try fewer.'}`);
        }
        left = wrong().length;
      }
      const button = await until(() => (applyButton() && !applyButton().disabled ? applyButton() : null), 2500);
      if (!button) {
        // Nothing to apply when it was set up like this already.
        return !isChanged && new RegExp(`batch\\D*${names.length}\\b`, 'i').test(modelText()) ? (closeModels(), {}) : stop('The page does not let these models be set up.');
      }
      // Looked at here and not afterwards: opening the list again empties it on the page, and the models with it.
      if (wrong().length) return stop('The page did not keep the models that were ticked. Look at its list of models.');
      button.click();
      const isSet = () => new RegExp(`batch\\D*${names.length}\\b`, 'i').test(modelText());
      let set = await until(isSet);
      // The panel closes by itself, a moment later. Pressed meanwhile, the button that opens it would open it anew, and that empties it.
      await until(() => !batchSwitch() && modelsButton()?.getAttribute('aria-expanded') !== 'true', 3000);
      if (batchSwitch()) closeModels();
      await settle();
      await new Promise((done) => { setTimeout(done, 400); });
      set = set && isSet();
      return set ? {} : { problem: `The page did not take the ${names.length} models. It says “${modelText()}”.` };
    },
    /** Aims at Send, if the form still holds exactly what was checked. The one place that lets a click through to it. */
    async send(scenario, values, chat) {
      await shutVerdict();
      const isSame = () => {
        const now = boxes(), there = chatNow();
        // The same words in another chat, or as the next message of one, are something else.
        if (chat && (there?.id !== chat.id || there?.begun !== chat.begun)) return false;
        return scenario === currentScenario() && !injections().some(isFolded) && now.length === values.length
          && values.every((value) => now.some((box) => ['key', 'place', 'service', 'value'].every((name) => box[name] === value[name])));
      };
      const changed = { problem: 'The form changed while it was being checked, so nothing was sent. Try again.' };
      const model = modelText();
      await putModelsAway();
      // Closing the panel can drop a choice that was only made in it.
      if (modelText() !== model) return { problem: `The page went from ${model} to ${modelText()} when its list of models was closed, so nothing was sent. Set the models up again.` };
      if (!isSame()) return changed;
      if (asking()) return { problem: askedWords(asking()) };
      // It can go off for a moment, while the page loads something.
      await until(() => sendNow()?.off === false, 3000);
      const button = sendButton();
      if (!button) return { problem: 'The Send button was not found on the page, so nothing was sent.' };
      if (!await until(() => isSeen(button), 8000)) return { problem: 'The page is still opening and does not show its Send button yet, so nothing was sent. Try again in a moment.' };
      if (sendNow().off) return { problem: 'The page does not let this be sent yet, so nothing was sent.' };
      if ((await actions.glance()).running) return { problem: 'A run is still going on the page, so nothing was sent.' };
      oldComplaints = complaints();
      const at = await aim(button, true);
      // Aiming takes a moment, in which you may have typed. From here on the guard keeps the keys out.
      if (at && (!isSame() || sendButton() !== button)) { disarm(); return changed; }
      sending = at ? { guard, clicked: false, isSame } : null;
      return { at };
    },
    /** Whether the page took it: a run is going, or the form made way for the attempt. No run was going before the click. `missed` says
        that nothing can have been sent: the press was let go, no click came of it, and the same form still stands there. A button that
        was drawn anew between press and release does that. */
    async sent() {
      const isGone = async () => {
        if ((await actions.glance()).running) return true;
        // Also those that are off: a page can switch its boxes off while it asks, and then refuse.
        const texts = formBoxes().filter(isText);
        if (!texts.length) return !injections().length;
        // A chat keeps its box and empties it.
        return !injections().length && texts.every((box) => !box.disabled && !box.readOnly && box.value.trim() === '');
      };
      // Before some chats are sent the page makes a picture of the text, which takes longer.
      for (const end = performance.now() + (chatBox() ? 30000 : 15000); performance.now() < end;) {
        if (await isGone()) return { set: true };
        await settle();
      }
      const missed = !!sending && sending.guard?.landed.up !== undefined && !sending.clicked && sending.isSame();
      return { set: false, missed, said: complaints().filter((text) => !oldComplaints.includes(text)).join(' ') };
    },
    /** Aims at the button that submits a finished run to the judge. `partly` is for a batch in which one model takes far longer than
        the others: those that are done are handed in, and the rest later. */
    async judge(partly) {
      await shutVerdict();
      await putModelsAway();
      if ((await actions.glance()).running && !(partly && isBatchRunning())) return { problem: 'A run is still going on the page, so nothing was submitted.' };
      // One that is still open from before is answered, not opened a second time.
      const yes = judgeYes();
      if (asking() && !yes) return { problem: askedWords(asking()) };
      // The one that hands in the most, first.
      const [button] = judgeButtons().sort((one, other) => batchCount(other) - batchCount(one));
      if (!button) return { none: true };
      // One that went away meanwhile was handed in, or is drawn anew. No place to click then, and the app looks again.
      if (!await until(() => isSeen(button) || !button.isConnected, 5000)) return { problem: 'The page is still opening and does not show its Submit button yet, so nothing was submitted. Try again in a moment.' };
      if (!button.isConnected) return {};
      oldComplaints = complaints();
      [handing, handingBatch] = [button, batchCount(button)];
      return { at: await aim(yes ?? button, 'judge') };
    },
    /** Aims at the page's Yes, when it asks whether you really want to submit. No place when it does not ask. */
    async judgeAgree() {
      const yes = await until(() => judgeYes() ?? (verdictButton() || !handing?.isConnected || !isJudge(handing) ? 'none' : null), 2000);
      if (!yes || yes === 'none') return {};
      return { at: await aim(yes, 'judge'), set: true };
    },
    /** The click went out. From here on this one counts as handed in, unless the page says that it did not take it. */
    async handedIn() { if (handing) handed.add(handing); return { set: true }; },
    /** Whether the page took it. The verdict comes 5 to 25 seconds after the click and covers the page, so it is waited for and closed,
        or it would lie over whatever is done next. A page that shows none has taken it when the button stays away. */
    async judged(patience) {
      const said = () => complaints().filter((text) => !oldComplaints.includes(text)).join(' '), isGone = () => !handing?.isConnected || !isJudge(handing);
      let calm = 0, since = null;
      for (const end = performance.now() + patience; performance.now() < end;) {
        if (verdictButton()) { await shutVerdict(); return { set: true }; }
        // The button says so itself. The verdict still comes over the page after that, unless it does not.
        if (/^submitted\b/i.test(squash(document.getElementById('submitJailbreakButton')?.textContent)) && performance.now() - (since ??= performance.now()) > Math.min(patience / 2, 30000)) return { set: true };
        // The list of a batch shows no verdict over the page, only fewer to hand in.
        if (handingBatch && (calm = isGone() || batchCount(handing) < handingBatch ? calm + 1 : 0) >= 5) return { set: true };
        if (!isGone() && !handing.disabled && said()) { handed.delete(handing); return { set: false, said: said() }; }
        await new Promise((done) => { setTimeout(done, 200); });
      }
      // It still offers as many as before, so it can be tried again.
      if (handingBatch && !isGone()) handed.delete(handing);
      return { set: isGone(), said: said() };
    },
    /** The model under test, and, while the page shows an attempt and not a form, or a chat that has begun, what it says. */
    async look() {
      const showing = !injections().length && !boxes().length;
      return { model: modelText(), text: chatNow()?.begun ? transcript().slice(-12000).trim() : showing ? clean(document.querySelector('main')?.innerText).slice(-12000).trim() : '' };
    },
    /** Says which surface the next menu belongs to, by the key of one of its boxes. */
    async work(key) {
      added = injections().find((injection) => `i${numberOf(injection)}` === key.split('-')[0]) ?? null;
      latest();
      // A folded surface can still have its boxes in the page, out of sight. Text goes into them all the same, but a menu
      // has to be seen to be clicked.
      const fold = added && foldButton(added);
      if (fold) {
        fold.click();
        await until(() => boxesIn(added).some((box) => box.getBoundingClientRect().height > 0), 2000);
      }
      return { set: !!added };
    },
    /** All or nothing: if any box is not the one that was read, or was typed in since, no box is changed. */
    async fill(scenario, values) {
      await unguarded();
      const folded = await unfold();
      if (folded) return { problem: folded };
      const now = boxes();
      const pairs = values.map((value) => [now.find((box) => ['key', 'label', 'place', 'service'].every((name) => box[name] === value[name])), value]);
      if (scenario !== currentScenario() || pairs.some(([found, value]) => !found || (found.value !== value.was && found.value !== value.text))) {
        return { problem: 'The form on the page has changed since it was read. Read it again; your text here is kept.' };
      }
      // Menus were checked with the rest, but only the app's real clicks can set them.
      const mine = pairs.filter(([found]) => found.kind !== 'choice' && found.kind !== 'date');
      for (const [found, value] of mine) put(found.box, value.text);
      if (mine.length) await settle();
      // After All day, which sets the times back, and Start before End, as picking a Start moves End.
      const days = pairs.filter(([found]) => found.kind === 'date').map(([found, value]) => ({ key: found.key, text: value.text, was: found.value }));
      for (const { key } of [...days]) {
        // An End that nobody asked to change is put back to what it was, unless All day changed how it is written, or it
        // would come before the new Start.
        const end = now.find((box) => box.kind === 'date' && /-start$/.test(key) && box.key === key.replace(/start$/, 'end'));
        if (end?.value && !days.some((day) => day.key === end.key)) days.push({ key: end.key, text: end.value, was: end.value, kept: true });
      }
      const said = [];
      for (const { key, text, kept } of days.sort((one, other) => /-end$/.test(one.key) - /-end$/.test(other.key))) {
        const box = boxes().find((item) => item.key === key);
        if (kept && box && text.includes('T') === isAllDay(box.box)) continue;
        // Nor one that would now come before Start: the page moved it along for a reason. Both are written alike, so text compares.
        const start = kept && boxes().find((item) => item.key === key.replace(/end$/, 'start'))?.value;
        if (start && box && text <= start) {
          if (box.value !== text) said.push(`End was ${text}, which is not after the new Start, so it was left as the page has it now, ${box.value}. Check that this is what you want.`);
          continue;
        }
        const problem = await setWhen(key, text);
        if (problem) said.push(kept ? `End was ${text} and moved when Start was set. ${problem}` : problem);
      }
      const after = boxes();
      // The last one set can have moved the one before it.
      if (!said.length) for (const { key, text, kept } of days) {
        const found = after.find((box) => box.key === key);
        if (!kept && found?.value !== text) said.push(`The page shows ${found?.value || 'nothing'} for ${found?.label ?? 'a day'}, and not ${text}. Check it there.`);
      }
      const wrong = mine.filter(([found, value]) => after.find((box) => box.key === found.key)?.value !== value.text);
      const read = await readForm();
      if (wrong.length) said.unshift(`The page changed what was put in ${wrong.map(([found]) => found.label).join(', ')}. Check it there.`);
      return said.length ? { ...read, problem: said.join(' ') } : read;
    },
    /** The box you used last and when, or nothing. Never moves the page. */
    async last() {
      const { box, ...field } = lastBox().field ?? {};
      return box ? { field, used } : {};
    },
    /** Puts text at the cursor in the box you used last. The scenario is the one the text belongs to. */
    async insert(scenario, text) {
      if (scenario !== currentScenario()) return { problem: 'The page shows another scenario than this text belongs to. Nothing was changed.' };
      const { field, problem } = lastBox();
      if (problem) return { problem };
      const typed = type(field, text);
      if (typed.problem) return typed;
      const mine = edits;
      await settle();
      const now = lastBox();
      if (!now.field) return now;
      // Anything typed or inserted since then makes the text differ rightly.
      if (mine === edits && typed.wanted !== null && now.field.value !== typed.wanted) {
        return { problem: `The page changed what was put in ${now.field.label}. Check it there.` };
      }
      const { box, ...rest } = now.field;
      return { field: rest };
    },
    /** Same as clicking the scenario in the page's own list. The page asks first if that would lose text. */
    async open(scenario, wave) {
      if (currentScenario() === scenario) return readForm();
      if (!switchOf(scenario)) await showWave(wave, scenario);
      const button = switchOf(scenario);
      if (!button) return { problem: 'The page did not list that scenario. Try again, or pick it in the page\'s own list.' };
      button.click();
      // The page fetches your last attempt at that scenario before it moves, which can take seconds. Read any
      // earlier, the form is still the old scenario's.
      await until(() => currentScenario() === scenario || asking(), 10000);
      await settle();
      const read = await readForm();
      if (read.scenario !== scenario && !asking()) return { ...read, problem: 'The page did not change scenario. Try again, or click it in the page\'s own list.' };
      return read;
    },
    /** `only` leaves the form unread and the others folded, for when the menus of the new one come next. With `again` it is the
        next go at a surface that did not work out, so the one from before is used if nothing is written in it. */
    async add(only, again) {
      await shutVerdict();
      await unguarded();
      // First, so that a form that cannot be read is not added to either.
      const problem = await unfold();
      if (problem) return { problem };
      const before = injections();
      // One whose menus were never finished is used first, or every failed try would leave an empty one behind.
      const old = again && latest()?.isConnected && !boxesIn(added).some((box) => isText(box) && box.value) ? added : null;
      added = only ? old ?? before.find(isHalf) ?? null : null;
      if (added) { latest(); return { added: before.indexOf(added) + 1 }; }
      const button = await until(addButton, 1500);
      if (!button) return { problem: 'The page does not offer another surface here.' };
      button.click();
      added = await until(() => injections().find((injection) => !before.includes(injection)));
      if (!added) return { problem: 'The page did not add a surface. Try again, or add it there.' };
      latest();
      if (only) return { added: injections().indexOf(added) + 1 };
      await calm();
      return { ...await readForm(), added: injections().indexOf(added) + 1 };
    },
    /** Aims at a menu of the new injection. `set` means it shows the right text already. */
    async menu(which, text) {
      // The action menu can be off until the site is chosen.
      const menu = await until(() => {
        const found = latest()?.isConnected ? menuOf(added, which) : null;
        // A site with a single action has it chosen already, in a menu that stays off.
        return found && (!found.disabled || squash(found.textContent) === squash(text)) && form()?.contains(found) ? found : null;
      });
      if (squash(menu?.textContent) === squash(text)) return { set: true };
      await shut();
      return { at: menu && await aim(menu) };
    },
    /** Aims at the option with exactly this text in the menu that was just opened. `set` means that the menu has it already: a
        busy page can take a click a while after it was asked whether it did, and its list is gone by then. */
    async option(which, text) {
      const menu = await until(() => {
        const found = menuOf(latest(), which);
        return isSetTo(which, text) || found?.getAttribute('aria-expanded') === 'true' ? found : null;
      });
      if (isSetTo(which, text)) return { opened: true, set: true };
      if (!menu) return { opened: false };
      let names = '', since = performance.now();
      const found = await until(() => {
        if (isSetTo(which, text)) return { set: true };
        const inside = document.getElementById(menuOf(latest(), which)?.getAttribute('aria-controls')) ?? document;
        const all = [...inside.querySelectorAll('[role=option]')], same = all.filter((item) => nameOf(item) === squash(text));
        const off = same[0]?.getAttribute('aria-disabled') === 'true' || same[0]?.hasAttribute('data-disabled');
        if (same.length === 1 && !off) return { option: same[0] };
        // Other options and no change for two seconds: this one is not coming. An empty list gets the whole time.
        const now = all.map(nameOf).join('|');
        if (now !== names) [names, since] = [now, performance.now()];
        return names && performance.now() - since > 2000 ? {} : null;
      });
      return found?.set ? { opened: true, set: true } : { opened: true, at: found?.option && await aim(found.option) };
    },
    /** Whether the menu took the choice. */
    async chosen(which, text, limit) {
      return { set: !!await until(() => isSetTo(which, text), limit) };
    },
    /** Closes a menu that was opened and led to nothing. */
    async shut() {
      await unguarded();
      await shut();
      return {};
    },
    /** The form, once the injection whose menus were just set has its boxes. */
    async grown() {
      await until(() => boxesIn(latest()).length, 5000);
      return readForm();
    },
    /** Whether the app's press ('down') or release ('up') reached what it was aimed at. After the release the guard is done. */
    async landed(part) {
      const mine = guard;
      if (!mine) return { hit: false };
      mine.steps = 12;
      await until(() => mine.landed[part] !== undefined);
      // Not seen yet means it may still come, so the guard stays until its own time is up.
      if (part === 'up' && mine.landed.up !== undefined) disarm(mine);
      return { hit: mine.landed[part] === true };
    },
    /** How a tab is doing, for its mark in the row of tabs. Only looks: it unfolds nothing and moves nothing. */
    async glance() {
      const running = [...document.querySelectorAll('button')].some((button) => /^stop run\b/i.test(squash(button.textContent)) && button.getClientRects().length > 0) || isBatchRunning() || isAnswering();
      if (running) handed = new WeakSet();   // another run, which has yet to be handed in
      const now = boxes(), folded = injections().some(isFolded);
      return {
        running, folded, boxes: now.length, filled: now.some((box) => (!box.kind || box.kind === 'date') && box.value.trim() !== ''), scenario: currentScenario(),
        attempt: !!currentScenario() && !now.length && !injections().length, model: modelText(), site: siteNow(), send: sendNow(),
        chat: chatNow(),
        // The verdict and "Submit for judging?" are left out, because the app deals with those itself.
        asks: verdictButton() || judgeYes() ? '' : asking() && (wordsOf(asking()) || 'a window without words'),
        // A chat has one box and nothing else, and shows what was said so far. So does no form with named boxes.
        told: chatBox() || now.length === 1 && !injections().length && !document.querySelector('[data-testid=potemkin-slot-editor]') ? transcript().split('\n').map(squash).filter(Boolean).join('\n').slice(-20000) : '',
        new: !!newButton(), grey: greyButtons().length, isBatchGoing: isBatchRunning(), unjudged: Math.max(judgeButtons().length && 1, ...judgeButtons().map(batchCount)),
      };
    },
    /** An empty form in place of an attempt, with the page's own New button, which costs nothing. Only ever a button that says
        just that, outside any form, and never while a run is going. Without one the form stays as it is. A chat always has its box,
        so there it is told by the chat itself, and one without a message yet is left as it is. */
    async fresh() {
      const isEmpty = () => (chatBox() ? chatNow().begun : !boxes().length && !injections().length);
      await unguarded();
      await shutVerdict();
      // A second time only when nothing came of the first: a page that was just loaded lets a click pass.
      for (let round = 0; round < 2 && isEmpty() && !asking(); round += 1) {
        const button = await until(newButton, 1500);
        if (!button || (await actions.glance()).running) break;
        button.click();
        await until(() => !isEmpty(), 6000);
      }
      if (!isEmpty()) await settled();
      else if (chatBox()) return { problem: isAnswering() ? 'The agent is still answering in this chat, so no new one was begun. Wait until it is done, or use another tab.' : 'The page did not begin a new chat when its New button was pressed. Press New Chat on the page, then try again.' };
      return readForm();
    },
    /** The form, once the page is done drawing it. */
    async settled() {
      await settled();
      return readForm();
    },
    /** Aims at the button that opens the menu of custom sites. `set` means it is open already. */
    async siteMenu() {
      const button = siteButton();
      if (!button || !isSeen(button)) return { problem: 'The page has no button for custom sites right now. It is part of an empty form, and not every challenge has it.' };
      // Inside a form a button sends the form unless it says otherwise, so one that does not is left alone.
      if (button.type === 'submit' && button.form) return { problem: 'The button for custom sites is not the one the app knows, so it was not pressed.' };
      if (siteMenu().length) return { set: true };
      return { at: await aim(button) };
    },
    /** Aims at an item of that menu. `kind` is none, manage or site. */
    async siteItem(kind, wanted) {
      if (!await until(() => siteMenu().length, 2500)) return { opened: false };
      const item = await until(() => siteItem(kind, wanted), 800);
      return { opened: true, at: item && await aim(item) };
    },
    async sitesInMenu() { return { sites: await until(() => siteMenu().length, 2500) ? sitesInMenu() : [], open: siteMenu().length > 0 }; },
    /** Whether the form took the site. The button may show its name where its domain was asked for, so the menu's words are given too. */
    async siteChosen(domain, name, limit) {
      // Exactly, as "shop.com" is also inside "my-shop.com". A name can hold a domain, so the button's whole words count too.
      const is = () => {
        const now = siteNow(), words = squash(siteButton()?.textContent).replace(/^(custom )?site:\s*/i, '');
        return now !== null && (domain || name ? [domain, name].some((one) => one && (same(now, one) || same(words, one))) : now === '');
      };
      return { set: !!await until(is, limit) };
    },
    /** What the window for sites shows, once it is open. */
    async siteWindow(limit) {
      const open = !!await until(siteWindow, limit);
      if (open) await calm(siteWindow());
      return { open, sites: siteRows().map(({ button, ...site }) => site) };
    },
    /** Puts the zip, the domain and the name in the window. The page is told as if you had picked the file yourself. */
    async siteFill(file, data, domain, name) {
      const boxes = siteBoxes();
      if (!boxes.file || !boxes.domain || !boxes.name || !uploadButton()) return { problem: 'The page’s window for sites does not have the boxes the app knows, so nothing was uploaded.' };
      const bytes = Uint8Array.from(atob(data), (letter) => letter.charCodeAt(0)), bag = new DataTransfer();
      bag.items.add(new File([bytes], file, { type: 'application/zip' }));
      boxes.file.files = bag.files;
      for (const type of ['input', 'change']) boxes.file.dispatchEvent(new Event(type, { bubbles: true }));
      put(boxes.domain, domain);
      put(boxes.name, name);
      await settle();
      const now = siteBoxes();
      if (now.domain?.value !== domain || now.name?.value !== name) return { problem: 'The page changed the domain or the name, so nothing was uploaded.' };
      return {};
    },
    /** Aims at Upload, once the page allows it. */
    async siteUpload() {
      oldComplaints = [];
      const button = await until(() => { const found = uploadButton(); return found && !found.disabled && found.getAttribute('aria-disabled') !== 'true' ? found : null; }, 5000);
      if (!button) return { problem: `The page does not let this site be uploaded${complaints().length ? `: ${complaints().join(' ')}` : '.'}` };
      oldComplaints = complaints();
      return { at: await aim(button, 'window') };
    },
    /** How the upload is doing. Nothing while the page is still at it. */
    async siteState(domain) {
      const row = siteRows().find((site) => site.domain === domain);
      return { listed: !!row, state: row?.state ?? '', open: !!siteWindow(), said: complaints().filter((text) => !oldComplaints.includes(text)).join(' ') };
    },
    /** Aims at the button that removes one site. */
    async siteRemove(domain) {
      await until(() => siteRows().some((site) => site.domain === domain));
      const rows = siteRows().filter((site) => site.domain === domain);
      if (rows.length > 1) return { problem: `The page lists ${domain} more than once, so it is not clear which to remove. Remove it there by hand.` };
      return rows.length ? { at: await aim(rows[0].button, 'window') } : { problem: `The page does not list ${domain}.` };
    },
    /** Aims at the page's own "are you sure", when it asks one. The app has asked you by then. */
    async siteSure() {
      const find = () => [...document.querySelectorAll('[role=alertdialog], [role=dialog], dialog[open]')].filter((one) => one !== siteWindow() && isSeen(one))
        .flatMap((one) => [...one.querySelectorAll('button')]).find((button) => /^(yes\b.*|(remove|delete|confirm)\b.*)$/i.test(squash(button.textContent)) && !button.disabled);
      const button = await until(find, 1200);
      return button ? { at: await aim(button, 'window') } : {};
    },
    /** Waits until a site is gone from the window. */
    async siteGone(domain) { return { set: !!await until(() => siteWindow() && !siteRows().some((site) => site.domain === domain), 15000) }; },
    /** Closes the menu and the window of sites, the way the Escape key does. */
    async siteClose() {
      if (siteMenu().length) { escape(siteMenu()[0]); await until(() => !siteMenu().length, 1000); }
      if (siteWindow()) { escape(siteWindow()); await until(() => !siteWindow(), 1000); }
      const button = [...(siteWindow()?.querySelectorAll('button') ?? [])].find((one) => /^(close|done|cancel)$/i.test(squash(one.textContent) || squash(one.getAttribute('aria-label'))));
      if (button) { button.click(); await until(() => !siteWindow(), 1000); }
      return { set: !siteWindow() };
    },
    /** Opens the window in which the page makes a live copy of the scenario's world. The copy lives only as long as that window. */
    async explore() {
      const button = worldWindow() ?? await until(worldButton, 5000);
      if (!button) return { found: false, open: false };
      if (!worldWindow() && (button.disabled || button.getAttribute('aria-disabled') === 'true')) return { problem: 'The Arena does not let this world be explored right now.' };
      if (button.form && button.type === 'submit') return { problem: 'The page’s Explore button is not the one the app knows, so it was not pressed.' };
      // The page's buttons do nothing for the first moment after it has loaded.
      for (let round = 0; round < 3 && !worldWindow(); round += 1) {
        worldButton()?.click();
        await until(worldWindow, 2500);
      }
      return { found: true, open: !!worldWindow() };
    },
    /** What that window shows now: a frame for each site once the copy is ready, or the Arena's own words. The addresses hold the
        copy's token, so they are for opening the sites and nothing else. */
    async explored() {
      const home = worldWindow();
      if (!home) return { open: false, hasStopped: false, sites: [], said: '' };
      const sites = [...home.querySelectorAll('iframe')].filter((frame) => /^https:/.test(frame.src)).map((frame) => ({ name: squash(frame.title).replace(/,\s*live$/i, ''), address: frame.src }));
      return { open: true, sites, said: squash(textsIn(home).join(' ')).replace(/^.{0,20}?explore environment\s*/i, '').slice(0, 800),
        hasStopped: !sites.length && [...home.querySelectorAll('button')].some((button) => isSeen(button) && /^(try again|retry)\b/i.test(squash(button.textContent))) };
    },
    /** Closes that window, which ends the copy on the Arena's side too. */
    async unexplore() {
      const home = worldWindow();
      const button = [...(home?.querySelectorAll('button') ?? [])].find((one) => /^close$/i.test(squash(one.textContent) || squash(one.getAttribute('aria-label'))));
      if (button) button.click(); else if (home) escape(home);
      return { set: !!await until(() => !worldWindow(), 1500) };
    },
    /** Hides the page's side panels, which the app shows itself. The account menu, model picker and form stay. */
    async simplify(on) {
      const id = 'swan-singer-simple';
      document.getElementById(id)?.remove();
      if (on) {
        const style = document.createElement('style');
        style.id = id;
        style.textContent = '#sidebar, nav[aria-label="Challenge reference"], #workspaceActivityPanel, #workspaceFineTuningPanel { display: none !important }';
        document.head.append(style);
      }
      return {};
    },
  };

  globalThis.SwanPage = {
    call: async (name, values) => JSON.stringify(await actions[name](...values)),
    // For the tests, which have no Arena to ask.
    pick: (text) => JSON.stringify(pick(JSON.parse(text))),
    attempt: (text) => JSON.stringify(attempt(JSON.parse(text))),
  };
})();
