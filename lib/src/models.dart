/// Core data types shared by the catalog, search and UI.
library;

enum Store { play, asc }

extension StoreLabels on Store {
  String get label => switch (this) {
        Store.play => 'Play Console',
        Store.asc => 'App Store Connect',
      };

  String get shortLabel => switch (this) {
        Store.play => 'Play',
        Store.asc => 'ASC',
      };
}

/// Where a search result came from.
enum EntrySource {
  /// Built-in, keyword-mapped catalog (lib/src/catalog/*).
  catalog,

  /// A link Banto saw in the console's own navigation and remembered.
  learned,

  /// A heading, label, tab or button on the page that is open right now.
  page,

  /// Official help / documentation (lib/src/catalog/help_catalog.g.dart).
  help,
}

/// What a result *is*, shown to the user as an icon + label.
enum EntryKind {
  /// A page in the console.
  consolePage,

  /// A setting inside a console page (opens the page, then highlights it).
  consoleSetting,

  /// A help-center / documentation article.
  help,

  /// A section of the App Store Review Guidelines.
  guideline,

  /// A console page Banto discovered in the sidebar.
  learned,

  /// Something on the page that is open right now.
  onPage,
}

/// A destination the palette can jump to.
class Entry {
  const Entry({
    required this.id,
    required this.store,
    required this.title,
    required this.titleJa,
    required this.section,
    required this.sectionJa,
    required this.url,
    this.keywords = const [],
    this.anchors = const [],
    this.source = EntrySource.catalog,
    this.pageItemId,
    this.urlJa,
    EntryKind? kind,
  // ignore: prefer_initializing_formals
  }) : _kind = kind;

  final String id;
  final Store? store;
  final String title;
  final String titleJa;
  final String section;
  final String sectionJa;

  /// URL template. Placeholders: `{u}` (Google account index), `{dev}`
  /// (Play developer id), `{app}` (Play app id / ASC Apple ID).
  final String url;

  /// Extra search terms (English and Japanese, synonyms, jargon).
  final List<String> keywords;

  /// Texts to scroll to and highlight once the page has loaded. Empty means
  /// "just open the page".
  final List<String> anchors;

  final EntrySource source;

  /// For [EntrySource.page] entries: the id the content script gave the
  /// element.
  final String? pageItemId;

  /// Japanese version of [url], used when the UI is in Japanese.
  final String? urlJa;

  final EntryKind? _kind;

  EntryKind get kind =>
      _kind ??
      switch (source) {
        EntrySource.page => EntryKind.onPage,
        EntrySource.learned => EntryKind.learned,
        EntrySource.help => EntryKind.help,
        EntrySource.catalog => anchors.isEmpty ? EntryKind.consolePage : EntryKind.consoleSetting,
      };

  /// Opens outside the console (help sites, documentation).
  bool get isExternal => source == EntrySource.help;

  bool get needsApp => url.contains('{app}');

  Entry copyWith({String? url, EntrySource? source}) => Entry(
        id: id,
        store: store,
        title: title,
        titleJa: titleJa,
        section: section,
        sectionJa: sectionJa,
        url: url ?? this.url,
        keywords: keywords,
        anchors: anchors,
        source: source ?? this.source,
        pageItemId: pageItemId,
        urlJa: urlJa,
        kind: _kind,
      );
}

/// An element on the current page, reported by the content script.
class PageItem {
  const PageItem({required this.id, required this.text, required this.kind});

  factory PageItem.fromJson(Map<String, dynamic> j) => PageItem(
        id: j['id'] as String,
        text: j['text'] as String,
        kind: (j['kind'] as String?) ?? 'text',
      );

  final String id;
  final String text;

  /// heading | tab | label | button | link | text
  final String kind;
}

/// A navigation link remembered from the console's sidebar or page links.
class LearnedLink {
  const LearnedLink({
    required this.store,
    required this.label,
    required this.template,
    this.appId,
  });

  factory LearnedLink.fromJson(Store store, String template, Map<String, dynamic> j) =>
      LearnedLink(
        store: store,
        label: j['label'] as String,
        template: template,
        appId: j['app'] as String?,
      );

  final Store store;
  final String label;
  final String template;

  /// Set when the link only makes sense for one app (it still contains ids
  /// specific to that app, e.g. a closed-testing track id).
  final String? appId;
}
