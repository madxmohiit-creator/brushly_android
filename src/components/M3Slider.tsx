import { Minus, Plus } from 'lucide-react';
import { clamp } from '../utils/color';

interface M3SliderProps {
  label?: string;
  value: number;
  min: number;
  max: number;
  step?: number;
  unit?: string;
  displayValue?: string;
  disabled?: boolean;
  checker?: boolean;
  trackBackground?: string;
  ariaLabel?: string;
  onChange: (value: number) => void;
  compact?: boolean;
}

export function M3Slider({
  label,
  value,
  min,
  max,
  step = 1,
  unit = '',
  displayValue,
  disabled = false,
  checker = false,
  trackBackground,
  ariaLabel,
  onChange,
  compact = false,
}: M3SliderProps) {
  const pct = clamp(((value - min) / Math.max(0.0001, max - min)) * 100, 0, 100);

  const dec = () => {
    if (disabled) return;
    const next = Number((value - step).toFixed(2));
    onChange(clamp(next, min, max));
  };

  const inc = () => {
    if (disabled) return;
    const next = Number((value + step).toFixed(2));
    onChange(clamp(next, min, max));
  };

  const formatted =
    displayValue ??
    `${step < 1 ? value.toFixed(1) : Math.round(value)}${unit}`;

  return (
    <div className={`flex flex-col ${compact ? 'gap-1' : 'gap-1.5'} ${disabled ? 'opacity-45' : ''}`}>
      {label && (
        <div className="flex items-center justify-between text-xs font-medium text-m3-on-surface-variant">
          <span className="truncate">{label}</span>
          <span className="font-mono tabular-nums text-m3-on-surface">{formatted}</span>
        </div>
      )}
      <div className="flex items-center gap-2">
        {!label && (
          <span className="w-11 shrink-0 text-right font-mono text-xs font-medium tabular-nums text-m3-on-surface">
            {formatted}
          </span>
        )}
        <button
          type="button"
          onClick={dec}
          disabled={disabled || value <= min}
          aria-label={`Decrease ${ariaLabel ?? label ?? 'value'}`}
          className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full bg-m3-surface-container-highest text-m3-on-surface transition-colors hover:bg-m3-primary-container hover:text-m3-on-primary-container disabled:opacity-40"
        >
          <Minus className="h-3.5 w-3.5" />
        </button>

        <div className="relative flex flex-1 items-center">
          <div
            className={`pointer-events-none absolute inset-x-0 h-2 overflow-hidden rounded-full ${
              checker ? 'checker-sm' : 'bg-m3-surface-container-highest'
            }`}
          >
            {trackBackground ? (
              <div className="h-full w-full" style={{ background: trackBackground }} />
            ) : (
              <div
                className="h-full bg-m3-primary transition-[width] duration-75"
                style={{ width: `${pct}%` }}
              />
            )}
          </div>
          <input
            type="range"
            className="m3-range relative z-10"
            min={min}
            max={max}
            step={step}
            value={value}
            disabled={disabled}
            aria-label={ariaLabel ?? label ?? 'Slider'}
            onChange={(e) => onChange(Number(e.target.value))}
          />
        </div>

        <button
          type="button"
          onClick={inc}
          disabled={disabled || value >= max}
          aria-label={`Increase ${ariaLabel ?? label ?? 'value'}`}
          className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full bg-m3-surface-container-highest text-m3-on-surface transition-colors hover:bg-m3-primary-container hover:text-m3-on-primary-container disabled:opacity-40"
        >
          <Plus className="h-3.5 w-3.5" />
        </button>
      </div>
    </div>
  );
}
