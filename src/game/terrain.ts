import { getRegion, SURFACES } from './regions';
import type { PoiDef, PoiType, RegionDef, RegionId, SurfaceId } from './types';

function hash2D(ix: number, iz: number, seed: number): number {
  let n = Math.imul(ix, 374761393) + Math.imul(iz, 668265263) + Math.imul(seed, 1442695041);
  n = (n ^ (n >>> 13)) >>> 0;
  n = Math.imul(n, 1274126177) >>> 0;
  return ((n ^ (n >>> 16)) >>> 0) / 4294967295;
}

function smoothstep(t: number): number {
  return t * t * (3 - 2 * t);
}

export function valueNoise2D(x: number, z: number, seed: number): number {
  const ix = Math.floor(x);
  const iz = Math.floor(z);
  const fx = smoothstep(x - ix);
  const fz = smoothstep(z - iz);

  const v00 = hash2D(ix, iz, seed);
  const v10 = hash2D(ix + 1, iz, seed);
  const v01 = hash2D(ix, iz + 1, seed);
  const v11 = hash2D(ix + 1, iz + 1, seed);

  const vx0 = v00 + (v10 - v00) * fx;
  const vx1 = v01 + (v11 - v01) * fx;
  return vx0 + (vx1 - vx0) * fz;
}

export function fbm2D(x: number, z: number, seed: number, octaves = 3): number {
  let sum = 0;
  let amp = 0.5;
  let freq = 1;
  let norm = 0;
  for (let i = 0; i < octaves; i++) {
    sum += valueNoise2D(x * freq, z * freq, seed + i * 97) * amp;
    norm += amp;
    freq *= 2.02;
    amp *= 0.5;
  }
  return sum / norm;
}

export function ridged2D(x: number, z: number, seed: number, octaves = 3): number {
  let sum = 0;
  let amp = 0.5;
  let freq = 1;
  let norm = 0;
  for (let i = 0; i < octaves; i++) {
    const n = valueNoise2D(x * freq, z * freq, seed + i * 131) * 2 - 1;
    const r = 1 - Math.abs(n);
    sum += r * r * amp;
    norm += amp;
    freq *= 2.05;
    amp *= 0.5;
  }
  return sum / norm;
}

/** Asymmetrical barchan dune profile: gentle windward climb (70%), steep slipface (30%) */
export function barchanProfile(u: number): number {
  const t = ((u % 1) + 1) % 1;
  const raw = t < 0.7 ? t / 0.7 : (1 - t) / 0.3;
  return raw * raw * (3 - 2 * raw);
}

/** Minimum distance squared from point (x,z) to a polyline of trail points */
export function distanceToTrail(x: number, z: number, region: RegionDef): number {
  const pts = region.trailPoints;
  let minSq = Infinity;
  for (let i = 0; i < pts.length - 1; i++) {
    const a = pts[i];
    const b = pts[i + 1];
    const dx = b.x - a.x;
    const dz = b.z - a.z;
    const lenSq = dx * dx + dz * dz;
    let t = 0;
    if (lenSq > 1e-4) {
      t = ((x - a.x) * dx + (z - a.z) * dz) / lenSq;
      t = Math.max(0, Math.min(1, t));
    }
    const px = a.x + dx * t;
    const pz = a.z + dz * t;
    const distSq = (x - px) * (x - px) + (z - pz) * (z - pz);
    if (distSq < minSq) minSq = distSq;
  }
  return Math.sqrt(minSq);
}

export const POI_MACRO_CELL_SIZE = 420;

