/// Hand-drawn line icons (no icon font), drawn on a 24×24 grid.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum Glyph { search, page, setting, explore, heading, tab, button, link, label, text, external, enter, store, help, guideline }

class GlyphIcon extends StatelessWidget {
  const GlyphIcon(this.glyph, {super.key, this.size = 20, required this.color});

  final Glyph glyph;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _GlyphPainter(glyph, color)),
      );
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color);

  final Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;

    RRect rr(double l, double t, double r, double b, double rad) =>
        RRect.fromLTRBR(l, t, r, b, Radius.circular(rad));
    void line(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), p);

    switch (glyph) {
      case Glyph.search:
        canvas.drawCircle(const Offset(10.5, 10.5), 6, p);
        line(15, 15, 20, 20);
      case Glyph.page:
        final path = Path()
          ..moveTo(6, 3.5)
          ..lineTo(14, 3.5)
          ..lineTo(18.5, 8)
          ..lineTo(18.5, 20.5)
          ..lineTo(6, 20.5)
          ..close();
        canvas.drawPath(path, p);
        line(14, 3.5, 14, 8);
        line(14, 8, 18.5, 8);
        line(9, 12.5, 15.5, 12.5);
        line(9, 16, 15.5, 16);
      case Glyph.setting:
        // Two sliders.
        line(4, 8, 20, 8);
        line(4, 16, 20, 16);
        canvas.drawCircle(const Offset(9, 8), 2.4, fill);
        canvas.drawCircle(const Offset(15, 16), 2.4, fill);
      case Glyph.explore:
        canvas.drawCircle(const Offset(12, 12), 8.5, p);
        final needle = Path()
          ..moveTo(15.5, 8.5)
          ..lineTo(13.2, 13.2)
          ..lineTo(8.5, 15.5)
          ..lineTo(10.8, 10.8)
          ..close();
        canvas.drawPath(needle, fill);
      case Glyph.heading:
        line(7, 5, 7, 19);
        line(17, 5, 17, 19);
        line(7, 12, 17, 12);
      case Glyph.tab:
        final path = Path()
          ..moveTo(3.5, 19)
          ..lineTo(3.5, 7)
          ..lineTo(11, 7)
          ..lineTo(11, 10.5)
          ..lineTo(20.5, 10.5)
          ..lineTo(20.5, 19)
          ..close();
        canvas.drawPath(path, p);
      case Glyph.button:
        canvas.drawRRect(rr(3.5, 7, 20.5, 17, 4), p);
        line(9, 12, 15, 12);
      case Glyph.link:
        canvas.save();
        canvas.translate(12, 12);
        canvas.rotate(-math.pi / 4);
        canvas.drawRRect(rr(-9, -3.2, -0.5, 3.2, 3.2), p);
        canvas.drawRRect(rr(0.5, -3.2, 9, 3.2, 3.2), p);
        canvas.drawLine(const Offset(-3.5, 0), const Offset(3.5, 0), p);
        canvas.restore();
      case Glyph.label:
        final path = Path()
          ..moveTo(4, 7)
          ..lineTo(15, 7)
          ..lineTo(20, 12)
          ..lineTo(15, 17)
          ..lineTo(4, 17)
          ..close();
        canvas.drawPath(path, p);
      case Glyph.text:
        line(5, 8, 19, 8);
        line(5, 12, 19, 12);
        line(5, 16, 13, 16);
      case Glyph.external:
        final path = Path()
          ..moveTo(11, 5)
          ..lineTo(5, 5)
          ..lineTo(5, 19)
          ..lineTo(19, 19)
          ..lineTo(19, 13);
        canvas.drawPath(path, p);
        line(13, 4.5, 19.5, 4.5);
        line(19.5, 4.5, 19.5, 11);
        line(19.5, 4.5, 11, 13);
      case Glyph.enter:
        final path = Path()
          ..moveTo(19, 5)
          ..lineTo(19, 13)
          ..lineTo(6, 13);
        canvas.drawPath(path, p);
        line(6, 13, 10, 9);
        line(6, 13, 10, 17);
      case Glyph.help:
        canvas.drawCircle(const Offset(12, 12), 8.5, p);
        final q = Path()
          ..moveTo(9.5, 9.6)
          ..cubicTo(9.5, 6.6, 14.6, 6.6, 14.6, 9.6)
          ..cubicTo(14.6, 11.4, 12, 11.6, 12, 13.6);
        canvas.drawPath(q, p);
        canvas.drawCircle(const Offset(12, 16.8), 1.15, fill);
      case Glyph.guideline:
        // Open book.
        final left = Path()
          ..moveTo(12, 7)
          ..cubicTo(10, 5.4, 6.5, 5, 3.5, 5.6)
          ..lineTo(3.5, 18.4)
          ..cubicTo(6.5, 17.8, 10, 18.2, 12, 19.8)
          ..close();
        final right = Path()
          ..moveTo(12, 7)
          ..cubicTo(14, 5.4, 17.5, 5, 20.5, 5.6)
          ..lineTo(20.5, 18.4)
          ..cubicTo(17.5, 17.8, 14, 18.2, 12, 19.8)
          ..close();
        canvas.drawPath(left, p);
        canvas.drawPath(right, p);
      case Glyph.store:
        // A shop awning (番頭's storefront).
        final awning = Path()
          ..moveTo(3.5, 9)
          ..lineTo(5.5, 4.5)
          ..lineTo(18.5, 4.5)
          ..lineTo(20.5, 9)
          ..close();
        canvas.drawPath(awning, p);
        canvas.drawRRect(rr(5, 9, 19, 20, 1.5), p);
        line(10, 20, 10, 14);
        line(10, 14, 14, 14);
        line(14, 14, 14, 20);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph || old.color != color;
}
