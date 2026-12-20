import type {
  BrushPreset,
  LayerRecord,
  ProjectFolder,
  ProjectMeta,
  StoredProjectData,
} from '../types/studio';
import { uid } from './geometry';

const DB_NAME = 'canvascraft_studio_v1';
const DB_VERSION = 1;

const STORE_PROJECTS = 'projects';
const STORE_PROJECT_DATA = 'project_data';
const STORE_FOLDERS = 'folders';
const STORE_KV = 'kv';

function openDb(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, DB_VERSION);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains(STORE_PROJECTS)) {
        db.createObjectStore(STORE_PROJECTS, { keyPath: 'id' });
      }
      if (!db.objectStoreNames.contains(STORE_PROJECT_DATA)) {
        db.createObjectStore(STORE_PROJECT_DATA, { keyPath: 'projectId' });
      }
      if (!db.objectStoreNames.contains(STORE_FOLDERS)) {
        db.createObjectStore(STORE_FOLDERS, { keyPath: 'id' });
      }
      if (!db.objectStoreNames.contains(STORE_KV)) {
        db.createObjectStore(STORE_KV);
      }
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}

async function idbGetAll<T>(storeName: string): Promise<T[]> {
  const db = await openDb();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(storeName, 'readonly');
    const req = tx.objectStore(storeName).getAll();
    req.onsuccess = () => resolve(req.result as T[]);
    req.onerror = () => reject(req.error);
  });
}

async function idbGet<T>(storeName: string, key: string): Promise<T | undefined> {
  const db = await openDb();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(storeName, 'readonly');
    const req = tx.objectStore(storeName).get(key);
    req.onsuccess = () => resolve(req.result as T | undefined);
    req.onerror = () => reject(req.error);
  });
}

async function idbPut<T>(storeName: string, value: T, key?: string): Promise<void> {
  const db = await openDb();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(storeName, 'readwrite');
    const req = key !== undefined ? tx.objectStore(storeName).put(value, key) : tx.objectStore(storeName).put(value);
    req.onsuccess = () => resolve();
    req.onerror = () => reject(req.error);
  });
}

async function idbDelete(storeName: string, key: string): Promise<void> {
  const db = await openDb();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(storeName, 'readwrite');
    const req = tx.objectStore(storeName).delete(key);
    req.onsuccess = () => resolve();
    req.onerror = () => reject(req.error);
  });
}

export async function listProjects(): Promise<ProjectMeta[]> {
  const items = await idbGetAll<ProjectMeta>(STORE_PROJECTS);
  return items.sort((a, b) => b.updatedAt - a.updatedAt);
}

export async function saveProject(meta: ProjectMeta, layers?: LayerRecord[]): Promise<void> {
  await idbPut(STORE_PROJECTS, meta);
  if (layers) {
    await idbPut<StoredProjectData>(STORE_PROJECT_DATA, {
      projectId: meta.id,
      layers,
    });
  }
}

export async function loadProjectLayers(projectId: string): Promise<LayerRecord[]> {
  const stored = await idbGet<StoredProjectData>(STORE_PROJECT_DATA, projectId);
  return stored?.layers ?? [];
}

export async function deleteProject(projectId: string): Promise<void> {
  await idbDelete(STORE_PROJECTS, projectId);
  await idbDelete(STORE_PROJECT_DATA, projectId);
}

export async function listFolders(): Promise<ProjectFolder[]> {
  const items = await idbGetAll<ProjectFolder>(STORE_FOLDERS);
  return items.sort((a, b) => a.createdAt - b.createdAt);
}

export async function saveFolder(folder: ProjectFolder): Promise<void> {
  await idbPut(STORE_FOLDERS, folder);
}

export async function deleteFolder(folderId: string): Promise<void> {
  await idbDelete(STORE_FOLDERS, folderId);
}

export async function getKv<T>(key: string, fallback: T): Promise<T> {
  try {
    const val = await idbGet<T>(STORE_KV, key);
    return val === undefined ? fallback : val;
  } catch {
    return fallback;
  }
}

