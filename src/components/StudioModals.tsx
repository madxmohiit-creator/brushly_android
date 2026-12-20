import { Download, RotateCcw, X } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import type { FilterSettings, TextPlacementConfig } from '../types/studio';
import { DEFAULT_FILTERS } from '../utils/presets';
import { applyFiltersToCanvas } from '../utils/rasterOps';
import { clamp } from '../utils/color';
import { M3Slider } from './M3Slider';

/* ---------------- FILTER FX MODAL ---------------- */
interface FilterModalProps {
  open: boolean;
  sourceCanvas: HTMLCanvasElement | null;
  onApply: (filters: FilterSettings) => void;
  onClose: () => void;
}

export function FilterModal({ open, sourceCanvas, onApply, onClose }: FilterModalProps) {
  const [filters, setFilters] = useState<FilterSettings>({ ...DEFAULT_FILTERS });
  const previewRef = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    if (!open) {
      setFilters({ ...DEFAULT_FILTERS });
    }
  }, [open]);

  useEffect(() => {
    if (!open || !sourceCanvas || !previewRef.current) return;
    const maxPreview = 360;
    const ratio = Math.min(1, maxPreview / Math.max(sourceCanvas.width, sourceCanvas.height));
    const pw = Math.max(1, Math.round(sourceCanvas.width * ratio));
    const ph = Math.max(1, Math.round(sourceCanvas.height * ratio));

    const scaled = document.createElement('canvas');
    scaled.width = pw;
    scaled.height = ph;
    const sctx = scaled.getContext('2d');
    if (sctx) {
      sctx.drawImage(sourceCanvas, 0, 0, pw, ph);
      applyFiltersToCanvas(scaled, previewRef.current, filters);
    }
  }, [open, sourceCanvas, filters]);

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-end justify-center bg-black/45 p-0 backdrop-blur-[2px] sm:items-center sm:p-6"
      role="dialog"
      aria-modal="true"
      aria-label="Filter FX studio"
      onClick={onClose}
    >
      <div
        className="m3-sheet-enter flex max-h-[90vh] w-full max-w-lg flex-col overflow-hidden rounded-t-3xl bg-m3-surface-container-low text-m3-on-surface shadow-2xl sm:rounded-3xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between border-b border-m3-outline-variant/50 px-5 py-3.5">
          <h2 className="font-display text-base font-semibold">Filter FX</h2>
          <div className="flex items-center gap-1">
            <button
              type="button"
              onClick={() => setFilters({ ...DEFAULT_FILTERS })}
              aria-label="Reset filters"
              className="flex h-8 w-8 items-center justify-center rounded-full text-m3-on-surface-variant hover:bg-m3-surface-container-high"
            >
              <RotateCcw className="h-4 w-4" />
            </button>
            <button
              type="button"
              onClick={onClose}
              aria-label="Close filters"
              className="flex h-8 w-8 items-center justify-center rounded-full text-m3-on-surface-variant hover:bg-m3-surface-container-high"
            >
              <X className="h-4 w-4" />
            </button>
          </div>
        </div>

        <div className="flex justify-center border-b border-m3-outline-variant/40 checker-light p-3">
          <canvas
            ref={previewRef}
            className="max-h-44 max-w-full rounded-xl shadow-md"
          />
        </div>

        <div className="thin-scroll flex-1 overflow-y-auto px-5 py-4 space-y-3">
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={() => setFilters((f) => ({ ...f, grayscale: !f.grayscale }))}
              className={`h-9 flex-1 rounded-full text-xs font-semibold transition-colors ${
                filters.grayscale
                  ? 'bg-m3-primary text-m3-on-primary'
                  : 'bg-m3-surface-container-highest text-m3-on-surface'
              }`}
            >
              Grayscale
            </button>
            <button
              type="button"
              onClick={() => setFilters((f) => ({ ...f, invert: !f.invert }))}
              className={`h-9 flex-1 rounded-full text-xs font-semibold transition-colors ${
                filters.invert
                  ? 'bg-m3-primary text-m3-on-primary'
                  : 'bg-m3-surface-container-highest text-m3-on-surface'
              }`}
            >
              Invert Colors
            </button>
          </div>

          <M3Slider compact label="Brightness" value={filters.brightness} min={-100} max={100} unit="%" onChange={(brightness) => setFilters({ ...filters, brightness })} />
          <M3Slider compact label="Contrast" value={filters.contrast} min={-100} max={100} unit="%" onChange={(contrast) => setFilters({ ...filters, contrast })} />
          <M3Slider compact label="Hue Shift" value={filters.hue} min={-180} max={180} unit="°" onChange={(hue) => setFilters({ ...filters, hue })} />
          <M3Slider compact label="Saturation" value={filters.saturation} min={-100} max={100} unit="%" onChange={(saturation) => setFilters({ ...filters, saturation })} />
          <M3Slider compact label="Gaussian Blur" value={filters.blur} min={0} max={20} step={0.5} unit="px" onChange={(blur) => setFilters({ ...filters, blur })} />
          <M3Slider compact label="Sharpen" value={filters.sharpen} min={0} max={100} unit="%" onChange={(sharpen) => setFilters({ ...filters, sharpen })} />
          <M3Slider compact label="Posterize Levels" value={filters.posterize} min={0} max={16} displayValue={filters.posterize < 2 ? 'OFF' : `${filters.posterize}`} onChange={(posterize) => setFilters({ ...filters, posterize })} />
          <M3Slider compact label="Pixelate" value={filters.pixelate} min={1} max={32} displayValue={filters.pixelate <= 1 ? 'OFF' : `${filters.pixelate}px`} onChange={(pixelate) => setFilters({ ...filters, pixelate })} />
          <M3Slider compact label="Vignette" value={filters.vignette} min={0} max={100} unit="%" onChange={(vignette) => setFilters({ ...filters, vignette })} />
          <M3Slider compact label="Film Noise" value={filters.noise} min={0} max={100} unit="%" onChange={(noise) => setFilters({ ...filters, noise })} />
        </div>

        <div className="flex items-center justify-end gap-2 border-t border-m3-outline-variant/50 px-5 py-3">
          <button
            type="button"
            onClick={onClose}
            className="h-9 rounded-full px-4 text-xs font-semibold text-m3-on-surface-variant hover:bg-m3-surface-container-high"
          >
            Cancel
          </button>
          <button
            type="button"
            onClick={() => {
              onApply(filters);
              onClose();
            }}
            className="h-9 rounded-full bg-m3-primary px-6 text-xs font-semibold text-m3-on-primary hover:opacity-92"
          >
            Apply Filter
          </button>
        </div>
      </div>
    </div>
  );
}

