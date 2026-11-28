# Banto（番頭）

*Your head clerk for Play Console & App Store Connect.*

Search any setting and jump straight to it, like Search Everywhere in your IDE.
Google Play Console と App Store Connect の設定項目をフリーワードで検索して、すぐにその画面へ。

A 番頭 (*banto*) was the head clerk of an Edo-period merchant house, who ran the
shop and its books for the owner. Banto does the same for your store consoles.
The command palette is its first job; more tools can follow.

---

## Quick setup (2 minutes, no Flutter needed)

1. **Download** `banto-chrome-<version>.zip` from the
   [latest release](https://github.com/lucas-goldner/banto/releases/latest).
2. **Unzip** it into a folder you'll keep (Chrome loads the extension from there).
3. Open **`chrome://extensions`** and turn on **Developer mode** (top right).
4. Click **Load unpacked** and choose the unzipped folder.
5. **Reload** any open Play Console / App Store Connect tabs.
6. Press **Shift twice** (or **⌘⇧K** / **Ctrl+Shift+K**) and start typing,
   e.g. `data safety`, `署名鍵`, `age rating`.

Works in Chrome and other Chromium browsers (Edge, Brave, Arc).

**Updating:** download the new zip, replace the folder's contents, then click
↻ on Banto's card in `chrome://extensions` and reload your console tabs.

---

## What it does

- **Command palette inside the console.** Press **Shift twice** (like IntelliJ),
  **⌘⇧K / Ctrl+Shift+K**, or click the toolbar icon.
- **Jump to any page or setting.** 237 destinations (120 Play Console, 117 App Store Connect and Apple Developer),
  each with English and Japanese
  titles plus synonyms and jargon (`sha-1`, `iarc`, `p8`, `rtdn`, `段階的リリース`,
  `署名鍵`, `年齢制限`…).
- **Official help & documentation built in.** 720 articles, each with
  English and Japanese titles and URLs: Google Play Console Help (340), App
  Store Connect Help (263), Apple Developer Account Help (94) and the App
  Store Review Guidelines (50 numbered rules, such as `5.1.1`). Help opens in
  a new tab, in Japanese when your browser is set to Japanese.
- **Settings inside a page.** Entries such as *Age Rating*, *Phased Release* or
  *Account deletion* open the right page, then scroll to the setting and
  highlight it.
- **Learns the console's real links.** Banto remembers every navigation link it
  sees in the consoles. Pages missing from the catalog still become searchable,
  and a learned link replaces Banto's guessed URL for the same title, so the
  catalog fixes itself when Google or Apple move routes.
- **"This page" search.** Headings, tabs, labels and buttons on the open page
  are searchable too, and picking one scrolls there.
- **Looks like the site it's on.** Google-style (Roboto, Google blue, flat
  cards) on Play Console; Apple-style (Inter, Spotlight-like blue selection,
  soft corners) on App Store Connect; Banto's own indigo-and-washi look
  elsewhere. Each has light and dark variants that follow the OS setting.
- **Search tuned for mixed Japanese and English.** Katakana and hiragana,
  full-width and half-width characters, and spacing all match each other
  (`データセーフティ` = `データ セーフティ`). Also matches word starts, acronyms
  and typos (`dta sfty`).

### Result types

Each result has a type icon on a tile tinted by store (**green = Play**,
**blue = Apple**), the store name before its breadcrumb, and a type label on
the right:

| Icon | Label | What it is | Opens |
| --- | --- | --- | --- |
| 📄 page | **Page** | A console page | Same tab |
| 🎚 sliders | **Setting** | A setting inside a console page | Same tab, then scrolls to it and highlights it |
| 🧭 compass | **Seen page** | A console page Banto learned from the sidebar | Same tab |
| H / tab / button… | **On page** | An element on the page that's open now | Scrolls to it |
| ? circle | **Help** | Play Console / App Store Connect / Apple Account help article | New tab ↗ |
| 📖 book | **Guideline** | App Store Review Guidelines section | New tab ↗ |

"pick app" means the destination needs an app selected; Banto opens the app
list instead. ↗ means the result leaves the current console. Type `help`,
`guideline` or `ヘルプ` together with a query to narrow by type, or press
`Tab` until the **Help & docs** filter is selected.

| Key | Action |
| --- | --- |
| `↑` `↓` / `Ctrl+N` `Ctrl+P` | Move selection |
| `↵` | Open (same tab) |
| `⌘/Ctrl + ↵` | Open in a new tab |
| `Tab` / `Shift+Tab` | Cycle filter: All · This page · Play Console · App Store Connect · Help & docs |
| `Esc` | Close |

The UI uses only `package:flutter/widgets.dart`: no Material or Cupertino, so
each console's look is drawn by hand. Icons are painted with `CustomPainter`.

## Build from source

