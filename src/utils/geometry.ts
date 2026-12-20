import type {
  FadeConfig,
  RulerConfig,
  ShapeToolId,
  StabilizerConfig,
  StrokePoint,
} from '../types/studio';
import { clamp } from './color';

export interface Point2D {
  x: number;
  y: number;
}

export function distance(a: Point2D, b: Point2D): number {
  return Math.hypot(b.x - a.x, b.y - a.y);
}

export function lerp(a: number, b: number, t: number): number {
  return a + (b - a) * t;
}

/**
 * Real-time moving stabilizer smoothing for pointer input.
 */
export function smoothPointRealTime(
  prev: StrokePoint,
  next: StrokePoint,
  config: StabilizerConfig,
): StrokePoint {
  const strength = clamp(config.constant, 0, 100) / 100;
  if (strength <= 0) return next;

  const dist = distance(prev, next);
  const fastBoost = clamp(config.fastStrokes, 0, 100) / 100;
  // When user moves rapidly and fastStrokes is enabled, gently reduce lag
  const speedFactor = fastBoost > 0 ? clamp(1 - (dist / 80) * fastBoost * 0.65, 0.25, 1) : 1;
  const effectiveLag = config.legacy ? strength * 0.92 : strength * 0.85 * speedFactor;
  const alpha = clamp(1 - effectiveLag, 0.08, 1);

  return {
    x: lerp(prev.x, next.x, alpha),
    y: lerp(prev.y, next.y, alpha),
    pressure: lerp(prev.pressure, next.pressure, clamp(alpha + 0.15, 0.2, 1)),
    time: next.time,
  };
}

/**
 * Post-stroke smoothing pass ("After" mode) using iterative Chaikin / Laplacian blending.
 */
export function smoothPointsAfter(points: StrokePoint[], strengthPercent: number): StrokePoint[] {
  if (points.length < 3 || strengthPercent <= 0) return points;
  const passes = Math.max(1, Math.round(clamp(strengthPercent, 0, 100) / 25));
  const weight = clamp(strengthPercent, 0, 100) / 100;

  let current = points.map((p) => ({ ...p }));
  for (let pass = 0; pass < passes; pass++) {
    const next: StrokePoint[] = [current[0]];
    for (let i = 1; i < current.length - 1; i++) {
      const p0 = current[i - 1];
      const p1 = current[i];
      const p2 = current[i + 1];
      const avgX = (p0.x + p1.x * 2 + p2.x) / 4;
      const avgY = (p0.y + p1.y * 2 + p2.y) / 4;
      const avgP = (p0.pressure + p1.pressure * 2 + p2.pressure) / 4;
      next.push({
        x: lerp(p1.x, avgX, weight),
        y: lerp(p1.y, avgY, weight),
        pressure: lerp(p1.pressure, avgP, weight * 0.6),
        time: p1.time,
      });
    }
    next.push(current[current.length - 1]);
    current = next;
  }
  return current;
}

/**
 * Computes brush width/opacity taper multiplier along normalized stroke progress t (0..1).
 */
export function computeFadeMultiplier(t: number, fade: FadeConfig): number {
  if (!fade.forceFade) return 1;
  const start = clamp(fade.startLength, 0, 100) / 100 * 0.45;
  const end = clamp(fade.endLength, 0, 100) / 100 * 0.45;

  let mult = 1;
  if (start > 0.001 && t < start) {
    const u = clamp(t / start, 0, 1);
    mult = fade.shape === 'rounded' ? Math.sin((u * Math.PI) / 2) : u;
  }
  if (end > 0.001 && t > 1 - end) {
    const u = clamp((1 - t) / end, 0, 1);
    const endMult = fade.shape === 'rounded' ? Math.sin((u * Math.PI) / 2) : u;
    mult = Math.min(mult, endMult);
  }
  return clamp(mult, 0.04, 1);
}

/**
 * Snaps an incoming canvas point to the active drawing ruler (if any).
 */