/* ---------------- TEXT TOOL MODAL ---------------- */
interface TextModalProps {
  open: boolean;
  defaultColor: string;
  onAddText: (config: TextPlacementConfig) => void;
  onClose: () => void;
}

export function TextModal({ open, defaultColor, onAddText, onClose }: TextModalProps) {
  const [text, setText] = useState('Hello Canvas');
  const [fontFamily, setFontFamily] = useState('Plus Jakarta Sans');
  const [fontSize, setFontSize] = useState(72);
  const [bold, setBold] = useState(true);
  const [italic, setItalic] = useState(false);
  const [align, setAlign] = useState<'left' | 'center' | 'right'>('center');
  const [color, setColor] = useState(defaultColor);
  const [outlineEnabled, setOutlineEnabled] = useState(false);
  const [outlineColor, setOutlineColor] = useState('#FFFFFF');
  const [outlineWidth, setOutlineWidth] = useState(6);

  useEffect(() => {
    if (open) setColor(defaultColor);
  }, [open, defaultColor]);

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/45 p-4 backdrop-blur-[2px]"
      role="dialog"
      aria-modal="true"
      aria-label="Add text"
      onClick={onClose}
    >
      <div
        className="m3-sheet-enter w-full max-w-md rounded-3xl bg-m3-surface-container-low p-5 text-m3-on-surface shadow-2xl space-y-4"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between">
          <h2 className="font-display text-base font-semibold">Add Text Layer</h2>
          <button type="button" onClick={onClose} aria-label="Close" className="rounded-full p-1 hover:bg-m3-surface-container-high">
            <X className="h-4 w-4" />
          </button>
        </div>

        <textarea
          value={text}
          onChange={(e) => setText(e.target.value)}
          rows={3}
          placeholder="Type your text..."
          className="w-full rounded-2xl border border-m3-outline-variant bg-m3-surface-container-lowest p-3 text-sm text-m3-on-surface focus:border-m3-primary focus:outline-none"
        />

        <div className="grid grid-cols-2 gap-3">
          <label className="flex flex-col gap-1 text-xs font-medium text-m3-on-surface-variant">
            Font
            <select
              value={fontFamily}
              onChange={(e) => setFontFamily(e.target.value)}
              className="h-9 rounded-xl border border-m3-outline-variant bg-m3-surface-container-lowest px-2.5 text-xs text-m3-on-surface"
            >
              <option value="Plus Jakarta Sans">Plus Jakarta Sans</option>
              <option value="DM Sans">DM Sans</option>
              <option value="Georgia">Georgia Serif</option>
              <option value="JetBrains Mono">JetBrains Mono</option>
              <option value="Impact">Impact Display</option>
            </select>
          </label>
          <label className="flex flex-col gap-1 text-xs font-medium text-m3-on-surface-variant">
            Text Color
            <input
              type="color"
              value={color}
              onChange={(e) => setColor(e.target.value)}
              className="h-9 w-full cursor-pointer rounded-xl border border-m3-outline-variant bg-transparent p-0.5"
            />
          </label>
        </div>

        <M3Slider compact label="Size" value={fontSize} min={16} max={240} unit="px" onChange={setFontSize} />

        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() => setBold((v) => !v)}
            className={`h-9 flex-1 rounded-xl text-xs font-bold ${
              bold ? 'bg-m3-primary text-m3-on-primary' : 'bg-m3-surface-container-highest'
            }`}
          >
            Bold
          </button>
          <button
            type="button"
            onClick={() => setItalic((v) => !v)}
            className={`h-9 flex-1 rounded-xl text-xs italic font-semibold ${
              italic ? 'bg-m3-primary text-m3-on-primary' : 'bg-m3-surface-container-highest'
            }`}
          >
            Italic
          </button>
          {(['left', 'center', 'right'] as const).map((a) => (
            <button
              key={a}
              type="button"
              onClick={() => setAlign(a)}
              className={`h-9 flex-1 rounded-xl text-xs font-medium capitalize ${
                align === a ? 'bg-m3-primary text-m3-on-primary' : 'bg-m3-surface-container-highest'
              }`}
            >
              {a}
            </button>
          ))}
        </div>

        <div className="space-y-2 rounded-2xl bg-m3-surface-container p-3">
          <div className="flex items-center justify-between">
            <span className="text-xs font-medium">Outline Stroke</span>
            <input
              type="checkbox"
              checked={outlineEnabled}
              onChange={(e) => setOutlineEnabled(e.target.checked)}
              className="h-4 w-4 accent-m3-primary"
            />
          </div>
          {outlineEnabled && (
            <div className="flex items-center gap-3">
              <input
                type="color"
                value={outlineColor}
                onChange={(e) => setOutlineColor(e.target.value)}
                className="h-8 w-12 rounded border border-m3-outline-variant bg-transparent"
              />
              <div className="flex-1">
                <M3Slider compact value={outlineWidth} min={1} max={24} unit="px" onChange={setOutlineWidth} />
              </div>
            </div>
          )}
        </div>

        <div className="flex justify-end gap-2">
          <button type="button" onClick={onClose} className="h-9 rounded-full px-4 text-xs font-semibold hover:bg-m3-surface-container-high">
            Cancel
          </button>
          <button
            type="button"
            disabled={!text.trim()}
            onClick={() => {
              onAddText({
                text,
                fontFamily,
                fontSize,
                bold,
                italic,
                align,
                color,
                outlineEnabled,
                outlineColor,
                outlineWidth,
              });
              onClose();
            }}
            className="h-9 rounded-full bg-m3-primary px-6 text-xs font-semibold text-m3-on-primary disabled:opacity-40"
          >
            Place Text
          </button>
        </div>
      </div>
    </div>
  );
}

