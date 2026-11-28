// Runs inside the Banto palette page (index.html). Exposes `window.banto`,
// the only API the Flutter code talks to. Every method returns a Promise of
// a JSON string (or nothing) to keep the Dart interop trivial.
//
// Modes:
//   overlay – iframe inside a console page; talks to content.js via postMessage
//   tab     – opened as an extension tab from a non-console page
//   dev     – plain `flutter run -d chrome` without extension APIs (mock data)
(() => {
  const api = globalThis.browser ?? globalThis.chrome;
  const hasExt = !!api?.runtime?.id;
  const params = new URLSearchParams(location.search);
  const mode = hasExt ? (params.get('mode') === 'overlay' ? 'overlay' : 'tab') : 'dev';

  let pageUrl = params.get('url') || '';
  const parentOrigin = (() => {
    try {
      return new URL(pageUrl).origin;
    } catch {
      return '*';
    }
  })();

  // ── overlay ⇄ content script RPC ────────────────────────────────────
  let seq = 0;
  const waiting = new Map();
  const showListeners = [];

  window.addEventListener('message', (ev) => {
    if (mode !== 'overlay' || ev.source !== window.parent || ev.origin !== parentOrigin) return;
    const m = ev.data;
    if (m?.banto === 'res' && waiting.has(m.id)) {
      waiting.get(m.id)(m.result);
      waiting.delete(m.id);
    } else if (m?.banto === 'show') {
      pageUrl = m.url;
      showListeners.forEach((cb) => cb(pageUrl));
    }
  });

  function rpc(type, payload = {}, timeoutMs = 4000) {
    return new Promise((resolve) => {
      const id = ++seq;
      waiting.set(id, resolve);
      window.parent.postMessage({ banto: 'req', id, type, payload }, parentOrigin);
      setTimeout(() => {
        if (waiting.delete(id)) resolve(null);
      }, timeoutMs);
    });
  }

  // ── dev-mode mock (lets you iterate on the UI with `flutter run`) ────
  const mockItems = [
    { id: 'm1', text: 'Data safety', kind: 'heading' },
    { id: 'm2', text: 'Privacy policy', kind: 'heading' },
    { id: 'm3', text: 'Content ratings', kind: 'heading' },
    { id: 'm4', text: 'Target audience and content', kind: 'heading' },
    { id: 'm5', text: 'Start declaration', kind: 'button' },
  ];

  window.banto = {
    async init() {
      return JSON.stringify({ mode, url: pageUrl });
    },

    async pageIndex() {
      if (mode === 'overlay') return JSON.stringify((await rpc('index')) || []);
      if (mode === 'dev' && pageUrl) return JSON.stringify(mockItems);
      return '[]';
    },

    async learned() {
      if (!hasExt) return '{}';
      const got = await api.storage.local.get(['learned_play', 'learned_asc']);
      return JSON.stringify({ play: got.learned_play || {}, asc: got.learned_asc || {} });
    },

    async reveal(id) {
      if (mode === 'overlay') await rpc('reveal', { id });
    },

    async open(url, anchorsJson, newTab) {
      const anchors = JSON.parse(anchorsJson || '[]');
      if (mode === 'overlay') {
        await rpc('open', { url, anchors, newTab });
      } else if (mode === 'tab') {
        if (newTab) await api.tabs.create({ url });
        else location.assign(url);
      } else {
        console.log('[banto] open', url, anchors, newTab ? '(new tab)' : '');
      }
    },

    close() {
      if (mode === 'overlay') rpc('close');
      else if (mode === 'tab') window.close();
    },

    onShow(cb) {
      showListeners.push(cb);
    },
  };
})();
