import {
  BoxSelect,
  Download,
  Hand,
  Image as ImageIcon,
  Moon,
  Redo2,
  Ruler,
  Shapes,
  SlidersHorizontal,
  Sun,
  Undo2,
} from 'lucide-react';
import type {
  ActiveTopPopover,
  RulerConfig,
  SelectionState,
  ShapeToolId,
  ViewSettings,
} from '../types/studio';

interface StudioTopBarProps {
  projectTitle: string;
  canUndo: boolean;
  canRedo: boolean;
  activePopover: ActiveTopPopover;
  darkMode: boolean;
  zoomPct: number;
  viewSettings: ViewSettings;
  selectionState: SelectionState;
  shapeTool: ShapeToolId;
  ruler: RulerConfig;
  smartShapeEnabled: boolean;
  onUndo: () => void;
  onRedo: () => void;
  onTogglePopover: (id: Exclude<ActiveTopPopover, null>) => void;
  onToggleDarkMode: () => void;
  onOpenExport: () => void;
  onResetZoom: () => void;
}

export function StudioTopBar({
  projectTitle,
  canUndo,
  canRedo,
  activePopover,
  darkMode,
  zoomPct,
  viewSettings,
  selectionState,
  shapeTool,
  ruler,
  smartShapeEnabled,
  onUndo,
  onRedo,
  onTogglePopover,
  onToggleDarkMode,
  onOpenExport,
  onResetZoom,
}: StudioTopBarProps) {
  const iconBtn = (active: boolean, hasBadge = false) =>
    `relative flex h-10 w-10 shrink-0 items-center justify-center rounded-full transition-colors ${
      active
        ? 'bg-m3-primary text-m3-on-primary shadow-sm'
        : hasBadge
          ? 'bg-m3-primary-container text-m3-on-primary-container'
          : 'bg-m3-surface-container-lowest/90 text-m3-on-surface hover:bg-m3-surface-container-high border border-m3-outline-variant/50'
    }`;

  return (
    <header className="pointer-events-none fixed inset-x-0 top-0 z-30 flex items-center justify-between gap-2 px-3 py-2.5 sm:px-4">
      {/* Left: Undo / Redo + Quiet project title on desktop */}
      <div className="pointer-events-auto flex items-center gap-1.5 min-w-0">
        <button
          type="button"
          onClick={onUndo}
          disabled={!canUndo}
          aria-label="Undo"
          title="Undo (Ctrl+Z)"
          className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full border border-m3-outline-variant/50 bg-m3-surface-container-lowest/92 text-m3-on-surface shadow-sm backdrop-blur-md transition-colors hover:bg-m3-surface-container-high disabled:opacity-35"
        >
          <Undo2 className="h-[18px] w-[18px]" />
        </button>
        <button
          type="button"
          onClick={onRedo}
          disabled={!canRedo}
          aria-label="Redo"
          title="Redo (Ctrl+Shift+Z)"
          className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full border border-m3-outline-variant/50 bg-m3-surface-container-lowest/92 text-m3-on-surface shadow-sm backdrop-blur-md transition-colors hover:bg-m3-surface-container-high disabled:opacity-35"
        >
          <Redo2 className="h-[18px] w-[18px]" />
        </button>

        <div className="hidden lg:flex items-center gap-2 ml-2 rounded-full border border-m3-outline-variant/40 bg-m3-surface-container-lowest/85 px-3.5 py-1.5 backdrop-blur-md shadow-sm min-w-0">
          <span className="truncate max-w-[180px] text-xs font-semibold text-m3-on-surface">
            {projectTitle}
          </span>
          <span aria-hidden="true" className="text-m3-outline-variant">·</span>
          <button
            type="button"
            onClick={onResetZoom}
            title="Reset zoom and center canvas"
            className="font-mono text-xs tabular-nums text-m3-on-surface-variant hover:text-m3-primary whitespace-nowrap"
          >
            {Math.round(zoomPct)}%
          </button>
        </div>
      </div>

      {/* Right: 6 Screenshot Top Tools + Export & Theme */}
      <div className="pointer-events-auto flex items-center gap-1.5 overflow-x-auto thin-scroll py-0.5">
        <button
          type="button"
          onClick={() => onTogglePopover('view')}
          aria-label="View settings"
          aria-expanded={activePopover === 'view'}
          title="View & Grid Settings"
          className={iconBtn(
            activePopover === 'view',
            viewSettings.grid.enabled || viewSettings.manga.enabled || viewSettings.referenceWindow,
          )}
        >
          <SlidersHorizontal className="h-[18px] w-[18px]" />
        </button>

        <button
          type="button"
          onClick={() => onTogglePopover('selection')}
          aria-label="Selection menu"
          aria-expanded={activePopover === 'selection'}
          title="Selection Options"
          className={iconBtn(activePopover === 'selection', selectionState.active)}
        >
          <BoxSelect className="h-[18px] w-[18px]" />
        </button>

        <button
          type="button"
          onClick={() => onTogglePopover('stabilizer')}
          aria-label="Stabilizer and fade"
          aria-expanded={activePopover === 'stabilizer'}
          title="Stabilizer & Fade"
          className={iconBtn(activePopover === 'stabilizer')}
        >
          <Hand className="h-[18px] w-[18px]" />
        </button>

        <button
          type="button"
          onClick={() => onTogglePopover('shape')}
          aria-label="Shape tool"
          aria-expanded={activePopover === 'shape'}
          title="Shape Tool"
          className={iconBtn(activePopover === 'shape', shapeTool !== 'off' || smartShapeEnabled)}
        >
          <Shapes className="h-[18px] w-[18px]" />
        </button>

        <button
          type="button"
          onClick={() => onTogglePopover('ruler')}
          aria-label="Ruler and symmetry"
          aria-expanded={activePopover === 'ruler'}
          title="Ruler & Symmetry"
          className={iconBtn(
            activePopover === 'ruler',
            ruler.type !== 'off' || ruler.symmetry !== 'off',
          )}
        >
          <Ruler className="h-[18px] w-[18px]" />
        </button>

        <button
          type="button"
          onClick={() => onTogglePopover('materials')}
          aria-label="Materials and patterns"
          aria-expanded={activePopover === 'materials'}
          title="Materials & Patterns"
          className={iconBtn(activePopover === 'materials')}
        >
          <ImageIcon className="h-[18px] w-[18px]" />
        </button>

        <div className="hidden sm:flex items-center gap-1.5 pl-1 border-l border-m3-outline-variant/60">
          <button
            type="button"
            onClick={onOpenExport}
            aria-label="Export artwork"
            title="Export PNG / JPG"
            className={iconBtn(false)}
          >
            <Download className="h-[18px] w-[18px]" />
          </button>
          <button
            type="button"
            onClick={onToggleDarkMode}
            aria-label={darkMode ? 'Switch to light theme' : 'Switch to dark theme'}
            title={darkMode ? 'Light mode' : 'Dark mode'}
            className={iconBtn(false)}
          >
            {darkMode ? <Sun className="h-[18px] w-[18px]" /> : <Moon className="h-[18px] w-[18px]" />}
          </button>
        </div>
      </div>
    </header>
  );
}
