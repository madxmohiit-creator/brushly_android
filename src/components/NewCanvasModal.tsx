import {
  Camera,
  Pencil,
  Smartphone,
  Square,
  RectangleVertical,
  RectangleHorizontal,
  Smile,
  BookOpen,
  FileText,
  X,
} from 'lucide-react';
import { useRef, useState } from 'react';
import type { CanvasPreset } from '../types/studio';
import { CANVAS_PRESETS, DPI_OPTIONS } from '../utils/presets';
import { clamp } from '../utils/color';

interface NewCanvasModalProps {
  open: boolean;
  onClose: () => void;
  onCreateProject: (opts: {
    title: string;
    width: number;
    height: number;
    dpi: number;
    imageDataUrl?: string;
  }) => void;
}

function PresetIcon({ icon }: { icon: CanvasPreset['icon'] }) {
  const cls = 'h-5 w-5 text-m3-on-surface-variant';
  switch (icon) {
    case 'custom':
      return <Square className="h-5 w-5 stroke-[1.5] stroke-dashed text-m3-primary" />;
    case 'phone':
      return <Smartphone className={cls} />;
    case 'square':
      return <Square className={cls} />;
    case 'portrait':
    case 'vertical':
      return <RectangleVertical className={cls} />;
    case 'banner':
      return <RectangleHorizontal className={cls} />;
    case 'stamp':
      return <Smile className={cls} />;
    case 'manga':
      return <BookOpen className={cls} />;
    case 'paper':
      return <FileText className={cls} />;
  }
}