const PROCEDURAL_POI_NAMES: Record<Exclude<PoiType, 'destination'>, string[]> = {
  fuel: ['انبار سوخت صحرایی', 'مخزن ذخیره کویر', 'بشکه‌های سوخت متروکه'],
  oasis: ['چشمه کویری', 'چاه آب کاروانی', 'واحه پنهان'],
  camp: ['پناهگاه صحرا', 'کمپ اضطراری', 'ایستگاه بادیه‌نشین'],
  landmark: ['خرابه‌های کاروانسرا', 'ستون سنگی باستانی', 'میل راهنمای قدیم'],
  viewpoint: ['تپه دیدبانی', 'قله بادگیر', 'نقطه رصد کویر'],
  hazard: ['شوره‌زار داغ', 'حوزه حرارتی کویر', 'باتلاق نمکی پنهان'],
};

/**
 * Deterministic endless survival POI per 420m x 420m macro-cell.
 * Does not sample terrain height to avoid any circular dependency with poiFlattenFactor.
 */
export function getMacroCellPoi(
  mx: number,
  mz: number,
  regionId: RegionId,
): PoiDef | null {
  const region = getRegion(regionId);
  const h0 = hash2D(mx, mz, region.seed + 42013);
  if (h0 > 0.72) return null;

  const h1 = hash2D(mx, mz, region.seed + 13001);
  const h2 = hash2D(mx, mz, region.seed + 27103);
  const h3 = hash2D(mx, mz, region.seed + 55109);
  const h4 = hash2D(mx, mz, region.seed + 79111);

  const px = (mx + 0.2 + h1 * 0.6) * POI_MACRO_CELL_SIZE;
  const pz = (mz + 0.2 + h2 * 0.6) * POI_MACRO_CELL_SIZE;

  // Keep origin spawn area clean for authored starting camp
  if (px * px + pz * pz < 280 * 280) return null;

  // Avoid overlapping authored region POIs near origin
  for (let i = 0; i < region.pois.length; i++) {
    const p = region.pois[i];
    const dx = px - p.x;
    const dz = pz - p.z;
    if (dx * dx + dz * dz < 160 * 160) return null;
  }

  let type: Exclude<PoiType, 'destination'>;
  if (h3 < 0.34) type = 'fuel';
  else if (h3 < 0.52) type = 'oasis';
  else if (h3 < 0.66) type = 'camp';
  else if (h3 < 0.82) type = 'landmark';
  else if (h3 < 0.90) type = 'viewpoint';
  else type = 'hazard';

  const names = PROCEDURAL_POI_NAMES[type];
  const nameFa = names[Math.floor(h4 * names.length) % names.length];

  const radius =
    type === 'camp'
      ? 22
      : type === 'oasis'
        ? 20
        : type === 'fuel'
          ? 14
          : type === 'hazard'
            ? 95 + Math.floor(h4 * 40)
            : 18;

  return {
    id: `proc-${regionId}-${mx}_${mz}`,
    type,
    nameFa,
    x: px,
    z: pz,
    radius,
    fuelAmount: type === 'fuel' ? 22 + Math.floor(h4 * 7) : undefined,
    revealRadius: type === 'viewpoint' ? 580 : type === 'camp' ? 340 : undefined,
    isProcedural: true,
  };
}

/** Query all authored + endless procedural POIs within `radius` meters of (x, z) */
export function getPoisInRadius(
  x: number,
  z: number,
  radius: number,
  regionId: RegionId,
): PoiDef[] {
  const region = getRegion(regionId);
  const rSq = radius * radius;
  const out: PoiDef[] = [];

  for (let i = 0; i < region.pois.length; i++) {
    const p = region.pois[i];
    const dx = p.x - x;
    const dz = p.z - z;
    if (dx * dx + dz * dz <= rSq) {
      out.push(p);
    }
  }

  const minMx = Math.floor((x - radius) / POI_MACRO_CELL_SIZE);
  const maxMx = Math.floor((x + radius) / POI_MACRO_CELL_SIZE);
  const minMz = Math.floor((z - radius) / POI_MACRO_CELL_SIZE);
  const maxMz = Math.floor((z + radius) / POI_MACRO_CELL_SIZE);

  for (let mz = minMz; mz <= maxMz; mz++) {
    for (let mx = minMx; mx <= maxMx; mx++) {
      const p = getMacroCellPoi(mx, mz, regionId);
      if (!p) continue;
      const dx = p.x - x;
      const dz = p.z - z;
      if (dx * dx + dz * dz <= rSq) {
        out.push(p);
      }
    }
  }

  return out;
}

