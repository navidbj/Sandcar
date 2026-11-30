import { SUSPENSION_PRESETS } from './regions';
import type { RegionId, SavedProgress } from './types';

const STORAGE_KEY = 'kavirnavard_progress_v1';

export const DEFAULT_PROGRESS: SavedProgress = {
  selectedRegion: 'lut',
  paintFinish: 'terracotta',
  suspension: { ...SUSPENSION_PRESETS.balanced.config },
  difficulty: 'survival',
  muted: false,
  completedRegions: [],
  bestTimesSec: {},
};

export function loadProgress(): SavedProgress {
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return { ...DEFAULT_PROGRESS, suspension: { ...DEFAULT_PROGRESS.suspension } };
    const parsed = JSON.parse(raw) as Partial<SavedProgress>;
    return {
      ...DEFAULT_PROGRESS,
      ...parsed,
      suspension: {
        ...DEFAULT_PROGRESS.suspension,
        ...(parsed.suspension ?? {}),
      },
      completedRegions: Array.isArray(parsed.completedRegions) ? parsed.completedRegions : [],
      bestTimesSec: parsed.bestTimesSec && typeof parsed.bestTimesSec === 'object' ? parsed.bestTimesSec : {},
    };
  } catch {
    return { ...DEFAULT_PROGRESS, suspension: { ...DEFAULT_PROGRESS.suspension } };
  }
}

export function saveProgress(progress: SavedProgress): void {
  try {
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(progress));
  } catch {
    // Ignore storage quota or private mode errors
  }
}

export function recordExpeditionWin(
  current: SavedProgress,
  regionId: RegionId,
  elapsedSec: number,
): { next: SavedProgress; isNewBest: boolean } {
  const prevBest = current.bestTimesSec[regionId];
  const isNewBest = prevBest === undefined || elapsedSec < prevBest;
  const completedSet = new Set<RegionId>(current.completedRegions);
  completedSet.add(regionId);

  const next: SavedProgress = {
    ...current,
    completedRegions: Array.from(completedSet),
    bestTimesSec: {
      ...current.bestTimesSec,
      [regionId]: isNewBest ? Math.round(elapsedSec) : prevBest,
    },
  };
  saveProgress(next);
  return { next, isNewBest };
}
