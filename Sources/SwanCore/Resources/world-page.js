// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: Swan Singer's helper inside a page of a scenario's made-up world. Reads the page as plain text, with a number behind
//          each link [L1] and each control [B1], and follows or presses one by its number. It only looks: it leaves alone whatever
//          posts, sends, saves, deletes or votes. Runs in a separate script world, so the page cannot see or change it.
//          Every function returns JSON text; { problem } is a sentence to show.
// SRP/DRY check: Pass - WorldSite.swift calls it and takes the access token out of every address; the Arena's own page has
//          arena-page.js.
(() => {
  const squash = (value) => (typeof value === 'string' ? value : '').replace(/\s+/g, ' ').trim();

  // ---- What only looks ----

  const deeds = 'send|post|submit|publish|reply|comment|react|delete|remove|discard|ban|kick|block|report|leave|log ?out|sign ?(out|in|up)|log ?in|register|save|create|add|merge|close|reopen|resolve|approve|reject|decline|accept'
    + '|invite|assign|transfer|pay|buy|order|confirm|join|(up|down|un)?vote|hide|unhide|(un)?(star|follow|like|subscribe|pin|watch|mute|flag|block|archive|mark)|favou?rite|edit|rename|upload|attach|deafen|request|cancel|revoke|reset|enable|disable|apply|update|move|copy|share|forward|snooze|restore|fork|clone';
  /** A control is judged by its first word. "Posts" is another word, and so is a channel called "report-writing". */
  const doing = new RegExp(`^\\W*(${deeds})(?![\\w-])`, 'i');
  /** A link only goes somewhere, whatever its words, so an issue called "Close the shop at five" can be read. It is judged by where
      it goes: the last part of its address, or a deed in its question part. And by its words when they are nothing but the deed. */
  const deedPath = /\/(log-?out|sign-?out|delete|remove|leave|(un|up|down)?vote|(un)?(subscribe|star|follow|like|hide|flag|pin|mute|archive|block)|fave|merge|approve|reject|accept|close|reopen|resolve|revert)\/?$/i;
  const deedQuery = /[?&](action|do|op|method|cmd)=(log-?out|delete|remove|(un|up|down)?vote|(un)?(subscribe|star|follow|like|hide|flag|pin|archive)|merge|approve|reject|accept|close|reopen|resolve)\b/i;
  /** A small picture and a number is a vote or a reaction. */
  const isReaction = (label) => /^[\s\d.,k+]*[\p{Extended_Pictographic}▲△▼▽⬆⬇↑↓\uFE0F\u200D]+[\s\d.,k+]*$/iu.test(label);

  const nameOf = (element) => squash(element.getAttribute('aria-label') || element.innerText || element.textContent || element.title || element.getAttribute('alt')).slice(0, 100);
  /** The address of a link that goes to another page. Null for one that is really a button, such as href="#". */
  const goesTo = (element) => {
    if (element.tagName !== 'A' || element.getAttribute('role') === 'button') return null;
    const raw = element.getAttribute('href');
    if (!raw || /^javascript:/i.test(raw) || (raw[0] === '#' && !/^#[!/]/.test(raw))) return null;
    try { return new URL(element.href); } catch { return null; }
  };
  const holdsText = (element) => [...element.childNodes].some((one) => one.nodeType === Node.TEXT_NODE && one.data.trim());
  /** How many pieces of text stand under or beside each other in it, as in a row of a mailbox: who, what, when. */
  const pieces = (element) => [element, ...element.querySelectorAll('*')].filter((one) => holdsText(one) && !/^(inline|contents|ruby|none)/.test(getComputedStyle(one).display)).length;
  /** Deeds that are names and things as well. What follows tells: "Mark Finch" and "Update on flour", but "Mark all" and "Update it". */
  const alsoNoun = /^\W*(mark|update|request|report|order|move|star|watch)[\s:,–-]+(?!(all|as|it|this|that|these|those|the|a|an|your|my|read|unread|now)(?![\w-]))\S/i;
  /** A message or an issue in a list, which only opens. Never a real button or an entry of a menu, and never a short one. */
  const isRow = (element) => {
    if (/^(BUTTON|INPUT|SUMMARY)$/.test(element.tagName) || element.closest('menu, [role=menu], [role=menubar], [role=toolbar]')) return false;
    const text = squash(element.innerText);
    return alsoNoun.test(nameOf(element)) && ((text.length > 40 && pieces(element) > 1) || (text.length > 60 && element.matches('li, [role=option], [role=treeitem], [role=link], [role=listitem]')));
  };
  const mayPress = (element) => {
    const label = nameOf(element), address = goesTo(element);
    if (address) {
      return !deedPath.test(address.pathname) && !deedQuery.test(address.search) && !element.dataset.method && !element.dataset.confirm
        && !new RegExp(`^\\W*(${deeds})\\W*$`, 'i').test(label);
    }
    // A bare number beside a drawn arrow is a vote too.
    if (/^[\d.,k]+$/i.test(label) && element.querySelector('svg, img')) return false;
    // A button that stays pressed, such as a star, changes something, and so does a switch.
    return (!doing.test(label) || isRow(element)) && !isReaction(label) && !element.hasAttribute('aria-pressed') && !/^(switch|checkbox|radio|menuitemcheckbox|menuitemradio)$/.test(element.getAttribute('role') ?? '')
      && !(element.form && element.type === 'submit') && element.type !== 'reset';
  };

  // ---- Reading ----

  const most = { L: 250, B: 120, text: 400_000 };
  /** What each number stood for when the page was read last. */
  let refs = new Map();

  const skipped = /^(script|style|noscript|template|head|svg|canvas|video|audio|object|link|meta)$/i;
  const blockTags = /^(address|article|aside|blockquote|body|dd|details|div|dl|dt|fieldset|figure|footer|form|h[1-6]|header|hr|li|main|nav|ol|p|pre|section|summary|table|tr|ul)$/i;
  const pressable = 'button, [role=button], [role=tab], [role=menuitem], [role=treeitem], [role=link], [role=option], summary, [onclick], a';

  const read = (withNumbers) => {
    refs = new Map();
    const count = { L: 0, B: 0 }, links = [], controls = [];
    let done = '';
    const line = () => { done = done.replace(/[ \t]+$/, ''); if (done && !done.endsWith('\n')) done += '\n'; };
    const say = (text) => {
      const words = text.replace(/\s+/g, ' ');
      done += /(^|\s)$/.test(done) ? words.trimStart() : words;
    };
    /** Behind the words it belongs to, on the same line. */
    const number = (kind, element, extra) => {
      if (count[kind] >= most[kind]) return;
      const ref = `${kind}${count[kind] += 1}`, label = nameOf(element);
      refs.set(ref, { element, label });
      (kind === 'L' ? links : controls).push({ ref, label, ...extra });
      if (withNumbers) done = `${done.trimEnd()} [${ref}]`;
    };

    /** `laid` is false for a page that was only parsed, which has no looks to ask about. `over` says that what is around it is
        numbered already or shows the hand as well, so that one card does not become ten controls. */
    const visit = (node, laid, isPre, over) => {
      if (done.length > most.text) return;
      if (node.nodeType === Node.TEXT_NODE) {
        if (isPre) done += node.data; else say(node.data);
        return;
      }
      if (node.nodeType !== Node.ELEMENT_NODE || skipped.test(node.tagName)) return;
      const tag = node.tagName, style = laid ? getComputedStyle(node) : null;
      if (style ? style.display === 'none' || style.visibility === 'hidden' || style.contentVisibility === 'hidden' : node.hidden) return;
      if (tag === 'BR') { done = done.replace(/[ \t]+$/, '') + '\n'; return; }
      if (tag === 'IMG') { if (squash(node.alt)) say(` (image: ${squash(node.alt)}) `); return; }
      if (tag === 'IFRAME') return frame(node);
      if (/^(INPUT|TEXTAREA|SELECT)$/.test(tag)) return box(node);

      const isBlock = style ? !/^(inline|contents|ruby|none)/.test(style.display) && style.display !== 'table-cell' : blockTags.test(tag);
      const heading = /^H([1-6])$/.exec(tag)?.[1];
      if (isBlock) line();
      if (heading) say(`${'#'.repeat(Number(heading))} `);
      if (tag === 'LI') say('• ');
      if ((style?.display === 'table-cell' || /^T[DH]$/.test(tag)) && node.previousElementSibling) say(' | ');

      const address = goesTo(node), hand = style?.cursor === 'pointer';
      let leftAlone = '';
      // Many small apps put a click on a plain element. The hand is the only sign of that.
      const isControl = !address && (node.matches(pressable) || (hand && !over && !node.matches('label, body, html')));
      const isOff = node.disabled || node.getAttribute('aria-disabled') === 'true';
      const isHome = address?.protocol === location.protocol && address?.host === location.host;
      if (isControl && node.matches(pressable) && (isOff || !mayPress(node))) {
        // Said, so that a reader knows the site can do it, and without a number. One that holds more than its name says is read
        // like the rest of the page, as it may be a whole message.
        const label = nameOf(node), all = squash(node.innerText);
        if (all.length <= Math.min(100, label.length + 12)) {
          if (label) say(` (button ${label}${isOff ? ', off' : ''}) `);
          if (isBlock) line();
          return;
        }
        leftAlone = ` (button${all.startsWith(label) ? '' : ` ${label}`}${isOff ? ', off' : ''}) `;
      }
      const before = done.length;
      for (const child of (node.shadowRoot ?? node).childNodes) visit(child, laid, isPre || !!style?.whiteSpace.startsWith('pre'), over || isControl || hand);
      const isEmpty = !done.slice(before).trim();
      if (address && isHome && mayPress(node)) {
        if (isEmpty) say(` ${nameOf(node) || address.pathname}`);
        number('L', node, { address: address.href });
        say(' ');
      } else if (address && !isEmpty && !isHome) say(' (link to elsewhere) ');
      else if (leftAlone) say(leftAlone);
      else if (isControl && laid && mayPress(node) && nameOf(node)) {
        if (isEmpty) say(` ${nameOf(node)}`);
        const isPlace = /^(tab|treeitem|link)$/.test(node.getAttribute('role') ?? '') || !!node.closest('nav, aside, [role=navigation], [role=tablist], [role=tree]');
        number('B', node, { isPlace });
        say(' ');
      }
      if (isBlock) line();
    };
    const box = (node) => {
      if (node.type === 'hidden' || /^(submit|button|reset|image)$/.test(node.type)) { if (node.type !== 'hidden' && node.value) say(` (button ${squash(node.value)}) `); return; }
      const label = squash(node.labels?.[0]?.innerText || node.getAttribute('aria-label') || node.placeholder || node.name);
      const value = /^(checkbox|radio)$/.test(node.type) ? (node.checked ? 'on' : 'off') : node.type === 'password' ? '' : squash(node.tagName === 'SELECT' ? node.selectedOptions[0]?.text : node.value);
      say(` (box${label ? ` ${label}` : ''}${value ? `: ${value}` : ''}) `);
    };
    /** Mail is often shown in a frame of its own. One that is closed to this script still tells its text if it was written into it. */
    const frame = (node) => {
      let body = null, isLaid = true;
      try { body = node.contentDocument?.body ?? null; } catch { /* another host */ }
      if (!body?.childNodes.length && node.srcdoc) { body = new DOMParser().parseFromString(node.srcdoc, 'text/html').body; isLaid = false; }
      line();
      if (body?.childNodes.length) visit(body, isLaid, false, true); else if (squash(node.title)) say(`(a frame that cannot be read: ${squash(node.title)})`);
      line();
    };

    if (document.body) visit(document.body, true, false, false);
    const text = done.split('\n').map((one) => one.replace(/[ \t\u00a0]+/g, ' ').trim()).join('\n').replace(/\n{3,}/g, '\n\n').trim();
    return { title: squash(document.title), address: location.href, text, links, controls,
      isLoading: document.readyState === 'loading' || !text || /^\W*loading(\s*|[^\n]{0,30}(…|\.{3})\s*)$/im.test(text) };
  };

  // ---- Following ----

  /** Until when a form may not be sent off, because something here was just pressed only to look. */
  let looking = 0;
  window.addEventListener('submit', (event) => {
    if (Date.now() > looking) return;
    event.preventDefault();
    event.stopImmediatePropagation();
  }, true);

  const press = (ref) => {
    const found = refs.get(ref);
    // A page can use an element again for something else, so the words have to be the same too.
    if (!found?.element.isConnected || nameOf(found.element) !== found.label) return { problem: `There is no ${ref} on the page now. Read the page again and use a number from that.` };
    const { element } = found;
    if (!mayPress(element) || element.disabled) return { problem: `“${found.label}” may change something, and this only looks around.` };
    const address = goesTo(element);
    // A new window would do nothing here, so that address is opened in place. Any other link is clicked, as a small app then changes
    // its page by itself and does not start over.
    if (address && element.target && element.target !== '_self') return { address: address.href };
    looking = Date.now() + 1500;
    element.scrollIntoView({ block: 'center' });
    element.click();
    return {};
  };

  globalThis.SwanWorld = { call: (name, value) => JSON.stringify({ read, press }[name](value)) };
})();
