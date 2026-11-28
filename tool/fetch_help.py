#!/usr/bin/env python3
"""Collects official help & documentation links for Banto's search index.

Sources (all public, English + Japanese titles):
  • Google Play Console Help  — support.google.com/googleplay/android-developer
  • App Store Connect Help     — developer.apple.com/help/app-store-connect
  • Apple Developer Account Help — developer.apple.com/help/account
  • App Store Review Guidelines — developer.apple.com/app-store/review/guidelines

Writes lib/src/catalog/help_catalog.g.dart. Re-run to refresh:

    python3 tool/fetch_help.py
"""
from __future__ import annotations

import html
import json
import re
import sys
import time
import urllib.request
from collections import OrderedDict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "lib/src/catalog/help_catalog.g.dart"
UA = "Mozilla/5.0 (compatible; banto-help-indexer/1.0)"


def get(url: str, tries: int = 4) -> str:
    for i in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept-Language": "en"})
            with urllib.request.urlopen(req, timeout=30) as r:
                return r.read().decode("utf-8", "replace")
        except Exception as e:  # noqa: BLE001
            if i == tries - 1:
                print(f"  ! {url}: {e}", file=sys.stderr)
                return ""
            time.sleep(1.5 * (i + 1))
    return ""


def clean(s: str) -> str:
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", "", s))).strip()


# ── Google Play Console Help ─────────────────────────────────────────────
GP = "https://support.google.com"
GP_BASE = "/googleplay/android-developer"
GP_LINK = re.compile(
    r'href="(' + GP_BASE + r'/(answer|topic)/(\d+))[^"]*"[^>]*>(.*?)</a>', re.S)


def gp_crawl(lang: str) -> tuple[dict[str, tuple[str, str]], dict[str, str]]:
    """Returns ({answer_id: (title, topic_title)}, {topic_id: topic_title})."""
    answers: dict[str, tuple[str, str]] = OrderedDict()
    topics: dict[str, str] = {}
    home = get(f"{GP}{GP_BASE}/?hl={lang}")
    queue: list[str] = []
    for path, kind, ident, text in GP_LINK.findall(home):
        t = clean(text)
        if kind == "topic" and ident not in topics:
            topics[ident] = t
            queue.append(ident)
        elif kind == "answer" and t and ident not in answers:
            answers[ident] = (t, "")
    seen = set()
    while queue:
        batch = [t for t in queue if t not in seen]
        queue = []
        if not batch:
            break
        seen.update(batch)
        with ThreadPoolExecutor(6) as pool:
            pages = list(pool.map(lambda t: (t, get(f"{GP}{GP_BASE}/topic/{t}?hl={lang}")), batch))
        for tid, page in pages:
            m = re.search(r"<title>(.*?)</title>", page, re.S)
            ttitle = clean(m.group(1)).rsplit(" - ", 1)[0] if m else topics.get(tid, "")
            if ttitle:
                topics[tid] = ttitle
            for path, kind, ident, text in GP_LINK.findall(page):
                t = clean(text)
                if not t:
                    continue
                if kind == "topic" and ident not in topics:
                    topics[ident] = t
                    queue.append(ident)
                elif kind == "topic" and ident not in seen:
                    queue.append(ident)
                elif kind == "answer":
                    prev = answers.get(ident)
                    if prev is None or not prev[1]:
                        answers[ident] = (t, ttitle)
        print(f"  play[{lang}]: {len(topics)} topics, {len(answers)} articles", file=sys.stderr)
    return answers, topics


# ── Apple help sites (shared layout) ─────────────────────────────────────
APPLE = "https://developer.apple.com"
APPLE_ITEM = re.compile(
    r'<a href="(/(?:jp/)?help/[a-z-]+/[^"#]+)">\s*'
    r'<div class="form-dropdown-option-title">(.*?)</div>\s*'
    r'<div class="form-dropdown-option-text">(.*?)</div>', re.S)


def apple_help(slug: str) -> list[dict]:
    en = APPLE_ITEM.findall(get(f"{APPLE}/help/{slug}/"))
    ja = {p.removeprefix("/jp"): (clean(t), clean(s))
          for p, t, s in APPLE_ITEM.findall(get(f"{APPLE}/jp/help/{slug}/"))}
    out, seen = [], set()
    for path, title, section in en:
        if path in seen:
            continue
        seen.add(path)
        jt, js = ja.get(path, (clean(title), clean(section)))
        out.append({
            "id": path.removeprefix(f"/help/{slug}/").replace("/", "."),
            "title": clean(title), "titleJa": jt,
            "section": clean(section), "sectionJa": js,
            "url": APPLE + path, "urlJa": APPLE + "/jp" + path,
        })
    print(f"  apple {slug}: {len(out)} articles", file=sys.stderr)
    return out


# ── App Store Review Guidelines ──────────────────────────────────────────
# Every numbered rule carries data-sidenav="5.1.1 Data Collection and Storage"
# plus an anchor <span id="5.1.1">.
GUIDE_ITEM = re.compile(r'data-sidenav="([^"]+)"(?:\s+id="([^"]+)")?')


