// End-to-end smoke test: loads dist/chrome into Chromium, serves mock
// Play Console / App Store Connect pages on the real hostnames (so the
// content script runs), opens the palette with double-Shift, searches,
// and checks navigation + highlight. Screenshots go to tool/e2e/out/.
//
//   node tool/e2e/smoke.mjs
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const ext = path.join(root, 'dist/chrome');
const out = path.join(root, 'tool/e2e/out');
fs.mkdirSync(out, { recursive: true });

const page = (title, accent, nav, body) => `<!doctype html><html><head><meta charset="utf-8"><title>${title}</title>
<style>body{margin:0;font-family:system-ui;display:flex;color:#202124}nav{width:240px;padding:16px;border-right:1px solid #ddd;height:100vh;box-sizing:border-box}
nav a{display:block;padding:6px 8px;color:#333;text-decoration:none;border-radius:4px}main{padding:24px 40px;flex:1}
header{height:48px;background:${accent};margin:-24px -40px 24px;}section{margin:0 0 420px}</style></head>
<body><nav>${nav}</nav><main><header></header>${body}</main></body></html>`;

const P = 'https://play.google.com/console/u/0/developers/111/app/222';
const playNav = [
  ['Dashboard', '/app-dashboard'], ['Statistics', '/statistics'], ['Publishing overview', '/publishing'],
  ['Production', '/tracks/production'], ['App content', '/app-content/overview'], ['Default store listing', '/store-listings/default/edit'],
  ['Mystery new page', '/mystery-new-page'],
].map(([t, h]) => `<a href="${P}${h}">${t}</a>`).join('');
const playBody = (h1) => `<h1>${h1}</h1><section><h2>Privacy policy</h2><button>Start</button></section>
<section><h2>Ads</h2></section><section><h2>Content ratings</h2></section><section><h2>Data safety</h2><label>Delete account URL</label></section>`;

const A = 'https://appstoreconnect.apple.com/apps/333';
const ascNav = [['App Information', '/distribution/info'], ['Pricing and Availability', '/distribution/pricing'], ['App Privacy', '/distribution/privacy']]
  .map(([t, h]) => `<a href="${A}${h}">${t}</a>`).join('');
const ascBody = `<h1>App Information</h1><section><h2>Localizable Information</h2></section><section><h2>General Information</h2></section><section><h2>Age Rating</h2><button>Edit</button></section>`;

const userData = fs.mkdtempSync(path.join(os.tmpdir(), 'banto-e2e-'));
const ctx = await chromium.launchPersistentContext(userData, {
  headless: true,
  channel: 'chromium', // full Chromium: the headless shell can't load extensions
  viewport: { width: 1280, height: 800 },
  deviceScaleFactor: 1,
  args: [`--disable-extensions-except=${ext}`, `--load-extension=${ext}`],
});

const extFiles = new Set();
ctx.on('request', (r) => r.url().startsWith('chrome-extension://') && extFiles.add(new URL(r.url()).pathname));
const errors = [];

await ctx.route('https://play.google.com/console/**', (route) =>
  route.fulfill({ contentType: 'text/html', body: page('Play Console', '#fff', playNav, playBody(new URL(route.request().url()).pathname.split('/').pop())) }));
await ctx.route('https://appstoreconnect.apple.com/**', (route) =>
  route.fulfill({ contentType: 'text/html', body: page('App Store Connect', '#f5f5f7', ascNav, ascBody) }));

const tab = await ctx.newPage();
tab.on('pageerror', (e) => errors.push('page: ' + e.message));
tab.on('console', (m) => m.type() === 'error' && errors.push('console: ' + m.text()));

const openPalette = async () => {
  await tab.keyboard.press('Shift');
  await tab.keyboard.press('Shift');
  const frame = await tab.waitForSelector('iframe[aria-label="Banto command palette"]', { state: 'attached' });
  const f = await frame.contentFrame();
  f.on?.('console', () => {});
  await f.waitForSelector('flt-glass-pane, flutter-view', { timeout: 15000 });
  await tab.waitForTimeout(1500);
  return f;
};