export async function setKv<T>(key: string, value: T): Promise<void> {
  try {
    await idbPut(STORE_KV, value, key);
  } catch {
    // Ignore transient storage errors
  }
}

export async function loadCustomBrushes(): Promise<BrushPreset[]> {
  return getKv<BrushPreset[]>('custom_brushes', []);
}

export async function saveCustomBrushes(brushes: BrushPreset[]): Promise<void> {
  await setKv('custom_brushes', brushes);
}

/**
 * Generates crisp artistic starter illustrations on Canvas2D so the Gallery
 * feels immediately inspiring with zero external image dependencies.
 */
function createSeedArtwork1(): { layers: LayerRecord[]; thumbnailUrl: string } {
  const w = 1000;
  const h = 1000;

  // Sky layer
  const sky = document.createElement('canvas');
  sky.width = w;
  sky.height = h;
  const sctx = sky.getContext('2d')!;
  const grad = sctx.createLinearGradient(0, 0, 0, h);
  grad.addColorStop(0, '#1C2E52');
  grad.addColorStop(0.45, '#4A6FA5');
  grad.addColorStop(0.75, '#D48C70');
  grad.addColorStop(1, '#F2C18D');
  sctx.fillStyle = grad;
  sctx.fillRect(0, 0, w, h);

  // Sun disk
  sctx.fillStyle = '#FFF5D6';
  sctx.beginPath();
  sctx.arc(640, 420, 96, 0, Math.PI * 2);
  sctx.fill();

  // Mountain layer
  const mtn = document.createElement('canvas');
  mtn.width = w;
  mtn.height = h;
  const mctx = mtn.getContext('2d')!;
  mctx.fillStyle = '#33486B';
  mctx.beginPath();
  mctx.moveTo(0, 650);
  mctx.lineTo(180, 490);
  mctx.lineTo(390, 590);
  mctx.lineTo(590, 440);
  mctx.lineTo(820, 570);
  mctx.lineTo(1000, 480);
  mctx.lineTo(1000, 1000);
  mctx.lineTo(0, 1000);
  mctx.closePath();
  mctx.fill();

  // Foreground hills
  const fg = document.createElement('canvas');
  fg.width = w;
  fg.height = h;
  const fctx = fg.getContext('2d')!;
  fctx.fillStyle = '#1B2840';
  fctx.beginPath();
  fctx.moveTo(0, 720);
  fctx.quadraticCurveTo(260, 640, 520, 740);
  fctx.quadraticCurveTo(780, 820, 1000, 690);
  fctx.lineTo(1000, 1000);
  fctx.lineTo(0, 1000);
  fctx.closePath();
  fctx.fill();

  // Subtle birds
  fctx.strokeStyle = '#1B2840';
  fctx.lineWidth = 4;
  fctx.lineCap = 'round';
  const birds = [
    [280, 320, 18],
    [340, 290, 14],
    [380, 330, 11],
  ];
  for (const [bx, by, br] of birds) {
    fctx.beginPath();
    fctx.moveTo(bx - br, by);
    fctx.quadraticCurveTo(bx - br * 0.4, by - br * 0.55, bx, by);
    fctx.quadraticCurveTo(bx + br * 0.4, by - br * 0.55, bx + br, by);
    fctx.stroke();
  }

  // Thumbnail
  const thumb = document.createElement('canvas');
  thumb.width = 360;
  thumb.height = 360;
  const tctx = thumb.getContext('2d')!;
  tctx.drawImage(sky, 0, 0, 360, 360);
  tctx.drawImage(mtn, 0, 0, 360, 360);
  tctx.drawImage(fg, 0, 0, 360, 360);

  return {
    layers: [
      {
        id: uid('lyr'),
        name: 'Sunset Sky',
        visible: true,
        opacity: 100,
        blendMode: 'normal',
        alphaLock: false,
        clippingMask: false,
        dataUrl: sky.toDataURL('image/png'),
      },
      {
        id: uid('lyr'),
        name: 'Distant Peaks',
        visible: true,
        opacity: 100,
        blendMode: 'normal',
        alphaLock: false,
        clippingMask: false,
        dataUrl: mtn.toDataURL('image/png'),
      },
      {
        id: uid('lyr'),
        name: 'Ridge & Birds',
        visible: true,
        opacity: 100,
        blendMode: 'normal',
        alphaLock: false,
        clippingMask: false,
        dataUrl: fg.toDataURL('image/png'),
      },
    ],
    thumbnailUrl: thumb.toDataURL('image/png'),
  };
}