export function getPoiElevation(poi: PoiDef, regionId: RegionId): number {
  return getTerrainHeight(poi.x, poi.z, regionId);
}

/** Smooth flattening factor (0 = flat pad at POI/spawn, 1 = natural terrain) */
function poiFlattenFactor(x: number, z: number, region: RegionDef): number {
  let factor = 1;

  const applyPad = (p: PoiDef) => {
    if (p.type === 'hazard') return;
    const dx = x - p.x;
    const dz = z - p.z;
    const dist = Math.sqrt(dx * dx + dz * dz);
    const pad = p.type === 'camp' || p.type === 'destination' ? 14 : 11;
    const blend = 18;
    if (dist < pad) {
      factor = 0;
      return;
    }
    if (dist < pad + blend) {
      const f = smoothstep((dist - pad) / blend);
      if (f < factor) factor = f;
    }
  };

  for (let i = 0; i < region.pois.length; i++) {
    applyPad(region.pois[i]);
    if (factor === 0) return 0;
  }

  const mx0 = Math.floor(x / POI_MACRO_CELL_SIZE);
  const mz0 = Math.floor(z / POI_MACRO_CELL_SIZE);
  for (let dmz = -1; dmz <= 1; dmz++) {
    for (let dmx = -1; dmx <= 1; dmx++) {
      const p = getMacroCellPoi(mx0 + dmx, mz0 + dmz, region.id);
      if (p) {
        applyPad(p);
        if (factor === 0) return 0;
      }
    }
  }

  return factor;
}

export interface BiomeWeights {
  lut: number;
  kaluts: number;
  maranjab: number;
  rig_jenn: number;
}

/**
 * Smooth macro-biome weights for endless desert exploration.
 * Inside r <= 1850m around origin, 100% of the selected starting region is preserved.
 * Beyond 1850m, biomes transition seamlessly across all 4 desert archetypes.
 */
export function getBiomeWeights(x: number, z: number, regionId: RegionId): BiomeWeights {
  const rOrigin = Math.hypot(x, z);
  const startWeights: BiomeWeights = {
    lut: regionId === 'lut' ? 1 : 0,
    kaluts: regionId === 'kaluts' ? 1 : 0,
    maranjab: regionId === 'maranjab' ? 1 : 0,
    rig_jenn: regionId === 'rig_jenn' ? 1 : 0,
  };

  if (rOrigin <= 1850) {
    return startWeights;
  }

  const region = getRegion(regionId);
  const regionBlend = smoothstep(Math.min(1, (rOrigin - 1850) / 800));

  const nx = fbm2D(x * 0.00028, z * 0.00028, region.seed + 9101, 2);
  const nz = fbm2D(x * 0.00028, z * 0.00028, region.seed + 9703, 2);
  const tx = smoothstep(Math.max(0, Math.min(1, (nx - 0.25) / 0.5)));
  const tz = smoothstep(Math.max(0, Math.min(1, (nz - 0.25) / 0.5)));

  const macroLut = (1 - tx) * (1 - tz);
  const macroKaluts = tx * (1 - tz);
  const macroMaranjab = (1 - tx) * tz;
  const macroRig = tx * tz;

  return {
    lut: startWeights.lut * (1 - regionBlend) + macroLut * regionBlend,
    kaluts: startWeights.kaluts * (1 - regionBlend) + macroKaluts * regionBlend,
    maranjab: startWeights.maranjab * (1 - regionBlend) + macroMaranjab * regionBlend,
    rig_jenn: startWeights.rig_jenn * (1 - regionBlend) + macroRig * regionBlend,
  };
}

