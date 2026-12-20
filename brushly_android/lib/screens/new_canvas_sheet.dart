import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:typed_data';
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final illus = kCanvasPresets.where((p) => p.group == 'illustration').toList();
    final print = kCanvasPresets.where((p) => p.group == 'print').toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.94,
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
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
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
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text(
                      'Illustration',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < illus.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          if (illus[i].id == 'custom') ...[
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
                          ] else
                            ListTile(
                              leading: Icon(_presetIcon(illus[i].id)),
                              title: Text(illus[i].label, style: const TextStyle(fontWeight: FontWeight.w500)),
                              trailing: Text(
                                '${illus[i].width} × ${illus[i].height}',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                              ),
                              onTap: () {
                                Navigator.of(context).pop();
                                widget.onCreateCanvas(
                                  title: _titleCtrl.text.trim().isEmpty
                                      ? illus[i].label
                                      : _titleCtrl.text.trim(),
                                  width: illus[i].width,
                                  height: illus[i].height,
                                  dpi: illus[i].dpi,
                                );
                              },
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text(
                      'For Printing',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < print.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          Builder(
                            builder: (context) {
                              final preset = print[i];
                              final sz = _scaledSize(preset);
                              return ListTile(
                                leading: const Icon(Icons.description_outlined),
                                title: Text(
                                  preset.label,
                                  style: const TextStyle(fontWeight: FontWeight.w500),
                                ),
                                subtitle: Text('${sz.w} × ${sz.h} px'),
                                trailing: DropdownButton<int>(
                                  value: sz.dpi,
                                  underline: const SizedBox.shrink(),
                                  items: kDpiOptions
                                      .map((d) => DropdownMenuItem(
                                            value: d,
                                            child: Text('$d dpi'),
                                          ))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _dpiByPreset[preset.id] = val);
                                    }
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
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  IconData _presetIcon(String id) {
    switch (id) {
      case 'hd':
      case 'p916':
        return Icons.smartphone_outlined;
      case 'sq2k':
        return Icons.crop_square_outlined;
      case 'p34':
      case 'vertical':
        return Icons.crop_portrait_outlined;
      case 'xheader':
        return Icons.crop_landscape_outlined;
      case 'stamp':
        return Icons.sentiment_satisfied_outlined;
      default:
        return Icons.article_outlined;
    }
  }
}