export function snapPointToRuler(
  point: Point2D,
  startPoint: Point2D,
  ruler: RulerConfig,
  canvasWidth: number,
  canvasHeight: number,
): Point2D {
  if (ruler.type === 'off') return point;

  const cx = ruler.x * canvasWidth;
  const cy = ruler.y * canvasHeight;
  const rad = (ruler.angle * Math.PI) / 180;

  if (ruler.type === 'straight') {
    // Project delta from stroke start onto the ruler direction vector
    const dx = Math.cos(rad);
    const dy = Math.sin(rad);
    const relX = point.x - startPoint.x;
    const relY = point.y - startPoint.y;
    const proj = relX * dx + relY * dy;
    return {
      x: startPoint.x + dx * proj,
      y: startPoint.y + dy * proj,
    };
  }

  if (ruler.type === 'circle') {
    const lockRadius = Math.max(8, distance({ x: cx, y: cy }, startPoint));
    const angle = Math.atan2(point.y - cy, point.x - cx);
    return {
      x: cx + Math.cos(angle) * lockRadius,
      y: cy + Math.sin(angle) * lockRadius,
    };
  }

  if (ruler.type === 'ellipse') {
    const baseMin = Math.min(canvasWidth, canvasHeight);
    const rxBase = Math.max(12, ruler.radiusX * baseMin);
    const ryBase = Math.max(12, ruler.radiusY * baseMin);
    const ratio = ryBase / rxBase;

    const cos = Math.cos(-rad);
    const sin = Math.sin(-rad);
    const sx = (startPoint.x - cx) * cos - (startPoint.y - cy) * sin;
    const sy = (startPoint.x - cx) * sin + (startPoint.y - cy) * cos;
    const normR = Math.max(8, Math.hypot(sx, sy / ratio));

    const px = (point.x - cx) * cos - (point.y - cy) * sin;
    const py = (point.x - cx) * sin + (point.y - cy) * cos;
    const theta = Math.atan2(py / ratio, px);

    const ex = Math.cos(theta) * normR;
    const ey = Math.sin(theta) * normR * ratio;

    const cosBack = Math.cos(rad);
    const sinBack = Math.sin(rad);
    return {
      x: cx + ex * cosBack - ey * sinBack,
      y: cy + ex * sinBack + ey * cosBack,
    };
  }

  if (ruler.type === 'radial') {
    // Snap along ray from ruler center through stroke start
    const rayAngle = Math.atan2(startPoint.y - cy, startPoint.x - cx);
    const dx = Math.cos(rayAngle);
    const dy = Math.sin(rayAngle);
    const proj = (point.x - cx) * dx + (point.y - cy) * dy;
    return {
      x: cx + dx * proj,
      y: cy + dy * proj,
    };
  }

  return point;
}

/**
 * Generates mirrored / rotated symmetry stroke points from a single input point.
 */
export function getSymmetryPoints(
  point: Point2D,
  ruler: RulerConfig,
  canvasWidth: number,
  canvasHeight: number,
): Point2D[] {
  const cx = ruler.x * canvasWidth;
  const cy = ruler.y * canvasHeight;

  if (ruler.symmetry === 'mirror-v') {
    return [point, { x: cx * 2 - point.x, y: point.y }];
  }

  if (ruler.symmetry === 'mirror-quad') {
    return [
      point,
      { x: cx * 2 - point.x, y: point.y },
      { x: point.x, y: cy * 2 - point.y },
      { x: cx * 2 - point.x, y: cy * 2 - point.y },
    ];
  }

  if (ruler.symmetry === 'kaleidoscope') {
    const count = clamp(Math.round(ruler.divisions), 3, 16);
    const dx = point.x - cx;
    const dy = point.y - cy;
    const out: Point2D[] = [];
    for (let i = 0; i < count; i++) {
      const a = (i * Math.PI * 2) / count;
      const cos = Math.cos(a);
      const sin = Math.sin(a);
      out.push({
        x: cx + dx * cos - dy * sin,
        y: cy + dx * sin + dy * cos,
      });
    }
    return out;
  }

  return [point];
}

