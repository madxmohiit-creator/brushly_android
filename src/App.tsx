/**
 * @license
 * SPDX-License-Identifier: Apache-2.0
 */

import { useCallback, useEffect, useMemo, useState } from 'react';
import { GalleryView } from './components/GalleryView';
import { StudioEditor } from './components/StudioEditor';
import type { BrushPreset, LayerRecord, ProjectMeta } from './types/studio';
import { uid } from './utils/geometry';
import { DEFAULT_BRUSHES, DEFAULT_PALETTE } from './utils/presets';
import {
  deleteProject,
  getKv,
  loadCustomBrushes,
  loadProjectLayers,
  saveCustomBrushes,
  saveProject,
  seedInitialWorkspaceIfEmpty,
  setKv,
} from './utils/storage';

export default function App() {
  const [ready, setReady] = useState(false);
  const [projects, setProjects] = useState<ProjectMeta[]>([]);
  const [activeProject, setActiveProject] = useState<ProjectMeta | null>(null);
  const [customBrushes, setCustomBrushes] = useState<BrushPreset[]>([]);
  const [basicOverrides, setBasicOverrides] = useState<Record<string, BrushPreset>>({});
  const [palette, setPalette] = useState<string[]>(DEFAULT_PALETTE);
  const [favoriteMaterials, setFavoriteMaterials] = useState<string[]>([]);
  const [historyMaterials, setHistoryMaterials] = useState<string[]>([]);
  const [darkMode, setDarkMode] = useState(false);
  const [toast, setToast] = useState<string | null>(null);

  const showToast = useCallback((msg: string) => {
    setToast(msg);
  }, []);

  useEffect(() => {
    if (!toast) return;
    const t = window.setTimeout(() => setToast(null), 2200);
    return () => window.clearTimeout(t);
  }, [toast]);

  // Sync Tailwind v4 `.dark` class on <html>
  useEffect(() => {
    document.documentElement.classList.toggle('dark', darkMode);
  }, [darkMode]);

  // Boot workspace from IndexedDB
  useEffect(() => {
    let mounted = true;
    (async () => {
      const [seeded, savedCustom, savedPalette, savedFavs, savedHist, savedDark] =
        await Promise.all([
          seedInitialWorkspaceIfEmpty(),
          loadCustomBrushes(),
          getKv<string[]>('palette', DEFAULT_PALETTE),
          getKv<string[]>('fav_materials', []),
          getKv<string[]>('hist_materials', []),
          getKv<boolean>('dark_mode', false),
        ]);
      if (!mounted) return;
      setProjects(seeded.projects);
      setCustomBrushes(savedCustom);
      setPalette(savedPalette.length > 0 ? savedPalette : DEFAULT_PALETTE);
      setFavoriteMaterials(savedFavs);
      setHistoryMaterials(savedHist);
      setDarkMode(savedDark);

      // Optional direct-to-editor support (?autostart=1)
      const params = new URLSearchParams(window.location.search);
      if (params.get('autostart') === '1' && seeded.projects.length > 0) {
        setActiveProject(seeded.projects[0]);
      }
      setReady(true);
    })();
    return () => {
      mounted = false;
    };
  }, []);

  const allBrushes = useMemo(() => {
    const basics = DEFAULT_BRUSHES.map((b) => basicOverrides[b.id] ?? b);
    return [...basics, ...customBrushes];
  }, [basicOverrides, customBrushes]);

  const handleToggleDark = () => {
    setDarkMode((prev) => {
      const next = !prev;
      void setKv('dark_mode', next);
      return next;
    });
  };

  const handleCreateProject = async (opts: {
    title: string;
    width: number;
    height: number;
    dpi: number;
    imageDataUrl?: string;
  }) => {
    const now = Date.now();
    const layers: LayerRecord[] = [
      {
        id: uid('lyr'),
        name: opts.imageDataUrl ? 'Imported Image' : 'Layer 1',
        visible: true,
        opacity: 100,
        blendMode: 'normal',
        alphaLock: false,
        clippingMask: false,
        dataUrl: opts.imageDataUrl,
      },
    ];

    let thumbUrl = '';
    if (opts.imageDataUrl) {
      thumbUrl = opts.imageDataUrl;
    } else {
      const tc = document.createElement('canvas');
      tc.width = 240;
      tc.height = Math.max(80, Math.round((opts.height / opts.width) * 240));
      const tctx = tc.getContext('2d');
      if (tctx) {
        tctx.fillStyle = '#FFFFFF';
        tctx.fillRect(0, 0, tc.width, tc.height);
      }
      thumbUrl = tc.toDataURL('image/png');
    }

    const meta: ProjectMeta = {
      id: uid('proj'),
      title: opts.title,
      width: opts.width,
      height: opts.height,
      dpi: opts.dpi,
      folderId: null,
      backgroundStyle: 'white',
      layerCount: layers.length,
      thumbnailUrl: thumbUrl,
      createdAt: now,
      updatedAt: now,
    };

    await saveProject(meta, layers);
    setProjects((prev) => [meta, ...prev]);
    setActiveProject(meta);
    showToast(`Created "${meta.title}"`);
  };

  const handleRenameProject = async (projectId: string, newTitle: string) => {
    const target = projects.find((p) => p.id === projectId);
    if (!target) return;
    const updated = { ...target, title: newTitle, updatedAt: Date.now() };
    await saveProject(updated);
    setProjects((prev) => prev.map((p) => (p.id === projectId ? updated : p)));
    showToast('Project renamed');
  };

  const handleDuplicateProject = async (projectId: string) => {
    const target = projects.find((p) => p.id === projectId);
    if (!target) return;
    const layers = await loadProjectLayers(projectId);
    const now = Date.now();
    const copy: ProjectMeta = {
      ...target,
      id: uid('proj'),
      title: `${target.title} Copy`,
      createdAt: now,
      updatedAt: now,
    };
    await saveProject(copy, layers.map((l) => ({ ...l, id: uid('lyr') })));
    setProjects((prev) => [copy, ...prev]);
    showToast('Project duplicated');
  };

  const handleDeleteProjects = async (projectIds: string[]) => {
    for (const id of projectIds) {
      await deleteProject(id);
    }
    const idSet = new Set(projectIds);
    setProjects((prev) => prev.filter((p) => !idSet.has(p.id)));
    showToast(`Deleted ${projectIds.length} project${projectIds.length === 1 ? '' : 's'}`);
  };

  const handleDuplicateBrush = (brush: BrushPreset) => {
    const copy: BrushPreset = {
      ...brush,
      id: uid('brush'),
      name: `${brush.name} Custom`,
      tab: 'custom',
      isCustom: true,
    };
    const next = [...customBrushes, copy];
    setCustomBrushes(next);
    void saveCustomBrushes(next);
    showToast(`Saved "${copy.name}"`);
  };

  const handleUpdateBrush = (brush: BrushPreset) => {
    if (brush.isCustom) {
      const next = customBrushes.map((b) => (b.id === brush.id ? brush : b));
      setCustomBrushes(next);
      void saveCustomBrushes(next);
    } else {
      setBasicOverrides((prev) => ({ ...prev, [brush.id]: brush }));
    }
  };

  const handleDeleteCustomBrush = (id: string) => {
    const next = customBrushes.filter((b) => b.id !== id);
    setCustomBrushes(next);
    void saveCustomBrushes(next);
    showToast('Custom brush deleted');
  };

  const handleAddPaletteColor = (hex: string) => {
    if (palette.some((c) => c.toUpperCase() === hex.toUpperCase())) {
      showToast('Color already in palette');
      return;
    }
    const next = [...palette, hex.toUpperCase()];
    setPalette(next);
    void setKv('palette', next);
    showToast(`Saved ${hex.toUpperCase()}`);
  };

  const handleRemovePaletteColor = (hex: string) => {
    const next = palette.filter((c) => c.toUpperCase() !== hex.toUpperCase());
    setPalette(next);
    void setKv('palette', next);
  };

  const handleToggleFavoriteMaterial = (id: string) => {
    setFavoriteMaterials((prev) => {
      const next = prev.includes(id) ? prev.filter((x) => x !== id) : [id, ...prev];
      void setKv('fav_materials', next);
      return next;
    });
  };

  const handleRecordMaterialHistory = (id: string) => {
    setHistoryMaterials((prev) => {
      const next = [id, ...prev.filter((x) => x !== id)].slice(0, 20);
      void setKv('hist_materials', next);
      return next;
    });
  };

  if (!ready) {
    return (
      <div className="flex h-screen items-center justify-center bg-m3-surface text-sm font-medium text-m3-on-surface-variant">
        Opening Brushly...
      </div>
    );
  }

  return (
    <>
      {activeProject ? (
        <StudioEditor
          project={activeProject}
          brushes={allBrushes}
          palette={palette}
          darkMode={darkMode}
          onToggleDarkMode={handleToggleDark}
          onDuplicateBrush={handleDuplicateBrush}
          onUpdateBrush={handleUpdateBrush}
          onDeleteCustomBrush={handleDeleteCustomBrush}
          onAddPaletteColor={handleAddPaletteColor}
          onRemovePaletteColor={handleRemovePaletteColor}
          favoriteMaterials={favoriteMaterials}
          historyMaterials={historyMaterials}
          onToggleFavoriteMaterial={handleToggleFavoriteMaterial}
          onRecordMaterialHistory={handleRecordMaterialHistory}
          onProjectSaved={(updated) => {
            setProjects((prev) =>
              prev
                .map((p) => (p.id === updated.id ? updated : p))
                .sort((a, b) => b.updatedAt - a.updatedAt),
            );
            setActiveProject(updated);
          }}
          onBackToGallery={() => setActiveProject(null)}
          onToast={showToast}
        />
      ) : (
        <GalleryView
          projects={projects}
          darkMode={darkMode}
          onToggleDarkMode={handleToggleDark}
          onOpenProject={setActiveProject}
          onCreateProject={(opts) => void handleCreateProject(opts)}
          onRenameProject={(id, title) => void handleRenameProject(id, title)}
          onDuplicateProject={(id) => void handleDuplicateProject(id)}
          onDeleteProjects={(ids) => void handleDeleteProjects(ids)}
        />
      )}

      {/* Subtle M3 Snackbar Toast */}
      {toast && (
        <div
          role="status"
          aria-live="polite"
          className="pointer-events-none fixed bottom-24 left-1/2 z-50 -translate-x-1/2 rounded-full bg-m3-on-surface px-5 py-2.5 text-xs font-semibold text-m3-surface shadow-xl transition-opacity"
        >
          {toast}
        </div>
      )}
    </>
  );
}
