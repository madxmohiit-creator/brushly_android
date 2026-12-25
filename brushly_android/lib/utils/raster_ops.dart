import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';

/// Output of a high-precision Paint Bucket fill computed in a background Isolate.
/// Contains only the tight bounding box of filled pixels for fast GPU upload.
class BucketFillPixels {
  const BucketFillPixels({
    required this.rgba,
    required this.width,
    required this.height,
    required this.offsetX,
    required this.offsetY,
    required this.analysisWidth,
    required this.analysisHeight,
  });

  final Uint8List rgba;
  final int width;
  final int height;
  final int offsetX;
  final int offsetY;
  final int analysisWidth;
  final int analysisHeight;
}

/// High-precision pure-Dart raster engine for Brushly:
/// 1. Native-resolution analysis (capped safely at 2048px) off the UI thread via [Isolate.run]
/// 2. Perceptual Redmean + chroma-weighted color distance
/// 3. Color-gated 3x3 Sobel smart edge barriers (never blocks clean interior pixels!)
/// 4. Corner-safe Gap Recognition: morphological closing + leak-proof enclosed-tip recovery
///    so narrow acute corners (starbursts, hearts, diagonal intersections) fill to the exact tip
///    while genuine open line gaps remain sealed.
/// 5. Stroke-bounded anti-aliased fringe bleed + direct tight-bounds RGBA output
///    for zero white halo and razor-sharp edges under `BlendMode.dstOver`.
class RasterOps {
  /// Perceptual color distance combining Redmean weighted RGB, alpha diff,
  /// and chroma penalty so light/pastel outlines cleanly separate from white/transparent paper.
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

