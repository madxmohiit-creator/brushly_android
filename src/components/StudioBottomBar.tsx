import {
  ArrowLeft,
  ArrowLeftRight,
  Brush,
  ChevronDown,
  ChevronUp,
  Droplet,
  Eraser,
  Frame,
  Layers,
  Lasso,
  Move,
  PaintBucket,
  Pipette,
  Sliders,
  Sparkles,
  Square,
  Type,
  Wand2,
  Waypoints,
} from 'lucide-react';
import type { ActiveBottomPanel, ToolId } from '../types/studio';
import { M3Slider } from './M3Slider';

interface StudioBottomBarProps {
  activeTool: ToolId;
  activePanel: ActiveBottomPanel;
  brushSize: number;
  brushOpacity: number;
  color: string;
  layerCount: number;
  uiCollapsed: boolean;
  onQuickSwitchEraser: () => void;
  onTogglePanel: (panel: Exclude<ActiveBottomPanel, null>) => void;
  onChangeSize: (size: number) => void;
  onChangeOpacity: (opacity: number) => void;
  onToggleCollapse: () => void;
  onBackToGallery: () => void;
}

function ActiveToolGlyph({ tool }: { tool: ToolId }) {
  const cls = 'h-5 w-5';
  switch (tool) {
    case 'eraser':
      return <Eraser className={cls} />;
    case 'transform':
      return <Move className={cls} />;
    case 'magic-wand':
      return <Wand2 className={cls} />;
    case 'lasso':
      return <Lasso className={cls} />;
    case 'filter':
      return <Sliders className={cls} />;
    case 'smudge':
      return <ArrowLeftRight className={cls} />;
    case 'blur':
      return <Droplet className={cls} />;
    case 'special-pen':
      return <Sparkles className={cls} />;
    case 'bucket':
      return <PaintBucket className={cls} />;
    case 'vector':
      return <Waypoints className={cls} />;
    case 'text':
      return <Type className={cls} />;
    case 'frame-divider':
      return <Frame className={cls} />;
    case 'eyedropper':
      return <Pipette className={cls} />;
    case 'canvas':
      return <Square className={cls} />;
    default:
      return <Brush className={cls} />;
  }
}