/* ---------------- CANVAS RESIZE MODAL ---------------- */
interface CanvasResizeModalProps {
  open: boolean;
  width: number;
  height: number;
  onApply: (newW: number, newH: number) => void;
  onClose: () => void;
}

export function CanvasResizeModal({ open, width, height, onApply, onClose }: CanvasResizeModalProps) {
  const [w, setW] = useState(width);
  const [h, setH] = useState(height);

  useEffect(() => {
    if (open) {
      setW(width);
      setH(height);
    }
  }, [open, width, height]);

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/45 p-4 backdrop-blur-[2px]"
      role="dialog"
      aria-modal="true"
      aria-label="Resize canvas"
      onClick={onClose}
    >
      <div
        className="m3-sheet-enter w-full max-w-sm rounded-3xl bg-m3-surface-container-low p-5 text-m3-on-surface shadow-2xl space-y-4"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between">
          <h2 className="font-display text-base font-semibold">Canvas Size</h2>
          <button type="button" onClick={onClose} aria-label="Close" className="rounded-full p-1 hover:bg-m3-surface-container-high">
            <X className="h-4 w-4" />
          </button>
        </div>
        <div className="grid grid-cols-2 gap-3">
          <label className="flex flex-col gap-1 text-xs font-medium text-m3-on-surface-variant">
            Width (px)
            <input
              type="number"
              min={64}
              max={4096}
              value={w}
              onChange={(e) => setW(Number(e.target.value))}
              className="h-10 rounded-xl border border-m3-outline-variant bg-m3-surface-container-lowest px-3 font-mono text-sm tabular-nums"
            />
          </label>
          <label className="flex flex-col gap-1 text-xs font-medium text-m3-on-surface-variant">
            Height (px)
            <input
              type="number"
              min={64}
              max={4096}
              value={h}
              onChange={(e) => setH(Number(e.target.value))}
              className="h-10 rounded-xl border border-m3-outline-variant bg-m3-surface-container-lowest px-3 font-mono text-sm tabular-nums"
            />
          </label>
        </div>
        <div className="flex justify-end gap-2">
          <button type="button" onClick={onClose} className="h-9 rounded-full px-4 text-xs font-semibold hover:bg-m3-surface-container-high">
            Cancel
          </button>
          <button
            type="button"
            onClick={() => {
              onApply(clamp(Math.round(w), 64, 4096), clamp(Math.round(h), 64, 4096));
              onClose();
            }}
            className="h-9 rounded-full bg-m3-primary px-6 text-xs font-semibold text-m3-on-primary"
          >
            Resize
          </button>
        </div>
      </div>
    </div>
  );
}