  /// Separable binary dilation (circular-approximated for radius >= 2).
  static Uint8List _dilate(Uint8List src, int w, int h, int radius) {
    if (radius <= 0) return Uint8List.fromList(src);
    final tmp = Uint8List(w * h);
    final dst = Uint8List(w * h);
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

  /// Separable binary erosion (inverse of dilation).
  static Uint8List _erode(Uint8List src, int w, int h, int radius) {
    if (radius <= 0) return Uint8List.fromList(src);
    final tmp = Uint8List(w * h);
    final dst = Uint8List(w * h);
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

  /// Builds the exact corner-safe flood fill mask + base barrier map (used internally
  /// for both Magic Wand and Paint Bucket so corners, acute angles, and diagonal lines
  /// fill right down to the exact final tip without leaking through real stroke gaps).
  static ({Uint8List mask, Uint8List baseBarriers, Float32List dists, double maxDist})
      _computeCoreMask({
    required Uint8List rgba,
    required int width,
    required int height,
    required int startX,
    required int startY,
    required int tolerance,
    required bool gapRecognition,
    required bool smartEdge,
  }) {
    final total = width * height;
    final mask = Uint8List(total);
    final baseBarriers = Uint8List(total);
    final dists = Float32List(total);
    if (width <= 0 || height <= 0) {
      return (mask: mask, baseBarriers: baseBarriers, dists: dists, maxDist: 1.0);
    }

    final sx = startX.clamp(0, width - 1).toInt();
    final sy = startY.clamp(0, height - 1).toInt();
    final baseIdx = (sy * width + sx) * 4;
    final tr = rgba[baseIdx];
    final tg = rgba[baseIdx + 1];
    final tb = rgba[baseIdx + 2];
    final ta = rgba[baseIdx + 3];

    final normTol = tolerance.clamp(0, 100).toDouble() / 100.0;
    final maxDist = math.pow(normTol, 1.32).toDouble() * 145.0 + 6.0;

    // Color-gated Sobel threshold: ONLY blocks pixels that BOTH sit on an edge AND
    // differ meaningfully from the seed color/alpha. Clean interior white/transparent
    // pixels sitting right beside a black outline are NEVER falsely marked as barriers!
    final edgeThreshold = (52.0 - normTol * 28.0).clamp(18.0, 56.0).toDouble();
    final minEdgeDist = math.max(2.5, maxDist * 0.16);
    final sobel = smartEdge ? _computeSobelEdges(rgba, width, height) : null;

    for (var pos = 0; pos < total; pos++) {
      final i = pos * 4;
      final d = _perceptualDist(
        rgba[i],
        rgba[i + 1],
        rgba[i + 2],
        rgba[i + 3],
        tr,
        tg,
        tb,
        ta,
      );
      dists[pos] = d;
      if (d > maxDist ||
          (sobel != null && sobel[pos] >= edgeThreshold && d > minEdgeDist)) {
        baseBarriers[pos] = 1;
      }
    }

    final startPos = sy * width + sx;
    baseBarriers[startPos] = 0;

    // Scale gap closing radius modestly with canvas size so tiny gaps close without
    // turning narrow artwork cavities into bloated sealed blobs.
    final minDim = math.min(width, height);
    final gapRadius = (minDim / 480.0).round().clamp(1, 3).toInt();

    Uint8List gapBarriers;
    var usedClosing = false;
    if (gapRecognition) {
      final closed = _erode(_dilate(baseBarriers, width, height, gapRadius), width, height, gapRadius);
      // Preserve every original barrier pixel verbatim.
      for (var i = 0; i < total; i++) {
        if (baseBarriers[i] == 1) closed[i] = 1;
      }
      // If user tapped directly inside a tight corner that closing sealed, fall back
      // to real barriers so the tap still fills the entire enclosed corner cleanly.
      if (closed[startPos] == 0) {
        gapBarriers = closed;
        usedClosing = true;
      } else {
        gapBarriers = baseBarriers;
      }
    } else {
      gapBarriers = baseBarriers;
    }

    // Phase A: Fast typed-array 4-connected BFS through gap-safe barriers.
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
        if (mask[np] == 0 && gapBarriers[np] == 0) {
          mask[np] = 1;
          queue[qTail++] = np;
        }
      }
      if (x + 1 < width) {
        final np = pos + 1;
        if (mask[np] == 0 && gapBarriers[np] == 0) {
          mask[np] = 1;
          queue[qTail++] = np;
        }
      }
      if (y > 0) {
        final np = pos - width;
        if (mask[np] == 0 && gapBarriers[np] == 0) {
          mask[np] = 1;
          queue[qTail++] = np;
        }
      }
      if (y + 1 < height) {
        final np = pos + width;
        if (mask[np] == 0 && gapBarriers[np] == 0) {
          mask[np] = 1;
          queue[qTail++] = np;
        }
      }
    }

    // Phase B: Leak-proof Enclosed-Tip Recovery!
    // Every pixel blocked ONLY by morphological closing (i.e. real empty interior pixels
    // trapped inside sharp starburst spikes, hearts, and tight diagonal intersections)
    // is grouped into 8-connected components:
    //   - If a component touches `mask` AND does NOT touch ANY unmasked open pixel
    //     outside (`baseBarriers == 0 && gapBarriers == 0 && mask == 0`), it is a
    //     mathematically sealed sharp corner tip -> FILL 100% OF IT!
    //   - If a component bridges to an unmasked open region outside, it is a genuine
    //     open gap in the line -> LEAVE IT SEALED (ZERO LEAK!).
    if (usedClosing) {
      final visited = Uint8List(total);
      final comp = <int>[];
      final maxTipPixels = math.max(120, gapRadius * gapRadius * 96);

      for (var seed = 0; seed < total; seed++) {
        if (visited[seed] == 1 || baseBarriers[seed] == 1 || gapBarriers[seed] == 0 || mask[seed] == 1) {
          continue;
        }

        comp.clear();
        var cHead = 0;
        var touchesMask = false;
        var touchesOutside = false;
        visited[seed] = 1;
        comp.add(seed);

        while (cHead < comp.length) {
          final p = comp[cHead++];
          final px = p % width;
          final py = p ~/ width;

          for (var dy = -1; dy <= 1; dy++) {
            final ny = py + dy;
            if (ny < 0 || ny >= height) continue;
            final nRow = ny * width;
            for (var dx = -1; dx <= 1; dx++) {
              if (dx == 0 && dy == 0) continue;
              final nx = px + dx;
              if (nx < 0 || nx >= width) continue;
              final np = nRow + nx;

              if (mask[np] == 1) {
                touchesMask = true;
              } else if (baseBarriers[np] == 0 && gapBarriers[np] == 0) {
                // Connects to an unmasked open area -> genuine line gap!
                touchesOutside = true;
              } else if (baseBarriers[np] == 0 && gapBarriers[np] == 1 && visited[np] == 0) {
                visited[np] = 1;
                comp.add(np);
              }
            }
          }
        }

        if (touchesMask && !touchesOutside && comp.length <= maxTipPixels) {
          for (final p in comp) {
            mask[p] = 1;
          }
        }
      }
    }

    // Phase C: Pinpoint Diagonal Tip Cleanup (fills the final 1-2 needle pixels inside
    // ultra-sharp diagonal V-spikes that 4-way BFS couldn't step into).
    for (var pass = 0; pass < 3; pass++) {
      var changed = false;
      final toFill = <int>[];
      for (var y = 0; y < height; y++) {
        final row = y * width;
        for (var x = 0; x < width; x++) {
          final pos = row + x;
          if (mask[pos] == 1 || baseBarriers[pos] == 1) continue;

          var adjMask8 = false;
          var walled8 = 0;
          var openOutside4 = false;

          for (var dy = -1; dy <= 1; dy++) {
            final ny = y + dy;
            for (var dx = -1; dx <= 1; dx++) {
              if (dx == 0 && dy == 0) continue;
              final nx = x + dx;
              if (nx < 0 || nx >= width || ny < 0 || ny >= height) {
                walled8++;
                continue;
              }
              final np = ny * width + nx;
              if (mask[np] == 1) {
                adjMask8 = true;
                walled8++;
              } else if (baseBarriers[np] == 1) {
                walled8++;
              } else if (dx == 0 || dy == 0) {
                openOutside4 = true;
              }
            }
          }

          if (adjMask8 && walled8 >= 6 && !openOutside4) {
            toFill.add(pos);
          }
        }
      }
      if (toFill.isEmpty) break;
      for (final p in toFill) {
        mask[p] = 1;
      }
      changed = toFill.isNotEmpty;
      if (!changed) break;
    }

    return (mask: mask, baseBarriers: baseBarriers, dists: dists, maxDist: maxDist);
  }