const check = (cond, msg) => {
  console.log(`${cond ? '✓' : '✗'} ${msg}`);
  if (!cond) process.exitCode = 1;
};

// ── Play Console ─────────────────────────────────────────────────────
await tab.goto(`${P}/app-dashboard`);
await tab.waitForTimeout(2500); // let content.js learn sidebar links
await openPalette();
await tab.screenshot({ path: `${out}/play-empty.png` });

await tab.keyboard.type('data safety');
await tab.waitForTimeout(500);
await tab.screenshot({ path: `${out}/play-search.png` });
await tab.keyboard.press('Tab'); // → This page
await tab.keyboard.press('Tab'); // → Play Console
await tab.keyboard.press('Tab'); // → App Store Connect
await tab.keyboard.press('Tab'); // → Help & docs
await tab.waitForTimeout(400);
await tab.screenshot({ path: `${out}/play-help-filter.png` });
await tab.keyboard.press('Tab'); // → All
await tab.waitForTimeout(200);
await tab.keyboard.press('Enter');
await tab.waitForURL(/data-privacy-security/, { timeout: 10000 });
check(tab.url() === `${P}/app-content/data-privacy-security`, `Play: "data safety" → ${tab.url()}`);
await tab.waitForTimeout(1200);
await tab.screenshot({ path: `${out}/play-highlight.png` });

// In-page setting with anchor on the same page: should scroll, not navigate.
await openPalette();
await tab.keyboard.type('account deletion');
await tab.waitForTimeout(400);
await tab.keyboard.press('Enter');
await tab.waitForTimeout(1500);
const y = await tab.evaluate(() => window.scrollY);
check(y > 200, `Play: "account deletion" scrolled within the page (scrollY=${y})`);

// Learned sidebar link shows up and is navigable.
await openPalette();
await tab.keyboard.type('mystery new');
await tab.waitForTimeout(500);
await tab.screenshot({ path: `${out}/play-learned.png` });
await tab.keyboard.press('Enter');
await tab.waitForURL(/mystery-new-page/, { timeout: 10000 }).catch(() => {});
check(tab.url().endsWith('/mystery-new-page'), `Play: learned sidebar link → ${tab.url()}`);

// ── App Store Connect ────────────────────────────────────────────────
await tab.goto(`${A}/distribution/info`);
await tab.waitForTimeout(1500);
await openPalette();
await tab.keyboard.type('年齢制限');
await tab.waitForTimeout(500);
await tab.screenshot({ path: `${out}/asc-search.png` });
await tab.keyboard.press('Enter');
await tab.waitForTimeout(1500);
const ay = await tab.evaluate(() => window.scrollY);
check(ay > 200, `ASC: "年齢制限" scrolled to Age Rating (scrollY=${ay})`);
await tab.screenshot({ path: `${out}/asc-highlight.png` });

await openPalette();
await tab.keyboard.type('phased');
await tab.waitForTimeout(400);
await tab.keyboard.press('Enter');
await tab.waitForURL(/version\/inflight/, { timeout: 10000 }).catch(() => {});
check(tab.url() === `${A}/distribution/ios/version/inflight`, `ASC: "phased" → ${tab.url()}`);

// Mixed result kinds (pages, settings, help, guidelines) side by side.
await openPalette();
await tab.keyboard.type('privacy');
await tab.waitForTimeout(500);
await tab.screenshot({ path: `${out}/asc-mixed.png` });
await tab.keyboard.press('Escape');
await tab.waitForTimeout(300);

// Escape closes.
await tab.goto(`${A}/distribution/info`);
await tab.waitForTimeout(1000);
await openPalette();
await tab.keyboard.press('Escape');
await tab.waitForTimeout(300);
const vis = await tab.$eval('iframe[aria-label="Banto command palette"]', (f) => f.style.visibility);
check(vis === 'hidden', 'Escape hides the overlay');

check(errors.length === 0, `no page errors${errors.length ? ': ' + errors.join(' | ') : ''}`);
fs.writeFileSync(`${out}/loaded-files.txt`, [...extFiles].sort().join('\n'));
await ctx.close();
