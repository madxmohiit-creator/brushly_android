import {
  ChevronLeft,
  ChevronRight,
  Lock,
  Plus,
  Search,
  Trash2,
  Unlock,
  X,
} from 'lucide-react';
import { useEffect, useMemo, useRef, useState } from 'react';
import type { BrushCategory, BrushPreset, BrushTab } from '../types/studio';
import { BRUSH_CATEGORIES } from '../utils/presets';
import { renderBrushPreviewCanvas } from '../utils/rasterOps';
import { M3Slider } from './M3Slider';

interface BrushPanelProps {
  brushes: BrushPreset[];
  activeBrushId: string;
  brushSize: number;
  brushOpacity: number;
  color: string;
  onSelectBrush: (brush: BrushPreset) => void;
  onChangeSize: (size: number) => void;
  onChangeOpacity: (opacity: number) => void;
  onDuplicateBrush: (brush: BrushPreset) => void;
  onUpdateBrush: (brush: BrushPreset) => void;
  onDeleteCustomBrush: (id: string) => void;
  onClose: () => void;
}

function BrushStrokeThumb({
  brush,
  sizeOverride,
  color,
  large = false,
}: {
  brush: BrushPreset;
  sizeOverride?: number;
  color: string;
  large?: boolean;
}) {
  const ref = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    if (!ref.current) return;
    renderBrushPreviewCanvas(ref.current, brush, color, sizeOverride);
  }, [brush, sizeOverride, color]);

  return (
    <canvas
      ref={ref}
      width={large ? 320 : 200}
      height={large ? 64 : 36}
      className={large ? 'h-16 w-full' : 'h-9 w-full'}
    />
  );
}

