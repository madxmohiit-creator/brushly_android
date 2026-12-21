import 'dart:io';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import '../models/studio_models.dart';
import '../utils/geometry.dart';
import 'new_canvas_sheet.dart';

class CanvasesScreen extends StatefulWidget {
  const CanvasesScreen({
    super.key,
    required this.projects,
    required this.darkMode,
    required this.onToggleTheme,
    required this.onOpenProject,
    required this.onCreateProject,
    required this.onRenameProject,
    required this.onDuplicateProject,
    required this.onDeleteProjects,
  });

  final List<ProjectMeta> projects;
  final bool darkMode;
  final VoidCallback onToggleTheme;
  final ValueChanged<ProjectMeta> onOpenProject;
  final void Function({
    required String title,
    required int width,
    required int height,
    required int dpi,
    Uint8List? importedBytes,
  }) onCreateProject;
  final void Function(ProjectMeta project, String newTitle) onRenameProject;
  final ValueChanged<ProjectMeta> onDuplicateProject;
  final ValueChanged<List<String>> onDeleteProjects;

  @override
  State<CanvasesScreen> createState() => _CanvasesScreenState();
}

class _CanvasesScreenState extends State<CanvasesScreen> {
  String _search = '';
  String _sortBy = 'updated'; // updated | name | size
  bool _selectMode = false;
  final Set<String> _selectedIds = {};

  List<ProjectMeta> get _filtered {
    final q = _search.trim().toLowerCase();
    final list = widget.projects.where((p) {
      if (q.isNotEmpty && !p.title.toLowerCase().contains(q)) return false;
      return true;
    }).toList();
    list.sort((a, b) {
      if (_sortBy == 'name') return a.title.compareTo(b.title);
      if (_sortBy == 'size') return (b.width * b.height) - (a.width * a.height);
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return list;
  }

  void _openNewCanvas() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => NewCanvasSheet(onCreateCanvas: widget.onCreateProject),
    );
  }

