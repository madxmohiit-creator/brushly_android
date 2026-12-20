import {
  ArrowRight,
  ChevronLeft,
  ChevronRight,
  Circle,
  Clipboard,
  Copy,
  Eraser,
  Expand,
  FlipHorizontal,
  Grid,
  Hexagon,
  History,
  MessageCircle,
  Minus,
  Paintbrush,
  Pipette,
  RotateCw,
  Scissors,
  Search,
  Spline,
  Square,
  Star,
  TrendingUp,
  Upload,
  X,
} from 'lucide-react';
import { useRef, useState } from 'react';
import type {
  ActiveTopPopover,
  FadeConfig,
  MaterialItem,
  RulerConfig,
  RulerType,
  ShapeToolId,
  SmartShapeSettings,
  StabilizerConfig,
  SymmetryType,
  ViewSettings,
} from '../types/studio';
import { getMaterialPreviewUrl } from '../utils/materials';
import { ALL_MATERIALS_MAP, MATERIAL_CATEGORIES } from '../utils/presets';
import { M3Slider } from './M3Slider';

interface StudioPopoversProps {
  active: ActiveTopPopover;
  onClose: () => void;
  viewSettings: ViewSettings;
  onChangeViewSettings: (next: ViewSettings) => void;
  hasSelection: boolean;
  hasClipboard: boolean;
  onSelectionAction: (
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
  ) => void;
  stabilizer: StabilizerConfig;
  fade: FadeConfig;
  onChangeStabilizer: (next: StabilizerConfig) => void;
  onChangeFade: (next: FadeConfig) => void;
  shapeTool: ShapeToolId;
  smartShape: SmartShapeSettings;
  onChangeShapeTool: (shape: ShapeToolId) => void;
  onChangeSmartShape: (next: SmartShapeSettings) => void;
  ruler: RulerConfig;
  onChangeRuler: (next: RulerConfig) => void;
  favoriteMaterials: string[];
  historyMaterials: string[];
  onToggleFavoriteMaterial: (id: string) => void;
  onApplyMaterial: (item: MaterialItem, scale: number) => void;
}

function ToggleRow({
  label,
  checked,
  onChange,
}: {
  label: string;
  checked: boolean;
  onChange: (checked: boolean) => void;
}) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      onClick={() => onChange(!checked)}
      className="flex w-full items-center justify-between gap-3 py-1.5 text-left"
    >
      <span className="text-sm font-medium text-m3-on-surface">{label}</span>
      <span
        className={`relative flex h-6 w-11 shrink-0 items-center rounded-full transition-colors ${
          checked ? 'bg-m3-primary' : 'bg-m3-surface-container-highest border border-m3-outline-variant'
        }`}
      >
        <span
          className={`h-4 w-4 rounded-full bg-white shadow transition-transform ${
            checked ? 'translate-x-6' : 'translate-x-1'
          }`}
        />
      </span>
    </button>
  );
}

