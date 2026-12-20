import { Grid3x3, Plus, Trash2, X } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import {
  clamp,
  hexToRgb,
  hsbToRgb,
  isValidHex,
  normalizeHex,
  rgbToHex,
  rgbToHsb,
} from '../utils/color';
import { M3Slider } from './M3Slider';

interface ColorPickerPanelProps {
  color: string;
  previousColor: string;
  opacity: number; // 0..100
  palette: string[];
  onChangeColor: (hex: string) => void;
  onChangeOpacity: (opacity: number) => void;
  onAddPaletteColor: (hex: string) => void;
  onRemovePaletteColor: (hex: string) => void;
  onClose: () => void;
}

export function ColorPickerPanel({
  color,
  previousColor,
  opacity,
  palette,
  onChangeColor,
  onChangeOpacity,
  onAddPaletteColor,
  onRemovePaletteColor,
  onClose,
}: ColorPickerPanelProps) {
  const [tab, setTab] = useState<'palette' | 'rgb' | 'hsb'>('rgb');
  const [hexDraft, setHexDraft] = useState(color);
  const wheelRef = useRef<HTMLDivElement>(null);
  const svRef = useRef<HTMLDivElement>(null);
  const dragMode = useRef<'none' | 'hue' | 'sv'>('none');

  const rgb = hexToRgb(color);
  const hsb = rgbToHsb(rgb);

  useEffect(() => {
    setHexDraft(color);
  }, [color]);

  const updateFromHsb = (next: { h: number; s: number; b: number }) => {
    onChangeColor(rgbToHex(hsbToRgb(next)));
  };

  const updateHueFromPointer = (clientX: number, clientY: number) => {
    const el = wheelRef.current;
    if (!el) return;
    const rect = el.getBoundingClientRect();
    const cx = rect.left + rect.width / 2;
    const cy = rect.top + rect.height / 2;
    const angle = (Math.atan2(clientY - cy, clientX - cx) * 180) / Math.PI;
    const hue = (angle + 90 + 360) % 360;
    updateFromHsb({ h: Math.round(hue), s: hsb.s, b: hsb.b });
  };

  const updateSvFromPointer = (clientX: number, clientY: number) => {
    const el = svRef.current;
    if (!el) return;
    const rect = el.getBoundingClientRect();
    const s = clamp(((clientX - rect.left) / rect.width) * 100, 0, 100);
    const b = clamp((1 - (clientY - rect.top) / rect.height) * 100, 0, 100);
    updateFromHsb({ h: hsb.h, s: Math.round(s), b: Math.round(b) });
  };

  const handleHexCommit = () => {
    if (isValidHex(hexDraft)) {
      onChangeColor(normalizeHex(hexDraft));
    } else {
      setHexDraft(color);
    }
  };

  // Indicator positions
  const hueRad = ((hsb.h - 90) * Math.PI) / 180;
  const wheelRadiusPct = 42.5;
  const hueX = 50 + Math.cos(hueRad) * wheelRadiusPct;
  const hueY = 50 + Math.sin(hueRad) * wheelRadiusPct;
  const hueColor = rgbToHex(hsbToRgb({ h: hsb.h, s: 100, b: 100 }));

  return (
    <div
      className="m3-sheet-enter pointer-events-auto fixed bottom-20 left-1/2 z-40 flex w-[min(340px,94vw)] -translate-x-1/2 flex-col overflow-hidden rounded-3xl border border-m3-outline-variant/60 bg-m3-surface-container-low/98 shadow-2xl backdrop-blur-md"
      role="dialog"
      aria-label="Color picker"
    >
      {/* Header */}
      <div className="flex items-center justify-between border-b border-m3-outline-variant/50 px-4 py-3">
        <span className="font-display text-sm font-semibold text-m3-on-surface">Color</span>
        <div className="flex items-center gap-2">
          <div className="flex h-7 w-16 overflow-hidden rounded-lg border border-m3-outline-variant/70 shadow-inner">
            <button
              type="button"
              title={`Revert to previous (${previousColor})`}
              aria-label="Revert to previous color"
              onClick={() => onChangeColor(previousColor)}
              className="h-full w-1/2"
              style={{ backgroundColor: previousColor }}
            />
            <div className="h-full w-1/2" style={{ backgroundColor: color }} />
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Close color picker"
            className="flex h-8 w-8 items-center justify-center rounded-full text-m3-on-surface-variant hover:bg-m3-surface-container-high"
          >
            <X className="h-4 w-4" />
          </button>
        </div>
      </div>

      {/* Wheel + SV Square */}
      <div className="flex flex-col items-center px-4 pt-4 pb-3 gap-3">
        <div
          ref={wheelRef}
          className="relative h-52 w-52 select-none touch-none rounded-full"
          style={{
            background:
              'conic-gradient(from 0deg, #ff0000, #ffff00, #00ff00, #00ffff, #0000ff, #ff00ff, #ff0000)',
          }}
          onPointerDown={(e) => {
            if ((e.target as HTMLElement).closest('[data-sv-box]')) return;
            dragMode.current = 'hue';
            (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
            updateHueFromPointer(e.clientX, e.clientY);
          }}
          onPointerMove={(e) => {
            if (dragMode.current === 'hue') updateHueFromPointer(e.clientX, e.clientY);
          }}
          onPointerUp={() => {
            dragMode.current = 'none';
          }}
        >
          {/* Inner cutout to make ring */}
          <div className="absolute inset-[15%] rounded-full bg-m3-surface-container-low flex items-center justify-center">
            {/* SV Square */}
            <div
              ref={svRef}
              data-sv-box="true"
              className="relative h-[68%] w-[68%] overflow-hidden rounded-xl border border-black/15 shadow-inner cursor-crosshair touch-none"
              style={{ backgroundColor: hueColor }}
              onPointerDown={(e) => {
                e.stopPropagation();
                dragMode.current = 'sv';
                (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
                updateSvFromPointer(e.clientX, e.clientY);
              }}
              onPointerMove={(e) => {
                if (dragMode.current === 'sv') updateSvFromPointer(e.clientX, e.clientY);
              }}
              onPointerUp={() => {
                dragMode.current = 'none';
              }}
            >
              <div
                className="pointer-events-none absolute inset-0"
                style={{ background: 'linear-gradient(to right, #ffffff, transparent)' }}
              />
              <div
                className="pointer-events-none absolute inset-0"
                style={{ background: 'linear-gradient(to top, #000000, transparent)' }}
              />
              <div
                className="pointer-events-none absolute h-4 w-4 -translate-x-1/2 -translate-y-1/2 rounded-full border-2 border-white shadow-[0_0_0_1px_rgba(0,0,0,0.65)]"
                style={{ left: `${hsb.s}%`, top: `${100 - hsb.b}%` }}
              />
            </div>
          </div>

          {/* Hue Knob */}
          <div
            className="pointer-events-none absolute h-5 w-5 -translate-x-1/2 -translate-y-1/2 rounded-full border-[3px] border-white shadow-md ring-1 ring-black/30"
            style={{ left: `${hueX}%`, top: `${hueY}%`, backgroundColor: hueColor }}
          />
        </div>

        {/* Hex Row */}
        <div className="flex w-full items-center justify-between gap-2">
          <div className="flex items-center gap-2">
            <label htmlFor="color-hex-input" className="text-xs font-medium text-m3-on-surface-variant">
              Hex
            </label>
            <input
              id="color-hex-input"
              type="text"
              value={hexDraft}
              onChange={(e) => setHexDraft(e.target.value)}
              onBlur={handleHexCommit}
              onKeyDown={(e) => e.key === 'Enter' && handleHexCommit()}
              className="h-8 w-24 rounded-lg border border-m3-outline-variant bg-m3-surface-container-lowest px-2.5 font-mono text-xs font-semibold text-m3-on-surface"
            />
          </div>
          <button
            type="button"
            onClick={() => onAddPaletteColor(color)}
            className="flex h-8 items-center gap-1 rounded-full bg-m3-surface-container-high px-3 text-xs font-medium text-m3-on-surface hover:bg-m3-primary-container hover:text-m3-on-primary-container"
          >
            <Plus className="h-3.5 w-3.5" />
            Save Swatch
          </button>
        </div>

        {/* Tab Body */}
        <div className="w-full">
          {tab === 'rgb' && (
            <div className="space-y-2">
              <M3Slider
                compact
                ariaLabel="Red"
                value={rgb.r}
                min={0}
                max={255}
                displayValue={`${rgb.r}`}
                trackBackground={`linear-gradient(to right, rgb(0,${rgb.g},${rgb.b}), rgb(255,${rgb.g},${rgb.b}))`}
                onChange={(r) => onChangeColor(rgbToHex({ ...rgb, r }))}
              />
              <M3Slider
                compact
                ariaLabel="Green"
                value={rgb.g}
                min={0}
                max={255}
                displayValue={`${rgb.g}`}
                trackBackground={`linear-gradient(to right, rgb(${rgb.r},0,${rgb.b}), rgb(${rgb.r},255,${rgb.b}))`}
                onChange={(g) => onChangeColor(rgbToHex({ ...rgb, g }))}
              />
              <M3Slider
                compact
                ariaLabel="Blue"
                value={rgb.b}
                min={0}
                max={255}
                displayValue={`${rgb.b}`}
                trackBackground={`linear-gradient(to right, rgb(${rgb.r},${rgb.g},0), rgb(${rgb.r},${rgb.g},255))`}
                onChange={(b) => onChangeColor(rgbToHex({ ...rgb, b }))}
              />
            </div>
          )}

          {tab === 'hsb' && (
            <div className="space-y-2">
              <M3Slider
                compact
                ariaLabel="Hue"
                value={hsb.h}
                min={0}
                max={360}
                displayValue={`${hsb.h}°`}
                trackBackground="linear-gradient(to right, #f00, #ff0, #0f0, #0ff, #00f, #f0f, #f00)"
                onChange={(h) => updateFromHsb({ ...hsb, h })}
              />
              <M3Slider
                compact
                ariaLabel="Saturation"
                value={hsb.s}
                min={0}
                max={100}
                displayValue={`${hsb.s}%`}
                trackBackground={`linear-gradient(to right, ${rgbToHex(hsbToRgb({ h: hsb.h, s: 0, b: hsb.b }))}, ${rgbToHex(hsbToRgb({ h: hsb.h, s: 100, b: hsb.b }))})`}
                onChange={(s) => updateFromHsb({ ...hsb, s })}
              />
              <M3Slider
                compact
                ariaLabel="Brightness"
                value={hsb.b}
                min={0}
                max={100}
                displayValue={`${hsb.b}%`}
                trackBackground={`linear-gradient(to right, #000000, ${rgbToHex(hsbToRgb({ h: hsb.h, s: hsb.s, b: 100 }))})`}
                onChange={(b) => updateFromHsb({ ...hsb, b })}
              />
            </div>
          )}

          {tab === 'palette' && (
            <div className="thin-scroll max-h-32 overflow-y-auto pr-1">
              <div className="grid grid-cols-6 gap-1.5">
                {palette.map((sw, idx) => (
                  <div key={`${sw}_${idx}`} className="group relative">
                    <button
                      type="button"
                      aria-label={`Select color ${sw}`}
                      onClick={() => onChangeColor(sw)}
                      className={`h-7 w-full rounded-lg border transition-transform hover:scale-105 ${
                        sw.toUpperCase() === color.toUpperCase()
                          ? 'border-m3-primary ring-2 ring-m3-primary/40'
                          : 'border-black/15'
                      }`}
                      style={{ backgroundColor: sw }}
                    />
                    {palette.length > 6 && idx >= 60 && (
                      <button
                        type="button"
                        aria-label={`Remove swatch ${sw}`}
                        onClick={(e) => {
                          e.stopPropagation();
                          onRemovePaletteColor(sw);
                        }}
                        className="absolute -right-1 -top-1 hidden h-4 w-4 items-center justify-center rounded-full bg-m3-error text-white group-hover:flex"
                      >
                        <Trash2 className="h-2.5 w-2.5" />
                      </button>
                    )}
                  </div>
                ))}
              </div>
            </div>
          )}
        </div>

        {/* Opacity Slider */}
        <div className="w-full pt-1 border-t border-m3-outline-variant/40">
          <M3Slider
            compact
            checker
            ariaLabel="Opacity"
            value={opacity}
            min={1}
            max={100}
            displayValue={`${Math.round(opacity)}%`}
            trackBackground={`linear-gradient(to right, transparent, ${color})`}
            onChange={onChangeOpacity}
          />
        </div>
      </div>

      {/* Bottom Tabs: Palette / RGB / HSB */}
      <div className="grid grid-cols-3 border-t border-m3-outline-variant/50 bg-m3-surface-container">
        {(
          [
            { id: 'palette', label: 'Palette' },
            { id: 'rgb', label: 'RGB' },
            { id: 'hsb', label: 'HSB' },
          ] as const
        ).map((t) => {
          const active = tab === t.id;
          return (
            <button
              key={t.id}
              type="button"
              onClick={() => setTab(t.id)}
              className={`flex flex-col items-center justify-center gap-0.5 py-2.5 text-xs font-semibold transition-colors ${
                active
                  ? 'bg-m3-primary-container text-m3-on-primary-container'
                  : 'text-m3-on-surface-variant hover:text-m3-on-surface'
              }`}
            >
              {t.id === 'palette' && <Grid3x3 className="h-3.5 w-3.5" />}
              <span>{t.label}</span>
            </button>
          );
        })}
      </div>
    </div>
  );
}