```bash
./tool/build_chrome.sh
```

Then load `dist/chrome` as in Quick setup, steps 3–5. The script also writes
`dist/banto-chrome-<version>.zip`, the file that gets published.

Requires Flutter 3.47 or newer (tested with 3.47.0 and 3.50.1).

Safari support is planned. The extension code already uses `browser ?? chrome`
APIs, so it will mostly mean running `xcrun safari-web-extension-converter`
on a Safari build that keeps the non-Chromium CanvasKit.

## Releases

`.github/workflows/release.yml` builds and publishes the extension
automatically:

| You push | CI does |
| --- | --- |
| a `release/**` branch (e.g. `release/1.0`) | analyze, test, build, and refresh the pre-release **`release-1.0-latest`** with the zip |
| a tag `v*` (e.g. `v1.0.0`) | the same checks, then publishes the official release **Banto 1.0.0** with the zip (the tag must match `version` in `web/manifest.json`) |

To cut a new version:

1. Bump `version` in `web/manifest.json` and `pubspec.yaml`.
2. Push the release branch, then tag it:

```bash
git checkout -b release/1.1 && git push -u origin release/1.1
```

```bash
git tag v1.1.0 && git push origin v1.1.0
```

## How it works

```
console page ──content.js──▶ iframe (index.html, Flutter) ◀── bridge.js ── Dart (lib/)
     ▲  indexes page, learns links, reveals anchors      postMessage RPC
     └─ background.js: toolbar click / ⌘⇧K → toggle; opens new tabs
```

| Path | Role |
| --- | --- |
| `lib/src/catalog/` | Keyword-mapped destinations for Play (`play_catalog.dart`) and ASC/Apple Developer (`asc_catalog.dart`); generated help index (`help_catalog.g.dart`) |
| `tool/fetch_help.py` | Crawls the public help centers and review guidelines (EN + JA) into `help_catalog.g.dart` |
| `lib/src/search.dart` | Scoring: exact > prefix > word-start > substring > compact > acronym > fuzzy, with JP/EN normalization |
| `lib/src/page_context.dart` | Reads developer/app ids from the tab URL and fills in URL templates |
| `lib/src/index_builder.dart` | Merges catalog, learned links and page items |
| `lib/src/palette.dart`, `theme.dart`, `icons.dart` | Custom UI (widgets only) |
| `web/content.js` | Overlay, page index, highlight, link learning, double-Shift |
| `web/bridge.js` | The `window.banto` API the Dart code calls |
| `web/background.js` | Toolbar/shortcut routing, new-tab opening |

### Adding or fixing destinations

Add an entry to the relevant catalog:

```dart
_p('data-safety', 'Data safety', 'データ セーフティ', _content, '$_app/app-content/data-privacy-security',
    kw: ['privacy label', 'data collection', 'データ収集'],
    anchors: []),          // text to scroll to after the page loads; empty = page itself
```

URL placeholders: `{u}` (Google account index), `{dev}` (Play developer id) and
`{app}` (Play app id, or the app's Apple ID on ASC). Entries that need an app
open the app list when no app is selected.

The help links are real, collected from the public help sites. The console
catalog URLs were checked against the live consoles in November 2026, but
Google and Apple move routes. When one goes stale, browsing to that page once
through the sidebar teaches Banto the real link. Please fix the catalog entry
too.

### Refreshing the help index

```bash
python3 tool/fetch_help.py
```

This crawls the Play Console Help topic tree, the App Store Connect and Apple
Account help tables of contents, and the review guidelines, then rewrites
`lib/src/catalog/help_catalog.g.dart`. Run it whenever Google or Apple
reorganize their docs.

## Development

```bash
flutter test                 # unit + widget tests (search ranking, URL resolution, palette keyboard flow)
flutter run -d chrome        # palette UI with mock data (no extension APIs)
./tool/build_chrome.sh       # build the extension into dist/chrome
node tool/e2e/smoke.mjs      # load dist/chrome in Chromium against mock console pages
```

`tool/e2e/smoke.mjs` serves fake Play Console and App Store Connect pages on the
real hostnames, so the content script runs. It drives the palette with the
keyboard and checks navigation, in-page highlight, learned links and Escape.
Screenshots go to `tool/e2e/out/`.

## Privacy

Banto has no server and sends nothing anywhere. It reads only the console pages
listed in `host_permissions` and stores learned links in `chrome.storage.local`
on your machine. The one network fetch is Flutter's fallback font for Japanese
text (Noto Sans JP from `fonts.gstatic.com`), loaded when Japanese characters
are first drawn.

## Fonts

Inter (SIL OFL 1.1) and Roboto (SIL OFL 1.1) are bundled in `assets/fonts/`
with their licenses.

---

Banto isn't affiliated with Google or Apple. Google Play and App Store Connect
are trademarks of their owners.
