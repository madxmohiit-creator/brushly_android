import {
  Check,
  Copy,
  Moon,
  MoreVertical,
  Palette,
  Pencil,
  Plus,
  Search,
  Sun,
  Trash2,
} from 'lucide-react';
import { useMemo, useState } from 'react';
import type { ProjectMeta } from '../types/studio';
import { formatRelativeTime } from '../utils/geometry';
import { NewCanvasModal } from './NewCanvasModal';

interface GalleryViewProps {
  projects: ProjectMeta[];
  darkMode: boolean;
  onToggleDarkMode: () => void;
  onOpenProject: (project: ProjectMeta) => void;
  onCreateProject: (opts: {
    title: string;
    width: number;
    height: number;
    dpi: number;
    imageDataUrl?: string;
  }) => void;
  onRenameProject: (projectId: string, newTitle: string) => void;
  onDuplicateProject: (projectId: string) => void;
  onDeleteProjects: (projectIds: string[]) => void;
}

export function GalleryView({
  projects,
  darkMode,
  onToggleDarkMode,
  onOpenProject,
  onCreateProject,
  onRenameProject,
  onDuplicateProject,
  onDeleteProjects,
}: GalleryViewProps) {
  const [searchQuery, setSearchQuery] = useState('');
  const [sortBy, setSortBy] = useState<'updated' | 'name' | 'size'>('updated');
  const [selectMode, setSelectMode] = useState(false);
  const [selectedIds, setSelectedIds] = useState<Set<string>>(new Set());
  const [newModalOpen, setNewModalOpen] = useState(false);
  const [menuOpenId, setMenuOpenId] = useState<string | null>(null);
  const [renamingId, setRenamingId] = useState<string | null>(null);
  const [renameDraft, setRenameDraft] = useState('');

  const filtered = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return projects
      .filter((p) => {
        if (q && !p.title.toLowerCase().includes(q)) return false;
        return true;
      })
      .sort((a, b) => {
        if (sortBy === 'name') return a.title.localeCompare(b.title);
        if (sortBy === 'size') return b.width * b.height - a.width * a.height;
        return b.updatedAt - a.updatedAt;
      });
  }, [projects, searchQuery, sortBy]);

  const toggleSelect = (id: string) => {
    setSelectedIds((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  };

  const exitSelect = () => {
    setSelectMode(false);
    setSelectedIds(new Set());
  };

  const handleRenameConfirm = (id: string) => {
    const t = renameDraft.trim();
    if (t) onRenameProject(id, t);
    setRenamingId(null);
    setRenameDraft('');
  };

  return (
    <div className="flex min-h-screen flex-col bg-m3-surface text-m3-on-surface">
      {/* Top Bar */}
      <header className="sticky top-0 z-30 flex h-16 items-center justify-between gap-4 border-b border-m3-outline-variant/60 bg-m3-surface/92 px-5 backdrop-blur-md lg:px-8">
        <div className="flex items-center gap-3 min-w-0">
          <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-m3-primary text-m3-on-primary shadow-sm">
            <Palette className="h-5 w-5" />
          </div>
          <span className="font-display text-lg font-bold tracking-tight whitespace-nowrap shrink-0">
            Brushly
          </span>
        </div>

        <div className="flex items-center gap-2 shrink-0">
          <button
            type="button"
            onClick={onToggleDarkMode}
            aria-label={darkMode ? 'Switch to light theme' : 'Switch to dark theme'}
            className="flex h-10 w-10 items-center justify-center rounded-full text-m3-on-surface-variant transition-colors hover:bg-m3-surface-container-high hover:text-m3-on-surface"
          >
            {darkMode ? <Sun className="h-5 w-5" /> : <Moon className="h-5 w-5" />}
          </button>
          <button
            type="button"
            onClick={() => setNewModalOpen(true)}
            className="flex h-10 items-center gap-2 rounded-full bg-m3-primary px-5 text-sm font-semibold text-m3-on-primary shadow-sm transition-all hover:opacity-92 active:scale-[0.98] whitespace-nowrap shrink-0"
          >
            <Plus className="h-4 w-4" />
            <span>New Canvas</span>
          </button>
        </div>
      </header>

      {/* Main Content */}
      <main className="mx-auto flex w-full max-w-7xl flex-1 flex-col gap-6 px-5 py-6 lg:px-8 lg:py-8">
        {/* Title & Controls */}
        <div className="flex flex-col gap-4 border-b border-m3-outline-variant/50 pb-5 sm:flex-row sm:items-end sm:justify-between">
          <div>
            <h1 className="font-display text-2xl font-bold tracking-tight sm:text-3xl">
              Canvases
            </h1>
            <p className="mt-1 text-sm text-m3-on-surface-variant tabular-nums">
              {filtered.length} {filtered.length === 1 ? 'canvas' : 'canvases'}
              <span aria-hidden="true"> · </span>
              Saved locally on this device
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-2.5">
            <div className="relative flex-1 sm:flex-none">
              <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-m3-on-surface-variant" />
              <input
                type="search"
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder="Search canvases..."
                aria-label="Search canvases"
                className="h-10 w-full rounded-full border border-m3-outline-variant bg-m3-surface-container-lowest pl-9 pr-4 text-sm text-m3-on-surface placeholder:text-m3-on-surface-variant/70 focus:border-m3-primary focus:outline-none sm:w-56"
              />
            </div>

            <select
              value={sortBy}
              onChange={(e) => setSortBy(e.target.value as 'updated' | 'name' | 'size')}
              aria-label="Sort canvases"
              className="h-10 rounded-full border border-m3-outline-variant bg-m3-surface-container-lowest px-4 text-sm text-m3-on-surface focus:border-m3-primary focus:outline-none"
            >
              <option value="updated">Recent</option>
              <option value="name">Name</option>
              <option value="size">Canvas Size</option>
            </select>

            <button
              type="button"
              onClick={() => (selectMode ? exitSelect() : setSelectMode(true))}
              className={`h-10 rounded-full px-4 text-sm font-medium transition-colors whitespace-nowrap shrink-0 ${
                selectMode
                  ? 'bg-m3-primary-container text-m3-on-primary-container'
                  : 'border border-m3-outline-variant bg-m3-surface-container-lowest text-m3-on-surface hover:bg-m3-surface-container'
              }`}
            >
              {selectMode ? 'Cancel' : 'Select'}
            </button>
          </div>
        </div>

        {/* Batch Action Bar when Select Mode active */}
        {selectMode && (
          <div className="flex flex-wrap items-center justify-between gap-3 rounded-2xl bg-m3-primary-container px-4 py-3 text-m3-on-primary-container">
            <span className="text-sm font-semibold tabular-nums">
              {selectedIds.size} selected
            </span>
            <div className="flex flex-wrap items-center gap-2">
              <button
                type="button"
                disabled={selectedIds.size === 0}
                onClick={() => {
                  selectedIds.forEach((id) => onDuplicateProject(id));
                  exitSelect();
                }}
                className="flex h-8 items-center gap-1.5 rounded-full bg-m3-surface-container-lowest px-3.5 text-xs font-semibold text-m3-on-surface disabled:opacity-40"
              >
                <Copy className="h-3.5 w-3.5" />
                Duplicate
              </button>
              <button
                type="button"
                disabled={selectedIds.size === 0}
                onClick={() => {
                  onDeleteProjects(Array.from(selectedIds));
                  exitSelect();
                }}
                className="flex h-8 items-center gap-1.5 rounded-full bg-m3-error px-3.5 text-xs font-semibold text-white disabled:opacity-40"
              >
                <Trash2 className="h-3.5 w-3.5" />
                Delete
              </button>
            </div>
          </div>
        )}

        {/* Grid */}
        {filtered.length === 0 ? (
          <div className="flex flex-1 flex-col items-center justify-center rounded-3xl border border-dashed border-m3-outline-variant bg-m3-surface-container-low px-6 py-16 text-center">
            <div className="flex h-14 w-14 items-center justify-center rounded-2xl bg-m3-surface-container-highest text-m3-on-surface-variant">
              <Palette className="h-7 w-7" />
            </div>
            <h2 className="mt-4 font-display text-lg font-semibold">
              {searchQuery ? 'No matching canvases' : 'No canvases yet'}
            </h2>
            <p className="mt-1.5 max-w-sm text-sm text-m3-on-surface-variant">
              {searchQuery
                ? 'Try another search term.'
                : 'Start a fresh illustration canvas, pick a print preset, or import a photo.'}
            </p>
            <button
              type="button"
              onClick={() => {
                if (searchQuery) setSearchQuery('');
                else setNewModalOpen(true);
              }}
              className="mt-6 h-10 rounded-full bg-m3-primary px-6 text-sm font-semibold text-m3-on-primary transition-opacity hover:opacity-92"
            >
              {searchQuery ? 'Clear Search' : 'Create First Canvas'}
            </button>
          </div>
        ) : (
          <div className="grid grid-cols-1 gap-5 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4">
            {filtered.map((project) => {
              const isSelected = selectedIds.has(project.id);
              return (
                <article
                  key={project.id}
                  className={`group relative flex flex-col overflow-hidden rounded-2xl border bg-m3-surface-container-lowest transition-all duration-150 ${
                    isSelected
                      ? 'border-m3-primary ring-2 ring-m3-primary/30'
                      : 'border-m3-outline-variant/60 hover:border-m3-outline hover:shadow-md'
                  }`}
                >
                  {/* Thumbnail Trigger */}
                  <button
                    type="button"
                    onClick={() => (selectMode ? toggleSelect(project.id) : onOpenProject(project))}
                    aria-label={selectMode ? `Select ${project.title}` : `Open ${project.title}`}
                    className="relative aspect-square w-full overflow-hidden bg-m3-surface-container/70 focus:outline-none"
                  >
                    {project.thumbnailUrl ? (
                      <img
                        src={project.thumbnailUrl}
                        alt={project.title}
                        referrerPolicy="no-referrer"
                        className="h-full w-full object-contain p-3 drop-shadow-sm transition-transform duration-200 group-hover:scale-[1.03]"
                      />
                    ) : (
                      <div className="flex h-full w-full items-center justify-center bg-m3-surface-container text-m3-on-surface-variant">
                        <Palette className="h-10 w-10 opacity-40" />
                      </div>
                    )}

                    {selectMode && (
                      <div
                        className={`absolute right-3 top-3 flex h-7 w-7 items-center justify-center rounded-full border-2 transition-colors ${
                          isSelected
                            ? 'border-m3-primary bg-m3-primary text-m3-on-primary'
                            : 'border-white bg-black/35 text-transparent'
                        }`}
                      >
                        <Check className="h-4 w-4" />
                      </div>
                    )}
                  </button>

                  {/* Card Footer */}
                  <div className="flex items-start justify-between gap-2 px-4 py-3.5 border-t border-m3-outline-variant/40">
                    <div className="min-w-0 flex-1">
                      {renamingId === project.id ? (
                        <input
                          type="text"
                          autoFocus
                          value={renameDraft}
                          onChange={(e) => setRenameDraft(e.target.value)}
                          onBlur={() => handleRenameConfirm(project.id)}
                          onKeyDown={(e) => {
                            if (e.key === 'Enter') handleRenameConfirm(project.id);
                            if (e.key === 'Escape') setRenamingId(null);
                          }}
                          className="h-7 w-full rounded-lg border border-m3-primary bg-m3-surface-container-low px-2 text-sm font-semibold text-m3-on-surface"
                        />
                      ) : (
                        <button
                          type="button"
                          onClick={() => onOpenProject(project)}
                          className="block w-full truncate text-left font-display text-sm font-semibold text-m3-on-surface hover:text-m3-primary"
                        >
                          {project.title}
                        </button>
                      )}
                      <div className="mt-1 flex items-center gap-1.5 text-xs text-m3-on-surface-variant tabular-nums whitespace-nowrap overflow-hidden">
                        <span>
                          {project.width}×{project.height}
                        </span>
                        <span aria-hidden="true">·</span>
                        <span>
                          {project.layerCount} {project.layerCount === 1 ? 'layer' : 'layers'}
                        </span>
                        <span aria-hidden="true">·</span>
                        <span className="truncate">{formatRelativeTime(project.updatedAt)}</span>
                      </div>
                    </div>

                    {!selectMode && (
                      <div className="relative shrink-0">
                        <button
                          type="button"
                          aria-label={`More actions for ${project.title}`}
                          onClick={() => setMenuOpenId((prev) => (prev === project.id ? null : project.id))}
                          className="flex h-8 w-8 items-center justify-center rounded-full text-m3-on-surface-variant transition-colors hover:bg-m3-surface-container-high hover:text-m3-on-surface"
                        >
                          <MoreVertical className="h-4 w-4" />
                        </button>

                        {menuOpenId === project.id && (
                          <div
                            className="m3-popover-enter absolute bottom-9 right-0 z-20 w-44 overflow-hidden rounded-2xl border border-m3-outline-variant/60 bg-m3-surface-container-lowest py-1.5 shadow-xl"
                            onMouseLeave={() => setMenuOpenId(null)}
                          >
                            <button
                              type="button"
                              onClick={() => {
                                setMenuOpenId(null);
                                setRenameDraft(project.title);
                                setRenamingId(project.id);
                              }}
                              className="flex w-full items-center gap-2.5 px-3.5 py-2 text-left text-xs font-medium text-m3-on-surface hover:bg-m3-surface-container"
                            >
                              <Pencil className="h-3.5 w-3.5 text-m3-on-surface-variant" />
                              Rename
                            </button>
                            <button
                              type="button"
                              onClick={() => {
                                setMenuOpenId(null);
                                onDuplicateProject(project.id);
                              }}
                              className="flex w-full items-center gap-2.5 px-3.5 py-2 text-left text-xs font-medium text-m3-on-surface hover:bg-m3-surface-container"
                            >
                              <Copy className="h-3.5 w-3.5 text-m3-on-surface-variant" />
                              Duplicate
                            </button>
                            <button
                              type="button"
                              onClick={() => {
                                setMenuOpenId(null);
                                onDeleteProjects([project.id]);
                              }}
                              className="flex w-full items-center gap-2.5 border-t border-m3-outline-variant/40 mt-1 pt-2 px-3.5 pb-2 text-left text-xs font-medium text-m3-error hover:bg-red-500/10"
                            >
                              <Trash2 className="h-3.5 w-3.5" />
                              Delete
                            </button>
                          </div>
                        )}
                      </div>
                    )}
                  </div>
                </article>
              );
            })}
          </div>
        )}
      </main>

      <NewCanvasModal
        open={newModalOpen}
        onClose={() => setNewModalOpen(false)}
        onCreateProject={onCreateProject}
      />
    </div>
  );
}