export function BrushPanel({
  brushes,
  activeBrushId,
  brushSize,
  brushOpacity,
  color,
  onSelectBrush,
  onChangeSize,
  onChangeOpacity,
  onDuplicateBrush,
  onUpdateBrush,
  onDeleteCustomBrush,
  onClose,
}: BrushPanelProps) {
  const [tab, setTab] = useState<BrushTab>('basic');
  const [category, setCategory] = useState<BrushCategory>('All');
  const [searchOpen, setSearchOpen] = useState(false);
  const [query, setQuery] = useState('');
  const [editingId, setEditingId] = useState<string | null>(null);

  const activeBrush = brushes.find((b) => b.id === activeBrushId) ?? brushes[0];
  const editingBrush = editingId ? brushes.find((b) => b.id === editingId) ?? null : null;

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return brushes.filter((b) => {
      if (tab === 'custom') {
        if (!b.isCustom) return false;
      } else if (tab === 'featured') {
        if (b.tab !== 'featured') return false;
      } else if (b.isCustom) {
        return false;
      }
      if (category !== 'All' && b.category !== category) return false;
      if (q && !b.name.toLowerCase().includes(q) && !b.category.toLowerCase().includes(q)) return false;
      return true;
    });
  }, [brushes, tab, category, query]);

  return (
    <div
      className="m3-sheet-enter pointer-events-auto fixed bottom-20 left-1/2 z-40 flex h-[min(560px,78vh)] w-[min(420px,95vw)] -translate-x-1/2 flex-col overflow-hidden rounded-3xl border border-m3-outline-variant/60 bg-m3-surface-container-low/98 shadow-2xl backdrop-blur-md sm:left-4 sm:translate-x-0"
      role="dialog"
      aria-label="Brush library"
    >
      {/* Header */}
      <div className="flex items-center justify-between px-4 pt-3 pb-2">
        <div className="flex items-center gap-2">
          {editingBrush && (
            <button
              type="button"
              onClick={() => setEditingId(null)}
              aria-label="Back to brush list"
              className="flex h-7 w-7 items-center justify-center rounded-full hover:bg-m3-surface-container-high"
            >
              <ChevronLeft className="h-4 w-4" />
            </button>
          )}
          <span className="font-display text-base font-semibold tabular-nums">
            {editingBrush ? editingBrush.name : `Brush (${brushes.length})`}
          </span>
        </div>
        <button
          type="button"
          onClick={onClose}
          aria-label="Close brush library"
          className="flex h-8 w-8 items-center justify-center rounded-full text-m3-on-surface-variant hover:bg-m3-surface-container-high"
        >
          <X className="h-4 w-4" />
        </button>
      </div>

      {/* Live Preview Banner */}
      <div className="mx-3 mb-2.5 overflow-hidden rounded-2xl border border-m3-outline-variant/60 checker-light relative">
        <BrushStrokeThumb
          large
          brush={editingBrush ?? activeBrush}
          sizeOverride={editingBrush ? undefined : brushSize}
          color={color}
        />
        <div className="flex items-center justify-between bg-white/80 px-3 py-1 backdrop-blur-xs">
          <span className="text-xs font-semibold text-slate-900">
            {(editingBrush ?? activeBrush).name}
          </span>
          <button
            type="button"
            aria-label={activeBrush.locked ? 'Unlock brush settings' : 'Lock brush settings'}
            onClick={() =>
              onUpdateBrush({
                ...activeBrush,
                locked: !activeBrush.locked,
              })
            }
            className="text-slate-600 hover:text-slate-900"
          >
            {activeBrush.locked ? <Lock className="h-3.5 w-3.5" /> : <Unlock className="h-3.5 w-3.5" />}
          </button>
        </div>
      </div>

      {editingBrush ? (
        /* Brush Settings Editor */
        <div className="thin-scroll flex-1 overflow-y-auto px-4 pb-3 space-y-3">
          <label className="flex flex-col gap-1 text-xs font-medium text-m3-on-surface-variant">
            Brush Name
            <input
              type="text"
              value={editingBrush.name}
              onChange={(e) => onUpdateBrush({ ...editingBrush, name: e.target.value })}
              className="h-9 rounded-xl border border-m3-outline-variant bg-m3-surface-container-lowest px-3 text-sm text-m3-on-surface"
            />
          </label>

          <M3Slider
            label="Hardness"
            value={Math.round(editingBrush.hardness * 100)}
            min={5}
            max={100}
            unit="%"
            onChange={(v) => onUpdateBrush({ ...editingBrush, hardness: v / 100 })}
          />
          <M3Slider
            label="Flow"
            value={Math.round(editingBrush.flow * 100)}
            min={5}
            max={100}
            unit="%"
            onChange={(v) => onUpdateBrush({ ...editingBrush, flow: v / 100 })}
          />
          <M3Slider
            label="Spacing"
            value={Math.round(editingBrush.spacing * 100)}
            min={4}
            max={60}
            unit="%"
            onChange={(v) => onUpdateBrush({ ...editingBrush, spacing: v / 100 })}
          />
          <M3Slider
            label="Scatter / Position Jitter"
            value={Math.round(editingBrush.jitterPosition * 100)}
            min={0}
            max={100}
            unit="%"
            onChange={(v) => onUpdateBrush({ ...editingBrush, jitterPosition: v / 100 })}
          />
          <M3Slider
            label="Size Jitter"
            value={Math.round(editingBrush.jitterSize * 100)}
            min={0}
            max={100}
            unit="%"
            onChange={(v) => onUpdateBrush({ ...editingBrush, jitterSize: v / 100 })}
          />
          <M3Slider
            label="Opacity Jitter"
            value={Math.round(editingBrush.jitterOpacity * 100)}
            min={0}
            max={100}
            unit="%"
            onChange={(v) => onUpdateBrush({ ...editingBrush, jitterOpacity: v / 100 })}
          />
          <M3Slider
            label="Start Taper"
            value={Math.round(editingBrush.taperStart * 100)}
            min={0}
            max={100}
            unit="%"
            onChange={(v) => onUpdateBrush({ ...editingBrush, taperStart: v / 100 })}
          />
          <M3Slider
            label="End Taper"
            value={Math.round(editingBrush.taperEnd * 100)}
            min={0}
            max={100}
            unit="%"
            onChange={(v) => onUpdateBrush({ ...editingBrush, taperEnd: v / 100 })}
          />
          <M3Slider
            label="Roundness"
            value={Math.round(editingBrush.roundness * 100)}
            min={15}
            max={100}
            unit="%"
            onChange={(v) => onUpdateBrush({ ...editingBrush, roundness: v / 100 })}
          />
          <M3Slider
            label="Texture Grain"
            value={Math.round(editingBrush.textureStrength * 100)}
            min={0}
            max={100}
            unit="%"
            onChange={(v) => onUpdateBrush({ ...editingBrush, textureStrength: v / 100 })}
          />

          {editingBrush.isCustom && (
            <button
              type="button"
              onClick={() => {
                onDeleteCustomBrush(editingBrush.id);
                setEditingId(null);
              }}
              className="flex h-9 w-full items-center justify-center gap-2 rounded-full bg-red-500/12 text-xs font-semibold text-m3-error hover:bg-red-500/20"
            >
              <Trash2 className="h-3.5 w-3.5" />
              Delete Custom Brush
            </button>
          )}
        </div>
      ) : (
        <>
          {/* Tabs + Search */}
          <div className="flex items-center gap-2 px-3 pb-2">
            <div className="grid flex-1 grid-cols-3 rounded-xl bg-m3-surface-container-highest p-0.5">
              {(
                [
                  { id: 'basic', label: 'Basic' },
                  { id: 'custom', label: 'Custom' },
                  { id: 'featured', label: 'Featured' },
                ] as const
              ).map((t) => (
                <button
                  key={t.id}
                  type="button"
                  onClick={() => setTab(t.id)}
                  className={`rounded-lg py-1.5 text-xs font-semibold transition-colors ${
                    tab === t.id
                      ? 'bg-m3-surface-container-lowest text-m3-on-surface shadow-xs'
                      : 'text-m3-on-surface-variant hover:text-m3-on-surface'
                  }`}
                >
                  {t.label}
                </button>
              ))}
            </div>
            <button
              type="button"
              aria-label="Search brushes"
              onClick={() => setSearchOpen((v) => !v)}
              className={`flex h-8 w-8 shrink-0 items-center justify-center rounded-full transition-colors ${
                searchOpen
                  ? 'bg-m3-primary text-m3-on-primary'
                  : 'bg-m3-surface-container-highest text-m3-on-surface'
              }`}
            >
              <Search className="h-4 w-4" />
            </button>
          </div>

          {searchOpen && (
            <div className="px-3 pb-2">
              <input
                type="search"
                autoFocus
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                placeholder="Search brush name..."
                className="h-9 w-full rounded-xl border border-m3-outline-variant bg-m3-surface-container-lowest px-3 text-xs text-m3-on-surface"
              />
            </div>
          )}

          {/* Category Rail + List */}
          <div className="flex flex-1 overflow-hidden border-y border-m3-outline-variant/50">
            <aside className="thin-scroll w-[104px] shrink-0 overflow-y-auto bg-m3-surface-container border-r border-m3-outline-variant/50 py-1">
              {BRUSH_CATEGORIES.map((cat) => {
                const active = category === cat;
                return (
                  <button
                    key={cat}
                    type="button"
                    onClick={() => setCategory(cat)}
                    className={`w-full px-2 py-2.5 text-center text-[11px] font-medium leading-tight transition-colors ${
                      active
                        ? 'bg-m3-primary-container text-m3-on-primary-container font-semibold'
                        : 'text-m3-on-surface-variant hover:bg-m3-surface-container-high hover:text-m3-on-surface'
                    }`}
                  >
                    {cat}
                  </button>
                );
              })}
            </aside>

            <div className="thin-scroll flex-1 overflow-y-auto bg-m3-surface-container-lowest divide-y divide-m3-outline-variant/40">
              {filtered.length === 0 ? (
                <div className="flex h-full flex-col items-center justify-center p-4 text-center text-xs text-m3-on-surface-variant">
                  {tab === 'custom'
                    ? 'Tap + on any Basic brush to duplicate and customize it here.'
                    : 'No brushes match this filter.'}
                </div>
              ) : (
                filtered.map((brush) => {
                  const selected = brush.id === activeBrushId;
                  return (
                    <div
                      key={brush.id}
                      className={`flex items-center gap-2 px-2.5 py-2 transition-colors ${
                        selected ? 'bg-m3-primary-container/35' : 'hover:bg-m3-surface-container-low'
                      }`}
                    >
                      <button
                        type="button"
                        onClick={() => onSelectBrush(brush)}
                        className="flex min-w-0 flex-1 flex-col text-left"
                      >
                        <div className="flex items-center justify-between gap-2">
                          <span className="truncate text-xs font-semibold text-m3-on-surface">
                            {brush.name}
                          </span>
                          <span className="font-mono text-[11px] tabular-nums text-m3-on-surface-variant">
                            {brush.defaultSize.toFixed(1)}
                          </span>
                        </div>
                        <BrushStrokeThumb
                          brush={brush}
                          color={selected ? '#2554D9' : '#181C24'}
                        />
                      </button>

                      <div className="flex shrink-0 flex-col gap-1">
                        <button
                          type="button"
                          aria-label={`Duplicate ${brush.name} to Custom`}
                          title="Duplicate to Custom"
                          onClick={() => {
                            onDuplicateBrush(brush);
                            setTab('custom');
                          }}
                          className="flex h-7 w-7 items-center justify-center rounded-full border border-m3-outline-variant/60 text-m3-on-surface-variant hover:bg-m3-surface-container-high hover:text-m3-on-surface"
                        >
                          <Plus className="h-3.5 w-3.5" />
                        </button>
                        <button
                          type="button"
                          aria-label={`Edit ${brush.name} settings`}
                          title="Brush settings"
                          onClick={() => {
                            onSelectBrush(brush);
                            setEditingId(brush.id);
                          }}
                          className="flex h-7 w-7 items-center justify-center rounded-full border border-m3-outline-variant/60 text-m3-on-surface-variant hover:bg-m3-surface-container-high hover:text-m3-on-surface"
                        >
                          <ChevronRight className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    </div>
                  );
                })
              )}
            </div>
          </div>
        </>
      )}

      {/* Pinned Thickness & Opacity Sliders */}
      <div className="space-y-2 bg-m3-surface-container-low px-4 py-3">
        <M3Slider
          compact
          label="Thickness"
          value={brushSize}
          min={1}
          max={200}
          step={brushSize < 10 ? 0.5 : 1}
          displayValue={`${brushSize < 10 ? brushSize.toFixed(1) : Math.round(brushSize)}px`}
          onChange={onChangeSize}
        />
        <M3Slider
          compact
          checker
          label="Opacity"
          value={brushOpacity}
          min={1}
          max={100}
          unit="%"
          trackBackground={`linear-gradient(to right, transparent, ${color})`}
          onChange={onChangeOpacity}
        />
      </div>
    </div>
  );
}
