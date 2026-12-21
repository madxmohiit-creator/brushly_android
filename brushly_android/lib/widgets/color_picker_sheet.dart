import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

class ColorPickerSheet extends StatefulWidget {
  const ColorPickerSheet({
    super.key,
    required this.initialColor,
    required this.palette,
    required this.onColorChanged,
    required this.onSavePaletteColor,
    this.recentColors = const [],
  });

  final Color initialColor;
  final List<int> palette;
  final ValueChanged<Color> onColorChanged;
  final ValueChanged<Color> onSavePaletteColor;
  final List<Color> recentColors;

  @override
  State<ColorPickerSheet> createState() => _ColorPickerSheetState();
}

class _ColorPickerSheetState extends State<ColorPickerSheet> {
  late HSVColor _hsv;
  late double _alpha;
  late Color _prev;
  int _tab = 0; // 0: Palette, 1: RGB, 2: HSB
  final TextEditingController _hexCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _prev = widget.initialColor;
    _hsv = HSVColor.fromColor(widget.initialColor);
    _alpha = widget.initialColor.a;
    _syncHex();
  }

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  Color get _current => _hsv.toColor().withValues(alpha: _alpha.clamp(0.0, 1.0).toDouble());

  void _syncHex() {
    final c = _current;
    final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
    _hexCtrl.text = '#$r$g$b'.toUpperCase();
  }

  void _emit() {
    _syncHex();
    widget.onColorChanged(_current);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = _current;
    final rInt = (c.r * 255).round();
    final gInt = (c.g * 255).round();
    final bInt = (c.b * 255).round();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    'Color',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  Container(
                    width: 68,
                    height: 30,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Row(
                      children: [
                        Expanded(child: Container(color: c)),
                        Expanded(child: Container(color: _prev)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Interactive Hue Ring + SV Diamond
              SizedBox(
                width: 210,
                height: 210,
                child: GestureDetector(
                  onPanStart: (d) => _handleWheel(d.localPosition),
                  onPanUpdate: (d) => _handleWheel(d.localPosition),
                  child: CustomPaint(
                    painter: _ColorWheelPainter(hsv: _hsv),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    width: 112,
                    child: TextField(
                      controller: _hexCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Hex',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (v) {
                        final cleaned = v.replaceAll('#', '').trim();
                        if (cleaned.length == 6) {
                          final val = int.tryParse('FF$cleaned', radix: 16);
                          if (val != null) {
                            setState(() {
                              _hsv = HSVColor.fromColor(Color(val));
                              _emit();
                            });
                          }
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Alpha ${(_alpha * 100).round()}%', style: const TextStyle(fontSize: 12)),
                        Slider(
                          value: _alpha,
                          onChanged: (v) => setState(() {
                            _alpha = v;
                            _emit();
                          }),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (widget.recentColors.isNotEmpty) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Recent',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final rc in widget.recentColors)
                        GestureDetector(
                          onTap: () => setState(() {
                            _hsv = HSVColor.fromColor(rc);
                            _alpha = rc.a;
                            _emit();
                          }),
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: rc,
                              shape: BoxShape.circle,
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Palette')),
                  ButtonSegment(value: 1, label: Text('RGB')),
                  ButtonSegment(value: 2, label: Text('HSB')),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() => _tab = s.first),
              ),
              const SizedBox(height: 12),
              if (_tab == 0)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final hex in widget.palette)
                      GestureDetector(
                        onTap: () => setState(() {
                          _hsv = HSVColor.fromColor(Color(hex));
                          _emit();
                        }),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Color(hex),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                        ),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 16),
                      label: const Text('Save'),
                      onPressed: () => widget.onSavePaletteColor(_current),
                    ),
                  ],
                )
              else if (_tab == 1) ...[
                _channelRow('R', rInt.toDouble(), 255, Colors.red, (v) {
                  setState(() {
                    _hsv = HSVColor.fromColor(Color.fromARGB(255, v.round(), gInt, bInt));
                    _emit();
                  });
                }),
                _channelRow('G', gInt.toDouble(), 255, Colors.green, (v) {
                  setState(() {
                    _hsv = HSVColor.fromColor(Color.fromARGB(255, rInt, v.round(), bInt));
                    _emit();
                  });
                }),
                _channelRow('B', bInt.toDouble(), 255, Colors.blue, (v) {
                  setState(() {
                    _hsv = HSVColor.fromColor(Color.fromARGB(255, rInt, gInt, v.round()));
                    _emit();
                  });
                }),
              ] else ...[
                _channelRow('H', _hsv.hue, 360, scheme.primary, (v) {
                  setState(() {
                    _hsv = _hsv.withHue(v);
                    _emit();
                  });
                }),
                _channelRow('S', _hsv.saturation * 100, 100, scheme.primary, (v) {
                  setState(() {
                    _hsv = _hsv.withSaturation(v / 100);
                    _emit();
                  });
                }),
                _channelRow('B', _hsv.value * 100, 100, scheme.primary, (v) {
                  setState(() {
                    _hsv = _hsv.withValue(v / 100);
                    _emit();
                  });
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _handleWheel(Offset pos) {
    const center = Offset(105, 105);
    final dx = pos.dx - center.dx;
    final dy = pos.dy - center.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    setState(() {
      if (dist >= 68) {
        final angle = (math.atan2(dy, dx) * 180 / math.pi + 360) % 360;
        _hsv = _hsv.withHue(angle);
      } else {
        final sx = ((dx + 58) / 116).clamp(0.0, 1.0).toDouble();
        final vy = (1.0 - (dy + 58) / 116).clamp(0.0, 1.0).toDouble();
        _hsv = _hsv.withSaturation(sx).withValue(vy);
      }
      _emit();
    });
  }

  Widget _channelRow(
    String label,
    double value,
    double max,
    Color active,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(width: 22, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
        Expanded(
          child: Slider(
            value: value.clamp(0.0, max).toDouble(),
            min: 0,
            max: max,
            activeColor: active,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 36,
          child: Text('${value.round()}', textAlign: TextAlign.end),
        ),
      ],
    );
  }
}

class _ColorWheelPainter extends CustomPainter {
  const _ColorWheelPainter({required this.hsv});
  final HSVColor hsv;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2 - 4;
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24
      ..shader = const SweepGradient(
        colors: [
          Color(0xFFFF0000),
          Color(0xFFFFFF00),
          Color(0xFF00FF00),
          Color(0xFF00FFFF),
          Color(0xFF0000FF),
          Color(0xFFFF00FF),
          Color(0xFFFF0000),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: outerR - 12));
    canvas.drawCircle(center, outerR - 12, ringPaint);

    // Hue thumb
    final ha = hsv.hue * math.pi / 180;
    final hPos = Offset(
      center.dx + math.cos(ha) * (outerR - 12),
      center.dy + math.sin(ha) * (outerR - 12),
    );
    canvas.drawCircle(
      hPos,
      9,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    // SV square
    final svRect = Rect.fromCenter(center: center, width: 112, height: 112);
    final pure = HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor();
    canvas.drawRect(
      svRect,
      Paint()
        ..shader = LinearGradient(colors: [Colors.white, pure]).createShader(svRect),
    );
    canvas.drawRect(
      svRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black],
        ).createShader(svRect),
    );

    final svPos = Offset(
      svRect.left + hsv.saturation * svRect.width,
      svRect.bottom - hsv.value * svRect.height,
    );
    canvas.drawCircle(
      svPos,
      7,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(covariant _ColorWheelPainter oldDelegate) =>
      oldDelegate.hsv != hsv;
}