  void _showRenameDialog(ProjectMeta project) {
    final ctrl = TextEditingController(text: project.title);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Canvas'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Canvas Name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final next = ctrl.text.trim();
              if (next.isNotEmpty) widget.onRenameProject(project, next);
              Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = _filtered;
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height && size.width >= 560;

    if (isLandscape) {
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              // Compact left sidebar (zero wasted height in horizontal mode)
              Container(
                width: 248,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  border: Border(
                    right: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                  ),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(Icons.palette_outlined, color: scheme.onPrimary, size: 19),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Brushly',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: widget.darkMode ? 'Light mode' : 'Dark mode',
                            icon: Icon(
                              widget.darkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                              size: 20,
                            ),
                            onPressed: widget.onToggleTheme,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _openNewCanvas,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('New Canvas'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Canvases',
                                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.4,
                                      ),
                                ),
                                Text(
                                  '${items.length} ${items.length == 1 ? 'canvas' : 'canvases'}',
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _selectMode = !_selectMode;
                              _selectedIds.clear();
                            }),
                            child: Text(_selectMode ? 'Cancel' : 'Select'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        onChanged: (v) => setState(() => _search = v),
                        decoration: InputDecoration(
                          hintText: 'Search canvases...',
                          prefixIcon: const Icon(Icons.search, size: 19),
                          isDense: true,
                          filled: true,
                          fillColor: scheme.surfaceContainerLowest,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(20),
                            borderSide: BorderSide(color: scheme.outlineVariant),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonHideUnderline(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: _sortBy,
                            items: const [
                              DropdownMenuItem(value: 'updated', child: Text('Sort: Recent')),
                              DropdownMenuItem(value: 'name', child: Text('Sort: Name')),
                              DropdownMenuItem(value: 'size', child: Text('Sort: Size')),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _sortBy = v);
                            },
                          ),
                        ),
                      ),
                      if (_selectMode) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${_selectedIds.length} selected',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.tonal(
                                      onPressed: _selectedIds.isEmpty
                                          ? null
                                          : () {
                                              for (final p in widget.projects) {
                                                if (_selectedIds.contains(p.id)) {
                                                  widget.onDuplicateProject(p);
                                                }
                                              }
                                              setState(() {
                                                _selectMode = false;
                                                _selectedIds.clear();
                                              });
                                            },
                                      child: const Text('Copy'),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: scheme.error,
                                        foregroundColor: scheme.onError,
                                      ),
                                      onPressed: _selectedIds.isEmpty
                                          ? null
                                          : () {
                                              widget.onDeleteProjects(_selectedIds.toList());
                                              setState(() {
                                                _selectMode = false;
                                                _selectedIds.clear();
                                              });
                                            },
                                      child: const Text('Delete'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        'Exports save directly to Pictures/Brushly.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontSize: 11,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
              // Main expansive gallery stage (~65-75% width, full height)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: items.isEmpty
                      ? _buildEmptyState(context, scheme, compact: true)
                      : _buildCanvasGrid(items, scheme, landscape: true),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.palette_outlined, color: scheme.onPrimary, size: 20),
            ),
            const SizedBox(width: 10),
            const Text(
              'Brushly',
              style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.3),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: widget.darkMode ? 'Light mode' : 'Dark mode',
            icon: Icon(widget.darkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
            onPressed: widget.onToggleTheme,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _openNewCanvas,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Canvases',
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${items.length} ${items.length == 1 ? 'canvas' : 'canvases'} · Exports save directly to Photos',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _selectMode = !_selectMode;
                      _selectedIds.clear();
                    }),
                    child: Text(_selectMode ? 'Cancel' : 'Select'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(
                        hintText: 'Search canvases...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        isDense: true,
                        filled: true,
                        fillColor: scheme.surfaceContainerLowest,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(color: scheme.outlineVariant),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  DropdownButtonHideUnderline(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: DropdownButton<String>(
                        value: _sortBy,
                        items: const [
                          DropdownMenuItem(value: 'updated', child: Text('Recent')),
                          DropdownMenuItem(value: 'name', child: Text('Name')),
                          DropdownMenuItem(value: 'size', child: Text('Size')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _sortBy = v);
                        },
                      ),
                    ),
                  ),
                ],
              ),
              if (_selectMode) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '${_selectedIds.length} selected',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const Spacer(),
                      FilledButton.tonalIcon(
                        onPressed: _selectedIds.isEmpty
                            ? null
                            : () {
                                for (final p in widget.projects) {
                                  if (_selectedIds.contains(p.id)) {
                                    widget.onDuplicateProject(p);
                                  }
                                }
                                setState(() {
                                  _selectMode = false;
                                  _selectedIds.clear();
                                });
                              },
                        icon: const Icon(Icons.copy, size: 16),
                        label: const Text('Duplicate'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: scheme.error,
                          foregroundColor: scheme.onError,
                        ),
                        onPressed: _selectedIds.isEmpty
                            ? null
                            : () {
                                widget.onDeleteProjects(_selectedIds.toList());
                                setState(() {
                                  _selectMode = false;
                                  _selectedIds.clear();
                                });
                              },
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: const Text('Delete'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: items.isEmpty
                    ? _buildEmptyState(context, scheme, compact: false)
                    : _buildCanvasGrid(items, scheme, landscape: false),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, ColorScheme scheme, {required bool compact}) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(vertical: compact ? 12 : 16, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: compact ? 54 : 64,
              height: compact ? 54 : 64,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                Icons.brush_outlined,
                size: compact ? 26 : 32,
                color: scheme.onSurfaceVariant,
              ),
            ),
            SizedBox(height: compact ? 10 : 14),
            Text(
              _search.isNotEmpty ? 'No matching canvases' : 'No canvases yet',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              _search.isNotEmpty
                  ? 'Try another search term.'
                  : 'Tap New Canvas to start drawing or import from Photos.',
              style: TextStyle(color: scheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: compact ? 12 : 16),
            FilledButton.icon(
              onPressed: _openNewCanvas,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Create First Canvas'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCanvasGrid(List<ProjectMeta> items, ColorScheme scheme, {required bool landscape}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900
            ? 4
            : constraints.maxWidth >= 560
                ? 3
                : 2;
        return GridView.builder(
          padding: const EdgeInsets.only(bottom: 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: landscape ? 0.92 : 0.8,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final project = items[index];
            final selected = _selectedIds.contains(project.id);
            final hasThumb = project.thumbnailPath != null &&
                File(project.thumbnailPath!).existsSync();

            return Card(
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: selected
                      ? scheme.primary
                      : scheme.outlineVariant.withValues(alpha: 0.6),
                  width: selected ? 2.2 : 1,
                ),
              ),
              child: InkWell(
                onTap: () {
                  if (_selectMode) {
                    setState(() {
                      if (selected) {
                        _selectedIds.remove(project.id);
                      } else {
                        _selectedIds.add(project.id);
                      }
                    });
                  } else {
                    widget.onOpenProject(project);
                  }
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(
                            color: scheme.surfaceContainer,
                            padding: const EdgeInsets.all(8),
                            child: hasThumb
                                ? Image.file(
                                    File(project.thumbnailPath!),
                                    fit: BoxFit.contain,
                                  )
                                : Icon(
                                    Icons.palette_outlined,
                                    size: 40,
                                    color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                                  ),
                          ),
                          if (_selectMode)
                            Positioned(
                              top: 8,
                              right: 8,
                              child: CircleAvatar(
                                radius: 13,
                                backgroundColor: selected ? scheme.primary : Colors.black38,
                                child: selected
                                    ? Icon(
                                        Icons.check,
                                        size: 16,
                                        color: scheme.onPrimary,
                                      )
                                    : null,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  project.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${project.width}×${project.height} · ${project.layerCount}L · ${GeometryUtils.formatRelativeTime(project.updatedAt)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!_selectMode)
                            PopupMenuButton<String>(
                              onSelected: (action) {
                                if (action == 'rename') {
                                  _showRenameDialog(project);
                                } else if (action == 'duplicate') {
                                  widget.onDuplicateProject(project);
                                } else if (action == 'delete') {
                                  widget.onDeleteProjects([project.id]);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'rename',
                                  child: Text('Rename'),
                                ),
                                PopupMenuItem(
                                  value: 'duplicate',
                                  child: Text('Duplicate'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
