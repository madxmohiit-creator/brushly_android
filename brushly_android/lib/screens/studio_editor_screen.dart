import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import '../data/font_catalog.dart';
import '../data/presets.dart';
import '../models/studio_models.dart';
import '../theme/brushly_theme.dart';
import '../utils/brush_engine.dart';
import '../utils/geometry.dart';
import '../utils/raster_ops.dart';
import '../utils/storage.dart';
import '../widgets/brush_library_sheet.dart';
import '../widgets/brushly_tip.dart';
import '../widgets/color_picker_sheet.dart';
import '../widgets/export_sheet.dart';
import '../widgets/font_picker_sheet.dart';
import '../widgets/layer_panel_sheet.dart';
import '../widgets/pattern_painter.dart';
import '../widgets/studio_canvas_painter.dart';

class StudioEditorScreen extends StatefulWidget {
  const StudioEditorScreen({
    super.key,
    required this.project,
    required this.darkMode,
    required this.onToggleTheme,
    required this.onBackToCanvases,
    this.initialImageBytes,
  });

  final ProjectMeta project;
  final bool darkMode;
  final VoidCallback onToggleTheme;
  final Future<void> Function(ProjectMeta updated) onBackToCanvases;
  final Uint8List? initialImageBytes;

  @override
  State<StudioEditorScreen> createState() => _StudioEditorScreenState();
}

