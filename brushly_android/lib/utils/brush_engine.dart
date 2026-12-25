import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/studio_models.dart';

/// Deterministic procedural dab/stamp brush engine for Brushly.
/// Drives expressive Scatter, Size/Opacity Jitter, Flow build-up,
/// Paper Grain/Speckle (Pencil/Charcoal), Bristle Rake (Oil/Acrylic),
/// Watercolor Bloom, Screentone dots, and rotating Star Sparkles.
/// Seeded deterministically so live previews match committed strokes identically.
class BrushEngine {
  static bool shouldUseDabEngine(BrushPreset brush) {
    return brush.isSpecial ||
        brush.scatter > 0.02 ||
        brush.jitter > 0.02 ||
        brush.grain > 0.04 ||
        brush.flow < 0.96;
  }

  /// Fast deterministic hash in [0, 1).
  static double _hash(int seed, int index, int salt) {
    var x = seed * 374761393 + index * 668265263 + salt * 2147483647;
    x = (x ^ (x >> 13)) * 1274126177;
    x = x ^ (x >> 16);
    return (x & 0x7FFFFFFF) / 0x7FFFFFFF;
  }

  static void paintDabStroke({
    required Canvas canvas,
    required List<Offset> pts,
    required BrushPreset brush,
    required Color color,
    required double brushSize,
    required double opacity,
    required bool isEraser,
    StabilizerSettings? stabilizer,
    List<double>? timestampsMs,
    List<double>? pressures,
    List<double>? tilts,
    int seed = 1337,
  }) {
    if (pts.isEmpty) return;

    final spacingFrac = brush.spacing.clamp(0.05, 0.9).toDouble();
    final baseStep = math.max(1.2, brushSize * spacingFrac);
    final baseAlpha = (opacity * brush.opacity * brush.flow.clamp(0.15, 1.0).toDouble())
        .clamp(0.03, 1.0)
        .toDouble();

    final basePaint = Paint()
      ..isAntiAlias = stabilizer?.smoothEdges ?? true
      ..style = PaintingStyle.fill
      ..blendMode = isEraser ? BlendMode.clear : BlendMode.srcOver;

    if (!isEraser && brush.hardness < 0.65 && brush.category != 'Sketch') {
      final blurSigma = ((1.0 - brush.hardness) * brushSize * 0.28)
          .clamp(0.5, 16.0)
          .toDouble();
      basePaint.maskFilter = MaskFilter.blur(BlurStyle.normal, blurSigma);
    }

    // Build cumulative arc length for smooth taper calculation.
    final segLen = <double>[0.0];
    for (var i = 1; i < pts.length; i++) {
      segLen.add(segLen.last + (pts[i] - pts[i - 1]).distance);
    }
    final totalLen = segLen.last;

    var dabIndex = 0;
    if (pts.length == 1 || totalLen < 0.5) {
      _drawSingleDab(
        canvas: canvas,
        pos: pts.first,
        tangentAngle: 0,
        radius: math.max(0.8, brushSize * 0.5),
        alpha: baseAlpha,
        brush: brush,
        color: color,
        paint: basePaint,
        isEraser: isEraser,
        seed: seed,
        dabIndex: 0,
      );
      return;
    }

    final useFade = stabilizer?.forceFade ?? false;
    final fadeStartFrac = (stabilizer?.fadeStart ?? 30) / 100.0 * 0.45;
    final fadeEndFrac = (stabilizer?.fadeEnd ?? 30) / 100.0 * 0.45;
    final useSpeed = (stabilizer?.speedAffectsWidth ?? false) &&
        timestampsMs != null &&
        timestampsMs.length == pts.length;
    final speedSens = (stabilizer?.speedSensitivity ?? 0.65).clamp(0.1, 1.0).toDouble();
    final hasStylusPressure = (stabilizer?.stylusPressure ?? true) &&
        pressures != null &&
        pressures.length == pts.length;
    final hasStylusOpacity = (stabilizer?.stylusOpacity ?? true) &&
        pressures != null &&
        pressures.length == pts.length;
    final hasStylusTilt = (stabilizer?.stylusTilt ?? true) &&
        tilts != null &&
        tilts.length == pts.length;

    var carry = 0.0;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1];
      final b = pts[i];
      final dx = b.dx - a.dx;
      final dy = b.dy - a.dy;
      final dist = math.sqrt(dx * dx + dy * dy);
      if (dist < 0.001) continue;
      final angle = math.atan2(dy, dx);

