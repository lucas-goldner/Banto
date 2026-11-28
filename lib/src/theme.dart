/// Per-site look, without Material: the palette blends into Play Console
/// (Google style) or App Store Connect (Apple style), and has its own Banto
/// look everywhere else.
library;

import 'package:flutter/widgets.dart';

import 'models.dart';

@immutable
class BantoStyle {
  const BantoStyle({
    required this.fontFamily,
    required this.panel,
    required this.panelBorder,
    required this.scrim,
    required this.text,
    required this.textMuted,
    required this.accent,
    required this.onAccent,
    required this.selected,
    required this.onSelected,
    required this.onSelectedMuted,
    required this.highlight,
    required this.divider,
    required this.chip,
    required this.radius,
    required this.rowRadius,
    required this.shadow,
    required this.inputFontSize,
    this.letterSpacing = 0,
    this.selectionUnderline = false,
    this.playColor = const Color(0xFF01875F),
    this.ascColor = const Color(0xFF0071E3),
    this.neutralColor = const Color(0xFF6B7280),
  });

  /// Tint used to mark which store a result belongs to.
  final Color playColor;
  final Color ascColor;
  final Color neutralColor;

  Color storeColor(Store? store) => switch (store) {
        Store.play => playColor,
        Store.asc => ascColor,
        null => neutralColor,
      };

  final String fontFamily;
  final Color panel;
  final Color panelBorder;
  final Color scrim;
  final Color text;
  final Color textMuted;
  final Color accent;
  final Color onAccent;
  final Color selected;
  final Color onSelected;
  final Color onSelectedMuted;
  final Color highlight;
  final Color divider;
  final Color chip;
  final double radius;
  final double rowRadius;
  final List<BoxShadow> shadow;
  final double inputFontSize;
  final double letterSpacing;

  /// Whether highlighted characters in a selected row are underlined
  /// (needed when the selected row is filled with the accent colour).
  final bool selectionUnderline;

  TextStyle get base => TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: const ['Noto Sans JP', 'Hiragino Sans', 'Yu Gothic', 'sans-serif'],
        color: text,
        fontSize: 14,
        letterSpacing: letterSpacing,
        decoration: TextDecoration.none,
      );
}

/// Makes the current [BantoStyle] available to the widget tree.
class BantoTheme extends InheritedWidget {
  const BantoTheme({super.key, required this.style, required super.child});

  final BantoStyle style;

  static BantoStyle of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BantoTheme>()!.style;

  @override
  bool updateShouldNotify(BantoTheme old) => old.style != style;
}

BantoStyle styleFor(Store? store, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return switch (store) {
    Store.play => dark ? playDark : playLight,
    Store.asc => dark ? ascDark : ascLight,
    null => dark ? bantoDark : bantoLight,
  };
}

// ── Google Play Console: Google blue, flat white cards, 8px corners ───
const playLight = BantoStyle(
  fontFamily: 'Roboto',
  panel: Color(0xFFFFFFFF),
  panelBorder: Color(0xFFDADCE0),
  scrim: Color(0x52202124),
  text: Color(0xFF202124),
  textMuted: Color(0xFF5F6368),
  accent: Color(0xFF1A73E8),
  onAccent: Color(0xFFFFFFFF),
  selected: Color(0xFFE8F0FE),
  onSelected: Color(0xFF174EA6),
  onSelectedMuted: Color(0xFF5F6368),
  highlight: Color(0xFF1A73E8),
  divider: Color(0xFFE8EAED),
  chip: Color(0xFFF1F3F4),
  radius: 8,
  rowRadius: 4,
  shadow: [
    BoxShadow(color: Color(0x4D3C4043), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x263C4043), blurRadius: 24, spreadRadius: 4, offset: Offset(0, 8)),
  ],
  inputFontSize: 18,
  letterSpacing: 0.1,
);

const playDark = BantoStyle(
  fontFamily: 'Roboto',
  panel: Color(0xFF292A2D),
  panelBorder: Color(0xFF3C4043),
  scrim: Color(0x80000000),
  text: Color(0xFFE8EAED),
  textMuted: Color(0xFF9AA0A6),
  accent: Color(0xFF8AB4F8),
  onAccent: Color(0xFF202124),
  selected: Color(0xFF394457),
  onSelected: Color(0xFFD2E3FC),
  onSelectedMuted: Color(0xFFBDC1C6),
  highlight: Color(0xFF8AB4F8),
  divider: Color(0xFF3C4043),
  chip: Color(0xFF35363A),
  radius: 8,
  rowRadius: 4,
  shadow: [BoxShadow(color: Color(0x99000000), blurRadius: 24, offset: Offset(0, 8))],
  playColor: Color(0xFF81C995),
  ascColor: Color(0xFF409CFF),
  neutralColor: Color(0xFF9AA4B2),
  inputFontSize: 18,
  letterSpacing: 0.1,
);

