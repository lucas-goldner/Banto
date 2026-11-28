/// IDE-style free-word search over [Entry]s, tuned for mixed English and
/// Japanese text.
library;

import 'dart:math' as math;

import 'models.dart';

final _sep = RegExp(r'[\s　・/\\\-_.,:;()（）「」『』【】›>|]+');

/// Lower-cases and folds width/kana so that `データ`, `でーた`, `ﾃﾞｰﾀ`-ish
/// input and full-width ASCII all compare equal. Keeps a 1:1 character
/// mapping with the input (except surrogate pairs) so match positions can be
/// used for highlighting.
String normalize(String s) {
  final out = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    var c = r;
    if (c >= 0xFF01 && c <= 0xFF5E) {
      c -= 0xFEE0; // full-width ASCII → ASCII
    } else if (c == 0x3000) {
      c = 0x20;
    } else if (c >= 0x30A1 && c <= 0x30F6) {
      c -= 0x60; // katakana → hiragana
    }
    out.writeCharCode(c);
  }
  return out.toString().toLowerCase();
}

String _compact(String normalized) => normalized.replaceAll(_sep, '');

bool _isSep(String ch) => _sep.hasMatch(ch);

String _acronym(String normalized) => normalized
    .split(_sep)
    .where((w) => w.isNotEmpty)
    .map((w) => w[0])
    .join();

/// Score of one normalized query token against one normalized field.
/// Returns null when it does not match.
double? scoreToken(String q, String t) {
  if (q.isEmpty || t.isEmpty) return null;
  if (t == q) return 100;
  if (t.startsWith(q)) return 92 - math.min(t.length - q.length, 30) * 0.2;
  final idx = t.indexOf(q);
  if (idx >= 0) {
    final wordStart = _isSep(t[idx - 1]);
    return (wordStart ? 82 : 66) - math.min(idx, 40) * 0.15;
  }
  final qc = _compact(q);
  final tc = _compact(t);
  if (qc.isEmpty) return null;
  if (tc.contains(qc)) return 62;
  if (qc.length >= 2 && _acronym(t).startsWith(qc)) return 58;
  return _fuzzy(qc, t);
}

/// Subsequence match with a bonus for consecutive characters. Rejects
/// matches that are spread too thin to be meaningful.
double? _fuzzy(String q, String t) {
  final minLen = q.codeUnits.any((c) => c > 0x7F) ? 2 : 3;
  if (q.length < minLen) return null;
  var ti = 0;
  var first = -1;
  var last = -1;
  var runs = 0;
  var prev = -2;
  for (var qi = 0; qi < q.length; qi++) {
    final found = t.indexOf(q[qi], ti);
    if (found < 0) return null;
    if (first < 0) first = found;
    if (found != prev + 1) runs++;
    prev = found;
    last = found;
    ti = found + 1;
  }
  final span = last - first + 1;
  if (span > q.length * 3 + 2) return null;
  // Typos stay inside one word: "dta" ≈ "data", but "data" ≉ "chilD sAfeTy stAndards".
  if (_sep.hasMatch(t.substring(first, last + 1))) return null;
  final density = q.length / span;
  return 20 + density * 20 - (runs - 1) * 3;
}

class _Field {
  const _Field(this.text, this.weight);
  final String text;
  final double weight;
}

class SearchResult {
  SearchResult(this.entry, this.score);
  final Entry entry;
  final double score;
}

/// Pre-normalized entry for fast repeated searching.
class IndexedEntry {
  IndexedEntry(this.entry)
      : _fields = [
          _Field(normalize(entry.title), 1.0),
          _Field(normalize(entry.titleJa), 1.0),
          for (final k in entry.keywords) _Field(normalize(k), 0.85),
          _Field(normalize(entry.section), 0.45),
          _Field(normalize(entry.sectionJa), 0.45),
          _Field(normalize(_pathOf(entry.url)), 0.3),
          _Field(_kindWords[entry.kind]!, 0.5),
        ];

