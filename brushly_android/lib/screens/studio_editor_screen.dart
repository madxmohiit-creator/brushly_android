import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import '../data/presets.dart';
import '../models/studio_models.dart';
import '../theme/brushly_theme.dart';
import '../utils/geometry.dart';
import '../utils/storage.dart';
import '../widgets/brush_library_sheet.dart';
import '../widgets/color_picker_sheet.dart';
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

class _StudioEditorScreenState extends State<StudioEditorScreen> {
  final TransformationController _viewCtrl = TransformationController();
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
  double _brushOpacity = 1.0;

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
  RulerMode _rulerMode = RulerMode.off;
  final Color _rulerColor = Colors.redAccent;
  SymmetryMode _symmetryMode = SymmetryMode.off;
  final Color _symmetryColor = Colors.blueAccent;
  int _radialDivisions = 8;
  double _straightAngleRad = 0;

  final Set<String> _favoriteMaterials = {};
  final List<String> _recentMaterials = [];

  bool _loading = true;
  bool _saving = false;
  final Set<int> _activePointers = {};
  bool get _twoFingerNav => _activePointers.length > 1;
  Offset? _strokeStart;
  Offset? _smoothedPt;
  List<Offset> _currentStroke = [];
  Path? _previewPath;
  Path? _selectionPath;
  Timer? _antsTimer;
  double _marchingPhase = 0;

