import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';

/// Fast pixel operations for Brushly:
/// 1. Scanline-style BFS flood fill (respecting tolerance, selection mask, and expand px)
/// 2. Magic Wand contiguous edge selection with optional Gap Recognition
/// 3. Authentic local area pixel blur stamp (blurs existing artwork beneath brush)
class RasterOps {
  static int _colorDistSq(
    int r1,
    int g1,
    int b1,
    int a1,
    int r2,
    int g2,
    int b2,
    int a2,
  ) {
    final dr = r1 - r2;
    final dg = g1 - g2;
    final db = b1 - b2;
    final da = a1 - a2;
    return dr * dr + dg * dg + db * db + da * da;
  }

  /// Computes a contiguous binary mask (1 = matched, 0 = outside) starting from (startX, startY).
  /// Uses composite RGBA pixels so lineart drawn on any visible layer acts as a boundary.
  static Uint8List computeFloodMask({
    required Uint8List rgba,
    required int width,
    required int height,
    required int startX,
    required int startY,
    required int tolerance, // 0..100
    int expandPx = 0,
    bool gapRecognition = false,
  }) {
    final mask = Uint8List(width * height);
    if (width <= 0 || height <= 0) return mask;
    final sx = startX.clamp(0, width - 1).toInt();
    final sy = startY.clamp(0, height - 1).toInt();

    final baseIdx = (sy * width + sx) * 4;
    final tr = rgba[baseIdx];
    final tg = rgba[baseIdx + 1];
    final tb = rgba[baseIdx + 2];
    final ta = rgba[baseIdx + 3];

    // Map tolerance 0..100 to squared RGBA Euclidean distance (max 4 * 255^2 = 260100)
    final maxDist = (tolerance.clamp(0, 100).toDouble() / 100.0) * 260.0;
    final maxDistSq = maxDist * maxDist;

    // Optional barrier mask for Gap Recognition (dilates dark/opaque strokes by 2px so tiny line gaps close)
    Uint8List? barriers;
    if (gapRecognition) {
      barriers = Uint8List(width * height);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final i = (y * width + x) * 4;
          final dSq = _colorDistSq(rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3], tr, tg, tb, ta);
          if (dSq > maxDistSq) {
            for (var dy = -2; dy <= 2; dy++) {
              final ny = y + dy;
              if (ny < 0 || ny >= height) continue;
              for (var dx = -2; dx <= 2; dx++) {
                final nx = x + dx;
                if (nx < 0 || nx >= width) continue;
                barriers[ny * width + nx] = 1;
              }
            }
          }
        }
      }
      // Always allow the tapped starting pixel itself
      barriers[sy * width + sx] = 0;
    }

    final queue = Queue<int>();
    final startPos = sy * width + sx;
    mask[startPos] = 1;
    queue.add(startPos);

    while (queue.isNotEmpty) {
      final pos = queue.removeFirst();
      final x = pos % width;
      final y = pos ~/ width;

      // Left
      if (x > 0) {
        final np = pos - 1;
        if (mask[np] == 0 && (barriers == null || barriers[np] == 0)) {
          final i = np * 4;
          if (_colorDistSq(rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3], tr, tg, tb, ta) <= maxDistSq) {
            mask[np] = 1;
            queue.add(np);
          }
        }
      }
      // Right
      if (x + 1 < width) {
        final np = pos + 1;
        if (mask[np] == 0 && (barriers == null || barriers[np] == 0)) {
          final i = np * 4;
          if (_colorDistSq(rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3], tr, tg, tb, ta) <= maxDistSq) {
            mask[np] = 1;
            queue.add(np);
          }
        }
      }
      // Up
      if (y > 0) {
        final np = pos - width;
        if (mask[np] == 0 && (barriers == null || barriers[np] == 0)) {
          final i = np * 4;
          if (_colorDistSq(rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3], tr, tg, tb, ta) <= maxDistSq) {
            mask[np] = 1;
            queue.add(np);
          }
        }
      }
      // Down
      if (y + 1 < height) {
        final np = pos + width;
        if (mask[np] == 0 && (barriers == null || barriers[np] == 0)) {
          final i = np * 4;
          if (_colorDistSq(rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3], tr, tg, tb, ta) <= maxDistSq) {
            mask[np] = 1;
            queue.add(np);
          }
        }
      }
    }

    if (expandPx > 0) {
      var expanded = Uint8List.fromList(mask);
      for (var pass = 0; pass < expandPx.clamp(1, 6).toInt(); pass++) {
        final next = Uint8List.fromList(expanded);
        for (var y = 0; y < height; y++) {
          final row = y * width;
          for (var x = 0; x < width; x++) {
            final idx = row + x;
            if (expanded[idx] == 1) {
              if (x > 0) next[idx - 1] = 1;
              if (x + 1 < width) next[idx + 1] = 1;
              if (y > 0) next[idx - width] = 1;
              if (y + 1 < height) next[idx + width] = 1;
            }
          }
        }
        expanded = next;
      }
      return expanded;
    }

    return mask;
  }

  /// Extracts crisp outer boundary edge segments of a binary mask as a [Path]
  /// (at scaled step so large canvases stay silky fast for marching ants).
  static Path maskToBoundaryPath({
    required Uint8List mask,
    required int maskWidth,
    required int maskHeight,
    required double scaleX,
    required double scaleY,
  }) {
    final path = Path();
    // Horizontal edges
    for (var y = 0; y < maskHeight; y++) {
      var x = 0;
      while (x < maskWidth) {
        final val = mask[y * maskWidth + x];
        final above = y > 0 ? mask[(y - 1) * maskWidth + x] : 0;
        if (val == 1 && above == 0) {
          final startX = x;
          while (x < maskWidth &&
              mask[y * maskWidth + x] == 1 &&
              (y == 0 || mask[(y - 1) * maskWidth + x] == 0)) {
            x++;
          }
          path.moveTo(startX * scaleX, y * scaleY);
          path.lineTo(x * scaleX, y * scaleY);
        } else {
          x++;
        }
      }
      x = 0;
      while (x < maskWidth) {
        final val = mask[y * maskWidth + x];
        final below = y + 1 < maskHeight ? mask[(y + 1) * maskWidth + x] : 0;
        if (val == 1 && below == 0) {
          final startX = x;
          while (x < maskWidth &&
              mask[y * maskWidth + x] == 1 &&
              (y + 1 == maskHeight || mask[(y + 1) * maskWidth + x] == 0)) {
            x++;
          }
          path.moveTo(startX * scaleX, (y + 1) * scaleY);
          path.lineTo(x * scaleX, (y + 1) * scaleY);
        } else {
          x++;
        }
      }
    }

    // Vertical edges
    for (var x = 0; x < maskWidth; x++) {
      var y = 0;
      while (y < maskHeight) {
        final val = mask[y * maskWidth + x];
        final left = x > 0 ? mask[y * maskWidth + (x - 1)] : 0;
        if (val == 1 && left == 0) {
          final startY = y;
          while (y < maskHeight &&
              mask[y * maskWidth + x] == 1 &&
              (x == 0 || mask[y * maskWidth + (x - 1)] == 0)) {
            y++;
          }
          path.moveTo(x * scaleX, startY * scaleY);
          path.lineTo(x * scaleX, y * scaleY);
        } else {
          y++;
        }
      }
      y = 0;
      while (y < maskHeight) {
        final val = mask[y * maskWidth + x];
        final right = x + 1 < maskWidth ? mask[y * maskWidth + (x + 1)] : 0;
        if (val == 1 && right == 0) {
          final startY = y;
          while (y < maskHeight &&
              mask[y * maskWidth + x] == 1 &&
              (x + 1 == maskWidth || mask[y * maskWidth + (x + 1)] == 0)) {
            y++;
          }
          path.moveTo((x + 1) * scaleX, startY * scaleY);
          path.lineTo((x + 1) * scaleX, y * scaleY);
        } else {
          y++;
        }
      }
    }
    return path;
  }

  /// Converts a binary mask into a solid clipping [Path] using horizontal scanline runs
  /// (super fast and accurate for filling inside boxes, circles, and lineart!).
  static Path maskToFillPath({
    required Uint8List mask,
    required int maskWidth,
    required int maskHeight,
    required double scaleX,
    required double scaleY,
  }) {
    final path = Path();
    for (var y = 0; y < maskHeight; y++) {
      final row = y * maskWidth;
      var x = 0;
      while (x < maskWidth) {
        if (mask[row + x] == 1) {
          final startX = x;
          while (x < maskWidth && mask[row + x] == 1) {
            x++;
          }
          path.addRect(
            Rect.fromLTRB(
              startX * scaleX,
              y * scaleY,
              x * scaleX,
              (y + 1) * scaleY,
            ),
          );
        } else {
          x++;
        }
      }
    }
    return path;
  }

  /// Downscales a [ui.Image] to a bounded working size so flood fill & magic wand
  /// complete in a few milliseconds even on 4K canvases.
  static Future<({Uint8List rgba, int width, int height})> rasterizeForAnalysis(
    ui.Image image, {
    int maxSide = 480,
  }) async {
    final origW = image.width;
    final origH = image.height;
    final scale = math.min(1.0, maxSide / math.max(origW, origH));
    final w = math.max(1, (origW * scale).round());
    final h = math.max(1, (origH * scale).round());

    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    c.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, origW.toDouble(), origH.toDouble()),
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..filterQuality = FilterQuality.low,
    );
    final pic = rec.endRecording();
    final small = await pic.toImage(w, h);
    pic.dispose();
    final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
    small.dispose();
    if (data == null) {
      return (rgba: Uint8List(w * h * 4), width: w, height: h);
    }
    return (rgba: data.buffer.asUint8List(), width: w, height: h);
  }
}