export function getDominantBiome(x: number, z: number, regionId: RegionId): RegionId {
  const w = getBiomeWeights(x, z, regionId);
  let bestId: RegionId = 'lut';
  let bestW = w.lut;
  if (w.kaluts > bestW) {
    bestW = w.kaluts;
    bestId = 'kaluts';
  }
  if (w.maranjab > bestW) {
    bestW = w.maranjab;
    bestId = 'maranjab';
  }
  if (w.rig_jenn > bestW) {
    bestId = 'rig_jenn';
  }
  return bestId;
}

function getBiomeHeight(
  x: number,
  z: number,
  biomeId: RegionId,
  s: number,
  trailTame: number,
): number {
  if (biomeId === 'lut') {
    const warp = (valueNoise2D(x * 0.005, z * 0.005, s + 19) - 0.5) * 38;
    const broad = fbm2D((x + warp) * 0.0055, z * 0.0042, s, 3);
    const duneWave = barchanProfile(x * 0.011 + z * 0.0055 + warp * 0.016);
    const basin = fbm2D(x * 0.0032, z * 0.0032, s + 501, 2);
    const duneMask = 0.35 + 0.65 * smoothstep(Math.max(0, Math.min(1, (basin - 0.32) / 0.38)));
    return (broad - 0.32) * 11.5 + duneWave * 9.5 * duneMask;
  }
  if (biomeId === 'kaluts') {
    const warpX = (valueNoise2D(x * 0.0055, z * 0.0055, s + 7) - 0.5) * 26;
    const ridge = ridged2D((x + warpX) * 0.0095, z * 0.0038, s, 3);
    const rawWall = Math.max(0, ridge - 0.3) * 21.5;
    const stepSize = 2.5;
    const stepped = Math.floor(rawWall / stepSize) * stepSize;
    const terraced = rawWall * 0.45 + stepped * 0.55;
    const valleyFloor = (fbm2D(x * 0.006, z * 0.006, s + 88, 2) - 0.5) * 3.0;
    return valleyFloor + terraced * trailTame;
  }
  if (biomeId === 'maranjab') {
    const saltMask = fbm2D(x * 0.0038, z * 0.0038, s + 211, 2);
    const duneMask = smoothstep(Math.max(0, Math.min(1, (saltMask - 0.42) / 0.32)));
    const dunes = fbm2D(x * 0.011, z * 0.0085, s, 3) * 9.0 * duneMask;
    const micro = (valueNoise2D(x * 0.025, z * 0.025, s + 77) - 0.5) * 0.45;
    return dunes + micro;
  }
  // rig_jenn
  const warp = (fbm2D(x * 0.004, z * 0.004, s + 31, 2) - 0.5) * 52;
  const u = x * 0.011 + z * 0.0075 + warp * 0.018;
  const v = x * 0.0055 - z * 0.0085 + warp * 0.01;
  const crescent = barchanProfile(u) * (0.65 + 0.35 * Math.sin(v * Math.PI * 2));
  const macro = fbm2D(x * 0.0035, z * 0.0035, s + 409, 3) * 7.5;
  return macro + crescent * 13.5 * (0.55 + 0.45 * trailTame);
}

export function getTerrainHeight(x: number, z: number, regionId: RegionId): number {
  const region = getRegion(regionId);
  const s = region.seed;
  const flat = poiFlattenFactor(x, z, region);
  const trailDist = distanceToTrail(x, z, region);
  // Trail gently tames extreme peaks so players always have a drivable expedition corridor
  const trailTame = trailDist < 18 ? 0.35 + 0.65 * smoothstep(Math.max(0, (trailDist - 5) / 13)) : 1;

  const w = getBiomeWeights(x, z, regionId);
  let h = 0;
  if (w.lut > 0.001) h += w.lut * getBiomeHeight(x, z, 'lut', s, trailTame);
  if (w.kaluts > 0.001) h += w.kaluts * getBiomeHeight(x, z, 'kaluts', s, trailTame);
  if (w.maranjab > 0.001) h += w.maranjab * getBiomeHeight(x, z, 'maranjab', s, trailTame);
  if (w.rig_jenn > 0.001) h += w.rig_jenn * getBiomeHeight(x, z, 'rig_jenn', s, trailTame);

  // Smoothly flatten spawn/POI pads to a clean base elevation
  const baseElevation = 0.6;
  return baseElevation + (h - baseElevation) * flat * (0.42 + 0.58 * trailTame);
}

