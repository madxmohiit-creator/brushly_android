import { GripHorizontal, X } from 'lucide-react';
import { useRef, useState } from 'react';

interface ReferenceWindowProps {
  imageUrl: string | null;
  fallbackThumbUrl: string;
  onClose: () => void;
}

export function ReferenceWindow({
  imageUrl,
  fallbackThumbUrl,
  onClose,
}: ReferenceWindowProps) {
  const [pos, setPos] = useState({ x: 16, y: 68 });
  const dragRef = useRef<{ startX: number; startY: number; origX: number; origY: number } | null>(null);

  return (
    <div
      style={{ left: pos.x, top: pos.y }}
      className="fixed z-30 w-44 overflow-hidden rounded-2xl border border-m3-outline-variant/80 bg-m3-surface-container-lowest/95 shadow-2xl backdrop-blur-md select-none"
      role="region"
      aria-label="Reference window"
    >
      <div
        className="flex cursor-grab items-center justify-between bg-m3-surface-container px-2.5 py-1.5 active:cursor-grabbing touch-none"
        onPointerDown={(e) => {
          dragRef.current = {
            startX: e.clientX,
            startY: e.clientY,
            origX: pos.x,
            origY: pos.y,
          };
          (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
        }}
        onPointerMove={(e) => {
          if (!dragRef.current) return;
          setPos({
            x: Math.max(8, dragRef.current.origX + (e.clientX - dragRef.current.startX)),
            y: Math.max(56, dragRef.current.origY + (e.clientY - dragRef.current.startY)),
          });
        }}
        onPointerUp={() => {
          dragRef.current = null;
        }}
      >
        <div className="flex items-center gap-1 text-[11px] font-semibold text-m3-on-surface-variant">
          <GripHorizontal className="h-3.5 w-3.5" />
          <span>{imageUrl ? 'Reference' : 'Navigator'}</span>
        </div>
        <button
          type="button"
          onClick={onClose}
          aria-label="Close reference window"
          className="rounded-full p-0.5 text-m3-on-surface-variant hover:bg-m3-surface-container-high"
        >
          <X className="h-3.5 w-3.5" />
        </button>
      </div>
      <div className="checker-light p-1.5">
        <img
          src={imageUrl || fallbackThumbUrl}
          alt="Reference preview"
          className="h-36 w-full rounded-lg object-contain"
        />
      </div>
    </div>
  );
}
