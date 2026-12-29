import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The Veldez mark: two mist-glass strokes forming a V, with a dusk-purple
/// diamond above the point. Drawn in the launcher icon's 108 grid so the
/// in-app mark and [ic_launcher_monochrome.xml] stay in step.
abstract final class VeldezGlyph {
  /// Visible ink box in the 108 grid (stroke included).
  static const box = Rect.fromLTWH(23, 19, 62, 70);

  static const aspect = 62 / 70;
  static const visualCentre = Offset(0.5, 0.53);

  static const _lightA = Color(0xFFF7F9FE);
  static const _lightB = Color(0xFFAEBBD4);
  static const _darkA = Color(0xFFFAFCFF);
  static const _darkB = Color(0xFFBCC8E0);
  static const _diamondA = Color(0xFFE4DAF7);
  static const _diamondB = Color(0xFF8E7DB4);

  /// Paints the glyph; the canvas is already in the 108 grid.
  static void paintInGrid(Canvas canvas, {required bool light, Color? mono}) {
    final a = mono ?? (light ? _lightA : _darkA);
    final b = mono ?? (light ? _lightB : _darkB);
    final arms = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = ui.Gradient.linear(
        const Offset(30, 26),
        const Offset(78, 82),
        [a, b],
      );
    canvas
      ..drawLine(const Offset(30, 26), const Offset(54, 82), arms)
      ..drawLine(const Offset(78, 26), const Offset(54, 82), arms);

    final diamond = Path()
      ..moveTo(54, 25)
      ..lineTo(64, 35)
      ..lineTo(54, 45)
      ..lineTo(44, 35)
      ..close();
    canvas.drawPath(
      diamond,
      Paint()
        ..shader = mono == null
            ? ui.Gradient.linear(
                const Offset(44, 25),
                const Offset(64, 45),
                [_diamondA, _diamondB],
              )
            : null
        ..color = mono ?? Colors.white,
    );
  }
}
