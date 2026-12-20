import test from 'node:test';
import assert from 'node:assert/strict';
import { hexToRgb, hsbToRgb, normalizeHex, rgbToHex, rgbToHsb } from './color';
import {
  computeFadeMultiplier,
  detectSmartShape,
  getSymmetryPoints,
  smoothPointRealTime,
  smoothPointsAfter,
  snapPointToRuler,
} from './geometry';
import { DEFAULT_FADE, DEFAULT_RULER, DEFAULT_STABILIZER } from './presets';

test('color hex/rgb/hsb round trips accurately', () => {
  assert.equal(normalizeHex('abc'), '#AABBCC');
  assert.deepEqual(hexToRgb('#2554D9'), { r: 37, g: 84, b: 217 });
  assert.equal(rgbToHex({ r: 37, g: 84, b: 217 }), '#2554D9');

  const hsb = rgbToHsb({ r: 255, g: 0, b: 0 });
  assert.equal(hsb.h, 0);
  assert.equal(hsb.s, 100);
  assert.equal(hsb.b, 100);

  const back = hsbToRgb({ h: 120, s: 100, b: 100 });
  assert.deepEqual(back, { r: 0, g: 255, b: 0 });
});

test('stabilizer real-time smoothing lags toward target point', () => {
  const prev = { x: 0, y: 0, pressure: 0.5, time: 0 };
  const next = { x: 100, y: 50, pressure: 1, time: 16 };
  const smoothed = smoothPointRealTime(prev, next, {
    ...DEFAULT_STABILIZER,
    constant: 60,
  });
  assert.ok(smoothed.x > 0 && smoothed.x < 100);
  assert.ok(smoothed.y > 0 && smoothed.y < 50);
});

test('stabilizer post-stroke smoothing reduces zigzag variance', () => {
  const noisy = [
    { x: 0, y: 0, pressure: 0.5, time: 0 },
    { x: 25, y: 40, pressure: 0.5, time: 10 },
    { x: 50, y: -30, pressure: 0.5, time: 20 },
    { x: 75, y: 35, pressure: 0.5, time: 30 },
    { x: 100, y: 0, pressure: 0.5, time: 40 },
  ];
  const smoothed = smoothPointsAfter(noisy, 80);
  assert.equal(smoothed.length, noisy.length);
  assert.ok(Math.abs(smoothed[1].y) < Math.abs(noisy[1].y));
  assert.ok(Math.abs(smoothed[2].y) < Math.abs(noisy[2].y));
});

test('fade multiplier tapers start and end when enabled', () => {
  assert.equal(computeFadeMultiplier(0, DEFAULT_FADE), 1);
  const fadeOn = { ...DEFAULT_FADE, forceFade: true, startLength: 50, endLength: 50 };
  assert.ok(computeFadeMultiplier(0.02, fadeOn) < 0.35);
  assert.equal(computeFadeMultiplier(0.5, fadeOn), 1);
  assert.ok(computeFadeMultiplier(0.98, fadeOn) < 0.35);
});

test('straight ruler snaps points along angle', () => {
  const ruler = { ...DEFAULT_RULER, type: 'straight' as const, angle: 0 };
  const snapped = snapPointToRuler({ x: 220, y: 185 }, { x: 100, y: 100 }, ruler, 1000, 1000);
  assert.equal(Math.round(snapped.x), 220);
  assert.equal(Math.round(snapped.y), 100);
});

test('symmetry mirror-v and kaleidoscope generate correct point counts', () => {
  const v = getSymmetryPoints({ x: 300, y: 200 }, { ...DEFAULT_RULER, symmetry: 'mirror-v', x: 0.5 }, 1000, 1000);
  assert.equal(v.length, 2);
  assert.equal(v[1].x, 700);
  assert.equal(v[1].y, 200);

  const quad = getSymmetryPoints({ x: 200, y: 300 }, { ...DEFAULT_RULER, symmetry: 'mirror-quad', x: 0.5, y: 0.5 }, 1000, 1000);
  assert.equal(quad.length, 4);

  const k = getSymmetryPoints({ x: 600, y: 500 }, { ...DEFAULT_RULER, symmetry: 'kaleidoscope', divisions: 6 }, 1000, 1000);
  assert.equal(k.length, 6);
});

test('smart shape recognizes rough line and rough circle', () => {
  const linePts = Array.from({ length: 12 }, (_, i) => ({
    x: 10 + i * 20,
    y: 50 + (i % 2 === 0 ? 1 : -1),
  }));
  assert.equal(detectSmartShape(linePts)?.kind, 'line');

  const circlePts = Array.from({ length: 32 }, (_, i) => {
    const a = (i / 31) * Math.PI * 2;
    return {
      x: 200 + Math.cos(a) * (80 + (i % 2 === 0 ? 2 : -2)),
      y: 200 + Math.sin(a) * (80 + (i % 3 === 0 ? 2 : -2)),
    };
  });
  assert.equal(detectSmartShape(circlePts)?.kind, 'circle');
});
