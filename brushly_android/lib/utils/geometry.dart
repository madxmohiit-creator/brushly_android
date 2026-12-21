import 'dart:math' as math;
import 'dart:ui';
import '../models/studio_models.dart';

class GeometryUtils {
  /// Real-time exponential moving average stabilizer for smooth stylus/touch input.
  static Offset stabilizePoint(Offset current, Offset target, int constant) {
    final t = 1.0 - (constant.clamp(0, 100).toDouble() / 115.0);
    return Offset(
      current.dx + (target.dx - current.dx) * t,
      current.dy + (target.dy - current.dy) * t,
    );
  }

  /// Post-stroke smoothing pass using Chaikin subdivision.
  static List<Offset> smoothStrokeAfter(List<Offset> points, int strength) {
    if (points.length < 3 || strength <= 0) return points;
    final iterations = (strength / 30).ceil().clamp(1, 3).toInt();
    var current = List<Offset>.from(points);
    for (var it = 0; it < iterations; it++) {
      final next = <Offset>[current.first];
      for (var i = 0; i < current.length - 1; i++) {
        final p0 = current[i];
        final p1 = current[i + 1];
        next.add(Offset(p0.dx * 0.75 + p1.dx * 0.25, p0.dy * 0.75 + p1.dy * 0.25));
        next.add(Offset(p0.dx * 0.25 + p1.dx * 0.75, p0.dy * 0.25 + p1.dy * 0.75));
      }
      next.add(current.last);
      current = next;
    }
    return current;
  }

