import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'bridge/bridge.dart';
import 'icons.dart';
import 'index_builder.dart';
import 'models.dart';
import 'page_context.dart';
import 'search.dart';
import 'theme.dart';

enum Filter { all, page, play, asc, help }

extension on Filter {
  String label(bool ja) => switch (this) {
        Filter.all => ja ? 'すべて' : 'All',
        Filter.page => ja ? 'このページ' : 'This page',
        Filter.play => 'Play Console',
        Filter.asc => 'App Store Connect',
        Filter.help => ja ? 'ヘルプ・ドキュメント' : 'Help & docs',
      };

  bool accepts(Entry e) => switch (this) {
        Filter.all => true,
        Filter.page => e.source == EntrySource.page,
        Filter.play => e.store == Store.play && e.source != EntrySource.page,
        Filter.asc => e.store == Store.asc && e.source != EntrySource.page,
        Filter.help => e.source == EntrySource.help,
      };
}

/// Root widget. Built on [WidgetsApp] (no Material/Cupertino); the theme is
/// chosen from the console the palette is shown on.
class BantoApp extends StatefulWidget {
  const BantoApp({super.key, required this.bridge, this.japanese, this.brightness});

  final Bridge bridge;

  /// Forces the UI language; defaults to the browser locale.
  final bool? japanese;

  /// Forces light/dark; defaults to the OS setting.
  final Brightness? brightness;

  @override
  State<BantoApp> createState() => _BantoAppState();
}

