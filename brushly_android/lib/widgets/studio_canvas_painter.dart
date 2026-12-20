import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../data/presets.dart';
import '../models/studio_models.dart';

class StudioCanvasPainter extends CustomPainter {
  const StudioCanvasPainter({
    required this.canvasSize,
    required this.layers,
    required this.bgMode,
    required this.zoomDisplay,
    required this.grid,
    required this.manga,
    required this.rulerMode,
    required this.rulerColor,
    required this.symmetryMode,
    required this.symmetryColor,
    required this.radialDivisions,
    required this.straightAngleRad,
    this.activePath,
    this.activePaint,
    this.selectionPath,
    this.marchingPhase = 0,
    this.eyedropperPos,
    this.eyedropperColor,
  });

  final Size canvasSize;
  final List<StudioLayer> layers;
  final CanvasBgMode bgMode;
  final ZoomDisplayMode zoomDisplay;
  final GridSettings grid;
  final MangaSettings manga;
  final RulerMode rulerMode;
  final Color rulerColor;
  final SymmetryMode symmetryMode;
  final Color symmetryColor;
  final int radialDivisions;
  final double straightAngleRad;
  final Path? activePath;
  final Paint? activePaint;
  final Path? selectionPath;
  final double marchingPhase;
  final Offset? eyedropperPos;
  final Color? eyedropperColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & canvasSize;

    // 1. Background mode
    _drawBackground(canvas, rect);

    // 2. Layers stack with blend modes, opacity, transforms
    canvas.save();
    canvas.clipRect(rect);

    for (var i = 0; i < layers.length; i++) {
      final layer = layers[i];
      if (!layer.visible || layer.image == null) continue;

      final paint = Paint()
        ..color = Colors.white.withValues(alpha: layer.opacity.clamp(0.0, 1.0).toDouble())
        ..blendMode = resolveBlendMode(layer.blendModeId)
        ..filterQuality = zoomDisplay == ZoomDisplayMode.pixelated
            ? FilterQuality.none
            : FilterQuality.medium;

      canvas.save();
      canvas.translate(
        canvasSize.width / 2 + layer.offsetX,
        canvasSize.height / 2 + layer.offsetY,
      );
      canvas.rotate(layer.rotation);
      canvas.scale(layer.scale);
      canvas.translate(-canvasSize.width / 2, -canvasSize.height / 2);

      canvas.drawImageRect(
        layer.image!,
        Rect.fromLTWH(
          0,
          0,
          layer.image!.width.toDouble(),
          layer.image!.height.toDouble(),
        ),
        rect,
        paint,
      );
      canvas.restore();
    }

    // Active shape / stroke preview
    if (activePath != null && activePaint != null) {
      canvas.drawPath(activePath!, activePaint!);
    }

    canvas.restore();

    // 3. Grid overlay
    if (grid.enabled) _drawGrid(canvas, rect);

    // 4. Manga manuscript guides
    if (manga.enabled) _drawMangaGuides(canvas, rect);

    // 5. Ruler & Symmetry guides
    if (rulerMode != RulerMode.off) _drawRulerOverlay(canvas, rect);
    if (symmetryMode != SymmetryMode.off) _drawSymmetryOverlay(canvas, rect);

    // 6. Selection marching ants
    if (selectionPath != null) _drawMarchingAnts(canvas, selectionPath!);

