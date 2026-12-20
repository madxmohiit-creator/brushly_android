import 'dart:math' as math;
import 'dart:ui';
import '../models/studio_models.dart';

class GeometryUtils {
  /// Real-time exponential moving average stabilizer for smooth stylus/touch input.
  static Offset stabilizePoint(Offset current, Offset target, int constant) {
    final t = 1.0 - (constant.clamp(0, 100) / 115.0);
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

  /// Compute stroke taper multiplier (0..1) along normalized position u (0..1).
  static double fadeFactor(
    double u,
    StabilizerSettings settings,
    double brushTaper,
  ) {
    final active = settings.forceFade || brushTaper > 0.05;
    if (!active) return 1.0;
    final startFrac = settings.forceFade
        ? (settings.fadeStart / 100.0) * 0.45
        : brushTaper * 0.25;
    final endFrac = settings.forceFade
        ? (settings.fadeEnd / 100.0) * 0.45
        : brushTaper * 0.25;

    var factor = 1.0;
    if (startFrac > 0.001 && u < startFrac) {
      factor = (u / startFrac).clamp(0.08, 1.0).toDouble();
    } else if (endFrac > 0.001 && u > 1.0 - endFrac) {
      factor = ((1.0 - u) / endFrac).clamp(0.08, 1.0).toDouble();
    }
    if (settings.fadeShape == FadeShape.rounded) {
      return math.sqrt(factor);
    }
    return factor;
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

    // 1. Line recognition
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

    // 2. Circle / Ellipse recognition by radial variance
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
    final avgErr = errSum / points.length;
    if (avgErr < 0.18 + (1 - tolerance) * 0.12) {
      return Path()..addOval(Rect.fromLTRB(minX, minY, maxX, maxY));
    }

    // 3. Rectangle recognition by bounding-box edge proximity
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

  /// Build clean Path for explicit shape tools.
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
      case ShapeToolMode.rectangle:
        path.addRect(rect);
      case ShapeToolMode.roundedRect:
        path.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(cornerRadius)));
      case ShapeToolMode.circle:
        final side = math.max(rect.width, rect.height);
        final circleRect = Rect.fromCenter(center: rect.center, width: side, height: side);
        path.addOval(circleRect);
      case ShapeToolMode.ellipse:
        path.addOval(rect);
      case ShapeToolMode.polygon:
        final c = rect.center;
        final rx = rect.width / 2;
        final ry = rect.height / 2;
        for (var i = 0; i < 6; i++) {
          final a = -math.pi / 2 + (i * math.pi) / 3;
          final pt = Offset(c.dx + math.cos(a) * rx, c.dy + math.sin(a) * ry);
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        path.close();
      case ShapeToolMode.arrow:
        final a = math.atan2(end.dy - start.dy, end.dx - start.dx);
        final head = 28.0;
        path.moveTo(start.dx, start.dy);
        path.lineTo(end.dx, end.dy);
        path.moveTo(end.dx - head * math.cos(a - 0.5), end.dy - head * math.sin(a - 0.5));
        path.lineTo(end.dx, end.dy);
        path.lineTo(end.dx - head * math.cos(a + 0.5), end.dy - head * math.sin(a + 0.5));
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
    }
    return path;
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
