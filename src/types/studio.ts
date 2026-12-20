export type BlendMode =
  | 'normal'
  | 'multiply'
  | 'screen'
  | 'overlay'
  | 'darken'
  | 'lighten'
  | 'color-dodge'
  | 'color-burn'
  | 'hard-light'
  | 'soft-light'
  | 'difference'
  | 'exclusion'
  | 'hue'
  | 'saturation'
  | 'color'
  | 'luminosity';

export type BackgroundStyle = 'white' | 'checker-light' | 'checker-dark' | 'transparent';

export type ToolId =
  | 'brush'
  | 'eraser'
  | 'transform'
  | 'magic-wand'
  | 'lasso'
  | 'filter'
  | 'smudge'
  | 'blur'
  | 'special-pen'
  | 'bucket'
  | 'vector'
  | 'text'
  | 'frame-divider'
  | 'eyedropper'
  | 'canvas';

export type ShapeToolId =
  | 'off'
  | 'line'
  | 'rect'
  | 'circle'
  | 'polygon'
  | 'arrow'
  | 'oval'
  | 'rounded-rect'
  | 'curve'
  | 'polyline'
  | 'speech-bubble';

export type RulerType = 'off' | 'straight' | 'circle' | 'ellipse' | 'radial';

export type SymmetryType =
  | 'off'
  | 'mirror-v'
  | 'mirror-quad'
  | 'kaleidoscope'
  | 'perspective'
  | 'isometric';

export type BrushCategory =
  | 'All'
  | 'Simple'
  | 'Sketch'
  | 'Comic'
  | 'Ink'
  | 'Vector'
  | 'Airbrush'
  | 'Watercolor (Flat)'
  | 'Watercolor (Texture)'
  | 'Paint'
  | 'Markers';

export type BrushTab = 'basic' | 'custom' | 'featured';

export type BrushTipShape =
  | 'round'
  | 'flat'
  | 'chisel'
  | 'spray'
  | 'pencil'
  | 'star'
  | 'calligraphy'
  | 'dot-screen';

export interface BrushPreset {
  id: string;
  name: string;
  category: Exclude<BrushCategory, 'All'>;
  tab: BrushTab;
  defaultSize: number;
  minSize: number;
  maxSize: number;
  opacity: number; // 0..1
  flow: number; // 0..1
  hardness: number; // 0..1
  spacing: number; // 0.04..0.6
  jitterPosition: number; // 0..1
  jitterSize: number; // 0..1
  jitterOpacity: number; // 0..1
  angle: number; // radians
  roundness: number; // 0.15..1
  tip: BrushTipShape;
  taperStart: number; // 0..1
  taperEnd: number; // 0..1
  textureStrength: number; // 0..1
  blendMode?: GlobalCompositeOperation;
  isCustom?: boolean;
  locked?: boolean;
}

export interface StabilizerConfig {
  perBrush: boolean;
  method: 'realtime' | 'after';
  constant: number; // 0..100
  fastStrokes: number; // 0..100
  legacy: boolean;
}

export interface FadeConfig {
  perBrush: boolean;
  forceFade: boolean;
  startLength: number; // 0..100 %
  endLength: number; // 0..100 %
  shape: 'rounded' | 'linear';
}

export interface SmartShapeSettings {
  enabled: boolean;
  tolerance: number; // 0..100
  filled: boolean;
  cornerRadius: number; // 0..64 px
  polygonSides: number; // 3..12
}

export interface RulerConfig {
  type: RulerType;
  symmetry: SymmetryType;
  rulerColor: string;
  symmetryColor: string;
  x: number; // normalized 0..1
  y: number; // normalized 0..1
  angle: number; // degrees
  radiusX: number; // normalized of min(w,h)
  radiusY: number; // normalized of min(w,h)
  divisions: number; // for kaleidoscope
}

export interface GridSettings {
  enabled: boolean;
  spacing: number; // px
  subdivisions: number;
  color: string;
  opacity: number; // 0..1
  snap: boolean;
}

export interface MangaSettings {
  enabled: boolean;
  bleedPx: number;
  trimPx: number;
  innerMarginPx: number;
  color: string;
}

export interface ViewSettings {
  referenceWindow: boolean;
  referenceImageDataUrl: string | null;
  grid: GridSettings;
  manga: MangaSettings;
  displayZoomMode: 'smooth' | 'pixelated';
}

export interface LayerRecord {
  id: string;
  name: string;
  visible: boolean;
  opacity: number; // 0..100
  blendMode: BlendMode;
  alphaLock: boolean;
  clippingMask: boolean;
  dataUrl?: string; // persisted PNG blob data URL
}

export interface ProjectFolder {
  id: string;
  name: string;
  createdAt: number;
}

export interface ProjectMeta {
  id: string;
  title: string;
  width: number;
  height: number;
  dpi: number;
  folderId: string | null;
  backgroundStyle: BackgroundStyle;
  layerCount: number;
  thumbnailUrl: string;
  createdAt: number;
  updatedAt: number;
}

export interface StoredProjectData {
  projectId: string;
  layers: LayerRecord[];
}

export interface CanvasPreset {
  id: string;
  label: string;
  group: 'illustration' | 'print';
  width: number;
  height: number;
  dpi: number;
  supportsDpi?: boolean;
  icon: 'custom' | 'phone' | 'square' | 'portrait' | 'vertical' | 'banner' | 'stamp' | 'manga' | 'paper';
}

export interface MaterialCategory {
  id: string;
  name: string;
  countLabel: number;
  mode: 'color' | 'gray';
  group: 'japanese' | 'cloth' | 'patterns' | 'geometry' | 'material';
  items: MaterialItem[];
}

export interface MaterialItem {
  id: string;
  categoryId: string;
  name: string;
  variant: number;
  primary: string;
  secondary: string;
  accent: string;
  motif: string;
}

export interface FilterSettings {
  brightness: number; // -100..100
  contrast: number; // -100..100
  hue: number; // -180..180
  saturation: number; // -100..100
  blur: number; // 0..20
  sharpen: number; // 0..100
  posterize: number; // 0 (off) or 2..16
  pixelate: number; // 1 (off) or 2..32
  vignette: number; // 0..100
  noise: number; // 0..100
  grayscale: boolean;
  invert: boolean;
}

export interface TextPlacementConfig {
  text: string;
  fontFamily: string;
  fontSize: number;
  bold: boolean;
  italic: boolean;
  align: 'left' | 'center' | 'right';
  color: string;
  outlineEnabled: boolean;
  outlineColor: string;
  outlineWidth: number;
}

export interface SelectionState {
  active: boolean;
  label: string;
}

export interface StrokePoint {
  x: number;
  y: number;
  pressure: number;
  time: number;
}

export type ActiveTopPopover =
  | null
  | 'view'
  | 'selection'
  | 'stabilizer'
  | 'shape'
  | 'ruler'
  | 'materials';

export type ActiveBottomPanel = null | 'tools' | 'brushes' | 'color' | 'layers';
