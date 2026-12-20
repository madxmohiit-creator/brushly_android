import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'models/studio_models.dart';
import 'screens/canvases_screen.dart';
import 'screens/studio_editor_screen.dart';
import 'theme/brushly_theme.dart';
import 'utils/storage.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BrushlyApp());
}

class BrushlyApp extends StatefulWidget {
  const BrushlyApp({super.key});

  @override
  State<BrushlyApp> createState() => _BrushlyAppState();
}

class _BrushlyAppState extends State<BrushlyApp> {
  bool _darkMode = false;
  bool _loading = true;
  List<ProjectMeta> _projects = [];
  ProjectMeta? _activeProject;
  Uint8List? _pendingImportBytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await BrushlyStorage.listProjects();
    if (!mounted) return;
    setState(() {
      _projects = list;
      _loading = false;
    });
  }

  void _createProject({
    required String title,
    required int width,
    required int height,
    required int dpi,
    Uint8List? importedBytes,
  }) {
    final project = ProjectMeta(
      id: 'proj_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      width: width,
      height: height,
      dpi: dpi,
      layerCount: 1,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    setState(() {
      _projects.insert(0, project);
      _activeProject = project;
      _pendingImportBytes = importedBytes;
    });
  }

  Future<void> _renameProject(ProjectMeta project, String newTitle) async {
    project.title = newTitle;
    project.updatedAt = DateTime.now().millisecondsSinceEpoch;
    await BrushlyStorage.saveProjectsIndex(_projects);
    setState(() {});
  }

  Future<void> _duplicateProject(ProjectMeta project) async {
    final copy = await BrushlyStorage.duplicateProject(project);
    if (copy != null && mounted) {
      await _load();
    }
  }

  Future<void> _deleteProjects(List<String> ids) async {
    for (final id in ids) {
      await BrushlyStorage.deleteProject(id);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Brushly',
      debugShowCheckedModeBanner: false,
      theme: BrushlyTheme.light(),
      darkTheme: BrushlyTheme.dark(),
      themeMode: _darkMode ? ThemeMode.dark : ThemeMode.light,
      home: _loading
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : _activeProject != null
              ? StudioEditorScreen(
                  project: _activeProject!,
                  darkMode: _darkMode,
                  initialImageBytes: _pendingImportBytes,
                  onToggleTheme: () => setState(() => _darkMode = !_darkMode),
                  onBackToCanvases: (_) async {
                    _pendingImportBytes = null;
                    _activeProject = null;
                    await _load();
                  },
                )
              : CanvasesScreen(
                  projects: _projects,
                  darkMode: _darkMode,
                  onToggleTheme: () => setState(() => _darkMode = !_darkMode),
                  onOpenProject: (p) => setState(() {
                    _pendingImportBytes = null;
                    _activeProject = p;
                  }),
                  onCreateProject: _createProject,
                  onRenameProject: _renameProject,
                  onDuplicateProject: _duplicateProject,
                  onDeleteProjects: _deleteProjects,
                ),
    );
  }
}
