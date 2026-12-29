// Paints Veldez Mobile's Mist Glass launch screen (timeline in
// lib/launch/veldez_motion.dart). Everything is drawn each frame: two glass V
// arms, a faceted dusk-purple diamond, a hairline and the VELDEZ/mobile
// lockup. No bitmap assets are needed.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../launch/veldez_motion.dart';
import '../theme/theme.dart';

/// What the Veldez launch keeps between frames: the system's launcher icon
/// (for its last handover frame) and the palette for the system's mode.
class VeldezScene {
  VeldezScene({required this.dark, this.icon, TextStyle? text}) : _text = text;

  final bool dark;
  final ui.Image? icon;
  final TextStyle? _text;

  void dispose() {}
}

/// The launch at [progress] (0 → 1 over [VeldezMotion.total]), centred on [cover].
class VeldezPainter extends CustomPainter {
  VeldezPainter({required this.scene, required this.cover, required this.progress}) : super(repaint: progress);

  final VeldezScene scene;
  final Rect cover;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = VeldezMotion.total.inMilliseconds / 1000.0 * progress.value;
    final stage = math.min(size.width / 1080.0, size.height / 1920.0);
    final outro = _easeInQuart(_norm(t, 3.15, 3.78));
    final globalAlpha = 1.0 - outro;

