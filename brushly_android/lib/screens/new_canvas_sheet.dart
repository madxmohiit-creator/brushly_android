import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../data/presets.dart';
import '../models/studio_models.dart';

class NewCanvasSheet extends StatefulWidget {
  const NewCanvasSheet({
    super.key,
    required this.onCreateCanvas,
  });

  final void Function({
    required String title,
    required int width,
    required int height,
    required int dpi,
    Uint8List? importedBytes,
  }) onCreateCanvas;

  @override
  State<NewCanvasSheet> createState() => _NewCanvasSheetState();
}

class _NewCanvasSheetState extends State<NewCanvasSheet> {
  final TextEditingController _titleCtrl = TextEditingController(text: 'Untitled Artwork');
  int _customW = 1200;
  int _customH = 1200;
  bool _editingCustom = false;
  final Map<String, int> _dpiByPreset = {
    for (final p in kCanvasPresets) p.id: p.dpi,
  };

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  ({int w, int h, int dpi}) _scaledSize(CanvasPreset preset) {
    if (!preset.supportsDpi) {
      return (w: preset.width, h: preset.height, dpi: preset.dpi);
    }
    final dpi = _dpiByPreset[preset.id] ?? preset.dpi;
    final scale = dpi / preset.dpi;
    return (
      w: (preset.width * scale).round().clamp(64, 4096).toInt(),
      h: (preset.height * scale).round().clamp(64, 4096).toInt(),
      dpi: dpi,
    );
  }

  Future<void> _importPicture() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    final name = picked.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onCreateCanvas(
      title: name.isNotEmpty ? name : 'Imported Artwork',
      width: 1200,
      height: 1200,
      dpi: 150,
      importedBytes: bytes,
    );
  }

  Widget _buildGroupSection(
    BuildContext context,
    String title,
    List<CanvasPreset> presets, {
    bool includeCustom = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < presets.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                if (includeCustom && presets[i].id == 'custom') ...[
                  ListTile(
                    leading: const Icon(Icons.crop_square_outlined),
                    title: const Text('Custom', style: TextStyle(fontWeight: FontWeight.w600)),
                    trailing: ActionChip(
                      label: Text('$_customW × $_customH'),
                      avatar: const Icon(Icons.edit, size: 15),
                      onPressed: () => setState(() => _editingCustom = !_editingCustom),
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onCreateCanvas(
                        title: _titleCtrl.text.trim().isEmpty
                            ? 'Untitled Artwork'
                            : _titleCtrl.text.trim(),
                        width: _customW.clamp(64, 4096).toInt(),
                        height: _customH.clamp(64, 4096).toInt(),
                        dpi: 150,
                      );
                    },
                  ),
                  if (_editingCustom)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              initialValue: '$_customW',
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Width (px)',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (v) {
                                final n = int.tryParse(v);
                                if (n != null) _customW = n;
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              initialValue: '$_customH',
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Height (px)',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (v) {
                                final n = int.tryParse(v);
                                if (n != null) _customH = n;
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onCreateCanvas(
                                title: _titleCtrl.text.trim().isEmpty
                                    ? 'Untitled Artwork'
                                    : _titleCtrl.text.trim(),
                                width: _customW.clamp(64, 4096).toInt(),
                                height: _customH.clamp(64, 4096).toInt(),
                                dpi: 150,
                              );
                            },
                            child: const Text('Create'),
                          ),
                        ],
                      ),
                    ),
                ] else if (presets[i].supportsDpi) ...[
                  Builder(
                    builder: (_) {
                      final preset = presets[i];
                      final sz = _scaledSize(preset);
                      return ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(preset.label, style: const TextStyle(fontWeight: FontWeight.w500)),
                        subtitle: Text('${sz.w} × ${sz.h} px'),
                        trailing: DropdownButton<int>(
                          value: sz.dpi,
                          underline: const SizedBox.shrink(),
                          items: kDpiOptions
                              .map((d) => DropdownMenuItem(value: d, child: Text('$d dpi')))
                              .toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _dpiByPreset[preset.id] = val);
                          },
                        ),
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onCreateCanvas(
                            title: _titleCtrl.text.trim().isEmpty
                                ? preset.label
                                : _titleCtrl.text.trim(),
                            width: sz.w,
                            height: sz.h,
                            dpi: sz.dpi,
                          );
                        },
                      );
                    },
                  ),
                ] else
                  ListTile(
                    leading: Icon(_presetIcon(presets[i].group, presets[i].width, presets[i].height)),
                    title: Text(presets[i].label, style: const TextStyle(fontWeight: FontWeight.w500)),
                    trailing: Text(
                      '${presets[i].width} × ${presets[i].height}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onCreateCanvas(
                        title: _titleCtrl.text.trim().isEmpty
                            ? presets[i].label
                            : _titleCtrl.text.trim(),
                        width: presets[i].width,
                        height: presets[i].height,
                        dpi: presets[i].dpi,
                      );
                    },
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final illus = kCanvasPresets.where((p) => p.group == 'illustration').toList();
    final social = kCanvasPresets.where((p) => p.group == 'social').toList();
    final device = kCanvasPresets.where((p) => p.group == 'device').toList();
    final video = kCanvasPresets.where((p) => p.group == 'video').toList();
    final print = kCanvasPresets.where((p) => p.group == 'print').toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, controller) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
              child: Row(
                children: [
                  Text(
                    'New Canvas',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  TextField(
                    controller: _titleCtrl,
                    decoration: InputDecoration(
                      labelText: 'Canvas Name',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      filled: true,
                      fillColor: scheme.surfaceContainerLowest,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Card(
                    child: ListTile(
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.photo_library_outlined),
                      ),
                      title: const Text(
                        'Import Picture',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text('Start a canvas from your Android Photos'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _importPicture,
                    ),
                  ),
                  _buildGroupSection(context, 'Illustration', illus, includeCustom: true),
                  _buildGroupSection(context, 'Social Media', social),
                  _buildGroupSection(context, 'Devices & Wallpapers', device),
                  _buildGroupSection(context, 'Video & Web', video),
                  _buildGroupSection(context, 'For Printing', print),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  IconData _presetIcon(String group, int w, int h) {
    if (group == 'video') return Icons.smart_display_outlined;
    if (group == 'device') return w >= h ? Icons.desktop_windows_outlined : Icons.smartphone_outlined;
    if (group == 'social') return Icons.share_outlined;
    if (w == h) return Icons.crop_square_outlined;
    return w > h ? Icons.crop_landscape_outlined : Icons.crop_portrait_outlined;
  }
}
