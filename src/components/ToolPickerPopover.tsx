import {
  Brush,
  Droplet,
  Eraser,
  Frame,
  Hand,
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
import type { ToolId } from '../types/studio';

interface ToolPickerPopoverProps {
  activeTool: ToolId;
  onSelectTool: (tool: ToolId) => void;
  onClose: () => void;
}

const TOOLS: { id: ToolId; label: string; Icon: React.ComponentType<{ className?: string }> }[] = [
  { id: 'transform', label: 'Transform', Icon: Move },
  { id: 'magic-wand', label: 'Magic Wand', Icon: Wand2 },
  { id: 'lasso', label: 'Lasso', Icon: Lasso },
  { id: 'filter', label: 'Filter', Icon: Sliders },
  { id: 'brush', label: 'Brush', Icon: Brush },
  { id: 'eraser', label: 'Eraser', Icon: Eraser },
  { id: 'smudge', label: 'Smudge', Icon: Hand },
  { id: 'blur', label: 'Blur', Icon: Droplet },
  { id: 'special-pen', label: 'Special Pen', Icon: Sparkles },
  { id: 'bucket', label: 'Bucket', Icon: PaintBucket },
  { id: 'vector', label: 'Vector', Icon: Waypoints },
  { id: 'text', label: 'Text', Icon: Type },
  { id: 'frame-divider', label: 'Frame Divider', Icon: Frame },
  { id: 'eyedropper', label: 'Eyedropper', Icon: Pipette },
  { id: 'canvas', label: 'Canvas', Icon: Square },
];

export function ToolPickerPopover({ activeTool, onSelectTool, onClose }: ToolPickerPopoverProps) {
  return (
    <div
      className="m3-sheet-enter pointer-events-auto fixed bottom-20 left-3 z-40 w-[264px] max-h-[70vh] overflow-y-auto thin-scroll rounded-3xl border border-m3-outline-variant/60 bg-m3-surface-container-low/96 p-3 shadow-2xl backdrop-blur-md sm:left-1/2 sm:-translate-x-52"
      role="dialog"
      aria-label="Tool picker"
    >
      <div className="mb-2 flex items-center justify-between px-2">
        <span className="font-display text-xs font-semibold text-m3-on-surface-variant">Tools</span>
        <button
          type="button"
          onClick={onClose}
          className="text-xs font-medium text-m3-primary hover:underline"
        >
          Done
        </button>
      </div>
      <div className="grid grid-cols-2 gap-1.5">
        {TOOLS.map(({ id, label, Icon }) => {
          const active = activeTool === id;
          return (
            <button
              key={id}
              type="button"
              onClick={() => {
                onSelectTool(id);
                onClose();
              }}
              className={`flex flex-col items-center justify-center gap-1.5 rounded-2xl px-2 py-3 text-center transition-colors ${
                active
                  ? 'bg-m3-primary text-m3-on-primary shadow-sm'
                  : 'bg-m3-surface-container-lowest text-m3-on-surface hover:bg-m3-surface-container-high'
              }`}
            >
              <Icon className="h-5 w-5" />
              <span className="text-[11px] font-medium leading-tight whitespace-nowrap">{label}</span>
            </button>
          );
        })}
      </div>
    </div>
  );
}
