import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';

enum ExportFormat {
  png('PNG', 'image/png', 'png'),
  transparentPng('Transparent PNG', 'image/png', 'png'),
  jpeg('JPEG', 'image/jpeg', 'jpg');

  const ExportFormat(this.label, this.mimeType, this.extension);
  final String label;
  final String mimeType;
  final String extension;
}

class ExportSheet extends StatefulWidget {
  const ExportSheet({
    super.key,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.projectTitle,
    required this.onExport,
  });

  final int canvasWidth;
  final int canvasHeight;
  final String projectTitle;
  final Future<void> Function(ExportFormat format, int jpegQuality) onExport;

  @override
  State<ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<ExportSheet> {
  ExportFormat _format = ExportFormat.png;
  int _jpegQuality = 90;
  bool _exporting = false;

  String get _estimatedSize {
    final px = widget.canvasWidth * widget.canvasHeight;
    if (_format == ExportFormat.jpeg) {
      final kb = (px * (0.04 + (_jpegQuality / 100.0) * 0.28) / 1024.0).clamp(18.0, 25000.0).toDouble();
      return kb >= 1024 ? '~${(kb / 1024).toStringAsFixed(1)} MB' : '~${kb.round()} KB';
    }
    final kb = (px * (_format == ExportFormat.transparentPng ? 0.35 : 0.45) / 1024.0)
        .clamp(24.0, 45000.0)
        .toDouble();
    return kb >= 1024 ? '~${(kb / 1024).toStringAsFixed(1)} MB' : '~${kb.round()} KB';
  }

  String get _formatHint => switch (_format) {
        ExportFormat.png => 'Lossless quality with your selected canvas background.',
        ExportFormat.transparentPng => 'Lossless PNG with background removed (preserves alpha for stickers & overlays).',
        ExportFormat.jpeg => 'Compact file size on a solid white background — great for sharing.',
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.save_alt, size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Export Artwork',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '${widget.canvasWidth} × ${widget.canvasHeight} px',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ExportFormat>(
                segments: const [
                  ButtonSegment(
                    value: ExportFormat.png,
                    label: Text('PNG'),
                    icon: Icon(Icons.image_outlined, size: 16),
                  ),
                  ButtonSegment(
                    value: ExportFormat.transparentPng,
                    label: Text('Alpha'),
                    icon: Icon(Icons.grid_on, size: 16),
                  ),
                  ButtonSegment(
                    value: ExportFormat.jpeg,
                    label: Text('JPEG'),
                    icon: Icon(Icons.photo_outlined, size: 16),
                  ),
                ],
                selected: {_format},
                onSelectionChanged: (s) => setState(() => _format = s.first),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _formatHint,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            if (_format == ExportFormat.jpeg) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 88,
                    child: Text(
                      'Quality $_jpegQuality%',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      min: 50,
                      max: 100,
                      divisions: 50,
                      value: _jpegQuality.toDouble(),
                      onChanged: (v) => setState(() => _jpegQuality = v.round()),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(Icons.folder_outlined, size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Pictures/Brushly (.${_format.extension})',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    _estimatedSize,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _exporting ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _exporting
                        ? null
                        : () async {
                            setState(() => _exporting = true);
                            try {
                              await widget.onExport(_format, _jpegQuality);
                              if (context.mounted) Navigator.of(context).pop();
                            } finally {
                              if (mounted) setState(() => _exporting = false);
                            }
                          },
                    icon: _exporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 18),
                    label: Text(_exporting ? 'Saving...' : 'Save ${_format.label}'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Helper kept here so callers don't duplicate filename formatting.
String buildExportFileName(String projectTitle, ExportFormat format) {
  final safeName = projectTitle
      .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
      .trim();
  final base = safeName.isEmpty ? 'Brushly' : safeName;
  return '${base}_${DateTime.now().millisecondsSinceEpoch}.${format.extension}';
}

/// Unused Uint8List import guard avoided by helper for size formatting.
String formatByteLength(Uint8List bytes) {
  final kb = bytes.lengthInBytes / 1024.0;
  return kb >= 1024 ? '${(kb / 1024).toStringAsFixed(1)} MB' : '${kb.round()} KB';
}