  /// Runs Magic Wand flood mask calculation off the UI thread inside an Isolate.
  static Future<Uint8List> computeFloodMaskAsync({
    required Uint8List rgba,
    required int width,
    required int height,
    required int startX,
    required int startY,
    required int tolerance,
    int expandPx = 0,
    bool gapRecognition = true,
    bool smartEdge = true,
    int fringeBleed = 0,
  }) {
    return Isolate.run(
      () => computeFloodMask(
        rgba: rgba,
        width: width,
        height: height,
        startX: startX,
        startY: startY,
        tolerance: tolerance,
        expandPx: expandPx,
        gapRecognition: gapRecognition,
        smartEdge: smartEdge,
        fringeBleed: fringeBleed,
      ),
    );
  }

  /// Synchronous core flood mask (callable inside or outside an Isolate).
  static Uint8List computeFloodMask({
    required Uint8List rgba,
    required int width,
    required int height,
    required int startX,
    required int startY,
    required int tolerance,
    int expandPx = 0,
    bool gapRecognition = true,
    bool smartEdge = true,
    int fringeBleed = 0,
  }) {
    final core = _computeCoreMask(
      rgba: rgba,
      width: width,
      height: height,
      startX: startX,
      startY: startY,
      tolerance: tolerance,
      gapRecognition: gapRecognition,
      smartEdge: smartEdge,
    );
    var result = core.mask;

    final totalExpand = expandPx.clamp(0, 6).toInt() + fringeBleed.clamp(0, 4).toInt();
    if (totalExpand > 0) {
      result = _expandConstrained(result, core.baseBarriers, width, height, totalExpand);
    }
    return result;
  }