  /// Builds a silky-smooth path using quadratic Bezier midpoint interpolation
  /// when [smoothEdges] is enabled, or crisp raw segments when disabled.
  static void appendPolylineToPath(Path path, List<Offset> pts, {required bool smoothEdges}) {
    if (pts.isEmpty) return;
    path.moveTo(pts.first.dx, pts.first.dy);
    if (pts.length == 1) {
      path.lineTo(pts.first.dx + 0.1, pts.first.dy + 0.1);
      return;
    }
    if (!smoothEdges || pts.length == 2) {
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      return;
    }
    for (var i = 1; i < pts.length - 1; i++) {
      final mid = Offset(
        (pts[i].dx + pts[i + 1].dx) / 2,
        (pts[i].dy + pts[i + 1].dy) / 2,
      );
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
  }

  /// Compute stroke taper multiplier (0..1) along normalized position u (0..1).
  static double fadeFactor(
    double u,
    StabilizerSettings settings,
    double brushTaper,
  ) {
    final active = settings.forceFade || brushTaper > 0.05;
    if (!active) return 1.0;
    final startFrac = settings.forceFade
        ? (settings.fadeStart / 100.0) * 0.48
        : brushTaper * 0.28;
    final endFrac = settings.forceFade
        ? (settings.fadeEnd / 100.0) * 0.48
        : brushTaper * 0.28;

    final minWidth = settings.fadeShape == FadeShape.sharp ? 0.02 : 0.08;
    var factor = 1.0;
    if (startFrac > 0.001 && u < startFrac) {
      factor = (u / startFrac).clamp(0.0, 1.0).toDouble();
    } else if (endFrac > 0.001 && u > 1.0 - endFrac) {
      factor = ((1.0 - u) / endFrac).clamp(0.0, 1.0).toDouble();
    }
    if (settings.fadeShape == FadeShape.rounded) {
      factor = math.sqrt(factor);
    }
    return minWidth + (1.0 - minWidth) * factor;
  }

  /// Builds a variable-width filled polygon [Path] with silky tapered start/end tips
  /// and optional writing-speed (velocity) dynamics so faster strokes naturally thin out
  /// like an ink pen while slower strokes remain bold.
  static Path buildTaperedStrokePath(
    List<Offset> rawPts, {
    required double brushSize,
    required StabilizerSettings settings,
    double brushTaper = 0.0,
    List<double>? timestampsMs,
  }) {
    final path = Path();
    if (rawPts.isEmpty) return path;

    final hasTimes = timestampsMs != null && timestampsMs.length == rawPts.length;

    // Filter near-duplicate consecutive points so normals never become degenerate/NaN.
    final pts = <Offset>[rawPts.first];
    final times = <double>[hasTimes ? timestampsMs.first : 0.0];
    for (var i = 1; i < rawPts.length; i++) {
      if ((rawPts[i] - pts.last).distance >= 0.75) {
        pts.add(rawPts[i]);
        times.add(hasTimes ? timestampsMs[i] : i * 16.0);
      }
    }
    if (pts.length < 2) {
      final r = math.max(1.0, brushSize * 0.5);
      path.addOval(Rect.fromCircle(center: pts.first, radius: r));
      return path;
    }

    // Cumulative arc length + smoothed velocity (px/ms) along the stroke.
    final cumLen = List<double>.filled(pts.length, 0.0);
    final smoothVel = List<double>.filled(pts.length, 0.0);
    for (var i = 1; i < pts.length; i++) {
      final d = (pts[i] - pts[i - 1]).distance;
      cumLen[i] = cumLen[i - 1] + d;
      final dt = math.max(4.0, times[i] - times[i - 1]);
      final v = d / dt; // px/ms
      smoothVel[i] = i == 1 ? v : (smoothVel[i - 1] * 0.68 + v * 0.32);
    }
    if (pts.length > 1) smoothVel[0] = smoothVel[1];

    final totalLen = cumLen.last;
    if (totalLen < 1.0) {
      final r = math.max(1.0, brushSize * 0.5);
      path.addOval(Rect.fromCircle(center: pts.first, radius: r));
      return path;
    }

    final useSpeed = settings.speedAffectsWidth && hasTimes && settings.speedSensitivity > 0.01;
    final sens = settings.speedSensitivity.clamp(0.0, 1.0).toDouble();
    final refSpeed = math.max(0.9, 2.8 - sens * 1.45); // px/ms for full thinning

    final left = <Offset>[];
    final right = <Offset>[];
    var lastNx = 0.0;
    var lastNy = -1.0;

    for (var i = 0; i < pts.length; i++) {
      final prev = i == 0 ? pts[0] : pts[i - 1];
      final next = i == pts.length - 1 ? pts[i] : pts[i + 1];
      final dx = next.dx - prev.dx;
      final dy = next.dy - prev.dy;
      final len = math.sqrt(dx * dx + dy * dy);
      double nx = lastNx;
      double ny = lastNy;
      if (len > 1e-4) {
        nx = -dy / len;
        ny = dx / len;
        lastNx = nx;
        lastNy = ny;
      }

      final u = (cumLen[i] / totalLen).clamp(0.0, 1.0).toDouble();
      var widthMult = settings.forceFade ? fadeFactor(u, settings, brushTaper) : 1.0;
      if (useSpeed) {
        final vNorm = (smoothVel[i] / refSpeed).clamp(0.0, 1.0).toDouble();
        // Smooth inverse curve: fast flicks taper cleanly while slow strokes stay full.
        final speedMult = 1.0 - math.pow(vNorm, 0.82).toDouble() * (0.78 * sens);
        widthMult *= speedMult.clamp(0.16, 1.0).toDouble();
      }
      final hw = math.max(0.35, (brushSize * 0.5) * widthMult);
      left.add(Offset(pts[i].dx + nx * hw, pts[i].dy + ny * hw));
      right.add(Offset(pts[i].dx - nx * hw, pts[i].dy - ny * hw));
    }

    // Trace closed outline: left edge forward -> tip -> right edge backward -> start cap.
    path.moveTo(left.first.dx, left.first.dy);
    if (settings.smoothEdges && left.length > 2) {
      for (var i = 1; i < left.length - 1; i++) {
        final mid = Offset(
          (left[i].dx + left[i + 1].dx) * 0.5,
          (left[i].dy + left[i + 1].dy) * 0.5,
        );
        path.quadraticBezierTo(left[i].dx, left[i].dy, mid.dx, mid.dy);
      }
      path.lineTo(left.last.dx, left.last.dy);
    } else {
      for (var i = 1; i < left.length; i++) {
        path.lineTo(left[i].dx, left[i].dy);
      }
    }

    // End tip (rounded curve vs sharp calligraphic point)
    if (settings.fadeShape == FadeShape.rounded) {
      final tipDx = pts.last.dx - pts[pts.length - 2].dx;
      final tipDy = pts.last.dy - pts[pts.length - 2].dy;
      final tipLen = math.sqrt(tipDx * tipDx + tipDy * tipDy);
      final endRad = (left.last - right.last).distance * 0.5;
      final ext = tipLen > 1e-4
          ? Offset(
              pts.last.dx + (tipDx / tipLen) * endRad,
              pts.last.dy + (tipDy / tipLen) * endRad,
            )
          : pts.last;
      path.quadraticBezierTo(ext.dx, ext.dy, right.last.dx, right.last.dy);
    } else {
      path.lineTo(pts.last.dx, pts.last.dy);
      path.lineTo(right.last.dx, right.last.dy);
    }

    if (settings.smoothEdges && right.length > 2) {
      for (var i = right.length - 2; i >= 1; i--) {
        final mid = Offset(
          (right[i].dx + right[i - 1].dx) * 0.5,
          (right[i].dy + right[i - 1].dy) * 0.5,
        );
        path.quadraticBezierTo(right[i].dx, right[i].dy, mid.dx, mid.dy);
      }
      path.lineTo(right.first.dx, right.first.dy);
    } else {
      for (var i = right.length - 2; i >= 0; i--) {
        path.lineTo(right[i].dx, right[i].dy);
      }
    }

    // Start cap (rounded curve vs sharp calligraphic point)
    if (settings.fadeShape == FadeShape.rounded) {
      final startDx = pts[0].dx - pts[1].dx;
      final startDy = pts[0].dy - pts[1].dy;
      final startLen = math.sqrt(startDx * startDx + startDy * startDy);
      final startRad = (left.first - right.first).distance * 0.5;
      final ext = startLen > 1e-4
          ? Offset(
              pts.first.dx + (startDx / startLen) * startRad,
              pts.first.dy + (startDy / startLen) * startRad,
            )
          : pts.first;
      path.quadraticBezierTo(ext.dx, ext.dy, left.first.dx, left.first.dy);
    } else {
      path.lineTo(pts.first.dx, pts.first.dy);
    }

    path.close();
    return path;
  }

  /// Snaps a point mathematically onto the active drawing ruler.
  static Offset snapToRuler(
    Offset pt,
    RulerMode mode,
    Size canvasSize, {
    double straightAngleRad = 0,
    Offset? anchor,
  }) {
    final cx = canvasSize.width / 2;
    final cy = canvasSize.height / 2;
    switch (mode) {
      case RulerMode.off:
        return pt;
      case RulerMode.straight:
        final origin = anchor ?? Offset(cx, cy);
        final dir = Offset(math.cos(straightAngleRad), math.sin(straightAngleRad));
        final rel = pt - origin;
        final proj = rel.dx * dir.dx + rel.dy * dir.dy;
        return origin + dir * proj;
      case RulerMode.circular:
        final center = Offset(cx, cy);
        final r = anchor != null ? (anchor - center).distance : (pt - center).distance;
        final a = math.atan2(pt.dy - cy, pt.dx - cx);
        return Offset(cx + math.cos(a) * r, cy + math.sin(a) * r);
      case RulerMode.elliptical:
        final rx = canvasSize.width * 0.34;
        final ry = canvasSize.height * 0.24;
        final a = math.atan2((pt.dy - cy) / ry, (pt.dx - cx) / rx);
        return Offset(cx + math.cos(a) * rx, cy + math.sin(a) * ry);
      case RulerMode.radial:
        final center = Offset(cx, cy);
        final a = anchor != null
            ? math.atan2(anchor.dy - cy, anchor.dx - cx)
            : math.atan2(pt.dy - cy, pt.dx - cx);
        final d = (pt - center).distance;
        return Offset(cx + math.cos(a) * d, cy + math.sin(a) * d);
    }
  }

  /// Returns mirrored/rotated point copies for the active symmetry mode.
  static List<Offset> expandSymmetry(
    Offset pt,
    SymmetryMode mode,
    Size canvasSize, {
    int radialDivisions = 8,
  }) {
    final cx = canvasSize.width / 2;
    final cy = canvasSize.height / 2;
    switch (mode) {
      case SymmetryMode.off:
      case SymmetryMode.perspective:
      case SymmetryMode.isometric:
        return [pt];
      case SymmetryMode.vertical:
        return [pt, Offset(canvasSize.width - pt.dx, pt.dy)];
      case SymmetryMode.quad:
        return [
          pt,
          Offset(canvasSize.width - pt.dx, pt.dy),
          Offset(pt.dx, canvasSize.height - pt.dy),
          Offset(canvasSize.width - pt.dx, canvasSize.height - pt.dy),
        ];
      case SymmetryMode.kaleidoscope:
        final n = radialDivisions.clamp(3, 16).toInt();
        final dx = pt.dx - cx;
        final dy = pt.dy - cy;
        final r = math.sqrt(dx * dx + dy * dy);
        final baseAngle = math.atan2(dy, dx);
        return List.generate(n, (i) {
          final a = baseAngle + (2 * math.pi * i) / n;
          return Offset(cx + math.cos(a) * r, cy + math.sin(a) * r);
        });
    }
  }

  /// Smart Shape recognizer: returns clean Path for rough freehand lines, rectangles, or circles/ovals.
  static Path? recognizeSmartShape(List<Offset> points, double tolerance) {
    if (points.length < 6) return null;
    final first = points.first;
    final last = points.last;
    var pathLen = 0.0;
    var minX = first.dx, maxX = first.dx, minY = first.dy, maxY = first.dy;

    for (var i = 1; i < points.length; i++) {
      final p = points[i];
      pathLen += (p - points[i - 1]).distance;
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }

    final straightDist = (last - first).distance;
    if (pathLen < 24) return null;

    if (straightDist / pathLen > (0.94 - (1 - tolerance) * 0.14)) {
      return Path()
        ..moveTo(first.dx, first.dy)
        ..lineTo(last.dx, last.dy);
    }

    final w = maxX - minX;
    final h = maxY - minY;
    final closedDist = (last - first).distance;
    if (w < 20 || h < 20 || closedDist > math.max(w, h) * 0.45) {
      return null;
    }

    final cx = (minX + maxX) / 2;
    final cy = (minY + maxY) / 2;
    final rx = w / 2;
    final ry = h / 2;
    var errSum = 0.0;
    for (final p in points) {
      final nx = (p.dx - cx) / rx;
      final ny = (p.dy - cy) / ry;
      errSum += (math.sqrt(nx * nx + ny * ny) - 1.0).abs();
    }
    if (errSum / points.length < 0.18 + (1 - tolerance) * 0.12) {
      return Path()..addOval(Rect.fromLTRB(minX, minY, maxX, maxY));
    }

    var edgeErr = 0.0;
    for (final p in points) {
      final dx = math.min((p.dx - minX).abs(), (p.dx - maxX).abs()) / w;
      final dy = math.min((p.dy - minY).abs(), (p.dy - maxY).abs()) / h;
      edgeErr += math.min(dx, dy);
    }
    if (edgeErr / points.length < 0.14 + (1 - tolerance) * 0.1) {
      return Path()..addRect(Rect.fromLTRB(minX, minY, maxX, maxY));
    }

    return null;
  }

  /// Build clean vector Path for all 26 template shapes.
  static Path buildShapePath(
    ShapeToolMode mode,
    Offset start,
    Offset end, {
    double cornerRadius = 20,
  }) {
    final rect = Rect.fromPoints(start, end);
    final path = Path();
    switch (mode) {
      case ShapeToolMode.off:
      case ShapeToolMode.line:
      case ShapeToolMode.polyline:
        path.moveTo(start.dx, start.dy);
        path.lineTo(end.dx, end.dy);
      case ShapeToolMode.dashedLine:
        final dist = (end - start).distance;
        const dash = 18.0;
        const gap = 12.0;
        if (dist > 1) {
          final dir = (end - start) / dist;
          for (double d = 0; d < dist; d += dash + gap) {
            final p0 = start + dir * d;
            final p1 = start + dir * math.min(d + dash, dist);
            path.moveTo(p0.dx, p0.dy);
            path.lineTo(p1.dx, p1.dy);
          }
        }
      case ShapeToolMode.rectangle:
        path.addRect(rect);
      case ShapeToolMode.roundedRect:
        path.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(cornerRadius)));
      case ShapeToolMode.circle:
        final side = math.max(rect.width, rect.height);
        path.addOval(Rect.fromCenter(center: rect.center, width: side, height: side));
      case ShapeToolMode.ellipse:
        path.addOval(rect);
      case ShapeToolMode.triangle:
        path.moveTo(rect.center.dx, rect.top);
        path.lineTo(rect.right, rect.bottom);
        path.lineTo(rect.left, rect.bottom);
        path.close();
      case ShapeToolMode.rightTriangle:
        path.moveTo(rect.left, rect.top);
        path.lineTo(rect.right, rect.bottom);
        path.lineTo(rect.left, rect.bottom);
        path.close();
      case ShapeToolMode.diamond:
        path.moveTo(rect.center.dx, rect.top);
        path.lineTo(rect.right, rect.center.dy);
        path.lineTo(rect.center.dx, rect.bottom);
        path.lineTo(rect.left, rect.center.dy);
        path.close();
      case ShapeToolMode.pentagon:
        _addRegularPolygon(path, rect, 5);
      case ShapeToolMode.hexagon:
        _addRegularPolygon(path, rect, 6);
      case ShapeToolMode.octagon:
        _addRegularPolygon(path, rect, 8);
      case ShapeToolMode.star5:
        _addStar(path, rect, 5, 0.45);
      case ShapeToolMode.star8:
        _addStar(path, rect, 8, 0.52);
      case ShapeToolMode.burst:
        _addStar(path, rect, 14, 0.62);
      case ShapeToolMode.heart:
        final w = rect.width;
        final h = rect.height;
        final l = rect.left;
        final t = rect.top;
        path.moveTo(l + w * 0.5, t + h * 0.25);
        path.cubicTo(l + w * 0.5, t, l, t, l, t + h * 0.35);
        path.cubicTo(l, t + h * 0.65, l + w * 0.5, t + h * 0.85, l + w * 0.5, t + h);
        path.cubicTo(l + w * 0.5, t + h * 0.85, l + w, t + h * 0.65, l + w, t + h * 0.35);
        path.cubicTo(l + w, t, l + w * 0.5, t, l + w * 0.5, t + h * 0.25);
        path.close();
      case ShapeToolMode.cross:
        final tx = rect.width * 0.32;
        final ty = rect.height * 0.32;
        path.moveTo(rect.left + tx, rect.top);
        path.lineTo(rect.right - tx, rect.top);
        path.lineTo(rect.right - tx, rect.top + ty);
        path.lineTo(rect.right, rect.top + ty);
        path.lineTo(rect.right, rect.bottom - ty);
        path.lineTo(rect.right - tx, rect.bottom - ty);
        path.lineTo(rect.right - tx, rect.bottom);
        path.lineTo(rect.left + tx, rect.bottom);
        path.lineTo(rect.left + tx, rect.bottom - ty);
        path.lineTo(rect.left, rect.bottom - ty);
        path.lineTo(rect.left, rect.top + ty);
        path.lineTo(rect.left + tx, rect.top + ty);
        path.close();
      case ShapeToolMode.arrow:
        final a = math.atan2(end.dy - start.dy, end.dx - start.dx);
        const head = 28.0;
        path.moveTo(start.dx, start.dy);
        path.lineTo(end.dx, end.dy);
        path.moveTo(end.dx - head * math.cos(a - 0.5), end.dy - head * math.sin(a - 0.5));
        path.lineTo(end.dx, end.dy);
        path.lineTo(end.dx - head * math.cos(a + 0.5), end.dy - head * math.sin(a + 0.5));
      case ShapeToolMode.doubleArrow:
        final a = math.atan2(end.dy - start.dy, end.dx - start.dx);
        const head = 24.0;
        path.moveTo(start.dx, start.dy);
        path.lineTo(end.dx, end.dy);
        path.moveTo(end.dx - head * math.cos(a - 0.5), end.dy - head * math.sin(a - 0.5));
        path.lineTo(end.dx, end.dy);
        path.lineTo(end.dx - head * math.cos(a + 0.5), end.dy - head * math.sin(a + 0.5));
        path.moveTo(start.dx + head * math.cos(a - 0.5), start.dy + head * math.sin(a - 0.5));
        path.lineTo(start.dx, start.dy);
        path.lineTo(start.dx + head * math.cos(a + 0.5), start.dy + head * math.sin(a + 0.5));
      case ShapeToolMode.crescent:
        final outer = Path()..addOval(rect);
        final inner = Path()
          ..addOval(rect.shift(Offset(rect.width * 0.28, -rect.height * 0.06)));
        return Path.combine(PathOperation.difference, outer, inner);
      case ShapeToolMode.cloud:
        final w = rect.width;
        final h = rect.height;
        final base = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(
                rect.left + w * 0.08,
                rect.top + h * 0.52,
                rect.right - w * 0.08,
                rect.bottom - h * 0.04,
              ),
              Radius.circular(math.max(4.0, h * 0.24)),
            ),
          );
        final puffs = <Rect>[
          Rect.fromCenter(
            center: Offset(rect.left + w * 0.23, rect.top + h * 0.62),
            width: w * 0.40,
            height: h * 0.54,
          ),
          Rect.fromCenter(
            center: Offset(rect.left + w * 0.38, rect.top + h * 0.38),
            width: w * 0.42,
            height: h * 0.58,
          ),
          Rect.fromCenter(
            center: Offset(rect.left + w * 0.58, rect.top + h * 0.31),
            width: w * 0.46,
            height: h * 0.60,
          ),
          Rect.fromCenter(
            center: Offset(rect.left + w * 0.78, rect.top + h * 0.58),
            width: w * 0.40,
            height: h * 0.54,
          ),
        ];
        var unified = base;
        for (final r in puffs) {
          final puff = Path()..addOval(r);
          unified = Path.combine(PathOperation.union, unified, puff);
        }
        return unified;
      case ShapeToolMode.curve:
        final mid = Offset((start.dx + end.dx) / 2, math.min(start.dy, end.dy) - rect.height * 0.4 - 40);
        path.moveTo(start.dx, start.dy);
        path.quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy);
      case ShapeToolMode.speechBubble:
        final bubble = Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom - rect.height * 0.22);
        path.addRRect(RRect.fromRectAndRadius(bubble, Radius.circular(math.min(bubble.width, bubble.height) * 0.25)));
        path.moveTo(bubble.left + bubble.width * 0.25, bubble.bottom);
        path.lineTo(bubble.left + bubble.width * 0.14, rect.bottom);
        path.lineTo(bubble.left + bubble.width * 0.42, bubble.bottom);
      case ShapeToolMode.thoughtBubble:
        final bubble = Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom - rect.height * 0.26);
        path.addOval(bubble);
        path.addOval(Rect.fromCircle(
          center: Offset(rect.left + rect.width * 0.3, rect.bottom - rect.height * 0.16),
          radius: math.max(4, rect.shortestSide * 0.065),
        ));
        path.addOval(Rect.fromCircle(
          center: Offset(rect.left + rect.width * 0.19, rect.bottom - rect.height * 0.05),
          radius: math.max(3, rect.shortestSide * 0.038),
        ));
      case ShapeToolMode.banner:
        final notch = rect.width * 0.12;
        path.moveTo(rect.left, rect.top);
        path.lineTo(rect.right, rect.top);
        path.lineTo(rect.right - notch, rect.center.dy);
        path.lineTo(rect.right, rect.bottom);
        path.lineTo(rect.left, rect.bottom);
        path.lineTo(rect.left + notch, rect.center.dy);
        path.close();
    }
    return path;
  }

  static void _addRegularPolygon(Path path, Rect rect, int sides) {
    final c = rect.center;
    final rx = rect.width / 2;
    final ry = rect.height / 2;
    for (var i = 0; i < sides; i++) {
      final a = -math.pi / 2 + (2 * math.pi * i) / sides;
      final pt = Offset(c.dx + math.cos(a) * rx, c.dy + math.sin(a) * ry);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
  }

  static void _addStar(Path path, Rect rect, int points, double innerRatio) {
    final c = rect.center;
    final rx = rect.width / 2;
    final ry = rect.height / 2;
    for (var i = 0; i < points * 2; i++) {
      final scale = i.isEven ? 1.0 : innerRatio;
      final a = -math.pi / 2 + (math.pi * i) / points;
      final pt = Offset(c.dx + math.cos(a) * rx * scale, c.dy + math.sin(a) * ry * scale);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
  }

  static String formatRelativeTime(int timestampMs) {
    final diffSec = ((DateTime.now().millisecondsSinceEpoch - timestampMs) / 1000).floor();
    if (diffSec < 60) return 'Just now';
    final min = (diffSec / 60).floor();
    if (min < 60) return '${min}m ago';
    final hr = (min / 60).floor();
    if (hr < 24) return '${hr}h ago';
    final day = (hr / 24).floor();
    return '${day}d ago';
  }
}