function createSeedArtwork2(): { layers: LayerRecord[]; thumbnailUrl: string } {
  const w = 900;
  const h = 1200;

  const base = document.createElement('canvas');
  base.width = w;
  base.height = h;
  const bctx = base.getContext('2d')!;
  bctx.fillStyle = '#F7F3EB';
  bctx.fillRect(0, 0, w, h);

  // Botanical ink composition
  const ink = document.createElement('canvas');
  ink.width = w;
  ink.height = h;
  const ictx = ink.getContext('2d')!;

  // Soft accent circle
  ictx.fillStyle = '#D7E2D5';
  ictx.beginPath();
  ictx.arc(450, 520, 250, 0, Math.PI * 2);
  ictx.fill();

  ictx.strokeStyle = '#1E2A26';
  ictx.lineWidth = 7;
  ictx.lineCap = 'round';
  ictx.beginPath();
  ictx.moveTo(450, 1020);
  ictx.bezierCurveTo(420, 780, 490, 580, 455, 220);
  ictx.stroke();

  const leaves = [
    [455, 760, -0.8, 120, 44, '#3A5F4C'],
    [450, 690, 0.75, 110, 42, '#537A64'],
    [460, 570, -0.7, 130, 46, '#2D4F3E'],
    [458, 490, 0.65, 118, 40, '#6F947E'],
    [456, 380, -0.55, 98, 34, '#3A5F4C'],
    [455, 310, 0.5, 86, 30, '#537A64'],
  ] as const;
  for (const [lx, ly, rot, rx, ry, col] of leaves) {
    ictx.save();
    ictx.translate(lx, ly);
    ictx.rotate(rot);
    ictx.fillStyle = col;
    ictx.beginPath();
    ictx.ellipse(rx * 0.75, 0, rx * 0.75, ry, 0, 0, Math.PI * 2);
    ictx.fill();
    ictx.strokeStyle = '#1E2A26';
    ictx.lineWidth = 3;
    ictx.beginPath();
    ictx.moveTo(0, 0);
    ictx.lineTo(rx * 1.35, 0);
    ictx.stroke();
    ictx.restore();
  }

  const thumb = document.createElement('canvas');
  thumb.width = 270;
  thumb.height = 360;
  const tctx = thumb.getContext('2d')!;
  tctx.drawImage(base, 0, 0, 270, 360);
  tctx.drawImage(ink, 0, 0, 270, 360);

  return {
    layers: [
      {
        id: uid('lyr'),
        name: 'Warm Paper',
        visible: true,
        opacity: 100,
        blendMode: 'normal',
        alphaLock: false,
        clippingMask: false,
        dataUrl: base.toDataURL('image/png'),
      },
      {
        id: uid('lyr'),
        name: 'Botanical Study',
        visible: true,
        opacity: 100,
        blendMode: 'normal',
        alphaLock: false,
        clippingMask: false,
        dataUrl: ink.toDataURL('image/png'),
      },
    ],
    thumbnailUrl: thumb.toDataURL('image/png'),
  };
}