  /// Expands a filled mask STRICTLY into barrier/edge pixels so fills tuck cleanly under
  /// anti-aliased outlines without ever jumping through a thin line into an outside area.
  static Uint8List _expandConstrained(
    Uint8List src,
    Uint8List barriers,
    int w,
    int h,
    int passes,
  ) {
    var cur = Uint8List.fromList(src);
    for (var pass = 0; pass < passes; pass++) {
      final next = Uint8List.fromList(cur);
      for (var y = 0; y < h; y++) {
        final row = y * w;
        for (var x = 0; x < w; x++) {
          final idx = row + x;
          if (cur[idx] == 1) {
            if (x > 0 && barriers[idx - 1] == 1) next[idx - 1] = 1;
            if (x + 1 < w && barriers[idx + 1] == 1) next[idx + 1] = 1;
            if (y > 0 && barriers[idx - w] == 1) next[idx - w] = 1;
            if (y + 1 < h && barriers[idx + w] == 1) next[idx + w] = 1;
          }
        }
      }
      cur = next;
    }
    return cur;
  }

  /// Computes a crisp Paint Bucket fill in a background Isolate and returns tight-bounded
  /// straight RGBA pixels ready for direct GPU upload via [decodeRgbaToImage].
  static Future<BucketFillPixels?> computeBucketFillPixelsAsync({
    required Uint8List rgba,
    required int width,
    required int height,
    required int startX,
    required int startY,
    required int tolerance,
    required int expandPx,
    required bool gapRecognition,
    required bool smartEdge,
    required bool underStroke,
    required int fillR,
    required int fillG,
    required int fillB,
    required int fillA,
  }) {
    return Isolate.run(() {
      final core = _computeCoreMask(
        rgba: rgba,
        width: width,
        height: height,
        startX: startX,
        startY: startY,
        tolerance: tolerance,
        gapRecognition: gapRecognition,
        smartEdge: smartEdge,
      );

      final total = width * height;
      final alphaMap = Uint8List(total);

      // Base solid fill inside verified interior (including recovered sharp tips!).
      for (var i = 0; i < total; i++) {
        if (core.mask[i] == 1) alphaMap[i] = fillA;
      }

      if (underStroke) {
        // Under-stroke fill (BlendMode.dstOver): tuck fill cleanly into the anti-aliased
        // dark line edge using stroke-bounded expansion (ZERO halo, ZERO bleed-through!).
        final bleedPasses = (expandPx.clamp(0, 6).toInt()) + 2;
        final expanded = _expandConstrained(
          core.mask,
          core.baseBarriers,
          width,
          height,
          bleedPasses,
        );
        for (var i = 0; i < total; i++) {
          if (expanded[i] == 1) alphaMap[i] = fillA;
        }
      } else {
        // Opaque canvas fill (BlendMode.srcOver): expand strictly into border pixels
        // with smooth anti-aliased coverage so diagonal edges stay silky crisp.
        final bleedPasses = expandPx.clamp(0, 6).toInt();
        var expanded = core.mask;
        if (bleedPasses > 0) {
          expanded = _expandConstrained(
            core.mask,
            core.baseBarriers,
            width,
            height,
            bleedPasses,
          );
          for (var i = 0; i < total; i++) {
            if (expanded[i] == 1) alphaMap[i] = fillA;
          }
        }
        // 1px soft anti-aliased feather on outer boundary against real stroke barriers
        // (avoids jagged stair-stepping along diagonal edges on flat opaque layers).
        for (var y = 0; y < height; y++) {
          final row = y * width;
          for (var x = 0; x < width; x++) {
            final idx = row + x;
            if (alphaMap[idx] != 0 || core.baseBarriers[idx] == 0) continue;
            final touchesFill =
                (x > 0 && expanded[idx - 1] == 1) ||
                (x + 1 < width && expanded[idx + 1] == 1) ||
                (y > 0 && expanded[idx - width] == 1) ||
                (y + 1 < height && expanded[idx + width] == 1);
            if (!touchesFill) continue;
            final softness = (1.0 - (core.dists[idx] - core.maxDist) / (core.maxDist * 0.75 + 24.0))
                .clamp(0.25, 0.92)
                .toDouble();
            alphaMap[idx] = (fillA * softness).round().clamp(0, 255).toInt();
          }
        }
      }

      // Compute tight bounding box of non-zero pixels for minimal GPU upload.
      var minX = width;
      var minY = height;
      var maxX = -1;
      var maxY = -1;
      for (var y = 0; y < height; y++) {
        final row = y * width;
        for (var x = 0; x < width; x++) {
          if (alphaMap[row + x] != 0) {
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
          }
        }
      }
      if (maxX < minX || maxY < minY) return null;

      final outW = maxX - minX + 1;
      final outH = maxY - minY + 1;
      final outRgba = Uint8List(outW * outH * 4);
      for (var y = 0; y < outH; y++) {
        final srcRow = (minY + y) * width + minX;
        final dstRow = y * outW;
        for (var x = 0; x < outW; x++) {
          final a = alphaMap[srcRow + x];
          if (a == 0) continue;
          final o = (dstRow + x) * 4;
          outRgba[o] = fillR;
          outRgba[o + 1] = fillG;
          outRgba[o + 2] = fillB;
          outRgba[o + 3] = a;
        }
      }

      return BucketFillPixels(
        rgba: outRgba,
        width: outW,
        height: outH,
        offsetX: minX,
        offsetY: minY,
        analysisWidth: width,
        analysisHeight: height,
      );
    });
  }