class _StudioEditorScreenState extends State<StudioEditorScreen>
    with SingleTickerProviderStateMixin {
  final TransformationController _viewCtrl = TransformationController();
  late final AnimationController _viewAnimCtrl;
  Animation<Matrix4>? _viewAnim;
  late Size _canvasSize;

  List<StudioLayer> _layers = [];
  int _activeLayerIdx = 0;
  final List<List<StudioLayer>> _undoStack = [];
  final List<List<StudioLayer>> _redoStack = [];

  final List<BrushPreset> _brushes = List.of(kDefaultBrushes);
  BrushPreset _activeBrush = kDefaultBrushes.first;
  StudioTool _activeTool = StudioTool.brush;
  Color _brushColor = const Color(0xFF111827);
  final List<int> _palette = List.of(kDefaultPalette);
  double _brushSize = 8;
  double _eraserSize = 20;
  double _brushOpacity = 1.0;
  bool _disableTaps = false;

  CanvasBgMode _bgMode = CanvasBgMode.white;
  ZoomDisplayMode _zoomDisplay = ZoomDisplayMode.smooth;
  bool _uiCollapsed = false;
  bool _showRefWindow = false;
  ui.Image? _refImage;
  Offset _refPos = const Offset(16, 80);

  final GridSettings _grid = GridSettings();
  final MangaSettings _manga = MangaSettings();
  final StabilizerSettings _stabilizer = StabilizerSettings();
  final SmartShapeSettings _smartShape = SmartShapeSettings();
  final FilterSettings _filters = FilterSettings();

  ShapeToolMode _shapeMode = ShapeToolMode.off;
  ShapeToolMode? _savedShapeBeforeLasso;
  RulerMode _rulerMode = RulerMode.off;
  final Color _rulerColor = Colors.redAccent;
  SymmetryMode _symmetryMode = SymmetryMode.off;
  final Color _symmetryColor = Colors.blueAccent;
  int _radialDivisions = 8;
  double _straightAngleRad = 0;

  final Set<String> _favoriteMaterials = {};
  final List<String> _recentMaterials = [];

  // Magic Wand & Paint Bucket state
  SelectionCombineMode _selCombineMode = SelectionCombineMode.replace;
  int _wandTolerance = 26;
  bool _wandGapRecognition = true;
  int _bucketTolerance = 26;
  int _bucketExpandPx = 1;
  bool _bucketGapRecognition = true;
  bool _bucketActiveLayerOnly = true;
  bool _bucketBusy = false;
  BucketMode _bucketMode = BucketMode.fill;
  bool _gradientUseSecondary = false;
  Color _gradientToColor = const Color(0xFFFFFFFF);
  Offset? _gradStart;
  Offset? _gradEnd;
  Uint8List? _selectionMask;
  int _selMaskW = 0;
  int _selMaskH = 0;

  // Moveable Text overlay state
  PendingTextOverlay? _pendingText;

  // Hold-to-sample Eyedropper loupe state
  Offset? _eyedropperPos;
  Color? _eyedropperColor;
  Color? _eyedropperPrevColor;
  Uint8List? _eyedropperRgba;
  int _eyedropperW = 0;
  int _eyedropperH = 0;
  bool _eyedropperActive = false;

  // Real background Blur tool cache
  ui.Image? _blurSourceBlurred;
  bool _blurApplying = false;

  // Real pixel-smearing Smudge engine state
  Uint8List? _smudgeRgba;
  ui.Image? _smudgeOrigImg;
  int _smudgeW = 0;
  int _smudgeH = 0;
  Offset? _smudgePrevPt;
  Float32List? _smudgeCarry;
  int _smudgeCarryDim = 0;
  bool _smudgeUpdating = false;
  bool _smudgeDirty = false;

  // Precision inverse-mapped Liquify state
  LiquifyMode _liquifyMode = LiquifyMode.push;
  double _liquifyStrength = 0.55;
  Uint8List? _liquifyRgba;
  ui.Image? _liquifyOrigImg;
  int _liquifyW = 0;
  int _liquifyH = 0;
  Offset? _liquifyPrevPt;
  Offset? _liquifyCursorPt;
  bool _liquifyUpdating = false;
  bool _liquifyDirty = false;

  // Mirror view (horizontal flip check), recent colors, and landscape slider rail
  bool _mirrorView = false;
  bool _showLandscapeSliders = false;
  final List<Color> _recentColors = [];
  final ScrollController _topBarScrollCtrl = ScrollController();
  final ScrollController _leftRailScrollCtrl = ScrollController();

  // Expressive dab brush seed (keeps live preview & commit identical!)
  int _strokeSeed = 1;

  // Interactive Transform state (Move, Scale, Rotate, Flip, Apply/Cancel)
  ({double ox, double oy, double scale, double rot, ui.Image? image})? _transformBackup;
  Offset? _transformPivotStart;
  double _transformStartScale = 1.0;
  double _transformStartRot = 0.0;
  double _transformStartDist = 1.0;
  double _transformStartAngle = 0.0;
  String? _transformDragMode; // 'move' | 'scale' | 'rotate'

  // Multi-finger gestures: 2-finger tap Undo, 2-finger double-tap Fit, 3-finger tap Redo
  int _lastTwoFingerTapMs = 0;
  Timer? _twoFingerUndoTimer;
  bool _twoFingerMoved = false;
  final Map<int, Offset> _twoFingerStarts = {};
  int _twoFingerPeakCount = 0;

  bool _loading = true;
  bool _saving = false;
  final Set<int> _activePointers = {};
  bool get _twoFingerNav => _activePointers.length > 1;
  Offset? _strokeStart;
  Offset? _smoothedPt;
  List<Offset> _currentStroke = [];
  List<double> _currentStrokeTimes = [];
  List<double> _currentStrokePressures = [];
  List<double> _currentStrokeTilts = [];
  bool _stylusActive = false;
  double _liveStylusPressure = 1.0;
  double _liveStylusTilt = 0.0;
  final Stopwatch _strokeClock = Stopwatch();
  final ValueNotifier<int> _previewTick = ValueNotifier<int>(0);
  Path? _previewPath;
  Path? _selectionDisplayPath;
  Path? _selectionClipPath;
  Timer? _antsTimer;
  double _marchingPhase = 0;

  bool get _dabBrushApplies =>
      !_shapeApplies &&
      !_isEraserMode &&
      _activeTool == StudioTool.brush &&
      BrushEngine.shouldUseDabEngine(_activeBrush);

  bool get _shapeApplies =>
      _shapeMode != ShapeToolMode.off &&
      (_activeTool == StudioTool.brush || _activeTool == StudioTool.eraser);

  bool get _isEraserMode => _activeTool == StudioTool.eraser;

  double get _activeStrokeSize => _isEraserMode ? _eraserSize : _brushSize;

  set _activeStrokeSize(double v) {
    if (_isEraserMode) {
      _eraserSize = v;
    } else {
      _brushSize = v;
    }
  }

  bool get _taperApplies =>
      !_shapeApplies &&
      (_stabilizer.forceFade || _stabilizer.speedAffectsWidth) &&
      (_activeTool == StudioTool.brush || _activeTool == StudioTool.eraser);

  @override
  void initState() {
    super.initState();
    _canvasSize = Size(
      widget.project.width.toDouble(),
      widget.project.height.toDouble(),
    );
    _viewAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        final anim = _viewAnim;
        if (anim != null) {
          _viewCtrl.value = anim.value;
        }
      });
    _initLayers();
    _antsTimer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      if (_selectionDisplayPath != null && mounted) {
        setState(() => _marchingPhase += 2);
      }
    });
  }

  void _animateFitToScreen() {
    if (_viewCtrl.value == Matrix4.identity()) return;
    _viewAnim = Matrix4Tween(
      begin: _viewCtrl.value.clone(),
      end: Matrix4.identity(),
    ).animate(CurvedAnimation(parent: _viewAnimCtrl, curve: Curves.easeOutCubic));
    _viewAnimCtrl.forward(from: 0);
  }

  @override
  void dispose() {
    _antsTimer?.cancel();
    _twoFingerUndoTimer?.cancel();
    _blurSourceBlurred?.dispose();
    _smudgeOrigImg = null;
    _topBarScrollCtrl.dispose();
    _leftRailScrollCtrl.dispose();
    _previewTick.dispose();
    _viewAnimCtrl.dispose();
    _viewCtrl.dispose();
    super.dispose();
  }

  void _recordRecentColor(Color c) {
    final argb = c.withValues(alpha: 1.0).toARGB32();
    _recentColors.removeWhere((rc) => rc.withValues(alpha: 1.0).toARGB32() == argb);
    _recentColors.insert(0, Color(argb));
    if (_recentColors.length > 8) {
      _recentColors.removeLast();
    }
  }

  Future<void> _initLayers() async {
    final existing = await BrushlyStorage.loadLayers(widget.project.id);
    if (existing.isNotEmpty) {
      setState(() {
        _layers = existing;
        _activeLayerIdx = existing.length - 1;
        _loading = false;
      });
      return;
    }

    ui.Image? baseImg;
    if (widget.initialImageBytes != null) {
      final codec = await ui.instantiateImageCodec(widget.initialImageBytes!);
      final frame = await codec.getNextFrame();
      baseImg = frame.image;
      _canvasSize = Size(baseImg.width.toDouble(), baseImg.height.toDouble());
      widget.project.width = baseImg.width;
      widget.project.height = baseImg.height;
    } else {
      baseImg = await createBlankImage(
        _canvasSize.width.round(),
        _canvasSize.height.round(),
      );
    }

    setState(() {
      _layers = [
        StudioLayer(
          id: 'layer_1',
          name: 'Layer 1',
          image: baseImg,
        ),
      ];
      _activeLayerIdx = 0;
      _loading = false;
    });
  }

  StudioLayer get _activeLayer => _layers[_activeLayerIdx.clamp(0, _layers.length - 1).toInt()];

  void _pushUndo() {
    _undoStack.add(_layers.map((l) => l.copyMeta()).toList());
    if (_undoStack.length > 25) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_layers.map((l) => l.copyMeta()).toList());
    setState(() {
      _layers = _undoStack.removeLast();
      _activeLayerIdx = _activeLayerIdx.clamp(0, _layers.length - 1).toInt();
    });
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_layers.map((l) => l.copyMeta()).toList());
    setState(() {
      _layers = _redoStack.removeLast();
      _activeLayerIdx = _activeLayerIdx.clamp(0, _layers.length - 1).toInt();
    });
  }

  Future<ui.Image> _flattenCanvas({bool includeBg = true}) async {
    final w = _canvasSize.width.round();
    final h = _canvasSize.height.round();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    if (includeBg) {
      c.drawRect(
        Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        Paint()..color = Colors.white,
      );
    }
    for (final layer in _layers) {
      if (!layer.visible || layer.image == null) continue;
      final p = Paint()
        ..color = Colors.white.withValues(alpha: layer.opacity.clamp(0.0, 1.0).toDouble())
        ..blendMode = resolveBlendMode(layer.blendModeId);
      c.save();
      c.translate(w / 2 + layer.offsetX, h / 2 + layer.offsetY);
      c.rotate(layer.rotation);
      c.scale(layer.scale);
      c.translate(-w / 2, -h / 2);
      c.drawImageRect(
        layer.image!,
        Rect.fromLTWH(0, 0, layer.image!.width.toDouble(), layer.image!.height.toDouble()),
        Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        p,
      );
      c.restore();
    }
    final pic = rec.endRecording();
    final img = await pic.toImage(w, h);
    pic.dispose();
    return img;
  }

  Future<void> _saveAndExit() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final flat = await _flattenCanvas(includeBg: _bgMode == CanvasBgMode.white);
      final data = await flat.toByteData(format: ui.ImageByteFormat.png);
      if (data != null) {
        await BrushlyStorage.saveProjectSnapshot(
          meta: widget.project,
          layers: _layers,
          thumbnailBytes: data.buffer.asUint8List(),
        );
      }
      flat.dispose();
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        await widget.onBackToCanvases(widget.project);
      }
    }
  }

  void _openExportSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      builder: (_) => ExportSheet(
        canvasWidth: _canvasSize.width.round(),
        canvasHeight: _canvasSize.height.round(),
        projectTitle: widget.project.title,
        onExport: _exportWithFormat,
      ),
    );
  }

  Future<void> _exportWithFormat(ExportFormat format, int jpegQuality) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final includeBg = format != ExportFormat.transparentPng;
      final flat = await _flattenCanvas(includeBg: includeBg);
      final data = await flat.toByteData(format: ui.ImageByteFormat.png);
      flat.dispose();
      if (data == null) throw StateError('Unable to encode image.');
      final fileName = buildExportFileName(widget.project.title, format);
      await BrushlyStorage.saveToAndroidPhotos(
        bytes: data.buffer.asUint8List(),
        fileName: fileName,
        mimeType: format.mimeType,
        jpegQuality: jpegQuality,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Saved $fileName (${format.label}${format == ExportFormat.jpeg ? ' $jpegQuality%' : ''}) to Pictures/Brushly.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    }
  }

  Future<void> _commitPathToActiveLayer(Path path, Paint paint) async {
    final layer = _activeLayer;
    final w = _canvasSize.width.round();
    final h = _canvasSize.height.round();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    if (layer.image != null) {
      c.drawImage(layer.image!, Offset.zero, Paint());
    }
    if (_selectionClipPath != null) {
      c.save();
      c.clipPath(_selectionClipPath!);
    }
    if (layer.alphaLock) {
      c.saveLayer(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint());
      if (layer.image != null) c.drawImage(layer.image!, Offset.zero, Paint());
      paint.blendMode = ui.BlendMode.srcATop;
    }
    c.drawPath(path, paint);
    if (layer.alphaLock) c.restore();
    if (_selectionClipPath != null) c.restore();

    final pic = rec.endRecording();
    final updated = await pic.toImage(w, h);
    pic.dispose();
    if (!mounted) return;
    setState(() {
      _layers[_activeLayerIdx] = layer.copyMeta()..image = updated;
    });
  }

  Paint _buildActivePaint() {
    final isEraser = _activeTool == StudioTool.eraser;
    final isBlur = _activeTool == StudioTool.blur;
    final isSmudge = _activeTool == StudioTool.smudge;
    final p = Paint()
      ..isAntiAlias = _stabilizer.smoothEdges
      ..color = isEraser
          ? Colors.transparent
          : isBlur || isSmudge
              ? Colors.white.withValues(alpha: 0.28)
              : _brushColor.withValues(
                  alpha: (_brushOpacity * _activeBrush.opacity).clamp(0.05, 1.0).toDouble(),
                )
      ..style = !isSmudge && _taperApplies
          ? PaintingStyle.fill
          : PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = _activeStrokeSize
      ..blendMode = isEraser ? ui.BlendMode.clear : ui.BlendMode.srcOver;

    if (isBlur || isSmudge) {
      p.strokeWidth = math.max(1.5, _activeStrokeSize * (isSmudge ? 0.08 : 0.14));
      if (isSmudge) {
        p.color = Colors.blueGrey.withValues(alpha: 0.24);
      }
    } else if (_activeBrush.hardness < 0.65 && !isEraser) {
      p.maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        (1.0 - _activeBrush.hardness) * (_activeStrokeSize * 0.35),
      );
    }
    return p;
  }

  void _clearSelection() {
    setState(() {
      _selectionMask = null;
      _selMaskW = 0;
      _selMaskH = 0;
      _selectionDisplayPath = null;
      _selectionClipPath = null;
    });
  }

  void _setActiveTool(StudioTool tool, {bool announce = true}) {
    setState(() {
      if (tool == StudioTool.transform && _activeTool != StudioTool.transform) {
        final l = _activeLayer;
        _transformBackup = (
          ox: l.offsetX,
          oy: l.offsetY,
          scale: l.scale,
          rot: l.rotation,
          image: l.image,
        );
      } else if (_activeTool == StudioTool.transform && tool != StudioTool.transform) {
        _transformBackup = null;
        _transformDragMode = null;
      }
      if (tool == StudioTool.lasso) {
        if (_shapeMode != ShapeToolMode.off) {
          _savedShapeBeforeLasso = _shapeMode;
          _shapeMode = ShapeToolMode.off;
          if (announce && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Shape tool paused while using Lasso.'),
                duration: Duration(milliseconds: 1400),
              ),
            );
          }
        }
      } else if ((tool == StudioTool.brush || tool == StudioTool.eraser) &&
          _savedShapeBeforeLasso != null) {
        _shapeMode = _savedShapeBeforeLasso!;
        _savedShapeBeforeLasso = null;
      }
      _activeTool = tool;
    });
  }

  Future<void> _applyLayerTransform() async {
    final layer = _activeLayer;
    final img = layer.image;
    if (img == null) {
      _transformBackup = null;
      _setActiveTool(StudioTool.brush, announce: false);
      return;
    }
    final w = _canvasSize.width;
    final h = _canvasSize.height;
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w, h));
    c.translate(w / 2 + layer.offsetX, h / 2 + layer.offsetY);
    c.rotate(layer.rotation);
    c.scale(layer.scale);
    c.translate(-w / 2, -h / 2);
    c.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true,
    );
    final pic = rec.endRecording();
    final baked = await pic.toImage(w.round(), h.round());
    pic.dispose();
    if (!mounted) return;
    final backup = _transformBackup;
    // Push pre-transform state onto undo stack cleanly.
    if (backup != null) {
      _undoStack.add(
        _layers.asMap().entries.map((e) {
          if (e.key == _activeLayerIdx) {
            return e.value.copyMeta()
              ..image = backup.image
              ..offsetX = backup.ox
              ..offsetY = backup.oy
              ..scale = backup.scale
              ..rotation = backup.rot;
          }
          return e.value.copyMeta();
        }).toList(),
      );
      if (_undoStack.length > 25) _undoStack.removeAt(0);
      _redoStack.clear();
    }
    setState(() {
      _layers[_activeLayerIdx] = layer.copyMeta()
        ..image = baked
        ..offsetX = 0
        ..offsetY = 0
        ..scale = 1.0
        ..rotation = 0.0;
      _transformBackup = null;
      _transformDragMode = null;
      _activeTool = StudioTool.brush;
    });
  }

  void _cancelLayerTransform() {
    final backup = _transformBackup;
    setState(() {
      if (backup != null) {
        _activeLayer
          ..offsetX = backup.ox
          ..offsetY = backup.oy
          ..scale = backup.scale
          ..rotation = backup.rot
          ..image = backup.image;
      }
      _transformBackup = null;
      _transformDragMode = null;
      _activeTool = StudioTool.brush;
    });
  }

  Future<void> _flipActiveLayerTransform({required bool horizontal}) async {
    final layer = _activeLayer;
    final img = layer.image;
    if (img == null) return;
    final w = _canvasSize.width;
    final h = _canvasSize.height;
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w, h));
    c.translate(horizontal ? w : 0, horizontal ? 0 : h);
    c.scale(horizontal ? -1 : 1, horizontal ? 1 : -1);
    c.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(0, 0, w, h),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final pic = rec.endRecording();
    final flipped = await pic.toImage(w.round(), h.round());
    pic.dispose();
    if (!mounted) return;
    setState(() {
      _layers[_activeLayerIdx] = layer.copyMeta()..image = flipped;
    });
  }

  Future<void> _onCanvasTapUp(TapUpDetails d) async {
    if (_pendingText != null) return;
    final raw = _clampToCanvas(d.localPosition);
    final pt = _grid.snap
        ? Offset(
            (raw.dx / _grid.spacing).round() * _grid.spacing,
            (raw.dy / _grid.spacing).round() * _grid.spacing,
          )
        : raw;
    if (_activeTool == StudioTool.magicWand) {
      await _runMagicWandAt(pt);
    } else if (_activeTool == StudioTool.bucket) {
      if (_bucketMode == BucketMode.fill) {
        if (!_guardUnlocked()) return;
        await _runBucketFillAt(pt);
      }
    } else if (_activeTool == StudioTool.eyedropper && _eyedropperActive) {
      _finishEyedropper();
    } else if (!_disableTaps &&
        !_shapeApplies &&
        (_activeTool == StudioTool.brush || _activeTool == StudioTool.eraser)) {
      if (!_guardUnlocked()) return;
      _recordRecentColor(_brushColor);
      await _stampTapDot(pt);
    }
  }

  StudioLayer? get _referenceLayer {
    for (final l in _layers) {
      if (l.isReference && l.visible && l.image != null) return l;
    }
    return null;
  }

  bool _guardUnlocked() {
    if (!_activeLayer.locked) return true;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Layer is locked. Unlock it in Layers to edit.'),
          duration: Duration(milliseconds: 1200),
        ),
      );
    }
    return false;
  }

  Future<void> _stampTapDot(Offset pt) async {
    _strokeSeed++;
    if (_dabBrushApplies) {
      _pushUndo();
      await _commitDabStrokeToActiveLayer([pt], const [0.0]);
      return;
    }
    final radius = math.max(0.75, _activeStrokeSize * 0.5);
    final copies = GeometryUtils.expandSymmetry(
      pt,
      _symmetryMode,
      _canvasSize,
      radialDivisions: _radialDivisions,
    );
    final dotPath = Path();
    for (final c in copies) {
      dotPath.addOval(Rect.fromCircle(center: c, radius: radius));
    }
    final paint = Paint()
      ..isAntiAlias = _stabilizer.smoothEdges
      ..style = PaintingStyle.fill
      ..blendMode = _isEraserMode ? ui.BlendMode.clear : ui.BlendMode.srcOver
      ..color = _isEraserMode
          ? Colors.transparent
          : _brushColor.withValues(
              alpha: (_brushOpacity * _activeBrush.opacity).clamp(0.05, 1.0).toDouble(),
            );
    if (_activeBrush.hardness < 0.65 && !_isEraserMode) {
      paint.maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        (1.0 - _activeBrush.hardness) * (_activeStrokeSize * 0.35),
      );
    }
    _pushUndo();
    await _commitPathToActiveLayer(dotPath, paint);
  }

  Future<void> _commitDabStrokeToActiveLayer(
    List<Offset> pts,
    List<double> times,
  ) async {
    final layer = _activeLayer;
    final w = _canvasSize.width.round();
    final h = _canvasSize.height.round();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    if (layer.image != null) {
      c.drawImage(layer.image!, Offset.zero, Paint());
    }
    if (_selectionClipPath != null) {
      c.save();
      c.clipPath(_selectionClipPath!);
    }
    if (layer.alphaLock) {
      c.saveLayer(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint());
      if (layer.image != null) c.drawImage(layer.image!, Offset.zero, Paint());
    }

    _paintDabStrokeWithSymmetry(c, pts, times);

    if (layer.alphaLock) c.restore();
    if (_selectionClipPath != null) c.restore();

    final pic = rec.endRecording();
    final updated = await pic.toImage(w, h);
    pic.dispose();
    if (!mounted) return;
    setState(() {
      _layers[_activeLayerIdx] = layer.copyMeta()..image = updated;
    });
  }

  void _paintDabStrokeWithSymmetry(
    Canvas canvas,
    List<Offset> pts,
    List<double> times,
  ) {
    if (pts.isEmpty) return;
    final copies = GeometryUtils.expandSymmetry(
      pts.first,
      _symmetryMode,
      _canvasSize,
      radialDivisions: _radialDivisions,
    ).length;
    final perCopy = List<List<Offset>>.generate(copies, (_) => <Offset>[]);
    for (var i = 0; i < pts.length; i++) {
      final row = GeometryUtils.expandSymmetry(
        pts[i],
        _symmetryMode,
        _canvasSize,
        radialDivisions: _radialDivisions,
      );
      for (var c = 0; c < copies; c++) {
        perCopy[c].add(row[c]);
      }
    }
    for (var c = 0; c < copies; c++) {
      BrushEngine.paintDabStroke(
        canvas: canvas,
        pts: perCopy[c],
        brush: _activeBrush,
        color: _brushColor,
        brushSize: _activeStrokeSize,
        opacity: _brushOpacity,
        isEraser: _isEraserMode,
        stabilizer: _stabilizer,
        timestampsMs: times.length == perCopy[c].length ? times : null,
        pressures: _stylusActive && _currentStrokePressures.length == perCopy[c].length
            ? _currentStrokePressures
            : null,
        tilts: _stylusActive && _currentStrokeTilts.length == perCopy[c].length
            ? _currentStrokeTilts
            : null,
        seed: _strokeSeed + c * 97,
      );
    }
  }

  Future<void> _onCanvasTapDown(TapDownDetails d) async {
    if (_pendingText != null) return;
    if (_activeTool == StudioTool.eyedropper) {
      await _startEyedropperAt(_clampToCanvas(d.localPosition));
    }
  }

  void _onCanvasTapCancel() {
    if (_activeTool == StudioTool.eyedropper && _eyedropperActive) {
      _finishEyedropper();
    }
  }

  Offset _clampToCanvas(Offset p) => Offset(
        p.dx.clamp(0.0, _canvasSize.width).toDouble(),
        p.dy.clamp(0.0, _canvasSize.height).toDouble(),
      );

  Future<void> _onCanvasPanStart(DragStartDetails d) async {
    if (_pendingText != null) return;
    final raw = _clampToCanvas(d.localPosition);
    final pt = _grid.snap
        ? Offset(
            (raw.dx / _grid.spacing).round() * _grid.spacing,
            (raw.dy / _grid.spacing).round() * _grid.spacing,
          )
        : raw;

    if (_activeTool == StudioTool.eyedropper) {
      if (!_eyedropperActive) {
        await _startEyedropperAt(pt);
      } else {
        _updateEyedropperAt(pt);
      }
      return;
    }
    if (_activeTool == StudioTool.magicWand) {
      await _runMagicWandAt(pt);
      return;
    }
    if (_activeTool == StudioTool.bucket) {
      if (!_guardUnlocked()) return;
      if (_bucketMode == BucketMode.fill) {
        await _runBucketFillAt(pt);
      } else {
        setState(() {
          _gradStart = pt;
          _gradEnd = pt;
        });
      }
      return;
    }
    if (_activeTool == StudioTool.transform) {
      if (!_guardUnlocked()) return;
      _strokeStart = d.localPosition;
      _transformDragMode = 'move';
      return;
    }
    if (_activeTool == StudioTool.blur) {
      if (!_guardUnlocked()) return;
      _pushUndo();
      _strokeStart = pt;
      _smoothedPt = pt;
      _currentStroke = [pt];
      await _prepareBlurSnapshot();
      await _applyBlurAlongStroke(_currentStroke);
      return;
    }
    if (_activeTool == StudioTool.smudge) {
      if (!_guardUnlocked()) return;
      final ready = await _prepareSmudgeSnapshot(pt);
      if (!ready) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Draw on this layer first to smudge.'),
              duration: Duration(milliseconds: 1300),
            ),
          );
        }
        return;
      }
      _pushUndo();
      _strokeStart = pt;
      _smoothedPt = pt;
      _currentStroke = [pt];
      _previewPath = null;
      _previewTick.value++;
      return;
    }
    if (_activeTool == StudioTool.liquify) {
      if (!_guardUnlocked()) return;
      final ready = await _prepareLiquifySnapshot(pt);
      if (!ready) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Draw on this layer first to liquify.'),
              duration: Duration(milliseconds: 1300),
            ),
          );
        }
        return;
      }
      _pushUndo();
      _strokeStart = pt;
      _liquifyPrevPt = pt;
      _liquifyCursorPt = pt;
      if (_liquifyMode != LiquifyMode.push) {
        _liquifyStepTo(pt);
        _flushLiquifyImage(force: false);
      }
      _previewPath = null;
      _previewTick.value++;
      return;
    }

    if (!_guardUnlocked()) return;
    _pushUndo();
    if (!_isEraserMode) _recordRecentColor(_brushColor);
    _strokeSeed++;
    _strokeClock
      ..reset()
      ..start();
    _strokeStart = pt;
    _smoothedPt = pt;
    _currentStroke = [pt];
    _currentStrokeTimes = [0.0];
    _currentStrokePressures = [_liveStylusPressure];
    _currentStrokeTilts = [_liveStylusTilt];
    _previewPath = _dabBrushApplies ? null : _buildPreviewPath();
    _previewTick.value++;
  }

  void _onCanvasPanUpdate(DragUpdateDetails d) {
    if (_pendingText != null) return;
    final raw = _clampToCanvas(d.localPosition);
    if (_activeTool == StudioTool.eyedropper && _eyedropperActive) {
      _updateEyedropperAt(raw);
      return;
    }
    if (_activeTool == StudioTool.transform && _strokeStart != null) {
      final delta = d.localPosition - _strokeStart!;
      _strokeStart = d.localPosition;
      setState(() {
        _activeLayer.offsetX += delta.dx;
        _activeLayer.offsetY += delta.dy;
      });
      return;
    }
    if (_activeTool == StudioTool.bucket && _gradStart != null) {
      setState(() => _gradEnd = raw);
      return;
    }
    if (_activeTool == StudioTool.liquify && _strokeStart != null) {
      _liquifyCursorPt = raw;
      _liquifyStepTo(raw);
      _flushLiquifyImage(force: false);
      _previewTick.value++;
      return;
    }
    if (_strokeStart == null) return;

    var next = _stabilizer.method == StabilizerMethod.realTime && _smoothedPt != null
        ? GeometryUtils.stabilizePoint(_smoothedPt!, raw, _stabilizer.constant)
        : raw;

    if (_rulerMode != RulerMode.off && _activeTool != StudioTool.lasso) {
      next = GeometryUtils.snapToRuler(
        next,
        _rulerMode,
        _canvasSize,
        straightAngleRad: _straightAngleRad,
        anchor: _strokeStart,
      );
    }
    _smoothedPt = next;
    _currentStroke.add(next);
    _currentStrokeTimes.add(_strokeClock.elapsedMicroseconds / 1000.0);
    _currentStrokePressures.add(_liveStylusPressure);
    _currentStrokeTilts.add(_liveStylusTilt);

    if (_activeTool == StudioTool.blur) {
      if (!_blurApplying) {
        _applyBlurAlongStroke(List<Offset>.from(_currentStroke));
      }
      _previewPath = _buildPreviewPath();
      _previewTick.value++;
      return;
    }
    if (_activeTool == StudioTool.smudge) {
      _smudgeStepTo(next);
      _flushSmudgeImage(force: false);
      _previewPath = null;
      _previewTick.value++;
      return;
    }

    // Repaint ONLY the active stroke overlay (no full Scaffold rebuild!)
    _previewPath = _dabBrushApplies ? null : _buildPreviewPath();
    _previewTick.value++;
  }

  Future<void> _onCanvasPanEnd(DragEndDetails _) async {
    if (_pendingText != null) return;
    if (_activeTool == StudioTool.eyedropper) {
      _finishEyedropper();
      return;
    }
    if (_activeTool == StudioTool.transform) {
      _strokeStart = null;
      _transformDragMode = null;
      return;
    }
    if (_activeTool == StudioTool.bucket && _gradStart != null && _gradEnd != null) {
      final a = _gradStart!;
      final b = _gradEnd!;
      setState(() {
        _gradStart = null;
        _gradEnd = null;
      });
      await _commitGradientFill(a, b);
      return;
    }
    if (_activeTool == StudioTool.liquify) {
      await _flushLiquifyImage(force: true);
      _liquifyRgba = null;
      _liquifyOrigImg = null;
      _liquifyPrevPt = null;
      _liquifyCursorPt = null;
      _liquifyW = 0;
      _liquifyH = 0;
      _liquifyDirty = false;
      setState(() {
        _previewPath = null;
        _currentStroke = [];
        _strokeStart = null;
      });
      return;
    }
    if (_currentStroke.isEmpty) return;

    if (_activeTool == StudioTool.lasso) {
      final lasso = Path();
      lasso.moveTo(_currentStroke.first.dx, _currentStroke.first.dy);
      for (final p in _currentStroke.skip(1)) {
        lasso.lineTo(p.dx, p.dy);
      }
      lasso.close();
      setState(() {
        _selectionMask = null;
        _selMaskW = 0;
        _selMaskH = 0;
        _selectionDisplayPath = lasso;
        _selectionClipPath = lasso;
        _previewPath = null;
        _currentStroke = [];
        _strokeStart = null;
      });
      return;
    }

    if (_activeTool == StudioTool.blur) {
      await _applyBlurAlongStroke(List<Offset>.from(_currentStroke));
      _blurSourceBlurred?.dispose();
      _blurSourceBlurred = null;
      setState(() {
        _previewPath = null;
        _currentStroke = [];
        _strokeStart = null;
        _smoothedPt = null;
      });
      return;
    }
    if (_activeTool == StudioTool.smudge) {
      await _flushSmudgeImage(force: true);
      _smudgeRgba = null;
      _smudgeOrigImg = null;
      _smudgeCarry = null;
      _smudgePrevPt = null;
      _smudgeW = 0;
      _smudgeH = 0;
      _smudgeCarryDim = 0;
      _smudgeDirty = false;
      setState(() {
        _previewPath = null;
        _currentStroke = [];
        _strokeStart = null;
        _smoothedPt = null;
      });
      return;
    }

    if (_dabBrushApplies) {
      var pts = List<Offset>.from(_currentStroke);
      var times = List<double>.from(_currentStrokeTimes);
      if (_stabilizer.method == StabilizerMethod.after && _stabilizer.constant > 0) {
        pts = GeometryUtils.smoothStrokeAfter(pts, _stabilizer.constant);
        if (times.isNotEmpty && pts.length != times.length) {
          final tMax = times.last;
          times = List<double>.generate(
            pts.length,
            (i) => pts.length > 1 ? (tMax * i) / (pts.length - 1) : 0.0,
          );
        }
      }
      await _commitDabStrokeToActiveLayer(pts, times);
      _strokeClock.stop();
      _previewPath = null;
      _currentStroke = [];
      _currentStrokeTimes = [];
      _strokeStart = null;
      _smoothedPt = null;
      _previewTick.value++;
      return;
    }

    final finalPath = _buildFinalStrokePath();
    final paint = _buildActivePaint();
    if (_shapeApplies && _smartShape.filled) {
      paint.style = PaintingStyle.fill;
    }
    await _commitPathToActiveLayer(finalPath, paint);
    _strokeClock.stop();
    _previewPath = null;
    _currentStroke = [];
    _currentStrokeTimes = [];
    _currentStrokePressures = [];
    _currentStrokeTilts = [];
    _strokeStart = null;
    _smoothedPt = null;
    _previewTick.value++;
  }

  Path _expandShapeSymmetry(Path base) {
    if (_symmetryMode == SymmetryMode.off ||
        _symmetryMode == SymmetryMode.perspective ||
        _symmetryMode == SymmetryMode.isometric) {
      return base;
    }
    final w = _canvasSize.width;
    final h = _canvasSize.height;
    final cx = w * 0.5;
    final cy = h * 0.5;
    final combined = Path()..addPath(base, Offset.zero);

    if (_symmetryMode == SymmetryMode.vertical) {
      final m = Matrix4.identity()
        ..translateByDouble(w, 0.0, 0.0, 1.0)
        ..scaleByDouble(-1.0, 1.0, 1.0, 1.0);
      combined.addPath(base.transform(m.storage), Offset.zero);
    } else if (_symmetryMode == SymmetryMode.quad) {
      final mx = Matrix4.identity()
        ..translateByDouble(w, 0.0, 0.0, 1.0)
        ..scaleByDouble(-1.0, 1.0, 1.0, 1.0);
      final my = Matrix4.identity()
        ..translateByDouble(0.0, h, 0.0, 1.0)
        ..scaleByDouble(1.0, -1.0, 1.0, 1.0);
      final mxy = Matrix4.identity()
        ..translateByDouble(w, h, 0.0, 1.0)
        ..scaleByDouble(-1.0, -1.0, 1.0, 1.0);
      combined
        ..addPath(base.transform(mx.storage), Offset.zero)
        ..addPath(base.transform(my.storage), Offset.zero)
        ..addPath(base.transform(mxy.storage), Offset.zero);
    } else if (_symmetryMode == SymmetryMode.kaleidoscope) {
      final n = _radialDivisions.clamp(3, 16).toInt();
      for (var i = 1; i < n; i++) {
        final angle = (2.0 * math.pi * i) / n;
        final mr = Matrix4.identity()
          ..translateByDouble(cx, cy, 0.0, 1.0)
          ..rotateZ(angle)
          ..translateByDouble(-cx, -cy, 0.0, 1.0);
        combined.addPath(base.transform(mr.storage), Offset.zero);
      }
    }
    return combined;
  }

  Path _buildPreviewPath() {
    if (_currentStroke.isEmpty) return Path();
    if (_shapeApplies && _strokeStart != null) {
      final base = GeometryUtils.buildShapePath(
        _shapeMode,
        _strokeStart!,
        _currentStroke.last,
        cornerRadius: _smartShape.cornerRadius,
      );
      return _expandShapeSymmetry(base);
    }
    return _buildSymmetryStrokePath(_currentStroke, timestampsMs: _currentStrokeTimes);
  }

  Path _buildFinalStrokePath() {
    if (_shapeApplies && _strokeStart != null && _currentStroke.isNotEmpty) {
      final base = GeometryUtils.buildShapePath(
        _shapeMode,
        _strokeStart!,
        _currentStroke.last,
        cornerRadius: _smartShape.cornerRadius,
      );
      return _expandShapeSymmetry(base);
    }
    var pts = _currentStroke;
    List<double>? times = _currentStrokeTimes;
    if (_stabilizer.method == StabilizerMethod.after && _stabilizer.constant > 0) {
      pts = GeometryUtils.smoothStrokeAfter(pts, _stabilizer.constant);
      // Resample timestamps linearly to stay aligned with Chaikin-smoothed point count.
      if (times.isNotEmpty && pts.length != times.length) {
        final tMax = times.last;
        times = List<double>.generate(
          pts.length,
          (i) => pts.length > 1 ? (tMax * i) / (pts.length - 1) : 0.0,
        );
      }
    }
    if (_smartShape.enabled && _activeTool == StudioTool.brush && !_taperApplies) {
      final smart = GeometryUtils.recognizeSmartShape(pts, _smartShape.tolerance);
      if (smart != null) return _expandShapeSymmetry(smart);
    }
    return _buildSymmetryStrokePath(pts, timestampsMs: times);
  }

  Path _buildSymmetryStrokePath(List<Offset> pts, {List<double>? timestampsMs}) {
    final combined = Path();
    if (pts.isEmpty) return combined;

    // Expand symmetry ONCE per point instead of re-computing inside nested loops (much faster!).
    final firstSym = GeometryUtils.expandSymmetry(
      pts.first,
      _symmetryMode,
      _canvasSize,
      radialDivisions: _radialDivisions,
    );
    final copies = firstSym.length;
    final perCopy = List<List<Offset>>.generate(copies, (c) => [firstSym[c]]);
    for (var i = 1; i < pts.length; i++) {
      final row = GeometryUtils.expandSymmetry(
        pts[i],
        _symmetryMode,
        _canvasSize,
        radialDivisions: _radialDivisions,
      );
      for (var c = 0; c < copies; c++) {
        perCopy[c].add(row[c]);
      }
    }

    for (var copyIdx = 0; copyIdx < copies; copyIdx++) {
      final copyPts = perCopy[copyIdx];
      if (_taperApplies) {
        combined.addPath(
          GeometryUtils.buildTaperedStrokePath(
            copyPts,
            brushSize: _activeStrokeSize,
            settings: _stabilizer,
            brushTaper: _activeBrush.taper,
            timestampsMs: timestampsMs,
          ),
          Offset.zero,
        );
      } else {
        GeometryUtils.appendPolylineToPath(
          combined,
          copyPts,
          smoothEdges: _stabilizer.smoothEdges,
        );
      }
    }
    return combined;
  }

  Future<void> _runMagicWandAt(Offset pt) async {
    if (_bucketBusy) return;
    _bucketBusy = true;
    try {
      final refLayer = _referenceLayer;
      ui.Image sourceImg;
      var disposeSource = false;
      if (refLayer != null && refLayer.image != null) {
        sourceImg = refLayer.image!;
      } else {
        sourceImg = await _flattenCanvas(includeBg: true);
        disposeSource = true;
      }
      final raster = await RasterOps.rasterizeForAnalysis(sourceImg, maxSide: 1400);
      if (disposeSource) sourceImg.dispose();
      if (!mounted) return;

      final sx = ((pt.dx / _canvasSize.width) * raster.width)
          .floor()
          .clamp(0, raster.width - 1)
          .toInt();
      final sy = ((pt.dy / _canvasSize.height) * raster.height)
          .floor()
          .clamp(0, raster.height - 1)
          .toInt();

      final newMask = await RasterOps.computeFloodMaskAsync(
        rgba: raster.rgba,
        width: raster.width,
        height: raster.height,
        startX: sx,
        startY: sy,
        tolerance: _wandTolerance,
        gapRecognition: _wandGapRecognition,
        smartEdge: true,
      );
      if (!mounted) return;

      Uint8List merged;
      if (_selCombineMode == SelectionCombineMode.replace ||
          _selectionMask == null ||
          _selMaskW != raster.width ||
          _selMaskH != raster.height) {
        merged = newMask;
      } else {
        merged = Uint8List.fromList(_selectionMask!);
        for (var i = 0; i < merged.length; i++) {
          if (_selCombineMode == SelectionCombineMode.add) {
            if (newMask[i] == 1) merged[i] = 1;
          } else {
            if (newMask[i] == 1) merged[i] = 0;
          }
        }
      }

      final scaleX = _canvasSize.width / raster.width;
      final scaleY = _canvasSize.height / raster.height;
      final boundary = RasterOps.maskToBoundaryPath(
        mask: merged,
        maskWidth: raster.width,
        maskHeight: raster.height,
        scaleX: scaleX,
        scaleY: scaleY,
      );
      final fill = RasterOps.maskToFillPath(
        mask: merged,
        maskWidth: raster.width,
        maskHeight: raster.height,
        scaleX: scaleX,
        scaleY: scaleY,
      );

      setState(() {
        _selectionMask = merged;
        _selMaskW = raster.width;
        _selMaskH = raster.height;
        _selectionDisplayPath = boundary;
        _selectionClipPath = fill;
      });
    } finally {
      _bucketBusy = false;
    }
  }

  Future<void> _runBucketFillAt(Offset pt) async {
    if (_bucketBusy) return;
    _bucketBusy = true;
    try {
      final activeLayer = _activeLayer;
      final activeImg = activeLayer.image;
      final nx = (pt.dx / _canvasSize.width).clamp(0.0, 1.0).toDouble();
      final ny = (pt.dy / _canvasSize.height).clamp(0.0, 1.0).toDouble();
      final underStroke = activeImg != null
          ? await RasterOps.isPixelTransparent(activeImg, nx, ny)
          : true;

      // Reference Layer priority: if any visible layer is marked REF, analyze it
      // while painting the filled pixels safely onto the active layer underneath.
      final refLayer = _referenceLayer;
      final usingRef = refLayer != null && refLayer.id != activeLayer.id;
      ui.Image sourceImg;
      var shouldDisposeSource = false;
      if (usingRef && refLayer.image != null) {
        sourceImg = refLayer.image!;
      } else if (_bucketActiveLayerOnly) {
        if (activeImg == null) {
          _pushUndo();
          await _commitPathToActiveLayer(
            Path()..addRect(Offset.zero & _canvasSize),
            Paint()
              ..color = _brushColor.withValues(alpha: _brushOpacity.clamp(0.05, 1.0).toDouble())
              ..style = PaintingStyle.fill,
          );
          return;
        }
        sourceImg = activeImg;
      } else {
        sourceImg = await _flattenCanvas(includeBg: true);
        shouldDisposeSource = true;
      }

      // Analyze at FULL native canvas resolution (capped at 2048px for RAM safety).
      final raster = await RasterOps.rasterizeForAnalysis(sourceImg, maxSide: 2048);
      if (shouldDisposeSource) sourceImg.dispose();
      if (!mounted) return;

      final sx = (nx * raster.width).floor().clamp(0, raster.width - 1).toInt();
      final sy = (ny * raster.height).floor().clamp(0, raster.height - 1).toInt();

      final fillColor = _brushColor.withValues(alpha: _brushOpacity.clamp(0.05, 1.0).toDouble());
      final fillR = (fillColor.r * 255.0).round().clamp(0, 255).toInt();
      final fillG = (fillColor.g * 255.0).round().clamp(0, 255).toInt();
      final fillB = (fillColor.b * 255.0).round().clamp(0, 255).toInt();
      final fillA = (fillColor.a * 255.0).round().clamp(0, 255).toInt();

      final result = await RasterOps.computeBucketFillPixelsAsync(
        rgba: raster.rgba,
        width: raster.width,
        height: raster.height,
        startX: sx,
        startY: sy,
        tolerance: _bucketTolerance,
        expandPx: _bucketExpandPx,
        gapRecognition: _bucketGapRecognition,
        smartEdge: true,
        underStroke: underStroke && !activeLayer.alphaLock,
        fillR: fillR,
        fillG: fillG,
        fillB: fillB,
        fillA: fillA,
      );
      if (result == null || !mounted) return;

      final fillImg = await RasterOps.decodeRgbaToImage(
        result.rgba,
        result.width,
        result.height,
      );
      if (!mounted) {
        fillImg.dispose();
        return;
      }

      final w = _canvasSize.width.round();
      final h = _canvasSize.height.round();
      final scaleX = _canvasSize.width / result.analysisWidth;
      final scaleY = _canvasSize.height / result.analysisHeight;
      final dstRect = Rect.fromLTWH(
        result.offsetX * scaleX,
        result.offsetY * scaleY,
        result.width * scaleX,
        result.height * scaleY,
      );
      final srcRect = Rect.fromLTWH(
        0,
        0,
        result.width.toDouble(),
        result.height.toDouble(),
      );

      final rec = ui.PictureRecorder();
      final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
      if (activeImg != null) {
        c.drawImage(activeImg, Offset.zero, Paint());
      }
      if (_selectionClipPath != null) {
        c.save();
        c.clipPath(_selectionClipPath!);
      }
      final blend = activeLayer.alphaLock
          ? ui.BlendMode.srcATop
          : (underStroke ? ui.BlendMode.dstOver : ui.BlendMode.srcOver);
      c.drawImageRect(
        fillImg,
        srcRect,
        dstRect,
        Paint()
          ..blendMode = blend
          ..filterQuality = FilterQuality.medium
          ..isAntiAlias = true,
      );
      if (_selectionClipPath != null) c.restore();

      final pic = rec.endRecording();
      final updated = await pic.toImage(w, h);
      pic.dispose();
      fillImg.dispose();
      if (!mounted) {
        updated.dispose();
        return;
      }

      _pushUndo();
      setState(() {
        _layers[_activeLayerIdx] = activeLayer.copyMeta()..image = updated;
      });
    } finally {
      _bucketBusy = false;
    }
  }

  Future<void> _prepareBlurSnapshot() async {
    _blurSourceBlurred?.dispose();
    _blurSourceBlurred = null;
    final w = _canvasSize.width.round();
    final h = _canvasSize.height.round();

    // Sample composite background + visible layers so blur always softens what's underneath
    final source = await _flattenCanvas(includeBg: true);
    final sigma = (_activeStrokeSize * 0.25).clamp(2.5, 18.0).toDouble();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    c.drawImage(
      source,
      Offset.zero,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma)
        ..filterQuality = FilterQuality.medium,
    );
    final pic = rec.endRecording();
    final blurred = await pic.toImage(w, h);
    pic.dispose();
    source.dispose();
    _blurSourceBlurred = blurred;
  }

  Future<void> _applyBlurAlongStroke(List<Offset> pts) async {
    if (_blurSourceBlurred == null || pts.isEmpty || _blurApplying) return;
    _blurApplying = true;
    try {
      final layer = _activeLayer;
      final w = _canvasSize.width.round();
      final h = _canvasSize.height.round();
      final strokePath = _buildSymmetryStrokePath(pts);

      final rec = ui.PictureRecorder();
      final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
      if (layer.image != null) {
        c.drawImage(layer.image!, Offset.zero, Paint());
      }
      if (_selectionClipPath != null) {
        c.save();
        c.clipPath(_selectionClipPath!);
      }

      // Draw blurred background strictly inside the stroke alpha mask
      c.saveLayer(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint());
      final maskPaint = Paint()
        ..color = Colors.white.withValues(alpha: _brushOpacity.clamp(0.15, 1.0).toDouble())
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = _activeStrokeSize
        ..isAntiAlias = true
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          math.max(2.0, _activeStrokeSize * 0.16),
        );
      c.drawPath(strokePath, maskPaint);
      c.drawImage(
        _blurSourceBlurred!,
        Offset.zero,
        Paint()..blendMode = ui.BlendMode.srcIn,
      );
      c.restore();

      if (_selectionClipPath != null) c.restore();

      final pic = rec.endRecording();
      final updated = await pic.toImage(w, h);
      pic.dispose();
      if (!mounted) return;
      setState(() {
        _layers[_activeLayerIdx] = layer.copyMeta()..image = updated;
      });
    } finally {
      _blurApplying = false;
    }
  }

  Future<bool> _prepareSmudgeSnapshot(Offset startCanvasPt) async {
    final img = _activeLayer.image;
    if (img == null) return false;
    final raster = await RasterOps.rasterizeForAnalysis(img, maxSide: 1024);
    if (!mounted) return false;
    _smudgeRgba = Uint8List.fromList(raster.rgba);
    _smudgeOrigImg = img;
    _smudgeW = raster.width;
    _smudgeH = raster.height;
    _smudgePrevPt = startCanvasPt;
    _smudgeDirty = false;

    final sx = _smudgeW / _canvasSize.width;
    final r = ((_activeStrokeSize * 0.5) * sx).clamp(2.0, 46.0).round().toInt();
    final dim = r * 2 + 1;
    _smudgeCarryDim = dim;
    _smudgeCarry = Float32List(dim * dim * 4);
    final cx = (startCanvasPt.dx * sx).round().clamp(0, _smudgeW - 1).toInt();
    final cy = (startCanvasPt.dy * (_smudgeH / _canvasSize.height))
        .round()
        .clamp(0, _smudgeH - 1)
        .toInt();

    // Sample initial pigment underneath finger into premultiplied carry buffer
    final rgba = _smudgeRgba!;
    final carry = _smudgeCarry!;
    for (var dy = -r; dy <= r; dy++) {
      final py = (cy + dy).clamp(0, _smudgeH - 1).toInt();
      for (var dx = -r; dx <= r; dx++) {
        final px = (cx + dx).clamp(0, _smudgeW - 1).toInt();
        final sIdx = (py * _smudgeW + px) * 4;
        final cIdx = ((dy + r) * dim + (dx + r)) * 4;
        final a = rgba[sIdx + 3] / 255.0;
        carry[cIdx] = rgba[sIdx] * a;
        carry[cIdx + 1] = rgba[sIdx + 1] * a;
        carry[cIdx + 2] = rgba[sIdx + 2] * a;
        carry[cIdx + 3] = rgba[sIdx + 3].toDouble();
      }
    }
    return true;
  }

  void _smudgeStepTo(Offset nextCanvasPt) {
    final rgba = _smudgeRgba;
    final carry = _smudgeCarry;
    final prev = _smudgePrevPt;
    if (rgba == null || carry == null || prev == null || _smudgeW <= 0 || _smudgeH <= 0) {
      return;
    }
    final sx = _smudgeW / _canvasSize.width;
    final sy = _smudgeH / _canvasSize.height;
    final dim = _smudgeCarryDim;
    final r = (dim - 1) ~/ 2;
    if (r <= 0) return;

    final p0 = Offset(prev.dx * sx, prev.dy * sy);
    final p1 = Offset(nextCanvasPt.dx * sx, nextCanvasPt.dy * sy);
    final dist = (p1 - p0).distance;
    final stepSize = math.max(1.4, r * 0.28);
    final steps = math.max(1, (dist / stepSize).ceil());
    final strength = _brushOpacity.clamp(0.18, 0.90).toDouble();
    final alphaLock = _activeLayer.alphaLock;
    final rSq = r * r;

    for (var s = 1; s <= steps; s++) {
      final t = s / steps;
      final cx = (p0.dx + (p1.dx - p0.dx) * t).round();
      final cy = (p0.dy + (p1.dy - p0.dy) * t).round();

      for (var dy = -r; dy <= r; dy++) {
        final py = cy + dy;
        if (py < 0 || py >= _smudgeH) continue;
        final dySq = dy * dy;
        for (var dx = -r; dx <= r; dx++) {
          final dSq = dx * dx + dySq;
          if (dSq > rSq) continue;
          final px = cx + dx;
          if (px < 0 || px >= _smudgeW) continue;

          final falloff = 1.0 - (math.sqrt(dSq) / r);
          final w = falloff * falloff * strength;
          if (w <= 0.004) continue;

          final dIdx = (py * _smudgeW + px) * 4;
          final cIdx = ((dy + r) * dim + (dx + r)) * 4;

          final dstA = rgba[dIdx + 3].toDouble();
          if (alphaLock && dstA <= 0.0) continue;

          final dstAF = dstA / 255.0;
          final dstPR = rgba[dIdx] * dstAF;
          final dstPG = rgba[dIdx + 1] * dstAF;
          final dstPB = rgba[dIdx + 2] * dstAF;

          final carPR = carry[cIdx];
          final carPG = carry[cIdx + 1];
          final carPB = carry[cIdx + 2];
          final carA = carry[cIdx + 3];

          // Deposit carried pigment smoothly onto the canvas
          final outA = dstA * (1.0 - w) + carA * w;
          final outPR = dstPR * (1.0 - w) + carPR * w;
          final outPG = dstPG * (1.0 - w) + carPG * w;
          final outPB = dstPB * (1.0 - w) + carPB * w;

          if (outA > 0.5) {
            final invAF = 255.0 / outA;
            rgba[dIdx] = (outPR * invAF).round().clamp(0, 255).toInt();
            rgba[dIdx + 1] = (outPG * invAF).round().clamp(0, 255).toInt();
            rgba[dIdx + 2] = (outPB * invAF).round().clamp(0, 255).toInt();
            rgba[dIdx + 3] = outA.round().clamp(0, 255).toInt();
          } else {
            rgba[dIdx] = 0;
            rgba[dIdx + 1] = 0;
            rgba[dIdx + 2] = 0;
            rgba[dIdx + 3] = 0;
          }

          // Reload brush carry slightly from destination so color smears continuously
          final pickup = 0.28 * falloff;
          carry[cIdx] = carPR * (1.0 - pickup) + outPR * pickup;
          carry[cIdx + 1] = carPG * (1.0 - pickup) + outPG * pickup;
          carry[cIdx + 2] = carPB * (1.0 - pickup) + outPB * pickup;
          carry[cIdx + 3] = carA * (1.0 - pickup) + outA * pickup;
        }
      }
    }
    _smudgePrevPt = nextCanvasPt;
    _smudgeDirty = true;
  }

  Future<void> _flushSmudgeImage({required bool force}) async {
    if (!_smudgeDirty || _smudgeRgba == null || _smudgeW <= 0 || _smudgeH <= 0) return;
    if (_smudgeUpdating && !force) return;
    while (_smudgeUpdating && force) {
      await Future<void>.delayed(const Duration(milliseconds: 8));
    }
    if (!_smudgeDirty || _smudgeRgba == null) return;
    _smudgeUpdating = true;
    _smudgeDirty = false;
    try {
      final decoded = await RasterOps.decodeRgbaToImage(
        Uint8List.fromList(_smudgeRgba!),
        _smudgeW,
        _smudgeH,
      );
      if (!mounted) {
        decoded.dispose();
        return;
      }
      final w = _canvasSize.width.round();
      final h = _canvasSize.height.round();
      final rec = ui.PictureRecorder();
      final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
      final src = Rect.fromLTWH(0, 0, decoded.width.toDouble(), decoded.height.toDouble());
      final dst = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
      if (_selectionClipPath != null && _smudgeOrigImg != null) {
        c.drawImage(_smudgeOrigImg!, Offset.zero, Paint());
        c.save();
        c.clipPath(_selectionClipPath!);
        c.drawImageRect(decoded, src, dst, Paint()..filterQuality = FilterQuality.medium);
        c.restore();
      } else {
        c.drawImageRect(decoded, src, dst, Paint()..filterQuality = FilterQuality.medium);
      }
      decoded.dispose();
      final pic = rec.endRecording();
      final updated = await pic.toImage(w, h);
      pic.dispose();
      if (!mounted) {
        updated.dispose();
        return;
      }
      setState(() {
        _layers[_activeLayerIdx] = _activeLayer.copyMeta()..image = updated;
      });
    } finally {
      _smudgeUpdating = false;
    }
  }

  Future<bool> _prepareLiquifySnapshot(Offset startPt) async {
    final img = _activeLayer.image;
    if (img == null) return false;
    final raster = await RasterOps.rasterizeForAnalysis(img, maxSide: 1024);
    if (!mounted) return false;
    _liquifyRgba = Uint8List.fromList(raster.rgba);
    _liquifyOrigImg = img;
    _liquifyW = raster.width;
    _liquifyH = raster.height;
    _liquifyPrevPt = startPt;
    _liquifyDirty = false;
    return true;
  }

  void _liquifyStepTo(Offset nextPt) {
    final rgba = _liquifyRgba;
    final prev = _liquifyPrevPt;
    if (rgba == null || prev == null || _liquifyW <= 0 || _liquifyH <= 0) return;

    final sx = _liquifyW / _canvasSize.width;
    final sy = _liquifyH / _canvasSize.height;
    final cx = nextPt.dx * sx;
    final cy = nextPt.dy * sy;
    final dx = (nextPt.dx - prev.dx) * sx;
    final dy = (nextPt.dy - prev.dy) * sy;
    final radius = math.max(12.0, _brushSize * 1.45 * sx).clamp(12.0, 260.0).toDouble();

    final modeStr = _liquifyMode.name;
    final changed = RasterOps.applyLiquifyStep(
      rgba: rgba,
      width: _liquifyW,
      height: _liquifyH,
      centerX: cx,
      centerY: cy,
      radius: radius,
      deltaX: dx,
      deltaY: dy,
      strength: _liquifyStrength,
      mode: modeStr,
      alphaLock: _activeLayer.alphaLock,
    );
    _liquifyPrevPt = nextPt;
    if (changed) _liquifyDirty = true;
  }

  Future<void> _flushLiquifyImage({required bool force}) async {
    if (!_liquifyDirty || _liquifyRgba == null || _liquifyW <= 0 || _liquifyH <= 0) return;
    if (_liquifyUpdating && !force) return;
    while (_liquifyUpdating && force) {
      await Future<void>.delayed(const Duration(milliseconds: 8));
    }
    if (!_liquifyDirty || _liquifyRgba == null) return;
    _liquifyUpdating = true;
    _liquifyDirty = false;
    try {
      final decoded = await RasterOps.decodeRgbaToImage(
        Uint8List.fromList(_liquifyRgba!),
        _liquifyW,
        _liquifyH,
      );
      if (!mounted) {
        decoded.dispose();
        return;
      }
      final w = _canvasSize.width.round();
      final h = _canvasSize.height.round();
      final rec = ui.PictureRecorder();
      final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
      final src = Rect.fromLTWH(0, 0, decoded.width.toDouble(), decoded.height.toDouble());
      final dst = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
      if (_selectionClipPath != null && _liquifyOrigImg != null) {
        c.drawImage(_liquifyOrigImg!, Offset.zero, Paint());
        c.save();
        c.clipPath(_selectionClipPath!);
        c.drawImageRect(decoded, src, dst, Paint()..filterQuality = FilterQuality.medium);
        c.restore();
      } else {
        c.drawImageRect(decoded, src, dst, Paint()..filterQuality = FilterQuality.medium);
      }
      decoded.dispose();
      final pic = rec.endRecording();
      final updated = await pic.toImage(w, h);
      pic.dispose();
      if (!mounted) {
        updated.dispose();
        return;
      }
      setState(() {
        _layers[_activeLayerIdx] = _activeLayer.copyMeta()..image = updated;
      });
    } finally {
      _liquifyUpdating = false;
    }
  }

  Future<void> _commitGradientFill(Offset start, Offset end) async {
    if ((end - start).distance < 6) return;
    _pushUndo();
    _recordRecentColor(_brushColor);
    final a = _brushColor.withValues(alpha: _brushOpacity.clamp(0.05, 1.0).toDouble());
    final b = _gradientUseSecondary
        ? _gradientToColor.withValues(alpha: _brushOpacity.clamp(0.05, 1.0).toDouble())
        : _brushColor.withValues(alpha: 0.0);
    final shader = _bucketMode == BucketMode.radialGrad
        ? ui.Gradient.radial(
            start,
            math.max(12.0, (end - start).distance),
            [a, b],
          )
        : ui.Gradient.linear(start, end, [a, b]);
    await _commitPathToActiveLayer(
      Path()..addRect(Offset.zero & _canvasSize),
      Paint()
        ..shader = shader
        ..style = PaintingStyle.fill,
    );
  }

  void _invertActiveSelection() {
    if (_selectionMask != null && _selMaskW > 0 && _selMaskH > 0) {
      final inv = Uint8List(_selectionMask!.length);
      for (var i = 0; i < inv.length; i++) {
        inv[i] = _selectionMask![i] == 1 ? 0 : 1;
      }
      final sx = _canvasSize.width / _selMaskW;
      final sy = _canvasSize.height / _selMaskH;
      setState(() {
        _selectionMask = inv;
        _selectionDisplayPath = RasterOps.maskToBoundaryPath(
          mask: inv,
          maskWidth: _selMaskW,
          maskHeight: _selMaskH,
          scaleX: sx,
          scaleY: sy,
        );
        _selectionClipPath = RasterOps.maskToFillPath(
          mask: inv,
          maskWidth: _selMaskW,
          maskHeight: _selMaskH,
          scaleX: sx,
          scaleY: sy,
        );
      });
    } else if (_selectionClipPath != null) {
      final full = Path()..addRect(Offset.zero & _canvasSize);
      try {
        final invPath = Path.combine(PathOperation.difference, full, _selectionClipPath!);
        setState(() {
          _selectionDisplayPath = invPath;
          _selectionClipPath = invPath;
        });
      } catch (_) {}
    }
  }

  Future<void> _fillActiveSelection() async {
    final clip = _selectionClipPath;
    if (clip == null) return;
    _pushUndo();
    _recordRecentColor(_brushColor);
    final w = _canvasSize.width.round();
    final h = _canvasSize.height.round();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    if (_activeLayer.image != null) {
      c.drawImage(_activeLayer.image!, Offset.zero, Paint());
    }
    c.save();
    c.clipPath(clip);
    c.drawRect(
      Offset.zero & _canvasSize,
      Paint()
        ..color = _brushColor.withValues(alpha: _brushOpacity.clamp(0.05, 1.0).toDouble())
        ..blendMode = _activeLayer.alphaLock ? ui.BlendMode.srcATop : ui.BlendMode.srcOver,
    );
    c.restore();
    final pic = rec.endRecording();
    final out = await pic.toImage(w, h);
    pic.dispose();
    if (!mounted) return;
    setState(() {
      _layers[_activeLayerIdx] = _activeLayer.copyMeta()..image = out;
    });
  }

  Future<void> _clearInsideSelection() async {
    final clip = _selectionClipPath;
    if (clip == null || _activeLayer.image == null) return;
    _pushUndo();
    final w = _canvasSize.width.round();
    final h = _canvasSize.height.round();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    c.drawImage(_activeLayer.image!, Offset.zero, Paint());
    c.save();
    c.clipPath(clip);
    c.drawRect(Offset.zero & _canvasSize, Paint()..blendMode = ui.BlendMode.clear);
    c.restore();
    final pic = rec.endRecording();
    final out = await pic.toImage(w, h);
    pic.dispose();
    if (!mounted) return;
    setState(() {
      _layers[_activeLayerIdx] = _activeLayer.copyMeta()..image = out;
    });
  }

  Future<void> _startEyedropperAt(Offset pt) async {
    final flat = await _flattenCanvas(includeBg: true);
    final raster = await RasterOps.rasterizeForAnalysis(flat, maxSide: 640);
    flat.dispose();
    if (!mounted) return;
    _eyedropperRgba = raster.rgba;
    _eyedropperW = raster.width;
    _eyedropperH = raster.height;
    _eyedropperPrevColor = _brushColor;
    _eyedropperActive = true;
    _updateEyedropperAt(pt);
  }

  void _updateEyedropperAt(Offset pt) {
    final rgba = _eyedropperRgba;
    if (rgba == null || _eyedropperW <= 0 || _eyedropperH <= 0) return;
    final x = ((pt.dx / _canvasSize.width) * _eyedropperW)
        .floor()
        .clamp(0, _eyedropperW - 1)
        .toInt();
    final y = ((pt.dy / _canvasSize.height) * _eyedropperH)
        .floor()
        .clamp(0, _eyedropperH - 1)
        .toInt();
    final idx = (y * _eyedropperW + x) * 4;
    final c = Color.fromARGB(rgba[idx + 3], rgba[idx], rgba[idx + 1], rgba[idx + 2]);
    setState(() {
      _eyedropperPos = pt;
      _eyedropperColor = c;
    });
  }

  void _finishEyedropper() {
    final sampled = _eyedropperColor;
    setState(() {
      if (sampled != null) {
        _brushColor = sampled;
        _recordRecentColor(sampled);
      }
      _eyedropperPos = null;
      _eyedropperColor = null;
      _eyedropperPrevColor = null;
      _eyedropperRgba = null;
      _eyedropperW = 0;
      _eyedropperH = 0;
      _eyedropperActive = false;
      _activeTool = StudioTool.brush;
    });
  }

  String _colorHex(Color c) {
    final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0').toUpperCase();
    final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0').toUpperCase();
    final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0').toUpperCase();
    return '#$r$g$b';
  }

  Future<void> _applyFilterPreview() async {
    if (!_guardUnlocked()) return;
    final layer = _activeLayer;
    if (layer.image == null) return;
    _pushUndo();
    final w = _canvasSize.width.round();
    final h = _canvasSize.height.round();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    final sat = _filters.grayscale ? 0.0 : _filters.saturation;
    final con = _filters.contrast;
    final bri = _filters.brightness * 2.55;
    final inv = _filters.invert ? -1.0 : 1.0;
    final invOffset = _filters.invert ? 255.0 : 0.0;

    final rw = 0.2126 * (1 - sat);
    final gw = 0.7152 * (1 - sat);
    final bw = 0.0722 * (1 - sat);

    // Build orthonormal Rec.709 hue rotation around luminance axis (1, 1, 1).
    final rad = _filters.hueShift * math.pi / 180.0;
    final cosA = math.cos(rad);
    final sinA = math.sin(rad);
    const lR = 0.2126;
    const lG = 0.7152;
    const lB = 0.0722;
    final h00 = lR + cosA * (1 - lR) + sinA * (-lR);
    final h01 = lG + cosA * (-lG) + sinA * (-lG);
    final h02 = lB + cosA * (-lB) + sinA * (1 - lB);
    final h10 = lR + cosA * (-lR) + sinA * 0.143;
    final h11 = lG + cosA * (1 - lG) + sinA * 0.140;
    final h12 = lB + cosA * (-lB) + sinA * (-0.283);
    final h20 = lR + cosA * (-lR) + sinA * (-(1 - lR));
    final h21 = lG + cosA * (-lG) + sinA * lG;
    final h22 = lB + cosA * (1 - lB) + sinA * lB;

    // Multiply hue rotation * saturation/contrast/invert matrix.
    final s00 = (rw + sat) * con * inv;
    final s01 = gw * con * inv;
    final s02 = bw * con * inv;
    final s10 = rw * con * inv;
    final s11 = (gw + sat) * con * inv;
    final s12 = bw * con * inv;
    final s20 = rw * con * inv;
    final s21 = gw * con * inv;
    final s22 = (bw + sat) * con * inv;

    final matrix = <double>[
      h00 * s00 + h01 * s10 + h02 * s20, h00 * s01 + h01 * s11 + h02 * s21, h00 * s02 + h01 * s12 + h02 * s22, 0, bri + invOffset,
      h10 * s00 + h11 * s10 + h12 * s20, h10 * s01 + h11 * s11 + h12 * s21, h10 * s02 + h11 * s12 + h12 * s22, 0, bri + invOffset,
      h20 * s00 + h21 * s10 + h22 * s20, h20 * s01 + h21 * s11 + h22 * s21, h20 * s02 + h21 * s12 + h22 * s22, 0, bri + invOffset,
      0, 0, 0, 1, 0,
    ];

    final paint = Paint()..colorFilter = ColorFilter.matrix(matrix);
    if (_filters.blur > 0.2) {
      paint.imageFilter = ui.ImageFilter.blur(sigmaX: _filters.blur, sigmaY: _filters.blur);
    }
    c.drawImage(layer.image!, Offset.zero, paint);
    final pic = rec.endRecording();
    var out = await pic.toImage(w, h);
    pic.dispose();

    // Optional perceptual Gradient Map pass in background Isolate.
    if (_filters.gradientMapId != 'none') {
      final preset = kGradientMapPresets.firstWhere(
        (p) => p.id == _filters.gradientMapId,
        orElse: () => kGradientMapPresets.first,
      );
      if (preset.stops.length >= 2) {
        final raster = await RasterOps.rasterizeForAnalysis(out, maxSide: 2048);
        final mapped = await RasterOps.applyGradientMapAsync(
          rgba: raster.rgba,
          stopsArgb: preset.stops,
          strength: _filters.gradientMapStrength,
        );
        final mappedImg = await RasterOps.decodeRgbaToImage(mapped, raster.width, raster.height);
        out.dispose();
        if (raster.width == w && raster.height == h) {
          out = mappedImg;
        } else {
          final r2 = ui.PictureRecorder();
          final c2 = ui.Canvas(r2, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
          c2.drawImageRect(
            mappedImg,
            Rect.fromLTWH(0, 0, mappedImg.width.toDouble(), mappedImg.height.toDouble()),
            Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
            Paint()..filterQuality = FilterQuality.medium,
          );
          mappedImg.dispose();
          final p2 = r2.endRecording();
          out = await p2.toImage(w, h);
          p2.dispose();
        }
      }
    }

    if (!mounted) {
      out.dispose();
      return;
    }
    setState(() {
      _layers[_activeLayerIdx] = layer.copyMeta()..image = out;
    });
  }

  Future<void> _stampPendingText() async {
    final overlay = _pendingText;
    if (overlay == null || overlay.text.trim().isEmpty) {
      setState(() => _pendingText = null);
      return;
    }
    _pushUndo();
    final w = _canvasSize.width.round();
    final h = _canvasSize.height.round();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    if (_activeLayer.image != null) {
      c.drawImage(_activeLayer.image!, Offset.zero, Paint());
    }
    if (_selectionClipPath != null) {
      c.save();
      c.clipPath(_selectionClipPath!);
    }
    final textStyle = BrushlyFonts.resolveTextStyle(
      fontFamily: overlay.fontFamily,
      isGoogleFont: overlay.isGoogleFont,
      color: overlay.color,
      fontSize: overlay.fontSize,
      bold: overlay.bold,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: overlay.text,
        style: textStyle,
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: w * 0.96);
    c.save();
    c.translate(overlay.position.dx, overlay.position.dy);
    c.rotate(overlay.rotation);
    tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
    c.restore();
    if (_selectionClipPath != null) c.restore();
    final pic = rec.endRecording();
    final out = await pic.toImage(w, h);
    pic.dispose();
    if (!mounted) return;
    setState(() {
      _layers[_activeLayerIdx] = _activeLayer.copyMeta()..image = out;
      _pendingText = null;
    });
  }

  Future<void> _stampFrameDivider(int rows, int cols, double gutter, double border) async {
    if (!_guardUnlocked()) return;
    _pushUndo();
    final w = _canvasSize.width;
    final h = _canvasSize.height;
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Offset.zero & _canvasSize);
    if (_activeLayer.image != null) {
      c.drawImage(_activeLayer.image!, Offset.zero, Paint());
    }
    final p = Paint()
      ..color = _brushColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = border;
    final cellW = (w - gutter * (cols + 1)) / cols;
    final cellH = (h - gutter * (rows + 1)) / rows;
    for (var r = 0; r < rows; r++) {
      for (var col = 0; col < cols; col++) {
        c.drawRect(
          Rect.fromLTWH(
            gutter + col * (cellW + gutter),
            gutter + r * (cellH + gutter),
            cellW,
            cellH,
          ),
          p,
        );
      }
    }
    final pic = rec.endRecording();
    final out = await pic.toImage(w.round(), h.round());
    pic.dispose();
    setState(() {
      _layers[_activeLayerIdx] = _activeLayer.copyMeta()..image = out;
    });
  }

  Future<void> _stampMaterial(MaterialPattern pat) async {
    _pushUndo();
    final w = _canvasSize.width.round();
    final h = _canvasSize.height.round();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    if (_activeLayer.image != null) {
      c.drawImage(_activeLayer.image!, Offset.zero, Paint());
    }
    MaterialPatternPainter(pattern: pat, tileSize: 48).paint(c, Size(w.toDouble(), h.toDouble()));
    final pic = rec.endRecording();
    final out = await pic.toImage(w, h);
    pic.dispose();
    setState(() {
      _recentMaterials.remove(pat.id);
      _recentMaterials.insert(0, pat.id);
      _layers[_activeLayerIdx] = _activeLayer.copyMeta()..image = out;
    });
  }

  Future<void> _importImageAsLayer() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    _pushUndo();
    setState(() {
      _layers.add(StudioLayer(
        id: 'layer_${DateTime.now().millisecondsSinceEpoch}',
        name: 'Image Layer',
        image: frame.image,
      ));
      _activeLayerIdx = _layers.length - 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stageColor = widget.darkMode ? BrushlyTheme.darkStage : BrushlyTheme.lightStage;
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height && size.width >= 560;

    return Scaffold(
      backgroundColor: stageColor,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : isLandscape
                ? _buildLandscapeStudio(scheme)
                : _buildPortraitStudio(scheme),
      ),
    );
  }

  Widget _buildCanvasStage() {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onDoubleTap: _animateFitToScreen,
      child: InteractiveViewer(
        transformationController: _viewCtrl,
        minScale: 0.2,
        maxScale: 10,
        panEnabled: _twoFingerNav,
        scaleEnabled: _twoFingerNav,
        boundaryMargin: const EdgeInsets.all(500),
        child: Center(
          child: FittedBox(
            fit: BoxFit.contain,
            child: Transform.flip(
              flipX: _mirrorView,
              child: Listener(
                onPointerDown: (e) {
                  setState(() => _activePointers.add(e.pointer));
                  final isStylus = e.kind == ui.PointerDeviceKind.stylus ||
                      e.kind == ui.PointerDeviceKind.invertedStylus;
                  if (isStylus) {
                    _stylusActive = true;
                    final span = e.pressureMax - e.pressureMin;
                    _liveStylusPressure = span > 0.001
                        ? ((e.pressure - e.pressureMin) / span).clamp(0.05, 1.0).toDouble()
                        : 1.0;
                    _liveStylusTilt = e.tilt.clamp(0.0, 1.4).toDouble();
                  } else if (_activePointers.length == 1) {
                    _stylusActive = false;
                    _liveStylusPressure = 1.0;
                    _liveStylusTilt = 0.0;
                  }
                  final count = _activePointers.length;
                  if (count > _twoFingerPeakCount) _twoFingerPeakCount = count;
                  if (count == 1) {
                    _twoFingerPeakCount = 1;
                    _twoFingerMoved = false;
                    _twoFingerStarts.clear();
                    _twoFingerStarts[e.pointer] = e.position;
                  } else {
                    _twoFingerStarts[e.pointer] = e.position;
                  }
                },
                onPointerMove: (e) {
                  final isStylus = e.kind == ui.PointerDeviceKind.stylus ||
                      e.kind == ui.PointerDeviceKind.invertedStylus;
                  if (isStylus) {
                    _stylusActive = true;
                    final span = e.pressureMax - e.pressureMin;
                    _liveStylusPressure = span > 0.001
                        ? ((e.pressure - e.pressureMin) / span).clamp(0.05, 1.0).toDouble()
                        : 1.0;
                    _liveStylusTilt = e.tilt.clamp(0.0, 1.4).toDouble();
                  }
                  final start = _twoFingerStarts[e.pointer];
                  if (start != null && (e.position - start).distance > 18) {
                    _twoFingerMoved = true;
                  }
                },
                onPointerUp: (e) {
                  setState(() => _activePointers.remove(e.pointer));
                  _twoFingerStarts.remove(e.pointer);
                  if (_activePointers.isEmpty && !_twoFingerMoved) {
                    if (_twoFingerPeakCount == 3) {
                      _twoFingerUndoTimer?.cancel();
                      if (_redoStack.isNotEmpty) {
                        _redo();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Redo'),
                              duration: Duration(milliseconds: 650),
                            ),
                          );
                        }
                      }
                    } else if (_twoFingerPeakCount == 2) {
                      final now = DateTime.now().millisecondsSinceEpoch;
                      if (now - _lastTwoFingerTapMs < 320) {
                        _twoFingerUndoTimer?.cancel();
                        _lastTwoFingerTapMs = 0;
                        _animateFitToScreen();
                      } else {
                        _lastTwoFingerTapMs = now;
                        _twoFingerUndoTimer?.cancel();
                        _twoFingerUndoTimer = Timer(const Duration(milliseconds: 260), () {
                          if (mounted && _undoStack.isNotEmpty) {
                            _undo();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Undo'),
                                duration: Duration(milliseconds: 650),
                              ),
                            );
                          }
                        });
                      }
                    }
                    _twoFingerPeakCount = 0;
                  }
                },
                onPointerCancel: (e) {
                  setState(() => _activePointers.remove(e.pointer));
                  _twoFingerStarts.remove(e.pointer);
                  if (_activePointers.isEmpty) _twoFingerPeakCount = 0;
                },
                child: GestureDetector(
                  onTapDown: _twoFingerNav ? null : _onCanvasTapDown,
                  onTapUp: _twoFingerNav ? null : _onCanvasTapUp,
                  onTapCancel: _twoFingerNav ? null : _onCanvasTapCancel,
                  onPanStart: _twoFingerNav ? null : _onCanvasPanStart,
                  onPanUpdate: _twoFingerNav ? null : _onCanvasPanUpdate,
                  onPanEnd: _twoFingerNav ? null : _onCanvasPanEnd,
                  child: Container(
                    width: _canvasSize.width,
                    height: _canvasSize.height,
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.14),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: CustomPaint(
                              size: _canvasSize,
                              painter: StudioCanvasPainter(
                                canvasSize: _canvasSize,
                                layers: _layers,
                                bgMode: _bgMode,
                                zoomDisplay: _zoomDisplay,
                                grid: _grid,
                                manga: _manga,
                                rulerMode: _rulerMode,
                                rulerColor: _rulerColor,
                                symmetryMode: _symmetryMode,
                                symmetryColor: _symmetryColor,
                                radialDivisions: _radialDivisions,
                                straightAngleRad: _straightAngleRad,
                                selectionPath: _selectionDisplayPath,
                                marchingPhase: _marchingPhase,
                                eyedropperPos: _eyedropperPos,
                                eyedropperColor: _eyedropperColor,
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                size: _canvasSize,
                                painter: _ActiveStrokePainter(
                                  repaint: _previewTick,
                                  pathProvider: () => _previewPath,
                                  paintProvider: _buildActivePaint,
                                  customPaintFn: _dabBrushApplies
                                      ? (canvas) => _paintDabStrokeWithSymmetry(
                                            canvas,
                                            _currentStroke,
                                            _currentStrokeTimes,
                                          )
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_activeTool == StudioTool.bucket &&
                            _gradStart != null &&
                            _gradEnd != null)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _GradientHandlePainter(
                                  start: _gradStart!,
                                  end: _gradEnd!,
                                  colorA: _brushColor,
                                  colorB: _gradientUseSecondary
                                      ? _gradientToColor
                                      : _brushColor.withValues(alpha: 0),
                                ),
                              ),
                            ),
                          ),
                        if (_activeTool == StudioTool.liquify && _liquifyCursorPt != null)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _LiquifyCursorPainter(
                                  center: _liquifyCursorPt!,
                                  radius: math.max(18.0, _brushSize * 1.45),
                                ),
                              ),
                            ),
                          ),
                        if (_activeTool == StudioTool.transform) _buildTransformCanvasOverlay(),
                        if (_pendingText != null) _buildPendingTextCanvasOverlay(_pendingText!),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRefWindowOverlay(ColorScheme scheme) {
    return Positioned(
      left: _refPos.dx,
      top: _refPos.dy,
      child: GestureDetector(
        onPanUpdate: (d) => setState(() => _refPos += d.delta),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(16),
          color: scheme.surfaceContainerLowest,
          child: SizedBox(
            width: 140,
            height: 170,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      const Text('Ref', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      InkWell(
                        onTap: () async {
                          final p = await ImagePicker().pickImage(source: ImageSource.gallery);
                          if (p != null) {
                            final codec = await ui.instantiateImageCodec(await p.readAsBytes());
                            final f = await codec.getNextFrame();
                            setState(() => _refImage = f.image);
                          }
                        },
                        child: const Icon(Icons.photo_outlined, size: 18),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => setState(() => _showRefWindow = false),
                        child: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: _refImage != null
                        ? RawImage(image: _refImage, fit: BoxFit.contain)
                        : Center(
                            child: Text(
                              'Tap photo icon',
                              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionDoneChip() {
    return BrushlyTip(
      title: 'Done Selecting',
      description: 'Exits ${_activeTool.label} and returns to Brush while keeping your selected area active.',
      preferBelow: true,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          elevation: 4,
        ),
        onPressed: () {
          final hadSelection = _selectionDisplayPath != null;
          _setActiveTool(StudioTool.brush, announce: false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                hadSelection
                    ? 'Selection ready — drawing stays inside the selected area.'
                    : 'Exited selection tool.',
              ),
              duration: const Duration(milliseconds: 1400),
            ),
          );
        },
        icon: const Icon(Icons.check, size: 18),
        label: const Text('Done', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _buildSelectionActionsPill(ColorScheme scheme) {
    return Material(
      color: scheme.surface.withValues(alpha: 0.94),
      elevation: 3,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Invert Selection',
              icon: const Icon(Icons.invert_colors_on, size: 18),
              onPressed: _invertActiveSelection,
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Fill Selection',
              icon: const Icon(Icons.format_color_fill, size: 18),
              onPressed: _fillActiveSelection,
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Clear Inside',
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              onPressed: _clearInsideSelection,
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Deselect',
              icon: const Icon(Icons.close, size: 18),
              onPressed: _clearSelection,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMirrorBadge(ColorScheme scheme) {
    return Material(
      color: scheme.tertiaryContainer.withValues(alpha: 0.95),
      elevation: 2,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => _mirrorView = false),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.flip, size: 14, color: scheme.onTertiaryContainer),
              const SizedBox(width: 4),
              Text(
                'Mirrored',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: scheme.onTertiaryContainer,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPrimaryTopBarActions(ColorScheme scheme, {required bool vertical}) {
    final density = VisualDensity.compact;
    return [
      BrushlyTip(
        title: 'Undo',
        description: 'Reverts your last action (shortcut: two-finger tap).',
        preferBelow: !vertical,
        child: IconButton(
          visualDensity: density,
          icon: const Icon(Icons.undo, size: 21),
          onPressed: _undoStack.isEmpty ? null : _undo,
        ),
      ),
      BrushlyTip(
        title: 'Redo',
        description: 'Restores the last undone action (shortcut: three-finger tap).',
        preferBelow: !vertical,
        child: IconButton(
          visualDensity: density,
          icon: const Icon(Icons.redo, size: 21),
          onPressed: _redoStack.isEmpty ? null : _redo,
        ),
      ),
      BrushlyTip(
        title: 'View & Grid Settings',
        description: 'Toggle Grid, Mirror View, Manga Guides, Reference Window, Smooth Edges, and Dark/Light UI.',
        preferBelow: !vertical,
        child: IconButton(
          visualDensity: density,
          icon: Icon(Icons.tune, size: 21, color: _mirrorView ? scheme.primary : null),
          onPressed: _openViewSettings,
        ),
      ),
      BrushlyTip(
        title: 'Selection Menu',
        description: 'Select All, Invert, Fill, Clear Inside, Remove Selection, or Clear Layer.',
        preferBelow: !vertical,
        child: IconButton(
          visualDensity: density,
          icon: Icon(
            Icons.select_all,
            size: 21,
            color: _selectionDisplayPath != null ? scheme.primary : null,
          ),
          onPressed: _openSelectionMenu,
        ),
      ),
      BrushlyTip(
        title: 'Stabilizer & Smooth Edges',
        description: 'Smooths shaky strokes and lets you toggle anti-aliased Smooth Edges and fade taper.',
        preferBelow: !vertical,
        child: IconButton(
          visualDensity: density,
          icon: const Icon(Icons.gesture, size: 21),
          onPressed: _openStabilizerSheet,
        ),
      ),
      BrushlyTip(
        title: 'Shape Tool',
        description: 'Pick from 26 template shapes (lines, polygons, stars, hearts, clouds, manga bursts).',
        preferBelow: !vertical,
        child: IconButton(
          visualDensity: density,
          icon: Icon(
            Icons.category_outlined,
            size: 21,
            color: _shapeMode != ShapeToolMode.off ? scheme.primary : null,
          ),
          onPressed: _openShapeSheet,
        ),
      ),
      BrushlyTip(
        title: 'Ruler & Symmetry',
        description: 'Snap strokes to straight, circle, or radial rulers, or draw mirrored kaleidoscope art.',
        preferBelow: !vertical,
        child: IconButton(
          visualDensity: density,
          icon: Icon(
            Icons.straighten,
            size: 21,
            color: (_rulerMode != RulerMode.off || _symmetryMode != SymmetryMode.off)
                ? scheme.primary
                : null,
          ),
          onPressed: _openRulerSheet,
        ),
      ),
      BrushlyTip(
        title: 'Export Artwork',
        description: 'Choose PNG, Transparent PNG, or JPEG with quality control and save to Android Photos.',
        preferBelow: !vertical,
        child: IconButton(
          visualDensity: density,
          icon: const Icon(Icons.save_alt, size: 21),
          onPressed: _openExportSheet,
        ),
      ),
      BrushlyTip(
        title: 'Materials & Textures',
        description: 'Stamp royalty-free patterns or import your own custom image onto the canvas.',
        preferBelow: !vertical,
        child: IconButton(
          visualDensity: density,
          icon: const Icon(Icons.texture, size: 21),
          onPressed: _openMaterialsSheet,
        ),
      ),
    ];
  }

  Widget _buildLandscapeStudio(ColorScheme scheme) {
    final hasSelectionBar = _selectionDisplayPath != null &&
        _activeTool != StudioTool.lasso &&
        _activeTool != StudioTool.magicWand &&
        _pendingText == null;

    return Row(
      children: [
        // LEFT VERTICAL TOOL RAIL
        if (!_uiCollapsed)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 4, 6),
            child: Material(
              color: scheme.surface.withValues(alpha: 0.96),
              elevation: 3,
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                width: 48,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: BrushlyTip(
                        title: 'Save & Back',
                        description: 'Saves your progress and returns to Canvases.',
                        child: IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.arrow_back, size: 20),
                          onPressed: _saving ? null : _saveAndExit,
                        ),
                      ),
                    ),
                    const Divider(height: 6, indent: 8, endIndent: 8),
                    Expanded(
                      child: Scrollbar(
                        controller: _leftRailScrollCtrl,
                        thumbVisibility: true,
                        thickness: 2.5,
                        radius: const Radius.circular(4),
                        child: SingleChildScrollView(
                          controller: _leftRailScrollCtrl,
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _buildPrimaryTopBarActions(scheme, vertical: true),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // CENTER EXCLUSIVE DRAWING STAGE (maximum space!)
        Expanded(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(child: _buildCanvasStage()),
              if (_showRefWindow) _buildRefWindowOverlay(scheme),
              if (_activeTool == StudioTool.lasso || _activeTool == StudioTool.magicWand)
                Positioned(top: 8, left: 8, child: _buildSelectionDoneChip())
              else if (_mirrorView)
                Positioned(top: 8, left: 8, child: _buildMirrorBadge(scheme)),
              if (hasSelectionBar)
                Positioned(
                  top: 8,
                  right: 8,
                  child: _buildSelectionActionsPill(scheme),
                ),
              if (_eyedropperActive && _eyedropperColor != null && _eyedropperPos != null)
                Positioned(
                  top: 12,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(child: Center(child: _buildEyedropperLoupe())),
                ),
              if (_pendingText != null ||
                  _activeTool == StudioTool.transform ||
                  (_activeTool == StudioTool.magicWand && !_uiCollapsed) ||
                  (_activeTool == StudioTool.bucket && !_uiCollapsed) ||
                  (_activeTool == StudioTool.liquify && !_uiCollapsed))
                Positioned(
                  bottom: 8,
                  left: 8,
                  right: 8,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: _pendingText != null
                          ? _buildPendingTextToolbar(_pendingText!)
                          : _activeTool == StudioTool.transform
                              ? _buildTransformBar()
                              : _activeTool == StudioTool.magicWand
                                  ? _buildMagicWandBar()
                                  : _activeTool == StudioTool.liquify
                                      ? _buildLiquifyBar()
                                      : _buildBucketBar(),
                    ),
                  ),
                ),
              if (_uiCollapsed)
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: FloatingActionButton.small(
                    tooltip: 'Show Toolbars',
                    onPressed: () => setState(() => _uiCollapsed = false),
                    child: const Icon(Icons.menu_open),
                  ),
                ),
            ],
          ),
        ),

        // OPTIONAL SLIM VERTICAL SLIDERS DRAWER (next to right rail)
        if (!_uiCollapsed && _showLandscapeSliders && _pendingText == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
            child: Material(
              color: scheme.surface.withValues(alpha: 0.96),
              elevation: 3,
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                width: _isEraserMode ? 42 : 76,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              '${_activeStrokeSize.round()}',
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                            ),
                            Expanded(
                              child: RotatedBox(
                                quarterTurns: 3,
                                child: Slider(
                                  value: _activeStrokeSize.clamp(1.0, 200.0).toDouble(),
                                  min: 1,
                                  max: 200,
                                  onChanged: (v) => setState(() => _activeStrokeSize = v),
                                ),
                              ),
                            ),
                            Text(
                              _isEraserMode ? 'E' : 'Sz',
                              style: TextStyle(
                                fontSize: 10,
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!_isEraserMode)
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                '${(_brushOpacity * 100).round()}',
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                              ),
                              Expanded(
                                child: RotatedBox(
                                  quarterTurns: 3,
                                  child: Slider(
                                    value: _brushOpacity.clamp(0.05, 1.0).toDouble(),
                                    min: 0.05,
                                    max: 1.0,
                                    onChanged: (v) => setState(() => _brushOpacity = v),
                                  ),
                                ),
                              ),
                              Text(
                                'Op',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),

        // RIGHT VERTICAL BRUSH & LAYER RAIL
        if (!_uiCollapsed)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 6, 6),
            child: Material(
              color: scheme.surface.withValues(alpha: 0.96),
              elevation: 3,
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                width: 48,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    BrushlyTip(
                      title: 'Quick Swap Brush / Eraser',
                      description: 'Instantly toggles between Brush and Eraser.',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          _activeTool == StudioTool.eraser ? Icons.cleaning_services : Icons.swap_horiz,
                          size: 20,
                        ),
                        onPressed: () => setState(() {
                          _activeTool = _activeTool == StudioTool.eraser
                              ? StudioTool.brush
                              : StudioTool.eraser;
                        }),
                      ),
                    ),
                    BrushlyTip(
                      title: 'Tool Picker (${_activeTool.label})',
                      description: _toolDescription(_activeTool),
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(_toolIcon(_activeTool), color: scheme.primary, size: 21),
                        onPressed: _openToolPicker,
                      ),
                    ),
                    BrushlyTip(
                      title: 'Brush Library',
                      description: 'Browse, customize, and duplicate brushes.',
                      child: InkWell(
                        onTap: _openBrushLibrary,
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: scheme.outline),
                            color: scheme.surfaceContainerLowest,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${_activeStrokeSize.round()}',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                    BrushlyTip(
                      title: 'Color Picker',
                      description: 'Choose your color or pick from Recent colors.',
                      child: InkWell(
                        onTap: _openColorPicker,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: _brushColor,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: scheme.outline),
                          ),
                        ),
                      ),
                    ),
                    BrushlyTip(
                      title: 'Size & Opacity Sliders',
                      description: 'Shows or hides the slim vertical Size & Opacity slider strip.',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.linear_scale,
                          size: 20,
                          color: _showLandscapeSliders ? scheme.primary : null,
                        ),
                        onPressed: () => setState(() => _showLandscapeSliders = !_showLandscapeSliders),
                      ),
                    ),
                    BrushlyTip(
                      title: 'Layers (${_layers.length})',
                      description: 'Add, reorder, blend, mask, flip, or change opacity of layers.',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Badge(
                          label: Text('${_layers.length}'),
                          child: const Icon(Icons.layers_outlined, size: 20),
                        ),
                        onPressed: _openLayersSheet,
                      ),
                    ),
                    BrushlyTip(
                      title: 'Hide Toolbars',
                      description: 'Collapses side rails for full-screen drawing.',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.fullscreen, size: 20),
                        onPressed: () => setState(() => _uiCollapsed = true),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPortraitStudio(ColorScheme scheme) {
    final hasSelectionBar = _selectionDisplayPath != null &&
        _activeTool != StudioTool.lasso &&
        _activeTool != StudioTool.magicWand &&
        _pendingText == null;

    return Stack(
      children: [
        Positioned.fill(child: _buildCanvasStage()),

        if (_showRefWindow) _buildRefWindowOverlay(scheme),

        // Top Bar with Export before Materials & visible horizontal scrollbar inside
        if (!_uiCollapsed)
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: Material(
              color: scheme.surface.withValues(alpha: 0.94),
              elevation: 2,
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Scrollbar(
                  controller: _topBarScrollCtrl,
                  thumbVisibility: true,
                  thickness: 3,
                  radius: const Radius.circular(4),
                  child: SingleChildScrollView(
                    controller: _topBarScrollCtrl,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(6, 2, 6, 4),
                    child: Row(
                      children: _buildPrimaryTopBarActions(scheme, vertical: false),
                    ),
                  ),
                ),
              ),
            ),
          ),

        // Upper-left Done button (Lasso / Magic Wand) or Mirrored badge
        if (_activeTool == StudioTool.lasso || _activeTool == StudioTool.magicWand)
          Positioned(
            top: _uiCollapsed ? 12 : 66,
            left: 10,
            child: _buildSelectionDoneChip(),
          )
        else if (_mirrorView)
          Positioned(
            top: _uiCollapsed ? 12 : 66,
            left: 10,
            child: _buildMirrorBadge(scheme),
          ),

        // Upper-right compact Selection Actions bar (only when a selection exists)
        if (hasSelectionBar)
          Positioned(
            top: _uiCollapsed ? 12 : 66,
            right: 10,
            child: _buildSelectionActionsPill(scheme),
          ),

        // Eyedropper Live Zoomed Loupe Preview
        if (_eyedropperActive && _eyedropperColor != null && _eyedropperPos != null)
          Positioned(
            top: 66,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(child: _buildEyedropperLoupe()),
            ),
          ),

        // Bottom Sliders & Dock
        Positioned(
          bottom: 8,
          left: 8,
          right: 8,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_pendingText != null) ...[
                _buildPendingTextToolbar(_pendingText!),
                const SizedBox(height: 6),
              ] else if (_activeTool == StudioTool.transform) ...[
                _buildTransformBar(),
                const SizedBox(height: 6),
              ] else if (_activeTool == StudioTool.magicWand && !_uiCollapsed) ...[
                _buildMagicWandBar(),
                const SizedBox(height: 6),
              ] else if (_activeTool == StudioTool.bucket && !_uiCollapsed) ...[
                _buildBucketBar(),
                const SizedBox(height: 6),
              ] else if (_activeTool == StudioTool.liquify && !_uiCollapsed) ...[
                _buildLiquifyBar(),
                const SizedBox(height: 6),
              ],
              if (!_uiCollapsed && _pendingText == null) ...[
                Material(
                  color: scheme.surface.withValues(alpha: 0.94),
                  elevation: 2,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            BrushlyTip(
                              title: _isEraserMode ? 'Eraser Size' : 'Brush Size',
                              description: _isEraserMode
                                  ? 'Independent eraser width in pixels (does not change brush size).'
                                  : 'Independent stroke width in pixels for Brush, Smudge, and Blur.',
                              child: SizedBox(
                                width: 44,
                                child: Text(
                                  '${_activeStrokeSize.round()}px',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                            BrushlyTip(
                              title: _isEraserMode ? 'Smaller Eraser' : 'Smaller Brush',
                              description: _isEraserMode
                                  ? 'Decreases eraser size by 2px.'
                                  : 'Decreases brush size by 2px.',
                              child: IconButton(
                                iconSize: 18,
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: () => setState(
                                    () => _activeStrokeSize = (_activeStrokeSize - 2).clamp(1.0, 200.0).toDouble()),
                              ),
                            ),
                            Expanded(
                              child: Slider(
                                value: _activeStrokeSize.clamp(1.0, 200.0).toDouble(),
                                min: 1,
                                max: 200,
                                onChanged: (v) => setState(() => _activeStrokeSize = v),
                              ),
                            ),
                            BrushlyTip(
                              title: _isEraserMode ? 'Larger Eraser' : 'Larger Brush',
                              description: _isEraserMode
                                  ? 'Increases eraser size by 2px.'
                                  : 'Increases brush size by 2px.',
                              child: IconButton(
                                iconSize: 18,
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.add_circle_outline),
                                onPressed: () => setState(
                                    () => _activeStrokeSize = (_activeStrokeSize + 2).clamp(1.0, 200.0).toDouble()),
                              ),
                            ),
                          ],
                        ),
                        if (!_isEraserMode)
                          Row(
                            children: [
                              BrushlyTip(
                                title: 'Opacity',
                                description: 'Controls brush opacity, bucket fill alpha, or smudge/blur strength.',
                                child: SizedBox(
                                  width: 44,
                                  child: Text(
                                    '${(_brushOpacity * 100).round()}%',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                              BrushlyTip(
                                title: 'Lower Opacity',
                                description: 'Reduces tool opacity by 5%.',
                                child: IconButton(
                                  iconSize: 18,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.remove_circle_outline),
                                  onPressed: () => setState(
                                      () => _brushOpacity = (_brushOpacity - 0.05).clamp(0.05, 1.0).toDouble()),
                                ),
                              ),
                              Expanded(
                                child: Slider(
                                  value: _brushOpacity.clamp(0.05, 1.0).toDouble(),
                                  min: 0.05,
                                  max: 1,
                                  onChanged: (v) => setState(() => _brushOpacity = v),
                                ),
                              ),
                              BrushlyTip(
                                title: 'Higher Opacity',
                                description: 'Increases tool opacity by 5%.',
                                child: IconButton(
                                  iconSize: 18,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.add_circle_outline),
                                  onPressed: () => setState(
                                      () => _brushOpacity = (_brushOpacity + 0.05).clamp(0.05, 1.0).toDouble()),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Material(
                color: scheme.surface.withValues(alpha: 0.96),
                elevation: 3,
                borderRadius: BorderRadius.circular(24),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      BrushlyTip(
                        title: 'Quick Swap Brush / Eraser',
                        description: 'Instantly toggles between Brush and Eraser.',
                        child: IconButton(
                          icon: Icon(
                            _activeTool == StudioTool.eraser ? Icons.cleaning_services : Icons.swap_horiz,
                          ),
                          onPressed: () => setState(() {
                            _activeTool = _activeTool == StudioTool.eraser
                                ? StudioTool.brush
                                : StudioTool.eraser;
                          }),
                        ),
                      ),
                      BrushlyTip(
                        title: 'Tool Picker (${_activeTool.label})',
                        description: _toolDescription(_activeTool),
                        child: IconButton(
                          icon: Icon(_toolIcon(_activeTool), color: scheme.primary),
                          onPressed: _openToolPicker,
                        ),
                      ),
                      BrushlyTip(
                        title: 'Brush Library',
                        description: 'Browse, customize, and duplicate brushes (tap to open).',
                        child: InkWell(
                          onTap: _openBrushLibrary,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: scheme.outline),
                              color: scheme.surfaceContainerLowest,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '${_activeStrokeSize.round()}',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ),
                      BrushlyTip(
                        title: 'Color Picker',
                        description: 'Choose your drawing color or pick from Recent colors.',
                        child: InkWell(
                          onTap: _openColorPicker,
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: _brushColor,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: scheme.outline),
                            ),
                          ),
                        ),
                      ),
                      BrushlyTip(
                        title: _uiCollapsed ? 'Show Toolbars' : 'Hide Toolbars',
                        description: 'Collapses or expands toolbars for a larger drawing view.',
                        child: IconButton(
                          icon: Icon(_uiCollapsed ? Icons.expand_less : Icons.expand_more),
                          onPressed: () => setState(() => _uiCollapsed = !_uiCollapsed),
                        ),
                      ),
                      BrushlyTip(
                        title: 'Layers (${_layers.length})',
                        description: 'Add, reorder, blend, mask, flip, or change opacity of layers.',
                        child: IconButton(
                          icon: Badge(
                            label: Text('${_layers.length}'),
                            child: const Icon(Icons.layers_outlined),
                          ),
                          onPressed: _openLayersSheet,
                        ),
                      ),
                      BrushlyTip(
                        title: 'Save & Back',
                        description: 'Saves your progress and returns to Canvases.',
                        child: IconButton(
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.arrow_back),
                          onPressed: _saving ? null : _saveAndExit,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  IconData _toolIcon(StudioTool t) => switch (t) {
        StudioTool.transform => Icons.open_with,
        StudioTool.magicWand => Icons.auto_awesome,
        StudioTool.lasso => Icons.gesture,
        StudioTool.filter => Icons.auto_fix_high,
        StudioTool.brush => Icons.brush,
        StudioTool.eraser => Icons.cleaning_services_outlined,
        StudioTool.smudge => Icons.blur_on,
        StudioTool.blur => Icons.water_drop_outlined,
        StudioTool.liquify => Icons.waves,
        StudioTool.bucket => Icons.format_color_fill,
        StudioTool.text => Icons.text_fields,
        StudioTool.frameDivider => Icons.grid_view,
        StudioTool.eyedropper => Icons.colorize,
        StudioTool.canvas => Icons.crop_rotate,
      };

  String _toolDescription(StudioTool t) => switch (t) {
        StudioTool.transform => 'Drag, scale, rotate, or flip the active layer.',
        StudioTool.magicWand => 'Tap any area to smart-select edges inside outlines (honors Reference Layer & Gap Recognition).',
        StudioTool.lasso => 'Draw a freehand loop to select an area (pauses Shape Tool while active).',
        StudioTool.filter => 'Brightness, contrast, saturation, hue shift, gradient maps, blur, grayscale & invert.',
        StudioTool.brush => 'Draw smooth strokes with your selected brush and stylus pressure.',
        StudioTool.eraser => 'Erase pixels cleanly on the active layer.',
        StudioTool.smudge => 'Drag to pick up and smear existing colors smoothly on the active layer.',
        StudioTool.blur => 'Brush directly over existing artwork to softly blur background details.',
        StudioTool.liquify => 'Push, pinch, bloat, or twirl pixels smoothly using inverse bilinear warping.',
        StudioTool.bucket => 'Smart flood fill (honors Reference Layer) or Linear/Radial gradient fills.',
        StudioTool.text => 'Add text, pick a font, then drag, resize (%), and rotate it before applying.',
        StudioTool.frameDivider => 'Insert evenly spaced manga/comic panel borders.',
        StudioTool.eyedropper => 'Hold and drag across the canvas to preview and pick any color.',
        StudioTool.canvas => 'Open view, grid, mirror view, manga guides, smooth edges, and theme settings.',
      };

  void _openToolPicker() {
    final media = MediaQuery.sizeOf(context);
    final cols = media.width > media.height && media.width >= 560 ? 5 : 3;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: media.height * 0.88),
      builder: (_) => SafeArea(
        child: GridView.count(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          crossAxisCount: cols,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: cols == 5 ? 2.1 : 1.5,
          children: StudioTool.values.map((tool) {
            final selected = tool == _activeTool;
            return BrushlyTip(
              title: tool.label,
              description: _toolDescription(tool),
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: selected
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  if (tool == StudioTool.filter) {
                    if (_activeTool == StudioTool.lasso || _activeTool == StudioTool.magicWand) {
                      _setActiveTool(StudioTool.brush, announce: false);
                    }
                    _openFilterModal();
                  } else if (tool == StudioTool.text) {
                    if (_activeTool == StudioTool.lasso || _activeTool == StudioTool.magicWand) {
                      _setActiveTool(StudioTool.brush, announce: false);
                    }
                    _openTextModal();
                  } else if (tool == StudioTool.frameDivider) {
                    if (_activeTool == StudioTool.lasso || _activeTool == StudioTool.magicWand) {
                      _setActiveTool(StudioTool.brush, announce: false);
                    }
                    _openFrameModal();
                  } else if (tool == StudioTool.canvas) {
                    _openViewSettings();
                  } else {
                    _setActiveTool(tool);
                  }
                },
                icon: Icon(_toolIcon(tool), size: 18),
                label: Text(tool.label, style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  void _openColorPicker() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      builder: (_) => ColorPickerSheet(
        initialColor: _brushColor,
        palette: _palette,
        recentColors: _recentColors,
        onColorChanged: (c) => setState(() => _brushColor = c),
        onSavePaletteColor: (c) => setState(() {
          final v = c.toARGB32();
          if (!_palette.contains(v)) _palette.add(v);
          _recordRecentColor(c);
        }),
      ),
    );
  }

  void _openBrushLibrary() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.94),
      builder: (_) => BrushLibrarySheet(
        brushes: _brushes,
        activeBrush: _activeBrush,
        brushColor: _brushColor,
        brushSize: _brushSize,
        brushOpacity: _brushOpacity,
        onSizeChanged: (v) => setState(() => _brushSize = v),
        onOpacityChanged: (v) => setState(() => _brushOpacity = v),
        onSelectBrush: (b) {
          setState(() {
            _activeBrush = b;
            _brushSize = b.size;
            _brushOpacity = b.opacity;
          });
          _setActiveTool(StudioTool.brush, announce: false);
        },
        onUpdateBrush: (updated) => setState(() {
          final idx = _brushes.indexWhere((b) => b.id == updated.id);
          if (idx >= 0) _brushes[idx] = updated;
          _activeBrush = updated;
        }),
        onDuplicateBrush: (src) => setState(() {
          final copy = src.copyWith(
            id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
            name: '${src.name} Custom',
            tab: 'Custom',
          );
          _brushes.insert(0, copy);
          _activeBrush = copy;
        }),
      ),
    );
  }

  void _openLayersSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) => LayerPanelSheet(
          layers: _layers,
          activeIndex: _activeLayerIdx,
          bgMode: _bgMode,
          onSelectLayer: (i) {
            setState(() => _activeLayerIdx = i);
            setSheetState(() {});
          },
          onAddLayer: () async {
            _pushUndo();
            final blank = await createBlankImage(_canvasSize.width.round(), _canvasSize.height.round());
            setState(() {
              _layers.add(StudioLayer(
                id: 'layer_${DateTime.now().millisecondsSinceEpoch}',
                name: 'Layer ${_layers.length + 1}',
                image: blank,
              ));
              _activeLayerIdx = _layers.length - 1;
            });
            setSheetState(() {});
          },
          onDuplicateLayer: () {
            _pushUndo();
            final copy = _activeLayer.copyMeta();
            setState(() {
              _layers.insert(
                _activeLayerIdx + 1,
                StudioLayer(
                  id: 'layer_${DateTime.now().millisecondsSinceEpoch}',
                  name: '${copy.name} Copy',
                  visible: copy.visible,
                  opacity: copy.opacity,
                  blendModeId: copy.blendModeId,
                  clippingMask: copy.clippingMask,
                  alphaLock: copy.alphaLock,
                  locked: copy.locked,
                  isReference: false,
                  image: copy.image,
                  offsetX: copy.offsetX,
                  offsetY: copy.offsetY,
                  scale: copy.scale,
                  rotation: copy.rotation,
                ),
              );
              _activeLayerIdx++;
            });
            setSheetState(() {});
          },
          onDeleteLayer: () {
            if (_layers.length <= 1 || !_guardUnlocked()) return;
            _pushUndo();
            setState(() {
              _layers.removeAt(_activeLayerIdx);
              _activeLayerIdx = _activeLayerIdx.clamp(0, _layers.length - 1).toInt();
            });
            setSheetState(() {});
          },
          onMergeDown: () async {
            if (_activeLayerIdx <= 0) return;
            final lower = _layers[_activeLayerIdx - 1];
            final upper = _layers[_activeLayerIdx];
            if (lower.locked || upper.locked) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Unlock both layers before merging.'),
                    duration: Duration(milliseconds: 1400),
                  ),
                );
              }
              return;
            }
            _pushUndo();
            final w = _canvasSize.width.round();
            final h = _canvasSize.height.round();
            final rec = ui.PictureRecorder();
            final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
            if (lower.image != null) c.drawImage(lower.image!, Offset.zero, Paint());
            if (upper.image != null) {
              c.drawImage(
                upper.image!,
                Offset.zero,
                Paint()
                  ..color = Colors.white.withValues(alpha: upper.opacity)
                  ..blendMode = resolveBlendMode(upper.blendModeId),
              );
            }
            final pic = rec.endRecording();
            final merged = await pic.toImage(w, h);
            pic.dispose();
            setState(() {
              _layers[_activeLayerIdx - 1] = lower.copyMeta()..image = merged;
              _layers.removeAt(_activeLayerIdx);
              _activeLayerIdx = (_activeLayerIdx - 1).clamp(0, _layers.length - 1).toInt();
            });
            setSheetState(() {});
          },
          onClearLayer: () async {
            if (!_guardUnlocked()) return;
            _pushUndo();
            final blank = await createBlankImage(_canvasSize.width.round(), _canvasSize.height.round());
            setState(() => _layers[_activeLayerIdx] = _activeLayer.copyMeta()..image = blank);
            setSheetState(() {});
          },
          onToggleVisible: (i) {
            setState(() => _layers[i].visible = !_layers[i].visible);
            setSheetState(() {});
          },
          onOpacityChanged: (v) {
            setState(() => _activeLayer.opacity = v);
            setSheetState(() {});
          },
          onBlendModeChanged: (v) {
            setState(() => _activeLayer.blendModeId = v);
            setSheetState(() {});
          },
          onToggleClipping: () {
            setState(() => _activeLayer.clippingMask = !_activeLayer.clippingMask);
            setSheetState(() {});
          },
          onToggleAlphaLock: () {
            setState(() => _activeLayer.alphaLock = !_activeLayer.alphaLock);
            setSheetState(() {});
          },
          onToggleLock: () {
            setState(() => _activeLayer.locked = !_activeLayer.locked);
            setSheetState(() {});
          },
          onToggleReference: () {
            setState(() {
              final next = !_activeLayer.isReference;
              for (final l in _layers) {
                l.isReference = false;
              }
              _activeLayer.isReference = next;
            });
            setSheetState(() {});
          },
          onBgModeChanged: (m) {
            setState(() => _bgMode = m);
            setSheetState(() {});
          },
          onReorder: (oldIdx, newIdx) {
            setState(() {
              final item = _layers.removeAt(oldIdx);
              _layers.insert(newIdx.clamp(0, _layers.length).toInt(), item);
              _activeLayerIdx = newIdx.clamp(0, _layers.length - 1).toInt();
            });
            setSheetState(() {});
          },
          onOpenFilters: () {
            Navigator.of(ctx).pop();
            _openFilterModal();
          },
          onImportImageLayer: () async {
            Navigator.of(ctx).pop();
            await _importImageAsLayer();
          },
          onFlipCanvas: (horizontal) async {
            _pushUndo();
            final w = _canvasSize.width;
            final h = _canvasSize.height;
            final updated = <StudioLayer>[];
            for (final layer in _layers) {
              if (layer.image == null) {
                updated.add(layer);
                continue;
              }
              final rec = ui.PictureRecorder();
              final c = ui.Canvas(rec, Offset.zero & _canvasSize);
              c.translate(horizontal ? w : 0, horizontal ? 0 : h);
              c.scale(horizontal ? -1 : 1, horizontal ? 1 : -1);
              c.drawImage(layer.image!, Offset.zero, Paint());
              final pic = rec.endRecording();
              final img = await pic.toImage(w.round(), h.round());
              pic.dispose();
              updated.add(layer.copyMeta()..image = img);
            }
            setState(() => _layers = updated);
            setSheetState(() {});
          },
        ),
      ),
    );
  }

  void _openViewSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('Reference Window'),
                  value: _showRefWindow,
                  onChanged: (v) {
                    setState(() => _showRefWindow = v);
                    setS(() {});
                  },
                ),
                SwitchListTile(
                  title: const Text('Mirror View (Flip Canvas)'),
                  subtitle: const Text('Flips your view horizontally to check proportions without editing layers'),
                  value: _mirrorView,
                  onChanged: (v) {
                    setState(() => _mirrorView = v);
                    setS(() {});
                  },
                ),
                SwitchListTile(
                  title: const Text('Grid Overlay'),
                  value: _grid.enabled,
                  onChanged: (v) {
                    setState(() => _grid.enabled = v);
                    setS(() {});
                  },
                ),
                if (_grid.enabled)
                  Row(
                    children: [
                      Text('Spacing ${_grid.spacing.round()}'),
                      Expanded(
                        child: Slider(
                          min: 24,
                          max: 160,
                          value: _grid.spacing,
                          onChanged: (v) {
                            setState(() => _grid.spacing = v);
                            setS(() {});
                          },
                        ),
                      ),
                    ],
                  ),
                SwitchListTile(
                  title: const Text('Manga Manuscript Guides'),
                  value: _manga.enabled,
                  onChanged: (v) {
                    setState(() => _manga.enabled = v);
                    setS(() {});
                  },
                ),
                SwitchListTile(
                  title: const Text('Smooth Edges'),
                  subtitle: const Text('Anti-aliased smooth curves on strokes'),
                  value: _stabilizer.smoothEdges,
                  onChanged: (v) {
                    setState(() => _stabilizer.smoothEdges = v);
                    setS(() {});
                  },
                ),
                BrushlyTip(
                  title: 'Disable Taps',
                  description: 'When enabled, single taps on the canvas will not place brush or eraser dots.',
                  child: SwitchListTile(
                    title: const Text('Disable Taps'),
                    subtitle: const Text('Ignore single taps so resting fingers never leave dots'),
                    value: _disableTaps,
                    onChanged: (v) {
                      setState(() => _disableTaps = v);
                      setS(() {});
                    },
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<ZoomDisplayMode>(
                  segments: const [
                    ButtonSegment(value: ZoomDisplayMode.smooth, label: Text('Smooth')),
                    ButtonSegment(value: ZoomDisplayMode.pixelated, label: Text('Pixelated')),
                  ],
                  selected: {_zoomDisplay},
                  onSelectionChanged: (s) {
                    setState(() => _zoomDisplay = s.first);
                    setS(() {});
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.fit_screen),
                        label: const Text('Reset View'),
                        onPressed: () {
                          _viewCtrl.value = Matrix4.identity();
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        icon: Icon(widget.darkMode ? Icons.light_mode : Icons.dark_mode),
                        label: Text(widget.darkMode ? 'Light UI' : 'Dark UI'),
                        onPressed: () {
                          widget.onToggleTheme();
                          setS(() {});
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openSelectionMenu() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                label: const Text('Remove Selection'),
                onPressed: () {
                  _clearSelection();
                  Navigator.of(context).pop();
                },
              ),
              ActionChip(
                label: const Text('Invert Selection'),
                onPressed: () {
                  _invertActiveSelection();
                  Navigator.of(context).pop();
                },
              ),
              ActionChip(
                label: const Text('Fill Selection'),
                onPressed: _selectionClipPath == null
                    ? null
                    : () async {
                        Navigator.of(context).pop();
                        await _fillActiveSelection();
                      },
              ),
              ActionChip(
                label: const Text('Clear Inside'),
                onPressed: _selectionClipPath == null
                    ? null
                    : () async {
                        Navigator.of(context).pop();
                        await _clearInsideSelection();
                      },
              ),
              ActionChip(
                label: const Text('Select All'),
                onPressed: () {
                  final full = Path()..addRect(Offset.zero & _canvasSize);
                  setState(() {
                    _selectionMask = null;
                    _selMaskW = 0;
                    _selMaskH = 0;
                    _selectionDisplayPath = full;
                    _selectionClipPath = full;
                  });
                  Navigator.of(context).pop();
                },
              ),
              ActionChip(
                label: const Text('Clear Layer'),
                onPressed: () async {
                  Navigator.of(context).pop();
                  _pushUndo();
                  final blank = await createBlankImage(_canvasSize.width.round(), _canvasSize.height.round());
                  setState(() => _layers[_activeLayerIdx] = _activeLayer.copyMeta()..image = blank);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openStabilizerSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Stabilizer & Taper', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 8),
                BrushlyTip(
                  title: 'Stabilizer Method',
                  description: 'Real Time smooths while drawing; After smooths once you lift your finger.',
                  child: SegmentedButton<StabilizerMethod>(
                    segments: const [
                      ButtonSegment(value: StabilizerMethod.realTime, label: Text('Real Time')),
                      ButtonSegment(value: StabilizerMethod.after, label: Text('After')),
                    ],
                    selected: {_stabilizer.method},
                    onSelectionChanged: (s) {
                      setState(() => _stabilizer.method = s.first);
                      setS(() {});
                    },
                  ),
                ),
                Row(
                  children: [
                    SizedBox(
                      width: 88,
                      child: BrushlyTip(
                        title: 'Stabilizer Strength',
                        description: 'Higher values reduce shaky hand jitter more strongly.',
                        child: Text('Constant ${_stabilizer.constant}'),
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        min: 0,
                        max: 100,
                        value: _stabilizer.constant.toDouble(),
                        onChanged: (v) {
                          setState(() => _stabilizer.constant = v.round());
                          setS(() {});
                        },
                      ),
                    ),
                  ],
                ),
                const Divider(),
                BrushlyTip(
                  title: 'Smooth Edges',
                  description: 'Uses quadratic Bezier curves and anti-aliasing for silky smooth edges.',
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Smooth Edges'),
                    subtitle: const Text('Silky anti-aliased quadratic curves'),
                    value: _stabilizer.smoothEdges,
                    onChanged: (v) {
                      setState(() => _stabilizer.smoothEdges = v);
                      setS(() {});
                    },
                  ),
                ),
                BrushlyTip(
                  title: 'Disable Taps',
                  description: 'When enabled, single taps on the canvas will not place brush or eraser dots.',
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Disable Taps'),
                    subtitle: const Text('Ignore single taps so resting fingers never leave dots'),
                    value: _disableTaps,
                    onChanged: (v) {
                      setState(() => _disableTaps = v);
                      setS(() {});
                    },
                  ),
                ),
                BrushlyTip(
                  title: 'Speed Affects Edges',
                  description: 'Makes fast strokes thinner and slow strokes fuller for natural ink feel.',
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Speed Affects Edges'),
                    subtitle: const Text('Writing speed dynamically changes line width'),
                    value: _stabilizer.speedAffectsWidth,
                    onChanged: (v) {
                      setState(() => _stabilizer.speedAffectsWidth = v);
                      setS(() {});
                    },
                  ),
                ),
                if (_stabilizer.speedAffectsWidth)
                  Row(
                    children: [
                      SizedBox(
                        width: 88,
                        child: Text(
                          'Speed ${(_stabilizer.speedSensitivity * 100).round()}%',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          min: 0.1,
                          max: 1.0,
                          value: _stabilizer.speedSensitivity.clamp(0.1, 1.0).toDouble(),
                          onChanged: (v) {
                            setState(() => _stabilizer.speedSensitivity = v);
                            setS(() {});
                          },
                        ),
                      ),
                    ],
                  ),
                BrushlyTip(
                  title: 'Force Fade Taper',
                  description: 'Narrows the start and end of every stroke into a smooth tapered tip.',
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Force Fade Taper'),
                    subtitle: const Text('Tapers stroke thickness at start & end'),
                    value: _stabilizer.forceFade,
                    onChanged: (v) {
                      setState(() => _stabilizer.forceFade = v);
                      setS(() {});
                    },
                  ),
                ),
                if (_stabilizer.forceFade) ...[
                  Row(
                    children: [
                      SizedBox(
                        width: 88,
                        child: Text('Start ${_stabilizer.fadeStart}%', style: const TextStyle(fontSize: 13)),
                      ),
                      Expanded(
                        child: Slider(
                          min: 0,
                          max: 100,
                          value: _stabilizer.fadeStart.toDouble(),
                          onChanged: (v) {
                            setState(() => _stabilizer.fadeStart = v.round());
                            setS(() {});
                          },
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      SizedBox(
                        width: 88,
                        child: Text('End ${_stabilizer.fadeEnd}%', style: const TextStyle(fontSize: 13)),
                      ),
                      Expanded(
                        child: Slider(
                          min: 0,
                          max: 100,
                          value: _stabilizer.fadeEnd.toDouble(),
                          onChanged: (v) {
                            setState(() => _stabilizer.fadeEnd = v.round());
                            setS(() {});
                          },
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                BrushlyTip(
                  title: 'Taper Tip Shape',
                  description: 'Rounded Taper gives soft brush ends; Sharp Taper gives crisp ink points.',
                  child: SegmentedButton<FadeShape>(
                    segments: const [
                      ButtonSegment(value: FadeShape.rounded, label: Text('Rounded Taper')),
                      ButtonSegment(value: FadeShape.sharp, label: Text('Sharp Taper')),
                    ],
                    selected: {_stabilizer.fadeShape},
                    onSelectionChanged: (s) {
                      setState(() => _stabilizer.fadeShape = s.first);
                      setS(() {});
                    },
                  ),
                ),
                const Divider(height: 22),
                const Text('Hardware Stylus (S Pen / USI)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pressure → Size'),
                  subtitle: const Text('Engages automatically only when using a stylus'),
                  value: _stabilizer.stylusPressure,
                  onChanged: (v) {
                    setState(() => _stabilizer.stylusPressure = v);
                    setS(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pressure → Opacity'),
                  value: _stabilizer.stylusOpacity,
                  onChanged: (v) {
                    setState(() => _stabilizer.stylusOpacity = v);
                    setS(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tilt Shading'),
                  subtitle: const Text('Widens Sketch/grain brushes when angled sideways'),
                  value: _stabilizer.stylusTilt,
                  onChanged: (v) {
                    setState(() => _stabilizer.stylusTilt = v);
                    setS(() {});
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openShapeSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.62,
          minChildSize: 0.4,
          maxChildSize: 0.88,
          builder: (_, scrollCtrl) => SafeArea(
            child: SingleChildScrollView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('Shape Tool', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const Spacer(),
                      Text(
                        '${ShapeToolMode.values.length - 1} templates',
                        style: TextStyle(fontSize: 12, color: Theme.of(ctx).colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  if (_activeTool == StudioTool.lasso)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Shape tool is paused while Lasso is active.',
                        style: TextStyle(fontSize: 12, color: Theme.of(ctx).colorScheme.primary),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ShapeToolMode.values.map((m) {
                      return ChoiceChip(
                        label: Text(m.label),
                        selected: _shapeMode == m,
                        onSelected: (_) {
                          setState(() {
                            _shapeMode = m;
                            _savedShapeBeforeLasso = null;
                            if (_activeTool == StudioTool.lasso && m != ShapeToolMode.off) {
                              _activeTool = StudioTool.brush;
                            }
                          });
                          setS(() {});
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Smart Shape (auto-recognize freehand)'),
                    value: _smartShape.enabled,
                    onChanged: (v) {
                      setState(() => _smartShape.enabled = v);
                      setS(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fill Shapes'),
                    value: _smartShape.filled,
                    onChanged: (v) {
                      setState(() => _smartShape.filled = v);
                      setS(() {});
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openRulerSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Ruler', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: RulerMode.values.map((m) {
                    return ChoiceChip(
                      label: Text(m.label),
                      selected: _rulerMode == m,
                      onSelected: (_) {
                        setState(() => _rulerMode = m);
                        setS(() {});
                      },
                    );
                  }).toList(),
                ),
                if (_rulerMode == RulerMode.straight)
                  Row(
                    children: [
                      Text('Angle ${(_straightAngleRad * 180 / math.pi).round()}°'),
                      Expanded(
                        child: Slider(
                          min: -math.pi / 2,
                          max: math.pi / 2,
                          value: _straightAngleRad,
                          onChanged: (v) {
                            setState(() => _straightAngleRad = v);
                            setS(() {});
                          },
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                const Text('Symmetry Ruler', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: SymmetryMode.values.map((m) {
                    return ChoiceChip(
                      label: Text(m.label),
                      selected: _symmetryMode == m,
                      onSelected: (_) {
                        setState(() => _symmetryMode = m);
                        setS(() {});
                      },
                    );
                  }).toList(),
                ),
                if (_symmetryMode == SymmetryMode.kaleidoscope)
                  Row(
                    children: [
                      Text('Divisions $_radialDivisions'),
                      Expanded(
                        child: Slider(
                          min: 3,
                          max: 16,
                          divisions: 13,
                          value: _radialDivisions.toDouble(),
                          onChanged: (v) {
                            setState(() => _radialDivisions = v.round());
                            setS(() {});
                          },
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openMaterialsSheet() {
    var tab = 'All';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) {
          final visible = kMaterialPatterns.where((p) {
            if (tab == 'Favorites') return _favoriteMaterials.contains(p.id);
            if (tab == 'History') return _recentMaterials.contains(p.id);
            return true;
          }).toList();
          final media = MediaQuery.sizeOf(ctx);
          final isLandscape = media.width > media.height;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: isLandscape ? 0.85 : 0.65,
            minChildSize: 0.45,
            maxChildSize: 0.92,
            builder: (_, ctrl) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Materials & Textures', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                            Text(
                              'Original procedural textures — royalty-free',
                              style: TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          Navigator.of(ctx).pop();
                          await _importImageAsLayer();
                        },
                        icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                        label: const Text('Custom Img'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'All', label: Text('All')),
                      ButtonSegment(value: 'Favorites', label: Text('Favorites')),
                      ButtonSegment(value: 'History', label: Text('History')),
                    ],
                    selected: {tab},
                    onSelectionChanged: (s) => setS(() => tab = s.first),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: visible.isEmpty
                        ? Center(
                            child: Text(
                              tab == 'Favorites'
                                  ? 'Star a texture to save it here.'
                                  : 'Recently applied textures appear here.',
                            ),
                          )
                        : GridView.builder(
                            controller: ctrl,
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                            ),
                            itemCount: visible.length,
                            itemBuilder: (_, idx) {
                              final pat = visible[idx];
                              final fav = _favoriteMaterials.contains(pat.id);
                              return InkWell(
                                onTap: () async {
                                  Navigator.of(ctx).pop();
                                  await _stampMaterial(pat);
                                },
                                child: Card(
                                  clipBehavior: Clip.antiAlias,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      CustomPaint(painter: MaterialPatternPainter(pattern: pat, tileSize: 24)),
                                      Positioned(
                                        top: 4,
                                        right: 4,
                                        child: InkWell(
                                          onTap: () {
                                            setState(() {
                                              if (fav) {
                                                _favoriteMaterials.remove(pat.id);
                                              } else {
                                                _favoriteMaterials.add(pat.id);
                                              }
                                            });
                                            setS(() {});
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.all(3),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(alpha: 0.55),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              fav ? Icons.star : Icons.star_border,
                                              size: 16,
                                              color: fav ? Colors.amber : Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        child: Container(
                                          color: Colors.black.withValues(alpha: 0.8),
                                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                          child: Text(
                                            pat.name,
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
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
        },
      ),
    );
  }

  void _openFilterModal() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('FX Filters', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                _fxRow('Brightness', _filters.brightness, -100, 100, (v) => setS(() => _filters.brightness = v)),
                _fxRow('Contrast', _filters.contrast, 0.2, 2.5, (v) => setS(() => _filters.contrast = v)),
                _fxRow('Saturation', _filters.saturation, 0, 2.5, (v) => setS(() => _filters.saturation = v)),
                _fxRow('Hue ${_filters.hueShift.round()}°', _filters.hueShift, -180, 180, (v) => setS(() => _filters.hueShift = v)),
                _fxRow('Blur', _filters.blur, 0, 20, (v) => setS(() => _filters.blur = v)),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Gradient Map',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: kGradientMapPresets.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final p = kGradientMapPresets[idx];
                      final selected = _filters.gradientMapId == p.id;
                      return ChoiceChip(
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        avatar: p.stops.length >= 2
                            ? Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: p.stops.map((c) => Color(c)).toList(),
                                  ),
                                ),
                              )
                            : null,
                        label: Text(p.name, style: const TextStyle(fontSize: 11.5)),
                        selected: selected,
                        onSelected: (_) => setS(() => _filters.gradientMapId = p.id),
                      );
                    },
                  ),
                ),
                if (_filters.gradientMapId != 'none') ...[
                  const SizedBox(height: 6),
                  Builder(
                    builder: (_) {
                      final p = kGradientMapPresets.firstWhere(
                        (e) => e.id == _filters.gradientMapId,
                        orElse: () => kGradientMapPresets.first,
                      );
                      if (p.stops.length < 2) return const SizedBox.shrink();
                      return Container(
                        height: 10,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          gradient: LinearGradient(
                            colors: p.stops.map((c) => Color(c)).toList(),
                          ),
                        ),
                      );
                    },
                  ),
                  _fxRow(
                    'Mix ${(_filters.gradientMapStrength * 100).round()}%',
                    _filters.gradientMapStrength,
                    0.0,
                    1.0,
                    (v) => setS(() => _filters.gradientMapStrength = v),
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilterChip(
                      label: const Text('Grayscale'),
                      selected: _filters.grayscale,
                      onSelected: (v) => setS(() => _filters.grayscale = v),
                    ),
                    FilterChip(
                      label: const Text('Invert'),
                      selected: _filters.invert,
                      onSelected: (v) => setS(() => _filters.invert = v),
                    ),
                    TextButton(
                      onPressed: () => setS(() => _filters.reset()),
                      child: const Text('Reset'),
                    ),
                    FilledButton(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        await _applyFilterPreview();
                        _filters.reset();
                      },
                      child: const Text('Apply'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _fxRow(String label, double val, double min, double max, ValueChanged<double> onChanged) {
    return Row(
      children: [
        SizedBox(width: 84, child: Text(label, style: const TextStyle(fontSize: 13))),
        Expanded(child: Slider(value: val, min: min, max: max, onChanged: onChanged)),
      ],
    );
  }

  void _openFontPicker({
    required String selectedFamily,
    required bool selectedIsGoogleFont,
    required String previewText,
    required ValueChanged<BrushlyFontOption> onSelect,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      builder: (_) => FontPickerSheet(
        selectedFamily: selectedFamily,
        selectedIsGoogleFont: selectedIsGoogleFont,
        previewText: previewText,
        onSelect: onSelect,
      ),
    );
  }

  double get _textCanvasBase =>
      math.max(100.0, math.min(_canvasSize.width, _canvasSize.height));

  double _textSizeFromPercent(double pct) =>
      (_textCanvasBase * (pct.clamp(1.0, 100.0).toDouble() / 100.0))
          .clamp(8.0, 4096.0)
          .toDouble();

  double _textPercentFromSize(double px) =>
      ((px / _textCanvasBase) * 100.0).clamp(1.0, 100.0).toDouble();

  void _openTextModal() {
    final ctrl = TextEditingController(text: _pendingText?.text ?? '');
    var sizePct = _pendingText != null
        ? _textPercentFromSize(_pendingText!.fontSize)
        : 12.0;
    var bold = _pendingText?.bold ?? true;
    var fontFamily = _pendingText?.fontFamily ?? 'Poppins';
    var isGoogleFont = _pendingText?.isGoogleFont ?? false;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final currentOpt = BrushlyFonts.findByFamily(fontFamily, isGoogleFont: isGoogleFont);
          return AlertDialog(
            title: const Text('Add Text'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: ctrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Text',
                      helperText: 'Drag directly on the canvas to reposition after adding.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.font_download_outlined, size: 18),
                      label: Text(
                        '${currentOpt.label} (${currentOpt.isGoogleFont ? 'Google' : 'Offline'})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BrushlyFonts.resolveTextStyle(
                          fontFamily: fontFamily,
                          isGoogleFont: isGoogleFont,
                          color: Theme.of(ctx).colorScheme.onSurface,
                          fontSize: 14,
                          bold: bold,
                        ),
                      ),
                      onPressed: () {
                        _openFontPicker(
                          selectedFamily: fontFamily,
                          selectedIsGoogleFont: isGoogleFont,
                          previewText: ctrl.text,
                          onSelect: (opt) {
                            setS(() {
                              fontFamily = opt.family;
                              isGoogleFont = opt.isGoogleFont;
                            });
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 72,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Size ${sizePct.round()}%',
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                            Text(
                              '${_textSizeFromPercent(sizePct).round()} px',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          min: 1,
                          max: 100,
                          value: sizePct.clamp(1.0, 100.0).toDouble(),
                          onChanged: (v) => setS(() => sizePct = v),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Bold'),
                    value: bold,
                    onChanged: (v) => setS(() => bold = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
              FilledButton(
                onPressed: () {
                  final text = ctrl.text.trim();
                  Navigator.of(ctx).pop();
                  if (text.isEmpty) return;
                  setState(() {
                    _pendingText = PendingTextOverlay(
                      text: text,
                      position: Offset(_canvasSize.width / 2, _canvasSize.height / 2),
                      fontSize: _textSizeFromPercent(sizePct),
                      bold: bold,
                      color: _brushColor,
                      fontFamily: fontFamily,
                      isGoogleFont: isGoogleFont,
                    );
                  });
                },
                child: const Text('Place Text'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPendingTextCanvasOverlay(PendingTextOverlay overlay) {
    final textStyle = BrushlyFonts.resolveTextStyle(
      fontFamily: overlay.fontFamily,
      isGoogleFont: overlay.isGoogleFont,
      color: overlay.color,
      fontSize: overlay.fontSize,
      bold: overlay.bold,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: overlay.text,
        style: textStyle,
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: _canvasSize.width * 0.96);
    final pad = math.max(18.0, _textCanvasBase * 0.025).clamp(18.0, 64.0).toDouble();
    final borderW = math.max(2.0, _textCanvasBase * 0.0028).clamp(2.0, 9.0).toDouble();
    final boxW = math.max(80.0, tp.width + pad * 2);
    final boxH = math.max(48.0, tp.height + pad * 1.4);

    return Positioned(
      left: overlay.position.dx - boxW / 2,
      top: overlay.position.dy - boxH / 2,
      width: boxW,
      height: boxH,
      child: GestureDetector(
        onPanUpdate: (d) {
          setState(() {
            overlay.position = Offset(
              (overlay.position.dx + d.delta.dx).clamp(0.0, _canvasSize.width).toDouble(),
              (overlay.position.dy + d.delta.dy).clamp(0.0, _canvasSize.height).toDouble(),
            );
          });
        },
        child: Transform.rotate(
          angle: overlay.rotation,
          child: BrushlyTip(
            title: 'Move Text',
            description: 'Drag this box anywhere on the canvas before tapping Apply.',
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.blueAccent, width: borderW),
                borderRadius: BorderRadius.circular(math.max(10.0, borderW * 4)),
                color: Colors.blueAccent.withValues(alpha: 0.06),
              ),
              child: Text(
                overlay.text,
                textAlign: TextAlign.center,
                style: textStyle,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPendingTextToolbar(PendingTextOverlay overlay) {
    final scheme = Theme.of(context).colorScheme;
    final media = MediaQuery.sizeOf(context);
    final isLandscape = media.width > media.height && media.width >= 560;
    final currentOpt = BrushlyFonts.findByFamily(
      overlay.fontFamily,
      isGoogleFont: overlay.isGoogleFont,
    );
    final sizePct = _textPercentFromSize(overlay.fontSize);
    final deg = (overlay.rotation * 180 / math.pi).round();
    final sliderTheme = SliderTheme.of(context).copyWith(
      trackHeight: 3,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7.5),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 15),
    );

    final sizeRow = Row(
      children: [
        SizedBox(
          width: 62,
          child: Text(
            'Sz ${sizePct.round()}%',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: sliderTheme,
            child: Slider(
              min: 1,
              max: 100,
              value: sizePct,
              onChanged: (v) => setState(() => overlay.fontSize = _textSizeFromPercent(v)),
            ),
          ),
        ),
      ],
    );

    final rotateRow = Row(
      children: [
        SizedBox(
          width: 48,
          child: Text(
            '$deg°',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: sliderTheme,
            child: Slider(
              min: -math.pi,
              max: math.pi,
              value: overlay.rotation.clamp(-math.pi, math.pi).toDouble(),
              onChanged: (v) => setState(() => overlay.rotation = v),
            ),
          ),
        ),
        if (deg != 0)
          IconButton(
            tooltip: 'Reset rotation',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            icon: const Icon(Icons.rotate_90_degrees_ccw, size: 16),
            onPressed: () => setState(() => overlay.rotation = 0),
          ),
      ],
    );

    return Material(
      color: scheme.surface.withValues(alpha: 0.96),
      elevation: 4,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: isLandscape ? 6 : 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: BrushlyTip(
                      title: 'Select Font',
                      description: 'Switch between offline bundled fonts and Google Fonts.',
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        icon: const Icon(Icons.font_download_outlined, size: 16),
                        label: Text(
                          currentOpt.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BrushlyFonts.resolveTextStyle(
                            fontFamily: overlay.fontFamily,
                            isGoogleFont: overlay.isGoogleFont,
                            color: scheme.onSurface,
                            fontSize: 13,
                            bold: false,
                          ),
                        ),
                        onPressed: () {
                          _openFontPicker(
                            selectedFamily: overlay.fontFamily,
                            selectedIsGoogleFont: overlay.isGoogleFont,
                            previewText: overlay.text,
                            onSelect: (opt) {
                              setState(() {
                                overlay.fontFamily = opt.family;
                                overlay.isGoogleFont = opt.isGoogleFont;
                              });
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Bold',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.format_bold,
                    color: overlay.bold ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                  onPressed: () => setState(() => overlay.bold = !overlay.bold),
                ),
                TextButton(
                  onPressed: () => setState(() => _pendingText = null),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: _stampPendingText,
                  child: const Text('Apply'),
                ),
              ],
            ),
            if (isLandscape)
              Row(
                children: [
                  Expanded(child: sizeRow),
                  const SizedBox(width: 10),
                  Expanded(child: rotateRow),
                ],
              )
            else ...[
              sizeRow,
              rotateRow,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMagicWandBar() {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface.withValues(alpha: 0.96),
      elevation: 4,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: BrushlyTip(
                    title: 'Selection Mode',
                    description: 'New replaces selection, Add expands it, and Remove cuts out areas.',
                    child: SegmentedButton<SelectionCombineMode>(
                      showSelectedIcon: false,
                      segments: SelectionCombineMode.values
                          .map((m) => ButtonSegment(
                                value: m,
                                label: Text(m.label, style: const TextStyle(fontSize: 11)),
                              ))
                          .toList(),
                      selected: {_selCombineMode},
                      onSelectionChanged: (s) => setState(() => _selCombineMode = s.first),
                    ),
                  ),
                ),
                BrushlyTip(
                  title: 'Clear Selection',
                  description: 'Removes the active marching-ants selection outline.',
                  child: IconButton(
                    icon: const Icon(Icons.deselect, size: 20),
                    onPressed: _selectionDisplayPath == null ? null : _clearSelection,
                  ),
                ),
                BrushlyTip(
                  title: 'Magic Wand Settings',
                  description: 'Adjust color edge sensitivity (tolerance) and Gap Recognition.',
                  child: IconButton(
                    icon: const Icon(Icons.settings, size: 20),
                    onPressed: _openWandSettingsDialog,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                const SizedBox(width: 4),
                const Expanded(
                  child: BrushlyTip(
                    title: 'Gap Recognition',
                    description: 'Bridges tiny open breaks in lineart without shrinking solid borders.',
                    child: Text(
                      'Gap Recognition',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                Text(
                  'Tol $_wandTolerance',
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(width: 6),
                BrushlyTip(
                  title: 'Toggle Gap Recognition',
                  description: 'Turns automatic line-gap closing ON or OFF for Magic Wand.',
                  child: Switch(
                    value: _wandGapRecognition,
                    onChanged: (v) => setState(() => _wandGapRecognition = v),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openWandSettingsDialog() {
    var tol = _wandTolerance;
    var gap = _wandGapRecognition;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Magic Wand Settings'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text('Tolerance: $tol'),
                    Expanded(
                      child: Slider(
                        min: 2,
                        max: 90,
                        value: tol.toDouble(),
                        onChanged: (v) => setS(() => tol = v.round()),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Gap Recognition'),
                  subtitle: const Text('Closes small gaps in lineart edges'),
                  value: gap,
                  onChanged: (v) => setS(() => gap = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                setState(() {
                  _wandTolerance = tol;
                  _wandGapRecognition = gap;
                });
                Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiquifyBar() {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface.withValues(alpha: 0.96),
      elevation: 4,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: LiquifyMode.values.map((m) {
                return ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  showCheckmark: false,
                  label: Text(m.label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  selected: _liquifyMode == m,
                  onSelected: (_) => setState(() => _liquifyMode = m),
                );
              }).toList(),
            ),
            Row(
              children: [
                SizedBox(
                  width: 58,
                  child: Text(
                    'Str ${(_liquifyStrength * 100).round()}%',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: Slider(
                    min: 0.1,
                    max: 1.0,
                    value: _liquifyStrength.clamp(0.1, 1.0).toDouble(),
                    onChanged: (v) => setState(() => _liquifyStrength = v),
                  ),
                ),
                Text(
                  'Rad ${(_brushSize * 1.45).round()}',
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBucketBar() {
    final scheme = Theme.of(context).colorScheme;
    final refLayer = _referenceLayer;
    return Material(
      color: scheme.surface.withValues(alpha: 0.96),
      elevation: 4,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final m in BucketMode.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        showCheckmark: false,
                        label: Text(m.label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                        selected: _bucketMode == m,
                        onSelected: (_) => setState(() => _bucketMode = m),
                      ),
                    ),
                  if (_bucketMode != BucketMode.fill) ...[
                    const SizedBox(width: 4),
                    FilterChip(
                      visualDensity: VisualDensity.compact,
                      showCheckmark: false,
                      label: Text(
                        _gradientUseSecondary ? '2-Color' : 'Fade Out',
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: _gradientUseSecondary,
                      onSelected: (v) => setState(() => _gradientUseSecondary = v),
                    ),
                    if (_gradientUseSecondary)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: GestureDetector(
                          onTap: () {
                            showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
                              builder: (_) => ColorPickerSheet(
                                initialColor: _gradientToColor,
                                palette: _palette,
                                recentColors: _recentColors,
                                onColorChanged: (c) => setState(() => _gradientToColor = c),
                                onSavePaletteColor: (c) => setState(() {
                                  final v = c.toARGB32();
                                  if (!_palette.contains(v)) _palette.add(v);
                                  _recordRecentColor(c);
                                }),
                              ),
                            );
                          },
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: _gradientToColor,
                              shape: BoxShape.circle,
                              border: Border.all(color: scheme.outline),
                            ),
                          ),
                        ),
                      ),
                  ] else if (refLayer != null) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'REF: ${refLayer.name}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (_bucketMode == BucketMode.fill)
              Row(
                children: [
                  BrushlyTip(
                    title: 'Edge Tolerance',
                    description: 'How closely colors must match to fill. Smart edge detection still stops at colored outlines.',
                    child: Text('Tol $_bucketTolerance', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                  ),
                  Expanded(
                    child: Slider(
                      min: 4,
                      max: 90,
                      value: _bucketTolerance.toDouble(),
                      onChanged: (v) => setState(() => _bucketTolerance = v.round()),
                    ),
                  ),
                  BrushlyTip(
                    title: 'Expand Fill',
                    description: 'Extends the fill slightly under borders to eliminate thin white seams.',
                    child: Text('Exp ${_bucketExpandPx}px', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                  ),
                  SizedBox(
                    width: 82,
                    child: Slider(
                      min: 0,
                      max: 4,
                      divisions: 4,
                      value: _bucketExpandPx.toDouble(),
                      onChanged: (v) => setState(() => _bucketExpandPx = v.round()),
                    ),
                  ),
                  BrushlyTip(
                    title: _bucketGapRecognition ? 'Gap Close: ON' : 'Gap Close: OFF',
                    description: 'Uses morphological closing to seal small lineart gaps without adding white halos.',
                    child: IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.join_inner,
                        size: 18,
                        color: _bucketGapRecognition ? scheme.primary : scheme.onSurfaceVariant,
                      ),
                      onPressed: () => setState(() => _bucketGapRecognition = !_bucketGapRecognition),
                    ),
                  ),
                  if (refLayer == null)
                    BrushlyTip(
                      title: _bucketActiveLayerOnly ? 'Scope: Current Layer Only' : 'Scope: All Visible Layers',
                      description: _bucketActiveLayerOnly
                          ? 'Bucket only sees this layer so other layers never interfere.'
                          : 'Bucket fills using outlines across all visible layers.',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          _bucketActiveLayerOnly ? Icons.filter_1 : Icons.layers,
                          size: 18,
                          color: _bucketActiveLayerOnly ? scheme.primary : scheme.onSurfaceVariant,
                        ),
                        onPressed: () => setState(() => _bucketActiveLayerOnly = !_bucketActiveLayerOnly),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEyedropperLoupe() {
    final sampled = _eyedropperColor!;
    final prev = _eyedropperPrevColor ?? _brushColor;
    final pt = _eyedropperPos!;
    final rgba = _eyedropperRgba;
    final cx = ((pt.dx / _canvasSize.width) * _eyedropperW).floor();
    final cy = ((pt.dy / _canvasSize.height) * _eyedropperH).floor();

    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(28),
      color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.96),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: sampled, width: 5),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
              ),
              child: ClipOval(
                child: rgba != null
                    ? CustomPaint(
                        painter: _LoupeGridPainter(
                          rgba: rgba,
                          imgW: _eyedropperW,
                          imgH: _eyedropperH,
                          centerX: cx,
                          centerY: cy,
                        ),
                      )
                    : Container(color: sampled),
              ),
            ),
            const SizedBox(width: 10),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _colorHex(sampled),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      width: 22,
                      height: 14,
                      decoration: BoxDecoration(
                        color: prev,
                        borderRadius: const BorderRadius.horizontal(left: Radius.circular(4)),
                        border: Border.all(color: Colors.black26),
                      ),
                    ),
                    Container(
                      width: 22,
                      height: 14,
                      decoration: BoxDecoration(
                        color: sampled,
                        borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                        border: Border.all(color: Colors.black26),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Release to pick',
                  style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openFrameModal() {
    var rows = 2;
    var cols = 2;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Manga Frame Divider'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Rows: $rows'),
                Slider(min: 1, max: 4, divisions: 3, value: rows.toDouble(), onChanged: (v) => setS(() => rows = v.round())),
                Text('Columns: $cols'),
                Slider(min: 1, max: 4, divisions: 3, value: cols.toDouble(), onChanged: (v) => setS(() => cols = v.round())),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await _stampFrameDivider(rows, cols, 28, 6);
              },
              child: const Text('Insert Frames'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransformCanvasOverlay() {
    final layer = _activeLayer;
    final w = _canvasSize.width;
    final h = _canvasSize.height;
    final center = Offset(w / 2 + layer.offsetX, h / 2 + layer.offsetY);
    final handleSize = math.max(36.0, _canvasSize.shortestSide * 0.048);
    final rotStem = math.max(46.0, _canvasSize.shortestSide * 0.07);

    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Transform.translate(
            offset: Offset(layer.offsetX, layer.offsetY),
            child: Transform.rotate(
              angle: layer.rotation,
              child: Transform.scale(
                scale: layer.scale,
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Colors.blueAccent,
                        width: math.max(2.0, 4.0 / layer.scale),
                      ),
                      color: Colors.blueAccent.withValues(alpha: 0.04),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Center crosshair marker
          Positioned(
            left: center.dx - 12,
            top: center.dy - 12,
            child: IgnorePointer(
              child: Icon(
                Icons.my_location,
                size: 24,
                color: Colors.blueAccent.withValues(alpha: 0.85),
              ),
            ),
          ),
          // Bottom-right Scale Handle (in transformed screen space)
          Builder(builder: (_) {
            final cosA = math.cos(layer.rotation);
            final sinA = math.sin(layer.rotation);
            final rx = (w * 0.5) * layer.scale;
            final ry = (h * 0.5) * layer.scale;
            final handleCenter = Offset(
              center.dx + rx * cosA - ry * sinA,
              center.dy + rx * sinA + ry * cosA,
            );
            return Positioned(
              left: handleCenter.dx - handleSize / 2,
              top: handleCenter.dy - handleSize / 2,
              width: handleSize,
              height: handleSize,
              child: GestureDetector(
                onPanStart: (_) {
                  _transformDragMode = 'scale';
                  _transformStartScale = layer.scale;
                  _transformPivotStart = center;
                  _transformStartDist = math.max(20.0, (handleCenter - center).distance);
                },
                onPanUpdate: (d) {
                  if (_transformDragMode != 'scale' || _transformPivotStart == null) return;
                  final current = handleCenter + d.delta;
                  final newDist = (current - _transformPivotStart!).distance;
                  setState(() {
                    layer.scale = (_transformStartScale * (newDist / _transformStartDist))
                        .clamp(0.15, 4.0)
                        .toDouble();
                  });
                },
                onPanEnd: (_) => _transformDragMode = null,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.blueAccent,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                  ),
                  child: Icon(Icons.open_in_full, color: Colors.white, size: handleSize * 0.5),
                ),
              ),
            );
          }),
          // Top Rotate Handle
          Builder(builder: (_) {
            final cosA = math.cos(layer.rotation);
            final sinA = math.sin(layer.rotation);
            final localY = -(h * 0.5 * layer.scale + rotStem);
            final rotCenter = Offset(
              center.dx - localY * sinA,
              center.dy + localY * cosA,
            );
            return Positioned(
              left: rotCenter.dx - handleSize / 2,
              top: rotCenter.dy - handleSize / 2,
              width: handleSize,
              height: handleSize,
              child: GestureDetector(
                onPanStart: (_) {
                  _transformDragMode = 'rotate';
                  _transformStartRot = layer.rotation;
                  _transformPivotStart = center;
                  _transformStartAngle = math.atan2(
                    rotCenter.dy - center.dy,
                    rotCenter.dx - center.dx,
                  );
                },
                onPanUpdate: (d) {
                  if (_transformDragMode != 'rotate' || _transformPivotStart == null) return;
                  final cur = rotCenter + d.delta;
                  final ang = math.atan2(cur.dy - center.dy, cur.dx - center.dx);
                  var next = _transformStartRot + (ang - _transformStartAngle);
                  while (next > math.pi) {
                    next -= math.pi * 2;
                  }
                  while (next < -math.pi) {
                    next += math.pi * 2;
                  }
                  // Magnetic snap near 0°, ±90°, ±180°
                  for (final snap in const [0.0, math.pi / 2, -math.pi / 2, math.pi, -math.pi]) {
                    if ((next - snap).abs() < 0.06) {
                      next = snap;
                      break;
                    }
                  }
                  setState(() => layer.rotation = next);
                },
                onPanEnd: (_) => _transformDragMode = null,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.indigoAccent,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                  ),
                  child: Icon(Icons.rotate_right, color: Colors.white, size: handleSize * 0.55),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTransformBar() {
    final scheme = Theme.of(context).colorScheme;
    final layer = _activeLayer;
    final deg = (layer.rotation * 180 / math.pi).round();
    return Material(
      color: scheme.surface.withValues(alpha: 0.96),
      elevation: 4,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                BrushlyTip(
                  title: 'Flip Horizontal',
                  description: 'Mirrors the active layer left-to-right.',
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.flip, size: 20),
                    onPressed: () => _flipActiveLayerTransform(horizontal: true),
                  ),
                ),
                BrushlyTip(
                  title: 'Flip Vertical',
                  description: 'Mirrors the active layer top-to-bottom.',
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const RotatedBox(
                      quarterTurns: 1,
                      child: Icon(Icons.flip, size: 20),
                    ),
                    onPressed: () => _flipActiveLayerTransform(horizontal: false),
                  ),
                ),
                BrushlyTip(
                  title: 'Reset Transform',
                  description: 'Resets position, scale, and rotation back to default.',
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.restart_alt, size: 20),
                    onPressed: () => setState(() {
                      layer
                        ..offsetX = 0
                        ..offsetY = 0
                        ..scale = 1.0
                        ..rotation = 0.0;
                    }),
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _cancelLayerTransform,
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 4),
                FilledButton(
                  onPressed: _applyLayerTransform,
                  child: const Text('Apply'),
                ),
              ],
            ),
            Row(
              children: [
                SizedBox(
                  width: 52,
                  child: Text(
                    '${(layer.scale * 100).round()}%',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: Slider(
                    min: 0.2,
                    max: 3.0,
                    value: layer.scale.clamp(0.2, 3.0).toDouble(),
                    onChanged: (v) => setState(() => layer.scale = v),
                  ),
                ),
                SizedBox(
                  width: 42,
                  child: Text(
                    '$deg°',
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: Slider(
                    min: -math.pi,
                    max: math.pi,
                    value: layer.rotation.clamp(-math.pi, math.pi).toDouble(),
                    onChanged: (v) => setState(() => layer.rotation = v),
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

class _LoupeGridPainter extends CustomPainter {
  const _LoupeGridPainter({
    required this.rgba,
    required this.imgW,
    required this.imgH,
    required this.centerX,
    required this.centerY,
  });

  final Uint8List rgba;
  final int imgW;
  final int imgH;
  final int centerX;
  final int centerY;

  @override
  void paint(Canvas canvas, Size size) {
    const grid = 9;
    const half = grid ~/ 2;
    final cellW = size.width / grid;
    final cellH = size.height / grid;
    final paint = Paint()..isAntiAlias = false;

    for (var dy = -half; dy <= half; dy++) {
      final y = (centerY + dy).clamp(0, imgH - 1).toInt();
      for (var dx = -half; dx <= half; dx++) {
        final x = (centerX + dx).clamp(0, imgW - 1).toInt();
        final idx = (y * imgW + x) * 4;
        paint.color = Color.fromARGB(
          rgba[idx + 3],
          rgba[idx],
          rgba[idx + 1],
          rgba[idx + 2],
        );
        canvas.drawRect(
          Rect.fromLTWH((dx + half) * cellW, (dy + half) * cellH, cellW + 0.5, cellH + 0.5),
          paint,
        );
      }
    }

    // Center pixel crosshair box
    canvas.drawRect(
      Rect.fromLTWH(half * cellW, half * cellH, cellW, cellH),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawRect(
      Rect.fromLTWH(half * cellW - 1, half * cellH - 1, cellW + 2, cellH + 2),
      Paint()
        ..color = Colors.black87
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _LoupeGridPainter oldDelegate) =>
      oldDelegate.centerX != centerX ||
      oldDelegate.centerY != centerY ||
      oldDelegate.rgba != rgba;
}

class _ActiveStrokePainter extends CustomPainter {
  _ActiveStrokePainter({
    required Listenable repaint,
    required this.pathProvider,
    required this.paintProvider,
    this.customPaintFn,
  }) : super(repaint: repaint);

  final Path? Function() pathProvider;
  final Paint Function() paintProvider;
  final void Function(Canvas canvas)? customPaintFn;

  @override
  void paint(Canvas canvas, Size size) {
    final fn = customPaintFn;
    if (fn != null) {
      canvas.save();
      canvas.clipRect(Offset.zero & size);
      fn(canvas);
      canvas.restore();
      return;
    }
    final path = pathProvider();
    if (path == null) return;
    final p = paintProvider();
    if (p.blendMode == ui.BlendMode.clear) {
      p
        ..blendMode = ui.BlendMode.srcOver
        ..color = Colors.white.withValues(alpha: 0.72);
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPath(path, p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ActiveStrokePainter oldDelegate) => true;
}

class _GradientHandlePainter extends CustomPainter {
  const _GradientHandlePainter({
    required this.start,
    required this.end,
    required this.colorA,
    required this.colorB,
  });

  final Offset start;
  final Offset end;
  final Color colorA;
  final Color colorB;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = Colors.blueAccent
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    for (final item in [(start, colorA), (end, colorB)]) {
      canvas.drawCircle(item.$1, 13, Paint()..color = Colors.white);
      canvas.drawCircle(item.$1, 10, Paint()..color = item.$2);
      canvas.drawCircle(
        item.$1,
        13,
        Paint()
          ..color = Colors.black87
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GradientHandlePainter oldDelegate) =>
      oldDelegate.start != start ||
      oldDelegate.end != end ||
      oldDelegate.colorA != colorA ||
      oldDelegate.colorB != colorB;
}

class _LiquifyCursorPainter extends CustomPainter {
  const _LiquifyCursorPainter({
    required this.center,
    required this.radius,
  });

  final Offset center;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.blueAccent.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawCircle(
      center,
      3.5,
      Paint()..color = Colors.blueAccent,
    );
  }

  @override
  bool shouldRepaint(covariant _LiquifyCursorPainter oldDelegate) =>
      oldDelegate.center != center || oldDelegate.radius != radius;
}