def guidelines() -> list[dict]:
    elem_ids: dict[str, str] = {}

    def parse(url: str, remember_ids: bool = False) -> "OrderedDict[str, str]":
        out: "OrderedDict[str, str]" = OrderedDict()
        for raw, elem_id in GUIDE_ITEM.findall(get(url)):
            text = clean(raw)
            m = re.match(r"^(\d+(?:\.\d+)*)\.?\s+(.+)$", text)
            # Lettered sub-rules ("3.1.3(a) Reader Apps") are keyed by their prefix.
            m2 = re.match(r"^(\d+(?:\.\d+)*\([a-z]\))", text)
            key = m.group(1) if m else m2.group(1) if m2 else text
            out.setdefault(key, text)
            if remember_ids and elem_id:
                elem_ids.setdefault(key, elem_id)
        return out

    en = parse(f"{APPLE}/app-store/review/guidelines/", remember_ids=True)
    ja = parse(f"{APPLE}/jp/app-store/review/guidelines/")
    items = []
    for key, title in en.items():
        numbered = re.match(r"^\d+(\.\d+)*$", key) is not None
        anchor = key if numbered else elem_ids.get(key, "")
        top = re.match(r"^\d+", key).group(0) if re.match(r"^\d+", key) else ""
        items.append({
            "id": key,
            "title": title,
            "titleJa": ja.get(key, title),
            "section": "App Review Guidelines" + (f" § {top}" if top else ""),
            "sectionJa": "App Review ガイドライン" + (f" § {top}" if top else ""),
            "url": f"{APPLE}/app-store/review/guidelines/" + (f"#{anchor}" if anchor else ""),
            "urlJa": f"{APPLE}/jp/app-store/review/guidelines/" + (f"#{anchor}" if anchor else ""),
        })
    print(f"  guidelines: {len(items)} sections", file=sys.stderr)
    return items


# ── Dart output ──────────────────────────────────────────────────────────
def dq(s: str) -> str:
    return json.dumps(s, ensure_ascii=False).replace("$", "\\$")


def main() -> None:
    print("Google Play Console Help…", file=sys.stderr)
    gp_en, _ = gp_crawl("en")
    gp_ja, _ = gp_crawl("ja")

    play = []
    for aid, (title, section) in gp_en.items():
        jt, js = gp_ja.get(aid, (title, section))
        play.append({
            "id": aid, "title": title, "titleJa": jt or title,
            "section": section or "Play Console Help", "sectionJa": js or section or "Play Console ヘルプ",
            "url": f"{GP}{GP_BASE}/answer/{aid}?hl=en", "urlJa": f"{GP}{GP_BASE}/answer/{aid}?hl=ja",
        })

    print("Apple help…", file=sys.stderr)
    asc = apple_help("app-store-connect")
    account = apple_help("account")
    guide = guidelines()

    lines = [
        "// GENERATED by tool/fetch_help.py — do not edit by hand.",
        f"// {len(play)} Play Console Help articles, {len(asc)} App Store Connect Help articles,",
        f"// {len(account)} Apple Developer Account Help articles, {len(guide)} App Review Guideline sections.",
        "// ignore_for_file: lines_longer_than_80_chars",
        "",
        "import '../models.dart';",
        "",
        "Entry _h(String id, Store store, EntryKind kind, String title, String titleJa, String section,",
        "        String sectionJa, String url, String urlJa) =>",
        "    Entry(",
        "      id: id, store: store, kind: kind, source: EntrySource.help,",
        "      title: title, titleJa: titleJa, section: section, sectionJa: sectionJa,",
        "      url: url, urlJa: urlJa,",
        "    );",
        "",
        "final List<Entry> helpCatalog = [",
    ]

    def emit(prefix: str, store: str, kind: str, items: list[dict], sec_prefix: str, sec_prefix_ja: str) -> None:
        for it in items:
            def join(a: str, b: str) -> str:
                return b if not a else a if (not b or b == a or b.startswith(a)) else f"{a} › {b}"
            sec = join(sec_prefix, it["section"])
            sec_ja = join(sec_prefix_ja, it["sectionJa"])
            lines.append(
                f"  _h({dq(prefix + it['id'])}, Store.{store}, EntryKind.{kind}, {dq(it['title'])}, "
                f"{dq(it['titleJa'])}, {dq(sec)}, {dq(sec_ja)}, {dq(it['url'])}, {dq(it['urlJa'])}),")

    emit("help.play.", "play", "help", play, "Play Console Help", "Play Console ヘルプ")
    emit("help.asc.", "asc", "help", asc, "App Store Connect Help", "App Store Connect ヘルプ")
    emit("help.account.", "asc", "help", account, "Apple Developer Account Help", "Apple Developer アカウントヘルプ")
    emit("guideline.", "asc", "guideline", guide, "", "")
    lines.append("];")
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"wrote {OUT.relative_to(ROOT)}", file=sys.stderr)


if __name__ == "__main__":
    main()
