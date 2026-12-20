import type { BrushPreset, FilterSettings } from '../types/studio';
import { clamp, hexToRgb, rgbaString } from './color';

/**
 * Draws a live wavy stroke preview for the Brush Library panel onto a canvas.
 */
export function renderBrushPreviewCanvas(
  canvas: HTMLCanvasElement,
  brush: BrushPreset,
  color = '#181C24',
  sizeOverride?: number,
): void {
  const ctx = canvas.getContext('2d');
  if (!ctx) return;
  const w = canvas.width;
  const h = canvas.height;
  ctx.clearRect(0, 0, w, h);

  const previewSize = clamp(sizeOverride ?? brush.defaultSize, 2, Math.min(h * 0.62, 34));
  const steps = 72;
  const padX = 16;
  const spanX = w - padX * 2;
  const midY = h / 2;
  const amp = h * 0.24;

  let prevX = padX;
  let prevY = midY;

  for (let i = 0; i <= steps; i++) {
    const t = i / steps;
    const x = padX + spanX * t;
    const y = midY - Math.sin(t * Math.PI * 2) * amp;

    // Simulate taper
    let taper = 1;
    if (brush.taperStart > 0 && t < 0.25) {
      taper = Math.min(taper, Math.sin(((t / 0.25) * Math.PI) / 2) * (1 - (1 - brush.taperStart) * 0.15) + (1 - brush.taperStart) * 0.2);
    }
    if (brush.taperEnd > 0 && t > 0.75) {
      taper = Math.min(taper, Math.sin((((1 - t) / 0.25) * Math.PI) / 2) + (1 - brush.taperEnd) * 0.2);
    }
    const r = Math.max(0.8, (previewSize * clamp(taper, 0.15, 1)) / 2);

    if (i > 0 && brush.tip === 'dot-screen') {
      if (i % 4 !== 0) continue;
    }
    if (i > 0 && brush.tip === 'star') {
      if (i % 6 !== 0) continue;
    }

    drawBrushDab(ctx, x, y, r * 2, color, brush.opacity * Math.min(1, brush.flow + 0.25), brush, i * 13.7);
    if (i > 0 && brush.tip !== 'dot-screen' && brush.tip !== 'star' && brush.tip !== 'spray') {
      const mx = (prevX + x) / 2;
      const my = (prevY + y) / 2;
      drawBrushDab(ctx, mx, my, r * 2, color, brush.opacity * Math.min(1, brush.flow + 0.25), brush, i * 19.3);
    }
    prevX = x;
    prevY = y;
  }
}

/**
 * Draws a single textured/shaped brush dab.
 */