    // Always paint the Deep Sea Slate vertical gradient so Light Mode phones
    // never show a pale backdrop behind the frosted white glass arms.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          const [VeldezMotion.slateTop, VeldezMotion.slateBottom],
        ),
    );
    if (globalAlpha <= 0.001) return;

    final lift = _easeInOutQuint(_norm(t, 0.98, 1.88));
    final floatEnv = _easeOutCubic(_norm(t, 1.4, 2.1)) * (1.0 - outro);
    final floatY = -4.5 * math.sin((t - 1.4) * 1.9) * floatEnv;
    final cx = size.width * 0.5;
    final logoY = size.height * 0.455 - 86.0 * stage * lift + floatY * stage;

    // Soft studio vignette matching the 1080×1920 Mist Glass renderer.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(cx, size.height * 0.44),
          size.longestSide * 0.72,
          [
            const Color.fromRGBO(10, 13, 19, 0.0),
            Color.fromRGBO(10, 13, 19, 0.26 * globalAlpha),
          ],
        ),
    );

    canvas.save();
    canvas.translate(cx, logoY);
    canvas.scale(stage);

    _bloom(canvas, t, globalAlpha);
    _ring(canvas, t, globalAlpha, lift);

    // The logo transform (scale for the outro). The arms and diamond are
    // positioned relative to the logo centre (0, 0).
    canvas.save();
    canvas.scale(1.0 + 0.028 * outro);
    _arms(canvas, t, globalAlpha);
    _diamond(canvas, t, globalAlpha);
    canvas.restore();

    _hairline(canvas, t, globalAlpha);
    _text(canvas, t, globalAlpha);
    canvas.restore();
  }

  void _bloom(Canvas canvas, double t, double alpha) {
    final bloom = _easeOutCubic(_norm(t, 0.10, 1.35)) * alpha;
    if (bloom <= 0.004) return;
    final breath = 1.0 + 0.045 * math.sin(t * 2.0);
    canvas.drawCircle(
      Offset.zero,
      480 * breath,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          480 * breath,
          [
            Color.fromRGBO(64, 74, 94, 0.32 * bloom),
            Color.fromRGBO(46, 54, 74, 0.13 * bloom),
            const Color.fromRGBO(26, 31, 41, 0.0),
          ],
          [0.0, 0.48, 1.0],
        ),
    );
    canvas.drawCircle(
      const Offset(0, -92),
      240 * breath,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(0, -92),
          240 * breath,
          [
            Color.fromRGBO(190, 174, 222, 0.15 * bloom),
            Color.fromRGBO(107, 87, 143, 0.045 * bloom),
            const Color.fromRGBO(107, 87, 143, 0.0),
          ],
          [0.0, 0.55, 1.0],
        ),
    );
  }

  void _ring(Canvas canvas, double t, double alpha, double lift) {
    final p = _easeOutExpo(_norm(t, 0.04, 1.15));
    if (p <= 0 || p >= 1) return;
    final r = 38 + 310 * p;
    final a = (math.pow(1 - p, 1.8) * 0.20 * alpha).toDouble();
    canvas.drawCircle(
      Offset(0, -50 * (1 - lift)),
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * (1 - 0.55 * p)
        ..color = Color.fromRGBO(190, 174, 222, a),
    );
  }

  void _arms(Canvas canvas, double t, double alpha) {
    const left = [Offset(-178, -158), Offset(-92, -158), Offset(44, 156), Offset(-42, 156)];
    const right = [Offset(92, -158), Offset(178, -158), Offset(42, 156), Offset(-44, 156)];
    final pLeft = _easeOutExpo(_norm(t, 0.20, 1.12));
    final pRight = _easeOutExpo(_norm(t, 0.28, 1.20));
    final leftAlpha = _easeOutCubic(_norm(t, 0.20, 0.62)) * alpha;
    final rightAlpha = _easeOutCubic(_norm(t, 0.28, 0.70)) * alpha;
    final sheen1 = _norm(t, 0.90, 1.65);
    final sheen2 = _norm(t, 2.25, 3.05);

    void drawArm(List<Offset> pts, {required double dx, required double dy, required double rot, required double a, required bool light}) {
      if (a <= 0.01) return;
      canvas.save();
      canvas.translate(dx, dy);
      canvas.rotate(rot);
      final path = _roundedPoly(pts, 15);

      // Soft feathered shadow.
      for (final (ox, oy, sc, sa) in [
        (0.0, 10.0, 1.0, 0.16),
        (0.0, 18.0, 1.02, 0.12),
        (0.0, 28.0, 1.045, 0.08),
      ]) {
        canvas.save();
        canvas.translate(ox, oy);
        canvas.scale(sc, sc);
        canvas.drawPath(path, Paint()..color = Color.fromRGBO(4, 6, 13, sa * a));
        canvas.restore();
      }

      final fill = light
          ? ui.Gradient.linear(
              const Offset(-165, -158),
              const Offset(40, 156),
              [
                Color.fromARGB((0.95 * a * 255).round(), 245, 249, 254),
                Color.fromARGB((0.87 * a * 255).round(), 219, 227, 240),
                Color.fromARGB((0.83 * a * 255).round(), 186, 199, 219),
              ],
            )
          : ui.Gradient.linear(
              const Offset(145, -158),
              const Offset(-22, 156),
              [
                Color.fromARGB((0.78 * a * 255).round(), 176, 189, 209),
                Color.fromARGB((0.66 * a * 255).round(), 138, 150, 176),
                Color.fromARGB((0.78 * a * 255).round(), 166, 181, 204),
              ],
            );
      canvas.drawPath(path, Paint()..shader = fill);

      // Specular sheen sweeps, clipped to the arm by its own path.
      for (final (p, strength) in [(sheen1, 0.44), (sheen2, 0.22)]) {
        if (p <= 0 || p >= 1) continue;
        final sp = _easeInOutCubic(p);
        final sx = -350 + 700 * sp;
        canvas.drawPath(
          path,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(sx - 105, -185),
              Offset(sx + 105, 185),
              [
                const Color.fromRGBO(255, 255, 255, 0.0),
                Color.fromRGBO(255, 255, 255, strength * a),
                const Color.fromRGBO(255, 255, 255, 0.0),
              ],
            ),
        );
      }

      final rimStart = light ? const Offset(-178, -158) : const Offset(178, -158);
      final rimEnd = light ? const Offset(44, 156) : const Offset(-44, 156);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.3
          ..shader = ui.Gradient.linear(
            rimStart,
            rimEnd,
            light
                ? [
                    Color.fromRGBO(255, 255, 255, 0.90 * a),
                    Color.fromRGBO(227, 235, 247, 0.38 * a),
                    Color.fromRGBO(245, 250, 255, 0.68 * a),
                  ]
                : [
                    Color.fromRGBO(247, 250, 255, 0.66 * a),
                    Color.fromRGBO(209, 219, 240, 0.24 * a),
                    Color.fromRGBO(237, 245, 255, 0.50 * a),
                  ],
          ),
      );
      canvas.restore();
    }

    final lDx = -76.0 * (1 - pLeft);
    final lDy = -96.0 * (1 - pLeft);
    final lRot = -0.055 * (1 - pLeft);
    final rDx = 76.0 * (1 - pRight);
    final rDy = -96.0 * (1 - pRight);
    final rRot = 0.055 * (1 - pRight);

    drawArm(
      right,
      dx: rDx,
      dy: rDy,
      rot: rRot,
      a: rightAlpha,
      light: false,
    );
    drawArm(
      left,
      dx: lDx,
      dy: lDy,
      rot: lRot,
      a: leftAlpha,
      light: true,
    );

    // Overlap: the front arm's lower triangle catches a soft refraction using
    // the exact translated + rotated geometry of both moving arms.
    final overlap = math.min(leftAlpha, rightAlpha) * _easeOutCubic(_norm(t, 0.52, 1.08));
    if (overlap > 0.01) {
      final mLeft = Matrix4.identity()
        ..translateByDouble(lDx, lDy, 0.0, 1.0)
        ..rotateZ(lRot);
      final mRight = Matrix4.identity()
        ..translateByDouble(rDx, rDy, 0.0, 1.0)
        ..rotateZ(rRot);
      canvas.save();
      canvas.clipPath(_roundedPoly(left, 15).transform(mLeft.storage));
      canvas.clipPath(_roundedPoly(right, 15).transform(mRight.storage));
      canvas.drawRect(
        const Rect.fromLTRB(-100, 32, 100, 160),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, 32),
            const Offset(0, 156),
            [
              Color.fromRGBO(194, 204, 224, 0.34 * overlap),
              Color.fromRGBO(240, 245, 255, 0.44 * overlap),
            ],
          ),
      );
      canvas.drawLine(
        const Offset(0, 48),
        const Offset(-44, 156),
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, 0.58 * overlap)
          ..strokeWidth = 1.8,
      );
      canvas.restore();
    }
  }

  void _diamond(Canvas canvas, double t, double alpha) {
    final p = _norm(t, 0.08, 0.78);
    if (p <= 0.001) return;
    var scale = _easeOutBackSoft(p);
    final rot = -0.26 * (1 - _easeOutExpo(p));
    final pulse = 1 + 0.028 * math.sin(math.max(0.0, t - 1.3) * 2.6) * _norm(t, 1.3, 1.8);
    scale *= pulse;
    final a = _easeOutCubic(_norm(t, 0.08, 0.42)) * alpha;
    const r = 33.0;

    canvas.save();
    canvas.translate(0, -110);
    canvas.rotate(rot);
    canvas.scale(scale, scale);

    final diamond = _roundedPoly(const [Offset(0, -r), Offset(r, 0), Offset(0, r), Offset(-r, 0)], 4.5);

    canvas.drawPath(
      diamond.shift(const Offset(0, 8)),
      Paint()..color = Color.fromRGBO(10, 8, 23, 0.32 * a),
    );
    canvas.drawPath(
      diamond,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-r, -r),
          const Offset(r, r),
          [
            Color.fromRGBO(230, 219, 250, 0.98 * a),
            Color.fromRGBO(190, 174, 222, 0.95 * a),
            Color.fromRGBO(135, 115, 179, 0.95 * a),
          ],
        ),
    );

    // Facets: a light upper-left and a shadowed lower-right face.
    final upperLeft = Path()
      ..moveTo(0, -r)
      ..lineTo(0, 0)
      ..lineTo(-r, 0)
      ..close();
    canvas.drawPath(upperLeft, Paint()..color = Color.fromRGBO(255, 255, 255, 0.34 * a));
    final lowerRight = Path()
      ..moveTo(r, 0)
      ..lineTo(0, r)
      ..lineTo(0, 0)
      ..close();
    canvas.drawPath(lowerRight, Paint()..color = Color.fromRGBO(71, 51, 112, 0.24 * a));
    final ri = r * 0.42;
    final table = Path()
      ..moveTo(0, -ri)
      ..lineTo(ri, 0)
      ..lineTo(0, ri)
      ..lineTo(-ri, 0)
      ..close();
    canvas.drawPath(table, Paint()..color = Color.fromRGBO(245, 237, 255, 0.36 * a));

    canvas.drawPath(
      diamond,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Color.fromRGBO(255, 250, 255, 0.66 * a),
    );
    canvas.restore();
  }

  void _hairline(Canvas canvas, double t, double alpha) {
    final p = _easeOutExpo(_norm(t, 1.08, 1.78));
    if (p <= 0.005) return;
    final w = 132.0 * p;
    canvas.drawLine(
      Offset(-w, 228),
      Offset(w, 228),
      Paint()
        ..strokeWidth = 1.5
        ..shader = ui.Gradient.linear(
          Offset(-w, 228),
          Offset(w, 228),
          [
            const Color.fromRGBO(190, 174, 222, 0.0),
            Color.fromRGBO(190, 174, 222, 0.52 * p * alpha),
            const Color.fromRGBO(190, 174, 222, 0.0),
          ],
          [0.0, 0.5, 1.0],
        ),
    );
  }

  void _text(Canvas canvas, double t, double alpha) {
    final style = (scene._text ?? const TextStyle()).merge(AppType.wordmark(color: VeldezMotion.mistLight));
    _tracked(
      canvas,
      VeldezMotion.wordmark,
      t,
      alpha,
      start: 1.06,
      end: 1.88,
      baseY: 260,
      size: VeldezMotion.wordmarkSize,
      trackingFrom: 34,
      trackingTo: 22,
      rise: 30,
      opacity: 1.0,
      style: style,
      color: const Color(0xFFE8EBF2),
      weight: FontWeight.w600,
      clipTopPad: 16,
      clipBotPad: 98,
    );
    _tracked(
      canvas,
      VeldezMotion.subtitle,
      t,
      alpha,
      start: 1.26,
      end: 2.08,
      baseY: 364,
      size: VeldezMotion.subtitleSize,
      trackingFrom: 22,
      trackingTo: 16,
      rise: 20,
      opacity: 0.90,
      style: style,
      color: const Color(0xFFBAC3D4),
      weight: FontWeight.w500,
      clipTopPad: 12,
      clipBotPad: 52,
    );
  }

  void _tracked(
    Canvas canvas,
    String text,
    double t,
    double alpha, {
    required double start,
    required double end,
    required double baseY,
    required double size,
    required double trackingFrom,
    required double trackingTo,
    required double rise,
    required double opacity,
    required TextStyle style,
    required Color color,
    required FontWeight weight,
    required double clipTopPad,
    required double clipBotPad,
  }) {
    final p = _easeOutExpo(_norm(t, start, end));
    if (p <= 0.004) return;
    final a = _easeOutCubic(_norm(t, start, start + 0.5)) * opacity * alpha;
    final tracking = trackingFrom - (trackingFrom - trackingTo) * p;
    final charStyle = style.copyWith(
      fontSize: size,
      letterSpacing: 0,
      color: color.withValues(alpha: a),
      fontWeight: weight,
    );
    final painters = [
      for (var i = 0; i < text.length; i++)
        TextPainter(
          text: TextSpan(text: text[i], style: charStyle),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout(),
    ];
    final totalW = painters.fold<double>(0, (sum, tp) => sum + tp.width) +
        (painters.length > 1 ? tracking * (painters.length - 1) : 0.0);
    var x = -totalW / 2.0;
    final y = baseY + rise * (1 - p);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-540, baseY - clipTopPad, 540, baseY + clipBotPad));
    for (final tp in painters) {
      tp.paint(canvas, Offset(x, y));
      x += tp.width + tracking;
    }
    canvas.restore();
  }

  static Path _roundedPoly(List<Offset> pts, double radius) {
    final path = Path();
    final n = pts.length;
    for (var i = 0; i < n; i++) {
      final prev = pts[(i - 1 + n) % n];
      final curr = pts[i];
      final next = pts[(i + 1) % n];
      final v1 = prev - curr;
      final v2 = next - curr;
      final l1 = v1.distance;
      final l2 = v2.distance;
      final r = math.min(radius, math.min(l1 * 0.4, l2 * 0.4));
      final p1 = curr + v1 / l1 * r;
      final p2 = curr + v2 / l2 * r;
      if (i == 0) {
        path.moveTo(p1.dx, p1.dy);
      } else {
        path.lineTo(p1.dx, p1.dy);
      }
      path.quadraticBezierTo(curr.dx, curr.dy, p2.dx, p2.dy);
    }
    path.close();
    return path;
  }

  static double _norm(double t, double a, double b) => b <= a ? (t >= b ? 1 : 0) : ((t - a) / (b - a)).clamp(0.0, 1.0).toDouble();
  static double _easeOutExpo(double x) =>
      x <= 0 ? 0 : x >= 1 ? 1 : ((1 - math.pow(2, -9.5 * x)) / (1 - math.pow(2, -9.5))).toDouble();
  static double _easeOutCubic(double x) => (1 - math.pow(1 - x, 3)).toDouble();
  static double _easeInOutCubic(double x) => (x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2).toDouble();
  static double _easeInOutQuint(double x) => (x < 0.5 ? 16 * math.pow(x, 5) : 1 - math.pow(-2 * x + 2, 5) / 2).toDouble();
  static double _easeInQuart(double x) => math.pow(x, 4).toDouble();
  static double _easeOutBackSoft(double x) {
    final t = x - 1;
    return 1 + t * t * (1.95 * t + 0.95);
  }

  @override
  bool shouldRepaint(VeldezPainter old) => old.scene != scene || old.cover != cover || old.progress != progress;
}
