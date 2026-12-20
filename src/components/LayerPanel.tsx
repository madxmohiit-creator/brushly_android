import {
  ArrowDown,
  ArrowDownToLine,
  ArrowUp,
  BoxSelect,
  Camera,
  Contrast,
  Copy,
  CornerDownRight,
  Eraser,
  Eye,
  EyeOff,
  FlipHorizontal2,
  FlipVertical2,
  Layers,
  Lock,
  MoreVertical,
  Move,
  Plus,
  Sparkles,
  Trash2,
  X,
} from 'lucide-react';
import { useRef, useState } from 'react';
import type { BackgroundStyle, BlendMode, LayerRecord, SelectionState } from '../types/studio';
import { BLEND_MODES } from '../utils/presets';
import { M3Slider } from './M3Slider';

interface LayerPanelProps {
  layers: LayerRecord[];
  activeLayerId: string;
  backgroundStyle: BackgroundStyle;
  selectionState: SelectionState;
  compositeThumbUrl: string;
  layerThumbs: Record<string, string>;
  onSelectLayer: (id: string) => void;
  onAddLayer: () => void;
  onDuplicateLayer: () => void;
  onImportImageToLayer: (dataUrl: string, name: string) => void;
  onFlipCanvasH: () => void;
  onFlipCanvasV: () => void;
  onToggleVisibility: (id: string) => void;
  onChangeOpacity: (id: string, opacity: number) => void;
  onChangeBlendMode: (id: string, blend: BlendMode) => void;
  onToggleAlphaLock: (id: string) => void;
  onToggleClippingMask: (id: string) => void;
  onMoveLayer: (id: string, dir: 'up' | 'down') => void;
  onClearLayer: () => void;
  onInvertLayer: () => void;
  onTransformLayer: () => void;
  onFlipLayerH: () => void;
  onFlipLayerV: () => void;
  onMergeDown: () => void;
  onDeleteLayer: () => void;
  onOpenFX: () => void;
  onRenameLayer: (id: string, name: string) => void;
  onFlattenAll: () => void;
  onExportActiveLayer: () => void;
  onChangeBackground: (bg: BackgroundStyle) => void;
  onSelectSelectionLayer: () => void;
  onClose: () => void;
}