export function drawBrushDab(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  diameter: number,
  color: string,
  alpha: number,
  brush: BrushPreset,
  seed = 1,
): void {
  const rand = (n: number) => {
    const s = Math.sin(seed * 12.9898 + n * 78.233) * 43758.5453;
    return s - Math.floor(s);
  };

  const sizeJitter = brush.jitterSize > 0 ? 1 - rand(1) * brush.jitterSize * 0.6 : 1;
  const opJitter = brush.jitterOpacity > 0 ? 1 - rand(2) * brush.jitterOpacity * 0.6 : 1;
  const d = Math.max(1, diameter * sizeJitter);
  const r = d / 2;
  const ox = brush.jitterPosition > 0 ? (rand(3) - 0.5) * d * brush.jitterPosition * 2.2 : 0;
  const oy = brush.jitterPosition > 0 ? (rand(4) - 0.5) * d * brush.jitterPosition * 2.2 : 0;
  const cx = x + ox;
  const cy = y + oy;
  const finalAlpha = clamp(alpha * opJitter, 0.01, 1);

  ctx.save();
  ctx.globalAlpha = finalAlpha;

  if (brush.tip === 'spray') {
    const count = clamp(Math.round(d * 0.6), 4, 24);
    ctx.fillStyle = color;
    for (let i = 0; i < count; i++) {
      const a = rand(i * 2 + 10) * Math.PI * 2;
      const dist = Math.sqrt(rand(i * 2 + 11)) * r;
      const dotR = Math.max(0.7, (rand(i * 2 + 12) * 0.12 + 0.04) * d);
      ctx.beginPath();
      ctx.arc(cx + Math.cos(a) * dist, cy + Math.sin(a) * dist, dotR, 0, Math.PI * 2);
      ctx.fill();
    }
    ctx.restore();
    return;
  }

  if (brush.tip === 'star') {
    ctx.translate(cx, cy);
    ctx.rotate(rand(5) * Math.PI);
    ctx.fillStyle = color;
    ctx.beginPath();
    for (let i = 0; i < 10; i++) {
      const a = (i * Math.PI) / 5;
      const rr = i % 2 === 0 ? r : r * 0.42;
      if (i === 0) ctx.moveTo(Math.cos(a) * rr, Math.sin(a) * rr);
      else ctx.lineTo(Math.cos(a) * rr, Math.sin(a) * rr);
    }
    ctx.closePath();
    ctx.fill();
    ctx.restore();
    return;
  }

  if (brush.tip === 'dot-screen') {
    ctx.fillStyle = color;
    ctx.beginPath();
    ctx.arc(cx, cy, Math.max(1.2, r * 0.52), 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
    return;
  }

  if (brush.tip === 'chisel' || brush.tip === 'flat' || brush.tip === 'calligraphy') {
    ctx.translate(cx, cy);
    ctx.rotate(brush.angle);
    ctx.fillStyle = color;
    if (brush.tip === 'chisel') {
      ctx.fillRect(-r, -r * brush.roundness, d, d * brush.roundness * 2);
    } else {
      ctx.beginPath();
      ctx.ellipse(0, 0, r, Math.max(1, r * brush.roundness), 0, 0, Math.PI * 2);
      ctx.fill();
    }
    ctx.restore();
    return;
  }

  if (brush.tip === 'pencil') {
    const speckles = clamp(Math.round(4 + brush.textureStrength * 10), 4, 14);
    ctx.fillStyle = color;
    for (let i = 0; i < speckles; i++) {
      const a = rand(i * 3 + 20) * Math.PI * 2;
      const dist = Math.sqrt(rand(i * 3 + 21)) * r * 0.92;
      const sr = Math.max(0.6, r * (0.28 + rand(i * 3 + 22) * 0.35));
      ctx.globalAlpha = finalAlpha * (0.35 + rand(i * 3 + 23) * 0.55);
      ctx.beginPath();
      ctx.arc(cx + Math.cos(a) * dist, cy + Math.sin(a) * dist, sr, 0, Math.PI * 2);
      ctx.fill();
    }
    ctx.restore();
    return;
  }

  // Standard round (soft or hard)
  if (brush.hardness >= 0.85) {
    ctx.fillStyle = color;
    ctx.beginPath();
    ctx.arc(cx, cy, r, 0, Math.PI * 2);
    ctx.fill();
  } else {
    const inner = clamp(brush.hardness, 0.02, 0.82);
    const grad = ctx.createRadialGradient(cx, cy, r * inner * 0.6, cx, cy, r);
    grad.addColorStop(0, rgbaString(color, 1));
    grad.addColorStop(inner, rgbaString(color, 0.72));
    grad.addColorStop(1, rgbaString(color, 0));
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.arc(cx, cy, r, 0, Math.PI * 2);
    ctx.fill();
  }

  ctx.restore();
}

/**
 * Scanline flood-fill for Bucket tool (respecting optional selection mask).
 */
export function floodFillLayer(
  ctx: CanvasRenderingContext2D,
  startX: number,
  startY: number,
  fillHex: string,
  fillAlpha: number,
  tolerance = 32,
  selectionMask?: Uint8Array | null,
): void {
  const w = ctx.canvas.width;
  const h = ctx.canvas.height;
  const sx = Math.floor(startX);
  const sy = Math.floor(startY);
  if (sx < 0 || sy < 0 || sx >= w || sy >= h) return;

  const img = ctx.getImageData(0, 0, w, h);
  const data = img.data;
  const startIdx = (sy * w + sx) * 4;

  const tr = data[startIdx];
  const tg = data[startIdx + 1];
  const tb = data[startIdx + 2];
  const ta = data[startIdx + 3];

  const fc = hexToRgb(fillHex);
  const fa = Math.round(clamp(fillAlpha, 0, 1) * 255);

  if (
    Math.abs(tr - fc.r) < 2 &&
    Math.abs(tg - fc.g) < 2 &&
    Math.abs(tb - fc.b) < 2 &&
    Math.abs(ta - fa) < 2
  ) {
    return;
  }

  const visited = new Uint8Array(w * h);
  const tolSq = tolerance * tolerance * 3.2;

  const matches = (idx: number): boolean => {
    const pIdx = idx * 4;
    if (selectionMask && selectionMask[idx] === 0) return false;
    const dr = data[pIdx] - tr;
    const dg = data[pIdx + 1] - tg;
    const db = data[pIdx + 2] - tb;
    const da = data[pIdx + 3] - ta;
    return dr * dr + dg * dg + db * db + da * da <= tolSq;
  };

  const stack: number[] = [sy * w + sx];
  while (stack.length > 0) {
    const pos = stack.pop()!;
    if (visited[pos] || !matches(pos)) continue;

    const y = Math.floor(pos / w);
    let left = pos % w;
    let right = left;

    while (left > 0 && !visited[y * w + left - 1] && matches(y * w + left - 1)) {
      left--;
    }
    while (right < w - 1 && !visited[y * w + right + 1] && matches(y * w + right + 1)) {
      right++;
    }

    for (let x = left; x <= right; x++) {
      const idx = y * w + x;
      visited[idx] = 1;
      const p = idx * 4;
      data[p] = fc.r;
      data[p + 1] = fc.g;
      data[p + 2] = fc.b;
      data[p + 3] = fa;

      if (y > 0) {
        const up = (y - 1) * w + x;
        if (!visited[up] && matches(up)) stack.push(up);
      }
      if (y < h - 1) {
        const down = (y + 1) * w + x;
        if (!visited[down] && matches(down)) stack.push(down);
      }
    }
  }

  ctx.putImageData(img, 0, 0);
}

/**
 * Flood-select contiguous region for Magic Wand tool.
 */
export function magicWandSelect(
  imageData: ImageData,
  startX: number,
  startY: number,
  tolerance = 36,
): Uint8Array {
  const { width: w, height: h, data } = imageData;
  const mask = new Uint8Array(w * h);
  const sx = Math.floor(startX);
  const sy = Math.floor(startY);
  if (sx < 0 || sy < 0 || sx >= w || sy >= h) return mask;

  const sIdx = (sy * w + sx) * 4;
  const tr = data[sIdx];
  const tg = data[sIdx + 1];
  const tb = data[sIdx + 2];
  const ta = data[sIdx + 3];
  const tolSq = tolerance * tolerance * 3.4;

  const stack: number[] = [sy * w + sx];
  while (stack.length > 0) {
    const pos = stack.pop()!;
    if (mask[pos]) continue;
    const p = pos * 4;
    const dr = data[p] - tr;
    const dg = data[p + 1] - tg;
    const db = data[p + 2] - tb;
    const da = data[p + 3] - ta;
    if (dr * dr + dg * dg + db * db + da * da > tolSq) continue;

    mask[pos] = 1;
    const x = pos % w;
    const y = Math.floor(pos / w);
    if (x > 0) stack.push(pos - 1);
    if (x < w - 1) stack.push(pos + 1);
    if (y > 0) stack.push(pos - w);
    if (y < h - 1) stack.push(pos + w);
  }
  return mask;
}

export function selectByOpacity(imageData: ImageData): Uint8Array {
  const { width: w, height: h, data } = imageData;
  const mask = new Uint8Array(w * h);
  for (let i = 0; i < w * h; i++) {
    if (data[i * 4 + 3] > 16) mask[i] = 1;
  }
  return mask;
}

export function selectByColorRange(
  imageData: ImageData,
  targetHex: string,
  tolerance = 52,
): Uint8Array {
  const { width: w, height: h, data } = imageData;
  const mask = new Uint8Array(w * h);
  const { r: tr, g: tg, b: tb } = hexToRgb(targetHex);
  const tolSq = tolerance * tolerance * 3;
  for (let i = 0; i < w * h; i++) {
    const p = i * 4;
    if (data[p + 3] < 20) continue;
    const dr = data[p] - tr;
    const dg = data[p + 1] - tg;
    const db = data[p + 2] - tb;
    if (dr * dr + dg * dg + db * db <= tolSq) mask[i] = 1;
  }
  return mask;
}

export function invertSelectionMask(mask: Uint8Array): Uint8Array {
  const out = new Uint8Array(mask.length);
  for (let i = 0; i < mask.length; i++) {
    out[i] = mask[i] ? 0 : 1;
  }
  return out;
}

export function expandOrContractMask(
  mask: Uint8Array,
  width: number,
  height: number,
  deltaPx: number,
): Uint8Array {
  if (deltaPx === 0) return mask;
  let curr = mask;
  const steps = Math.min(8, Math.abs(deltaPx));
  const expand = deltaPx > 0;

  for (let s = 0; s < steps; s++) {
    const next = new Uint8Array(curr.length);
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        const i = y * width + x;
        const n =
          (x > 0 && curr[i - 1]) ||
          (x < width - 1 && curr[i + 1]) ||
          (y > 0 && curr[i - width]) ||
          (y < height - 1 && curr[i + width]);
        const c =
          (x === 0 || curr[i - 1]) &&
          (x === width - 1 || curr[i + 1]) &&
          (y === 0 || curr[i - width]) &&
          (y === height - 1 || curr[i + width]);
        next[i] = expand ? (curr[i] || n ? 1 : 0) : curr[i] && c ? 1 : 0;
      }
    }
    curr = next;
  }
  return curr;
}