  @override
  void initState() {
    super.initState();
    _canvasSize = Size(
      widget.project.width.toDouble(),
      widget.project.height.toDouble(),
    );
    _initLayers();
    _antsTimer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      if (_selectionPath != null && mounted) {
        setState(() => _marchingPhase += 2);
      }
    });
  }

  @override
  void dispose() {
    _antsTimer?.cancel();
    _viewCtrl.dispose();
    super.dispose();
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

  Future<void> _exportToAndroidPhotos() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final flat = await _flattenCanvas(includeBg: true);
      final data = await flat.toByteData(format: ui.ImageByteFormat.png);
      flat.dispose();
      if (data == null) throw StateError('Unable to encode image.');
      final safeName = widget.project.title
          .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
          .trim();
      final fileName = '${safeName.isEmpty ? 'Brushly' : safeName}_${DateTime.now().millisecondsSinceEpoch}.png';
      await BrushlyStorage.saveToAndroidPhotos(
        bytes: data.buffer.asUint8List(),
        fileName: fileName,
      );
      messenger.showSnackBar(
        SnackBar(content: Text('Saved $fileName to Android Photos (Pictures/Brushly).')),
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
    if (_selectionPath != null) {
      c.save();
      c.clipPath(_selectionPath!);
    }
    if (layer.alphaLock) {
      c.saveLayer(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint());
      if (layer.image != null) c.drawImage(layer.image!, Offset.zero, Paint());
      paint.blendMode = ui.BlendMode.srcATop;
    }
    c.drawPath(path, paint);
    if (layer.alphaLock) c.restore();
    if (_selectionPath != null) c.restore();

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
    final p = Paint()
      ..color = isEraser
          ? Colors.transparent
          : _brushColor.withValues(alpha: (_brushOpacity * _activeBrush.opacity).clamp(0.05, 1.0).toDouble())
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = _brushSize
      ..blendMode = isEraser ? ui.BlendMode.clear : ui.BlendMode.srcOver;

    if (isBlur) {
      p.maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      p.color = _brushColor.withValues(alpha: 0.25);
    } else if (_activeBrush.hardness < 0.65 && !isEraser) {
      p.maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        (1.0 - _activeBrush.hardness) * (_brushSize * 0.35),
      );
    }
    return p;
  }

  Future<void> _onCanvasPanStart(DragStartDetails d) async {
    final pt = _grid.snap
        ? Offset(
            (d.localPosition.dx / _grid.spacing).round() * _grid.spacing,
            (d.localPosition.dy / _grid.spacing).round() * _grid.spacing,
          )
        : d.localPosition;

    if (_activeTool == StudioTool.eyedropper) {
      await _sampleColorAt(pt);
      return;
    }
    if (_activeTool == StudioTool.bucket) {
      _pushUndo();
      final fillRect = Path()..addRect(Offset.zero & _canvasSize);
      await _commitPathToActiveLayer(
        fillRect,
        Paint()
          ..color = _brushColor.withValues(alpha: _brushOpacity)
          ..style = PaintingStyle.fill,
      );
      return;
    }
    if (_activeTool == StudioTool.transform) {
      _strokeStart = pt;
      _pushUndo();
      return;
    }

    _pushUndo();
    _strokeStart = pt;
    _smoothedPt = pt;
    _currentStroke = [pt];
    setState(() {
      _previewPath = _buildPreviewPath();
    });
  }

  void _onCanvasPanUpdate(DragUpdateDetails d) {
    final raw = d.localPosition;
    if (_activeTool == StudioTool.transform && _strokeStart != null) {
      final delta = raw - _strokeStart!;
      _strokeStart = raw;
      setState(() {
        _activeLayer.offsetX += delta.dx;
        _activeLayer.offsetY += delta.dy;
      });
      return;
    }
    if (_strokeStart == null) return;

    var next = _stabilizer.method == StabilizerMethod.realTime && _smoothedPt != null
        ? GeometryUtils.stabilizePoint(_smoothedPt!, raw, _stabilizer.constant)
        : raw;

    if (_rulerMode != RulerMode.off) {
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
    setState(() {
      _previewPath = _buildPreviewPath();
    });
  }

  Future<void> _onCanvasPanEnd(DragEndDetails _) async {
    if (_activeTool == StudioTool.transform) {
      _strokeStart = null;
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
        _selectionPath = lasso;
        _previewPath = null;
        _currentStroke = [];
        _strokeStart = null;
      });
      return;
    }

    final finalPath = _buildFinalStrokePath();
    final paint = _buildActivePaint();
    if (_shapeMode != ShapeToolMode.off && _smartShape.filled) {
      paint.style = PaintingStyle.fill;
    }
    await _commitPathToActiveLayer(finalPath, paint);
    setState(() {
      _previewPath = null;
      _currentStroke = [];
      _strokeStart = null;
      _smoothedPt = null;
    });
  }

  Path _buildPreviewPath() {
    if (_currentStroke.isEmpty) return Path();
    if (_shapeMode != ShapeToolMode.off && _strokeStart != null) {
      return GeometryUtils.buildShapePath(
        _shapeMode,
        _strokeStart!,
        _currentStroke.last,
        cornerRadius: _smartShape.cornerRadius,
      );
    }
    return _buildSymmetryStrokePath(_currentStroke);
  }

  Path _buildFinalStrokePath() {
    if (_shapeMode != ShapeToolMode.off && _strokeStart != null && _currentStroke.isNotEmpty) {
      return GeometryUtils.buildShapePath(
        _shapeMode,
        _strokeStart!,
        _currentStroke.last,
        cornerRadius: _smartShape.cornerRadius,
      );
    }
    var pts = _currentStroke;
    if (_stabilizer.method == StabilizerMethod.after) {
      pts = GeometryUtils.smoothStrokeAfter(pts, _stabilizer.constant);
    }
    if (_smartShape.enabled && _activeTool == StudioTool.brush) {
      final smart = GeometryUtils.recognizeSmartShape(pts, _smartShape.tolerance);
      if (smart != null) return smart;
    }
    return _buildSymmetryStrokePath(pts);
  }

  Path _buildSymmetryStrokePath(List<Offset> pts) {
    final combined = Path();
    if (pts.isEmpty) return combined;
    final copies = GeometryUtils.expandSymmetry(
      pts.first,
      _symmetryMode,
      _canvasSize,
      radialDivisions: _radialDivisions,
    ).length;

    for (var copyIdx = 0; copyIdx < copies; copyIdx++) {
      final start = GeometryUtils.expandSymmetry(
        pts.first,
        _symmetryMode,
        _canvasSize,
        radialDivisions: _radialDivisions,
      )[copyIdx];
      combined.moveTo(start.dx, start.dy);
      for (var i = 1; i < pts.length; i++) {
        final p = GeometryUtils.expandSymmetry(
          pts[i],
          _symmetryMode,
          _canvasSize,
          radialDivisions: _radialDivisions,
        )[copyIdx];
        combined.lineTo(p.dx, p.dy);
      }
    }
    return combined;
  }

  Future<void> _sampleColorAt(Offset pt) async {
    final flat = await _flattenCanvas(includeBg: true);
    final data = await flat.toByteData(format: ui.ImageByteFormat.rawRgba);
    flat.dispose();
    if (data == null) return;
    final x = pt.dx.round().clamp(0, _canvasSize.width.round() - 1).toInt();
    final y = pt.dy.round().clamp(0, _canvasSize.height.round() - 1).toInt();
    final idx = (y * _canvasSize.width.round() + x) * 4;
    final r = data.getUint8(idx);
    final g = data.getUint8(idx + 1);
    final b = data.getUint8(idx + 2);
    final a = data.getUint8(idx + 3);
    setState(() {
      _brushColor = Color.fromARGB(a, r, g, b);
      _activeTool = StudioTool.brush;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Color sampled from canvas.'), duration: Duration(milliseconds: 900)),
      );
    }
  }

  Future<void> _applyFilterPreview() async {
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

    final matrix = <double>[
      (rw + sat) * con * inv, gw * con * inv, bw * con * inv, 0, bri + invOffset,
      rw * con * inv, (gw + sat) * con * inv, bw * con * inv, 0, bri + invOffset,
      rw * con * inv, gw * con * inv, (bw + sat) * con * inv, 0, bri + invOffset,
      0, 0, 0, 1, 0,
    ];

    final paint = Paint()..colorFilter = ColorFilter.matrix(matrix);
    if (_filters.blur > 0.2) {
      paint.imageFilter = ui.ImageFilter.blur(sigmaX: _filters.blur, sigmaY: _filters.blur);
    }
    c.drawImage(layer.image!, Offset.zero, paint);
    final pic = rec.endRecording();
    final out = await pic.toImage(w, h);
    pic.dispose();
    setState(() {
      _layers[_activeLayerIdx] = layer.copyMeta()..image = out;
    });
  }

  Future<void> _stampText(String text, double fontSize, bool bold) async {
    if (text.trim().isEmpty) return;
    _pushUndo();
    final w = _canvasSize.width.round();
    final h = _canvasSize.height.round();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    if (_activeLayer.image != null) {
      c.drawImage(_activeLayer.image!, Offset.zero, Paint());
    }
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: _brushColor,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: w * 0.85);
    tp.paint(c, Offset((w - tp.width) / 2, (h - tp.height) / 2));
    final pic = rec.endRecording();
    final out = await pic.toImage(w, h);
    pic.dispose();
    setState(() {
      _layers[_activeLayerIdx] = _activeLayer.copyMeta()..image = out;
    });
  }

  Future<void> _stampFrameDivider(int rows, int cols, double gutter, double border) async {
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

    return Scaffold(
      backgroundColor: stageColor,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Stack(
                children: [
                  // Main Canvas Stage
                  Positioned.fill(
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
                          child: Listener(
                            onPointerDown: (e) {
                              setState(() => _activePointers.add(e.pointer));
                            },
                            onPointerUp: (e) {
                              setState(() => _activePointers.remove(e.pointer));
                            },
                            onPointerCancel: (e) {
                              setState(() => _activePointers.remove(e.pointer));
                            },
                            child: GestureDetector(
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
                                    activePath: _previewPath,
                                    activePaint: _previewPath != null ? _buildActivePaint() : null,
                                    selectionPath: _selectionPath,
                                    marchingPhase: _marchingPhase,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Draggable Reference Window
                  if (_showRefWindow)
                    Positioned(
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
                    ),

                  // Top Bar
                  if (!_uiCollapsed)
                    Positioned(
                      top: 8,
                      left: 8,
                      right: 8,
                      child: Material(
                        color: scheme.surface.withValues(alpha: 0.94),
                        elevation: 2,
                        borderRadius: BorderRadius.circular(24),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: 'Undo',
                                icon: const Icon(Icons.undo),
                                onPressed: _undoStack.isEmpty ? null : _undo,
                              ),
                              IconButton(
                                tooltip: 'Redo',
                                icon: const Icon(Icons.redo),
                                onPressed: _redoStack.isEmpty ? null : _redo,
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                tooltip: 'View & Grid Settings',
                                icon: const Icon(Icons.tune),
                                onPressed: _openViewSettings,
                              ),
                              IconButton(
                                tooltip: 'Selection',
                                icon: const Icon(Icons.select_all),
                                onPressed: _openSelectionMenu,
                              ),
                              IconButton(
                                tooltip: 'Stabilizer & Fade',
                                icon: const Icon(Icons.gesture),
                                onPressed: _openStabilizerSheet,
                              ),
                              IconButton(
                                tooltip: 'Shape Tool',
                                icon: Icon(
                                  Icons.category_outlined,
                                  color: _shapeMode != ShapeToolMode.off ? scheme.primary : null,
                                ),
                                onPressed: _openShapeSheet,
                              ),
                              IconButton(
                                tooltip: 'Ruler & Symmetry',
                                icon: Icon(
                                  Icons.straighten,
                                  color: (_rulerMode != RulerMode.off || _symmetryMode != SymmetryMode.off)
                                      ? scheme.primary
                                      : null,
                                ),
                                onPressed: _openRulerSheet,
                              ),
                              IconButton(
                                tooltip: 'Materials',
                                icon: const Icon(Icons.texture),
                                onPressed: _openMaterialsSheet,
                              ),
                              IconButton(
                                tooltip: 'Save to Android Photos',
                                icon: const Icon(Icons.save_alt),
                                onPressed: _exportToAndroidPhotos,
                              ),
                            ],
                          ),
                        ),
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
                        if (!_uiCollapsed) ...[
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
                                      SizedBox(
                                        width: 44,
                                        child: Text(
                                          '${_brushSize.round()}px',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      IconButton(
                                        iconSize: 18,
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.remove_circle_outline),
                                        onPressed: () => setState(() => _brushSize = (_brushSize - 2).clamp(1.0, 200.0).toDouble()),
                                      ),
                                      Expanded(
                                        child: Slider(
                                          value: _brushSize.clamp(1.0, 200.0).toDouble(),
                                          min: 1,
                                          max: 200,
                                          onChanged: (v) => setState(() => _brushSize = v),
                                        ),
                                      ),
                                      IconButton(
                                        iconSize: 18,
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.add_circle_outline),
                                        onPressed: () => setState(() => _brushSize = (_brushSize + 2).clamp(1.0, 200.0).toDouble()),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      SizedBox(
                                        width: 44,
                                        child: Text(
                                          '${(_brushOpacity * 100).round()}%',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      IconButton(
                                        iconSize: 18,
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.remove_circle_outline),
                                        onPressed: () => setState(() => _brushOpacity = (_brushOpacity - 0.05).clamp(0.05, 1.0).toDouble()),
                                      ),
                                      Expanded(
                                        child: Slider(
                                          value: _brushOpacity.clamp(0.05, 1.0).toDouble(),
                                          min: 0.05,
                                          max: 1,
                                          onChanged: (v) => setState(() => _brushOpacity = v),
                                        ),
                                      ),
                                      IconButton(
                                        iconSize: 18,
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.add_circle_outline),
                                        onPressed: () => setState(() => _brushOpacity = (_brushOpacity + 0.05).clamp(0.05, 1.0).toDouble()),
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
                                IconButton(
                                  tooltip: 'Swap Brush/Eraser',
                                  icon: Icon(
                                    _activeTool == StudioTool.eraser ? Icons.cleaning_services : Icons.swap_horiz,
                                  ),
                                  onPressed: () => setState(() {
                                    _activeTool = _activeTool == StudioTool.eraser
                                        ? StudioTool.brush
                                        : StudioTool.eraser;
                                  }),
                                ),
                                IconButton(
                                  tooltip: 'Tools',
                                  icon: Icon(_toolIcon(_activeTool), color: scheme.primary),
                                  onPressed: _openToolPicker,
                                ),
                                InkWell(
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
                                      '${_brushSize.round()}',
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ),
                                InkWell(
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
                                IconButton(
                                  tooltip: _uiCollapsed ? 'Show UI' : 'Hide UI',
                                  icon: Icon(_uiCollapsed ? Icons.expand_less : Icons.expand_more),
                                  onPressed: () => setState(() => _uiCollapsed = !_uiCollapsed),
                                ),
                                IconButton(
                                  tooltip: 'Layers',
                                  icon: Badge(
                                    label: Text('${_layers.length}'),
                                    child: const Icon(Icons.layers_outlined),
                                  ),
                                  onPressed: _openLayersSheet,
                                ),
                                IconButton(
                                  tooltip: 'Save & Return to Canvases',
                                  icon: _saving
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(strokeWidth: 2),
                                        )
                                      : const Icon(Icons.arrow_back),
                                  onPressed: _saving ? null : _saveAndExit,
                                ),
                              ],
                            ),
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

  IconData _toolIcon(StudioTool t) => switch (t) {
        StudioTool.transform => Icons.open_with,
        StudioTool.magicWand => Icons.auto_awesome,
        StudioTool.lasso => Icons.gesture,
        StudioTool.filter => Icons.auto_fix_high,
        StudioTool.brush => Icons.brush,
        StudioTool.eraser => Icons.cleaning_services_outlined,
        StudioTool.smudge => Icons.blur_on,
        StudioTool.blur => Icons.water_drop_outlined,
        StudioTool.specialPen => Icons.star_outline,
        StudioTool.bucket => Icons.format_color_fill,
        StudioTool.vector => Icons.timeline,
        StudioTool.text => Icons.text_fields,
        StudioTool.frameDivider => Icons.grid_view,
        StudioTool.eyedropper => Icons.colorize,
        StudioTool.canvas => Icons.crop_rotate,
      };

  void _openToolPicker() {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: GridView.count(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.5,
          children: StudioTool.values.map((tool) {
            final selected = tool == _activeTool;
            return FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: selected
                    ? Theme.of(context).colorScheme.primaryContainer
                    : null,
              ),
              onPressed: () {
                Navigator.of(context).pop();
                if (tool == StudioTool.filter) {
                  _openFilterModal();
                } else if (tool == StudioTool.text) {
                  _openTextModal();
                } else if (tool == StudioTool.frameDivider) {
                  _openFrameModal();
                } else if (tool == StudioTool.canvas) {
                  _openViewSettings();
                } else {
                  setState(() => _activeTool = tool);
                }
              },
              icon: Icon(_toolIcon(tool), size: 18),
              label: Text(tool.label, style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis),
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
      builder: (_) => ColorPickerSheet(
        initialColor: _brushColor,
        palette: _palette,
        onColorChanged: (c) => setState(() => _brushColor = c),
        onSavePaletteColor: (c) => setState(() {
          final v = c.toARGB32();
          if (!_palette.contains(v)) _palette.add(v);
        }),
      ),
    );
  }

  void _openBrushLibrary() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => BrushLibrarySheet(
        brushes: _brushes,
        activeBrush: _activeBrush,
        brushColor: _brushColor,
        onSelectBrush: (b) => setState(() {
          _activeBrush = b;
          _brushSize = b.size;
          _brushOpacity = b.opacity;
          _activeTool = StudioTool.brush;
        }),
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
                  image: copy.image,
                ),
              );
              _activeLayerIdx++;
            });
            setSheetState(() {});
          },
          onDeleteLayer: () {
            if (_layers.length <= 1) return;
            _pushUndo();
            setState(() {
              _layers.removeAt(_activeLayerIdx);
              _activeLayerIdx = _activeLayerIdx.clamp(0, _layers.length - 1).toInt();
            });
            setSheetState(() {});
          },
          onMergeDown: () async {
            if (_activeLayerIdx <= 0) return;
            _pushUndo();
            final lower = _layers[_activeLayerIdx - 1];
            final upper = _layers[_activeLayerIdx];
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
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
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
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                label: const Text('Remove Selection'),
                onPressed: () {
                  setState(() => _selectionPath = null);
                  Navigator.of(context).pop();
                },
              ),
              ActionChip(
                label: const Text('Invert Selection'),
                onPressed: () {
                  if (_selectionPath != null) {
                    final full = Path()..addRect(Offset.zero & _canvasSize);
                    setState(() {
                      _selectionPath = Path.combine(PathOperation.difference, full, _selectionPath!);
                    });
                  }
                  Navigator.of(context).pop();
                },
              ),
              ActionChip(
                label: const Text('Select All'),
                onPressed: () {
                  setState(() => _selectionPath = Path()..addRect(Offset.zero & _canvasSize));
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
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Stabilizer', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 8),
                SegmentedButton<StabilizerMethod>(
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
                Row(
                  children: [
                    Text('Constant ${_stabilizer.constant}'),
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
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Force Fade Taper'),
                  value: _stabilizer.forceFade,
                  onChanged: (v) {
                    setState(() => _stabilizer.forceFade = v);
                    setS(() {});
                  },
                ),
                SegmentedButton<FadeShape>(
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
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Shape Tool', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ShapeToolMode.values.map((m) {
                    return ChoiceChip(
                      label: Text(m.label),
                      selected: _shapeMode == m,
                      onSelected: (_) {
                        setState(() => _shapeMode = m);
                        setS(() {});
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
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
    );
  }

  void _openRulerSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Ruler', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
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
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.65,
            builder: (_, ctrl) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Materials & Textures', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                  const SizedBox(height: 8),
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
                                        top: 2,
                                        right: 2,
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
                                          child: Icon(
                                            fav ? Icons.star : Icons.star_border,
                                            size: 18,
                                            color: fav ? Colors.amber : Colors.black54,
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        child: Container(
                                          color: Colors.black54,
                                          padding: const EdgeInsets.all(3),
                                          child: Text(
                                            pat.name,
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.white, fontSize: 10),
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
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('FX Filters', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                _fxRow('Brightness', _filters.brightness, -100, 100, (v) => setS(() => _filters.brightness = v)),
                _fxRow('Contrast', _filters.contrast, 0.2, 2.5, (v) => setS(() => _filters.contrast = v)),
                _fxRow('Saturation', _filters.saturation, 0, 2.5, (v) => setS(() => _filters.saturation = v)),
                _fxRow('Blur', _filters.blur, 0, 20, (v) => setS(() => _filters.blur = v)),
                Row(
                  children: [
                    FilterChip(
                      label: const Text('Grayscale'),
                      selected: _filters.grayscale,
                      onSelected: (v) => setS(() => _filters.grayscale = v),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('Invert'),
                      selected: _filters.invert,
                      onSelected: (v) => setS(() => _filters.invert = v),
                    ),
                    const Spacer(),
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

  void _openTextModal() {
    final ctrl = TextEditingController();
    var size = 48.0;
    var bold = true;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Text'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                decoration: const InputDecoration(labelText: 'Text', border: OutlineInputBorder()),
              ),
              Slider(min: 16, max: 160, value: size, onChanged: (v) => setS(() => size = v)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Bold'),
                value: bold,
                onChanged: (v) => setS(() => bold = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await _stampText(ctrl.text, size, bold);
              },
              child: const Text('Add'),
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
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Rows: $rows'),
              Slider(min: 1, max: 4, divisions: 3, value: rows.toDouble(), onChanged: (v) => setS(() => rows = v.round())),
              Text('Columns: $cols'),
              Slider(min: 1, max: 4, divisions: 3, value: cols.toDouble(), onChanged: (v) => setS(() => cols = v.round())),
            ],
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
}
