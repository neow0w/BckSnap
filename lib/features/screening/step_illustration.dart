import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

enum StepVisual { bend, zero, place, read }

/// A small drawn picture for one scoliometer step.
class StepIllustration extends StatelessWidget {
  final StepVisual kind;
  final int level; // index in BackLevels.all (place / read)
  final int? fromLevel; // previous level: shows the phone being lifted

  const StepIllustration({
    super.key,
    required this.kind,
    this.level = 0,
    this.fromLevel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return AspectRatio(
      aspectRatio: 1.25,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dark
              ? theme.colorScheme.surfaceContainerHighest
              : AppColors.tonal,
          borderRadius: BorderRadius.circular(20),
        ),
        child: CustomPaint(
          painter: _StepPainter(
            kind: kind,
            level: level,
            fromLevel: fromLevel,
            accent: dark ? theme.colorScheme.primary : AppColors.primary,
            ink: theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _StepPainter extends CustomPainter {
  final StepVisual kind;
  final int level;
  final int? fromLevel;
  final Color accent;
  final Color ink;

  const _StepPainter({
    required this.kind,
    required this.level,
    required this.fromLevel,
    required this.accent,
    required this.ink,
  });

  // 12 thoracic + 5 lumbar vertebrae, split into the four measured levels.
  static const _count = 17;
  static const _ranges = [(0, 3), (4, 8), (9, 12), (13, 16)];

  @override
  void paint(Canvas canvas, Size size) {
    switch (kind) {
      case StepVisual.bend:
        _bend(canvas, size);
      case StepVisual.zero:
        _zero(canvas, size);
      case StepVisual.place:
      case StepVisual.read:
        _back(canvas, size);
    }
  }

  // ---- drawing helpers --------------------------------------------------------

  Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Paint _fill(Color c) => Paint()
    ..color = c
    ..style = PaintingStyle.fill;

  void _text(Canvas canvas, String s, Offset center, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  void _dashed(Canvas canvas, Offset a, Offset b, Paint p) {
    const dash = 6.0, gap = 5.0;
    final total = (b - a).distance;
    final dir = (b - a) / total;
    var d = 0.0;
    while (d < total) {
      final e = math.min(d + dash, total);
      canvas.drawLine(a + dir * d, a + dir * e, p);
      d += dash + gap;
    }
  }

  void _arrow(Canvas canvas, Offset from, Offset to, Paint p) {
    canvas.drawLine(from, to, p);
    final ang = math.atan2(to.dy - from.dy, to.dx - from.dx);
    for (final side in [-1, 1]) {
      final a = ang + math.pi - side * 0.5;
      canvas.drawLine(to, to + Offset(math.cos(a), math.sin(a)) * 9, p);
    }
  }

  void _phone(Canvas canvas, Rect r, {String? text, bool outlineOnly = false}) {
    final body = RRect.fromRectAndRadius(r, Radius.circular(r.height * 0.2));
    if (outlineOnly) {
      canvas.drawRRect(body, _stroke(ink.withValues(alpha: 0.4), 2));
      return;
    }
    canvas.drawRRect(body, _fill(ink.withValues(alpha: 0.85)));
    final screen = RRect.fromRectAndRadius(
      r.deflate(r.height * 0.1),
      Radius.circular(r.height * 0.12),
    );
    canvas.drawRRect(screen, _fill(accent));
    if (text != null) {
      _text(canvas, text, r.center, r.height * 0.38, Colors.white);
    }
  }

  // ---- step 1: Adam's forward bend -------------------------------------------

  void _bend(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final limb = _stroke(ink, w * 0.032);
    final back = _stroke(accent, w * 0.045);
    final hip = Offset(w * 0.30, h * 0.50);
    final shoulder = Offset(w * 0.68, h * 0.50);
    final floorY = h * 0.84;

    canvas.drawLine(
      Offset(w * 0.12, floorY + 6),
      Offset(w * 0.88, floorY + 6),
      _stroke(ink.withValues(alpha: 0.25), 3),
    );
    canvas.drawLine(hip, Offset(w * 0.30, floorY), limb); // legs
    canvas.drawLine(
      Offset(w * 0.30, floorY),
      Offset(w * 0.38, floorY),
      limb,
    ); // feet
    canvas.drawLine(hip, shoulder, back); // flat back
    canvas.drawLine(shoulder, Offset(w * 0.70, h * 0.74), limb); // arm
    canvas.drawCircle(Offset(w * 0.77, h * 0.55), w * 0.05, _fill(ink));
    _dashed(
      canvas,
      Offset(w * 0.26, h * 0.36),
      Offset(w * 0.72, h * 0.36),
      _stroke(accent.withValues(alpha: 0.6), 2),
    );
    _text(canvas, 'Back flat', Offset(w * 0.49, h * 0.27), h * 0.075, accent);
  }

  // ---- step 2: set zero on a flat surface ------------------------------------

  void _zero(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final tableTop = h * 0.66;
    final tableColor = ink.withValues(alpha: 0.25);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.10, tableTop, w * 0.80, h * 0.07),
        const Radius.circular(8),
      ),
      _fill(tableColor),
    );
    for (final x in [w * 0.18, w * 0.82]) {
      canvas.drawLine(
        Offset(x, tableTop + h * 0.07),
        Offset(x, h * 0.92),
        _stroke(tableColor, 5),
      );
    }
    _phone(
      canvas,
      Rect.fromLTWH(w * 0.27, tableTop - h * 0.17, w * 0.46, h * 0.17),
      text: '0.0°',
    );
    _text(canvas, 'Flat and still', Offset(w / 2, h * 0.25), h * 0.08, accent);
  }

  // ---- place / read on the back ----------------------------------------------

  void _back(Canvas canvas, Size s) {
    final w = s.width, h = s.height, cx = w / 2;
    final idx = level.clamp(0, _ranges.length - 1).toInt();

    final torso = Path()
      ..moveTo(cx - w * 0.30, h * 0.08)
      ..lineTo(cx + w * 0.30, h * 0.08)
      ..quadraticBezierTo(cx + w * 0.34, h * 0.5, cx + w * 0.22, h * 0.95)
      ..lineTo(cx - w * 0.22, h * 0.95)
      ..quadraticBezierTo(cx - w * 0.34, h * 0.5, cx - w * 0.30, h * 0.08)
      ..close();
    canvas.drawPath(torso, _fill(ink.withValues(alpha: 0.06)));
    canvas.drawPath(torso, _stroke(ink.withValues(alpha: 0.25), 2));

    // Shoulder blades.
    final blade = _fill(ink.withValues(alpha: 0.10));
    for (final dx in [-0.15, 0.15]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx + w * dx, h * 0.30),
          width: w * 0.17,
          height: h * 0.26,
        ),
        blade,
      );
    }

    final top = h * 0.12, bottom = h * 0.90;
    final step = (bottom - top) / _count;
    final (a, b) = _ranges[idx];

    // Highlight the level being measured.
    canvas.save();
    canvas.clipPath(torso);
    canvas.drawRect(
      Rect.fromLTRB(0, top + step * a, w, top + step * (b + 1)),
      _fill(accent.withValues(alpha: 0.18)),
    );
    canvas.restore();

    // Spine.
    for (var i = 0; i < _count; i++) {
      final t = i / (_count - 1);
      final vertebra = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, top + step * (i + 0.5)),
          width: w * (0.045 + 0.03 * t),
          height: step * 0.72,
        ),
        const Radius.circular(3),
      );
      final on = i >= a && i <= b;
      canvas.drawRRect(
        vertebra,
        _fill(on ? accent : ink.withValues(alpha: 0.35)),
      );
    }

    double regionY(int k) {
      final (ka, kb) = _ranges[k];
      return top + step * (ka + kb + 1) / 2;
    }

    final pw = h * 0.52, ph = h * 0.19;
    Rect phoneAt(int k) =>
        Rect.fromCenter(center: Offset(cx, regionY(k)), width: pw, height: ph);

    if (kind == StepVisual.place) {
      final from = fromLevel;
      if (from != null) {
        final fi = from.clamp(0, _ranges.length - 1).toInt();
        _phone(canvas, phoneAt(fi), outlineOnly: true); // where it was
        final x = cx + pw / 2 + w * 0.07;
        _arrow(
          canvas,
          Offset(x, regionY(fi)),
          Offset(x, regionY(idx)),
          _stroke(accent, 3),
        );
      } else {
        final y = regionY(idx);
        _arrow(
          canvas,
          Offset(cx - pw / 2 - w * 0.16, y),
          Offset(cx - pw / 2 - w * 0.02, y),
          _stroke(accent, 3),
        );
      }
      _phone(canvas, phoneAt(idx));
    } else {
      final r = phoneAt(idx);
      _phone(canvas, r, text: 'Hold still');
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.inflate(7), Radius.circular(ph * 0.3)),
        _stroke(accent.withValues(alpha: 0.55), 2.5),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.inflate(14), Radius.circular(ph * 0.4)),
        _stroke(accent.withValues(alpha: 0.25), 2),
      );
    }
  }

  @override
  bool shouldRepaint(_StepPainter old) =>
      old.kind != kind ||
      old.level != level ||
      old.fromLevel != fromLevel ||
      old.accent != accent ||
      old.ink != ink;
}