/** Estimate terrain normal & slope magnitude (0 = flat, ~1 = 45deg) */
export function getTerrainSlopeAndNormal(
  x: number,
  z: number,
  regionId: RegionId,
  step = 1.6,
): { height: number; nx: number; ny: number; nz: number; slope: number } {
  const h = getTerrainHeight(x, z, regionId);
  const hx = getTerrainHeight(x + step, z, regionId);
  const hz = getTerrainHeight(x, z + step, regionId);
  const dhdx = (hx - h) / step;
  const dhdz = (hz - h) / step;

  const invLen = 1 / Math.sqrt(dhdx * dhdx + 1 + dhdz * dhdz);
  const nx = -dhdx * invLen;
  const ny = invLen;
  const nz = -dhdz * invLen;
  const slope = Math.sqrt(dhdx * dhdx + dhdz * dhdz);
  return { height: h, nx, ny, nz, slope };
}

export function getSurfaceType(
  x: number,
  z: number,
  height: number,
  slope: number,
  regionId: RegionId,
): SurfaceId {
  const region = getRegion(regionId);
  const s = region.seed;

  // Check dirt trail / wadi corridor first
  const trailDist = distanceToTrail(x, z, region);
  if (trailDist < 7.5 && slope < 0.42) {
    return 6; // مسیل خاکی (trail)
  }

  const domBiome = getDominantBiome(x, z, regionId);

  // Hazard zones for wet salt marshes in Maranjab & Rig-e Jenn (and procedural salt hazards)
  if (domBiome === 'maranjab' || domBiome === 'rig_jenn') {
    for (let i = 0; i < region.pois.length; i++) {
      const p = region.pois[i];
      if (p.type === 'hazard') {
        const dx = x - p.x;
        const dz = z - p.z;
        if (dx * dx + dz * dz < p.radius * p.radius) {
          return 4; // شوره‌ی خیس
        }
      }
    }
    const mx0 = Math.floor(x / POI_MACRO_CELL_SIZE);
    const mz0 = Math.floor(z / POI_MACRO_CELL_SIZE);
    for (let dmz = -1; dmz <= 1; dmz++) {
      for (let dmx = -1; dmx <= 1; dmx++) {
        const p = getMacroCellPoi(mx0 + dmx, mz0 + dmz, regionId);
        if (p && p.type === 'hazard') {
          const dx = x - p.x;
          const dz = z - p.z;
          if (dx * dx + dz * dz < p.radius * p.radius) {
            return 4;
          }
        }
      }
    }
  }

  if (domBiome === 'maranjab') {
    const saltMask = fbm2D(x * 0.003, z * 0.003, s + 211, 2);
    if (saltMask < 0.5 && height < 1.6) {
      const wet = valueNoise2D(x * 0.014, z * 0.014, s + 613);
      return wet > 0.72 ? 4 : 3; // wet salt vs dry salt crust
    }
    return height > 3.2 ? 0 : 1;
  }

  if (domBiome === 'kaluts') {
    if (slope > 0.34 || height > 4.2) return 5; // صخره و کلوت
    const gravel = valueNoise2D(x * 0.018, z * 0.018, s + 333);
    return gravel > 0.45 ? 2 : 1;
  }

  if (domBiome === 'rig_jenn') {
    if (height > 5.4 || slope > 0.25) return 0; // ماسه‌ی نرم (deep barchan sand)
    return 1; // firm sand in inter-dune troughs
  }

  // Dasht-e Lut
  if (slope > 0.45) return 5;
  const gravelMask = fbm2D(x * 0.005, z * 0.005, s + 809, 2);
  if (height > 4.6) return 0; // soft sand on tall dunes
  if (gravelMask < 0.52 && height < 3.0) return 2; // gravel / hamada
  return 1; // firm sand
}

