import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';

/// High-precision pure-Dart raster engine for Brushly:
/// 1. Perceptual Redmean + chroma-weighted color distance
/// 2. 3x3 Sobel smart edge detection barrier (stops at light/pastel/gray lines!)
/// 3. True morphological closing (dilate + erode) for Gap Recognition with ZERO white halo
/// 4. Smart anti-aliased fringe bleed (fills right under border edge with no gap)
/// 5. Fast typed-array BFS flood fill (no boxed Queue overhead)
class RasterOps {
  /// Perceptual color distance combining Redmean weighted RGB, alpha diff,
  /// and a mild chroma penalty so pastel/light-colored outlines (like sky blue
  /// on white paper) are sharply separated from the background even at high tolerance.
  static double _perceptualDist(
    int r1,
    int g1,
    int b1,
    int a1,
    int r2,
    int g2,
    int b2,
    int a2,
  ) {
    final rMean = (r1 + r2) * 0.5;
    final dr = r1 - r2;
    final dg = g1 - g2;
    final db = b1 - b2;
    final da = a1 - a2;
    final wR = 2.0 + rMean / 256.0;
    final wG = 4.0;
    final wB = 2.0 + (255.0 - rMean) / 256.0;
    final rgbDist = math.sqrt((wR * dr * dr + wG * dg * dg + wB * db * db) / 9.0);

    // Extra chroma separation so low-contrast colored strokes (e.g., light blue on white)
    // trigger a firm boundary even when user raises tolerance slider.
    final max1 = math.max(r1, math.max(g1, b1));
    final min1 = math.min(r1, math.min(g1, b1));
    final max2 = math.max(r2, math.max(g2, b2));
    final min2 = math.min(r2, math.min(g2, b2));
    final chromaDiff = ((max1 - min1) - (max2 - min2)).abs().toDouble();

    return rgbDist + chromaDiff * 0.68 + da.abs() * 0.85;
  }

  /// Computes a 3x3 Sobel multi-channel edge gradient map (0..255).
  static Uint8List _computeSobelEdges(Uint8List rgba, int w, int h) {
    final edges = Uint8List(w * h);
    for (var y = 1; y < h - 1; y++) {
      final row = y * w;
      for (var x = 1; x < w - 1; x++) {
        var maxGrad = 0.0;
        for (var ch = 0; ch < 4; ch++) {
          final tl = rgba[((y - 1) * w + (x - 1)) * 4 + ch];
          final tc = rgba[((y - 1) * w + x) * 4 + ch];
          final tr = rgba[((y - 1) * w + (x + 1)) * 4 + ch];
          final ml = rgba[(row + (x - 1)) * 4 + ch];
          final mr = rgba[(row + (x + 1)) * 4 + ch];
          final bl = rgba[((y + 1) * w + (x - 1)) * 4 + ch];
          final bc = rgba[((y + 1) * w + x) * 4 + ch];
          final br = rgba[((y + 1) * w + (x + 1)) * 4 + ch];

          final gx = -tl + tr - 2 * ml + 2 * mr - bl + br;
          final gy = -tl - 2 * tc - tr + bl + 2 * bc + br;
          final mag = (gx.abs() + gy.abs()) * 0.25;
          if (mag > maxGrad) maxGrad = mag;
        }
        edges[row + x] = maxGrad.clamp(0.0, 255.0).round();
      }
    }
    return edges;
  }

  /// Binary dilation using separable-style square radius (fast & crisp).
  static Uint8List _dilate(Uint8List src, int w, int h, int radius) {
    if (radius <= 0) return Uint8List.fromList(src);
    final tmp = Uint8List(w * h);
    final dst = Uint8List(w * h);
    // Horizontal pass
    for (var y = 0; y < h; y++) {
      final row = y * w;
      for (var x = 0; x < w; x++) {
        if (src[row + x] == 1) {
          final x0 = math.max(0, x - radius);
          final x1 = math.min(w - 1, x + radius);
          for (var nx = x0; nx <= x1; nx++) {
            tmp[row + nx] = 1;
          }
        }
      }
    }
    // Vertical pass
    for (var y = 0; y < h; y++) {
      final y0 = math.max(0, y - radius);
      final y1 = math.min(h - 1, y + radius);
      for (var x = 0; x < w; x++) {
        var hit = 0;
        for (var ny = y0; ny <= y1; ny++) {
          if (tmp[ny * w + x] == 1) {
            hit = 1;
            break;
          }
        }
        dst[y * w + x] = hit;
      }
    }
    return dst;
  }

