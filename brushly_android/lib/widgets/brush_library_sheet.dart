import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../data/presets.dart';
import '../models/studio_models.dart';
import '../utils/brush_engine.dart';

class BrushLibrarySheet extends StatefulWidget {
  const BrushLibrarySheet({
    super.key,
    required this.brushes,
    required this.activeBrush,
    required this.brushColor,
    required this.onSelectBrush,
    required this.onUpdateBrush,
    required this.onDuplicateBrush,
  });

  final List<BrushPreset> brushes;
  final BrushPreset activeBrush;
  final Color brushColor;
  final ValueChanged<BrushPreset> onSelectBrush;
  final ValueChanged<BrushPreset> onUpdateBrush;
  final ValueChanged<BrushPreset> onDuplicateBrush;

  @override
  State<BrushLibrarySheet> createState() => _BrushLibrarySheetState();
}

class _BrushLibrarySheetState extends State<BrushLibrarySheet> {
  String _tab = 'Basic'; // Basic | Custom | Featured
  String _category = 'All';
  String _search = '';
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filtered = widget.brushes.where((b) {
      if (_tab != 'All' && _tab != 'Custom' && b.tab != _tab) return false;
      if (_tab == 'Custom' && b.tab != 'Custom') return false;
      if (_category != 'All' && b.category != _category) return false;
      if (_search.trim().isNotEmpty &&
          !b.name.toLowerCase().contains(_search.trim().toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, controller) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            children: [
              // Live active brush wavy preview
              Container(
                height: 62,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: CustomPaint(
                        painter: _BrushStrokePreviewPainter(
                          brush: widget.activeBrush,
                          color: widget.brushColor,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Duplicate to Custom',
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () {
                        widget.onDuplicateBrush(widget.activeBrush);
                        setState(() => _tab = 'Custom');
                      },
                    ),
                    IconButton(
                      tooltip: 'Tune brush settings',
                      icon: Icon(_editing ? Icons.check_circle : Icons.tune),
                      onPressed: () => setState(() => _editing = !_editing),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (_editing)
                Expanded(
                  child: ListView(
                    controller: controller,
                    children: [
                      Text(
                        'Edit ${widget.activeBrush.name}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      _tuneRow('Hardness', widget.activeBrush.hardness, 0.05, 1.0, (v) {
                        widget.onUpdateBrush(widget.activeBrush.copyWith(hardness: v));
                      }),
                      _tuneRow('Spacing', widget.activeBrush.spacing, 0.04, 0.8, (v) {
                        widget.onUpdateBrush(widget.activeBrush.copyWith(spacing: v));
                      }),
                      _tuneRow('Flow', widget.activeBrush.flow, 0.1, 1.0, (v) {
                        widget.onUpdateBrush(widget.activeBrush.copyWith(flow: v));
                      }),
                      _tuneRow('Scatter', widget.activeBrush.scatter, 0.0, 1.0, (v) {
                        widget.onUpdateBrush(widget.activeBrush.copyWith(scatter: v));
                      }),
                      _tuneRow('Jitter', widget.activeBrush.jitter, 0.0, 1.0, (v) {
                        widget.onUpdateBrush(widget.activeBrush.copyWith(jitter: v));
                      }),
                      _tuneRow('Taper', widget.activeBrush.taper, 0.0, 1.0, (v) {
                        widget.onUpdateBrush(widget.activeBrush.copyWith(taper: v));
                      }),
                      _tuneRow('Grain', widget.activeBrush.grain, 0.0, 1.0, (v) {
                        widget.onUpdateBrush(widget.activeBrush.copyWith(grain: v));
                      }),
                    ],
                  ),
                )
              else ...[
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'Basic', label: Text('Basic')),
                    ButtonSegment(value: 'Featured', label: Text('Featured')),
                    ButtonSegment(value: 'Custom', label: Text('Custom')),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) => setState(() => _tab = s.first),
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    hintText: 'Search brushes...',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: kBrushCategories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final cat = kBrushCategories[idx];
                      final active = cat == _category;
                      return ChoiceChip(
                        label: Text(cat),
                        selected: active,
                        onSelected: (_) => setState(() => _category = cat),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            _tab == 'Custom'
                                ? 'Tap + above to duplicate a brush into Custom.'
                                : 'No brushes match your filter.',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        )
                      : ListView.separated(
                          controller: controller,
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final brush = filtered[idx];
                            final selected = brush.id == widget.activeBrush.id;
                            return ListTile(
                              selected: selected,
                              selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.4),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              title: Text(
                                brush.name,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                              subtitle: Text(
                                '${brush.category} · ${brush.size.round()} px',
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: SizedBox(
                                width: 96,
                                height: 34,
                                child: CustomPaint(
                                  painter: _BrushStrokePreviewPainter(
                                    brush: brush,
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ),
                              onTap: () {
                                widget.onSelectBrush(brush);
                                Navigator.of(context).pop();
                              },
                            );
                          },
                        ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _tuneRow(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(width: 76, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
        Expanded(
          child: Slider(value: value.clamp(min, max).toDouble(), min: min, max: max, onChanged: onChanged),
        ),
        SizedBox(width: 42, child: Text('${(value * 100).round()}%', textAlign: TextAlign.end)),
      ],
    );
  }
}

class _BrushStrokePreviewPainter extends CustomPainter {
  const _BrushStrokePreviewPainter({required this.brush, required this.color});
  final BrushPreset brush;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = <Offset>[];
    for (var i = 0; i <= 28; i++) {
      final t = i / 28;
      final x = 10 + t * (size.width - 20);
      final y = size.height / 2 + math.sin(t * math.pi * 2) * (size.height * 0.24);
      pts.add(Offset(x, y));
    }

    if (BrushEngine.shouldUseDabEngine(brush)) {
      BrushEngine.paintDabStroke(
        canvas: canvas,
        pts: pts,
        brush: brush,
        color: color,
        brushSize: (brush.size * 0.48).clamp(4.0, 20.0).toDouble(),
        opacity: brush.opacity.clamp(0.3, 1.0).toDouble(),
        isEraser: false,
        seed: brush.id.hashCode,
      );
      return;
    }

    final p = Paint()
      ..color = color.withValues(alpha: brush.opacity.clamp(0.25, 1.0).toDouble())
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (brush.size * 0.28).clamp(2.0, 12.0).toDouble();
    if (brush.hardness < 0.5) {
      p.maskFilter = MaskFilter.blur(BlurStyle.normal, (1 - brush.hardness) * 4);
    }
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      if (i == 0) {
        path.moveTo(pts[i].dx, pts[i].dy);
      } else {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _BrushStrokePreviewPainter oldDelegate) {
    final a = oldDelegate.brush;
    final b = brush;
    return oldDelegate.color != color ||
        a.id != b.id ||
        a.size != b.size ||
        a.opacity != b.opacity ||
        a.hardness != b.hardness ||
        a.spacing != b.spacing ||
        a.flow != b.flow ||
        a.scatter != b.scatter ||
        a.jitter != b.jitter ||
        a.taper != b.taper ||
        a.grain != b.grain;
  }
}
