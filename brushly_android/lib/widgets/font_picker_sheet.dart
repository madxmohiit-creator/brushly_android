import 'package:material_ui/material_ui.dart';

import '../data/font_catalog.dart';

class FontPickerSheet extends StatefulWidget {
  const FontPickerSheet({
    super.key,
    required this.selectedFamily,
    required this.selectedIsGoogleFont,
    required this.previewText,
    required this.onSelect,
  });

  final String selectedFamily;
  final bool selectedIsGoogleFont;
  final String previewText;
  final ValueChanged<BrushlyFontOption> onSelect;

  @override
  State<FontPickerSheet> createState() => _FontPickerSheetState();
}

class _FontPickerSheetState extends State<FontPickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _category = 'All';
  String _query = '';
  bool _loadingGoogle = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<BrushlyFontOption> get _filtered {
    final q = _query.trim().toLowerCase();
    return BrushlyFonts.all.where((f) {
      if (_category == 'Offline' && f.isGoogleFont) return false;
      if (_category != 'All' && _category != 'Offline' && f.category != _category) {
        return false;
      }
      if (q.isEmpty) return true;
      return f.label.toLowerCase().contains(q) ||
          f.category.toLowerCase().contains(q) ||
          (f.isGoogleFont ? 'google' : 'offline bundled').contains(q);
    }).toList();
  }

  String get _sample {
    final trimmed = widget.previewText.trim();
    if (trimmed.isEmpty) return 'Brushly Studio';
    return trimmed.length > 26 ? '${trimmed.substring(0, 26)}…' : trimmed;
  }

  Future<void> _pick(BrushlyFontOption option) async {
    if (option.isGoogleFont) {
      setState(() => _loadingGoogle = true);
      await BrushlyFonts.ensureLoaded(option);
      if (!mounted) return;
      setState(() => _loadingGoogle = false);
    }
    widget.onSelect(option);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = _filtered;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (_, scrollCtrl) => SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Row(
                children: [
                  const Icon(Icons.font_download_outlined, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Choose Font',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (_loadingGoogle)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Search bundled or Google Fonts…',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: BrushlyFonts.categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final cat = BrushlyFonts.categories[idx];
                  final selected = _category == cat;
                  return ChoiceChip(
                    label: Text(cat),
                    selected: selected,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _category = cat),
                  );
                },
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Offline fonts are built into Brushly. Google Fonts download once and cache automatically.',
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                ),
              ),
            ),
            const Divider(height: 12),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        'No matching fonts found.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 4),
                      itemBuilder: (_, idx) {
                        final opt = items[idx];
                        final isSelected = opt.family == widget.selectedFamily &&
                            opt.isGoogleFont == widget.selectedIsGoogleFont;
                        final previewStyle = BrushlyFonts.resolveTextStyle(
                          fontFamily: opt.family,
                          isGoogleFont: opt.isGoogleFont,
                          color: isSelected ? scheme.primary : scheme.onSurface,
                          fontSize: 22,
                          bold: false,
                        );
                        return Material(
                          color: isSelected
                              ? scheme.primaryContainer.withValues(alpha: 0.48)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _pick(opt),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _sample,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: previewStyle,
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            Text(
                                              opt.label,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              opt.isGoogleFont ? 'Google · ${opt.category}' : 'Offline · ${opt.category}',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                color: opt.isGoogleFont
                                                    ? scheme.secondary
                                                    : scheme.primary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(Icons.check_circle, color: scheme.primary, size: 20)
                                  else if (opt.isGoogleFont)
                                    Icon(Icons.cloud_download_outlined,
                                        color: scheme.onSurfaceVariant, size: 18)
                                  else
                                    Icon(Icons.offline_pin_outlined,
                                        color: scheme.primary.withValues(alpha: 0.7), size: 18),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