      var speedMult = 1.0;
      if (useSpeed) {
        final dt = math.max(1.0, timestampsMs[i] - timestampsMs[i - 1]);
        final pxPerMs = dist / dt;
        final normSpeed = (pxPerMs / 2.2).clamp(0.0, 1.0).toDouble();
        speedMult = (1.12 - normSpeed * 0.62 * speedSens).clamp(0.35, 1.15).toDouble();
      }

      var d = carry;
      while (d <= dist) {
        final tSeg = d / dist;
        final arcPos = segLen[i - 1] + d;
        final u = totalLen > 0.001 ? (arcPos / totalLen).clamp(0.0, 1.0).toDouble() : 0.5;

        var taperMult = 1.0;
        if (useFade) {
          if (fadeStartFrac > 0.01 && u < fadeStartFrac) {
            taperMult = math.min(taperMult, (u / fadeStartFrac).clamp(0.15, 1.0).toDouble());
          }
          if (fadeEndFrac > 0.01 && (1.0 - u) < fadeEndFrac) {
            taperMult = math.min(taperMult, ((1.0 - u) / fadeEndFrac).clamp(0.15, 1.0).toDouble());
          }
        }

        final cx = a.dx + dx * tSeg;
        final cy = a.dy + dy * tSeg;

        // Deterministic Scatter offset perpendicular & radial.
        var sx = 0.0;
        var sy = 0.0;
        if (brush.scatter > 0.01) {
          final scatterR = brush.scatter * brushSize * 1.15;
          final r1 = _hash(seed, dabIndex, 1) * 2.0 - 1.0;
          final r2 = _hash(seed, dabIndex, 2) * 2.0 - 1.0;
          sx = r1 * scatterR;
          sy = r2 * scatterR;
        }

        // Deterministic Size & Opacity Jitter.
        var sizeJitter = 1.0;
        var alphaJitter = 1.0;
        if (brush.jitter > 0.01) {
          final rSize = _hash(seed, dabIndex, 3) * 2.0 - 1.0;
          final rAlpha = _hash(seed, dabIndex, 4);
          sizeJitter = (1.0 + rSize * 0.55 * brush.jitter).clamp(0.32, 1.65).toDouble();
          alphaJitter = (1.0 - rAlpha * 0.45 * brush.jitter).clamp(0.35, 1.0).toDouble();
        }

        // Hardware stylus pressure & tilt curves (only active when real stylus samples exist).
        var stylusSizeMult = 1.0;
        var stylusAlphaMult = 1.0;
        if (hasStylusPressure) {
          final p0 = pressures[i - 1];
          final p1 = pressures[i];
          final p = (p0 + (p1 - p0) * tSeg).clamp(0.05, 1.0).toDouble();
          final curved = math.pow(p, 0.85).toDouble();
          stylusSizeMult = (0.22 + 0.98 * curved).clamp(0.22, 1.2).toDouble();
        }
        if (hasStylusOpacity) {
          final p0 = pressures[i - 1];
          final p1 = pressures[i];
          final p = (p0 + (p1 - p0) * tSeg).clamp(0.05, 1.0).toDouble();
          stylusAlphaMult = (0.28 + 0.72 * p).clamp(0.28, 1.0).toDouble();
        }
        if (hasStylusTilt) {
          final t0 = tilts[i - 1];
          final t1 = tilts[i];
          final tiltRad = (t0 + (t1 - t0) * tSeg).clamp(0.0, 1.35).toDouble();
          // Tilting stylus sideways gently widens graphite/charcoal/paint strokes for shading.
          if (tiltRad > 0.35 && (brush.category == 'Sketch' || brush.grain >= 0.4)) {
            stylusSizeMult *= (1.0 + ((tiltRad - 0.35) / 1.0) * 0.85).clamp(1.0, 1.85).toDouble();
            stylusAlphaMult *= (1.0 - ((tiltRad - 0.35) / 1.0) * 0.25).clamp(0.65, 1.0).toDouble();
          }
        }

        final radius = math.max(
          0.7,
          brushSize * 0.5 * (hasStylusPressure ? stylusSizeMult : speedMult) * taperMult * sizeJitter,
        );
        final alpha = (baseAlpha * alphaJitter * stylusAlphaMult).clamp(0.02, 1.0).toDouble();

        _drawSingleDab(
          canvas: canvas,
          pos: Offset(cx + sx, cy + sy),
          tangentAngle: angle,
          radius: radius,
          alpha: alpha,
          brush: brush,
          color: color,
          paint: basePaint,
          isEraser: isEraser,
          seed: seed,
          dabIndex: dabIndex,
        );

        dabIndex++;
        d += baseStep;
      }
      carry = d - dist;
    }
  }

  static void _drawSingleDab({
    required Canvas canvas,
    required Offset pos,
    required double tangentAngle,
    required double radius,
    required double alpha,
    required BrushPreset brush,
    required Color color,
    required Paint paint,
    required bool isEraser,
    required int seed,
    required int dabIndex,
  }) {
    paint.color = isEraser ? Colors.transparent : color.withValues(alpha: alpha);

    // 1. Special Sparkle Star Stamp
    if (brush.isSpecial && !isEraser) {
      final rot = _hash(seed, dabIndex, 5) * math.pi;
      _drawStar(canvas, pos, radius * 1.15, rot, paint);
      return;
    }

    // 2. Dry Grain / Charcoal / Graphite Pencil Speckle Cluster
    if ((brush.category == 'Sketch' || brush.grain >= 0.48) && !isEraser) {
      final count = (3 + (brush.grain * 6).round()).clamp(3, 9).toInt();
      final speckAlpha = (alpha * (0.45 + (1.0 - brush.grain) * 0.45)).clamp(0.04, 1.0).toDouble();
      paint.color = color.withValues(alpha: speckAlpha);
      for (var k = 0; k < count; k++) {
        final a = _hash(seed, dabIndex * 13 + k, 7) * math.pi * 2;
        final dist = _hash(seed, dabIndex * 13 + k, 8) * radius * 0.92;
        final sr = math.max(
          0.6,
          radius * (0.28 + _hash(seed, dabIndex * 13 + k, 9) * 0.45),
        );
        canvas.drawCircle(
          Offset(pos.dx + math.cos(a) * dist, pos.dy + math.sin(a) * dist),
          sr,
          paint,
        );
      }
      return;
    }

    // 3. Paint Bristle Rake (Oil / Acrylic / Dry Brush)
    if (brush.category == 'Paint' && !isEraser) {
      final bristles = 4;
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(tangentAngle + (_hash(seed, dabIndex, 10) - 0.5) * 0.25);
      for (var b = 0; b < bristles; b++) {
        final frac = (b / (bristles - 1)) - 0.5;
        final yOff = frac * radius * 1.4;
        final len = radius * (1.2 + _hash(seed, dabIndex * 7 + b, 11) * 0.7);
        final thick = math.max(0.8, radius * (0.34 - brush.grain * 0.12));
        final bAlpha = (alpha * (0.62 + _hash(seed, dabIndex * 7 + b, 12) * 0.38))
            .clamp(0.05, 1.0)
            .toDouble();
        paint.color = color.withValues(alpha: bAlpha);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(0, yOff), width: len, height: thick),
          paint,
        );
      }
      canvas.restore();
      return;
    }

    // 4. Watercolor Bloom (soft translucent core + subtle pigment rim)
    if (brush.category == 'Watercolor' && !isEraser) {
      paint.color = color.withValues(alpha: (alpha * 0.52).clamp(0.02, 1.0).toDouble());
      canvas.drawCircle(pos, radius, paint);
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, radius * 0.18)
        ..color = color.withValues(alpha: (alpha * 0.28).clamp(0.02, 1.0).toDouble());
      canvas.drawCircle(pos, radius * 0.92, paint);
      paint.style = PaintingStyle.fill;
      return;
    }

    // 5. Default Expressive Round Dab (Airbrush / Screentone / Scatter / Jitter)
    canvas.drawCircle(pos, radius, paint);
  }

  static void _drawStar(Canvas canvas, Offset c, double r, double rot, Paint paint) {
    final p = Path();
    const spikes = 4;
    final inner = r * 0.26;
    for (var i = 0; i < spikes * 2; i++) {
      final a = rot + (i * math.pi) / spikes;
      final rad = i.isEven ? r : inner;
      final pt = Offset(c.dx + math.cos(a) * rad, c.dy + math.sin(a) * rad);
      if (i == 0) {
        p.moveTo(pt.dx, pt.dy);
      } else {
        p.lineTo(pt.dx, pt.dy);
      }
    }
    p.close();
    canvas.drawPath(p, paint);
  }
}