  /// Lets people narrow by type: "help data safety", "ガイドライン 5.1.1".
  static final _kindWords = {
    EntryKind.consolePage: normalize('page ページ'),
    EntryKind.consoleSetting: normalize('setting 設定'),
    EntryKind.help: normalize('help docs documentation ヘルプ ドキュメント'),
    EntryKind.guideline: normalize('guideline guidelines review rule ガイドライン 審査'),
    EntryKind.learned: normalize('page ページ'),
    EntryKind.onPage: normalize('this page このページ'),
  };

  final Entry entry;
  final List<_Field> _fields;

  static String _pathOf(String url) {
    final i = url.indexOf('{app}');
    final rest = i >= 0 ? url.substring(i + 5) : Uri.tryParse(url)?.path ?? '';
    return rest.replaceAll(RegExp(r'[{}]'), ' ');
  }

  /// All tokens must match some field. Whole-query matches on a title get
  /// an extra boost so "data safety" beats entries matching "data" and
  /// "safety" separately.
  double? score(String fullQuery, List<String> tokens) {
    var total = 0.0;
    for (final tok in tokens) {
      double? best;
      for (final f in _fields) {
        final s = scoreToken(tok, f.text);
        if (s != null) {
          // An exact keyword hit is as good as an exact title hit.
          final w = s >= 100 && f.weight >= 0.85 ? s * math.max(f.weight, 0.97) : s * f.weight;
          if (best == null || w > best) best = w;
        }
      }
      if (best == null) return null;
      total += best;
    }
    var result = total / tokens.length;
    if (tokens.length > 1) {
      double? whole;
      for (final f in _fields.take(2 + entry.keywords.length)) {
        final s = scoreToken(fullQuery, f.text);
        if (s == null) continue;
        final w = s >= 100 ? s * math.max(f.weight, 0.97) : s * f.weight;
        if (whole == null || w > whole) whole = w;
      }
      if (whole != null) result = math.max(result, whole) + 8;
    }
    return result;
  }
}

List<String> tokenize(String normalizedQuery) =>
    normalizedQuery.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

/// Ranks [index] for [query]. [currentStore] gets a boost so results for
/// the console you're in come first.
List<SearchResult> search(
  List<IndexedEntry> index,
  String query, {
  Store? currentStore,
  int limit = 80,
}) {
  final q = normalize(query.trim());
  if (q.isEmpty) return const [];
  final tokens = tokenize(q);
  final results = <SearchResult>[];
  for (final ie in index) {
    final s = ie.score(q, tokens);
    if (s == null) continue;
    var adjusted = s;
    final e = ie.entry;
    if (currentStore != null && e.store == currentStore) adjusted += 12;
    if (currentStore != null && e.store != null && e.store != currentStore) adjusted -= 6;
    if (e.source == EntrySource.page) adjusted -= 4;
    // Console destinations first; help is there when nothing in the console matches as well.
    if (e.source == EntrySource.help) adjusted -= 7;
    if (e.anchors.isEmpty && e.source == EntrySource.catalog) adjusted += 1.5;
    results.add(SearchResult(e, adjusted));
  }
  results.sort((a, b) => b.score.compareTo(a.score));
  return results.length > limit ? results.sublist(0, limit) : results;
}

/// Character positions in [text] to highlight for [query].
Set<int> matchPositions(String query, String text) {
  final t = normalize(text);
  final positions = <int>{};
  for (final tok in tokenize(normalize(query.trim()))) {
    final idx = t.indexOf(tok);
    if (idx >= 0) {
      for (var i = idx; i < idx + tok.length && i < t.length; i++) {
        positions.add(i);
      }
      continue;
    }
    // Fuzzy: greedily mark subsequence characters (ignoring separators).
    var ti = 0;
    final marks = <int>[];
    for (final ch in _compact(tok).split('')) {
      final found = t.indexOf(ch, ti);
      if (found < 0) {
        marks.clear();
        break;
      }
      marks.add(found);
      ti = found + 1;
    }
    positions.addAll(marks);
  }
  return positions;
}