function createSeedArtwork3(): { layers: LayerRecord[]; thumbnailUrl: string } {
  const w = 1000;
  const h = 1000;
  const layer = document.createElement('canvas');
  layer.width = w;
  layer.height = h;
  const ctx = layer.getContext('2d')!;

  ctx.fillStyle = '#FFFFFF';
  ctx.fillRect(0, 0, w, h);

  // Geometric symmetry mandala study
  ctx.save();
  ctx.translate(w / 2, h / 2);
  for (let i = 0; i < 12; i++) {
    ctx.rotate(Math.PI / 6);
    ctx.fillStyle = i % 2 === 0 ? 'rgba(37,84,217,0.16)' : 'rgba(14,165,233,0.16)';
    ctx.strokeStyle = i % 2 === 0 ? '#2554D9' : '#0284C7';
    ctx.lineWidth = 4;
    ctx.beginPath();
    ctx.moveTo(0, -40);
    ctx.quadraticCurveTo(95, -210, 0, -340);
    ctx.quadraticCurveTo(-95, -210, 0, -40);
    ctx.fill();
    ctx.stroke();
  }
  ctx.fillStyle = '#1E293B';
  ctx.beginPath();
  ctx.arc(0, 0, 38, 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();

  const thumb = document.createElement('canvas');
  thumb.width = 360;
  thumb.height = 360;
  thumb.getContext('2d')!.drawImage(layer, 0, 0, 360, 360);

  return {
    layers: [
      {
        id: uid('lyr'),
        name: 'Mandala Study',
        visible: true,
        opacity: 100,
        blendMode: 'normal',
        alphaLock: false,
        clippingMask: false,
        dataUrl: layer.toDataURL('image/png'),
      },
    ],
    thumbnailUrl: thumb.toDataURL('image/png'),
  };
}

export async function seedInitialWorkspaceIfEmpty(): Promise<{
  projects: ProjectMeta[];
  folders: ProjectFolder[];
}> {
  const existing = await listProjects();
  const folders = await listFolders();
  if (existing.length > 0) {
    return { projects: existing, folders };
  }

  const now = Date.now();
  const illusFolder: ProjectFolder = {
    id: 'folder_illustrations',
    name: 'Illustrations',
    createdAt: now - 3600000 * 10,
  };
  const studiesFolder: ProjectFolder = {
    id: 'folder_studies',
    name: 'Studies',
    createdAt: now - 3600000 * 9,
  };
  await saveFolder(illusFolder);
  await saveFolder(studiesFolder);

  const art1 = createSeedArtwork1();
  const proj1: ProjectMeta = {
    id: 'proj_sunset_peaks',
    title: 'Dusk Ridge',
    width: 1000,
    height: 1000,
    dpi: 150,
    folderId: illusFolder.id,
    backgroundStyle: 'white',
    layerCount: art1.layers.length,
    thumbnailUrl: art1.thumbnailUrl,
    createdAt: now - 3600000 * 8,
    updatedAt: now - 60000 * 18,
  };
  await saveProject(proj1, art1.layers);

  const art2 = createSeedArtwork2();
  const proj2: ProjectMeta = {
    id: 'proj_botanical',
    title: 'Botanical Ink Study',
    width: 900,
    height: 1200,
    dpi: 300,
    folderId: studiesFolder.id,
    backgroundStyle: 'white',
    layerCount: art2.layers.length,
    thumbnailUrl: art2.thumbnailUrl,
    createdAt: now - 3600000 * 24,
    updatedAt: now - 3600000 * 3,
  };
  await saveProject(proj2, art2.layers);

  const art3 = createSeedArtwork3();
  const proj3: ProjectMeta = {
    id: 'proj_symmetry_mandala',
    title: 'Cobalt Symmetry',
    width: 1000,
    height: 1000,
    dpi: 150,
    folderId: studiesFolder.id,
    backgroundStyle: 'white',
    layerCount: art3.layers.length,
    thumbnailUrl: art3.thumbnailUrl,
    createdAt: now - 3600000 * 48,
    updatedAt: now - 3600000 * 16,
  };
  await saveProject(proj3, art3.layers);

  return {
    projects: [proj1, proj2, proj3],
    folders: [illusFolder, studiesFolder],
  };
}