/* ---------------- FRAME DIVIDER MODAL ---------------- */
interface FrameDividerModalProps {
  open: boolean;
  onApply: (cols: number, rows: number, borderWidth: number, gutter: number, color: string) => void;
  onClose: () => void;
}

export function FrameDividerModal({ open, onApply, onClose }: FrameDividerModalProps) {
  const [cols, setCols] = useState(2);
  const [rows, setRows] = useState(2);
  const [borderWidth, setBorderWidth] = useState(8);
  const [gutter, setGutter] = useState(32);
  const [color, setColor] = useState('#181C24');

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/45 p-4 backdrop-blur-[2px]"
      role="dialog"
      aria-modal="true"
      aria-label="Comic frame divider"
      onClick={onClose}
    >
      <div
        className="m3-sheet-enter w-full max-w-sm rounded-3xl bg-m3-surface-container-low p-5 text-m3-on-surface shadow-2xl space-y-4"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between">
          <h2 className="font-display text-base font-semibold">Frame Divider</h2>
          <button type="button" onClick={onClose} aria-label="Close" className="rounded-full p-1 hover:bg-m3-surface-container-high">
            <X className="h-4 w-4" />
          </button>
        </div>
        <M3Slider compact label="Columns" value={cols} min={1} max={4} onChange={setCols} />
        <M3Slider compact label="Rows" value={rows} min={1} max={5} onChange={setRows} />
        <M3Slider compact label="Border Thickness" value={borderWidth} min={2} max={24} unit="px" onChange={setBorderWidth} />
        <M3Slider compact label="Gutter Spacing" value={gutter} min={8} max={96} unit="px" onChange={setGutter} />
        <label className="flex items-center justify-between text-xs font-medium text-m3-on-surface-variant">
          Frame Border Color
          <input
            type="color"
            value={color}
            onChange={(e) => setColor(e.target.value)}
            className="h-8 w-14 rounded-lg border border-m3-outline-variant bg-transparent"
          />
        </label>
        <div className="flex justify-end gap-2">
          <button type="button" onClick={onClose} className="h-9 rounded-full px-4 text-xs font-semibold hover:bg-m3-surface-container-high">
            Cancel
          </button>
          <button
            type="button"
            onClick={() => {
              onApply(cols, rows, borderWidth, gutter, color);
              onClose();
            }}
            className="h-9 rounded-full bg-m3-primary px-6 text-xs font-semibold text-m3-on-primary"
          >
            Add Frames
          </button>
        </div>
      </div>
    </div>
  );
}

