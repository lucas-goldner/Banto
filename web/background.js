// Banto service worker: routes the toolbar button, the keyboard command
// and the in-page double-Shift to the palette overlay.
const api = globalThis.browser ?? globalThis.chrome;

const CONSOLE_URL = /^https:\/\/(play\.google\.com\/console|appstoreconnect\.apple\.com|developer\.apple\.com\/account)/;

async function togglePalette(tab) {
  if (!tab?.id) return;
  if (!CONSOLE_URL.test(tab.url ?? '')) {
    // Not on a console: open Banto as a tab; picking a result opens the console.
    await api.tabs.create({ url: api.runtime.getURL('index.html?mode=tab'), index: tab.index + 1 });
    return;
  }
  try {
    await api.tabs.sendMessage(tab.id, { type: 'banto:toggle' });
  } catch {
    // Tab was open before Banto was installed/updated: inject, then retry.
    await api.scripting.executeScript({ target: { tabId: tab.id }, files: ['content.js'] });
    await api.tabs.sendMessage(tab.id, { type: 'banto:toggle' });
  }
}

api.action.onClicked.addListener((tab) => togglePalette(tab));

api.commands.onCommand.addListener(async (command, tab) => {
  if (command !== 'toggle-palette') return;
  tab ??= (await api.tabs.query({ active: true, currentWindow: true }))[0];
  await togglePalette(tab);
});

api.runtime.onMessage.addListener((msg, sender, sendResponse) => {
  if (msg?.type === 'banto:openTab' && typeof msg.url === 'string' && /^https:\/\//.test(msg.url)) {
    api.tabs
      .create({ url: msg.url, index: (sender.tab?.index ?? 0) + 1, openerTabId: sender.tab?.id })
      .then(() => sendResponse({ ok: true }));
    return true;
  }
  return false;
});
