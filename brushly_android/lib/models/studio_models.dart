import 'dart:ui' as ui;

enum StudioTool {
  transform('Transform'),
  magicWand('Magic Wand'),
  lasso('Lasso'),
  filter('Filter'),
  brush('Brush'),
  eraser('Eraser'),
  smudge('Smudge'),
  blur('Blur'),
  liquify('Liquify'),
  bucket('Bucket'),
  text('Text'),
  frameDivider('Frame Divider'),
  eyedropper('Eyedropper'),
  canvas('Canvas');

  const StudioTool(this.label);
  final String label;
}

enum LiquifyMode {
  push('Push'),
  pinch('Pinch'),
  bloat('Bloat'),
  twirl('Twirl');

  const LiquifyMode(this.label);
  final String label;
}

enum BucketMode {
  fill('Fill'),
  linearGrad('Linear'),
  radialGrad('Radial');

  const BucketMode(this.label);
  final String label;
}

class GradientMapPreset {
  const GradientMapPreset({
    required this.id,
    required this.name,
    required this.stops,
  });

  final String id;
  final String name;
  /// Ordered ARGB stops from shadows (index 0) to highlights (last index).
  final List<int> stops;
}

const List<GradientMapPreset> kGradientMapPresets = [
  GradientMapPreset(id: 'none', name: 'None', stops: []),
  GradientMapPreset(
    id: 'sunset',
    name: 'Sunset',
    stops: [0xFF1B1464, 0xFF8E24AA, 0xFFFF5252, 0xFFFFB74D, 0xFFFFF8E1],
  ),
  GradientMapPreset(
    id: 'sepia',
    name: 'Sepia',
    stops: [0xFF21160F, 0xFF6B442A, 0xFFB0845D, 0xFFE5CAA8, 0xFFFFF6E5],
  ),
  GradientMapPreset(
    id: 'cyberpunk',
    name: 'Neon',
    stops: [0xFF0A0826, 0xFF3F1D85, 0xFFFF1E8E, 0xFF00E5FF, 0xFFEAFBFF],
  ),
  GradientMapPreset(
    id: 'ocean',
    name: 'Abyss',
    stops: [0xFF041421, 0xFF0D4768, 0xFF1A8D9A, 0xFF6CD4C5, 0xFFE8FCF8],
  ),
  GradientMapPreset(
    id: 'noir_gold',
    name: 'Noir Gold',
    stops: [0xFF0D0D10, 0xFF352F26, 0xFF9C7B3B, 0xFFE5C15D, 0xFFFFF7D6],
  ),
  GradientMapPreset(
    id: 'forest',
    name: 'Moss',
    stops: [0xFF0E1D14, 0xFF244A32, 0xFF53864E, 0xFFAEC874, 0xFFF4F8DF],
  ),
  GradientMapPreset(
    id: 'manga_red',
    name: 'Crimson',
    stops: [0xFF12080A, 0xFF5C111E, 0xFFC62839, 0xFFF28B82, 0xFFFFF2F2],
  ),
];

enum ShapeToolMode {
  off('OFF'),
  line('Line'),
  dashedLine('Dashed Line'),
  rectangle('Rectangle'),
  roundedRect('Rounded Rect'),
  circle('Circle'),
  ellipse('Ellipse'),
  triangle('Triangle'),
  rightTriangle('Right Tri'),
  diamond('Diamond'),
  pentagon('Pentagon'),
  hexagon('Hexagon'),
  octagon('Octagon'),
  star5('Star 5'),
  star8('Star 8'),
  heart('Heart'),
  cross('Cross'),
  arrow('Arrow'),
  doubleArrow('2-Way Arrow'),
  crescent('Crescent'),
  cloud('Cloud'),
  curve('Curve'),
  polyline('Polyline'),
  speechBubble('Speech'),
  thoughtBubble('Thought'),
  banner('Banner'),
  burst('Manga Burst');

  const ShapeToolMode(this.label);
  final String label;
}

enum SelectionCombineMode {
  replace('New'),
  add('Add'),
  subtract('Remove');

  const SelectionCombineMode(this.label);
  final String label;
}

class PendingTextOverlay {
  PendingTextOverlay({
    required this.text,
    required this.position,
    this.fontSize = 56,
    this.bold = true,
    this.color = const ui.Color(0xFF111827),
    this.rotation = 0,
    this.fontFamily = 'Poppins',
    this.isGoogleFont = false,
  });

  String text;
  ui.Offset position;
  double fontSize;
  bool bold;
  ui.Color color;
  double rotation;
  String fontFamily;
  bool isGoogleFont;
}

enum RulerMode {
  off('OFF'),
  straight('Straight'),
  circular('Circular'),
  elliptical('Elliptical'),
  radial('Radial');

