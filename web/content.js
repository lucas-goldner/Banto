// Banto content script. Runs on Play Console, App Store Connect and the
// Apple Developer account pages. It:
//   • shows the Flutter palette in an overlay iframe (double-Shift, ⌘/Ctrl+Shift+K, toolbar)
//   • indexes headings/labels/tabs/buttons on the page for "This page" search
//   • scrolls to and highlights a setting after navigation
//   • remembers the console's own navigation links so every page is searchable
(() => {
  if (window.__bantoLoaded) return;
  window.__bantoLoaded = true;

  const api = globalThis.browser ?? globalThis.chrome;
  const STORE = location.hostname === 'play.google.com' ? 'play' : 'asc';
  const EXT_ORIGIN = new URL(api.runtime.getURL('')).origin;
  const ATTR = 'data-banto-id';
  const PENDING_KEY = 'banto.pendingReveal';

  // ── Text helpers ──────────────────────────────────────────────────────
  const norm = (s) =>
    (s || '')
      .normalize('NFKC')
      .toLowerCase()
      .replace(/[ァ-ヶ]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0x60))
      .replace(/[\s　・:：]+/g, '');

  const visible = (el) => {
    if (!el.isConnected) return false;
    const r = el.getBoundingClientRect();
    if (r.width === 0 && r.height === 0) return false;
    const cs = getComputedStyle(el);
    return cs.visibility !== 'hidden' && cs.display !== 'none';
  };

  const textOf = (el) => (el.innerText || el.textContent || '').trim().split('\n')[0].trim();

  const inOverlay = (el) => overlay && (el === overlay || overlay.contains(el));

  // ── Page index ("This page") ──────────────────────────────────────────
  const INDEX_SELECTORS = [
    ['h1,h2,h3,h4,h5,h6,[role=heading]', 'heading'],
    ['[role=tab]', 'tab'],
    ['label,legend,dt,th', 'label'],
    ['button,[role=button]', 'button'],
    ['a[href]', 'link'],
  ];
  let nextId = 1;

  function buildIndex() {
    const items = [];
    const seen = new Set();
    for (const [sel, kind] of INDEX_SELECTORS) {
      for (const el of document.querySelectorAll(sel)) {
        if (items.length >= 600) break;
        if (inOverlay(el) || !visible(el)) continue;
        const text = textOf(el).replace(/\s+/g, ' ');
        if (text.length < 2 || text.length > 90) continue;
        if (/^[\d\s.,:%/+-]+$/.test(text)) continue;
        const key = kind + '|' + norm(text);
        if (seen.has(key)) continue;
        seen.add(key);
        let id = el.getAttribute(ATTR);
        if (!id) {
          id = String(nextId++);
          el.setAttribute(ATTR, id);
        }
        items.push({ id, text, kind });
      }
    }
    return items;
  }

  // ── Reveal & highlight ────────────────────────────────────────────────
  function flash(el) {
    el.scrollIntoView({ block: 'center', behavior: 'smooth' });
    const mark = document.createElement('div');
    const place = () => {
      const r = el.getBoundingClientRect();
      Object.assign(mark.style, {
        position: 'fixed',
        left: r.left - 6 + 'px',
        top: r.top - 4 + 'px',
        width: r.width + 12 + 'px',
        height: r.height + 8 + 'px',
      });
    };
    Object.assign(mark.style, {
      pointerEvents: 'none',
      zIndex: 2147483646,
      borderRadius: '8px',
      boxShadow: `0 0 0 3px ${STORE === 'play' ? '#1a73e8' : '#0071e3'}, 0 0 0 9px ${
        STORE === 'play' ? 'rgba(26,115,232,.25)' : 'rgba(0,113,227,.25)'
      }`,
      transition: 'opacity .6s ease',
      opacity: '1',
    });
    place();
    document.documentElement.appendChild(mark);
    let frames = 0;
    const follow = () => {
      place();
      if (++frames < 90) requestAnimationFrame(follow);
    };
    requestAnimationFrame(follow);
    setTimeout(() => (mark.style.opacity = '0'), 2200);
    setTimeout(() => mark.remove(), 2900);
    if (el.matches('a,button,input,select,textarea,[tabindex],[role=tab],[role=button]')) {
      el.focus({ preventScroll: true });
    }
  }

  function revealById(id) {
    const el = document.querySelector(`[${ATTR}="${CSS.escape(id)}"]`);
    if (el) flash(el);
    return !!el;
  }

  /** Finds the best visible element whose own text matches one of the anchors. */
  function findAnchor(anchors) {
    const wanted = anchors.map(norm).filter(Boolean);
    if (!wanted.length) return null;
    let best = null;
    let bestScore = 0;
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    for (let n = walker.nextNode(); n; n = walker.nextNode()) {
      const t = norm(n.nodeValue);
      if (!t || t.length > 120) continue;
      const el = n.parentElement;
      if (!el || inOverlay(el)) continue;
      for (const w of wanted) {
        let score = 0;
        if (t === w) score = 3;
        else if (t.startsWith(w) && t.length <= w.length + 24) score = 2;
        else if (t.includes(w) && t.length <= w.length + 40) score = 1;
        if (!score) continue;
        if (el.closest('h1,h2,h3,h4,h5,h6,[role=heading],legend,label')) score += 0.5;
        if (el.closest('nav,[role=navigation]')) score -= 1.5; // prefer content over sidebar
        if (score > bestScore && visible(el)) {
          best = el;
          bestScore = score;
        }
      }
    }
    return best;
  }

  /** Waits (the consoles render lazily) for an anchor to appear, then flashes it. */
  function revealAnchors(anchors, timeoutMs = 15000) {
    if (!anchors?.length) return;
    const started = Date.now();
    const tryNow = () => {
      const el = findAnchor(anchors);
      if (el) {
        flash(el);
        return true;
      }
      return false;
    };
    if (tryNow()) return;
    const obs = new MutationObserver(() => {
      if (tryNow() || Date.now() - started > timeoutMs) obs.disconnect();
    });
    obs.observe(document.body, { childList: true, subtree: true, characterData: true });
    setTimeout(() => obs.disconnect(), timeoutMs);
  }

  function consumePending() {
    let pending;
    try {
      pending = JSON.parse(sessionStorage.getItem(PENDING_KEY) || 'null');
      sessionStorage.removeItem(PENDING_KEY);
    } catch {
      return;
    }
    if (pending && Date.now() - pending.ts < 60000) revealAnchors(pending.anchors);
  }

  // ── Navigation ────────────────────────────────────────────────────────
  const pageKey = (u) => {
    try {
      const x = new URL(u, location.href);
      return (x.origin + x.pathname).replace(/\/+$/, '');
    } catch {
      return u;
    }
  };

  async function open(url, anchors, newTab) {
    if (!/^https:\/\//.test(url)) return;
    if (newTab) {
      await api.runtime.sendMessage({ type: 'banto:openTab', url });
      return;
    }
    if (pageKey(url) === pageKey(location.href)) {
      revealAnchors(anchors);
      return;
    }
    const sameOrigin = new URL(url).origin === location.origin;
    if (sameOrigin && anchors?.length) {
      sessionStorage.setItem(PENDING_KEY, JSON.stringify({ anchors, ts: Date.now() }));
    }
    location.assign(url);
    // The consoles are SPAs and sometimes only update the route; reveal
    // anyway in case no reload happens.
    if (sameOrigin && anchors?.length) setTimeout(() => revealAnchors(anchors), 1200);
  }

  // ── Learning navigation links ─────────────────────────────────────────
  function ids() {
    const p = location.pathname;
    return {
      app: (STORE === 'play' ? p.match(/\/app\/(\d+)/) : p.match(/\/apps\/(\d+)/))?.[1] ?? null,
    };
  }

  function templateFor(href) {
    let u;
    try {
      u = new URL(href, location.href);
    } catch {
      return null;
    }
    if (u.origin !== location.origin) return null;
    const cur = ids();
    let p = u.pathname;
    if (STORE === 'play') {
      if (!p.startsWith('/console/')) return null;
      const app = p.match(/\/app\/(\d+)/)?.[1];
      if (app && app !== cur.app) return null; // link to another app (app list etc.)
      p = p
        .replace(/\/u\/\d+\//, '/u/{u}/')
        .replace(/\/developers\/\d+/, '/developers/{dev}')
        .replace(/\/app\/\d+/, '/app/{app}');
    } else {
      const app = p.match(/\/apps\/(\d+)/)?.[1];
      if (app && app !== cur.app) return null;
      p = p.replace(/\/apps\/\d+/, '/apps/{app}');
    }
    const residualIds = /\/\d{5,}(\/|$)/.test(p);
    return { template: u.origin + p.replace(/\/+$/, ''), appScoped: residualIds ? cur.app : null };
  }

  const ASC_AREAS = /^\/(apps|access|business|analytics|trends|itc|account)(\/|$)/;
  let learnTimer = 0;
  async function learnLinks() {
    const found = {};
    for (const a of document.querySelectorAll('a[href]')) {
      if (inOverlay(a)) continue;
      const label = textOf(a).replace(/\s+/g, ' ');
      if (label.length < 2 || label.length > 60 || /^[\d\s.,:%/+-]+$/.test(label)) continue;
      const t = templateFor(a.getAttribute('href'));
      if (!t) continue;
      // ASC/Apple Developer: keep app pages and account areas; skip help/legal links.
      if (STORE === 'asc' && !ASC_AREAS.test(new URL(t.template).pathname)) continue;
      found[t.template] = { label, ts: Date.now(), ...(t.appScoped ? { app: t.appScoped } : {}) };
    }
    if (!Object.keys(found).length) return;
    const key = 'learned_' + STORE;
    const stored = (await api.storage.local.get(key))[key] || {};
    Object.assign(stored, found);
    const entries = Object.entries(stored);
    if (entries.length > 800) {
      entries.sort((a, b) => b[1].ts - a[1].ts);
      entries.length = 800;
    }
    await api.storage.local.set({ [key]: Object.fromEntries(entries) });
  }

  const scheduleLearn = () => {
    clearTimeout(learnTimer);
    learnTimer = setTimeout(() => learnLinks().catch(() => {}), 1500);
  };

  // ── Overlay ───────────────────────────────────────────────────────────
  let overlay = null;
  let shown = false;
  let lastFocus = null;

  function ensureOverlay() {
    if (overlay) return overlay;
    overlay = document.createElement('iframe');
    overlay.src = api.runtime.getURL('index.html?mode=overlay&url=' + encodeURIComponent(location.href));
    overlay.setAttribute('allowtransparency', 'true');
    overlay.setAttribute('aria-label', 'Banto command palette');
    Object.assign(overlay.style, {
      position: 'fixed',
      inset: '0',
      width: '100vw',
      height: '100vh',
      border: '0',
      margin: '0',
      padding: '0',
      zIndex: '2147483647',
      background: 'transparent',
      colorScheme: 'normal',
      visibility: 'hidden',
      pointerEvents: 'none',
    });
    document.documentElement.appendChild(overlay);
    return overlay;
  }

  function show() {
    lastFocus = document.activeElement;
    const fresh = !overlay;
    ensureOverlay();
    overlay.style.visibility = 'visible';
    overlay.style.pointerEvents = 'auto';
    shown = true;
    overlay.focus();
    if (!fresh) post({ banto: 'show', url: location.href });
  }

  function hide() {
    if (!overlay) return;
    overlay.style.visibility = 'hidden';
    overlay.style.pointerEvents = 'none';
    shown = false;
    // Pull focus out of the hidden iframe, or the next double-Shift would
    // go to the iframe instead of the page.
    overlay.blur();
    if (lastFocus && lastFocus !== document.body && lastFocus.isConnected && lastFocus.focus) {
      lastFocus.focus({ preventScroll: true });
    } else {
      if (document.activeElement === overlay) document.activeElement.blur();
      window.focus();
    }
  }

  const toggle = () => (shown ? hide() : show());

  function post(msg) {
    overlay?.contentWindow?.postMessage(msg, EXT_ORIGIN);
  }

  // Requests from the palette iframe.
  window.addEventListener('message', async (ev) => {
    if (!overlay || ev.source !== overlay.contentWindow || ev.origin !== EXT_ORIGIN) return;
    const m = ev.data;
    if (!m || m.banto !== 'req') return;
    let result = null;
    try {
      switch (m.type) {
        case 'index':
          result = buildIndex();
          break;
        case 'reveal':
          hide();
          result = revealById(m.payload.id);
          break;
        case 'open':
          hide();
          await open(m.payload.url, m.payload.anchors, m.payload.newTab);
          break;
        case 'close':
          hide();
          break;
        case 'url':
          result = location.href;
          break;
      }
    } catch (e) {
      result = { error: String(e) };
    }
    post({ banto: 'res', id: m.id, result });
  });

  api.runtime.onMessage.addListener((msg) => {
    if (msg?.type === 'banto:toggle') toggle();
  });

  // Double-Shift, like IntelliJ's Search Everywhere.
  let lastShift = 0;
  window.addEventListener(
    'keydown',
    (e) => {
      if (e.key !== 'Shift') {
        lastShift = 0;
        return;
      }
      if (e.repeat) return;
      const now = Date.now();
      if (now - lastShift < 350) {
        lastShift = 0;
        toggle();
      } else {
        lastShift = now;
      }
    },
    true,
  );

  // ── Start ─────────────────────────────────────────────────────────────
  consumePending();
  scheduleLearn();
  new MutationObserver(scheduleLearn).observe(document.body, { childList: true, subtree: true });
  // SPA route changes.
  let lastUrl = location.href;
  setInterval(() => {
    if (location.href !== lastUrl) {
      lastUrl = location.href;
      scheduleLearn();
    }
  }, 1000);
})();
