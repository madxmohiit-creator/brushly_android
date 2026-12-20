import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/studio_models.dart';

/// Crisp procedural tileable material pattern painter — 100% original & royalty-free.
class MaterialPatternPainter extends CustomPainter {
  const MaterialPatternPainter({
    required this.pattern,
    this.tileSize = 36,
  });

  final MaterialPattern pattern;
  final double tileSize;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = Color(pattern.colorB);
    canvas.drawRect(Offset.zero & size, bg);

    final fg = Paint()
      ..color = Color(pattern.colorA)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final fill = Paint()
      ..color = Color(pattern.colorA)
      ..style = PaintingStyle.fill;

    final step = tileSize.clamp(12.0, 120.0).toDouble();

    switch (pattern.kind) {
      case 'wave':
        for (double y = 0; y <= size.height + step; y += step * 0.5) {
          final offset = ((y / (step * 0.5)).round() % 2 == 0) ? 0.0 : step / 2;
          for (double x = -step; x <= size.width + step; x += step) {
            canvas.drawCircle(Offset(x + offset, y), step * 0.48, fg);
            canvas.drawCircle(Offset(x + offset, y), step * 0.28, fg);
          }
        }
      case 'scales':
        for (double y = 0; y <= size.height + step; y += step * 0.45) {
          final shift = ((y / (step * 0.45)).round() % 2 == 0) ? 0.0 : step * 0.5;
          for (double x = -step; x <= size.width + step; x += step) {
            final rect = Rect.fromCircle(center: Offset(x + shift, y), radius: step * 0.5);
            canvas.drawArc(rect, 0, math.pi, false, fg..strokeWidth = 2.0);
          }
        }
      case 'sakura':
        final petalPaint = Paint()..color = Color(pattern.colorA).withValues(alpha: 0.72);
        for (double y = step * 0.5; y < size.height + step; y += step) {
          for (double x = step * 0.5; x < size.width + step; x += step) {
            final shift = ((y / step).round() % 2 == 0) ? 0.0 : step * 0.5;
            final c = Offset(x + shift, y);
            for (var p = 0; p < 5; p++) {
              final a = (2 * math.pi * p) / 5;
              final pc = Offset(c.dx + math.cos(a) * step * 0.16, c.dy + math.sin(a) * step * 0.16);
              canvas.drawCircle(pc, step * 0.1, petalPaint);
            }
            canvas.drawCircle(c, step * 0.05, Paint()..color = const Color(0xFFFDE68A));
          }
        }
      case 'weave':
        for (double y = 0; y < size.height; y += step * 0.35) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), fg..strokeWidth = 2);
        }
        for (double x = 0; x < size.width; x += step * 0.35) {
          canvas.drawLine(
            Offset(x, 0),
            Offset(x, size.height),
            Paint()
              ..color = Color(pattern.colorA).withValues(alpha: 0.45)
              ..strokeWidth = 2,
          );
        }
      case 'plaid':
        final p1 = Paint()
          ..color = Color(pattern.colorA).withValues(alpha: 0.32)
          ..strokeWidth = step * 0.25;
        final p2 = Paint()
          ..color = Color(pattern.colorA).withValues(alpha: 0.55)
          ..strokeWidth = step * 0.08;
        for (double x = 0; x < size.width + step; x += step) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), p1);
          canvas.drawLine(Offset(x + step * 0.5, 0), Offset(x + step * 0.5, size.height), p2);
        }
        for (double y = 0; y < size.height + step; y += step) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p1);
          canvas.drawLine(Offset(0, y + step * 0.5), Offset(size.width, y + step * 0.5), p2);
        }
      case 'chevron':
        for (double y = 0; y < size.height + step; y += step * 0.5) {
          final path = Path();
          for (double x = -step; x <= size.width + step; x += step) {
            if (x == -step) {
              path.moveTo(x, y);
            } else {
              path.lineTo(x, y);
            }
            path.lineTo(x + step * 0.5, y - step * 0.26);
          }
          canvas.drawPath(path, fg..strokeWidth = 2.2);
        }
      case 'dots':
        for (double y = step * 0.25; y < size.height; y += step * 0.5) {
          final rowOffset = ((y / (step * 0.5)).round() % 2 == 0) ? 0.0 : step * 0.25;
          for (double x = step * 0.25; x < size.width + step; x += step * 0.5) {
            canvas.drawCircle(Offset(x + rowOffset, y), step * 0.12, fill);
          }
        }
      case 'checker':
        final half = step * 0.5;
        for (double y = 0; y < size.height; y += half) {
          for (double x = 0; x < size.width; x += half) {
            if (((x / half).floor() + (y / half).floor()) % 2 == 0) {
              canvas.drawRect(Rect.fromLTWH(x, y, half, half), fill);
            }
          }
        }
      case 'stars':
        for (double y = step * 0.45; y < size.height + step; y += step) {
          final shift = ((y / step).round() % 2 == 0) ? 0.0 : step * 0.5;
          for (double x = step * 0.45; x < size.width + step; x += step) {
            _drawStar(canvas, Offset(x + shift, y), step * 0.2, step * 0.09, fill);
          }
        }
      case 'confetti':
        final rng = math.Random(101);
        final colors = [
          const Color(0xFFF43F5E),
          const Color(0xFF3B82F6),
          const Color(0xFF10B981),
          const Color(0xFFF59E0B),
          const Color(0xFF8B5CF6),
        ];
        for (var i = 0; i < 85; i++) {
          final cx = rng.nextDouble() * size.width;
          final cy = rng.nextDouble() * size.height;
          canvas.save();
          canvas.translate(cx, cy);
          canvas.rotate(rng.nextDouble() * math.pi);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: step * 0.28, height: step * 0.1),
              const Radius.circular(2),
            ),
            Paint()..color = colors[i % colors.length],
          );
          canvas.restore();
        }
      case 'waves_soft':
        for (double y = step * 0.35; y < size.height + step; y += step * 0.45) {
          final path = Path()..moveTo(0, y);
          for (double x = 0; x <= size.width + step; x += step * 0.2) {
            path.lineTo(x, y + math.sin((x / step) * math.pi * 2) * step * 0.12);
          }
          canvas.drawPath(path, fg..strokeWidth = 2.0);
        }
      case 'stripes':
        for (double i = -size.height; i < size.width + size.height; i += step * 0.45) {
          canvas.drawLine(
            Offset(i, 0),
            Offset(i + size.height, size.height),
            fg..strokeWidth = step * 0.14,
          );
        }
      case 'crosshatch':
        for (double i = -size.height; i < size.width + size.height; i += step * 0.28) {
          canvas.drawLine(
            Offset(i, 0),
            Offset(i + size.height, size.height),
            fg..strokeWidth = 1.0,
          );
          canvas.drawLine(
            Offset(i, size.height),
            Offset(i + size.height, 0),
            fg..strokeWidth = 1.0,
          );
        }
      case 'hex':
      case 'honeycomb':
        final r = step * 0.42;
        final dx = r * 1.5;
        final dy = r * math.sqrt(3);
        for (double x = 0; x < size.width + r * 2; x += dx) {
          final shift = ((x / dx).round() % 2 == 0) ? 0.0 : dy / 2;
          for (double y = -dy; y < size.height + dy; y += dy) {
            final path = Path();
            for (var k = 0; k < 6; k++) {
              final a = (math.pi / 3) * k;
              final px = x + math.cos(a) * r;
              final py = y + shift + math.sin(a) * r;
              if (k == 0) {
                path.moveTo(px, py);
              } else {
                path.lineTo(px, py);
              }
            }
            path.close();
            if (pattern.kind == 'honeycomb') {
              canvas.drawPath(
                path,
                Paint()..color = Color(pattern.colorA).withValues(alpha: 0.18),
              );
            }
            canvas.drawPath(path, fg..strokeWidth = pattern.kind == 'honeycomb' ? 2.2 : 1.5);
          }
        }
      case 'mesh':
        for (double x = 0; x <= size.width; x += step * 0.35) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), fg..strokeWidth = 0.8);
        }
        for (double y = 0; y <= size.height; y += step * 0.35) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), fg..strokeWidth = 0.8);
        }
      case 'diamond':
        for (double y = 0; y < size.height + step; y += step) {
          for (double x = 0; x < size.width + step; x += step) {
            final path = Path()
              ..moveTo(x, y - step * 0.4)
              ..lineTo(x + step * 0.4, y)
              ..lineTo(x, y + step * 0.4)
              ..lineTo(x - step * 0.4, y)
              ..close();
            canvas.drawPath(path, fill);
          }
        }
      case 'bricks':
        final brickH = step * 0.42;
        final brickW = step * 0.9;
        for (double y = 0; y < size.height + brickH; y += brickH) {
          final shift = ((y / brickH).round() % 2 == 0) ? 0.0 : -brickW * 0.5;
          for (double x = shift; x < size.width + brickW; x += brickW) {
            final rect = Rect.fromLTWH(x + 2, y + 2, brickW - 4, brickH - 4);
            canvas.drawRRect(
              RRect.fromRectAndRadius(rect, const Radius.circular(3)),
              Paint()..color = Color(pattern.colorA).withValues(alpha: 0.78),
            );
          }
        }
      case 'wood':
        for (double y = 0; y < size.height; y += step * 0.25) {
          final path = Path()..moveTo(0, y);
          for (double x = 0; x <= size.width; x += 12) {
            final wave = math.sin((x + y * 2) * 0.045) * 4.5;
            path.lineTo(x, y + wave);
          }
          canvas.drawPath(
            path,
            Paint()
              ..color = Color(pattern.colorA).withValues(alpha: 0.35)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6,
          );
        }
      case 'terrazzo':
        final rng = math.Random(77);
        final chips = [
          const Color(0xFF0F172A),
          const Color(0xFF0D9488),
          const Color(0xFFE11D48),
          const Color(0xFFD97706),
          const Color(0xFF6366F1),
        ];
        for (var i = 0; i < 65; i++) {
          final cx = rng.nextDouble() * size.width;
          final cy = rng.nextDouble() * size.height;
          final p = Path()..moveTo(cx, cy);
          final sides = 3 + rng.nextInt(3);
          for (var s = 1; s < sides; s++) {
            final a = (2 * math.pi * s) / sides;
            final rad = step * (0.12 + rng.nextDouble() * 0.16);
            p.lineTo(cx + math.cos(a) * rad, cy + math.sin(a) * rad);
          }
          p.close();
          canvas.drawPath(p, Paint()..color = chips[i % chips.length].withValues(alpha: 0.8));
        }
      case 'stone':
        final rng = math.Random(42);
        for (var i = 0; i < 240; i++) {
          final x = rng.nextDouble() * size.width;
          final y = rng.nextDouble() * size.height;
          canvas.drawCircle(
            Offset(x, y),
            0.8 + rng.nextDouble() * 1.4,
            Paint()
              ..color = Color(pattern.colorA).withValues(alpha: 0.12 + rng.nextDouble() * 0.25),
          );
        }
      case 'lattice':
        for (double x = 0; x <= size.width; x += step * 0.5) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), fg..strokeWidth = 2);
        }
        for (double y = 0; y <= size.height; y += step * 0.5) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), fg..strokeWidth = 2);
        }
      case 'clouds':
        for (double y = step * 0.5; y < size.height + step; y += step) {
          for (double x = step * 0.5; x < size.width + step; x += step * 1.2) {
            canvas.drawOval(
              Rect.fromCenter(center: Offset(x, y), width: step * 1.1, height: step * 0.55),
              Paint()..color = Color(pattern.colorA).withValues(alpha: 0.22),
            );
          }
        }
    }
  }

  void _drawStar(Canvas canvas, Offset center, double outerR, double innerR, Paint paint) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outerR : innerR;
      final a = -math.pi / 2 + (i * math.pi) / 5;
      final pt = Offset(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant MaterialPatternPainter oldDelegate) =>
      oldDelegate.pattern.id != pattern.id || oldDelegate.tileSize != tileSize;
}