export function StudioPopovers(props: StudioPopoversProps) {
  const { active, onClose } = props;
  const [showGridSettings, setShowGridSettings] = useState(false);
  const [showMangaSettings, setShowMangaSettings] = useState(false);
  const [showSmartSettings, setShowSmartSettings] = useState(false);
  const [matTab, setMatTab] = useState<'all' | 'favorites' | 'history'>('all');
  const [matCategoryId, setMatCategoryId] = useState<string | null>(null);
  const [matQuery, setMatQuery] = useState('');
  const [matScale, setMatScale] = useState(1);
  const refFileInput = useRef<HTMLInputElement>(null);

  if (!active) return null;

  const shellCls =
    'm3-popover-enter pointer-events-auto fixed right-3 top-14 z-40 max-h-[78vh] w-[min(332px,93vw)] overflow-y-auto thin-scroll rounded-3xl border border-m3-outline-variant/60 bg-m3-surface-container-low/98 p-4 shadow-2xl backdrop-blur-md';

  // --- VIEW SETTINGS (Screenshot 6) ---
  if (active === 'view') {
    const { viewSettings, onChangeViewSettings } = props;
    return (
      <div className={shellCls} role="dialog" aria-label="View settings">
        <div className="mb-3 flex items-center justify-between">
          <h2 className="font-display text-sm font-semibold">Canvas View</h2>
          <button type="button" onClick={onClose} aria-label="Close" className="rounded-full p-1 hover:bg-m3-surface-container-high">
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="space-y-2.5">
          <ToggleRow
            label="Reference Window"
            checked={viewSettings.referenceWindow}
            onChange={(v) => onChangeViewSettings({ ...viewSettings, referenceWindow: v })}
          />
          {viewSettings.referenceWindow && (
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => refFileInput.current?.click()}
                className="flex h-8 flex-1 items-center justify-center gap-1.5 rounded-full bg-m3-surface-container-high text-xs font-medium hover:bg-m3-primary-container"
              >
                <Upload className="h-3.5 w-3.5" />
                Load Ref Image
              </button>
              {viewSettings.referenceImageDataUrl && (
                <button
                  type="button"
                  onClick={() => onChangeViewSettings({ ...viewSettings, referenceImageDataUrl: null })}
                  className="h-8 rounded-full px-3 text-xs text-m3-error hover:bg-red-500/10"
                >
                  Clear
                </button>
              )}
              <input
                ref={refFileInput}
                type="file"
                accept="image/*"
                className="hidden"
                onChange={(e) => {
                  const f = e.target.files?.[0];
                  if (!f) return;
                  const reader = new FileReader();
                  reader.onload = () =>
                    onChangeViewSettings({
                      ...viewSettings,
                      referenceImageDataUrl: String(reader.result),
                    });
                  reader.readAsDataURL(f);
                  e.target.value = '';
                }}
              />
            </div>
          )}

          <div className="border-t border-m3-outline-variant/40 pt-2">
            <ToggleRow
              label="Grid"
              checked={viewSettings.grid.enabled}
              onChange={(v) =>
                onChangeViewSettings({ ...viewSettings, grid: { ...viewSettings.grid, enabled: v } })
              }
            />
            <button
              type="button"
              onClick={() => setShowGridSettings((v) => !v)}
              className="mt-1.5 h-9 w-full rounded-full bg-m3-surface-container-highest text-xs font-semibold text-m3-on-surface hover:bg-m3-primary-container hover:text-m3-on-primary-container transition-colors"
            >
              Grid Settings
            </button>
            {showGridSettings && (
              <div className="mt-2.5 space-y-2.5 rounded-2xl bg-m3-surface-container p-3">
                <M3Slider
                  compact
                  label="Spacing"
                  value={viewSettings.grid.spacing}
                  min={20}
                  max={240}
                  step={10}
                  unit="px"
                  onChange={(spacing) =>
                    onChangeViewSettings({ ...viewSettings, grid: { ...viewSettings.grid, spacing } })
                  }
                />
                <M3Slider
                  compact
                  label="Opacity"
                  value={Math.round(viewSettings.grid.opacity * 100)}
                  min={10}
                  max={100}
                  unit="%"
                  onChange={(op) =>
                    onChangeViewSettings({
                      ...viewSettings,
                      grid: { ...viewSettings.grid, opacity: op / 100 },
                    })
                  }
                />
                <label className="flex items-center justify-between text-xs font-medium text-m3-on-surface-variant">
                  Grid Color
                  <input
                    type="color"
                    value={viewSettings.grid.color}
                    onChange={(e) =>
                      onChangeViewSettings({
                        ...viewSettings,
                        grid: { ...viewSettings.grid, color: e.target.value },
                      })
                    }
                    className="h-7 w-12 cursor-pointer rounded border border-m3-outline-variant bg-transparent"
                  />
                </label>
              </div>
            )}
          </div>

          <div className="border-t border-m3-outline-variant/40 pt-2">
            <ToggleRow
              label="Manga Manuscript"
              checked={viewSettings.manga.enabled}
              onChange={(v) =>
                onChangeViewSettings({ ...viewSettings, manga: { ...viewSettings.manga, enabled: v } })
              }
            />
            <button
              type="button"
              onClick={() => setShowMangaSettings((v) => !v)}
              className="mt-1.5 h-9 w-full rounded-full bg-m3-surface-container-highest text-xs font-semibold text-m3-on-surface hover:bg-m3-primary-container hover:text-m3-on-primary-container transition-colors"
            >
              Manga Manuscript Settings
            </button>
            {showMangaSettings && (
              <div className="mt-2.5 space-y-2.5 rounded-2xl bg-m3-surface-container p-3">
                <M3Slider
                  compact
                  label="Bleed Margin"
                  value={viewSettings.manga.bleedPx}
                  min={0}
                  max={120}
                  unit="px"
                  onChange={(bleedPx) =>
                    onChangeViewSettings({ ...viewSettings, manga: { ...viewSettings.manga, bleedPx } })
                  }
                />
                <M3Slider
                  compact
                  label="Trim Frame"
                  value={viewSettings.manga.trimPx}
                  min={20}
                  max={220}
                  unit="px"
                  onChange={(trimPx) =>
                    onChangeViewSettings({ ...viewSettings, manga: { ...viewSettings.manga, trimPx } })
                  }
                />
                <M3Slider
                  compact
                  label="Inner Safe Margin"
                  value={viewSettings.manga.innerMarginPx}
                  min={60}
                  max={320}
                  unit="px"
                  onChange={(innerMarginPx) =>
                    onChangeViewSettings({
                      ...viewSettings,
                      manga: { ...viewSettings.manga, innerMarginPx },
                    })
                  }
                />
              </div>
            )}
          </div>

          <div className="border-t border-m3-outline-variant/40 pt-2.5">
            <div className="mb-2 text-xs font-medium text-m3-on-surface-variant">
              Display When Zoomed
            </div>
            <div className="grid grid-cols-2 rounded-xl bg-m3-surface-container-highest p-0.5">
              {(['smooth', 'pixelated'] as const).map((mode) => (
                <button
                  key={mode}
                  type="button"
                  onClick={() => onChangeViewSettings({ ...viewSettings, displayZoomMode: mode })}
                  className={`rounded-lg py-2 text-xs font-semibold capitalize transition-colors ${
                    viewSettings.displayZoomMode === mode
                      ? 'bg-m3-surface-container-lowest text-m3-on-surface shadow-xs'
                      : 'text-m3-on-surface-variant'
                  }`}
                >
                  {mode}
                </button>
              ))}
            </div>
          </div>
        </div>
      </div>
    );
  }

  // --- SELECTION MENU (Screenshot 5) ---
  if (active === 'selection') {
    const { hasSelection, hasClipboard, onSelectionAction } = props;
    const actions: {
      id: Parameters<typeof onSelectionAction>[0];
      label: string;
      Icon: React.ComponentType<{ className?: string }>;
      disabled?: boolean;
    }[] = [
      { id: 'clear-selection', label: 'Remove Selection', Icon: Minus, disabled: !hasSelection },
      { id: 'invert-selection', label: 'Invert Selection', Icon: FlipHorizontal },
      { id: 'clear-layer', label: 'Clear Layer', Icon: Eraser },
      { id: 'select-opacity', label: 'Select Opacity', Icon: Grid },
      { id: 'color-range', label: 'Color Range', Icon: Pipette },
      { id: 'expand', label: 'Expand (+4px)', Icon: Expand, disabled: !hasSelection },
      { id: 'cut', label: 'Cut', Icon: Scissors },
      { id: 'copy', label: 'Copy', Icon: Copy },
      { id: 'paste', label: 'Paste', Icon: Clipboard, disabled: !hasClipboard },
    ];
    return (
      <div className={shellCls} role="dialog" aria-label="Selection menu">
        <div className="mb-3 flex items-center justify-between">
          <h2 className="font-display text-sm font-semibold">Selection</h2>
          <button type="button" onClick={onClose} aria-label="Close" className="rounded-full p-1 hover:bg-m3-surface-container-high">
            <X className="h-4 w-4" />
          </button>
        </div>
        <div className="grid grid-cols-3 gap-2">
          {actions.map(({ id, label, Icon, disabled }) => (
            <button
              key={id}
              type="button"
              disabled={disabled}
              onClick={() => {
                onSelectionAction(id);
                onClose();
              }}
              className="flex flex-col items-center justify-center gap-1.5 rounded-2xl bg-m3-surface-container-lowest px-1.5 py-3 text-center transition-colors hover:bg-m3-primary-container hover:text-m3-on-primary-container disabled:opacity-35"
            >
              <Icon className="h-5 w-5" />
              <span className="text-[11px] font-medium leading-tight">{label}</span>
            </button>
          ))}
        </div>
        {hasSelection && (
          <button
            type="button"
            onClick={() => onSelectionAction('contract')}
            className="mt-2.5 h-8 w-full rounded-full bg-m3-surface-container-highest text-xs font-medium text-m3-on-surface hover:bg-m3-primary-container"
          >
            Contract Selection (-4px)
          </button>
        )}
      </div>
    );
  }

  // --- STABILIZER & FADE (Screenshot 2) ---
  if (active === 'stabilizer') {
    const { stabilizer, fade, onChangeStabilizer, onChangeFade } = props;
    return (
      <div className={shellCls} role="dialog" aria-label="Stabilizer and fade settings">
        <div className="mb-3 flex items-center justify-between">
          <h2 className="font-display text-sm font-semibold">Stabilizer & Fade</h2>
          <button type="button" onClick={onClose} aria-label="Close" className="rounded-full p-1 hover:bg-m3-surface-container-high">
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="space-y-3 rounded-2xl bg-m3-surface-container p-3">
          <ToggleRow
            label="Set for Current Brush"
            checked={stabilizer.perBrush}
            onChange={(perBrush) => onChangeStabilizer({ ...stabilizer, perBrush })}
          />
          <div>
            <div className="mb-1.5 text-xs font-medium text-m3-on-surface-variant">Method</div>
            <div className="grid grid-cols-2 rounded-xl bg-m3-surface-container-highest p-0.5">
              {(
                [
                  { id: 'realtime', label: 'Real Time' },
                  { id: 'after', label: 'After' },
                ] as const
              ).map((m) => (
                <button
                  key={m.id}
                  type="button"
                  onClick={() => onChangeStabilizer({ ...stabilizer, method: m.id })}
                  className={`rounded-lg py-1.5 text-xs font-semibold transition-colors ${
                    stabilizer.method === m.id
                      ? 'bg-m3-surface-container-lowest text-m3-on-surface shadow-xs'
                      : 'text-m3-on-surface-variant'
                  }`}
                >
                  {m.label}
                </button>
              ))}
            </div>
          </div>
          <M3Slider
            compact
            label="Constant"
            value={stabilizer.constant}
            min={0}
            max={100}
            onChange={(constant) => onChangeStabilizer({ ...stabilizer, constant })}
          />
          <M3Slider
            compact
            label="Fast Strokes"
            value={stabilizer.fastStrokes}
            min={0}
            max={100}
            displayValue={stabilizer.fastStrokes === 0 ? 'OFF' : `${stabilizer.fastStrokes}`}
            onChange={(fastStrokes) => onChangeStabilizer({ ...stabilizer, fastStrokes })}
          />
          <ToggleRow
            label="Use Legacy Stabilization"
            checked={stabilizer.legacy}
            onChange={(legacy) => onChangeStabilizer({ ...stabilizer, legacy })}
          />
        </div>

        <h3 className="mt-4 mb-2 px-1 text-xs font-semibold text-m3-on-surface-variant">Fade</h3>
        <div className="space-y-3 rounded-2xl bg-m3-surface-container p-3">
          <ToggleRow
            label="Set for Current Brush"
            checked={fade.perBrush}
            onChange={(perBrush) => onChangeFade({ ...fade, perBrush })}
          />
          <ToggleRow
            label="Force Fade"
            checked={fade.forceFade}
            onChange={(forceFade) => onChangeFade({ ...fade, forceFade })}
          />
          <M3Slider
            compact
            label="Start Length"
            value={fade.startLength}
            min={0}
            max={100}
            unit="%"
            disabled={!fade.forceFade}
            onChange={(startLength) => onChangeFade({ ...fade, startLength })}
          />
          <M3Slider
            compact
            label="End Length"
            value={fade.endLength}
            min={0}
            max={100}
            unit="%"
            disabled={!fade.forceFade}
            onChange={(endLength) => onChangeFade({ ...fade, endLength })}
          />
          <div>
            <div className="mb-1.5 text-xs font-medium text-m3-on-surface-variant">Fade Shape</div>
            <div className="grid grid-cols-2 gap-1.5">
              {(
                [
                  { id: 'rounded', label: 'Rounded Taper' },
                  { id: 'linear', label: 'Linear Sharp' },
                ] as const
              ).map((s) => (
                <button
                  key={s.id}
                  type="button"
                  disabled={!fade.forceFade}
                  onClick={() => onChangeFade({ ...fade, shape: s.id })}
                  className={`flex h-9 items-center justify-center rounded-xl text-xs font-semibold transition-colors disabled:opacity-40 ${
                    fade.shape === s.id
                      ? 'bg-m3-primary text-m3-on-primary'
                      : 'bg-m3-surface-container-highest text-m3-on-surface'
                  }`}
                >
                  {s.label}
                </button>
              ))}
            </div>
          </div>
        </div>
      </div>
    );
  }

  // --- SHAPE TOOL (Screenshot 1) ---
  if (active === 'shape') {
    const { shapeTool, smartShape, onChangeShapeTool, onChangeSmartShape } = props;
    const shapes: { id: ShapeToolId; label: string; Icon?: React.ComponentType<{ className?: string }> }[] = [
      { id: 'off', label: 'OFF' },
      { id: 'line', label: 'Line', Icon: Minus },
      { id: 'rect', label: 'Rect', Icon: Square },
      { id: 'circle', label: 'Circle', Icon: Circle },
      { id: 'polygon', label: 'Polygon', Icon: Hexagon },
      { id: 'arrow', label: 'Arrow', Icon: ArrowRight },
      { id: 'oval', label: 'Oval', Icon: Circle },
      { id: 'rounded-rect', label: 'Round', Icon: Square },
      { id: 'curve', label: 'Curve', Icon: Spline },
      { id: 'polyline', label: 'Polyline', Icon: TrendingUp },
      { id: 'speech-bubble', label: 'Bubble', Icon: MessageCircle },
    ];
    return (
      <div className={shellCls} role="dialog" aria-label="Shape tool">
        <div className="mb-3 flex items-center justify-between">
          <h2 className="font-display text-sm font-semibold">Shape Tool</h2>
          <button type="button" onClick={onClose} aria-label="Close" className="rounded-full p-1 hover:bg-m3-surface-container-high">
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="grid grid-cols-4 gap-1.5">
          {shapes.map(({ id, label, Icon }) => {
            const selected = shapeTool === id;
            return (
              <button
                key={id}
                type="button"
                onClick={() => onChangeShapeTool(id)}
                className={`flex h-12 flex-col items-center justify-center gap-0.5 rounded-xl text-[10px] font-semibold transition-colors ${
                  selected
                    ? 'bg-m3-primary text-m3-on-primary shadow-xs'
                    : 'bg-m3-surface-container-lowest text-m3-on-surface hover:bg-m3-surface-container-high'
                }`}
              >
                {Icon ? (
                  <Icon
                    className={`h-4 w-4 ${id === 'line' ? '-rotate-45' : ''} ${
                      id === 'oval' ? 'scale-x-125 scale-y-75' : ''
                    } ${id === 'rounded-rect' ? 'rounded-md' : ''}`}
                  />
                ) : (
                  <span>OFF</span>
                )}
                {Icon && <span>{label}</span>}
              </button>
            );
          })}
        </div>

        <div className="mt-4 border-t border-m3-outline-variant/40 pt-3 space-y-2.5">
          <ToggleRow
            label="Smart Shape"
            checked={smartShape.enabled}
            onChange={(enabled) => onChangeSmartShape({ ...smartShape, enabled })}
          />
          <button
            type="button"
            onClick={() => setShowSmartSettings((v) => !v)}
            className="h-9 w-full rounded-full bg-m3-surface-container-highest text-xs font-semibold hover:bg-m3-primary-container"
          >
            Smart Shape Settings
          </button>
          {showSmartSettings && (
            <div className="space-y-2.5 rounded-2xl bg-m3-surface-container p-3">
              <ToggleRow
                label="Fill Shape"
                checked={smartShape.filled}
                onChange={(filled) => onChangeSmartShape({ ...smartShape, filled })}
              />
              <M3Slider
                compact
                label="Snap Sensitivity"
                value={smartShape.tolerance}
                min={15}
                max={95}
                unit="%"
                onChange={(tolerance) => onChangeSmartShape({ ...smartShape, tolerance })}
              />
              <M3Slider
                compact
                label="Corner Radius"
                value={smartShape.cornerRadius}
                min={0}
                max={64}
                unit="px"
                onChange={(cornerRadius) => onChangeSmartShape({ ...smartShape, cornerRadius })}
              />
              <M3Slider
                compact
                label="Polygon Sides"
                value={smartShape.polygonSides}
                min={3}
                max={12}
                onChange={(polygonSides) => onChangeSmartShape({ ...smartShape, polygonSides })}
              />
            </div>
          )}
        </div>
      </div>
    );
  }

  // --- RULER & SYMMETRY (Screenshot 10) ---
  if (active === 'ruler') {
    const { ruler, onChangeRuler } = props;
    const rulers: { id: RulerType; label: string }[] = [
      { id: 'off', label: 'OFF' },
      { id: 'straight', label: 'Line' },
      { id: 'circle', label: 'Circle' },
      { id: 'ellipse', label: 'Ellipse' },
      { id: 'radial', label: 'Radial' },
    ];
    const symmetries: { id: SymmetryType; label: string }[] = [
      { id: 'off', label: 'OFF' },
      { id: 'mirror-v', label: 'Mirror' },
      { id: 'mirror-quad', label: 'Quad' },
      { id: 'kaleidoscope', label: 'Radial' },
      { id: 'perspective', label: 'Persp' },
      { id: 'isometric', label: 'Iso' },
    ];
    return (
      <div className={shellCls} role="dialog" aria-label="Ruler and symmetry">
        <div className="mb-3 flex items-center justify-between">
          <h2 className="font-display text-sm font-semibold">Ruler & Symmetry</h2>
          <button type="button" onClick={onClose} aria-label="Close" className="rounded-full p-1 hover:bg-m3-surface-container-high">
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="space-y-3">
          <div>
            <div className="mb-1.5 text-xs font-medium text-m3-on-surface-variant">Ruler</div>
            <div className="grid grid-cols-5 gap-1 rounded-2xl bg-m3-surface-container-highest p-1">
              {rulers.map((r) => (
                <button
                  key={r.id}
                  type="button"
                  onClick={() => onChangeRuler({ ...ruler, type: r.id })}
                  className={`rounded-xl py-2 text-[11px] font-semibold transition-colors ${
                    ruler.type === r.id
                      ? 'bg-m3-primary text-m3-on-primary shadow-xs'
                      : 'text-m3-on-surface hover:bg-m3-surface-container-lowest/70'
                  }`}
                >
                  {r.label}
                </button>
              ))}
            </div>
          </div>

          {ruler.type === 'straight' && (
            <M3Slider
              compact
              label="Straight Ruler Angle"
              value={ruler.angle}
              min={-90}
              max={90}
              unit="°"
              onChange={(angle) => onChangeRuler({ ...ruler, angle })}
            />
          )}

          <div>
            <div className="mb-1.5 text-xs font-medium text-m3-on-surface-variant">Symmetry Ruler</div>
            <div className="grid grid-cols-3 gap-1.5">
              {symmetries.map((s) => (
                <button
                  key={s.id}
                  type="button"
                  onClick={() => onChangeRuler({ ...ruler, symmetry: s.id })}
                  className={`rounded-xl py-2 text-xs font-semibold transition-colors ${
                    ruler.symmetry === s.id
                      ? 'bg-m3-primary text-m3-on-primary shadow-xs'
                      : 'bg-m3-surface-container-lowest text-m3-on-surface hover:bg-m3-surface-container-high'
                  }`}
                >
                  {s.label}
                </button>
              ))}
            </div>
          </div>

          {ruler.symmetry === 'kaleidoscope' && (
            <M3Slider
              compact
              label="Radial Divisions"
              value={ruler.divisions}
              min={3}
              max={16}
              onChange={(divisions) => onChangeRuler({ ...ruler, divisions })}
            />
          )}

          {(ruler.type !== 'off' || ruler.symmetry !== 'off') && (
            <div className="space-y-2 rounded-2xl bg-m3-surface-container p-3">
              <M3Slider
                compact
                label="Center X"
                value={Math.round(ruler.x * 100)}
                min={10}
                max={90}
                unit="%"
                onChange={(v) => onChangeRuler({ ...ruler, x: v / 100 })}
              />
              <M3Slider
                compact
                label="Center Y"
                value={Math.round(ruler.y * 100)}
                min={10}
                max={90}
                unit="%"
                onChange={(v) => onChangeRuler({ ...ruler, y: v / 100 })}
              />
              <button
                type="button"
                onClick={() => onChangeRuler({ ...ruler, x: 0.5, y: 0.5, angle: 0 })}
                className="flex h-8 w-full items-center justify-center gap-1.5 rounded-full bg-m3-surface-container-highest text-xs font-medium hover:bg-m3-primary-container"
              >
                <RotateCw className="h-3.5 w-3.5" />
                Center Ruler
              </button>
            </div>
          )}

          <div className="space-y-2 border-t border-m3-outline-variant/40 pt-3">
            <div className="text-xs font-medium text-m3-on-surface-variant">Ruler Color</div>
            <label className="flex items-center justify-between text-xs font-medium">
              Ruler
              <input
                type="color"
                value={ruler.rulerColor}
                onChange={(e) => onChangeRuler({ ...ruler, rulerColor: e.target.value })}
                className="h-7 w-16 cursor-pointer rounded-lg border border-m3-outline-variant bg-transparent"
              />
            </label>
            <label className="flex items-center justify-between text-xs font-medium">
              Symmetry Ruler
              <input
                type="color"
                value={ruler.symmetryColor}
                onChange={(e) => onChangeRuler({ ...ruler, symmetryColor: e.target.value })}
                className="h-7 w-16 cursor-pointer rounded-lg border border-m3-outline-variant bg-transparent"
              />
            </label>
          </div>
        </div>
      </div>
    );
  }

  // --- MATERIALS & PATTERNS (Screenshot 12) ---
  if (active === 'materials') {
    const { favoriteMaterials, historyMaterials, onToggleFavoriteMaterial, onApplyMaterial } = props;
    const selectedCat = MATERIAL_CATEGORIES.find((c) => c.id === matCategoryId) ?? null;

    const queryLower = matQuery.trim().toLowerCase();
    const visibleItems: MaterialItem[] =
      matTab === 'favorites'
        ? favoriteMaterials
            .map((id) => ALL_MATERIALS_MAP.get(id))
            .filter((x): x is MaterialItem => Boolean(x))
        : matTab === 'history'
          ? historyMaterials
              .map((id) => ALL_MATERIALS_MAP.get(id))
              .filter((x): x is MaterialItem => Boolean(x))
          : selectedCat
            ? selectedCat.items
            : [];

    const filteredItems = queryLower
      ? visibleItems.filter((i) => i.name.toLowerCase().includes(queryLower))
      : visibleItems;

    const filteredCats = queryLower
      ? MATERIAL_CATEGORIES.filter((c) => c.name.toLowerCase().includes(queryLower))
      : MATERIAL_CATEGORIES;

    return (
      <div className={shellCls} role="dialog" aria-label="Materials and patterns">
        <div className="mb-2.5 flex items-center justify-between">
          <div className="flex items-center gap-1.5">
            {matTab === 'all' && selectedCat && (
              <button
                type="button"
                onClick={() => setMatCategoryId(null)}
                aria-label="Back to categories"
                className="rounded-full p-1 hover:bg-m3-surface-container-high"
              >
                <ChevronLeft className="h-4 w-4" />
              </button>
            )}
            <h2 className="font-display text-sm font-semibold">
              {matTab === 'all' && selectedCat ? selectedCat.name : 'Materials'}
            </h2>
          </div>
          <button type="button" onClick={onClose} aria-label="Close" className="rounded-full p-1 hover:bg-m3-surface-container-high">
            <X className="h-4 w-4" />
          </button>
        </div>

        {/* Tabs */}
        <div className="grid grid-cols-3 rounded-xl bg-m3-surface-container-highest p-0.5 mb-2.5">
          {(
            [
              { id: 'all', label: 'All' },
              { id: 'favorites', label: 'Favorites' },
              { id: 'history', label: 'History' },
            ] as const
          ).map((t) => (
            <button
              key={t.id}
              type="button"
              onClick={() => setMatTab(t.id)}
              className={`flex items-center justify-center gap-1 rounded-lg py-1.5 text-xs font-semibold transition-colors ${
                matTab === t.id
                  ? 'bg-m3-surface-container-lowest text-m3-on-surface shadow-xs'
                  : 'text-m3-on-surface-variant'
              }`}
            >
              {t.id === 'history' && <History className="h-3 w-3" />}
              <span>{t.label}</span>
            </button>
          ))}
        </div>

        {/* Search */}
        <div className="relative mb-2.5">
          <Search className="pointer-events-none absolute left-2.5 top-1/2 h-3.5 w-3.5 -translate-y-1/2 text-m3-on-surface-variant" />
          <input
            type="search"
            value={matQuery}
            onChange={(e) => setMatQuery(e.target.value)}
            placeholder="Filter materials..."
            className="h-8 w-full rounded-xl border border-m3-outline-variant bg-m3-surface-container-lowest pl-8 pr-3 text-xs text-m3-on-surface"
          />
        </div>

        <div className="mb-3">
          <M3Slider
            compact
            label="Tile Scale"
            value={matScale}
            min={0.5}
            max={2.5}
            step={0.1}
            unit="×"
            onChange={setMatScale}
          />
        </div>

        {matTab === 'all' && !selectedCat ? (
          <div className="divide-y divide-m3-outline-variant/40 overflow-hidden rounded-2xl border border-m3-outline-variant/50 bg-m3-surface-container-lowest">
            {filteredCats.map((cat) => (
              <button
                key={cat.id}
                type="button"
                onClick={() => setMatCategoryId(cat.id)}
                className="flex w-full items-center gap-3 px-2.5 py-2 text-left transition-colors hover:bg-m3-surface-container"
              >
                <img
                  src={getMaterialPreviewUrl(cat.items[0])}
                  alt=""
                  className="h-12 w-12 shrink-0 rounded-xl border border-m3-outline-variant/60 object-cover"
                />
                <div className="min-w-0 flex-1">
                  <div className="truncate text-xs font-semibold text-m3-on-surface">
                    {cat.name}
                  </div>
                  <div className="text-[11px] font-mono tabular-nums text-m3-on-surface-variant">
                    {cat.items.length} seamless tiles
                  </div>
                </div>
                <ChevronRight className="h-4 w-4 text-m3-on-surface-variant" />
              </button>
            ))}
          </div>
        ) : filteredItems.length === 0 ? (
          <div className="rounded-2xl bg-m3-surface-container px-4 py-10 text-center text-xs text-m3-on-surface-variant">
            {matTab === 'favorites'
              ? 'Tap the star icon on any pattern to save it here.'
              : matTab === 'history'
                ? 'Patterns you apply to a layer appear here.'
                : 'No patterns found.'}
          </div>
        ) : (
          <div className="grid grid-cols-2 gap-2.5">
            {filteredItems.map((item) => {
              const fav = favoriteMaterials.includes(item.id);
              return (
                <div
                  key={item.id}
                  className="group relative overflow-hidden rounded-2xl border border-m3-outline-variant/60 bg-m3-surface-container-lowest"
                >
                  <button
                    type="button"
                    onClick={() => {
                      onApplyMaterial(item, matScale);
                      onClose();
                    }}
                    className="block w-full text-left"
                  >
                    <img
                      src={getMaterialPreviewUrl(item)}
                      alt={item.name}
                      className="h-24 w-full object-cover transition-transform group-hover:scale-105"
                    />
                    <div className="flex items-center justify-between gap-1 px-2 py-1.5">
                      <span className="truncate text-[11px] font-medium text-m3-on-surface">
                        {item.name}
                      </span>
                      <Paintbrush className="h-3 w-3 shrink-0 text-m3-primary" />
                    </div>
                  </button>
                  <button
                    type="button"
                    aria-label={fav ? `Unfavorite ${item.name}` : `Favorite ${item.name}`}
                    onClick={() => onToggleFavoriteMaterial(item.id)}
                    className="absolute right-1.5 top-1.5 flex h-7 w-7 items-center justify-center rounded-full bg-black/45 text-white backdrop-blur-xs hover:bg-black/65"
                  >
                    <Star className={`h-3.5 w-3.5 ${fav ? 'fill-amber-400 text-amber-400' : ''}`} />
                  </button>
                </div>
              );
            })}
          </div>
        )}
      </div>
    );
  }

  return null;
}