  /// Decodes straight RGBA8888 pixels into a GPU [ui.Image].
  static Future<ui.Image> decodeRgbaToImage(Uint8List rgba, int width, int height) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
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

  /// Returns raw RGBA pixels at native canvas resolution when `maxSide` allows it,
  /// avoiding unnecessary blurring/scaling artifacts along sharp corners and diagonals.
  static Future<({Uint8List rgba, int width, int height})> rasterizeForAnalysis(
    ui.Image image, {
    int maxSide = 2048,
  }) async {
    final origW = image.width;
    final origH = image.height;
    final maxOrig = math.max(origW, origH);

    // Fast path: native 1:1 resolution with ZERO resampling distortion!
    if (maxOrig <= maxSide) {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) {
        return (rgba: Uint8List(origW * origH * 4), width: origW, height: origH);
      }
      return (rgba: data.buffer.asUint8List(), width: origW, height: origH);
    }

    final scale = maxSide / maxOrig;
    final w = math.max(1, (origW * scale).round());
    final h = math.max(1, (origH * scale).round());

    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    c.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, origW.toDouble(), origH.toDouble()),
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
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

  /// Applies a perceptual Rec.709 Gradient Map in a background Isolate while
  /// preserving original alpha verbatim (transparent backgrounds stay transparent).
  static Future<Uint8List> applyGradientMapAsync({
    required Uint8List rgba,
    required List<int> stopsArgb,
    required double strength,
  }) async {
    if (stopsArgb.length < 2 || strength <= 0.001) return rgba;
    final mix = strength.clamp(0.0, 1.0).toDouble();
    final copy = Uint8List.fromList(rgba);
    final stops = List<int>.from(stopsArgb);
    return Isolate.run(() {
      final n = stops.length;
      final sr = List<double>.generate(n, (i) => ((stops[i] >> 16) & 0xFF).toDouble());
      final sg = List<double>.generate(n, (i) => ((stops[i] >> 8) & 0xFF).toDouble());
      final sb = List<double>.generate(n, (i) => (stops[i] & 0xFF).toDouble());
      final maxSeg = n - 1;
      for (var i = 0; i < copy.length; i += 4) {
        final a = copy[i + 3];
        if (a == 0) continue;
        final r = copy[i].toDouble();
        final g = copy[i + 1].toDouble();
        final b = copy[i + 2].toDouble();
        final luma = ((0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0).clamp(0.0, 1.0).toDouble();
        final scaled = luma * maxSeg;
        final lo = scaled.floor().clamp(0, maxSeg).toInt();
        final hi = (lo + 1).clamp(0, maxSeg).toInt();
        final t = scaled - lo;
        final mr = sr[lo] + (sr[hi] - sr[lo]) * t;
        final mg = sg[lo] + (sg[hi] - sg[lo]) * t;
        final mb = sb[lo] + (sb[hi] - sb[lo]) * t;
        copy[i] = (r + (mr - r) * mix).round().clamp(0, 255).toInt();
        copy[i + 1] = (g + (mg - g) * mix).round().clamp(0, 255).toInt();
        copy[i + 2] = (b + (mb - b) * mix).round().clamp(0, 255).toInt();
      }
      return copy;
    });
  }

  /// True inverse (backward) displacement Liquify kernel with C¹ cubic falloff
  /// `(1 - r²)²` and bilinear sub-pixel sampling so pushes/pinches/bloats/twirls
  /// deform pixels smoothly with zero holes, tearing, or visible brush seams.
  ///
  /// [mode]: `'push' | 'pinch' | 'bloat' | 'twirl'`
  static bool applyLiquifyStep({
    required Uint8List rgba,
    required int width,
    required int height,
    required double centerX,
    required double centerY,
    required double radius,
    required double deltaX,
    required double deltaY,
    required double strength,
    required String mode,
    required bool alphaLock,
  }) {
    if (width <= 1 || height <= 1 || radius < 2.0) return false;
    final r = radius;
    final rSq = r * r;
    final x0 = math.max(0, (centerX - r).floor());
    final y0 = math.max(0, (centerY - r).floor());
    final x1 = math.min(width - 1, (centerX + r).ceil());
    final y1 = math.min(height - 1, (centerY + r).ceil());
    final bw = x1 - x0 + 1;
    final bh = y1 - y0 + 1;
    if (bw <= 0 || bh <= 0) return false;

    final s = strength.clamp(0.05, 1.0).toDouble();
    final isPush = mode == 'push';
    if (isPush && deltaX * deltaX + deltaY * deltaY < 0.01) return false;

    // Snapshot only the local bounding box (fast, zero full-canvas copy!).
    final src = Uint8List(bw * bh * 4);
    for (var y = y0; y <= y1; y++) {
      final srcRow = (y * width + x0) * 4;
      final dstRow = ((y - y0) * bw) * 4;
      src.setRange(dstRow, dstRow + bw * 4, rgba, srcRow);
    }

    final maxX = width - 1.001;
    final maxY = height - 1.001;

    for (var y = y0; y <= y1; y++) {
      final dy = y - centerY;
      final dySq = dy * dy;
      for (var x = x0; x <= x1; x++) {
        final dx = x - centerX;
        final dSq = dx * dx + dySq;
        if (dSq >= rSq) continue;

        final q = 1.0 - (dSq / rSq);
        final w = q * q; // C1 smooth cubic bell falloff

        double sampleX;
        double sampleY;
        switch (mode) {
          case 'pinch':
            final factor = 1.0 + s * 0.42 * w;
            sampleX = centerX + dx * factor;
            sampleY = centerY + dy * factor;
          case 'bloat':
            final factor = (1.0 - s * 0.34 * w).clamp(0.35, 1.0).toDouble();
            sampleX = centerX + dx * factor;
            sampleY = centerY + dy * factor;
          case 'twirl':
            final angle = -s * 0.36 * w;
            final ca = math.cos(angle);
            final sa = math.sin(angle);
            sampleX = centerX + dx * ca - dy * sa;
            sampleY = centerY + dx * sa + dy * ca;
          default: // 'push'
            final k = s * 0.92 * w;
            sampleX = x - deltaX * k;
            sampleY = y - deltaY * k;
        }

        // Clamp sample coordinate cleanly inside image bounds.
        if (sampleX < 0) sampleX = 0;
        if (sampleY < 0) sampleY = 0;
        if (sampleX > maxX) sampleX = maxX;
        if (sampleY > maxY) sampleY = maxY;

        final ix = sampleX.floor();
        final iy = sampleY.floor();
        final fx = sampleX - ix;
        final fy = sampleY - iy;
        final invFx = 1.0 - fx;
        final invFy = 1.0 - fy;

        final w00 = invFx * invFy;
        final w10 = fx * invFy;
        final w01 = invFx * fy;
        final w11 = fx * fy;

        // Read from local snapshot when inside bbox, otherwise from global rgba.
        int p00r, p00g, p00b, p00a;
        int p10r, p10g, p10b, p10a;
        int p01r, p01g, p01b, p01a;
        int p11r, p11g, p11b, p11a;

        if (ix >= x0 && ix + 1 <= x1 && iy >= y0 && iy + 1 <= y1) {
          final lx = ix - x0;
          final ly = iy - y0;
          final i00 = (ly * bw + lx) * 4;
          final i10 = i00 + 4;
          final i01 = i00 + bw * 4;
          final i11 = i01 + 4;
          p00r = src[i00]; p00g = src[i00 + 1]; p00b = src[i00 + 2]; p00a = src[i00 + 3];
          p10r = src[i10]; p10g = src[i10 + 1]; p10b = src[i10 + 2]; p10a = src[i10 + 3];
          p01r = src[i01]; p01g = src[i01 + 1]; p01b = src[i01 + 2]; p01a = src[i01 + 3];
          p11r = src[i11]; p11g = src[i11 + 1]; p11b = src[i11 + 2]; p11a = src[i11 + 3];
        } else {
          final nx = math.min<int>(width - 1, ix + 1);
          final ny = math.min<int>(height - 1, iy + 1);
          final i00 = (iy * width + ix) * 4;
          final i10 = (iy * width + nx) * 4;
          final i01 = (ny * width + ix) * 4;
          final i11 = (ny * width + nx) * 4;
          p00r = rgba[i00]; p00g = rgba[i00 + 1]; p00b = rgba[i00 + 2]; p00a = rgba[i00 + 3];
          p10r = rgba[i10]; p10g = rgba[i10 + 1]; p10b = rgba[i10 + 2]; p10a = rgba[i10 + 3];
          p01r = rgba[i01]; p01g = rgba[i01 + 1]; p01b = rgba[i01 + 2]; p01a = rgba[i01 + 3];
          p11r = rgba[i11]; p11g = rgba[i11 + 1]; p11b = rgba[i11 + 2]; p11a = rgba[i11 + 3];
        }

        // Premultiply RGB during bilinear interpolation to avoid dark fringes on transparent edges.
        final a00 = p00a / 255.0;
        final a10 = p10a / 255.0;
        final a01 = p01a / 255.0;
        final a11 = p11a / 255.0;
        final outA = a00 * w00 + a10 * w10 + a01 * w01 + a11 * w11;

        final dIdx = (y * width + x) * 4;
        if (outA < 0.002) {
          rgba[dIdx] = 0;
          rgba[dIdx + 1] = 0;
          rgba[dIdx + 2] = 0;
          if (!alphaLock) rgba[dIdx + 3] = 0;
        } else {
          final pr = p00r * a00 * w00 + p10r * a10 * w10 + p01r * a01 * w01 + p11r * a11 * w11;
          final pg = p00g * a00 * w00 + p10g * a10 * w10 + p01g * a01 * w01 + p11g * a11 * w11;
          final pb = p00b * a00 * w00 + p10b * a10 * w10 + p01b * a01 * w01 + p11b * a11 * w11;
          rgba[dIdx] = (pr / outA).round().clamp(0, 255).toInt();
          rgba[dIdx + 1] = (pg / outA).round().clamp(0, 255).toInt();
          rgba[dIdx + 2] = (pb / outA).round().clamp(0, 255).toInt();
          if (!alphaLock) rgba[dIdx + 3] = (outA * 255.0).round().clamp(0, 255).toInt();
        }
      }
    }
    return true;
  }

  /// Extracts a cohesive [count]-color palette from RGBA pixels using deterministic
  /// K-Means clustering in a background Isolate, sorted dark-to-light by Rec.709 luminance.
  static Future<List<int>> extractPaletteAsync(Uint8List rgba, {int count = 6}) async {
    final k = count.clamp(2, 12).toInt();
    final copy = Uint8List.fromList(rgba);
    return Isolate.run(() {
      final samples = <int>[];
      final stride = math.max(1, (copy.length ~/ 4) ~/ 1800) * 4;
      for (var i = 0; i < copy.length; i += stride) {
        if (copy[i + 3] < 120) continue;
        samples.add((copy[i] << 16) | (copy[i + 1] << 8) | copy[i + 2]);
      }
      if (samples.isEmpty) return <int>[];

      // Spread initial centroids evenly across sorted luminance for deterministic variety.
      samples.sort((a, b) {
        final la = 0.2126 * ((a >> 16) & 0xFF) + 0.7152 * ((a >> 8) & 0xFF) + 0.0722 * (a & 0xFF);
        final lb = 0.2126 * ((b >> 16) & 0xFF) + 0.7152 * ((b >> 8) & 0xFF) + 0.0722 * (b & 0xFF);
        return la.compareTo(lb);
      });
      final cr = List<double>.filled(k, 0);
      final cg = List<double>.filled(k, 0);
      final cb = List<double>.filled(k, 0);
      for (var j = 0; j < k; j++) {
        final idx = ((j + 0.5) * samples.length / k).floor().clamp(0, samples.length - 1).toInt();
        final px = samples[idx];
        cr[j] = ((px >> 16) & 0xFF).toDouble();
        cg[j] = ((px >> 8) & 0xFF).toDouble();
        cb[j] = (px & 0xFF).toDouble();
      }

      final sumR = List<double>.filled(k, 0);
      final sumG = List<double>.filled(k, 0);
      final sumB = List<double>.filled(k, 0);
      final cnt = List<int>.filled(k, 0);

      for (var iter = 0; iter < 10; iter++) {
        for (var j = 0; j < k; j++) {
          sumR[j] = 0;
          sumG[j] = 0;
          sumB[j] = 0;
          cnt[j] = 0;
        }
        for (final px in samples) {
          final r = ((px >> 16) & 0xFF).toDouble();
          final g = ((px >> 8) & 0xFF).toDouble();
          final b = (px & 0xFF).toDouble();
          var best = 0;
          var bestD = double.infinity;
          for (var j = 0; j < k; j++) {
            final dr = r - cr[j];
            final dg = g - cg[j];
            final db = b - cb[j];
            final d = 2.0 * dr * dr + 4.0 * dg * dg + 2.0 * db * db;
            if (d < bestD) {
              bestD = d;
              best = j;
            }
          }
          sumR[best] += r;
          sumG[best] += g;
          sumB[best] += b;
          cnt[best]++;
        }
        for (var j = 0; j < k; j++) {
          if (cnt[j] > 0) {
            cr[j] = sumR[j] / cnt[j];
            cg[j] = sumG[j] / cnt[j];
            cb[j] = sumB[j] / cnt[j];
          }
        }
      }

      final out = <int>[];
      for (var j = 0; j < k; j++) {
        if (cnt[j] == 0) continue;
        final ri = cr[j].round().clamp(0, 255).toInt();
        final gi = cg[j].round().clamp(0, 255).toInt();
        final bi = cb[j].round().clamp(0, 255).toInt();
        final argb = 0xFF000000 | (ri << 16) | (gi << 8) | bi;
        if (!out.contains(argb)) out.add(argb);
      }
      out.sort((a, b) {
        final la = 0.2126 * ((a >> 16) & 0xFF) + 0.7152 * ((a >> 8) & 0xFF) + 0.0722 * (a & 0xFF);
        final lb = 0.2126 * ((b >> 16) & 0xFF) + 0.7152 * ((b >> 8) & 0xFF) + 0.0722 * (b & 0xFF);
        return la.compareTo(lb);
      });
      return out;
    });
  }
}