  /// Binary erosion (inverse of dilation) to return solid borders back to their exact edge.
  static Uint8List _erode(Uint8List src, int w, int h, int radius) {
    if (radius <= 0) return Uint8List.fromList(src);
    final tmp = Uint8List(w * h);
    final dst = Uint8List(w * h);
    // Horizontal pass
    for (var y = 0; y < h; y++) {
      final row = y * w;
      for (var x = 0; x < w; x++) {
        final x0 = math.max(0, x - radius);
        final x1 = math.min(w - 1, x + radius);
        var allOn = 1;
        for (var nx = x0; nx <= x1; nx++) {
          if (src[row + nx] == 0) {
            allOn = 0;
            break;
          }
        }
        tmp[row + x] = allOn;
      }
    }
    // Vertical pass
    for (var y = 0; y < h; y++) {
      final y0 = math.max(0, y - radius);
      final y1 = math.min(h - 1, y + radius);
      for (var x = 0; x < w; x++) {
        var allOn = 1;
        for (var ny = y0; ny <= y1; ny++) {
          if (tmp[ny * w + x] == 0) {
            allOn = 0;
            break;
          }
        }
        dst[y * w + x] = allOn;
      }
    }
    return dst;
  }

  /// Computes a smart contiguous binary mask (1 = matched, 0 = outside) starting from (startX, startY).
  /// - Uses perceptual color distance + 3x3 Sobel smart edge detection so pastel/light
  ///   outlines (like light blue inside red) cleanly stop the fill even at high tolerance.
  /// - Uses true morphological closing (dilate + erode) for Gap Recognition so narrow gaps
  ///   close WITHOUT creating an ugly white halo around solid borders.
  /// - Optionally bleeds into the anti-aliased fringe ([fringeBleed]) right up to the border.
  static Uint8List computeFloodMask({
    required Uint8List rgba,
    required int width,
    required int height,
    required int startX,
    required int startY,
    required int tolerance, // 0..100
    int expandPx = 0,
    bool gapRecognition = false,
    bool smartEdge = true,
    int fringeBleed = 0,
  }) {
    final total = width * height;
    final mask = Uint8List(total);
    if (width <= 0 || height <= 0) return mask;

    final sx = startX.clamp(0, width - 1).toInt();
    final sy = startY.clamp(0, height - 1).toInt();
    final baseIdx = (sy * width + sx) * 4;
    final tr = rgba[baseIdx];
    final tg = rgba[baseIdx + 1];
    final tb = rgba[baseIdx + 2];
    final ta = rgba[baseIdx + 3];

    // Smooth nonlinear tolerance curve so Tol 0..100 stays precise and refuses
    // to blow straight through light/pastel outlines even around Tol 80-90.
    final normTol = tolerance.clamp(0, 100).toDouble() / 100.0;
    final maxDist = math.pow(normTol, 1.32).toDouble() * 145.0 + 6.0;

    // Step 1: Build raw barrier map from perceptual color distance + Sobel edges.
    final barriers = Uint8List(total);
    Uint8List? sobel;
    final edgeThreshold = (52.0 - normTol * 28.0).clamp(18.0, 56.0).toDouble();
    if (smartEdge) {
      sobel = _computeSobelEdges(rgba, width, height);
    }

    for (var pos = 0; pos < total; pos++) {
      final i = pos * 4;
      final dist = _perceptualDist(
        rgba[i],
        rgba[i + 1],
        rgba[i + 2],
        rgba[i + 3],
        tr,
        tg,
        tb,
        ta,
      );
      if (dist > maxDist || (sobel != null && sobel[pos] >= edgeThreshold)) {
        barriers[pos] = 1;
      }
    }

    // Step 2: True Morphological Closing (dilate -> erode) ONLY bridges narrow gaps
    // while pulling solid walls RIGHT back to their original border edge (NO halo!).
    final effectiveBarriers = gapRecognition
        ? _erode(_dilate(barriers, width, height, 2), width, height, 2)
        : barriers;

    // Always allow starting pixel itself to seed the fill cleanly.
    final startPos = sy * width + sx;
    effectiveBarriers[startPos] = 0;

    // Step 3: Fast typed-array BFS flood fill (4-connected).
    final queue = Int32List(total);
    var qHead = 0;
    var qTail = 0;
    mask[startPos] = 1;
    queue[qTail++] = startPos;

    while (qHead < qTail) {
      final pos = queue[qHead++];
      final x = pos % width;
      final y = pos ~/ width;

      if (x > 0) {
        final np = pos - 1;
        if (mask[np] == 0 && effectiveBarriers[np] == 0) {
          mask[np] = 1;
          queue[qTail++] = np;
        }
      }
      if (x + 1 < width) {
        final np = pos + 1;
        if (mask[np] == 0 && effectiveBarriers[np] == 0) {
          mask[np] = 1;
          queue[qTail++] = np;
        }
      }
      if (y > 0) {
        final np = pos - width;
        if (mask[np] == 0 && effectiveBarriers[np] == 0) {
          mask[np] = 1;
          queue[qTail++] = np;
        }
      }
      if (y + 1 < height) {
        final np = pos + width;
        if (mask[np] == 0 && effectiveBarriers[np] == 0) {
          mask[np] = 1;
          queue[qTail++] = np;
        }
      }
    }

    // Step 4: Smart edge bleed fills right into anti-aliased border fringes so
    // ZERO white seam shows between the outline and the bucket fill.
    final totalExpand = (expandPx.clamp(0, 6).toInt()) + (fringeBleed.clamp(0, 4).toInt());
    if (totalExpand > 0) {
      var expanded = Uint8List.fromList(mask);
      for (var pass = 0; pass < totalExpand; pass++) {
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

  /// Extracts crisp outer boundary edge segments of a binary mask as a [Path].
  static Path maskToBoundaryPath({
    required Uint8List mask,
    required int maskWidth,
    required int maskHeight,
    required double scaleX,
    required double scaleY,
  }) {
    final path = Path();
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

  /// Converts a binary mask into a solid [Path] using horizontal scanline runs.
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

  /// Checks whether the pixel at normalized coordinate (nx, ny) on [image] is transparent,
  /// so Paint Bucket can paint UNDER anti-aliased strokes (BlendMode.dstOver) for zero halo!
  static Future<bool> isPixelTransparent(ui.Image image, double nx, double ny) async {
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, const Rect.fromLTWH(0, 0, 1, 1));
    final sx = (nx.clamp(0.0, 1.0).toDouble() * (image.width - 1)).floorToDouble();
    final sy = (ny.clamp(0.0, 1.0).toDouble() * (image.height - 1)).floorToDouble();
    c.drawImageRect(
      image,
      Rect.fromLTWH(sx, sy, 1, 1),
      const Rect.fromLTWH(0, 0, 1, 1),
      Paint()..filterQuality = FilterQuality.none,
    );
    final pic = rec.endRecording();
    final px = await pic.toImage(1, 1);
    pic.dispose();
    final data = await px.toByteData(format: ui.ImageByteFormat.rawRgba);
    px.dispose();
    if (data == null) return true;
    return data.getUint8(3) < 230;
  }

  /// Downscales a [ui.Image] to a high-clarity bounded working size for crisp edge detection.
  static Future<({Uint8List rgba, int width, int height})> rasterizeForAnalysis(
    ui.Image image, {
    int maxSide = 840,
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
