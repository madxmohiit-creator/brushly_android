import { Check, X } from 'lucide-react';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type {
  ActiveBottomPanel,
  ActiveTopPopover,
  BackgroundStyle,
  BlendMode,
  BrushPreset,
  FadeConfig,
  FilterSettings,
  LayerRecord,
  MaterialItem,
  ProjectMeta,
  RulerConfig,
  SelectionState,
  ShapeToolId,
  SmartShapeSettings,
  StabilizerConfig,
  StrokePoint,
  TextPlacementConfig,
  ToolId,
  ViewSettings,
} from '../types/studio';
import { clamp, rgbToHex } from '../utils/color';
import {
  computeFadeMultiplier,
  detectSmartShape,
  distance,
  getSymmetryPoints,
  smoothPointRealTime,
  smoothPointsAfter,
  snapPointToRuler,
  uid,
  type Point2D,
} from '../utils/geometry';
import { renderMaterialTile } from '../utils/materials';
import {
  BLEND_MODES,
  DEFAULT_FADE,
  DEFAULT_RULER,
  DEFAULT_SMART_SHAPE,
  DEFAULT_STABILIZER,
  DEFAULT_VIEW_SETTINGS,
} from '../utils/presets';
import {
  applyFiltersToCanvas,
  drawBrushDab,
  expandOrContractMask,
  floodFillLayer,
  invertCanvasColors,
  invertSelectionMask,
  magicWandSelect,
  maskHasPixels,
  selectByColorRange,
  selectByOpacity,
} from '../utils/rasterOps';
import { loadProjectLayers, saveProject } from '../utils/storage';
import { BrushPanel } from './BrushPanel';
import { ColorPickerPanel } from './ColorPickerPanel';
import { LayerPanel } from './LayerPanel';
import { ReferenceWindow } from './ReferenceWindow';
import { StudioBottomBar } from './StudioBottomBar';
import {
  CanvasResizeModal,
  ExportModal,
  FilterModal,
  FrameDividerModal,
  TextModal,
} from './StudioModals';
import { StudioPopovers } from './StudioPopovers';
import { StudioTopBar } from './StudioTopBar';
import { ToolPickerPopover } from './ToolPickerPopover';

interface StudioEditorProps {
  project: ProjectMeta;
  brushes: BrushPreset[];
  palette: string[];
  darkMode: boolean;
  onToggleDarkMode: () => void;
  onDuplicateBrush: (brush: BrushPreset) => void;
  onUpdateBrush: (brush: BrushPreset) => void;
  onDeleteCustomBrush: (id: string) => void;
  onAddPaletteColor: (hex: string) => void;
  onRemovePaletteColor: (hex: string) => void;
  favoriteMaterials: string[];
  historyMaterials: string[];
  onToggleFavoriteMaterial: (id: string) => void;
  onRecordMaterialHistory: (id: string) => void;
  onProjectSaved: (updatedMeta: ProjectMeta) => void;
  onBackToGallery: () => void;
  onToast: (msg: string) => void;
}

interface HistorySnapshot {
  width: number;
  height: number;
  layers: LayerRecord[];
  activeLayerId: string;
}

const MAX_HISTORY = 22;

function getBlendOp(mode: BlendMode): GlobalCompositeOperation {
  return BLEND_MODES.find((b) => b.value === mode)?.css ?? 'source-over';
}

function loadImage(src: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = (e) => reject(e);
    img.src = src;
  });
}

function drawShapeGeometry(
  ctx: CanvasRenderingContext2D,
  kind: Exclude<ShapeToolId, 'off'>,
  start: Point2D,
  end: Point2D,
  color: string,
  lineWidth: number,
  opacity: number,
  settings: SmartShapeSettings,
  polyPoints?: Point2D[],
) {
  ctx.save();
  ctx.strokeStyle = color;
  ctx.fillStyle = color;
  ctx.lineWidth = Math.max(1, lineWidth);
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  ctx.globalAlpha = clamp(opacity, 0.01, 1);

  const minX = Math.min(start.x, end.x);
  const minY = Math.min(start.y, end.y);
  const w = Math.abs(end.x - start.x);
  const h = Math.abs(end.y - start.y);
  const cx = (start.x + end.x) / 2;
  const cy = (start.y + end.y) / 2;

  ctx.beginPath();

  if (kind === 'line') {
    ctx.moveTo(start.x, start.y);
    ctx.lineTo(end.x, end.y);
    ctx.stroke();
    ctx.restore();
    return;
  }

  if (kind === 'arrow') {
    const angle = Math.atan2(end.y - start.y, end.x - start.x);
    const head = Math.max(14, lineWidth * 4);
    ctx.moveTo(start.x, start.y);
    ctx.lineTo(end.x, end.y);
    ctx.moveTo(end.x, end.y);
    ctx.lineTo(end.x - head * Math.cos(angle - Math.PI / 6), end.y - head * Math.sin(angle - Math.PI / 6));
    ctx.moveTo(end.x, end.y);
    ctx.lineTo(end.x - head * Math.cos(angle + Math.PI / 6), end.y - head * Math.sin(angle + Math.PI / 6));
    ctx.stroke();
    ctx.restore();
    return;
  }

  if (kind === 'rect') {
    ctx.rect(minX, minY, w, h);
  } else if (kind === 'rounded-rect') {
    const r = Math.min(settings.cornerRadius, w / 2, h / 2);
    ctx.roundRect(minX, minY, w, h, r);
  } else if (kind === 'circle') {
    const r = Math.max(w, h) / 2;
    ctx.arc(start.x + (end.x >= start.x ? r : -r), start.y + (end.y >= start.y ? r : -r), r, 0, Math.PI * 2);
  } else if (kind === 'oval') {
    ctx.ellipse(cx, cy, Math.max(1, w / 2), Math.max(1, h / 2), 0, 0, Math.PI * 2);
  } else if (kind === 'polygon') {
    const sides = clamp(Math.round(settings.polygonSides), 3, 12);
    const r = Math.max(4, Math.hypot(w, h) / 2);
    for (let i = 0; i < sides; i++) {
      const a = (i * Math.PI * 2) / sides - Math.PI / 2;
      const px = cx + Math.cos(a) * r;
      const py = cy + Math.sin(a) * r;
      if (i === 0) ctx.moveTo(px, py);
      else ctx.lineTo(px, py);
    }
    ctx.closePath();
  } else if (kind === 'curve') {
    const cpx = (start.x + end.x) / 2 - (end.y - start.y) * 0.35;
    const cpy = (start.y + end.y) / 2 + (end.x - start.x) * 0.35;
    ctx.moveTo(start.x, start.y);
    ctx.quadraticCurveTo(cpx, cpy, end.x, end.y);
    ctx.stroke();
    ctx.restore();
    return;
  } else if (kind === 'polyline') {
    const pts = polyPoints && polyPoints.length > 1 ? polyPoints : [start, { x: (start.x + end.x) / 2, y: start.y }, end];
    ctx.moveTo(pts[0].x, pts[0].y);
    for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i].x, pts[i].y);
    ctx.stroke();
    ctx.restore();
    return;
  } else if (kind === 'speech-bubble') {
    const rx = Math.max(8, w / 2);
    const ry = Math.max(8, h * 0.42);
    const bcy = minY + ry;
    ctx.ellipse(cx, bcy, rx, ry, 0, Math.PI * 0.62, Math.PI * 2.42);
    ctx.lineTo(cx - rx * 0.28, minY + h);
    ctx.closePath();
  }

  if (settings.filled) ctx.fill();
  ctx.stroke();
  ctx.restore();
}