class _BantoAppState extends State<BantoApp> {
  PageContext _ctx = PageContext.none;
  BridgeMode _mode = BridgeMode.dev;
  List<IndexedEntry> _index = [for (final e in builtInCatalog) IndexedEntry(e)];
  final _paletteKey = GlobalKey<PaletteState>();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    widget.bridge.onShow((url) => _load(url, reset: true));
    _start();
  }

  Future<void> _start() async {
    final init = await widget.bridge.init();
    _mode = init.mode;
    await _load(init.url);
  }

  Future<void> _load(String url, {bool reset = false}) async {
    final ctx = PageContext.parse(url);
    setState(() {
      _ctx = ctx;
      _ready = true;
    });
    if (reset) _paletteKey.currentState?.reset();
    final results = await Future.wait([
      widget.bridge.learned(),
      ctx.onStore ? widget.bridge.pageIndex() : Future.value(const <PageItem>[]),
    ]);
    if (!mounted || _ctx.url != url) return;
    final entries = buildEntries(
      ctx: ctx,
      learned: results[0] as List<LearnedLink>,
      pageItems: results[1] as List<PageItem>,
    );
    setState(() => _index = [for (final e in entries) IndexedEntry(e)]);
  }

  @override
  Widget build(BuildContext context) {
    final ja = widget.japanese ?? PlatformDispatcher.instance.locale.languageCode == 'ja';
    return WidgetsApp(
      title: 'Banto',
      color: const Color(0xFF1F3A5F),
      debugShowCheckedModeBanner: false,
      builder: (context, _) {
        final brightness = widget.brightness ?? MediaQuery.platformBrightnessOf(context);
        final style = styleFor(_ctx.store, brightness);
        return BantoTheme(
          style: style,
          child: DefaultTextStyle(
            style: style.base,
            child: Overlay(
              initialEntries: [
                OverlayEntry(
                  builder: (_) => _ready
                      ? Palette(
                          key: _paletteKey,
                          ctx: _ctx,
                          mode: _mode,
                          index: _index,
                          japanese: ja,
                          bridge: widget.bridge,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class Palette extends StatefulWidget {
  const Palette({
    super.key,
    required this.ctx,
    required this.mode,
    required this.index,
    required this.japanese,
    required this.bridge,
  });

  final PageContext ctx;
  final BridgeMode mode;
  final List<IndexedEntry> index;
  final bool japanese;
  final Bridge bridge;

  @override
  State<Palette> createState() => PaletteState();
}

class PaletteState extends State<Palette> {
  static const rowHeight = 54.0;
  static const _maxResults = 80;

  final _controller = TextEditingController();
  final _focus = FocusNode(debugLabel: 'banto-query');
  final _scroll = ScrollController();
  Filter _filter = Filter.all;
  int _selected = 0;
  List<Entry> _results = const [];

  @visibleForTesting
  List<Entry> get results => _results;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_update);
    _update();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void didUpdateWidget(Palette oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index || oldWidget.ctx != widget.ctx) _update();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void reset() {
    _controller.clear();
    _filter = Filter.all;
    _update();
    _focus.requestFocus();
  }

  void _update() {
    final q = _controller.text;
    final results = q.trim().isEmpty
        ? _suggestions()
        : search(widget.index, q, currentStore: widget.ctx.store, limit: 300)
            .map((r) => r.entry)
            .where(_filter.accepts)
            .take(_maxResults)
            .toList();
    setState(() {
      _results = results;
      _selected = 0;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// With an empty query: the top-level pages of the console you're in
  /// (both consoles when you're elsewhere), like an IDE's "Go to" list.
  List<Entry> _suggestions() {
    final store = widget.ctx.store;
    final list = widget.index
        .map((i) => i.entry)
        .where(_filter.accepts)
        .where((e) =>
            _filter == Filter.page ||
            _filter == Filter.help ||
            (e.kind == EntryKind.consolePage && (store == null || e.store == store)))
        .toList();
    // With an app open, its own pages come before account-level ones.
    final ordered = widget.ctx.appId == null
        ? list
        : [...list.where((e) => e.needsApp), ...list.where((e) => !e.needsApp)];
    return ordered.take(_maxResults).toList();
  }

  void _move(int delta) {
    if (_results.isEmpty) return;
    setState(() => _selected = (_selected + delta).clamp(0, _results.length - 1));
    if (!_scroll.hasClients) return;
    final top = _selected * rowHeight;
    final pos = _scroll.position;
    if (top < pos.pixels) {
      _scroll.jumpTo(top);
    } else if (top + rowHeight > pos.pixels + pos.viewportDimension) {
      _scroll.jumpTo(top + rowHeight - pos.viewportDimension);
    }
  }

  void _setFilter(Filter f) {
    _filter = f;
    _update();
    _focus.requestFocus();
  }

  void _cycleFilter(int delta) {
    const values = Filter.values;
    _setFilter(values[(values.indexOf(_filter) + delta) % values.length]);
  }

  bool get _modifierHeld =>
      HardwareKeyboard.instance.isMetaPressed || HardwareKeyboard.instance.isControlPressed;

  Future<void> _activate(Entry e, {bool newTab = false}) async {
    if (e.source == EntrySource.page && e.pageItemId != null) {
      await widget.bridge.reveal(e.pageItemId!);
      return;
    }
    final r = resolve(e, widget.ctx);
    final url = widget.japanese && e.urlJa != null ? e.urlJa! : r.url;
    // Help/docs always open beside the console; so does the other store's console.
    final otherSite = e.isExternal || (widget.mode == BridgeMode.overlay && widget.ctx.store != e.store);
    await widget.bridge.open(url, anchors: r.anchors, newTab: newTab || otherSite);
  }

  void _activateSelected() {
    if (_results.isEmpty) return;
    unawaited(_activate(_results[_selected], newTab: _modifierHeld));
  }

  @override
  Widget build(BuildContext context) {
    final s = BantoTheme.of(context);
    final size = MediaQuery.sizeOf(context);
    final ja = widget.japanese;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.bridge.close,
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () => _move(1),
        const SingleActivator(LogicalKeyboardKey.keyP, control: true): () => _move(-1),
        const SingleActivator(LogicalKeyboardKey.pageDown): () => _move(8),
        const SingleActivator(LogicalKeyboardKey.pageUp): () => _move(-8),
        const SingleActivator(LogicalKeyboardKey.tab): () => _cycleFilter(1),
        const SingleActivator(LogicalKeyboardKey.tab, shift: true): () => _cycleFilter(-1),
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: widget.bridge.close,
              child: ColoredBox(color: s.scrim),
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.only(
                top: (size.height * 0.11).clamp(12.0, 120.0),
                left: 16,
                right: 16,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 680,
                  maxHeight: (size.height * 0.78).clamp(240.0, 620.0),
                ),
                child: GestureDetector(
                  onTap: () {}, // swallow taps so they don't reach the scrim
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: s.panel,
                      borderRadius: BorderRadius.circular(s.radius),
                      border: Border.all(color: s.panelBorder, width: 0.5),
                      boxShadow: s.shadow,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(s.radius),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _header(s, ja),
                          _filters(s, ja),
                          _Rule(color: s.divider),
                          Flexible(child: _list(s, ja)),
                          _Rule(color: s.divider),
                          _footer(s, ja),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BantoStyle s, bool ja) {
    final hint = switch (widget.ctx.store) {
      Store.play => ja
          ? '設定やページを検索…（例: データ セーフティ、署名鍵）'
          : 'Search settings & pages… (e.g. data safety, signing key)',
      Store.asc => ja
          ? '設定やページを検索…（例: 年齢制限、段階的リリース）'
          : 'Search settings & pages… (e.g. age rating, phased release)',
      null => ja ? 'Play Console と App Store Connect を検索…' : 'Search Play Console & App Store Connect…',
    };
    final textStyle = s.base.copyWith(fontSize: s.inputFontSize, height: 1.3);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
      child: Row(
        children: [
          GlyphIcon(Glyph.search, size: 22, color: s.textMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                ValueListenableBuilder(
                  valueListenable: _controller,
                  builder: (context, value, _) => value.text.isEmpty
                      ? IgnorePointer(
                          child: Text(
                            hint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textStyle.copyWith(color: s.textMuted.withValues(alpha: 0.75)),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                EditableText(
                  key: const Key('banto-query'),
                  controller: _controller,
                  focusNode: _focus,
                  autofocus: true,
                  style: textStyle,
                  cursorColor: s.accent,
                  cursorWidth: 2,
                  cursorRadius: const Radius.circular(1),
                  backgroundCursorColor: s.textMuted,
                  selectionColor: s.accent.withValues(alpha: 0.25),
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) {
                    _activateSelected();
                    _focus.requestFocus();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _contextChip(s, ja),
        ],
      ),
    );
  }

  Widget _contextChip(BantoStyle s, bool ja) {
    final ctx = widget.ctx;
    final label = switch (ctx.store) {
      Store.play => 'Play Console',
      Store.asc => 'App Store Connect',
      null => '番頭 Banto',
    };
    final detail = ctx.store == null
        ? null
        : ctx.appId != null
            ? (ja ? 'アプリ選択中' : 'app')
            : (ja ? 'アプリ未選択' : 'no app');
    return Semantics(
      label: ctx.appId != null ? '$label app ${ctx.appId}' : label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: s.chip, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ctx.store == null ? s.highlight : s.accent,
            ),
          ),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 12, color: s.textMuted, fontWeight: FontWeight.w500)),
          if (detail != null) ...[
            Text('  ·  ', style: TextStyle(fontSize: 12, color: s.textMuted.withValues(alpha: 0.6))),
            Text(detail, style: TextStyle(fontSize: 12, color: s.textMuted)),
          ],
        ]),
      ),
    );
  }

  Widget _filters(BantoStyle s, bool ja) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final f in Filter.values) ...[
                  _Pill(label: f.label(ja), selected: f == _filter, onTap: () => _setFilter(f)),
                  const SizedBox(width: 6),
                ],
              ]),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${_results.length}${_results.length >= _maxResults ? '+' : ''}',
            style: TextStyle(fontSize: 12, color: s.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _list(BantoStyle s, bool ja) {
    if (_results.isEmpty) {
      final q = _controller.text;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
        child: Text(
          q.trim().isEmpty
              ? (ja ? 'このページの項目はまだありません' : 'Nothing indexed on this page yet')
              : (ja ? '「$q」に一致する設定はありません' : 'No settings match “$q”'),
          textAlign: TextAlign.center,
          style: TextStyle(color: s.textMuted),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      itemExtent: rowHeight,
      itemCount: _results.length,
      itemBuilder: (context, i) => _ResultRow(
        entry: _results[i],
        query: _controller.text,
        selected: i == _selected,
        ctx: widget.ctx,
        japanese: ja,
        onHover: () {
          if (_selected != i) setState(() => _selected = i);
        },
        onTap: () => _activate(_results[i], newTab: _modifierHeld),
      ),
    );
  }

  Widget _footer(BantoStyle s, bool ja) {
    final hint = TextStyle(fontSize: 11.5, color: s.textMuted);
    Widget key(String k) => Container(
          margin: const EdgeInsets.only(right: 3),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: s.chip,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: s.divider),
          ),
          child: Text(k, style: hint.copyWith(fontSize: 10.5, fontWeight: FontWeight.w600)),
        );
    Widget group(List<String> keys, String label) => Padding(
          padding: const EdgeInsets.only(right: 14),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final k in keys) key(k),
            const SizedBox(width: 3),
            Text(label, style: hint),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                group(['↑', '↓'], ja ? '移動' : 'navigate'),
                group(['↵'], ja ? '開く' : 'open'),
                group(['⌘/Ctrl', '↵'], ja ? '新しいタブ' : 'new tab'),
                group(['Tab'], ja ? '絞り込み' : 'filter'),
                group(['Esc'], ja ? '閉じる' : 'close'),
              ]),
            ),
          ),
          GlyphIcon(Glyph.store, size: 14, color: s.accent),
          const SizedBox(width: 5),
          Text('番頭 Banto', style: hint.copyWith(fontWeight: FontWeight.w600, color: s.accent)),
        ],
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(height: 1, child: ColoredBox(color: color));
}

class _Pill extends StatefulWidget {
  const _Pill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Pill> createState() => _PillState();
}

class _PillState extends State<_Pill> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final s = BantoTheme.of(context);
    final bg = widget.selected ? s.accent : (_hover ? s.divider : s.chip);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: widget.selected ? s.onAccent : s.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.entry,
    required this.query,
    required this.selected,
    required this.ctx,
    required this.japanese,
    required this.onHover,
    required this.onTap,
  });

  final Entry entry;
  final String query;
  final bool selected;
  final PageContext ctx;
  final bool japanese;
  final VoidCallback onHover;
  final VoidCallback onTap;

  Glyph get _glyph => switch (entry.kind) {
        EntryKind.onPage => switch (entry.keywords.firstOrNull) {
            'heading' => Glyph.heading,
            'tab' => Glyph.tab,
            'button' => Glyph.button,
            'link' => Glyph.link,
            'label' => Glyph.label,
            _ => Glyph.text,
          },
        EntryKind.learned => Glyph.explore,
        EntryKind.consoleSetting => Glyph.setting,
        EntryKind.consolePage => Glyph.page,
        EntryKind.help => Glyph.help,
        EntryKind.guideline => Glyph.guideline,
      };

  String get _kindLabel => switch (entry.kind) {
        EntryKind.consolePage => japanese ? 'ページ' : 'Page',
        EntryKind.consoleSetting => japanese ? '設定' : 'Setting',
        EntryKind.help => japanese ? 'ヘルプ' : 'Help',
        EntryKind.guideline => japanese ? 'ガイドライン' : 'Guideline',
        EntryKind.learned => japanese ? '検出したページ' : 'Seen page',
        EntryKind.onPage => japanese ? 'このページ' : 'On page',
      };

  /// Store name shown before the section, unless the section already says it.
  String? _storePrefix(String section) {
    final store = entry.store;
    if (store == null || entry.kind == EntryKind.onPage) return null;
    if (section.startsWith(store.label) || section.startsWith('Apple') || section.startsWith('App Review')) {
      return null;
    }
    return store.label;
  }

  @override
  Widget build(BuildContext context) {
    final s = BantoTheme.of(context);
    final fg = selected ? s.onSelected : s.text;
    final muted = selected ? s.onSelectedMuted : s.textMuted;
    final filledSelection = selected && s.selectionUnderline;
    final tint = s.storeColor(entry.store ?? ctx.store);
    final iconColor = filledSelection ? s.onSelected : tint;
    final title = japanese ? entry.titleJa : entry.title;
    final alt = japanese ? entry.title : entry.titleJa;
    final section = japanese ? entry.sectionJa : entry.section;
    final consoleEntry = entry.source == EntrySource.catalog || entry.source == EntrySource.learned;
    final pickApp = consoleEntry && entry.store != null && resolve(entry, ctx).fallback;
    final leavesConsole = entry.isExternal || (consoleEntry && entry.store != null && entry.store != ctx.store);
    final prefix = _storePrefix(section);

    return MouseRegion(
      onEnter: (_) => onHover(),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? s.selected : const Color(0x00000000),
            borderRadius: BorderRadius.circular(s.rowRadius),
          ),
          child: Row(
            children: [
              // Kind icon on a store-tinted tile: green = Play, blue = Apple.
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: filledSelection ? s.onSelected.withValues(alpha: 0.18) : tint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(s.rowRadius + 2),
                ),
                alignment: Alignment.center,
                child: GlyphIcon(_glyph, size: 18, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Highlighted(
                      text: title,
                      query: query,
                      style: TextStyle(fontSize: 14, color: fg, fontWeight: FontWeight.w500),
                      highlight: TextStyle(
                        color: filledSelection ? fg : s.highlight,
                        fontWeight: FontWeight.w700,
                        decoration: filledSelection ? TextDecoration.underline : null,
                        decorationColor: fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(children: [
                        if (prefix != null)
                          TextSpan(
                            text: '$prefix  ›  ',
                            style: TextStyle(
                              color: filledSelection ? muted : tint,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        TextSpan(text: section),
                        if (alt != title && alt.isNotEmpty) TextSpan(text: '  ·  $alt'),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ],
                ),
              ),
              if (pickApp) _Tag(japanese ? 'アプリを選択' : 'pick app', color: muted, outlined: true),
              _Tag(
                _kindLabel,
                color: filledSelection ? s.onSelected : tint,
                outlined: false,
                fill: filledSelection ? s.onSelected.withValues(alpha: 0.18) : tint.withValues(alpha: 0.10),
              ),
              if (leavesConsole)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: GlyphIcon(Glyph.external, size: 14, color: muted),
                ),
              SizedBox(
                width: 24,
                child: selected
                    ? Align(
                        alignment: Alignment.centerRight,
                        child: GlyphIcon(Glyph.enter, size: 16, color: muted),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {required this.color, required this.outlined, this.fill});
  final String text;
  final Color color;
  final bool outlined;
  final Color? fill;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(4),
          border: outlined ? Border.all(color: color.withValues(alpha: 0.5), width: 0.8) : null,
        ),
        child: Text(text, style: TextStyle(fontSize: 10.5, color: color, fontWeight: FontWeight.w600)),
      );
}

class _Highlighted extends StatelessWidget {
  const _Highlighted({
    required this.text,
    required this.query,
    required this.style,
    required this.highlight,
  });

  final String text;
  final String query;
  final TextStyle style;
  final TextStyle highlight;

  @override
  Widget build(BuildContext context) {
    final marks = query.trim().isEmpty ? const <int>{} : matchPositions(query, text);
    if (marks.isEmpty) {
      return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    }
    final spans = <TextSpan>[];
    final buf = StringBuffer();
    bool? on;
    void flush() {
      if (buf.isEmpty) return;
      spans.add(TextSpan(text: buf.toString(), style: on == true ? highlight : null));
      buf.clear();
    }

    for (var i = 0; i < text.length; i++) {
      final m = marks.contains(i);
      if (on != null && m != on) flush();
      on = m;
      buf.write(text[i]);
    }
    flush();
    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
