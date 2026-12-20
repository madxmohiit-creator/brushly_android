import type { MaterialItem } from '../types/studio';

const patternCache = new Map<string, string>();

/**
 * Generates a crisp tileable Canvas2D pattern tile and returns it as a canvas.
 */
export function renderMaterialTile(item: MaterialItem, size = 160): HTMLCanvasElement {
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d');
  if (!ctx) return canvas;

  // Base fill
  ctx.fillStyle = item.primary;
  ctx.fillRect(0, 0, size, size);

  const s = size;
  const { secondary, accent, motif } = item;

  if (motif === 'wave') {
    const r = s / 4;
    ctx.strokeStyle = accent;
    ctx.lineWidth = Math.max(1.5, s * 0.015);
    for (let row = 0; row <= 5; row++) {
      const y = row * (r * 0.72);
      const offsetX = row % 2 === 0 ? 0 : r;
      for (let col = -1; col <= 4; col++) {
        const x = col * r * 2 + offsetX;
        for (let ring = 3; ring >= 1; ring--) {
          ctx.beginPath();
          ctx.arc(x, y, (r * ring) / 3, 0, Math.PI * 2);
          ctx.fillStyle = ring % 2 === 0 ? secondary : item.primary;
          ctx.fill();
          ctx.stroke();
        }
      }
    }
  } else if (motif === 'maple') {
    // Stylized autumn / kimono diagonal stripes + foliage bursts
    ctx.fillStyle = 'rgba(255,255,255,0.18)';
    for (let i = -s; i < s * 2; i += s / 6) {
      ctx.fillRect(i, 0, s / 16, s);
    }
    const drawLeaf = (cx: number, cy: number, rad: number, color: string, rot: number) => {
      ctx.save();
      ctx.translate(cx, cy);
      ctx.rotate(rot);
      ctx.fillStyle = color;
      ctx.beginPath();
      for (let i = 0; i < 10; i++) {
        const a = (i * Math.PI) / 5;
        const rr = i % 2 === 0 ? rad : rad * 0.42;
        if (i === 0) ctx.moveTo(Math.cos(a) * rr, Math.sin(a) * rr);
        else ctx.lineTo(Math.cos(a) * rr, Math.sin(a) * rr);
      }
      ctx.closePath();
      ctx.fill();
      ctx.restore();
    };
    const spots = [
      [0.2, 0.22, 0.14, secondary, 0.2],
      [0.72, 0.2, 0.12, accent, -0.4],
      [0.48, 0.55, 0.15, accent, 0.6],
      [0.18, 0.78, 0.11, secondary, 1.1],
      [0.82, 0.75, 0.14, secondary, -0.2],
    ] as const;
    spots.forEach(([x, y, r, c, rot]) => drawLeaf(x * s, y * s, r * s, c, rot));
  } else if (motif === 'asanoha') {
    const step = s / 2;
    ctx.strokeStyle = secondary;
    ctx.lineWidth = Math.max(1.2, s * 0.015);
    for (let y = 0; y <= s + step; y += step) {
      for (let x = 0; x <= s + step; x += step) {
        const cx = x;
        const cy = y;
        ctx.beginPath();
        for (let i = 0; i < 6; i++) {
          const a = (i * Math.PI) / 3;
          ctx.moveTo(cx, cy);
          ctx.lineTo(cx + Math.cos(a) * step * 0.5, cy + Math.sin(a) * step * 0.5);
        }
        ctx.stroke();

        ctx.strokeStyle = accent;
        ctx.beginPath();
        for (let i = 0; i < 6; i++) {
          const a = (i * Math.PI) / 3;
          const px = cx + Math.cos(a) * step * 0.5;
          const py = cy + Math.sin(a) * step * 0.5;
          if (i === 0) ctx.moveTo(px, py);
          else ctx.lineTo(px, py);
        }
        ctx.closePath();
        ctx.stroke();
        ctx.strokeStyle = secondary;
      }
    }
  } else if (motif === 'plaid') {
    ctx.globalAlpha = 0.45;
    ctx.fillStyle = secondary;
    ctx.fillRect(0, s * 0.18, s, s * 0.14);
    ctx.fillRect(s * 0.18, 0, s * 0.14, s);
    ctx.fillRect(0, s * 0.65, s, s * 0.12);
    ctx.fillRect(s * 0.65, 0, s * 0.12, s);
    ctx.globalAlpha = 0.78;
    ctx.fillStyle = accent;
    ctx.fillRect(0, s * 0.44, s, s * 0.035);
    ctx.fillRect(s * 0.44, 0, s * 0.035, s);
    ctx.fillRect(0, s * 0.5, s, s * 0.015);
    ctx.fillRect(s * 0.5, 0, s * 0.015, s);
    ctx.globalAlpha = 1;
  } else if (motif === 'gingham') {
    const cell = s / 4;
    ctx.globalAlpha = 0.4;
    ctx.fillStyle = secondary;
    for (let i = 0; i < 4; i += 2) {
      ctx.fillRect(i * cell, 0, cell, s);
      ctx.fillRect(0, i * cell, s, cell);
    }
    ctx.globalAlpha = 1;
  } else if (motif === 'argyle') {
    const w = s / 2;
    const h = s / 2;
    for (let row = 0; row < 2; row++) {
      for (let col = 0; col < 2; col++) {
        const cx = col * w + w / 2;
        const cy = row * h + h / 2;
        ctx.fillStyle = (row + col) % 2 === 0 ? secondary : accent;
        ctx.globalAlpha = 0.35;
        ctx.beginPath();
        ctx.moveTo(cx, cy - h / 2);
        ctx.lineTo(cx + w / 2, cy);
        ctx.lineTo(cx, cy + h / 2);
        ctx.lineTo(cx - w / 2, cy);
        ctx.closePath();
        ctx.fill();
      }
    }
    ctx.globalAlpha = 0.7;
    ctx.strokeStyle = accent;
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(0, 0);
    ctx.lineTo(s, s);
    ctx.moveTo(s, 0);
    ctx.lineTo(0, s);
    ctx.stroke();
    ctx.globalAlpha = 1;
  } else if (motif === 'stars') {
    const drawStar = (cx: number, cy: number, r: number, color: string, rot: number) => {
      ctx.save();
      ctx.translate(cx, cy);
      ctx.rotate(rot);
      ctx.fillStyle = color;
      ctx.beginPath();
      for (let i = 0; i < 10; i++) {
        const a = (i * Math.PI) / 5 - Math.PI / 2;
        const rr = i % 2 === 0 ? r : r * 0.45;
        if (i === 0) ctx.moveTo(Math.cos(a) * rr, Math.sin(a) * rr);
        else ctx.lineTo(Math.cos(a) * rr, Math.sin(a) * rr);
      }
      ctx.closePath();
      ctx.fill();
      ctx.restore();
    };
    drawStar(s * 0.22, s * 0.2, s * 0.1, secondary, 0.15);
    drawStar(s * 0.76, s * 0.28, s * 0.08, accent, -0.2);
    drawStar(s * 0.5, s * 0.52, s * 0.11, secondary, 0.4);
    drawStar(s * 0.25, s * 0.78, s * 0.085, accent, -0.35);
    drawStar(s * 0.8, s * 0.8, s * 0.09, secondary, 0.25);
  } else if (motif === 'hearts') {
    const drawHeart = (cx: number, cy: number, r: number, color: string) => {
      ctx.save();
      ctx.translate(cx, cy);
      ctx.fillStyle = color;
      ctx.beginPath();
      ctx.moveTo(0, r * 0.65);
      ctx.bezierCurveTo(-r * 1.1, r * 0.05, -r * 0.9, -r * 0.9, 0, -r * 0.35);
      ctx.bezierCurveTo(r * 0.9, -r * 0.9, r * 1.1, r * 0.05, 0, r * 0.65);
      ctx.fill();
      ctx.restore();
    };
    drawHeart(s * 0.25, s * 0.25, s * 0.12, secondary);
    drawHeart(s * 0.75, s * 0.28, s * 0.09, accent);
    drawHeart(s * 0.5, s * 0.55, s * 0.1, secondary);
    drawHeart(s * 0.22, s * 0.78, s * 0.09, accent);
    drawHeart(s * 0.78, s * 0.78, s * 0.11, secondary);
  } else if (motif === 'dots') {
    const step = s / 5;
    for (let y = 0; y <= 5; y++) {
      for (let x = 0; x <= 5; x++) {
        const cx = x * step + (y % 2 === 0 ? 0 : step / 2);
        const cy = y * step;
        const r = step * (0.18 + ((x + y) % 3) * 0.07);
        ctx.fillStyle = (x + y) % 2 === 0 ? secondary : accent;
        ctx.beginPath();
        ctx.arc(cx, cy, r, 0, Math.PI * 2);
        ctx.fill();
      }
    }
  } else if (motif === 'chevron') {
    const rows = 5;
    const rh = s / rows;
    ctx.strokeStyle = secondary;
    ctx.lineWidth = rh * 0.28;
    for (let i = -1; i <= rows + 1; i++) {
      const y = i * rh;
      ctx.strokeStyle = i % 2 === 0 ? secondary : accent;
      ctx.beginPath();
      ctx.moveTo(0, y);
      ctx.lineTo(s * 0.25, y + rh * 0.45);
      ctx.lineTo(s * 0.5, y);
      ctx.lineTo(s * 0.75, y + rh * 0.45);
      ctx.lineTo(s, y);
      ctx.stroke();
    }
  } else if (motif === 'stripe') {
    const w = s / 8;
    for (let i = 0; i < 8; i++) {
      ctx.fillStyle = i % 3 === 0 ? secondary : i % 3 === 1 ? accent : item.primary;
      ctx.fillRect(i * w, 0, w * 0.6, s);
    }
  } else if (motif === 'cross') {
    const step = s / 6;
    ctx.strokeStyle = secondary;
    ctx.lineWidth = Math.max(1, s * 0.015);
    for (let i = 0; i <= 6; i++) {
      ctx.beginPath();
      ctx.moveTo(i * step, 0);
      ctx.lineTo(i * step, s);
      ctx.moveTo(0, i * step);
      ctx.lineTo(s, i * step);
      ctx.stroke();
    }
    ctx.strokeStyle = accent;
    ctx.globalAlpha = 0.35;
    for (let i = -6; i <= 12; i++) {
      ctx.beginPath();
      ctx.moveTo(i * step, 0);
      ctx.lineTo(i * step + s, s);
      ctx.stroke();
    }
    ctx.globalAlpha = 1;
  } else if (motif === 'hex') {
    const r = s / 4;
    const h = Math.sqrt(3) * r;
    for (let row = -1; row < 4; row++) {
      for (let col = -1; col < 4; col++) {
        const cx = col * r * 1.5;
        const cy = row * h + (col % 2 === 0 ? 0 : h / 2);
        ctx.beginPath();
        for (let i = 0; i < 6; i++) {
          const a = (i * Math.PI) / 3;
          const px = cx + Math.cos(a) * r * 0.92;
          const py = cy + Math.sin(a) * r * 0.92;
          if (i === 0) ctx.moveTo(px, py);
          else ctx.lineTo(px, py);
        }
        ctx.closePath();
        ctx.fillStyle = (row + col) % 2 === 0 ? secondary : accent;
        ctx.globalAlpha = 0.6;
        ctx.fill();
        ctx.globalAlpha = 1;
        ctx.strokeStyle = item.primary;
        ctx.lineWidth = 2;
        ctx.stroke();
      }
    }
  } else if (motif === 'iso') {
    const w = s / 3;
    const h = w * 0.86;
    for (let row = -1; row < 4; row++) {
      for (let col = -1; col < 4; col++) {
        const x = col * w + (row % 2 === 0 ? 0 : w / 2);
        const y = row * h;
        // Top
        ctx.fillStyle = accent;
        ctx.beginPath();
        ctx.moveTo(x, y - h * 0.5);
        ctx.lineTo(x + w * 0.5, y - h * 0.22);
        ctx.lineTo(x, y + h * 0.06);
        ctx.lineTo(x - w * 0.5, y - h * 0.22);
        ctx.closePath();
        ctx.fill();
        // Left
        ctx.fillStyle = secondary;
        ctx.beginPath();
        ctx.moveTo(x - w * 0.5, y - h * 0.22);
        ctx.lineTo(x, y + h * 0.06);
        ctx.lineTo(x, y + h * 0.58);
        ctx.lineTo(x - w * 0.5, y + h * 0.3);
        ctx.closePath();
        ctx.fill();
        // Right
        ctx.fillStyle = item.primary;
        ctx.beginPath();
        ctx.moveTo(x + w * 0.5, y - h * 0.22);
        ctx.lineTo(x, y + h * 0.06);
        ctx.lineTo(x, y + h * 0.58);
        ctx.lineTo(x + w * 0.5, y + h * 0.3);
        ctx.closePath();
        ctx.fill();
      }
    }
  } else if (motif === 'water') {
    ctx.fillStyle = secondary;
    for (let i = 0; i < 24; i++) {
      const x = ((i * 53 + item.variant * 19) % s);
      const y = ((i * 37 + item.variant * 11) % s);
      const r = 12 + (i % 5) * 7;
      ctx.globalAlpha = 0.25;
      ctx.beginPath();
      ctx.arc(x, y, r, 0, Math.PI * 2);
      ctx.fill();
      ctx.strokeStyle = 'rgba(255,255,255,0.45)';
      ctx.lineWidth = 2;
      ctx.stroke();
    }
    ctx.globalAlpha = 1;
  } else if (motif === 'wood') {
    ctx.strokeStyle = secondary;
    ctx.lineWidth = 3;
    for (let y = 0; y < s; y += 8) {
      ctx.beginPath();
      ctx.strokeStyle = y % 24 === 0 ? accent : secondary;
      ctx.globalAlpha = y % 24 === 0 ? 0.5 : 0.35;
      for (let x = 0; x <= s; x += 12) {
        const wy = y + Math.sin((x / s) * Math.PI * 2 + y * 0.1) * 4;
        if (x === 0) ctx.moveTo(x, wy);
        else ctx.lineTo(x, wy);
      }
      ctx.stroke();
    }
    ctx.globalAlpha = 1;
  } else if (motif === 'paper') {
    for (let i = 0; i < 420; i++) {
      const x = (i * 73 + item.variant * 17) % s;
      const y = (i * 41 + item.variant * 29) % s;
      ctx.fillStyle = i % 2 === 0 ? secondary : accent;
      ctx.globalAlpha = 0.16;
      ctx.fillRect(x, y, (i % 4) + 1, 1.5);
    }
    ctx.globalAlpha = 1;
  }

  return canvas;
}

export function getMaterialPreviewUrl(item: MaterialItem): string {
  const cached = patternCache.get(item.id);
  if (cached) return cached;
  const tile = renderMaterialTile(item, 128);
  const url = tile.toDataURL('image/png');
  patternCache.set(item.id, url);
  return url;
}