export function StudioEditor({
  project,
  brushes,
  palette,
  darkMode,
  onToggleDarkMode,
  onDuplicateBrush,
  onUpdateBrush,
  onDeleteCustomBrush,
  onAddPaletteColor,
  onRemovePaletteColor,
  favoriteMaterials,
  historyMaterials,
  onToggleFavoriteMaterial,
  onRecordMaterialHistory,
  onProjectSaved,
  onBackToGallery,
  onToast,
}: StudioEditorProps) {
  const [canvasW, setCanvasW] = useState(project.width);
  const [canvasH, setCanvasH] = useState(project.height);
  const [backgroundStyle, setBackgroundStyle] = useState<BackgroundStyle>(project.backgroundStyle);
  const [layers, setLayers] = useState<LayerRecord[]>([]);
  const [activeLayerId, setActiveLayerId] = useState('');
  const [loading, setLoading] = useState(true);

  // Tools & UI state
  const [activeTool, setActiveTool] = useState<ToolId>('brush');
  const [activeBrushId, setActiveBrushId] = useState(brushes[0].id);
  const [brushSize, setBrushSize] = useState(8);
  const [brushOpacity, setBrushOpacity] = useState(100);
  const [color, setColor] = useState('#181C24');
  const [previousColor, setPreviousColor] = useState('#2554D9');

  const [activeTopPopover, setActiveTopPopover] = useState<ActiveTopPopover>(null);
  const [activeBottomPanel, setActiveBottomPanel] = useState<ActiveBottomPanel>(null);
  const [uiCollapsed, setUiCollapsed] = useState(false);

  // Popover configs
  const [viewSettings, setViewSettings] = useState<ViewSettings>(DEFAULT_VIEW_SETTINGS);
  const [stabilizer, setStabilizer] = useState<StabilizerConfig>(DEFAULT_STABILIZER);
  const [fade, setFade] = useState<FadeConfig>(DEFAULT_FADE);
  const [shapeTool, setShapeTool] = useState<ShapeToolId>('off');
  const [smartShape, setSmartShape] = useState<SmartShapeSettings>(DEFAULT_SMART_SHAPE);
  const [ruler, setRuler] = useState<RulerConfig>(DEFAULT_RULER);

  // Modals
  const [filterModalOpen, setFilterModalOpen] = useState(false);
  const [textModalOpen, setTextModalOpen] = useState(false);
  const [resizeModalOpen, setResizeModalOpen] = useState(false);
  const [frameModalOpen, setFrameModalOpen] = useState(false);
  const [exportModalOpen, setExportModalOpen] = useState(false);

  // Selection & Clipboard
  const [selectionState, setSelectionState] = useState<SelectionState>({ active: false, label: 'No Selection' });
  const selectionMaskRef = useRef<Uint8Array | null>(null);
  const clipboardCanvasRef = useRef<HTMLCanvasElement | null>(null);
  const [hasClipboard, setHasClipboard] = useState(false);

  // Transform state (active layer offset/scale)
  const [transformState, setTransformState] = useState<{
    active: boolean;
    tx: number;
    ty: number;
    scale: number;
  }>({ active: false, tx: 0, ty: 0, scale: 1 });
  const transformOrigRef = useRef<HTMLCanvasElement | null>(null);

  // Viewport transform (zoom & pan)
  const stageRef = useRef<HTMLDivElement>(null);
  const displayCanvasRef = useRef<HTMLCanvasElement>(null);
  const overlayCanvasRef = useRef<HTMLCanvasElement>(null);
  const layerCanvasMapRef = useRef<Map<string, HTMLCanvasElement>>(new Map());
  const strokeTempRef = useRef<HTMLCanvasElement | null>(null);
  const smudgeStampRef = useRef<HTMLCanvasElement | null>(null);

  const [zoom, setZoom] = useState(0.5);
  const [pan, setPan] = useState({ x: 0, y: 0 });
  const [spaceDown, setSpaceDown] = useState(false);

  // History
  const [history, setHistory] = useState<HistorySnapshot[]>([]);
  const [historyIdx, setHistoryIdx] = useState(-1);

  // Thumbs for Layer panel & Reference window
  const [compositeThumbUrl, setCompositeThumbUrl] = useState(project.thumbnailUrl || '');
  const [layerThumbs, setLayerThumbs] = useState<Record<string, string>>({});

  // Stroke tracking refs
  const isDrawingRef = useRef(false);
  const isPanningRef = useRef(false);
  const panStartRef = useRef<{ x: number; y: number; origX: number; origY: number } | null>(null);
  const rawPointsRef = useRef<StrokePoint[]>([]);
  const smoothedPointsRef = useRef<StrokePoint[]>([]);
  const shapeStartRef = useRef<Point2D | null>(null);
  const shapeEndRef = useRef<Point2D | null>(null);
  const lassoPointsRef = useRef<Point2D[]>([]);
  const saveTimerRef = useRef<number | null>(null);
  const prevToolRef = useRef<ToolId>('brush');
  const marchOffsetRef = useRef(0);

  const activeBrush = useMemo(
    () => brushes.find((b) => b.id === activeBrushId) ?? brushes[0],
    [brushes, activeBrushId],
  );

  // Fit canvas to stage nicely
  const fitCanvasToViewport = useCallback(
    (w: number, h: number) => {
      const stage = stageRef.current;
      const vw = stage ? stage.clientWidth : window.innerWidth;
      const vh = stage ? stage.clientHeight : window.innerHeight;
      const padX = 48;
      const padY = 175;
      const z = Math.min((vw - padX) / w, (vh - padY) / h, 1.5);
      setZoom(clamp(z, 0.1, 4));
      setPan({ x: 0, y: -14 });
    },
    [],
  );

  // Ensure an offscreen canvas exists for a layer ID
  const getOrCreateLayerCanvas = useCallback(
    (id: string, w = canvasW, h = canvasH): HTMLCanvasElement => {
      let c = layerCanvasMapRef.current.get(id);
      if (!c) {
        c = document.createElement('canvas');
        c.width = w;
        c.height = h;
        layerCanvasMapRef.current.set(id, c);
      } else if (c.width !== w || c.height !== h) {
        const copy = document.createElement('canvas');
        copy.width = w;
        copy.height = h;
        copy.getContext('2d')?.drawImage(c, 0, 0);
        c.width = w;
        c.height = h;
        c.getContext('2d')?.drawImage(copy, 0, 0);
      }
      return c;
    },
    [canvasW, canvasH],
  );

  // Composite all visible layers onto the display canvas
  const renderComposite = useCallback(
    (previewLayerId?: string, showStrokePreview = false) => {
      const dc = displayCanvasRef.current;
      if (!dc) return;
      if (dc.width !== canvasW) dc.width = canvasW;
      if (dc.height !== canvasH) dc.height = canvasH;
      const ctx = dc.getContext('2d');
      if (!ctx) return;

      ctx.clearRect(0, 0, canvasW, canvasH);

      if (backgroundStyle === 'white') {
        ctx.fillStyle = '#FFFFFF';
        ctx.fillRect(0, 0, canvasW, canvasH);
      }

      const scratch = document.createElement('canvas');
      scratch.width = canvasW;
      scratch.height = canvasH;
      const sctx = scratch.getContext('2d')!;

      for (let i = 0; i < layers.length; i++) {
        const layer = layers[i];
        if (!layer.visible) continue;
        const lc = layerCanvasMapRef.current.get(layer.id);
        if (!lc) continue;

        ctx.save();
        ctx.globalAlpha = clamp(layer.opacity / 100, 0, 1);
        ctx.globalCompositeOperation = getBlendOp(layer.blendMode);

        // If clipping mask to previous layer, mask using previous layer's alpha
        if (layer.clippingMask && i > 0) {
          const baseLayer = layers[i - 1];
          const baseCanvas = layerCanvasMapRef.current.get(baseLayer.id);
          if (baseCanvas) {
            sctx.clearRect(0, 0, canvasW, canvasH);
            sctx.globalCompositeOperation = 'source-over';
            sctx.drawImage(baseCanvas, 0, 0);
            sctx.globalCompositeOperation = 'source-in';
            sctx.drawImage(lc, 0, 0);
            if (showStrokePreview && previewLayerId === layer.id && strokeTempRef.current) {
              sctx.drawImage(strokeTempRef.current, 0, 0);
            }
            ctx.drawImage(scratch, 0, 0);
            ctx.restore();
            continue;
          }
        }

        ctx.drawImage(lc, 0, 0);

        if (showStrokePreview && previewLayerId === layer.id && strokeTempRef.current) {
          ctx.globalCompositeOperation =
            activeTool === 'eraser' ? 'destination-out' : getBlendOp(layer.blendMode);
          ctx.drawImage(strokeTempRef.current, 0, 0);
        }

        ctx.restore();
      }
    },
    [layers, canvasW, canvasH, backgroundStyle, activeTool],
  );

  // Render Grid, Manga guides, Rulers, Symmetry axes, Shape preview, Lasso & Marching Ants
  const renderOverlay = useCallback(() => {
    const oc = overlayCanvasRef.current;
    if (!oc) return;
    if (oc.width !== canvasW) oc.width = canvasW;
    if (oc.height !== canvasH) oc.height = canvasH;
    const ctx = oc.getContext('2d');
    if (!ctx) return;
    ctx.clearRect(0, 0, canvasW, canvasH);

    // Grid overlay
    if (viewSettings.grid.enabled) {
      const sp = Math.max(12, viewSettings.grid.spacing);
      ctx.save();
      ctx.strokeStyle = viewSettings.grid.color;
      ctx.globalAlpha = viewSettings.grid.opacity;
      ctx.lineWidth = Math.max(1, 1.5 / zoom);
      ctx.beginPath();
      for (let x = sp; x < canvasW; x += sp) {
        ctx.moveTo(x, 0);
        ctx.lineTo(x, canvasH);
      }
      for (let y = sp; y < canvasH; y += sp) {
        ctx.moveTo(0, y);
        ctx.lineTo(canvasW, y);
      }
      ctx.stroke();
      ctx.restore();
    }

    // Manga Manuscript guides
    if (viewSettings.manga.enabled) {
      const { bleedPx, trimPx, innerMarginPx, color: mc } = viewSettings.manga;
      ctx.save();
      ctx.strokeStyle = mc;
      ctx.lineWidth = Math.max(1.5, 2 / zoom);
      if (bleedPx > 0) {
        ctx.setLineDash([8 / zoom, 6 / zoom]);
        ctx.strokeRect(bleedPx, bleedPx, canvasW - bleedPx * 2, canvasH - bleedPx * 2);
      }
      ctx.setLineDash([]);
      ctx.strokeRect(trimPx, trimPx, canvasW - trimPx * 2, canvasH - trimPx * 2);
      ctx.globalAlpha = 0.6;
      ctx.strokeRect(
        innerMarginPx,
        innerMarginPx,
        canvasW - innerMarginPx * 2,
        canvasH - innerMarginPx * 2,
      );
      ctx.restore();
    }

    // Active Drawing Ruler
    const rcx = ruler.x * canvasW;
    const rcy = ruler.y * canvasH;
    if (ruler.type !== 'off') {
      ctx.save();
      ctx.strokeStyle = ruler.rulerColor;
      ctx.lineWidth = Math.max(1.5, 2 / zoom);
      ctx.setLineDash([10 / zoom, 6 / zoom]);
      const rad = (ruler.angle * Math.PI) / 180;
      if (ruler.type === 'straight') {
        const len = Math.hypot(canvasW, canvasH);
        ctx.beginPath();
        ctx.moveTo(rcx - Math.cos(rad) * len, rcy - Math.sin(rad) * len);
        ctx.lineTo(rcx + Math.cos(rad) * len, rcy + Math.sin(rad) * len);
        ctx.stroke();
      } else if (ruler.type === 'circle') {
        const r = Math.min(canvasW, canvasH) * 0.3;
        ctx.beginPath();
        ctx.arc(rcx, rcy, r, 0, Math.PI * 2);
        ctx.stroke();
      } else if (ruler.type === 'ellipse') {
        const minS = Math.min(canvasW, canvasH);
        ctx.beginPath();
        ctx.ellipse(rcx, rcy, ruler.radiusX * minS, ruler.radiusY * minS, rad, 0, Math.PI * 2);
        ctx.stroke();
      } else if (ruler.type === 'radial') {
        const len = Math.hypot(canvasW, canvasH);
        ctx.beginPath();
        for (let i = 0; i < 16; i++) {
          const a = (i * Math.PI * 2) / 16;
          ctx.moveTo(rcx, rcy);
          ctx.lineTo(rcx + Math.cos(a) * len, rcy + Math.sin(a) * len);
        }
        ctx.stroke();
      }
      ctx.setLineDash([]);
      ctx.fillStyle = ruler.rulerColor;
      ctx.beginPath();
      ctx.arc(rcx, rcy, 6 / zoom, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }

    // Symmetry Ruler Overlay
    if (ruler.symmetry !== 'off') {
      ctx.save();
      ctx.strokeStyle = ruler.symmetryColor;
      ctx.lineWidth = Math.max(1.5, 2 / zoom);
      ctx.setLineDash([8 / zoom, 6 / zoom]);
      ctx.beginPath();
      if (ruler.symmetry === 'mirror-v') {
        ctx.moveTo(rcx, 0);
        ctx.lineTo(rcx, canvasH);
      } else if (ruler.symmetry === 'mirror-quad') {
        ctx.moveTo(rcx, 0);
        ctx.lineTo(rcx, canvasH);
        ctx.moveTo(0, rcy);
        ctx.lineTo(canvasW, rcy);
      } else if (ruler.symmetry === 'kaleidoscope') {
        const len = Math.hypot(canvasW, canvasH);
        const count = clamp(Math.round(ruler.divisions), 3, 16);
        for (let i = 0; i < count; i++) {
          const a = (i * Math.PI * 2) / count;
          ctx.moveTo(rcx, rcy);
          ctx.lineTo(rcx + Math.cos(a) * len, rcy + Math.sin(a) * len);
        }
      } else if (ruler.symmetry === 'perspective') {
        const len = Math.hypot(canvasW, canvasH);
        for (let i = 0; i < 12; i++) {
          const a = (i * Math.PI * 2) / 12;
          ctx.moveTo(rcx, rcy);
          ctx.lineTo(rcx + Math.cos(a) * len, rcy + Math.sin(a) * len);
        }
        ctx.moveTo(0, rcy);
        ctx.lineTo(canvasW, rcy);
      } else if (ruler.symmetry === 'isometric') {
        const step = Math.max(60, Math.min(canvasW, canvasH) / 12);
        const slope = Math.tan(Math.PI / 6);
        for (let y = -canvasH; y < canvasH * 2; y += step) {
          ctx.moveTo(0, y);
          ctx.lineTo(canvasW, y + canvasW * slope);
          ctx.moveTo(0, y);
          ctx.lineTo(canvasW, y - canvasW * slope);
        }
      }
      ctx.stroke();
      ctx.restore();
    }

    // Live Shape Drag Preview
    if (isDrawingRef.current && shapeTool !== 'off' && shapeStartRef.current && shapeEndRef.current) {
      drawShapeGeometry(
        ctx,
        shapeTool,
        shapeStartRef.current,
        shapeEndRef.current,
        color,
        brushSize,
        brushOpacity / 100,
        smartShape,
        rawPointsRef.current,
      );
    }

    // Live Lasso Preview
    if (isDrawingRef.current && activeTool === 'lasso' && lassoPointsRef.current.length > 1) {
      const pts = lassoPointsRef.current;
      ctx.save();
      ctx.strokeStyle = '#2554D9';
      ctx.fillStyle = 'rgba(37, 84, 217, 0.12)';
      ctx.lineWidth = Math.max(1.5, 2 / zoom);
      ctx.setLineDash([6 / zoom, 4 / zoom]);
      ctx.beginPath();
      ctx.moveTo(pts[0].x, pts[0].y);
      for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i].x, pts[i].y);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
      ctx.restore();
    }

    // Selection Marching Ants (sampled edge render for speed)
    const mask = selectionMaskRef.current;
    if (mask) {
      const step = Math.max(1, Math.floor(Math.max(canvasW, canvasH) / 480));
      ctx.save();
      ctx.fillStyle = 'rgba(236, 72, 153, 0.12)';
      for (let y = 0; y < canvasH; y += step * 2) {
        for (let x = 0; x < canvasW; x += step * 2) {
          if (mask[y * canvasW + x]) {
            ctx.fillRect(x, y, step * 2, step * 2);
          }
        }
      }
      ctx.fillStyle = marchOffsetRef.current % 2 === 0 ? '#181C24' : '#FFFFFF';
      for (let y = step; y < canvasH - step; y += step) {
        for (let x = step; x < canvasW - step; x += step) {
          const i = y * canvasW + x;
          if (!mask[i]) continue;
          const isEdge =
            !mask[i - step] ||
            !mask[i + step] ||
            !mask[i - step * canvasW] ||
            !mask[i + step * canvasW];
          if (isEdge) {
            ctx.fillRect(x, y, step, step);
          }
        }
      }
      ctx.restore();
    }
  }, [
    canvasW,
    canvasH,
    viewSettings,
    ruler,
    zoom,
    shapeTool,
    color,
    brushSize,
    brushOpacity,
    smartShape,
    activeTool,
  ]);

  // Animate subtle marching ants when selection is active
  useEffect(() => {
    if (!selectionState.active) return;
    const t = window.setInterval(() => {
      marchOffsetRef.current += 1;
      renderOverlay();
    }, 360);
    return () => window.clearInterval(t);
  }, [selectionState.active, renderOverlay]);

  // Refresh small thumbnails for layer panel & reference window
  const refreshThumbs = useCallback(() => {
    const dc = displayCanvasRef.current;
    if (dc) {
      const thumb = document.createElement('canvas');
      const max = 280;
      const r = Math.min(1, max / Math.max(dc.width, dc.height));
      thumb.width = Math.max(1, Math.round(dc.width * r));
      thumb.height = Math.max(1, Math.round(dc.height * r));
      thumb.getContext('2d')?.drawImage(dc, 0, 0, thumb.width, thumb.height);
      setCompositeThumbUrl(thumb.toDataURL('image/png'));
    }

    const nextMap: Record<string, string> = {};
    for (const l of layers) {
      const c = layerCanvasMapRef.current.get(l.id);
      if (!c) continue;
      const t = document.createElement('canvas');
      const r = Math.min(1, 64 / Math.max(c.width, c.height));
      t.width = Math.max(1, Math.round(c.width * r));
      t.height = Math.max(1, Math.round(c.height * r));
      t.getContext('2d')?.drawImage(c, 0, 0, t.width, t.height);
      nextMap[l.id] = t.toDataURL('image/png');
    }
    setLayerThumbs(nextMap);
  }, [layers]);

  // Serialize layers & persist to IndexedDB
  const persistNow = useCallback(
    async (
      currLayers: LayerRecord[] = layers,
      currBg: BackgroundStyle = backgroundStyle,
      currW = canvasW,
      currH = canvasH,
    ) => {
      const serialized: LayerRecord[] = currLayers.map((l) => {
        const c = layerCanvasMapRef.current.get(l.id);
        return { ...l, dataUrl: c ? c.toDataURL('image/png') : l.dataUrl };
      });
      const dc = displayCanvasRef.current;
      let thumbUrl = compositeThumbUrl;
      if (dc) {
        const thumb = document.createElement('canvas');
        const max = 360;
        const r = Math.min(1, max / Math.max(dc.width, dc.height));
        thumb.width = Math.max(1, Math.round(dc.width * r));
        thumb.height = Math.max(1, Math.round(dc.height * r));
        thumb.getContext('2d')?.drawImage(dc, 0, 0, thumb.width, thumb.height);
        thumbUrl = thumb.toDataURL('image/png');
      }
      const updatedMeta: ProjectMeta = {
        ...project,
        width: currW,
        height: currH,
        backgroundStyle: currBg,
        layerCount: currLayers.length,
        thumbnailUrl: thumbUrl,
        updatedAt: Date.now(),
      };
      await saveProject(updatedMeta, serialized);
      onProjectSaved(updatedMeta);
      return updatedMeta;
    },
    [layers, backgroundStyle, canvasW, canvasH, project, compositeThumbUrl, onProjectSaved],
  );

  const scheduleSave = useCallback(() => {
    if (saveTimerRef.current) window.clearTimeout(saveTimerRef.current);
    saveTimerRef.current = window.setTimeout(() => {
      void persistNow();
    }, 900);
  }, [persistNow]);

  // Push snapshot for Undo / Redo
  const pushHistory = useCallback(
    (
      nextLayers: LayerRecord[] = layers,
      nextActiveId: string = activeLayerId,
      w = canvasW,
      h = canvasH,
    ) => {
      const snap: HistorySnapshot = {
        width: w,
        height: h,
        activeLayerId: nextActiveId,
        layers: nextLayers.map((l) => {
          const c = layerCanvasMapRef.current.get(l.id);
          return { ...l, dataUrl: c ? c.toDataURL('image/png') : undefined };
        }),
      };
      setHistory((prev) => {
        const sliced = prev.slice(0, historyIdx + 1);
        const appended = [...sliced, snap];
        if (appended.length > MAX_HISTORY) {
          appended.shift();
          setHistoryIdx(appended.length - 1);
        } else {
          setHistoryIdx(appended.length - 1);
        }
        return appended;
      });
    },
    [layers, activeLayerId, canvasW, canvasH, historyIdx],
  );

  // Restore snapshot
  const restoreSnapshot = useCallback(
    async (snap: HistorySnapshot) => {
      setCanvasW(snap.width);
      setCanvasH(snap.height);
      const nextMap = new Map<string, HTMLCanvasElement>();
      for (const l of snap.layers) {
        const c = document.createElement('canvas');
        c.width = snap.width;
        c.height = snap.height;
        if (l.dataUrl) {
          const img = await loadImage(l.dataUrl);
          c.getContext('2d')?.drawImage(img, 0, 0);
        }
        nextMap.set(l.id, c);
      }
      layerCanvasMapRef.current = nextMap;
      setLayers(snap.layers.map((l) => ({ ...l, dataUrl: undefined })));
      setActiveLayerId(snap.activeLayerId);
      scheduleSave();
    },
    [scheduleSave],
  );

  const handleUndo = useCallback(() => {
    if (historyIdx <= 0) return;
    const targetIdx = historyIdx - 1;
    setHistoryIdx(targetIdx);
    void restoreSnapshot(history[targetIdx]);
  }, [historyIdx, history, restoreSnapshot]);

  const handleRedo = useCallback(() => {
    if (historyIdx >= history.length - 1) return;
    const targetIdx = historyIdx + 1;
    setHistoryIdx(targetIdx);
    void restoreSnapshot(history[targetIdx]);
  }, [historyIdx, history, restoreSnapshot]);

  // Initial load from IndexedDB
  useEffect(() => {
    let mounted = true;
    (async () => {
      const stored = await loadProjectLayers(project.id);
      const initialLayers: LayerRecord[] =
        stored.length > 0
          ? stored
          : [
              {
                id: uid('lyr'),
                name: 'Layer 1',
                visible: true,
                opacity: 100,
                blendMode: 'normal',
                alphaLock: false,
                clippingMask: false,
              },
            ];

      const map = new Map<string, HTMLCanvasElement>();
      for (const l of initialLayers) {
        const c = document.createElement('canvas');
        c.width = project.width;
        c.height = project.height;
        if (l.dataUrl) {
          try {
            const img = await loadImage(l.dataUrl);
            c.getContext('2d')?.drawImage(img, 0, 0);
          } catch {
            // Keep blank layer if image fails to decode
          }
        }
        map.set(l.id, c);
      }
      if (!mounted) return;
      layerCanvasMapRef.current = map;
      const cleanLayers = initialLayers.map((l) => ({ ...l, dataUrl: undefined }));
      setLayers(cleanLayers);
      setActiveLayerId(cleanLayers[cleanLayers.length - 1].id);
      setCanvasW(project.width);
      setCanvasH(project.height);
      setBackgroundStyle(project.backgroundStyle);
      setHistory([
        {
          width: project.width,
          height: project.height,
          activeLayerId: cleanLayers[cleanLayers.length - 1].id,
          layers: initialLayers,
        },
      ]);
      setHistoryIdx(0);
      setLoading(false);
      requestAnimationFrame(() => fitCanvasToViewport(project.width, project.height));
    })();
    return () => {
      mounted = false;
      if (saveTimerRef.current) window.clearTimeout(saveTimerRef.current);
    };
  }, [project.id, project.width, project.height, project.backgroundStyle, fitCanvasToViewport]);

  // Re-render canvas whenever layers or view change
  useEffect(() => {
    if (loading) return;
    renderComposite();
    renderOverlay();
    refreshThumbs();
  }, [loading, layers, backgroundStyle, canvasW, canvasH, renderComposite, renderOverlay, refreshThumbs]);

  useEffect(() => {
    if (loading) return;
    const onResize = () => fitCanvasToViewport(canvasW, canvasH);
    window.addEventListener('resize', onResize);
    return () => window.removeEventListener('resize', onResize);
  }, [loading, canvasW, canvasH, fitCanvasToViewport]);

  useEffect(() => {
    if (loading) return;
    renderOverlay();
  }, [loading, viewSettings, ruler, zoom, renderOverlay]);

  // Keyboard shortcuts
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.target as HTMLElement)?.tagName === 'INPUT' || (e.target as HTMLElement)?.tagName === 'TEXTAREA') {
        return;
      }
      if (e.code === 'Space') {
        setSpaceDown(true);
        return;
      }
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z') {
        e.preventDefault();
        if (e.shiftKey) handleRedo();
        else handleUndo();
      } else if (e.key.toLowerCase() === 'b') {
        setActiveTool('brush');
      } else if (e.key.toLowerCase() === 'e') {
        setActiveTool('eraser');
      } else if (e.key === '[') {
        setBrushSize((s) => clamp(s - (s < 10 ? 1 : 4), 1, 200));
      } else if (e.key === ']') {
        setBrushSize((s) => clamp(s + (s < 10 ? 1 : 4), 1, 200));
      }
    };
    const onKeyUp = (e: KeyboardEvent) => {
      if (e.code === 'Space') setSpaceDown(false);
    };
    window.addEventListener('keydown', onKeyDown);
    window.addEventListener('keyup', onKeyUp);
    return () => {
      window.removeEventListener('keydown', onKeyDown);
      window.removeEventListener('keyup', onKeyUp);
    };
  }, [handleUndo, handleRedo]);

  // Convert screen pointer coords to logical canvas coords
  const clientToCanvas = (clientX: number, clientY: number): Point2D => {
    const dc = displayCanvasRef.current;
    if (!dc) return { x: 0, y: 0 };
    const rect = dc.getBoundingClientRect();
    return {
      x: ((clientX - rect.left) / rect.width) * canvasW,
      y: ((clientY - rect.top) / rect.height) * canvasH,
    };
  };

  // Clip helper when active layer has alphaLock or a selection mask is active
  const applyStrokeClipping = (ctx: CanvasRenderingContext2D, layer: LayerRecord, targetCanvas: HTMLCanvasElement) => {
    const mask = selectionMaskRef.current;
    if (mask) {
      const img = ctx.getImageData(0, 0, canvasW, canvasH);
      const d = img.data;
      for (let i = 0; i < mask.length; i++) {
        if (!mask[i]) d[i * 4 + 3] = 0;
      }
      ctx.putImageData(img, 0, 0);
    }
    if (layer.alphaLock && activeTool !== 'eraser') {
      const layerCanvas = layerCanvasMapRef.current.get(layer.id);
      if (layerCanvas) {
        ctx.save();
        ctx.globalCompositeOperation = 'destination-in';
        ctx.drawImage(layerCanvas, 0, 0);
        ctx.restore();
      }
    }
    void targetCanvas;
  };

  // Stamp brush segment across all symmetry copies
  const stampPointsToStroke = (
    ctx: CanvasRenderingContext2D,
    from: Point2D,
    to: Point2D,
    pressure: number,
    fadeMult: number,
    brush: BrushPreset,
    overrideColor: string,
    overrideSize: number,
    overrideOpacity: number,
    seedBase: number,
  ) => {
    const dist = distance(from, to);
    const effSize = Math.max(1, overrideSize * clamp(pressure * 0.9 + 0.35, 0.25, 1.15) * fadeMult);
    const step = Math.max(1, effSize * brush.spacing);
    const steps = Math.max(1, Math.ceil(dist / step));

    for (let i = 0; i <= steps; i++) {
      const t = i / steps;
      const basePt = {
        x: from.x + (to.x - from.x) * t,
        y: from.y + (to.y - from.y) * t,
      };
      const symPts = getSymmetryPoints(basePt, ruler, canvasW, canvasH);
      for (let s = 0; s < symPts.length; s++) {
        drawBrushDab(
          ctx,
          symPts[s].x,
          symPts[s].y,
          effSize,
          overrideColor,
          overrideOpacity * brush.flow,
          brush,
          seedBase + i * 3.17 + s * 11.3,
        );
      }
    }
  };

  // Commit buffered strokeTempRef onto active layer
  const commitStrokeTemp = (layer: LayerRecord) => {
    const tmp = strokeTempRef.current;
    const lc = layerCanvasMapRef.current.get(layer.id);
    if (!tmp || !lc) return;
    const lctx = lc.getContext('2d')!;

    if (selectionMaskRef.current || (layer.alphaLock && activeTool !== 'eraser')) {
      applyStrokeClipping(tmp.getContext('2d')!, layer, tmp);
    }

    lctx.save();
    lctx.globalCompositeOperation = activeTool === 'eraser' ? 'destination-out' : 'source-over';
    lctx.globalAlpha = 1;
    lctx.drawImage(tmp, 0, 0);
    lctx.restore();

    tmp.getContext('2d')?.clearRect(0, 0, canvasW, canvasH);
    renderComposite();
    refreshThumbs();
    pushHistory();
    scheduleSave();
  };

  const getEffectiveBrush = (): BrushPreset => {
    if (activeTool === 'special-pen') {
      return {
        ...activeBrush,
        tip: 'star',
        spacing: 0.42,
        jitterPosition: 0.65,
        jitterSize: 0.45,
        jitterOpacity: 0.35,
      };
    }
    return activeBrush;
  };

  const applySmudgeOrBlurAt = (ctx: CanvasRenderingContext2D, pt: Point2D, prevPt: Point2D) => {
    const r = Math.max(6, brushSize * 0.65);
    const d = r * 2;
    if (activeTool === 'blur') {
      const tmp = document.createElement('canvas');
      tmp.width = d;
      tmp.height = d;
      const tctx = tmp.getContext('2d')!;
      tctx.save();
      tctx.filter = `blur(${clamp(brushSize * 0.14, 1.5, 8)}px)`;
      tctx.drawImage(ctx.canvas, pt.x - r, pt.y - r, d, d, 0, 0, d, d);
      tctx.restore();
      ctx.save();
      ctx.beginPath();
      ctx.arc(pt.x, pt.y, r, 0, Math.PI * 2);
      ctx.clip();
      ctx.globalAlpha = clamp(brushOpacity / 100, 0.1, 0.75);
      ctx.drawImage(tmp, pt.x - r, pt.y - r);
      ctx.restore();
      return;
    }

    // Smudge
    if (!smudgeStampRef.current) {
      const s = document.createElement('canvas');
      s.width = d;
      s.height = d;
      s.getContext('2d')?.drawImage(ctx.canvas, prevPt.x - r, prevPt.y - r, d, d, 0, 0, d, d);
      smudgeStampRef.current = s;
    }
    ctx.save();
    ctx.beginPath();
    ctx.arc(pt.x, pt.y, r, 0, Math.PI * 2);
    ctx.clip();
    ctx.globalAlpha = clamp((brushOpacity / 100) * 0.55, 0.12, 0.7);
    ctx.drawImage(smudgeStampRef.current, pt.x - r, pt.y - r, d, d);
    ctx.restore();

    const sctx = smudgeStampRef.current.getContext('2d')!;
    sctx.clearRect(0, 0, d, d);
    sctx.drawImage(ctx.canvas, pt.x - r, pt.y - r, d, d, 0, 0, d, d);
  };

  // --- POINTER HANDLERS ---
  const handlePointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    if (e.button === 1 || spaceDown) {
      isPanningRef.current = true;
      panStartRef.current = { x: e.clientX, y: e.clientY, origX: pan.x, origY: pan.y };
      (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
      return;
    }

    if (activeTopPopover) setActiveTopPopover(null);
    if (activeBottomPanel) setActiveBottomPanel(null);

    const activeLayer = layers.find((l) => l.id === activeLayerId);
    if (!activeLayer) return;

    const pt = clientToCanvas(e.clientX, e.clientY);
    if (pt.x < 0 || pt.y < 0 || pt.x > canvasW || pt.y > canvasH) {
      // Allow dragging gently outside only if panning
      return;
    }

    // Transform drag mode
    if (transformState.active) {
      isDrawingRef.current = true;
      panStartRef.current = { x: pt.x, y: pt.y, origX: transformState.tx, origY: transformState.ty };
      (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
      return;
    }

    // Eyedropper
    if (activeTool === 'eyedropper') {
      const dc = displayCanvasRef.current;
      if (!dc) return;
      const px = clamp(Math.floor(pt.x), 0, canvasW - 1);
      const py = clamp(Math.floor(pt.y), 0, canvasH - 1);
      const p = dc.getContext('2d')!.getImageData(px, py, 1, 1).data;
      const hex = rgbToHex({ r: p[0], g: p[1], b: p[2] });
      setPreviousColor(color);
      setColor(hex);
      onToast(`Sampled ${hex}`);
      setActiveTool(prevToolRef.current === 'eyedropper' ? 'brush' : prevToolRef.current);
      return;
    }

    // Bucket flood fill
    if (activeTool === 'bucket') {
      const lc = getOrCreateLayerCanvas(activeLayer.id);
      floodFillLayer(
        lc.getContext('2d')!,
        pt.x,
        pt.y,
        color,
        brushOpacity / 100,
        36,
        selectionMaskRef.current,
      );
      renderComposite();
      refreshThumbs();
      pushHistory();
      scheduleSave();
      return;
    }

    // Magic Wand selection
    if (activeTool === 'magic-wand') {
      const lc = getOrCreateLayerCanvas(activeLayer.id);
      const img = lc.getContext('2d')!.getImageData(0, 0, canvasW, canvasH);
      const mask = magicWandSelect(img, pt.x, pt.y, 40);
      selectionMaskRef.current = maskHasPixels(mask) ? mask : null;
      setSelectionState(
        selectionMaskRef.current
          ? { active: true, label: 'Magic Wand' }
          : { active: false, label: 'No Selection' },
      );
      renderOverlay();
      return;
    }

    // Lasso selection start
    if (activeTool === 'lasso') {
      isDrawingRef.current = true;
      lassoPointsRef.current = [pt];
      (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
      return;
    }

    // Shape Tool drag start
    if (shapeTool !== 'off') {
      isDrawingRef.current = true;
      shapeStartRef.current = pt;
      shapeEndRef.current = pt;
      rawPointsRef.current = [{ x: pt.x, y: pt.y, pressure: e.pressure || 0.7, time: performance.now() }];
      (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
      return;
    }

    // Standard drawing / eraser / vector / smudge / blur / special-pen
    isDrawingRef.current = true;
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);

    const sp: StrokePoint = {
      x: pt.x,
      y: pt.y,
      pressure: e.pointerType === 'pen' && e.pressure > 0 ? e.pressure : 0.75,
      time: performance.now(),
    };
    rawPointsRef.current = [sp];
    smoothedPointsRef.current = [sp];
    smudgeStampRef.current = null;

    if (activeTool === 'smudge' || activeTool === 'blur') {
      const lc = getOrCreateLayerCanvas(activeLayer.id);
      applySmudgeOrBlurAt(lc.getContext('2d')!, sp, sp);
      renderComposite();
      return;
    }

    if (!strokeTempRef.current) {
      strokeTempRef.current = document.createElement('canvas');
    }
    strokeTempRef.current.width = canvasW;
    strokeTempRef.current.height = canvasH;
    const tctx = strokeTempRef.current.getContext('2d')!;
    tctx.clearRect(0, 0, canvasW, canvasH);

    // Draw initial dot for immediate responsiveness (unless After-smoothing mode or Smart Shape)
    const brush = getEffectiveBrush();
    stampPointsToStroke(
      tctx,
      sp,
      sp,
      sp.pressure,
      computeFadeMultiplier(0, fade),
      brush,
      activeTool === 'eraser' ? '#000000' : color,
      brushSize,
      (brushOpacity / 100) * brush.opacity,
      1,
    );
    renderComposite(activeLayer.id, true);
  };

  const handlePointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (isPanningRef.current && panStartRef.current) {
      setPan({
        x: panStartRef.current.origX + (e.clientX - panStartRef.current.x),
        y: panStartRef.current.origY + (e.clientY - panStartRef.current.y),
      });
      return;
    }
    if (!isDrawingRef.current) return;

    const activeLayer = layers.find((l) => l.id === activeLayerId);
    if (!activeLayer) return;

    const rawPt = clientToCanvas(e.clientX, e.clientY);

    if (transformState.active && panStartRef.current && transformOrigRef.current) {
      const tx = panStartRef.current.origX + (rawPt.x - panStartRef.current.x);
      const ty = panStartRef.current.origY + (rawPt.y - panStartRef.current.y);
      setTransformState((prev) => ({ ...prev, tx, ty }));
      const lc = getOrCreateLayerCanvas(activeLayer.id);
      const lctx = lc.getContext('2d')!;
      lctx.clearRect(0, 0, canvasW, canvasH);
      lctx.save();
      lctx.translate(canvasW / 2 + tx, canvasH / 2 + ty);
      lctx.scale(transformState.scale, transformState.scale);
      lctx.drawImage(transformOrigRef.current, -canvasW / 2, -canvasH / 2);
      lctx.restore();
      renderComposite();
      return;
    }

    if (activeTool === 'lasso') {
      lassoPointsRef.current.push(rawPt);
      renderOverlay();
      return;
    }

    if (shapeTool !== 'off') {
      shapeEndRef.current = rawPt;
      if (shapeTool === 'polyline') {
        rawPointsRef.current.push({ x: rawPt.x, y: rawPt.y, pressure: 0.75, time: performance.now() });
      }
      renderOverlay();
      return;
    }

    // Apply drawing ruler snap relative to stroke start
    const strokeStart = rawPointsRef.current[0];
    const snapped = snapPointToRuler(rawPt, strokeStart, ruler, canvasW, canvasH);
    const incoming: StrokePoint = {
      x: snapped.x,
      y: snapped.y,
      pressure: e.pointerType === 'pen' && e.pressure > 0 ? e.pressure : 0.75,
      time: performance.now(),
    };
    rawPointsRef.current.push(incoming);

    const prevSmoothed = smoothedPointsRef.current[smoothedPointsRef.current.length - 1];
    const currSmoothed =
      stabilizer.method === 'realtime'
        ? smoothPointRealTime(prevSmoothed, incoming, stabilizer)
        : incoming;
    smoothedPointsRef.current.push(currSmoothed);

    if (activeTool === 'smudge' || activeTool === 'blur') {
      const lc = getOrCreateLayerCanvas(activeLayer.id);
      applySmudgeOrBlurAt(lc.getContext('2d')!, currSmoothed, prevSmoothed);
      renderComposite();
      return;
    }

    const tmp = strokeTempRef.current;
    if (!tmp) return;
    const tctx = tmp.getContext('2d')!;
    const brush = getEffectiveBrush();
    stampPointsToStroke(
      tctx,
      prevSmoothed,
      currSmoothed,
      currSmoothed.pressure,
      1,
      brush,
      activeTool === 'eraser' ? '#000000' : color,
      brushSize,
      (brushOpacity / 100) * brush.opacity,
      smoothedPointsRef.current.length * 7.1,
    );
    renderComposite(activeLayer.id, true);
  };

  const handlePointerUp = () => {
    if (isPanningRef.current) {
      isPanningRef.current = false;
      panStartRef.current = null;
      return;
    }
    if (!isDrawingRef.current) return;
    isDrawingRef.current = false;

    const activeLayer = layers.find((l) => l.id === activeLayerId);
    if (!activeLayer) return;

    if (transformState.active) {
      panStartRef.current = null;
      return;
    }

    // Complete Lasso selection
    if (activeTool === 'lasso') {
      const pts = lassoPointsRef.current;
      lassoPointsRef.current = [];
      if (pts.length > 3) {
        const mc = document.createElement('canvas');
        mc.width = canvasW;
        mc.height = canvasH;
        const mctx = mc.getContext('2d')!;
        mctx.fillStyle = '#fff';
        mctx.beginPath();
        mctx.moveTo(pts[0].x, pts[0].y);
        for (let i = 1; i < pts.length; i++) mctx.lineTo(pts[i].x, pts[i].y);
        mctx.closePath();
        mctx.fill();
        const data = mctx.getImageData(0, 0, canvasW, canvasH).data;
        const mask = new Uint8Array(canvasW * canvasH);
        for (let i = 0; i < mask.length; i++) {
          if (data[i * 4 + 3] > 127) mask[i] = 1;
        }
        selectionMaskRef.current = maskHasPixels(mask) ? mask : null;
        setSelectionState(
          selectionMaskRef.current
            ? { active: true, label: 'Lasso Area' }
            : { active: false, label: 'No Selection' },
        );
      }
      renderOverlay();
      return;
    }

    // Complete Shape drag
    if (shapeTool !== 'off' && shapeStartRef.current && shapeEndRef.current) {
      const lc = getOrCreateLayerCanvas(activeLayer.id);
      drawShapeGeometry(
        lc.getContext('2d')!,
        shapeTool,
        shapeStartRef.current,
        shapeEndRef.current,
        color,
        brushSize,
        brushOpacity / 100,
        smartShape,
        rawPointsRef.current,
      );
      shapeStartRef.current = null;
      shapeEndRef.current = null;
      renderOverlay();
      renderComposite();
      refreshThumbs();
      pushHistory();
      scheduleSave();
      return;
    }

    // Complete Smudge/Blur
    if (activeTool === 'smudge' || activeTool === 'blur') {
      smudgeStampRef.current = null;
      refreshThumbs();
      pushHistory();
      scheduleSave();
      return;
    }

    const tmp = strokeTempRef.current;
    if (!tmp) return;

    // Smart Shape recognition on freehand stroke
    if (smartShape.enabled && activeTool === 'brush' && rawPointsRef.current.length >= 6) {
      const detected = detectSmartShape(rawPointsRef.current, smartShape.tolerance);
      if (detected) {
        const tctx = tmp.getContext('2d')!;
        tctx.clearRect(0, 0, canvasW, canvasH);
        drawShapeGeometry(
          tctx,
          detected.kind,
          detected.start,
          detected.end,
          color,
          brushSize,
          brushOpacity / 100,
          smartShape,
        );
        onToast(`Smart Shape: ${detected.kind}`);
        commitStrokeTemp(activeLayer);
        return;
      }
    }

    // Post-stroke smoothing ("After" mode) or Forced Fade or Vector clean redraw
    if (
      (stabilizer.method === 'after' && stabilizer.constant > 0) ||
      fade.forceFade ||
      activeTool === 'vector'
    ) {
      const pts =
        stabilizer.method === 'after' || activeTool === 'vector'
          ? smoothPointsAfter(
              rawPointsRef.current,
              activeTool === 'vector' ? Math.max(60, stabilizer.constant) : stabilizer.constant,
            )
          : smoothedPointsRef.current;

      const tctx = tmp.getContext('2d')!;
      tctx.clearRect(0, 0, canvasW, canvasH);
      const brush = getEffectiveBrush();
      for (let i = 0; i < pts.length; i++) {
        const t = pts.length > 1 ? i / (pts.length - 1) : 0;
        const fadeMult = computeFadeMultiplier(t, fade);
        const prev = i === 0 ? pts[0] : pts[i - 1];
        stampPointsToStroke(
          tctx,
          prev,
          pts[i],
          pts[i].pressure,
          fadeMult,
          brush,
          activeTool === 'eraser' ? '#000000' : color,
          brushSize,
          (brushOpacity / 100) * brush.opacity,
          i * 9.7,
        );
      }
    }

    commitStrokeTemp(activeLayer);
  };

  // Mouse wheel zoom
  const handleWheel = (e: React.WheelEvent<HTMLDivElement>) => {
    e.preventDefault();
    const factor = e.deltaY < 0 ? 1.1 : 0.9;
    setZoom((z) => clamp(z * factor, 0.1, 6));
  };

  // --- SELECTION MENU ACTIONS ---
  const handleSelectionAction = (
    action:
      | 'clear-selection'
      | 'invert-selection'
      | 'clear-layer'
      | 'select-opacity'
      | 'color-range'
      | 'expand'
      | 'contract'
      | 'cut'
      | 'copy'
      | 'paste',
  ) => {
    const activeLayer = layers.find((l) => l.id === activeLayerId);
    if (!activeLayer) return;
    const lc = getOrCreateLayerCanvas(activeLayer.id);
    const lctx = lc.getContext('2d')!;

    if (action === 'clear-selection') {
      selectionMaskRef.current = null;
      setSelectionState({ active: false, label: 'No Selection' });
      renderOverlay();
      return;
    }

    if (action === 'invert-selection') {
      const base = selectionMaskRef.current ?? new Uint8Array(canvasW * canvasH);
      selectionMaskRef.current = invertSelectionMask(base);
      setSelectionState({ active: true, label: 'Inverted Area' });
      renderOverlay();
      return;
    }

    if (action === 'clear-layer') {
      const mask = selectionMaskRef.current;
      if (mask) {
        const img = lctx.getImageData(0, 0, canvasW, canvasH);
        for (let i = 0; i < mask.length; i++) {
          if (mask[i]) img.data[i * 4 + 3] = 0;
        }
        lctx.putImageData(img, 0, 0);
      } else {
        lctx.clearRect(0, 0, canvasW, canvasH);
      }
      renderComposite();
      refreshThumbs();
      pushHistory();
      scheduleSave();
      return;
    }

    if (action === 'select-opacity') {
      const img = lctx.getImageData(0, 0, canvasW, canvasH);
      const mask = selectByOpacity(img);
      selectionMaskRef.current = maskHasPixels(mask) ? mask : null;
      setSelectionState(
        selectionMaskRef.current
          ? { active: true, label: 'Layer Opacity' }
          : { active: false, label: 'No Selection' },
      );
      renderOverlay();
      return;
    }

    if (action === 'color-range') {
      const img = lctx.getImageData(0, 0, canvasW, canvasH);
      const mask = selectByColorRange(img, color, 65);
      selectionMaskRef.current = maskHasPixels(mask) ? mask : null;
      setSelectionState(
        selectionMaskRef.current
          ? { active: true, label: `Color ${color}` }
          : { active: false, label: 'No Selection' },
      );
      renderOverlay();
      return;
    }

    if (action === 'expand' || action === 'contract') {
      if (!selectionMaskRef.current) return;
      selectionMaskRef.current = expandOrContractMask(
        selectionMaskRef.current,
        canvasW,
        canvasH,
        action === 'expand' ? 4 : -4,
      );
      setSelectionState(
        maskHasPixels(selectionMaskRef.current)
          ? { active: true, label: action === 'expand' ? 'Expanded Area' : 'Contracted Area' }
          : { active: false, label: 'No Selection' },
      );
      renderOverlay();
      return;
    }

    if (action === 'copy' || action === 'cut') {
      const clip = document.createElement('canvas');
      clip.width = canvasW;
      clip.height = canvasH;
      const cctx = clip.getContext('2d')!;
      const img = lctx.getImageData(0, 0, canvasW, canvasH);
      const mask = selectionMaskRef.current;
      if (mask) {
        const copyData = new ImageData(new Uint8ClampedArray(img.data), canvasW, canvasH);
        for (let i = 0; i < mask.length; i++) {
          if (!mask[i]) copyData.data[i * 4 + 3] = 0;
          else if (action === 'cut') img.data[i * 4 + 3] = 0;
        }
        cctx.putImageData(copyData, 0, 0);
        if (action === 'cut') lctx.putImageData(img, 0, 0);
      } else {
        cctx.drawImage(lc, 0, 0);
        if (action === 'cut') lctx.clearRect(0, 0, canvasW, canvasH);
      }
      clipboardCanvasRef.current = clip;
      setHasClipboard(true);
      onToast(action === 'cut' ? 'Cut to clipboard' : 'Copied to clipboard');
      if (action === 'cut') {
        renderComposite();
        refreshThumbs();
        pushHistory();
        scheduleSave();
      }
      return;
    }

    if (action === 'paste' && clipboardCanvasRef.current) {
      const newLayer: LayerRecord = {
        id: uid('lyr'),
        name: `Pasted ${layers.length + 1}`,
        visible: true,
        opacity: 100,
        blendMode: 'normal',
        alphaLock: false,
        clippingMask: false,
      };
      const nc = getOrCreateLayerCanvas(newLayer.id);
      nc.getContext('2d')?.drawImage(clipboardCanvasRef.current, 0, 0);
      const nextLayers = [...layers, newLayer];
      setLayers(nextLayers);
      setActiveLayerId(newLayer.id);
      pushHistory(nextLayers, newLayer.id);
      scheduleSave();
      onToast('Pasted onto new layer');
    }
  };

  // --- LAYER ACTIONS ---
  const addLayer = () => {
    const newLayer: LayerRecord = {
      id: uid('lyr'),
      name: `Layer ${layers.length + 1}`,
      visible: true,
      opacity: 100,
      blendMode: 'normal',
      alphaLock: false,
      clippingMask: false,
    };
    getOrCreateLayerCanvas(newLayer.id);
    const next = [...layers, newLayer];
    setLayers(next);
    setActiveLayerId(newLayer.id);
    pushHistory(next, newLayer.id);
    scheduleSave();
  };

  const duplicateLayer = () => {
    const curr = layers.find((l) => l.id === activeLayerId);
    if (!curr) return;
    const copyLayer: LayerRecord = {
      ...curr,
      id: uid('lyr'),
      name: `${curr.name} Copy`,
    };
    const nc = getOrCreateLayerCanvas(copyLayer.id);
    const src = layerCanvasMapRef.current.get(curr.id);
    if (src) nc.getContext('2d')?.drawImage(src, 0, 0);
    const idx = layers.findIndex((l) => l.id === curr.id);
    const next = [...layers.slice(0, idx + 1), copyLayer, ...layers.slice(idx + 1)];
    setLayers(next);
    setActiveLayerId(copyLayer.id);
    pushHistory(next, copyLayer.id);
    scheduleSave();
  };

  const flipCanvas = (dir: 'h' | 'v') => {
    for (const l of layers) {
      const c = layerCanvasMapRef.current.get(l.id);
      if (!c) continue;
      const tmp = document.createElement('canvas');
      tmp.width = canvasW;
      tmp.height = canvasH;
      const tctx = tmp.getContext('2d')!;
      tctx.translate(dir === 'h' ? canvasW : 0, dir === 'v' ? canvasH : 0);
      tctx.scale(dir === 'h' ? -1 : 1, dir === 'v' ? -1 : 1);
      tctx.drawImage(c, 0, 0);
      const ctx = c.getContext('2d')!;
      ctx.clearRect(0, 0, canvasW, canvasH);
      ctx.drawImage(tmp, 0, 0);
    }
    renderComposite();
    refreshThumbs();
    pushHistory();
    scheduleSave();
  };

  const flipActiveLayer = (dir: 'h' | 'v') => {
    const c = layerCanvasMapRef.current.get(activeLayerId);
    if (!c) return;
    const tmp = document.createElement('canvas');
    tmp.width = canvasW;
    tmp.height = canvasH;
    const tctx = tmp.getContext('2d')!;
    tctx.translate(dir === 'h' ? canvasW : 0, dir === 'v' ? canvasH : 0);
    tctx.scale(dir === 'h' ? -1 : 1, dir === 'v' ? -1 : 1);
    tctx.drawImage(c, 0, 0);
    const ctx = c.getContext('2d')!;
    ctx.clearRect(0, 0, canvasW, canvasH);
    ctx.drawImage(tmp, 0, 0);
    renderComposite();
    refreshThumbs();
    pushHistory();
    scheduleSave();
  };

  const startTransform = () => {
    const lc = layerCanvasMapRef.current.get(activeLayerId);
    if (!lc) return;
    const snap = document.createElement('canvas');
    snap.width = canvasW;
    snap.height = canvasH;
    snap.getContext('2d')?.drawImage(lc, 0, 0);
    transformOrigRef.current = snap;
    setTransformState({ active: true, tx: 0, ty: 0, scale: 1 });
    setActiveBottomPanel(null);
  };

  const applyTransform = () => {
    transformOrigRef.current = null;
    setTransformState({ active: false, tx: 0, ty: 0, scale: 1 });
    refreshThumbs();
    pushHistory();
    scheduleSave();
  };

  const cancelTransform = () => {
    const lc = layerCanvasMapRef.current.get(activeLayerId);
    if (lc && transformOrigRef.current) {
      const ctx = lc.getContext('2d')!;
      ctx.clearRect(0, 0, canvasW, canvasH);
      ctx.drawImage(transformOrigRef.current, 0, 0);
    }
    transformOrigRef.current = null;
    setTransformState({ active: false, tx: 0, ty: 0, scale: 1 });
    renderComposite();
  };

  const applyMaterialPattern = (item: MaterialItem, scale: number) => {
    const tile = renderMaterialTile(item, Math.round(160 * scale));
    const lc = getOrCreateLayerCanvas(activeLayerId);
    const ctx = lc.getContext('2d')!;
    const pattern = ctx.createPattern(tile, 'repeat');
    if (!pattern) return;
    ctx.save();
    ctx.fillStyle = pattern;
    if (selectionMaskRef.current) {
      const tmp = document.createElement('canvas');
      tmp.width = canvasW;
      tmp.height = canvasH;
      const tctx = tmp.getContext('2d')!;
      tctx.fillStyle = pattern;
      tctx.fillRect(0, 0, canvasW, canvasH);
      const img = tctx.getImageData(0, 0, canvasW, canvasH);
      const mask = selectionMaskRef.current;
      for (let i = 0; i < mask.length; i++) {
        if (!mask[i]) img.data[i * 4 + 3] = 0;
      }
      tctx.putImageData(img, 0, 0);
      ctx.drawImage(tmp, 0, 0);
    } else {
      ctx.fillRect(0, 0, canvasW, canvasH);
    }
    ctx.restore();
    onRecordMaterialHistory(item.id);
    renderComposite();
    refreshThumbs();
    pushHistory();
    scheduleSave();
    onToast(`Applied ${item.name}`);
  };

  const handleApplyFilters = (filters: FilterSettings) => {
    const lc = layerCanvasMapRef.current.get(activeLayerId);
    if (!lc) return;
    const copy = document.createElement('canvas');
    copy.width = canvasW;
    copy.height = canvasH;
    copy.getContext('2d')?.drawImage(lc, 0, 0);
    applyFiltersToCanvas(copy, lc, filters);
    renderComposite();
    refreshThumbs();
    pushHistory();
    scheduleSave();
    onToast('Filter applied');
  };

  const handleAddText = (cfg: TextPlacementConfig) => {
    const newLayer: LayerRecord = {
      id: uid('lyr'),
      name: cfg.text.slice(0, 18) || 'Text Layer',
      visible: true,
      opacity: 100,
      blendMode: 'normal',
      alphaLock: false,
      clippingMask: false,
    };
    const nc = getOrCreateLayerCanvas(newLayer.id);
    const ctx = nc.getContext('2d')!;
    ctx.save();
    ctx.font = `${cfg.italic ? 'italic ' : ''}${cfg.bold ? '700 ' : '400 '}${cfg.fontSize}px "${cfg.fontFamily}", sans-serif`;
    ctx.textAlign = cfg.align;
    ctx.textBaseline = 'middle';
    const tx = cfg.align === 'left' ? canvasW * 0.12 : cfg.align === 'right' ? canvasW * 0.88 : canvasW / 2;
    const lines = cfg.text.split('\n');
    const lh = cfg.fontSize * 1.25;
    const startY = canvasH / 2 - ((lines.length - 1) * lh) / 2;
    lines.forEach((line, idx) => {
      const y = startY + idx * lh;
      if (cfg.outlineEnabled) {
        ctx.strokeStyle = cfg.outlineColor;
        ctx.lineWidth = cfg.outlineWidth * 2;
        ctx.lineJoin = 'round';
        ctx.strokeText(line, tx, y);
      }
      ctx.fillStyle = cfg.color;
      ctx.fillText(line, tx, y);
    });
    ctx.restore();

    const next = [...layers, newLayer];
    setLayers(next);
    setActiveLayerId(newLayer.id);
    pushHistory(next, newLayer.id);
    scheduleSave();
    onToast('Text layer added');
  };

  const handleAddFrames = (cols: number, rows: number, borderWidth: number, gutter: number, frameColor: string) => {
    const newLayer: LayerRecord = {
      id: uid('lyr'),
      name: `Frames ${cols}×${rows}`,
      visible: true,
      opacity: 100,
      blendMode: 'normal',
      alphaLock: false,
      clippingMask: false,
    };
    const nc = getOrCreateLayerCanvas(newLayer.id);
    const ctx = nc.getContext('2d')!;
    const cellW = (canvasW - gutter * (cols + 1)) / cols;
    const cellH = (canvasH - gutter * (rows + 1)) / rows;
    ctx.save();
    ctx.strokeStyle = frameColor;
    ctx.lineWidth = borderWidth;
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        ctx.strokeRect(
          gutter + c * (cellW + gutter),
          gutter + r * (cellH + gutter),
          cellW,
          cellH,
        );
      }
    }
    ctx.restore();
    const next = [...layers, newLayer];
    setLayers(next);
    setActiveLayerId(newLayer.id);
    pushHistory(next, newLayer.id);
    scheduleSave();
    onToast('Comic frames created');
  };

  const handleResizeCanvas = (newW: number, newH: number) => {
    layerCanvasMapRef.current.forEach((c) => {
      const tmp = document.createElement('canvas');
      tmp.width = newW;
      tmp.height = newH;
      tmp.getContext('2d')?.drawImage(c, 0, 0);
      c.width = newW;
      c.height = newH;
      c.getContext('2d')?.drawImage(tmp, 0, 0);
    });
    setCanvasW(newW);
    setCanvasH(newH);
    fitCanvasToViewport(newW, newH);
    pushHistory(layers, activeLayerId, newW, newH);
    void persistNow(layers, backgroundStyle, newW, newH);
    onToast(`Canvas resized to ${newW}×${newH}`);
  };

  const handleExport = (format: 'png' | 'jpeg', transparent: boolean) => {
    const out = document.createElement('canvas');
    out.width = canvasW;
    out.height = canvasH;
    const octx = out.getContext('2d')!;
    if (format === 'jpeg' || !transparent) {
      octx.fillStyle = '#FFFFFF';
      octx.fillRect(0, 0, canvasW, canvasH);
    }
    for (const l of layers) {
      if (!l.visible) continue;
      const lc = layerCanvasMapRef.current.get(l.id);
      if (!lc) continue;
      octx.save();
      octx.globalAlpha = clamp(l.opacity / 100, 0, 1);
      octx.globalCompositeOperation = getBlendOp(l.blendMode);
      octx.drawImage(lc, 0, 0);
      octx.restore();
    }
    const url = out.toDataURL(`image/${format}`, 0.94);
    const a = document.createElement('a');
    a.href = url;
    a.download = `${project.title.replace(/\s+/g, '_')}.${format === 'jpeg' ? 'jpg' : 'png'}`;
    a.click();
    onToast(`Exported ${format.toUpperCase()}`);
  };

  const handleSelectTool = (tool: ToolId) => {
    if (tool === 'filter') {
      setFilterModalOpen(true);
      return;
    }
    if (tool === 'text') {
      setTextModalOpen(true);
      return;
    }
    if (tool === 'canvas') {
      setResizeModalOpen(true);
      return;
    }
    if (tool === 'frame-divider') {
      setFrameModalOpen(true);
      return;
    }
    if (tool === 'transform') {
      startTransform();
      return;
    }
    if (activeTool !== 'eyedropper') prevToolRef.current = activeTool;
    setActiveTool(tool);
    if (tool === 'brush' || tool === 'eraser') {
      setShapeTool('off');
    }
  };

  const handleBack = async () => {
    await persistNow();
    onBackToGallery();
  };

  return (
    <div
      className="relative flex h-screen w-screen flex-col overflow-hidden bg-m3-canvas-stage select-none"
      data-testid="studio-editor"
    >
      <StudioTopBar
        projectTitle={project.title}
        canUndo={historyIdx > 0}
        canRedo={historyIdx < history.length - 1}
        activePopover={activeTopPopover}
        darkMode={darkMode}
        zoomPct={zoom * 100}
        viewSettings={viewSettings}
        selectionState={selectionState}
        shapeTool={shapeTool}
        ruler={ruler}
        smartShapeEnabled={smartShape.enabled}
        onUndo={handleUndo}
        onRedo={handleRedo}
        onTogglePopover={(id) => {
          setActiveTopPopover((prev) => (prev === id ? null : id));
          setActiveBottomPanel(null);
        }}
        onToggleDarkMode={onToggleDarkMode}
        onOpenExport={() => setExportModalOpen(true)}
        onResetZoom={() => fitCanvasToViewport(canvasW, canvasH)}
      />

      {/* Main Interactive Canvas Stage */}
      <div
        ref={stageRef}
        onPointerDown={handlePointerDown}
        onPointerMove={handlePointerMove}
        onPointerUp={handlePointerUp}
        onPointerCancel={handlePointerUp}
        onWheel={handleWheel}
        className={`relative flex flex-1 items-center justify-center overflow-hidden touch-none ${
          spaceDown
            ? 'cursor-grab active:cursor-grabbing'
            : activeTool === 'eyedropper'
              ? 'cursor-crosshair'
              : transformState.active
                ? 'cursor-move'
                : 'cursor-crosshair'
        }`}
      >
        {loading ? (
          <div className="text-sm font-medium text-m3-on-surface-variant">Loading canvas...</div>
        ) : (
          <div
            style={{
              width: canvasW,
              height: canvasH,
              transform: `translate(${pan.x}px, ${pan.y}px) scale(${zoom})`,
              transformOrigin: 'center center',
            }}
            className={`relative shrink-0 shadow-[0_12px_48px_rgba(0,0,0,0.22)] ${
              backgroundStyle === 'checker-light'
                ? 'checker-light'
                : backgroundStyle === 'checker-dark'
                  ? 'checker-dark'
                  : 'checker-light'
            }`}
          >
            <canvas
              ref={displayCanvasRef}
              width={canvasW}
              height={canvasH}
              data-testid="studio-canvas"
              className="block h-full w-full"
              style={{
                imageRendering: viewSettings.displayZoomMode === 'pixelated' ? 'pixelated' : 'auto',
              }}
            />
            <canvas
              ref={overlayCanvasRef}
              width={canvasW}
              height={canvasH}
              className="pointer-events-none absolute inset-0 h-full w-full"
            />
          </div>
        )}
      </div>

      {/* Floating Transform Confirmation Bar */}
      {transformState.active && (
        <div className="fixed left-1/2 top-16 z-40 flex -translate-x-1/2 items-center gap-3 rounded-full border border-m3-outline-variant bg-m3-surface-container-lowest/95 px-4 py-2 shadow-xl backdrop-blur-md">
          <span className="text-xs font-semibold text-m3-on-surface">Transform Layer</span>
          <input
            type="range"
            min={0.25}
            max={2.5}
            step={0.05}
            value={transformState.scale}
            aria-label="Transform scale"
            onChange={(e) => {
              const scale = Number(e.target.value);
              setTransformState((prev) => ({ ...prev, scale }));
              const lc = layerCanvasMapRef.current.get(activeLayerId);
              if (!lc || !transformOrigRef.current) return;
              const lctx = lc.getContext('2d')!;
              lctx.clearRect(0, 0, canvasW, canvasH);
              lctx.save();
              lctx.translate(canvasW / 2 + transformState.tx, canvasH / 2 + transformState.ty);
              lctx.scale(scale, scale);
              lctx.drawImage(transformOrigRef.current, -canvasW / 2, -canvasH / 2);
              lctx.restore();
              renderComposite();
            }}
            className="w-24 accent-m3-primary"
          />
          <button
            type="button"
            onClick={cancelTransform}
            aria-label="Cancel transform"
            className="flex h-8 w-8 items-center justify-center rounded-full bg-m3-surface-container-high text-m3-on-surface"
          >
            <X className="h-4 w-4" />
          </button>
          <button
            type="button"
            onClick={applyTransform}
            aria-label="Apply transform"
            className="flex h-8 w-8 items-center justify-center rounded-full bg-m3-primary text-m3-on-primary"
          >
            <Check className="h-4 w-4" />
          </button>
        </div>
      )}

      {/* Floating Reference Window */}
      {viewSettings.referenceWindow && (
        <ReferenceWindow
          imageUrl={viewSettings.referenceImageDataUrl}
          fallbackThumbUrl={compositeThumbUrl}
          onClose={() => setViewSettings((v) => ({ ...v, referenceWindow: false }))}
        />
      )}

      {/* Top Bar Popovers */}
      <StudioPopovers
        active={activeTopPopover}
        onClose={() => setActiveTopPopover(null)}
        viewSettings={viewSettings}
        onChangeViewSettings={setViewSettings}
        hasSelection={selectionState.active}
        hasClipboard={hasClipboard}
        onSelectionAction={handleSelectionAction}
        stabilizer={stabilizer}
        fade={fade}
        onChangeStabilizer={setStabilizer}
        onChangeFade={setFade}
        shapeTool={shapeTool}
        smartShape={smartShape}
        onChangeShapeTool={(s) => {
          setShapeTool(s);
          if (s !== 'off') onToast(`Shape: ${s}`);
        }}
        onChangeSmartShape={setSmartShape}
        ruler={ruler}
        onChangeRuler={setRuler}
        favoriteMaterials={favoriteMaterials}
        historyMaterials={historyMaterials}
        onToggleFavoriteMaterial={onToggleFavoriteMaterial}
        onApplyMaterial={applyMaterialPattern}
      />

      {/* Bottom Panels */}
      {activeBottomPanel === 'tools' && (
        <ToolPickerPopover
          activeTool={activeTool}
          onSelectTool={handleSelectTool}
          onClose={() => setActiveBottomPanel(null)}
        />
      )}

      {activeBottomPanel === 'brushes' && (
        <BrushPanel
          brushes={brushes}
          activeBrushId={activeBrushId}
          brushSize={brushSize}
          brushOpacity={brushOpacity}
          color={color}
          onSelectBrush={(b) => {
            setActiveBrushId(b.id);
            setBrushSize(b.defaultSize);
            setBrushOpacity(Math.round(b.opacity * 100));
            setActiveTool('brush');
            setShapeTool('off');
          }}
          onChangeSize={setBrushSize}
          onChangeOpacity={setBrushOpacity}
          onDuplicateBrush={onDuplicateBrush}
          onUpdateBrush={onUpdateBrush}
          onDeleteCustomBrush={onDeleteCustomBrush}
          onClose={() => setActiveBottomPanel(null)}
        />
      )}

      {activeBottomPanel === 'color' && (
        <ColorPickerPanel
          color={color}
          previousColor={previousColor}
          opacity={brushOpacity}
          palette={palette}
          onChangeColor={(hex) => {
            setColor(hex);
          }}
          onChangeOpacity={setBrushOpacity}
          onAddPaletteColor={onAddPaletteColor}
          onRemovePaletteColor={onRemovePaletteColor}
          onClose={() => setActiveBottomPanel(null)}
        />
      )}

      {activeBottomPanel === 'layers' && (
        <LayerPanel
          layers={layers}
          activeLayerId={activeLayerId}
          backgroundStyle={backgroundStyle}
          selectionState={selectionState}
          compositeThumbUrl={compositeThumbUrl}
          layerThumbs={layerThumbs}
          onSelectLayer={setActiveLayerId}
          onAddLayer={addLayer}
          onDuplicateLayer={duplicateLayer}
          onImportImageToLayer={async (dataUrl, name) => {
            const img = await loadImage(dataUrl);
            const newLayer: LayerRecord = {
              id: uid('lyr'),
              name,
              visible: true,
              opacity: 100,
              blendMode: 'normal',
              alphaLock: false,
              clippingMask: false,
            };
            const nc = getOrCreateLayerCanvas(newLayer.id);
            const ratio = Math.min(canvasW / img.width, canvasH / img.height, 1);
            const dw = img.width * ratio;
            const dh = img.height * ratio;
            nc.getContext('2d')?.drawImage(img, (canvasW - dw) / 2, (canvasH - dh) / 2, dw, dh);
            const next = [...layers, newLayer];
            setLayers(next);
            setActiveLayerId(newLayer.id);
            pushHistory(next, newLayer.id);
            scheduleSave();
            onToast(`Imported ${name}`);
          }}
          onFlipCanvasH={() => flipCanvas('h')}
          onFlipCanvasV={() => flipCanvas('v')}
          onToggleVisibility={(id) => {
            const next = layers.map((l) => (l.id === id ? { ...l, visible: !l.visible } : l));
            setLayers(next);
            scheduleSave();
          }}
          onChangeOpacity={(id, opacity) => {
            setLayers((prev) => prev.map((l) => (l.id === id ? { ...l, opacity } : l)));
            scheduleSave();
          }}
          onChangeBlendMode={(id, blendMode) => {
            setLayers((prev) => prev.map((l) => (l.id === id ? { ...l, blendMode } : l)));
            scheduleSave();
          }}
          onToggleAlphaLock={(id) => {
            setLayers((prev) => prev.map((l) => (l.id === id ? { ...l, alphaLock: !l.alphaLock } : l)));
            scheduleSave();
          }}
          onToggleClippingMask={(id) => {
            setLayers((prev) =>
              prev.map((l) => (l.id === id ? { ...l, clippingMask: !l.clippingMask } : l)),
            );
            scheduleSave();
          }}
          onMoveLayer={(id, dir) => {
            const idx = layers.findIndex((l) => l.id === id);
            const target = dir === 'up' ? idx + 1 : idx - 1;
            if (idx < 0 || target < 0 || target >= layers.length) return;
            const next = [...layers];
            [next[idx], next[target]] = [next[target], next[idx]];
            setLayers(next);
            pushHistory(next, activeLayerId);
            scheduleSave();
          }}
          onClearLayer={() => handleSelectionAction('clear-layer')}
          onInvertLayer={() => {
            const c = layerCanvasMapRef.current.get(activeLayerId);
            if (!c) return;
            invertCanvasColors(c.getContext('2d')!);
            renderComposite();
            refreshThumbs();
            pushHistory();
            scheduleSave();
          }}
          onTransformLayer={startTransform}
          onFlipLayerH={() => flipActiveLayer('h')}
          onFlipLayerV={() => flipActiveLayer('v')}
          onMergeDown={() => {
            const idx = layers.findIndex((l) => l.id === activeLayerId);
            if (idx <= 0) return;
            const upper = layers[idx];
            const lower = layers[idx - 1];
            const uc = layerCanvasMapRef.current.get(upper.id);
            const lc = layerCanvasMapRef.current.get(lower.id);
            if (!uc || !lc) return;
            const lctx = lc.getContext('2d')!;
            lctx.save();
            lctx.globalAlpha = clamp(upper.opacity / 100, 0, 1);
            lctx.globalCompositeOperation = getBlendOp(upper.blendMode);
            lctx.drawImage(uc, 0, 0);
            lctx.restore();
            layerCanvasMapRef.current.delete(upper.id);
            const next = layers.filter((l) => l.id !== upper.id);
            setLayers(next);
            setActiveLayerId(lower.id);
            pushHistory(next, lower.id);
            scheduleSave();
            onToast('Merged layer down');
          }}
          onDeleteLayer={() => {
            if (layers.length <= 1) return;
            const idx = layers.findIndex((l) => l.id === activeLayerId);
            layerCanvasMapRef.current.delete(activeLayerId);
            const next = layers.filter((l) => l.id !== activeLayerId);
            const nextId = next[Math.max(0, idx - 1)].id;
            setLayers(next);
            setActiveLayerId(nextId);
            pushHistory(next, nextId);
            scheduleSave();
          }}
          onOpenFX={() => {
            setActiveBottomPanel(null);
            setFilterModalOpen(true);
          }}
          onRenameLayer={(id, name) => {
            setLayers((prev) => prev.map((l) => (l.id === id ? { ...l, name } : l)));
            scheduleSave();
          }}
          onFlattenAll={() => {
            const flat = document.createElement('canvas');
            flat.width = canvasW;
            flat.height = canvasH;
            const fctx = flat.getContext('2d')!;
            for (const l of layers) {
              if (!l.visible) continue;
              const lc = layerCanvasMapRef.current.get(l.id);
              if (!lc) continue;
              fctx.save();
              fctx.globalAlpha = clamp(l.opacity / 100, 0, 1);
              fctx.globalCompositeOperation = getBlendOp(l.blendMode);
              fctx.drawImage(lc, 0, 0);
              fctx.restore();
            }
            const newId = uid('lyr');
            layerCanvasMapRef.current = new Map([[newId, flat]]);
            const next: LayerRecord[] = [
              {
                id: newId,
                name: 'Flattened Layer',
                visible: true,
                opacity: 100,
                blendMode: 'normal',
                alphaLock: false,
                clippingMask: false,
              },
            ];
            setLayers(next);
            setActiveLayerId(newId);
            pushHistory(next, newId);
            scheduleSave();
            onToast('Flattened all layers');
          }}
          onExportActiveLayer={() => {
            const lc = layerCanvasMapRef.current.get(activeLayerId);
            if (!lc) return;
            const a = document.createElement('a');
            a.href = lc.toDataURL('image/png');
            a.download = `${project.title.replace(/\s+/g, '_')}_layer.png`;
            a.click();
          }}
          onChangeBackground={(bg) => {
            setBackgroundStyle(bg);
            scheduleSave();
          }}
          onSelectSelectionLayer={() => {
            setActiveBottomPanel(null);
            setActiveTopPopover('selection');
          }}
          onClose={() => setActiveBottomPanel(null)}
        />
      )}

      {/* Bottom Toolbar */}
      <StudioBottomBar
        activeTool={activeTool}
        activePanel={activeBottomPanel}
        brushSize={brushSize}
        brushOpacity={brushOpacity}
        color={color}
        layerCount={layers.length}
        uiCollapsed={uiCollapsed}
        onQuickSwitchEraser={() =>
          setActiveTool((prev) => (prev === 'eraser' ? 'brush' : 'eraser'))
        }
        onTogglePanel={(panel) => {
          setActiveBottomPanel((prev) => (prev === panel ? null : panel));
          setActiveTopPopover(null);
        }}
        onChangeSize={setBrushSize}
        onChangeOpacity={setBrushOpacity}
        onToggleCollapse={() => setUiCollapsed((v) => !v)}
        onBackToGallery={() => void handleBack()}
      />

      {/* Modals */}
      <FilterModal
        open={filterModalOpen}
        sourceCanvas={layerCanvasMapRef.current.get(activeLayerId) ?? null}
        onApply={handleApplyFilters}
        onClose={() => setFilterModalOpen(false)}
      />
      <TextModal
        open={textModalOpen}
        defaultColor={color}
        onAddText={handleAddText}
        onClose={() => setTextModalOpen(false)}
      />
      <CanvasResizeModal
        open={resizeModalOpen}
        width={canvasW}
        height={canvasH}
        onApply={handleResizeCanvas}
        onClose={() => setResizeModalOpen(false)}
      />
      <FrameDividerModal
        open={frameModalOpen}
        onApply={handleAddFrames}
        onClose={() => setFrameModalOpen(false)}
      />
      <ExportModal
        open={exportModalOpen}
        title={project.title}
        width={canvasW}
        height={canvasH}
        onExport={handleExport}
        onClose={() => setExportModalOpen(false)}
      />
    </div>
  );
}