  const RulerMode(this.label);
  final String label;
}

enum SymmetryMode {
  off('OFF'),
  vertical('Mirror V'),
  quad('Quad'),
  kaleidoscope('Radial'),
  perspective('Perspective'),
  isometric('Isometric');

  const SymmetryMode(this.label);
  final String label;
}

enum StabilizerMethod { realTime, after }

enum FadeShape { rounded, sharp }

enum CanvasBgMode { white, checkerLight, checkerDark, transparent }

enum ZoomDisplayMode { smooth, pixelated }

class StudioBlendMode {
  const StudioBlendMode(this.id, this.label, this.mode);
  final String id;
  final String label;
  final ui.BlendMode mode;
}

class BrushPreset {
  const BrushPreset({
    required this.id,
    required this.name,
    required this.category,
    required this.tab,
    required this.size,
    required this.opacity,
    required this.hardness,
    required this.spacing,
    this.flow = 1.0,
    this.jitter = 0.0,
    this.scatter = 0.0,
    this.taper = 0.15,
    this.grain = 0.0,
    this.isSpecial = false,
  });

  final String id;
  final String name;
  final String category;
  final String tab; // Basic | Custom | Featured
  final double size;
  final double opacity;
  final double hardness;
  final double spacing;
  final double flow;
  final double jitter;
  final double scatter;
  final double taper;
  final double grain;
  final bool isSpecial;

  BrushPreset copyWith({
    String? id,
    String? name,
    String? category,
    String? tab,
    double? size,
    double? opacity,
    double? hardness,
    double? spacing,
    double? flow,
    double? jitter,
    double? scatter,
    double? taper,
    double? grain,
    bool? isSpecial,
  }) {
    return BrushPreset(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      tab: tab ?? this.tab,
      size: size ?? this.size,
      opacity: opacity ?? this.opacity,
      hardness: hardness ?? this.hardness,
      spacing: spacing ?? this.spacing,
      flow: flow ?? this.flow,
      jitter: jitter ?? this.jitter,
      scatter: scatter ?? this.scatter,
      taper: taper ?? this.taper,
      grain: grain ?? this.grain,
      isSpecial: isSpecial ?? this.isSpecial,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'tab': tab,
        'size': size,
        'opacity': opacity,
        'hardness': hardness,
        'spacing': spacing,
        'flow': flow,
        'jitter': jitter,
        'scatter': scatter,
        'taper': taper,
        'grain': grain,
        'isSpecial': isSpecial,
      };

  factory BrushPreset.fromJson(Map<String, dynamic> json) => BrushPreset(
        id: json['id'] as String,
        name: json['name'] as String,
        category: json['category'] as String? ?? 'Simple',
        tab: json['tab'] as String? ?? 'Custom',
        size: (json['size'] as num?)?.toDouble() ?? 8,
        opacity: (json['opacity'] as num?)?.toDouble() ?? 1,
        hardness: (json['hardness'] as num?)?.toDouble() ?? 0.9,
        spacing: (json['spacing'] as num?)?.toDouble() ?? 0.12,
        flow: (json['flow'] as num?)?.toDouble() ?? 1.0,
        jitter: (json['jitter'] as num?)?.toDouble() ?? 0.0,
        scatter: (json['scatter'] as num?)?.toDouble() ?? 0.0,
        taper: (json['taper'] as num?)?.toDouble() ?? 0.15,
        grain: (json['grain'] as num?)?.toDouble() ?? 0.0,
        isSpecial: json['isSpecial'] as bool? ?? false,
      );
}

class CanvasPreset {
  const CanvasPreset({
    required this.id,
    required this.label,
    required this.group,
    required this.width,
    required this.height,
    required this.dpi,
    this.supportsDpi = false,
  });

  final String id;
  final String label;
  final String group; // illustration | print
  final int width;
  final int height;
  final int dpi;
  final bool supportsDpi;
}

class MaterialPattern {
  const MaterialPattern({
    required this.id,
    required this.name,
    required this.category,
    required this.colorA,
    required this.colorB,
    required this.kind,
    this.isGray = false,
  });

  final String id;
  final String name;
  final String category;
  final int colorA;
  final int colorB;
  final String kind; // wave | weave | dots | stripes | hex | diamond | stone | lattice | clouds
  final bool isGray;
}

class StabilizerSettings {
  StabilizerSettings({
    this.applyToBrush = false,
    this.method = StabilizerMethod.realTime,
    this.constant = 25,
    this.fastStrokes = 0,
    this.legacy = false,
    this.smoothEdges = true,
    this.speedAffectsWidth = true,
    this.speedSensitivity = 0.65,
    this.fadeApplyToBrush = false,
    this.forceFade = false,
    this.fadeStart = 40,
    this.fadeEnd = 40,
    this.fadeShape = FadeShape.rounded,
    this.stylusPressure = true,
    this.stylusOpacity = true,
    this.stylusTilt = true,
  });

