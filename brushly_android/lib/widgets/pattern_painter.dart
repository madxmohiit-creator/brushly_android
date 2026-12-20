import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/studio_models.dart';

/// Crisp procedural tileable material pattern painter (zero external assets).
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
      case 'dots':
        for (double y = step * 0.25; y < size.height; y += step * 0.5) {
          final rowOffset = ((y / (step * 0.5)).round() % 2 == 0) ? 0.0 : step * 0.25;
          for (double x = step * 0.25; x < size.width + step; x += step * 0.5) {
            canvas.drawCircle(Offset(x + rowOffset, y), step * 0.12, fill);
          }
        }
      case 'stripes':
        for (double i = -size.height; i < size.width + size.height; i += step * 0.45) {
          canvas.drawLine(
            Offset(i, 0),
            Offset(i + size.height, size.height),
            fg..strokeWidth = step * 0.14,
          );
        }
      case 'hex':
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
            canvas.drawPath(path, fg);
          }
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

  @override
  bool shouldRepaint(covariant MaterialPatternPainter oldDelegate) =>
      oldDelegate.pattern.id != pattern.id || oldDelegate.tileSize != tileSize;
}