export interface DetectedShape {
  kind: Exclude<ShapeToolId, 'off'>;
  start: Point2D;
  end: Point2D;
  points?: Point2D[];
}

/**
 * Simple, deterministic Smart Shape recognizer for rough freehand lines, circles,
 * ellipses, rectangles, and triangles.
 */
export function detectSmartShape(
  rawPoints: Point2D[],
  tolerancePercent = 55,
): DetectedShape | null {
  if (rawPoints.length < 6) return null;

  const first = rawPoints[0];
  const last = rawPoints[rawPoints.length - 1];

  let minX = Infinity;
  let maxX = -Infinity;
  let minY = Infinity;
  let maxY = -Infinity;
  let pathLength = 0;

  for (let i = 0; i < rawPoints.length; i++) {
    const p = rawPoints[i];
    if (p.x < minX) minX = p.x;
    if (p.x > maxX) maxX = p.x;
    if (p.y < minY) minY = p.y;
    if (p.y > maxY) maxY = p.y;
    if (i > 0) pathLength += distance(rawPoints[i - 1], p);
  }

  const width = maxX - minX;
  const height = maxY - minY;
  const diag = Math.hypot(width, height);
  if (diag < 20 || pathLength < 20) return null;

  const tol = clamp(tolerancePercent, 10, 100) / 100;
  const direct = distance(first, last);

  // 1) Straight line check
  if (direct / pathLength > lerp(0.95, 0.84, tol)) {
    return { kind: 'line', start: first, end: last };
  }

  // Closed shape threshold
  const closedThreshold = lerp(0.18, 0.42, tol) * diag;
  if (direct > closedThreshold) return null;

  // Center & radial variance for circle/oval detection
  const cx = (minX + maxX) / 2;
  const cy = (minY + maxY) / 2;
  const rx = Math.max(1, width / 2);
  const ry = Math.max(1, height / 2);

  let radialErr = 0;
  for (const p of rawPoints) {
    const nx = (p.x - cx) / rx;
    const ny = (p.y - cy) / ry;
    radialErr += Math.abs(Math.hypot(nx, ny) - 1);
  }
  radialErr /= rawPoints.length;

  // Box edge distance score for rectangle detection
  let boxErr = 0;
  for (const p of rawPoints) {
    const dLeft = Math.abs(p.x - minX);
    const dRight = Math.abs(p.x - maxX);
    const dTop = Math.abs(p.y - minY);
    const dBottom = Math.abs(p.y - maxY);
    boxErr += Math.min(dLeft, dRight, dTop, dBottom);
  }
  boxErr = boxErr / rawPoints.length / Math.max(1, Math.min(rx, ry));

  if (radialErr < boxErr && radialErr < lerp(0.16, 0.30, tol)) {
    const aspect = width / Math.max(1, height);
    if (aspect > 0.78 && aspect < 1.28) {
      const r = (rx + ry) / 2;
      return {
        kind: 'circle',
        start: { x: cx - r, y: cy - r },
        end: { x: cx + r, y: cy + r },
      };
    }
    return {
      kind: 'oval',
      start: { x: minX, y: minY },
      end: { x: maxX, y: maxY },
    };
  }

  if (boxErr < lerp(0.18, 0.36, tol)) {
    return {
      kind: 'rect',
      start: { x: minX, y: minY },
      end: { x: maxX, y: maxY },
    };
  }

  return null;
}

export function formatRelativeTime(timestamp: number): string {
  const diffMs = Date.now() - timestamp;
  const mins = Math.floor(diffMs / 60000);
  if (mins < 1) return 'Just now';
  if (mins < 60) return `${mins}m ago`;
  const hours = Math.floor(mins / 60);
  if (hours < 24) return `${hours}h ago`;
  const days = Math.floor(hours / 24);
  if (days < 7) return `${days}d ago`;
  return new Date(timestamp).toLocaleDateString(undefined, {
    month: 'short',
    day: 'numeric',
  });
}

export function uid(prefix = 'id'): string {
  return `${prefix}_${Math.random().toString(36).slice(2, 9)}_${Date.now().toString(36)}`;
}