export function getTerrainColorRGB(
  x: number,
  z: number,
  height: number,
  slope: number,
  surface: SurfaceId,
  regionId: RegionId,
): [number, number, number] {
  const def = SURFACES[surface];
  let r = ((def.colorHex >> 16) & 255) / 255;
  let g = ((def.colorHex >> 8) & 255) / 255;
  let b = (def.colorHex & 255) / 255;

  // Fine sand grain / wind ripple variation (±7%)
  const ripple = Math.sin((x * 0.28 + z * 0.14) + valueNoise2D(x * 0.05, z * 0.05, 991) * 3.0) * 0.025;
  const micro = (valueNoise2D(x * 0.12, z * 0.12, 421) - 0.5) * 0.08 + ripple;

  // Darken steep slopes slightly and warm sun-baked ridges
  const slopeShade = 1 - Math.min(0.24, slope * 0.28);
  const heightLift = regionId === 'kaluts' && surface === 5
    ? ((Math.floor(height / 1.8) % 2 === 0) ? 0.04 : -0.04) // stratified clay bands!
    : Math.min(0.06, Math.max(-0.04, (height - 2) * 0.007));

  const mult = Math.max(0.55, Math.min(1.18, slopeShade + micro + heightLift));
  r = Math.min(1, Math.max(0, r * mult));
  g = Math.min(1, Math.max(0, g * mult));
  b = Math.min(1, Math.max(0, b * mult));
  return [r, g, b];
}

export interface ObstacleInstance {
  kind: 'rock' | 'bush';
  x: number;
  y: number;
  z: number;
  radius: number;
  scale: number;
  rotY: number;
  tint: number;
}

export const OBSTACLE_CELL_SIZE = 20;

/** Deterministic obstacle inside a 20m x 20m grid cell (zero storage required!) */
export function getCellObstacle(
  cx: number,
  cz: number,
  regionId: RegionId,
): ObstacleInstance | null {
  const region = getRegion(regionId);
  const h0 = hash2D(cx, cz, region.seed + 7717);
  const h1 = hash2D(cx, cz, region.seed + 1103);
  const h2 = hash2D(cx, cz, region.seed + 2591);
  const h3 = hash2D(cx, cz, region.seed + 4447);
  const h4 = hash2D(cx, cz, region.seed + 6199);

  const x = (cx + 0.15 + h1 * 0.7) * OBSTACLE_CELL_SIZE;
  const z = (cz + 0.15 + h2 * 0.7) * OBSTACLE_CELL_SIZE;

  const domBiome = getDominantBiome(x, z, regionId);

  // Biome-specific obstacle density
  const rockThreshold = domBiome === 'kaluts' ? 0.16 : domBiome === 'lut' ? 0.11 : domBiome === 'maranjab' ? 0.06 : 0.05;
  const bushThreshold = rockThreshold + (domBiome === 'lut' || domBiome === 'maranjab' ? 0.13 : 0.06);

  if (h0 > bushThreshold) return null;

  // Keep spawn area, POIs (authored & procedural), and the main dirt trail obstacle-free!
  if (x * x + z * z < 36 * 36) return null;
  if (distanceToTrail(x, z, region) < 12) return null;
  for (let i = 0; i < region.pois.length; i++) {
    const p = region.pois[i];
    if (p.type === 'hazard') continue;
    const dx = x - p.x;
    const dz = z - p.z;
    if (dx * dx + dz * dz < 26 * 26) return null;
  }
  const mx0 = Math.floor(x / POI_MACRO_CELL_SIZE);
  const mz0 = Math.floor(z / POI_MACRO_CELL_SIZE);
  for (let dmz = -1; dmz <= 1; dmz++) {
    for (let dmx = -1; dmx <= 1; dmx++) {
      const p = getMacroCellPoi(mx0 + dmx, mz0 + dmz, regionId);
      if (p && p.type !== 'hazard') {
        const dx = x - p.x;
        const dz = z - p.z;
        if (dx * dx + dz * dz < 26 * 26) return null;
      }
    }
  }

  const y = getTerrainHeight(x, z, regionId);
  const kind: 'rock' | 'bush' = h0 < rockThreshold ? 'rock' : 'bush';
  const scale = kind === 'rock' ? 0.85 + h3 * 1.35 : 0.8 + h3 * 0.9;
  const radius = kind === 'rock' ? 1.15 * scale : 0.95 * scale;

  return {
    kind,
    x,
    y,
    z,
    radius,
    scale,
    rotY: h4 * Math.PI * 2,
    tint: 0.86 + h3 * 0.24,
  };
}