export function maskHasPixels(mask: Uint8Array | null): boolean {
  if (!mask) return false;
  for (let i = 0; i < mask.length; i++) {
    if (mask[i]) return true;
  }
  return false;
}

/**
 * Applies pixel filters to a source canvas and writes output into target canvas.
 */
export function applyFiltersToCanvas(
  source: HTMLCanvasElement,
  target: HTMLCanvasElement,
  filters: FilterSettings,
): void {
  const w = source.width;
  const h = source.height;
  if (target.width !== w) target.width = w;
  if (target.height !== h) target.height = h;
  const tctx = target.getContext('2d');
  if (!tctx) return;

  tctx.clearRect(0, 0, w, h);

  // Use native Canvas2D filter pipeline for speed on blur/brightness/contrast/hue/saturate/grayscale/invert
  const parts: string[] = [];
  if (filters.brightness !== 0) parts.push(`brightness(${100 + filters.brightness}%)`);
  if (filters.contrast !== 0) parts.push(`contrast(${100 + filters.contrast}%)`);
  if (filters.hue !== 0) parts.push(`hue-rotate(${filters.hue}deg)`);
  if (filters.saturation !== 0) parts.push(`saturate(${100 + filters.saturation}%)`);
  if (filters.grayscale) parts.push('grayscale(100%)');
  if (filters.invert) parts.push('invert(100%)');
  if (filters.blur > 0) parts.push(`blur(${filters.blur}px)`);

  tctx.save();
  tctx.filter = parts.length > 0 ? parts.join(' ') : 'none';

  if (filters.pixelate > 1) {
    const px = Math.max(2, Math.round(filters.pixelate));
    const sw = Math.max(1, Math.floor(w / px));
    const sh = Math.max(1, Math.floor(h / px));
    const tmp = document.createElement('canvas');
    tmp.width = sw;
    tmp.height = sh;
    const tmpCtx = tmp.getContext('2d');
    if (tmpCtx) {
      tmpCtx.drawImage(source, 0, 0, sw, sh);
      tctx.imageSmoothingEnabled = false;
      tctx.drawImage(tmp, 0, 0, w, h);
    }
  } else {
    tctx.drawImage(source, 0, 0);
  }
  tctx.restore();

  // Optional pixel-level effects: posterize, sharpen, noise
  if (filters.posterize >= 2 || filters.noise > 0 || filters.sharpen > 0) {
    const img = tctx.getImageData(0, 0, w, h);
    const data = img.data;

    if (filters.posterize >= 2) {
      const levels = clamp(Math.round(filters.posterize), 2, 16);
      const step = 255 / (levels - 1);
      for (let i = 0; i < data.length; i += 4) {
        if (data[i + 3] === 0) continue;
        data[i] = Math.round(Math.round(data[i] / step) * step);
        data[i + 1] = Math.round(Math.round(data[i + 1] / step) * step);
        data[i + 2] = Math.round(Math.round(data[i + 2] / step) * step);
      }
    }

    if (filters.sharpen > 0) {
      const copy = new Uint8ClampedArray(data);
      const k = (filters.sharpen / 100) * 0.85;
      for (let y = 1; y < h - 1; y++) {
        for (let x = 1; x < w - 1; x++) {
          const idx = (y * w + x) * 4;
          if (copy[idx + 3] === 0) continue;
          for (let c = 0; c < 3; c++) {
            const center = copy[idx + c] * (1 + 4 * k);
            const sides =
              (copy[idx - 4 + c] +
                copy[idx + 4 + c] +
                copy[idx - w * 4 + c] +
                copy[idx + w * 4 + c]) *
              k;
            data[idx + c] = clamp(center - sides, 0, 255);
          }
        }
      }
    }

    if (filters.noise > 0) {
      const amt = (filters.noise / 100) * 65;
      for (let i = 0; i < data.length; i += 4) {
        if (data[i + 3] === 0) continue;
        const n = (Math.random() - 0.5) * 2 * amt;
        data[i] = clamp(data[i] + n, 0, 255);
        data[i + 1] = clamp(data[i + 1] + n, 0, 255);
        data[i + 2] = clamp(data[i + 2] + n, 0, 255);
      }
    }

    tctx.putImageData(img, 0, 0);
  }

  // Vignette overlay
  if (filters.vignette > 0) {
    tctx.save();
    tctx.globalCompositeOperation = 'source-atop';
    const r = Math.hypot(w, h) * 0.55;
    const grad = tctx.createRadialGradient(w / 2, h / 2, r * 0.35, w / 2, h / 2, r);
    grad.addColorStop(0, 'rgba(0,0,0,0)');
    grad.addColorStop(1, `rgba(0,0,0,${clamp((filters.vignette / 100) * 0.85, 0, 0.9)})`);
    tctx.fillStyle = grad;
    tctx.fillRect(0, 0, w, h);
    tctx.restore();
  }
}

export function invertCanvasColors(ctx: CanvasRenderingContext2D): void {
  const img = ctx.getImageData(0, 0, ctx.canvas.width, ctx.canvas.height);
  const d = img.data;
  for (let i = 0; i < d.length; i += 4) {
    if (d[i + 3] === 0) continue;
    d[i] = 255 - d[i];
    d[i + 1] = 255 - d[i + 1];
    d[i + 2] = 255 - d[i + 2];
  }
  ctx.putImageData(img, 0, 0);
}