// ── App Store Connect: Apple blue, Spotlight-style filled selection ───
const ascLight = BantoStyle(
  fontFamily: 'Inter',
  panel: Color(0xFFFBFBFD),
  panelBorder: Color(0x1F000000),
  scrim: Color(0x331D1D1F),
  text: Color(0xFF1D1D1F),
  textMuted: Color(0xFF6E6E73),
  accent: Color(0xFF0071E3),
  onAccent: Color(0xFFFFFFFF),
  selected: Color(0xFF0071E3),
  onSelected: Color(0xFFFFFFFF),
  onSelectedMuted: Color(0xD9FFFFFF),
  highlight: Color(0xFF0071E3),
  divider: Color(0xFFE5E5EA),
  chip: Color(0xFFEDEDF0),
  radius: 16,
  rowRadius: 8,
  shadow: [
    BoxShadow(color: Color(0x14000000), blurRadius: 1, spreadRadius: 0.5),
    BoxShadow(color: Color(0x2E000000), blurRadius: 40, offset: Offset(0, 16)),
  ],
  inputFontSize: 20,
  letterSpacing: -0.2,
  selectionUnderline: true,
);

const ascDark = BantoStyle(
  fontFamily: 'Inter',
  panel: Color(0xFF1C1C1E),
  panelBorder: Color(0x26FFFFFF),
  scrim: Color(0x66000000),
  text: Color(0xFFF5F5F7),
  textMuted: Color(0xFF98989D),
  accent: Color(0xFF0A84FF),
  onAccent: Color(0xFFFFFFFF),
  selected: Color(0xFF0A84FF),
  onSelected: Color(0xFFFFFFFF),
  onSelectedMuted: Color(0xD9FFFFFF),
  highlight: Color(0xFF409CFF),
  divider: Color(0xFF38383A),
  chip: Color(0xFF2C2C2E),
  radius: 16,
  rowRadius: 8,
  shadow: [BoxShadow(color: Color(0x99000000), blurRadius: 40, offset: Offset(0, 16))],
  playColor: Color(0xFF81C995),
  ascColor: Color(0xFF409CFF),
  neutralColor: Color(0xFF9AA4B2),
  inputFontSize: 20,
  letterSpacing: -0.2,
  selectionUnderline: true,
);

// ── Banto's own look: 藍 indigo on washi paper, vermilion accent ──────
const bantoLight = BantoStyle(
  fontFamily: 'Inter',
  panel: Color(0xFFFBF8F3),
  panelBorder: Color(0xFFE4DDD0),
  scrim: Color(0x401F2A3A),
  text: Color(0xFF1F2A3A),
  textMuted: Color(0xFF6B7280),
  accent: Color(0xFF1F3A5F),
  onAccent: Color(0xFFFBF8F3),
  selected: Color(0xFF1F3A5F),
  onSelected: Color(0xFFFBF8F3),
  onSelectedMuted: Color(0xCCFBF8F3),
  highlight: Color(0xFFC8553D),
  divider: Color(0xFFEAE3D6),
  chip: Color(0xFFF1EBE0),
  radius: 12,
  rowRadius: 6,
  shadow: [BoxShadow(color: Color(0x331F2A3A), blurRadius: 32, offset: Offset(0, 12))],
  inputFontSize: 18,
  selectionUnderline: true,
);

const bantoDark = BantoStyle(
  fontFamily: 'Inter',
  panel: Color(0xFF16202E),
  panelBorder: Color(0xFF2A3647),
  scrim: Color(0x80000000),
  text: Color(0xFFEDE8DF),
  textMuted: Color(0xFF9AA4B2),
  accent: Color(0xFF7FA6D6),
  onAccent: Color(0xFF16202E),
  selected: Color(0xFF2A4A75),
  onSelected: Color(0xFFFBF8F3),
  onSelectedMuted: Color(0xCCFBF8F3),
  highlight: Color(0xFFE07A5F),
  divider: Color(0xFF2A3647),
  chip: Color(0xFF223042),
  radius: 12,
  rowRadius: 6,
  shadow: [BoxShadow(color: Color(0x99000000), blurRadius: 32, offset: Offset(0, 12))],
  playColor: Color(0xFF81C995),
  ascColor: Color(0xFF409CFF),
  neutralColor: Color(0xFF9AA4B2),
  inputFontSize: 18,
);