export function StudioBottomBar({
  activeTool,
  activePanel,
  brushSize,
  brushOpacity,
  color,
  layerCount,
  uiCollapsed,
  onQuickSwitchEraser,
  onTogglePanel,
  onChangeSize,
  onChangeOpacity,
  onToggleCollapse,
  onBackToGallery,
}: StudioBottomBarProps) {
  const isEraser = activeTool === 'eraser';

  return (
    <div className="pointer-events-none fixed inset-x-0 bottom-0 z-30 flex flex-col items-center">
      {/* Quick Size / Opacity Sliders (hidden when collapsed or panel open on compact view) */}
      {!uiCollapsed && !activePanel && (
        <div className="pointer-events-auto mb-2 w-full max-w-lg px-3">
          <div className="flex flex-col gap-1.5 rounded-2xl border border-m3-outline-variant/50 bg-m3-surface-container-lowest/90 px-3 py-2.5 shadow-lg backdrop-blur-md">
            <M3Slider
              compact
              ariaLabel="Brush size"
              value={brushSize}
              min={1}
              max={200}
              step={brushSize < 10 ? 0.5 : 1}
              displayValue={brushSize < 10 ? brushSize.toFixed(1) : `${Math.round(brushSize)}`}
              onChange={onChangeSize}
            />
            <M3Slider
              compact
              checker
              ariaLabel="Brush opacity"
              value={brushOpacity}
              min={1}
              max={100}
              step={1}
              displayValue={`${Math.round(brushOpacity)}`}
              trackBackground={`linear-gradient(to right, transparent, ${color})`}
              onChange={onChangeOpacity}
            />
          </div>
        </div>
      )}

      {/* Main Dock */}
      <nav
        aria-label="Studio toolbar"
        className="pointer-events-auto flex w-full items-center justify-center border-t border-m3-outline-variant/60 bg-m3-surface-container-lowest/95 px-2 py-2 shadow-xl backdrop-blur-md sm:mb-3 sm:w-auto sm:gap-1 sm:rounded-full sm:border sm:px-3"
      >
        {/* Quick Brush/Eraser Switch */}
        <button
          type="button"
          onClick={onQuickSwitchEraser}
          aria-label={isEraser ? 'Switch to brush' : 'Switch to eraser'}
          title={isEraser ? 'Switch to Brush (B)' : 'Switch to Eraser (E)'}
          className={`flex h-11 min-w-[44px] flex-1 items-center justify-center rounded-full transition-colors sm:flex-none ${
            isEraser
              ? 'bg-m3-primary-container text-m3-on-primary-container'
              : 'text-m3-on-surface hover:bg-m3-surface-container-high'
          }`}
        >
          <span className="relative flex items-center justify-center">
            {isEraser ? <Eraser className="h-[18px] w-[18px]" /> : <ArrowLeftRight className="h-[18px] w-[18px]" />}
          </span>
        </button>

        {/* Tool Picker */}
        <button
          type="button"
          onClick={() => onTogglePanel('tools')}
          aria-label="Tool picker"
          aria-expanded={activePanel === 'tools'}
          title="All Tools"
          className={`flex h-11 min-w-[44px] flex-1 items-center justify-center rounded-full transition-colors sm:flex-none ${
            activePanel === 'tools'
              ? 'bg-m3-primary text-m3-on-primary'
              : 'text-m3-on-surface hover:bg-m3-surface-container-high'
          }`}
        >
          <ActiveToolGlyph tool={activeTool} />
        </button>

        {/* Brush Library Circle w/ Numeric Size */}
        <button
          type="button"
          onClick={() => onTogglePanel('brushes')}
          aria-label="Brush library"
          aria-expanded={activePanel === 'brushes'}
          title="Brush Library"
          className={`relative flex h-11 w-11 shrink-0 items-center justify-center rounded-full border-2 transition-transform active:scale-95 ${
            activePanel === 'brushes'
              ? 'border-m3-primary bg-m3-primary text-m3-on-primary'
              : 'border-m3-outline bg-m3-surface-container-high text-m3-on-surface hover:border-m3-primary'
          }`}
        >
          <span className="font-mono text-[11px] font-bold tabular-nums">
            {brushSize < 10 ? brushSize.toFixed(1) : Math.round(brushSize)}
          </span>
        </button>

        {/* Color Picker Swatch */}
        <button
          type="button"
          onClick={() => onTogglePanel('color')}
          aria-label={`Color picker, current color ${color}`}
          aria-expanded={activePanel === 'color'}
          title="Color Picker"
          className={`flex h-11 min-w-[44px] flex-1 items-center justify-center rounded-full transition-colors sm:flex-none ${
            activePanel === 'color'
              ? 'bg-m3-primary-container'
              : 'hover:bg-m3-surface-container-high'
          }`}
        >
          <span
            className="h-7 w-7 rounded-lg border-2 border-white shadow-sm ring-1 ring-black/25"
            style={{ backgroundColor: color }}
          />
        </button>

        {/* Collapse / Expand UI */}
        <button
          type="button"
          onClick={onToggleCollapse}
          aria-label={uiCollapsed ? 'Show sliders' : 'Hide sliders'}
          title={uiCollapsed ? 'Show quick sliders' : 'Hide quick sliders'}
          className="flex h-11 min-w-[44px] flex-1 items-center justify-center rounded-full text-m3-on-surface transition-colors hover:bg-m3-surface-container-high sm:flex-none"
        >
          {uiCollapsed ? <ChevronUp className="h-5 w-5" /> : <ChevronDown className="h-5 w-5" />}
        </button>

        {/* Layers Button w/ Count */}
        <button
          type="button"
          onClick={() => onTogglePanel('layers')}
          aria-label={`Layers panel (${layerCount} layers)`}
          aria-expanded={activePanel === 'layers'}
          title="Layers"
          className={`relative flex h-11 min-w-[48px] flex-1 items-center justify-center gap-1 rounded-full px-2 transition-colors sm:flex-none ${
            activePanel === 'layers'
              ? 'bg-m3-primary text-m3-on-primary'
              : 'text-m3-on-surface hover:bg-m3-surface-container-high'
          }`}
        >
          <Layers className="h-[18px] w-[18px]" />
          <span className="font-mono text-xs font-semibold tabular-nums">{layerCount}</span>
        </button>

        {/* Back to Canvases */}
        <button
          type="button"
          onClick={onBackToGallery}
          aria-label="Back to canvases"
          title="Save & Return to Canvases"
          className="flex h-11 min-w-[44px] flex-1 items-center justify-center rounded-full text-m3-on-surface transition-colors hover:bg-m3-surface-container-high sm:flex-none"
        >
          <ArrowLeft className="h-5 w-5" />
        </button>
      </nav>
    </div>
  );
}