    // 7. Eyedropper crosshair indicator on exact sampled pixel
    if (eyedropperPos != null && eyedropperColor != null) {
      _drawEyedropperCrosshair(canvas, eyedropperPos!, eyedropperColor!);
    }
  }

  void _drawEyedropperCrosshair(Canvas canvas, Offset pt, Color color) {
    final radius = math.max(18.0, canvasSize.shortestSide * 0.025);
    canvas.drawCircle(
      pt,
      radius,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );
    canvas.drawCircle(
      pt,
      radius + 3,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0,
    );
    canvas.drawLine(
      Offset(pt.dx - radius * 0.7, pt.dy),
      Offset(pt.dx + radius * 0.7, pt.dy),
      Paint()
        ..color = Colors.black87
        ..strokeWidth = 1.6,
    );
    canvas.drawLine(
      Offset(pt.dx, pt.dy - radius * 0.7),
      Offset(pt.dx, pt.dy + radius * 0.7),
      Paint()
        ..color = Colors.black87
        ..strokeWidth = 1.6,
    );
  }

  void _drawBackground(Canvas canvas, Rect rect) {
    switch (bgMode) {
      case CanvasBgMode.white:
        canvas.drawRect(rect, Paint()..color = Colors.white);
      case CanvasBgMode.transparent:
        break;
      case CanvasBgMode.checkerLight:
        _drawChecker(canvas, rect, const Color(0xFFFFFFFF), const Color(0xFFE5E7EB));
      case CanvasBgMode.checkerDark:
        _drawChecker(canvas, rect, const Color(0xFF2B303A), const Color(0xFF1E222A));
    }
  }

  void _drawChecker(Canvas canvas, Rect rect, Color c1, Color c2) {
    canvas.drawRect(rect, Paint()..color = c1);
    final p2 = Paint()..color = c2;
    const cell = 24.0;
    for (double y = 0; y < rect.height; y += cell) {
      for (double x = 0; x < rect.width; x += cell) {
        if ((((x / cell).floor() + (y / cell).floor()) % 2) == 1) {
          canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), p2);
        }
      }
    }
  }

  void _drawGrid(Canvas canvas, Rect rect) {
    final step = grid.spacing.clamp(12.0, 256.0).toDouble();
    final mainPaint = Paint()
      ..color = Color(grid.colorValue).withValues(alpha: grid.opacity)
      ..strokeWidth = 1.2;
    final subPaint = Paint()
      ..color = Color(grid.colorValue).withValues(alpha: grid.opacity * 0.45)
      ..strokeWidth = 0.7;

    for (double x = 0; x <= rect.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, rect.height), mainPaint);
      if (grid.subdivisions > 1) {
        final sub = step / grid.subdivisions;
        for (var s = 1; s < grid.subdivisions; s++) {
          final sx = x + s * sub;
          if (sx < rect.width) {
            canvas.drawLine(Offset(sx, 0), Offset(sx, rect.height), subPaint);
          }
        }
      }
    }
    for (double y = 0; y <= rect.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(rect.width, y), mainPaint);
      if (grid.subdivisions > 1) {
        final sub = step / grid.subdivisions;
        for (var s = 1; s < grid.subdivisions; s++) {
          final sy = y + s * sub;
          if (sy < rect.height) {
            canvas.drawLine(Offset(0, sy), Offset(rect.width, sy), subPaint);
          }
        }
      }
    }
  }

  void _drawMangaGuides(Canvas canvas, Rect rect) {
    final bleedRect = rect.deflate(manga.bleed);
    final trimRect = rect.deflate(manga.trim);
    final innerRect = rect.deflate(manga.inner);

    canvas.drawRect(
      bleedRect,
      Paint()
        ..color = Colors.redAccent.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawRect(
      trimRect,
      Paint()
        ..color = Colors.blueAccent.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawRect(
      innerRect,
      Paint()
        ..color = Colors.indigo.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  void _drawRulerOverlay(Canvas canvas, Rect rect) {
    final cx = rect.width / 2;
    final cy = rect.height / 2;
    final p = Paint()
      ..color = rulerColor.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;

    switch (rulerMode) {
      case RulerMode.off:
        break;
      case RulerMode.straight:
        final len = rect.longestSide;
        final dx = math.cos(straightAngleRad) * len;
        final dy = math.sin(straightAngleRad) * len;
        canvas.drawLine(Offset(cx - dx, cy - dy), Offset(cx + dx, cy + dy), p);
      case RulerMode.circular:
        for (final r in [rect.shortestSide * 0.16, rect.shortestSide * 0.3, rect.shortestSide * 0.42]) {
          canvas.drawCircle(Offset(cx, cy), r, p);
        }
      case RulerMode.elliptical:
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(cx, cy),
            width: rect.width * 0.68,
            height: rect.height * 0.48,
          ),
          p,
        );
      case RulerMode.radial:
        final maxR = rect.longestSide;
        for (var i = 0; i < 16; i++) {
          final a = (i * math.pi) / 8;
          canvas.drawLine(
            Offset(cx, cy),
            Offset(cx + math.cos(a) * maxR, cy + math.sin(a) * maxR),
            p,
          );
        }
    }
  }

  void _drawSymmetryOverlay(Canvas canvas, Rect rect) {
    final cx = rect.width / 2;
    final cy = rect.height / 2;
    final p = Paint()
      ..color = symmetryColor.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;

    switch (symmetryMode) {
      case SymmetryMode.off:
        break;
      case SymmetryMode.vertical:
        canvas.drawLine(Offset(cx, 0), Offset(cx, rect.height), p);
      case SymmetryMode.quad:
        canvas.drawLine(Offset(cx, 0), Offset(cx, rect.height), p);
        canvas.drawLine(Offset(0, cy), Offset(rect.width, cy), p);
      case SymmetryMode.kaleidoscope:
        final n = radialDivisions.clamp(3, 16).toInt();
        final r = rect.longestSide;
        for (var i = 0; i < n; i++) {
          final a = (2 * math.pi * i) / n;
          canvas.drawLine(
            Offset(cx, cy),
            Offset(cx + math.cos(a) * r, cy + math.sin(a) * r),
            p,
          );
        }
      case SymmetryMode.perspective:
        for (var i = -5; i <= 5; i++) {
          canvas.drawLine(
            Offset(cx, cy * 0.8),
            Offset(cx + i * rect.width * 0.18, rect.height),
            p,
          );
        }
        canvas.drawLine(Offset(0, cy * 0.8), Offset(rect.width, cy * 0.8), p);
      case SymmetryMode.isometric:
        const step = 72.0;
        for (double i = -rect.height; i < rect.width + rect.height; i += step) {
          canvas.drawLine(Offset(i, 0), Offset(i + rect.height * 1.732, rect.height), p);
          canvas.drawLine(Offset(i, 0), Offset(i - rect.height * 1.732, rect.height), p);
        }
    }
  }

  void _drawMarchingAnts(Canvas canvas, Path path) {
    final white = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    final black = Paint()
      ..color = Colors.black87
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawPath(path, white);
    for (final metric in path.computeMetrics()) {
      for (double d = marchingPhase % 16; d < metric.length; d += 16) {
        final seg = metric.extractPath(d, math.min(d + 8, metric.length));
        canvas.drawPath(seg, black);
      }
    }
  }

  @override
  bool shouldRepaint(covariant StudioCanvasPainter oldDelegate) => true;
}

/// Renders an ui.Image onto a fresh canvas buffer with optional new layer drawing.
Future<ui.Image> createBlankImage(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder, Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
  final picture = recorder.endRecording();
  final img = await picture.toImage(width, height);
  picture.dispose();
  return img;
}