export function LayerPanel({
  layers,
  activeLayerId,
  backgroundStyle,
  selectionState,
  compositeThumbUrl,
  layerThumbs,
  onSelectLayer,
  onAddLayer,
  onDuplicateLayer,
  onImportImageToLayer,
  onFlipCanvasH,
  onFlipCanvasV,
  onToggleVisibility,
  onChangeOpacity,
  onChangeBlendMode,
  onToggleAlphaLock,
  onToggleClippingMask,
  onMoveLayer,
  onClearLayer,
  onInvertLayer,
  onTransformLayer,
  onFlipLayerH,
  onFlipLayerV,
  onMergeDown,
  onDeleteLayer,
  onOpenFX,
  onRenameLayer,
  onFlattenAll,
  onExportActiveLayer,
  onChangeBackground,
  onSelectSelectionLayer,
  onClose,
}: LayerPanelProps) {
  const [moreOpen, setMoreOpen] = useState(false);
  const [renamingId, setRenamingId] = useState<string | null>(null);
  const [renameText, setRenameText] = useState('');
  const fileRef = useRef<HTMLInputElement>(null);

  const activeLayer = layers.find((l) => l.id === activeLayerId) ?? layers[0];
  const displayLayers = [...layers].reverse(); // Top layer shown first

  const handleFile = (file: File | undefined) => {
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      onImportImageToLayer(String(reader.result), file.name.replace(/\.[^.]+$/, '') || 'Image');
    };
    reader.readAsDataURL(file);
  };

  return (
    <div
      className="m3-sheet-enter pointer-events-auto fixed bottom-20 left-1/2 z-40 flex h-[min(520px,76vh)] w-[min(430px,96vw)] -translate-x-1/2 flex-col overflow-hidden rounded-3xl border border-m3-outline-variant/60 bg-m3-surface-container-low/98 shadow-2xl backdrop-blur-md sm:left-auto sm:right-4 sm:translate-x-0"
      role="dialog"
      aria-label="Layers panel"
    >
      {/* Header */}
      <div className="flex items-center justify-between border-b border-m3-outline-variant/50 px-4 py-2.5">
        <div className="flex items-center gap-2">
          <Layers className="h-4 w-4 text-m3-primary" />
          <span className="font-display text-sm font-semibold">Layer</span>
          <span className="font-mono text-xs tabular-nums text-m3-on-surface-variant">
            {layers.length}
          </span>
        </div>
        <button
          type="button"
          onClick={onClose}
          aria-label="Close layers panel"
          className="flex h-8 w-8 items-center justify-center rounded-full text-m3-on-surface-variant hover:bg-m3-surface-container-high"
        >
          <X className="h-4 w-4" />
        </button>
      </div>

      {/* Main 3-column body matching Screenshot 3 */}
      <div className="flex flex-1 overflow-hidden">
        {/* Left mini preview + quick canvas actions */}
        <div className="flex w-[108px] shrink-0 flex-col border-r border-m3-outline-variant/50 bg-m3-surface-container">
          <div className="flex flex-1 items-center justify-center p-2">
            <div className="relative aspect-square w-full overflow-hidden rounded-xl border border-m3-outline-variant/70 checker-light shadow-inner">
              {compositeThumbUrl && (
                <img
                  src={compositeThumbUrl}
                  alt="Canvas preview"
                  className="h-full w-full object-contain"
                />
              )}
            </div>
          </div>

          <div className="grid grid-cols-2 gap-1 border-t border-m3-outline-variant/50 bg-m3-surface-container-high/80 p-1.5">
            <button
              type="button"
              onClick={onAddLayer}
              title="Add Layer"
              aria-label="Add layer"
              className="flex h-10 items-center justify-center rounded-xl bg-m3-surface-container-lowest text-m3-on-surface hover:bg-m3-primary-container hover:text-m3-on-primary-container transition-colors"
            >
              <Plus className="h-4 w-4" />
            </button>
            <button
              type="button"
              onClick={onFlipCanvasH}
              title="Flip Canvas Horizontal"
              aria-label="Flip canvas horizontally"
              className="flex h-10 items-center justify-center rounded-xl bg-m3-surface-container-lowest text-m3-on-surface hover:bg-m3-primary-container hover:text-m3-on-primary-container transition-colors"
            >
              <FlipHorizontal2 className="h-4 w-4" />
            </button>
            <button
              type="button"
              onClick={onDuplicateLayer}
              title="Duplicate Layer"
              aria-label="Duplicate active layer"
              className="flex h-10 items-center justify-center rounded-xl bg-m3-surface-container-lowest text-m3-on-surface hover:bg-m3-primary-container hover:text-m3-on-primary-container transition-colors"
            >
              <Copy className="h-4 w-4" />
            </button>
            <button
              type="button"
              onClick={onFlipCanvasV}
              title="Flip Canvas Vertical"
              aria-label="Flip canvas vertically"
              className="flex h-10 items-center justify-center rounded-xl bg-m3-surface-container-lowest text-m3-on-surface hover:bg-m3-primary-container hover:text-m3-on-primary-container transition-colors"
            >
              <FlipVertical2 className="h-4 w-4" />
            </button>
            <button
              type="button"
              onClick={() => fileRef.current?.click()}
              title="Import Image to Layer"
              aria-label="Import image to layer"
              className="col-span-2 flex h-9 items-center justify-center gap-1.5 rounded-xl bg-m3-surface-container-lowest text-[11px] font-medium text-m3-on-surface hover:bg-m3-primary-container hover:text-m3-on-primary-container transition-colors"
            >
              <Camera className="h-3.5 w-3.5" />
              Import
            </button>
            <input
              ref={fileRef}
              type="file"
              accept="image/*"
              className="hidden"
              onChange={(e) => {
                handleFile(e.target.files?.[0]);
                e.target.value = '';
              }}
            />
          </div>
        </div>

        {/* Center layer stack */}
        <div className="flex flex-1 flex-col overflow-hidden bg-m3-surface-container-lowest">
          <div className="thin-scroll flex-1 overflow-y-auto divide-y divide-m3-outline-variant/40">
            {/* Selection Layer row */}
            <button
              type="button"
              onClick={onSelectSelectionLayer}
              className="flex w-full items-center gap-2.5 px-2.5 py-2 text-left transition-colors hover:bg-m3-surface-container-low"
            >
              <div className="h-10 w-10 shrink-0 rounded-lg border border-pink-300/70 checker-selection" />
              <div className="min-w-0 flex-1">
                <div className="flex items-center gap-1.5 text-xs font-semibold text-m3-on-surface">
                  <BoxSelect className="h-3.5 w-3.5 text-pink-500" />
                  <span>Selection Layer</span>
                </div>
                <div className="mt-0.5 text-[11px] text-m3-on-surface-variant">
                  {selectionState.active ? selectionState.label : 'No Selection'}
                </div>
              </div>
            </button>

            {/* Layer rows */}
            {displayLayers.map((layer, revIdx) => {
              const selected = layer.id === activeLayerId;
              const isTop = revIdx === 0;
              const isBottom = revIdx === displayLayers.length - 1;
              return (
                <div
                  key={layer.id}
                  className={`flex items-center gap-2 px-2.5 py-2 transition-colors ${
                    selected
                      ? 'bg-m3-primary-container/55'
                      : 'hover:bg-m3-surface-container-low'
                  }`}
                >
                  {layer.clippingMask && (
                    <CornerDownRight className="h-3.5 w-3.5 shrink-0 text-m3-primary" />
                  )}
                  <button
                    type="button"
                    onClick={() => onSelectLayer(layer.id)}
                    className="relative h-11 w-11 shrink-0 overflow-hidden rounded-lg border border-m3-outline-variant/70 checker-light"
                    aria-label={`Select layer ${layer.name}`}
                  >
                    {layerThumbs[layer.id] && (
                      <img
                        src={layerThumbs[layer.id]}
                        alt=""
                        className="h-full w-full object-contain"
                      />
                    )}
                    {layer.alphaLock && (
                      <span
                        title="Alpha Lock On"
                        className="absolute bottom-0.5 right-0.5 flex h-4 w-4 items-center justify-center rounded bg-m3-primary text-[9px] font-bold text-m3-on-primary"
                      >
                        α
                      </span>
                    )}
                  </button>

                  <div className="min-w-0 flex-1">
                    {renamingId === layer.id ? (
                      <input
                        type="text"
                        autoFocus
                        value={renameText}
                        onChange={(e) => setRenameText(e.target.value)}
                        onBlur={() => {
                          if (renameText.trim()) onRenameLayer(layer.id, renameText.trim());
                          setRenamingId(null);
                        }}
                        onKeyDown={(e) => {
                          if (e.key === 'Enter') {
                            if (renameText.trim()) onRenameLayer(layer.id, renameText.trim());
                            setRenamingId(null);
                          }
                          if (e.key === 'Escape') setRenamingId(null);
                        }}
                        className="h-6 w-full rounded border border-m3-primary bg-m3-surface-container-lowest px-1.5 text-xs font-semibold"
                      />
                    ) : (
                      <button
                        type="button"
                        onClick={() => onSelectLayer(layer.id)}
                        onDoubleClick={() => {
                          setRenameText(layer.name);
                          setRenamingId(layer.id);
                        }}
                        className="block w-full truncate text-left text-xs font-semibold text-m3-on-surface"
                      >
                        {layer.name}
                      </button>
                    )}

                    <div className="mt-1 flex items-center gap-2 text-[11px] text-m3-on-surface-variant tabular-nums">
                      <button
                        type="button"
                        onClick={() => onToggleVisibility(layer.id)}
                        aria-label={layer.visible ? `Hide ${layer.name}` : `Show ${layer.name}`}
                        className={`transition-colors ${
                          layer.visible ? 'text-m3-on-surface' : 'text-m3-on-surface-variant/45'
                        }`}
                      >
                        {layer.visible ? <Eye className="h-3.5 w-3.5" /> : <EyeOff className="h-3.5 w-3.5" />}
                      </button>
                      <span>{layer.opacity}%</span>
                      <span aria-hidden="true">·</span>
                      <span className="truncate capitalize">{layer.blendMode}</span>
                    </div>
                  </div>

                  {/* Reorder Up/Down buttons */}
                  <div className="flex shrink-0 flex-col gap-0.5">
                    <button
                      type="button"
                      disabled={isTop}
                      onClick={() => onMoveLayer(layer.id, 'up')}
                      aria-label={`Move ${layer.name} up`}
                      className="flex h-5 w-5 items-center justify-center rounded text-m3-on-surface-variant hover:bg-m3-surface-container-high disabled:opacity-25"
                    >
                      <ArrowUp className="h-3 w-3" />
                    </button>
                    <button
                      type="button"
                      disabled={isBottom}
                      onClick={() => onMoveLayer(layer.id, 'down')}
                      aria-label={`Move ${layer.name} down`}
                      className="flex h-5 w-5 items-center justify-center rounded text-m3-on-surface-variant hover:bg-m3-surface-container-high disabled:opacity-25"
                    >
                      <ArrowDown className="h-3 w-3" />
                    </button>
                  </div>
                </div>
              );
            })}
          </div>

          {/* Background Selector row */}
          <div className="flex items-center justify-between gap-2 border-t border-m3-outline-variant/50 bg-m3-surface-container px-2.5 py-2">
            <span className="text-[11px] font-medium text-m3-on-surface-variant">Background</span>
            <div className="flex items-center gap-1.5">
              {(
                [
                  { id: 'white', label: 'White', cls: 'bg-white' },
                  { id: 'checker-light', label: 'Light Checker', cls: 'checker-light' },
                  { id: 'checker-dark', label: 'Dark Checker', cls: 'checker-dark' },
                  { id: 'transparent', label: 'Transparent', cls: 'bg-white relative overflow-hidden' },
                ] as const
              ).map((bg) => (
                <button
                  key={bg.id}
                  type="button"
                  title={bg.label}
                  aria-label={`Background ${bg.label}`}
                  onClick={() => onChangeBackground(bg.id)}
                  className={`h-6 w-6 rounded-md border transition-transform ${bg.cls} ${
                    backgroundStyle === bg.id
                      ? 'border-m3-primary ring-2 ring-m3-primary/40 scale-105'
                      : 'border-m3-outline-variant'
                  }`}
                >
                  {bg.id === 'transparent' && (
                    <span className="absolute inset-0 flex items-center justify-center">
                      <span className="h-px w-8 -rotate-45 bg-red-500" />
                    </span>
                  )}
                </button>
              ))}
            </div>
          </div>
        </div>

        {/* Right vertical action rail */}
        <div className="relative flex w-10 shrink-0 flex-col items-center justify-between border-l border-m3-outline-variant/50 bg-m3-surface-container-highest/55 py-1.5">
          <button
            type="button"
            onClick={onClearLayer}
            title="Clear Layer"
            aria-label="Clear active layer"
            className="flex h-8 w-8 items-center justify-center rounded-lg text-m3-on-surface hover:bg-m3-surface-container-lowest"
          >
            <Eraser className="h-4 w-4" />
          </button>
          <button
            type="button"
            onClick={onInvertLayer}
            title="Invert Colors"
            aria-label="Invert active layer colors"
            className="flex h-8 w-8 items-center justify-center rounded-lg text-m3-on-surface hover:bg-m3-surface-container-lowest"
          >
            <Contrast className="h-4 w-4" />
          </button>
          <button
            type="button"
            onClick={onTransformLayer}
            title="Transform Layer"
            aria-label="Transform active layer"
            className="flex h-8 w-8 items-center justify-center rounded-lg text-m3-on-surface hover:bg-m3-surface-container-lowest"
          >
            <Move className="h-4 w-4" />
          </button>
          <button
            type="button"
            onClick={onFlipLayerH}
            title="Flip Layer Horizontally"
            aria-label="Flip layer horizontally"
            className="flex h-8 w-8 items-center justify-center rounded-lg text-m3-on-surface hover:bg-m3-surface-container-lowest"
          >
            <FlipHorizontal2 className="h-4 w-4" />
          </button>
          <button
            type="button"
            onClick={onFlipLayerV}
            title="Flip Layer Vertically"
            aria-label="Flip layer vertically"
            className="flex h-8 w-8 items-center justify-center rounded-lg text-m3-on-surface hover:bg-m3-surface-container-lowest"
          >
            <FlipVertical2 className="h-4 w-4" />
          </button>
          <button
            type="button"
            onClick={onMergeDown}
            disabled={layers.findIndex((l) => l.id === activeLayerId) <= 0}
            title="Merge Down"
            aria-label="Merge layer down"
            className="flex h-8 w-8 items-center justify-center rounded-lg text-m3-on-surface hover:bg-m3-surface-container-lowest disabled:opacity-30"
          >
            <ArrowDownToLine className="h-4 w-4" />
          </button>
          <button
            type="button"
            onClick={onDeleteLayer}
            disabled={layers.length <= 1}
            title="Delete Layer"
            aria-label="Delete active layer"
            className="flex h-8 w-8 items-center justify-center rounded-lg text-m3-error hover:bg-red-500/10 disabled:opacity-30"
          >
            <Trash2 className="h-4 w-4" />
          </button>
          <button
            type="button"
            onClick={onOpenFX}
            title="Filter FX"
            aria-label="Open filter effects"
            className="flex h-8 w-8 items-center justify-center rounded-lg font-display text-[11px] font-bold text-m3-primary hover:bg-m3-primary-container"
          >
            FX
          </button>
          <button
            type="button"
            onClick={() => setMoreOpen((v) => !v)}
            title="More layer options"
            aria-label="More layer options"
            className="flex h-8 w-8 items-center justify-center rounded-lg text-m3-on-surface hover:bg-m3-surface-container-lowest"
          >
            <MoreVertical className="h-4 w-4" />
          </button>

          {moreOpen && activeLayer && (
            <div
              className="m3-popover-enter absolute bottom-9 right-10 z-30 w-44 rounded-2xl border border-m3-outline-variant/60 bg-m3-surface-container-lowest py-1.5 shadow-xl"
              onMouseLeave={() => setMoreOpen(false)}
            >
              <button
                type="button"
                onClick={() => {
                  setMoreOpen(false);
                  setRenameText(activeLayer.name);
                  setRenamingId(activeLayer.id);
                }}
                className="flex w-full items-center gap-2 px-3 py-2 text-left text-xs hover:bg-m3-surface-container"
              >
                Rename Layer
              </button>
              <button
                type="button"
                onClick={() => {
                  setMoreOpen(false);
                  onDuplicateLayer();
                }}
                className="flex w-full items-center gap-2 px-3 py-2 text-left text-xs hover:bg-m3-surface-container"
              >
                Duplicate Layer
              </button>
              <button
                type="button"
                onClick={() => {
                  setMoreOpen(false);
                  onFlattenAll();
                }}
                className="flex w-full items-center gap-2 px-3 py-2 text-left text-xs hover:bg-m3-surface-container"
              >
                <Sparkles className="h-3.5 w-3.5" />
                Flatten All Layers
              </button>
              <button
                type="button"
                onClick={() => {
                  setMoreOpen(false);
                  onExportActiveLayer();
                }}
                className="flex w-full items-center gap-2 px-3 py-2 text-left text-xs hover:bg-m3-surface-container"
              >
                Export Layer PNG
              </button>
            </div>
          )}
        </div>
      </div>

      {/* Bottom strip: Clipping, Alpha Lock, Blend Mode, Opacity */}
      {activeLayer && (
        <div className="space-y-2.5 border-t border-m3-outline-variant/50 bg-m3-surface-container-low px-3.5 py-2.5">
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={() => onToggleClippingMask(activeLayer.id)}
              aria-pressed={activeLayer.clippingMask}
              title="Clipping Mask"
              className={`flex h-9 flex-1 items-center justify-center gap-1.5 rounded-xl text-xs font-semibold transition-colors ${
                activeLayer.clippingMask
                  ? 'bg-m3-primary text-m3-on-primary'
                  : 'bg-m3-surface-container-highest text-m3-on-surface hover:bg-m3-primary-container'
              }`}
            >
              <CornerDownRight className="h-4 w-4" />
              <span className="hidden sm:inline">Clip</span>
            </button>
            <button
              type="button"
              onClick={() => onToggleAlphaLock(activeLayer.id)}
              aria-pressed={activeLayer.alphaLock}
              title="Alpha Lock"
              className={`flex h-9 flex-1 items-center justify-center gap-1.5 rounded-xl text-xs font-semibold transition-colors ${
                activeLayer.alphaLock
                  ? 'bg-m3-primary text-m3-on-primary'
                  : 'bg-m3-surface-container-highest text-m3-on-surface hover:bg-m3-primary-container'
              }`}
            >
              <Lock className="h-3.5 w-3.5" />
              <span>α</span>
            </button>
            <select
              aria-label="Layer blend mode"
              value={activeLayer.blendMode}
              onChange={(e) => onChangeBlendMode(activeLayer.id, e.target.value as BlendMode)}
              className="h-9 flex-[2] rounded-xl border border-m3-outline-variant bg-m3-surface-container-lowest px-2.5 text-xs font-semibold text-m3-on-surface"
            >
              {BLEND_MODES.map((m) => (
                <option key={m.value} value={m.value}>
                  {m.label}
                </option>
              ))}
            </select>
          </div>
          <M3Slider
            compact
            checker
            ariaLabel="Layer opacity"
            value={activeLayer.opacity}
            min={0}
            max={100}
            unit="%"
            onChange={(v) => onChangeOpacity(activeLayer.id, v)}
          />
        </div>
      )}
    </div>
  );
}
