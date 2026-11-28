/// Merges the built-in catalog, links learned from the consoles' own
/// navigation, and the items on the current page into one search index.
library;

import 'catalog/asc_catalog.dart';
import 'catalog/help_catalog.g.dart';
import 'catalog/play_catalog.dart';
import 'models.dart';
import 'page_context.dart';
import 'search.dart';

/// Console destinations (hand-written, keyword-mapped).
List<Entry> get consoleCatalog => [...playCatalog, ...ascCatalog];

/// Everything built in: console destinations + help & documentation.
List<Entry> get builtInCatalog => [...consoleCatalog, ...helpCatalog];

String _key(String s) => normalize(s).replaceAll(RegExp(r'[\s　]+'), '');

/// Builds the entry list for [ctx].
///
/// * A learned link whose label equals a catalog title (English or
///   Japanese) replaces that entry's URL: the console's real link wins over
///   Banto's best guess.
/// * Other learned links become their own entries, so every page Banto has
///   seen in the sidebar is reachable even if the catalog doesn't know it.
/// * Learned links tied to a different app are skipped.
List<Entry> buildEntries({
  required PageContext ctx,
  List<Entry>? catalog,
  List<LearnedLink> learned = const [],
  List<PageItem> pageItems = const [],
}) {
  final base = catalog ?? builtInCatalog;
  final byTitle = <String, int>{};
  final knownUrls = <String>{};
  final out = <Entry>[];

  for (final e in base) {
    final i = out.length;
    out.add(e);
    if (e.source != EntrySource.catalog) continue; // learned links only match console pages
    byTitle.putIfAbsent('${e.store?.name}|${_key(e.title)}', () => i);
    byTitle.putIfAbsent('${e.store?.name}|${_key(e.titleJa)}', () => i);
    knownUrls.add('${e.store?.name}|${e.url}');
  }

  final seenLearned = <String>{};
  for (final l in learned) {
    if (l.appId != null && l.appId != ctx.appId) continue;
    final k = '${l.store.name}|${_key(l.label)}';
    final idx = byTitle[k];
    if (idx != null) {
      final e = out[idx];
      // Only page-level entries take the learned URL; entries with anchors
      // point into a page and share their URL with siblings.
      if (e.anchors.isEmpty && e.source == EntrySource.catalog) {
        out[idx] = e.copyWith(url: l.template);
      }
      continue;
    }
    if (knownUrls.contains('${l.store.name}|${l.template}')) continue;
    if (!seenLearned.add(k)) continue;
    out.add(Entry(
      id: 'learned.${l.store.name}.${l.template.hashCode}',
      store: l.store,
      title: l.label,
      titleJa: l.label,
      section: 'Seen in ${l.store.label}',
      sectionJa: '${l.store.label} で検出',
      url: l.template,
      source: EntrySource.learned,
    ));
  }

  for (final p in pageItems) {
    out.add(Entry(
      id: 'page.${p.id}',
      store: ctx.store,
      title: p.text,
      titleJa: p.text,
      section: 'On this page · ${p.kind}',
      sectionJa: 'このページ · ${p.kind}',
      url: ctx.url,
      keywords: [p.kind],
      source: EntrySource.page,
      pageItemId: p.id,
    ));
  }
  return out;
}