  bool applyToBrush;
  StabilizerMethod method;
  int constant;
  int fastStrokes;
  bool legacy;
  bool smoothEdges;
  bool speedAffectsWidth;
  double speedSensitivity; // 0..1
  bool fadeApplyToBrush;
  bool forceFade;
  int fadeStart;
  int fadeEnd;
  FadeShape fadeShape;
  bool stylusPressure;
  bool stylusOpacity;
  bool stylusTilt;
}

class GridSettings {
  GridSettings({
    this.enabled = false,
    this.spacing = 64,
    this.subdivisions = 2,
    this.opacity = 0.25,
    this.snap = false,
    this.colorValue = 0xFF64748B,
  });

  bool enabled;
  double spacing;
  int subdivisions;
  double opacity;
  bool snap;
  int colorValue;
}

class MangaSettings {
  MangaSettings({
    this.enabled = false,
    this.bleed = 24,
    this.trim = 48,
    this.inner = 96,
  });

  bool enabled;
  double bleed;
  double trim;
  double inner;
}

class SmartShapeSettings {
  SmartShapeSettings({
    this.enabled = false,
    this.tolerance = 0.65,
    this.filled = false,
    this.cornerRadius = 24,
  });

  bool enabled;
  double tolerance;
  bool filled;
  double cornerRadius;
}

class FilterSettings {
  FilterSettings({
    this.brightness = 0,
    this.contrast = 1,
    this.saturation = 1,
    this.hueShift = 0,
    this.blur = 0,
    this.grayscale = false,
    this.invert = false,
    this.gradientMapId = 'none',
    this.gradientMapStrength = 1.0,
  });

  double brightness; // -100..100
  double contrast; // 0.2..2.5
  double saturation; // 0..2.5
  double hueShift; // -180..180 degrees
  double blur; // 0..24
  bool grayscale;
  bool invert;
  String gradientMapId;
  double gradientMapStrength; // 0..1

  void reset() {
    brightness = 0;
    contrast = 1;
    saturation = 1;
    hueShift = 0;
    blur = 0;
    grayscale = false;
    invert = false;
    gradientMapId = 'none';
    gradientMapStrength = 1.0;
  }
}

class StrokePoint {
  const StrokePoint(this.x, this.y, {this.pressure = 1.0});
  final double x;
  final double y;
  final double pressure;
}

class ProjectMeta {
  ProjectMeta({
    required this.id,
    required this.title,
    required this.width,
    required this.height,
    required this.dpi,
    required this.layerCount,
    required this.updatedAt,
    this.thumbnailPath,
  });

  final String id;
  String title;
  int width;
  int height;
  int dpi;
  int layerCount;
  int updatedAt;
  String? thumbnailPath;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'width': width,
        'height': height,
        'dpi': dpi,
        'layerCount': layerCount,
        'updatedAt': updatedAt,
        'thumbnailPath': thumbnailPath,
      };

  factory ProjectMeta.fromJson(Map<String, dynamic> json) => ProjectMeta(
        id: json['id'] as String,
        title: json['title'] as String? ?? 'Untitled Artwork',
        width: (json['width'] as num?)?.toInt() ?? 1080,
        height: (json['height'] as num?)?.toInt() ?? 1080,
        dpi: (json['dpi'] as num?)?.toInt() ?? 150,
        layerCount: (json['layerCount'] as num?)?.toInt() ?? 1,
        updatedAt: (json['updatedAt'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
        thumbnailPath: json['thumbnailPath'] as String?,
      );
}

class StudioLayer {
  StudioLayer({
    required this.id,
    required this.name,
    this.visible = true,
    this.opacity = 1.0,
    this.blendModeId = 'normal',
    this.clippingMask = false,
    this.alphaLock = false,
    this.locked = false,
    this.isReference = false,
    this.image,
    this.offsetX = 0,
    this.offsetY = 0,
    this.scale = 1.0,
    this.rotation = 0.0,
  });

  final String id;
  String name;
  bool visible;
  double opacity;
  String blendModeId;
  bool clippingMask;
  bool alphaLock;
  bool locked;
  bool isReference;
  ui.Image? image;
  double offsetX;
  double offsetY;
  double scale;
  double rotation;

  StudioLayer copyMeta() => StudioLayer(
        id: id,
        name: name,
        visible: visible,
        opacity: opacity,
        blendModeId: blendModeId,
        clippingMask: clippingMask,
        alphaLock: alphaLock,
        locked: locked,
        isReference: isReference,
        image: image,
        offsetX: offsetX,
        offsetY: offsetY,
        scale: scale,
        rotation: rotation,
      );
}