/* ---------------- EXPORT MODAL ---------------- */
interface ExportModalProps {
  open: boolean;
  title: string;
  width: number;
  height: number;
  onExport: (format: 'png' | 'jpeg', transparent: boolean) => void;
  onClose: () => void;
}

export function ExportModal({ open, title, width, height, onExport, onClose }: ExportModalProps) {
  const [format, setFormat] = useState<'png' | 'jpeg'>('png');
  const [transparent, setTransparent] = useState(false);

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/45 p-4 backdrop-blur-[2px]"
      role="dialog"
      aria-modal="true"
      aria-label="Export artwork"
      onClick={onClose}
    >
      <div
        className="m3-sheet-enter w-full max-w-sm rounded-3xl bg-m3-surface-container-low p-5 text-m3-on-surface shadow-2xl space-y-4"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between">
          <h2 className="font-display text-base font-semibold">Export Artwork</h2>
          <button type="button" onClick={onClose} aria-label="Close" className="rounded-full p-1 hover:bg-m3-surface-container-high">
            <X className="h-4 w-4" />
          </button>
        </div>
        <div className="rounded-2xl bg-m3-surface-container px-3.5 py-2.5 text-xs text-m3-on-surface-variant tabular-nums">
          <span className="font-semibold text-m3-on-surface">{title}</span>
          <span aria-hidden="true"> · </span>
          {width} × {height} px
        </div>
        <div className="grid grid-cols-2 rounded-xl bg-m3-surface-container-highest p-0.5">
          {(['png', 'jpeg'] as const).map((fmt) => (
            <button
              key={fmt}
              type="button"
              onClick={() => setFormat(fmt)}
              className={`rounded-lg py-2 text-xs font-semibold uppercase ${
                format === fmt ? 'bg-m3-surface-container-lowest shadow-xs' : 'text-m3-on-surface-variant'
              }`}
            >
              {fmt === 'png' ? 'PNG' : 'JPEG'}
            </button>
          ))}
        </div>
        {format === 'png' && (
          <label className="flex items-center justify-between text-xs font-medium">
            Transparent Background
            <input
              type="checkbox"
              checked={transparent}
              onChange={(e) => setTransparent(e.target.checked)}
              className="h-4 w-4 accent-m3-primary"
            />
          </label>
        )}
        <div className="flex justify-end gap-2">
          <button type="button" onClick={onClose} className="h-9 rounded-full px-4 text-xs font-semibold hover:bg-m3-surface-container-high">
            Cancel
          </button>
          <button
            type="button"
            onClick={() => {
              onExport(format, transparent);
              onClose();
            }}
            className="flex h-9 items-center gap-1.5 rounded-full bg-m3-primary px-6 text-xs font-semibold text-m3-on-primary"
          >
            <Download className="h-3.5 w-3.5" />
            Download
          </button>
        </div>
      </div>
    </div>
  );
}