/** Query nearby obstacles around (x, z) for physics collision */
export function getNearbyObstacles(
  x: number,
  z: number,
  regionId: RegionId,
  cellRadius = 1,
): ObstacleInstance[] {
  const cx0 = Math.floor(x / OBSTACLE_CELL_SIZE);
  const cz0 = Math.floor(z / OBSTACLE_CELL_SIZE);
  const out: ObstacleInstance[] = [];
  for (let dz = -cellRadius; dz <= cellRadius; dz++) {
    for (let dx = -cellRadius; dx <= cellRadius; dx++) {
      const obs = getCellObstacle(cx0 + dx, cz0 + dz, regionId);
      if (obs) out.push(obs);
    }
  }
  return out;
}

export interface SolidCollider {
  kind: 'rock' | 'ruin' | 'camp' | 'oasis' | 'fuel' | 'viewpoint';
  x: number;
  z: number;
  radius: number;
}

/** Query all solid colliders (boulders + solid POI structures) near (x, z) */
export function getNearbySolidColliders(
  x: number,
  z: number,
  regionId: RegionId,
  queryRadius = 45,
): SolidCollider[] {
  const out: SolidCollider[] = [];
  const cellRad = Math.max(1, Math.ceil(queryRadius / OBSTACLE_CELL_SIZE));
  const obstacles = getNearbyObstacles(x, z, regionId, cellRad);
  for (let i = 0; i < obstacles.length; i++) {
    const obs = obstacles[i];
    if (obs.kind === 'rock') {
      out.push({ kind: 'rock', x: obs.x, z: obs.z, radius: obs.radius });
    }
  }

  const pois = getPoisInRadius(x, z, queryRadius, regionId);
  for (let i = 0; i < pois.length; i++) {
    const p = pois[i];
    if (p.type === 'hazard' || p.type === 'destination') continue;
    if (p.type === 'camp') {
      // Offset tent collider so player never spawns inside it at (0, 0)
      out.push({ kind: 'camp', x: p.x + 8, z: p.z - 6, radius: 2.6 });
    } else if (p.type === 'landmark') {
      out.push({ kind: 'ruin', x: p.x, z: p.z, radius: 2.1 });
    } else if (p.type === 'oasis') {
      out.push({ kind: 'oasis', x: p.x + 4.5, z: p.z + 3.5, radius: 1.7 });
    } else if (p.type === 'fuel') {
      out.push({ kind: 'fuel', x: p.x + 3.5, z: p.z, radius: 1.3 });
    } else if (p.type === 'viewpoint') {
      out.push({ kind: 'viewpoint', x: p.x - 4, z: p.z - 4, radius: 1.5 });
    }
  }

  return out;
}
