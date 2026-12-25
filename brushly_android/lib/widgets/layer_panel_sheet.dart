import 'package:material_ui/material_ui.dart';
import '../data/presets.dart';
import '../models/studio_models.dart';
import 'brushly_tip.dart';

class LayerPanelSheet extends StatelessWidget {
  const LayerPanelSheet({
    super.key,
    required this.layers,
    required this.activeIndex,
    required this.bgMode,
    required this.onSelectLayer,
    required this.onAddLayer,
    required this.onDuplicateLayer,
    required this.onDeleteLayer,
    required this.onMergeDown,
    required this.onClearLayer,
    required this.onToggleVisible,
    required this.onOpacityChanged,
    required this.onBlendModeChanged,
    required this.onToggleClipping,
    required this.onToggleAlphaLock,
    required this.onToggleLock,
    required this.onToggleReference,
    required this.onBgModeChanged,
    required this.onReorder,
    required this.onOpenFilters,
    required this.onImportImageLayer,
    required this.onFlipCanvas,
  });

  final List<StudioLayer> layers;
  final int activeIndex;
  final CanvasBgMode bgMode;
  final ValueChanged<int> onSelectLayer;
  final VoidCallback onAddLayer;
  final VoidCallback onDuplicateLayer;
  final VoidCallback onDeleteLayer;
  final VoidCallback onMergeDown;
  final VoidCallback onClearLayer;
  final ValueChanged<int> onToggleVisible;
  final ValueChanged<double> onOpacityChanged;
  final ValueChanged<String> onBlendModeChanged;
  final VoidCallback onToggleClipping;
  final VoidCallback onToggleAlphaLock;
  final VoidCallback onToggleLock;
  final VoidCallback onToggleReference;
  final ValueChanged<CanvasBgMode> onBgModeChanged;
  final void Function(int oldIdx, int newIdx) onReorder;
  final VoidCallback onOpenFilters;
  final VoidCallback onImportImageLayer;
  final ValueChanged<bool> onFlipCanvas; // true = horizontal

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = layers[activeIndex.clamp(0, layers.length - 1).toInt()];

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.68,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (context, controller) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    'Layers (${layers.length})',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  BrushlyTip(
                    title: 'Add Layer',
                    description: 'Creates a new transparent layer above the active layer.',
                    child: IconButton(icon: const Icon(Icons.add), onPressed: onAddLayer),
                  ),
                  BrushlyTip(
                    title: 'Duplicate Layer',
                    description: 'Makes an exact copy of the currently selected layer.',
                    child: IconButton(icon: const Icon(Icons.copy_all_outlined), onPressed: onDuplicateLayer),
                  ),
                  BrushlyTip(
                    title: 'Import Image',
                    description: 'Adds a photo from your device as a new layer.',
                    child: IconButton(icon: const Icon(Icons.add_photo_alternate_outlined), onPressed: onImportImageLayer),
                  ),
                  BrushlyTip(
                    title: 'FX Filters',
                    description: 'Adjust brightness, contrast, saturation, blur, grayscale, or invert.',
                    child: IconButton(icon: const Icon(Icons.auto_fix_high), onPressed: onOpenFilters),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Quick layer action strip
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    BrushlyTip(
                      title: 'Clear Layer',
                      description: 'Erases all artwork on the active layer without deleting it.',
                      child: ActionChip(label: const Text('Clear'), onPressed: onClearLayer),
                    ),
                    const SizedBox(width: 6),
                    BrushlyTip(
                      title: 'Merge Down',
                      description: 'Combines the active layer with the layer directly below it.',
                      child: ActionChip(label: const Text('Merge Down'), onPressed: onMergeDown),
                    ),
                    const SizedBox(width: 6),
                    BrushlyTip(
                      title: 'Flip Horizontal',
                      description: 'Mirrors the entire canvas left-to-right.',
                      child: ActionChip(label: const Text('Flip H'), onPressed: () => onFlipCanvas(true)),
                    ),
                    const SizedBox(width: 6),
                    BrushlyTip(
                      title: 'Flip Vertical',
                      description: 'Mirrors the entire canvas top-to-bottom.',
                      child: ActionChip(label: const Text('Flip V'), onPressed: () => onFlipCanvas(false)),
                    ),
                    const SizedBox(width: 6),
                    BrushlyTip(
                      title: 'Delete Layer',
                      description: 'Removes the active layer (keeps at least 1 layer).',
                      child: ActionChip(
                        avatar: const Icon(Icons.delete_outline, size: 16),
                        label: const Text('Delete'),
                        onPressed: layers.length > 1 ? onDeleteLayer : null,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // Reorderable Layer List (displayed top-to-bottom visually)
              Expanded(
                child: ReorderableListView.builder(
                  scrollController: controller,
                  itemCount: layers.length,
                  onReorderItem: (oldVis, newVis) {
                    final oldIdx = layers.length - 1 - oldVis;
                    final newIdx = layers.length - 1 - newVis;
                    onReorder(oldIdx, newIdx);
                  },
                  itemBuilder: (_, visIdx) {
                    final realIdx = layers.length - 1 - visIdx;
                    final layer = layers[realIdx];
                    final selected = realIdx == activeIndex;
                    return Card(
                      key: ValueKey(layer.id),
                      color: selected
                          ? scheme.primaryContainer.withValues(alpha: 0.55)
                          : scheme.surfaceContainerLowest,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        leading: IconButton(
                          icon: Icon(
                            layer.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => onToggleVisible(realIdx),
                        ),
                        title: Row(
                          children: [
                            if (layer.clippingMask)
                              const Padding(
                                padding: EdgeInsets.only(right: 4),
                                child: Icon(Icons.subdirectory_arrow_right, size: 15),
                              ),
                            Expanded(
                              child: Text(
                                layer.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (layer.alphaLock)
                              const Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: Text('α', style: TextStyle(fontWeight: FontWeight.w800)),
                              ),
                            if (layer.isReference)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'REF',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            if (layer.locked)
                              Padding(
                                padding: const EdgeInsets.only(left: 5),
                                child: Icon(
                                  Icons.lock_outline,
                                  size: 15,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          '${(layer.opacity * 100).round()}% · ${kBlendModes.firstWhere((m) => m.id == layer.blendModeId, orElse: () => kBlendModes.first).label}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.drag_handle),
                        onTap: () => onSelectLayer(realIdx),
                      ),
                    );
                  },
                ),
              ),
              const Divider(),
              // Background selector
              Row(
                children: [
                  const Text('Background', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                  const Spacer(),
                  for (final m in CanvasBgMode.values)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text(
                          switch (m) {
                            CanvasBgMode.white => 'White',
                            CanvasBgMode.checkerLight => 'Light',
                            CanvasBgMode.checkerDark => 'Dark',
                            CanvasBgMode.transparent => 'None',
                          },
                          style: const TextStyle(fontSize: 11),
                        ),
                        selected: bgMode == m,
                        onSelected: (_) => onBgModeChanged(m),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              // Bottom strip: Clipping Mask, Alpha Lock, Reference, Layer Lock, Blend Mode
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  BrushlyTip(
                    title: 'Clipping Mask',
                    description: 'Limits this layer to appear only inside painted pixels of the layer below.',
                    child: FilterChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('Clip', style: TextStyle(fontSize: 11.5)),
                      selected: active.clippingMask,
                      onSelected: (_) => onToggleClipping(),
                    ),
                  ),
                  BrushlyTip(
                    title: 'Alpha Lock',
                    description: 'Locks transparent pixels so you only recolor existing strokes on this layer.',
                    child: FilterChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('α Lock', style: TextStyle(fontSize: 11.5)),
                      selected: active.alphaLock,
                      onSelected: (_) => onToggleAlphaLock(),
                    ),
                  ),
                  BrushlyTip(
                    title: 'Reference Layer',
                    description: 'Makes Bucket Fill & Magic Wand read outlines from this layer while painting onto another.',
                    child: FilterChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('Ref', style: TextStyle(fontSize: 11.5)),
                      selected: active.isReference,
                      onSelected: (_) => onToggleReference(),
                    ),
                  ),
                  BrushlyTip(
                    title: 'Lock Layer',
                    description: 'Prevents accidental drawing, erasing, filling, or moving on this layer.',
                    child: FilterChip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        active.locked ? Icons.lock : Icons.lock_open,
                        size: 14,
                      ),
                      label: const Text('Lock', style: TextStyle(fontSize: 11.5)),
                      selected: active.locked,
                      onSelected: (_) => onToggleLock(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              BrushlyTip(
                title: 'Blend Mode',
                description: 'Controls how this layer mixes with colors underneath (Normal, Multiply, Screen, etc.).',
                child: DropdownButtonFormField<String>(
                  initialValue: active.blendModeId,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Blend Mode',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  items: kBlendModes
                      .map((m) => DropdownMenuItem(value: m.id, child: Text(m.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) onBlendModeChanged(v);
                  },
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    'Opacity ${(active.opacity * 100).round()}%',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  for (final pct in [25, 50, 100])
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: BrushlyTip(
                        title: 'Set $pct% Opacity',
                        description: 'Quickly sets the active layer transparency to $pct%.',
                        child: ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text('$pct%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                          selected: (active.opacity * 100).round() == pct,
                          onSelected: (_) => onOpacityChanged(pct / 100.0),
                        ),
                      ),
                    ),
                ],
              ),
              Slider(
                value: active.opacity.clamp(0.0, 1.0).toDouble(),
                onChanged: onOpacityChanged,
              ),
            ],
          ),
        );
      },
    );
  }
}
