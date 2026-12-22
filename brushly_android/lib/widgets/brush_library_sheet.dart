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
    required this.brushSize,
    required this.brushOpacity,
    required this.onSizeChanged,
    required this.onOpacityChanged,
    required this.onSelectBrush,
    required this.onUpdateBrush,
    required this.onDuplicateBrush,
  });

  final List<BrushPreset> brushes;
  final BrushPreset activeBrush;
  final Color brushColor;
  final double brushSize;
  final double brushOpacity;
  final ValueChanged<double> onSizeChanged;
  final ValueChanged<double> onOpacityChanged;
  final ValueChanged<BrushPreset> onSelectBrush;
  final ValueChanged<BrushPreset> onUpdateBrush;
  final ValueChanged<BrushPreset> onDuplicateBrush;

  @override
  State<BrushLibrarySheet> createState() => _BrushLibrarySheetState();
}

class _BrushLibrarySheetState extends State<BrushLibrarySheet> {
  String _tab = 'Basic'; // Basic | Featured | Custom
  String _category = 'All';
  String _search = '';
  bool _showSearch = false;
  bool _editing = false;

  late BrushPreset _activeBrush;
  late double _liveSize;
  late double _liveOpacity;
  late final TextEditingController _searchCtrl;

  @override
  void initState() {
    super.initState();
    _activeBrush = widget.activeBrush;
    _liveSize = widget.brushSize.clamp(1.0, 200.0).toDouble();
    _liveOpacity = widget.brushOpacity.clamp(0.05, 1.0).toDouble();
    _searchCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _updateActiveBrush(BrushPreset updated) {
    setState(() => _activeBrush = updated);
    widget.onUpdateBrush(updated);
  }

  void _setLiveSize(double value) {
    final clamped = value.clamp(1.0, 200.0).toDouble();
    setState(() => _liveSize = clamped);
    widget.onSizeChanged(clamped);
  }

  void _setLiveOpacity(double value) {
    final clamped = value.clamp(0.05, 1.0).toDouble();
    setState(() => _liveOpacity = clamped);
    widget.onOpacityChanged(clamped);
  }

  void _toggleSearch() {
    setState(() {
      _showSearch = !_showSearch;
      if (!_showSearch) {
        _search = '';
        _searchCtrl.clear();
      }
    });
  }

  List<BrushPreset> get _filteredBrushes {
    final q = _search.trim().toLowerCase();
    return widget.brushes.where((b) {
      if (_tab != 'All' && b.tab != _tab) return false;
      if (_category != 'All' && b.category != _category) return false;
      if (q.isNotEmpty && !b.name.toLowerCase().contains(q)) return false;
      return true;
    }).toList();
  }

  Widget _buildPreviewCard(ColorScheme scheme, {required double height}) {
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: CustomPaint(
                painter: _BrushStrokePreviewPainter(
                  brush: _activeBrush,
                  color: widget.brushColor,
                  previewSize: _liveSize,
                  previewOpacity: _liveOpacity,
                ),
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Duplicate to Custom',
            icon: const Icon(Icons.add_circle_outline, size: 20),
            onPressed: () {
              widget.onDuplicateBrush(_activeBrush);
              setState(() => _tab = 'Custom');
            },
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: _editing ? 'Done tuning' : 'Tune brush settings',
            icon: Icon(
              _editing ? Icons.check_circle : Icons.tune,
              size: 20,
              color: _editing ? scheme.primary : null,
            ),
            onPressed: () => setState(() => _editing = !_editing),
          ),
          const SizedBox(width: 2),
        ],
      ),
    );
  }

  Widget _buildQuickSlider({
    required ColorScheme scheme,
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: value.clamp(min, max).toDouble(),
                min: min,
                max: max,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 38,
            child: Text(
              valueLabel,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabChips({bool expanded = false}) {
    const tabs = ['Basic', 'Featured', 'Custom'];
    final buttons = tabs.map((t) {
      final selected = _tab == t;
      final chip = ChoiceChip(
        label: Text(
          t,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        selected: selected,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        onSelected: (_) => setState(() => _tab = t),
      );
      if (expanded) return Expanded(child: Center(child: chip));
      return chip;
    }).toList();
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: expanded ? tabs.map((t) {
        return ChoiceChip(
          label: Text(t, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
          selected: _tab == t,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          onSelected: (_) => setState(() => _tab = t),
        );
      }).toList() : buttons,
    );
  }

  Widget _buildCategoryStrip() {
    return SizedBox(
      height: 32,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: kBrushCategories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, idx) {
          final cat = kBrushCategories[idx];
          final active = cat == _category;
          return ChoiceChip(
            label: Text(cat, style: const TextStyle(fontSize: 12)),
            selected: active,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            onSelected: (_) => setState(() => _category = cat),
          );
        },
      ),
    );
  }

  Widget _buildInlineSearchField() {
    return SizedBox(
      height: 38,
      child: TextField(
        controller: _searchCtrl,
        autofocus: true,
        onChanged: (v) => setState(() => _search = v),
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: 'Search brushes...',
          prefixIcon: const Icon(Icons.search, size: 17),
          suffixIcon: IconButton(
            icon: const Icon(Icons.close, size: 17),
            onPressed: _toggleSearch,
            visualDensity: VisualDensity.compact,
          ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
        ),
      ),
    );
  }

  Widget _buildTuneList(ScrollController controller) {
    return ListView(
      controller: controller,
      padding: const EdgeInsets.only(top: 2, bottom: 8),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            'Tune · ${_activeBrush.name}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
        ),
        _tuneRow('Hardness', _activeBrush.hardness, 0.05, 1.0, (v) {
          _updateActiveBrush(_activeBrush.copyWith(hardness: v));
        }),
        _tuneRow('Spacing', _activeBrush.spacing, 0.04, 0.8, (v) {
          _updateActiveBrush(_activeBrush.copyWith(spacing: v));
        }),
        _tuneRow('Flow', _activeBrush.flow, 0.1, 1.0, (v) {
          _updateActiveBrush(_activeBrush.copyWith(flow: v));
        }),
        _tuneRow('Scatter', _activeBrush.scatter, 0.0, 1.0, (v) {
          _updateActiveBrush(_activeBrush.copyWith(scatter: v));
        }),
        _tuneRow('Jitter', _activeBrush.jitter, 0.0, 1.0, (v) {
          _updateActiveBrush(_activeBrush.copyWith(jitter: v));
        }),
        _tuneRow('Taper', _activeBrush.taper, 0.0, 1.0, (v) {
          _updateActiveBrush(_activeBrush.copyWith(taper: v));
        }),
        _tuneRow('Grain', _activeBrush.grain, 0.0, 1.0, (v) {
          _updateActiveBrush(_activeBrush.copyWith(grain: v));
        }),
      ],
    );
  }

  Widget _buildBrushList(
    BuildContext context,
    ScrollController controller,
    ColorScheme scheme,
    List<BrushPreset> filtered, {
    required bool compact,
  }) {
    if (filtered.isEmpty) {
      return Center(
        child: Text(
          _tab == 'Custom'
              ? 'Tap + to duplicate a brush into Custom.'
              : 'No brushes match your filter.',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
        ),
      );
    }
    return ListView.separated(
      controller: controller,
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, idx) {
        final brush = filtered[idx];
        final selected = brush.id == _activeBrush.id;
        return ListTile(
          dense: compact,
          visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
          contentPadding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 0 : 2),
          selected: selected,
          selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.45),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Text(
            brush.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: compact ? 13 : 14),
          ),
          subtitle: Text(
            '${brush.category} · ${brush.size.round()} px',
            style: TextStyle(fontSize: compact ? 11 : 12),
          ),
          trailing: SizedBox(
            width: compact ? 82 : 96,
            height: compact ? 28 : 34,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final media = MediaQuery.sizeOf(context);
    final isLandscape = media.width > media.height && media.width >= 560;
    final filtered = _filteredBrushes;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: isLandscape ? 0.88 : 0.78,
      minChildSize: 0.48,
      maxChildSize: 0.94,
      builder: (context, controller) {
        if (isLandscape) {
          // Clean 2-pane landscape layout: left pane holds live preview + Size/Opacity shortcuts + tabs,
          // right pane dedicates full height to browsing or tuning brushes.
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 244,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildPreviewCard(scheme, height: 50),
                          const SizedBox(height: 8),
                          _buildQuickSlider(
                            scheme: scheme,
                            label: 'Size',
                            valueLabel: '${_liveSize.round()}px',
                            value: _liveSize,
                            min: 1,
                            max: 200,
                            onChanged: _setLiveSize,
                          ),
                          const SizedBox(height: 6),
                          _buildQuickSlider(
                            scheme: scheme,
                            label: 'Opacity',
                            valueLabel: '${(_liveOpacity * 100).round()}%',
                            value: _liveOpacity,
                            min: 0.05,
                            max: 1.0,
                            onChanged: _setLiveOpacity,
                          ),
                          const SizedBox(height: 10),
                          _buildTabChips(expanded: true),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  VerticalDivider(
                    width: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _editing
                        ? _buildTuneList(controller)
                        : Column(
                            children: [
                              if (_showSearch) ...[
                                _buildInlineSearchField(),
                                const SizedBox(height: 6),
                              ],
                              Row(
                                children: [
                                  Expanded(child: _buildCategoryStrip()),
                                  if (!_showSearch) ...[
                                    const SizedBox(width: 4),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Search brushes',
                                      icon: const Icon(Icons.search, size: 20),
                                      onPressed: _toggleSearch,
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: _buildBrushList(
                                  context,
                                  controller,
                                  scheme,
                                  filtered,
                                  compact: true,
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        }

        // Streamlined portrait layout: preview + Size/Opacity shortcuts + compact single filter bar.
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              children: [
                _buildPreviewCard(scheme, height: 56),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildQuickSlider(
                        scheme: scheme,
                        label: 'Sz',
                        valueLabel: '${_liveSize.round()}px',
                        value: _liveSize,
                        min: 1,
                        max: 200,
                        onChanged: _setLiveSize,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildQuickSlider(
                        scheme: scheme,
                        label: 'Op',
                        valueLabel: '${(_liveOpacity * 100).round()}%',
                        value: _liveOpacity,
                        min: 0.05,
                        max: 1.0,
                        onChanged: _setLiveOpacity,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_editing)
                  Expanded(child: _buildTuneList(controller))
                else ...[
                  Row(
                    children: [
                      Expanded(child: _buildTabChips()),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: _showSearch ? 'Close search' : 'Search brushes',
                        icon: Icon(_showSearch ? Icons.close : Icons.search, size: 20),
                        onPressed: _toggleSearch,
                      ),
                    ],
                  ),
                  if (_showSearch) ...[
                    const SizedBox(height: 6),
                    _buildInlineSearchField(),
                  ],
                  const SizedBox(height: 6),
                  _buildCategoryStrip(),
                  const SizedBox(height: 6),
                  Expanded(
                    child: _buildBrushList(
                      context,
                      controller,
                      scheme,
                      filtered,
                      compact: false,
                    ),
                  ),
                ],
              ],
            ),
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
        SizedBox(
          width: 72,
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: value.clamp(min, max).toDouble(),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 40,
          child: Text('${(value * 100).round()}%', textAlign: TextAlign.end, style: const TextStyle(fontSize: 12)),
        ),
      ],
    );
  }
}

class _BrushStrokePreviewPainter extends CustomPainter {
  const _BrushStrokePreviewPainter({
    required this.brush,
    required this.color,
    this.previewSize,
    this.previewOpacity,
  });

  final BrushPreset brush;
  final Color color;
  final double? previewSize;
  final double? previewOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = <Offset>[];
    for (var i = 0; i <= 28; i++) {
      final t = i / 28;
      final x = 10 + t * (size.width - 20);
      final y = size.height / 2 + math.sin(t * math.pi * 2) * (size.height * 0.24);
      pts.add(Offset(x, y));
    }

    final effectiveSize = previewSize ?? brush.size;
    final effectiveOpacity = previewOpacity ?? brush.opacity;

    if (BrushEngine.shouldUseDabEngine(brush)) {
      BrushEngine.paintDabStroke(
        canvas: canvas,
        pts: pts,
        brush: brush,
        color: color,
        brushSize: (effectiveSize * 0.48).clamp(3.0, 26.0).toDouble(),
        opacity: effectiveOpacity.clamp(0.12, 1.0).toDouble(),
        isEraser: false,
        seed: brush.id.hashCode,
      );
      return;
    }

    final p = Paint()
      ..color = color.withValues(alpha: effectiveOpacity.clamp(0.12, 1.0).toDouble())
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (effectiveSize * 0.28).clamp(1.5, 18.0).toDouble();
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
        oldDelegate.previewSize != previewSize ||
        oldDelegate.previewOpacity != previewOpacity ||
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