export function NewCanvasModal({
  open,
  onClose,
  onCreateProject,
}: NewCanvasModalProps) {
  const [title, setTitle] = useState('Untitled Artwork');
  const [customW, setCustomW] = useState(1200);
  const [customH, setCustomH] = useState(1200);
  const [editingCustom, setEditingCustom] = useState(false);
  const [dpiByPreset, setDpiByPreset] = useState<Record<string, number>>(() =>
    Object.fromEntries(CANVAS_PRESETS.map((p) => [p.id, p.dpi])),
  );
  const [errorMsg, setErrorMsg] = useState('');
  const fileRef = useRef<HTMLInputElement>(null);

  if (!open) return null;

  const getScaledSize = (preset: CanvasPreset): { w: number; h: number; dpi: number } => {
    if (!preset.supportsDpi) {
      return { w: preset.width, h: preset.height, dpi: preset.dpi };
    }
    const dpi = dpiByPreset[preset.id] ?? preset.dpi;
    const scale = dpi / preset.dpi;
    // Cap browser canvas dimensions to 2400px on long side for snappy drawing while keeping DPI metadata
    const rawW = Math.round(preset.width * scale);
    const rawH = Math.round(preset.height * scale);
    return { w: rawW, h: rawH, dpi };
  };

  const handleCreateCustom = () => {
    const w = clamp(Math.round(customW), 64, 4096);
    const h = clamp(Math.round(customH), 64, 4096);
    if (!Number.isFinite(w) || !Number.isFinite(h) || w < 64 || h < 64) {
      setErrorMsg('Dimensions must be between 64 and 4096 px.');
      return;
    }
    setErrorMsg('');
    onCreateProject({
      title: title.trim() || 'Untitled Artwork',
      width: w,
      height: h,
      dpi: 150,
    });
    onClose();
  };

  const handlePickPreset = (preset: CanvasPreset) => {
    if (preset.id === 'custom') {
      if (editingCustom) handleCreateCustom();
      else setEditingCustom(true);
      return;
    }
    const { w, h, dpi } = getScaledSize(preset);
    onCreateProject({
      title: title.trim() || `${preset.label} Canvas`,
      width: w,
      height: h,
      dpi,
    });
    onClose();
  };

  const handleImportImage = (file: File | undefined) => {
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      const dataUrl = String(reader.result);
      const img = new Image();
      img.onload = () => {
        const maxSide = 2048;
        let w = img.naturalWidth || 1200;
        let h = img.naturalHeight || 1200;
        if (Math.max(w, h) > maxSide) {
          const r = maxSide / Math.max(w, h);
          w = Math.round(w * r);
          h = Math.round(h * r);
        }
        onCreateProject({
          title: file.name.replace(/\.[^.]+$/, '') || 'Imported Artwork',
          width: w,
          height: h,
          dpi: 150,
          imageDataUrl: dataUrl,
        });
        onClose();
      };
      img.src = dataUrl;
    };
    reader.readAsDataURL(file);
  };

  const illusPresets = CANVAS_PRESETS.filter((p) => p.group === 'illustration');
  const printPresets = CANVAS_PRESETS.filter((p) => p.group === 'print');

  return (
    <div
      className="fixed inset-0 z-50 flex items-end justify-center bg-black/45 p-0 backdrop-blur-[2px] sm:items-center sm:p-6"
      role="dialog"
      aria-modal="true"
      aria-labelledby="new-canvas-title"
      onClick={onClose}
    >
      <div
        className="m3-sheet-enter flex max-h-[92vh] w-full max-w-xl flex-col overflow-hidden rounded-t-3xl bg-m3-surface-container-low text-m3-on-surface shadow-2xl sm:rounded-3xl"
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header */}
        <div className="flex items-center justify-between border-b border-m3-outline-variant/60 px-6 py-4">
          <h2 id="new-canvas-title" className="font-display text-lg font-semibold tracking-tight">
            New Canvas
          </h2>
          <button
            type="button"
            onClick={onClose}
            aria-label="Close new canvas dialog"
            className="flex h-9 w-9 items-center justify-center rounded-full text-m3-on-surface-variant transition-colors hover:bg-m3-surface-container-high hover:text-m3-on-surface"
          >
            <X className="h-5 w-5" />
          </button>
        </div>

        {/* Scrollable Body */}
        <div className="thin-scroll flex-1 overflow-y-auto px-5 py-4 space-y-5">
          {/* Project title */}
          <label className="flex flex-col gap-1 text-xs font-medium text-m3-on-surface-variant">
            Project Name
            <input
              type="text"
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder="Untitled Artwork"
              className="h-10 rounded-xl border border-m3-outline-variant bg-m3-surface-container-lowest px-3 text-sm text-m3-on-surface focus:border-m3-primary focus:outline-none"
            />
          </label>

          {errorMsg && (
            <p className="rounded-xl bg-red-500/10 px-3 py-2 text-xs font-medium text-m3-error">
              {errorMsg}
            </p>
          )}

          {/* Quick Action: Import Picture */}
          <div className="overflow-hidden rounded-2xl border border-m3-outline-variant/60 bg-m3-surface-container-lowest">
            <button
              type="button"
              onClick={() => fileRef.current?.click()}
              className="flex w-full items-center gap-3.5 px-4 py-3.5 text-left transition-colors hover:bg-m3-surface-container"
            >
              <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-m3-surface-container-high text-m3-on-surface">
                <Camera className="h-5 w-5" />
              </div>
              <div className="min-w-0 flex-1">
                <div className="text-sm font-medium">Import Picture</div>
                <div className="text-xs text-m3-on-surface-variant">Create project sized to an image file</div>
              </div>
            </button>
            <input
              ref={fileRef}
              type="file"
              accept="image/*"
              className="hidden"
              onChange={(e) => {
                handleImportImage(e.target.files?.[0]);
                e.target.value = '';
              }}
            />
          </div>

          {/* Illustration Presets */}
          <section className="space-y-2">
            <h3 className="px-1 text-xs font-semibold text-m3-on-surface-variant">
              Illustration
            </h3>
            <div className="overflow-hidden rounded-2xl border border-m3-outline-variant/60 bg-m3-surface-container-lowest divide-y divide-m3-outline-variant/50">
              {illusPresets.map((preset) => {
                if (preset.id === 'custom') {
                  return (
                    <div key={preset.id} className="flex flex-col">
                      <div className="flex items-center justify-between gap-3 px-4 py-3 hover:bg-m3-surface-container/60 transition-colors">
                        <button
                          type="button"
                          onClick={handleCreateCustom}
                          className="flex flex-1 items-center gap-3.5 text-left"
                        >
                          <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-m3-primary-container/60">
                            <PresetIcon icon={preset.icon} />
                          </div>
                          <span className="text-sm font-medium">Custom</span>
                        </button>
                        <button
                          type="button"
                          onClick={() => setEditingCustom((v) => !v)}
                          className="flex items-center gap-2 rounded-xl bg-m3-surface-container px-3 py-1.5 font-mono text-xs font-medium tabular-nums text-m3-on-surface hover:bg-m3-surface-container-high transition-colors whitespace-nowrap"
                          aria-label="Edit custom canvas dimensions"
                        >
                          <span>
                            {customW} × {customH}
                          </span>
                          <Pencil className="h-3.5 w-3.5 text-m3-on-surface-variant" />
                        </button>
                      </div>
                      {editingCustom && (
                        <div className="flex flex-wrap items-end gap-3 border-t border-m3-outline-variant/40 bg-m3-surface-container-low px-4 py-3">
                          <label className="flex flex-col gap-1 text-xs text-m3-on-surface-variant">
                            Width (px)
                            <input
                              type="number"
                              min={64}
                              max={4096}
                              value={customW}
                              onChange={(e) => setCustomW(Number(e.target.value))}
                              className="h-9 w-28 rounded-xl border border-m3-outline-variant bg-m3-surface-container-lowest px-3 font-mono text-sm tabular-nums text-m3-on-surface"
                            />
                          </label>
                          <label className="flex flex-col gap-1 text-xs text-m3-on-surface-variant">
                            Height (px)
                            <input
                              type="number"
                              min={64}
                              max={4096}
                              value={customH}
                              onChange={(e) => setCustomH(Number(e.target.value))}
                              className="h-9 w-28 rounded-xl border border-m3-outline-variant bg-m3-surface-container-lowest px-3 font-mono text-sm tabular-nums text-m3-on-surface"
                            />
                          </label>
                          <button
                            type="button"
                            onClick={handleCreateCustom}
                            className="ml-auto h-9 rounded-full bg-m3-primary px-5 text-xs font-semibold text-m3-on-primary hover:opacity-90 whitespace-nowrap"
                          >
                            Create Canvas
                          </button>
                        </div>
                      )}
                    </div>
                  );
                }

                return (
                  <button
                    key={preset.id}
                    type="button"
                    onClick={() => handlePickPreset(preset)}
                    className="flex w-full items-center justify-between gap-3 px-4 py-3 text-left transition-colors hover:bg-m3-surface-container"
                  >
                    <div className="flex items-center gap-3.5">
                      <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-m3-surface-container-high">
                        <PresetIcon icon={preset.icon} />
                      </div>
                      <span className="text-sm font-medium">{preset.label}</span>
                    </div>
                    <span className="font-mono text-xs tabular-nums text-m3-on-surface-variant whitespace-nowrap">
                      {preset.width} × {preset.height}
                    </span>
                  </button>
                );
              })}
            </div>
          </section>

          {/* For Printing Presets */}
          <section className="space-y-2 pb-2">
            <h3 className="px-1 text-xs font-semibold text-m3-on-surface-variant">
              For Printing
            </h3>
            <div className="overflow-hidden rounded-2xl border border-m3-outline-variant/60 bg-m3-surface-container-lowest divide-y divide-m3-outline-variant/50">
              {printPresets.map((preset) => {
                const { w, h, dpi } = getScaledSize(preset);
                return (
                  <div
                    key={preset.id}
                    className="flex items-center justify-between gap-2 px-4 py-2.5 transition-colors hover:bg-m3-surface-container/60"
                  >
                    <button
                      type="button"
                      onClick={() => handlePickPreset(preset)}
                      className="flex flex-1 items-center gap-3.5 text-left min-w-0"
                    >
                      <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-m3-surface-container-high">
                        <PresetIcon icon={preset.icon} />
                      </div>
                      <span className="truncate text-sm font-medium">{preset.label}</span>
                    </button>

                    <div className="flex items-center gap-2 shrink-0">
                      <select
                        aria-label={`DPI for ${preset.label}`}
                        value={dpi}
                        onChange={(e) =>
                          setDpiByPreset((prev) => ({
                            ...prev,
                            [preset.id]: Number(e.target.value),
                          }))
                        }
                        className="h-8 rounded-lg border border-m3-outline-variant bg-m3-surface-container-low px-2 font-mono text-[11px] tabular-nums text-m3-on-surface"
                      >
                        {DPI_OPTIONS.map((opt) => (
                          <option key={opt} value={opt}>
                            {opt} dpi
                          </option>
                        ))}
                      </select>
                      <button
                        type="button"
                        onClick={() => handlePickPreset(preset)}
                        className="font-mono text-xs tabular-nums text-m3-on-surface-variant hover:text-m3-primary whitespace-nowrap"
                      >
                        {w} × {h}
                      </button>
                    </div>
                  </div>
                );
              })}
            </div>
          </section>
        </div>
      </div>
    </div>
  );
}
