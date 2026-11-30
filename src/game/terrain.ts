import { getRegion, SURFACES } from './regions';
import type { RegionDef, RegionId, SurfaceId } from './types';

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

/** Smooth flattening factor (0 = flat pad at POI/spawn, 1 = natural terrain) */
function poiFlattenFactor(x: number, z: number, region: RegionDef): number {
  let factor = 1;
  for (let i = 0; i < region.pois.length; i++) {
    const p = region.pois[i];
    if (p.type === 'hazard') continue;
    const dx = x - p.x;
    const dz = z - p.z;
    const dist = Math.sqrt(dx * dx + dz * dz);
    const pad = p.type === 'camp' || p.type === 'destination' ? 14 : 11;
    const blend = 18;
    if (dist < pad) return 0;
    if (dist < pad + blend) {
      const f = smoothstep((dist - pad) / blend);
      if (f < factor) factor = f;
    }
  }
  return factor;
}

export function getTerrainHeight(x: number, z: number, regionId: RegionId): number {
  const region = getRegion(regionId);
  const s = region.seed;
  const flat = poiFlattenFactor(x, z, region);
  const trailDist = distanceToTrail(x, z, region);
  // Trail gently tames extreme peaks so players always have a drivable expedition corridor
  const trailTame = trailDist < 18 ? 0.35 + 0.65 * smoothstep(Math.max(0, (trailDist - 5) / 13)) : 1;

  let h = 0;

  if (regionId === 'lut') {
    // Wind-stretched desert dunes + broad gravel hamada basins + visible rolling ridges
    const warp = (valueNoise2D(x * 0.005, z * 0.005, s + 19) - 0.5) * 38;
    const broad = fbm2D((x + warp) * 0.0055, z * 0.0042, s, 3);
    const duneWave = barchanProfile(x * 0.011 + z * 0.0055 + warp * 0.016);
    const basin = fbm2D(x * 0.0032, z * 0.0032, s + 501, 2);
    const duneMask = 0.35 + 0.65 * smoothstep(Math.max(0, Math.min(1, (basin - 0.32) / 0.38)));
    h = (broad - 0.32) * 11.5 + duneWave * 9.5 * duneMask;
  } else if (regionId === 'kaluts') {
    // Ridged clay yardangs with terraced erosion steps & narrow corridors
    const warpX = (valueNoise2D(x * 0.0055, z * 0.0055, s + 7) - 0.5) * 26;
    const ridge = ridged2D((x + warpX) * 0.0095, z * 0.0038, s, 3);
    const rawWall = Math.max(0, ridge - 0.3) * 21.5;
    // Terraced erosion steps blended with smooth slope
    const stepSize = 2.5;
    const stepped = Math.floor(rawWall / stepSize) * stepSize;
    const terraced = rawWall * 0.45 + stepped * 0.55;
    const valleyFloor = (fbm2D(x * 0.006, z * 0.006, s + 88, 2) - 0.5) * 3.0;
    h = valleyFloor + terraced * trailTame;
  } else if (regionId === 'maranjab') {
    // Low salt lake basin + scattered rolling dunes along flanks
    const saltMask = fbm2D(x * 0.0038, z * 0.0038, s + 211, 2);
    const duneMask = smoothstep(Math.max(0, Math.min(1, (saltMask - 0.42) / 0.32)));
    const dunes = fbm2D(x * 0.011, z * 0.0085, s, 3) * 9.0 * duneMask;
    const micro = (valueNoise2D(x * 0.025, z * 0.025, s + 77) - 0.5) * 0.45;
    h = dunes + micro;
  } else {
    // Rig-e Jenn: Tall asymmetrical barchan crescent dunes + wind corridors
    const warp = (fbm2D(x * 0.004, z * 0.004, s + 31, 2) - 0.5) * 52;
    const u = x * 0.011 + z * 0.0075 + warp * 0.018;
    const v = x * 0.0055 - z * 0.0085 + warp * 0.01;
    const crescent = barchanProfile(u) * (0.65 + 0.35 * Math.sin(v * Math.PI * 2));
    const macro = fbm2D(x * 0.0035, z * 0.0035, s + 409, 3) * 7.5;
    h = macro + crescent * 13.5 * (0.55 + 0.45 * trailTame);
  }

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

  // Hazard zones for wet salt marshes in Maranjab & Rig-e Jenn
  if (regionId === 'maranjab' || regionId === 'rig_jenn') {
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
  }

  if (regionId === 'maranjab') {
    const saltMask = fbm2D(x * 0.003, z * 0.003, s + 211, 2);
    if (saltMask < 0.5 && height < 1.6) {
      const wet = valueNoise2D(x * 0.014, z * 0.014, s + 613);
      return wet > 0.72 ? 4 : 3; // wet salt vs dry salt crust
    }
    return height > 3.2 ? 0 : 1;
  }

  if (regionId === 'kaluts') {
    if (slope > 0.34 || height > 4.2) return 5; // صخره و کلوت
    const gravel = valueNoise2D(x * 0.018, z * 0.018, s + 333);
    return gravel > 0.45 ? 2 : 1;
  }

  if (regionId === 'rig_jenn') {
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

  // Region-specific obstacle density
  const rockThreshold = regionId === 'kaluts' ? 0.16 : regionId === 'lut' ? 0.11 : regionId === 'maranjab' ? 0.06 : 0.05;
  const bushThreshold = rockThreshold + (regionId === 'lut' || regionId === 'maranjab' ? 0.13 : 0.06);

  if (h0 > bushThreshold) return null;

  const h1 = hash2D(cx, cz, region.seed + 1103);
  const h2 = hash2D(cx, cz, region.seed + 2591);
  const h3 = hash2D(cx, cz, region.seed + 4447);
  const h4 = hash2D(cx, cz, region.seed + 6199);

  const x = (cx + 0.15 + h1 * 0.7) * OBSTACLE_CELL_SIZE;
  const z = (cz + 0.15 + h2 * 0.7) * OBSTACLE_CELL_SIZE;

  // Keep spawn area, POIs, and the main dirt trail obstacle-free!
  if (x * x + z * z < 36 * 36) return null;
  if (distanceToTrail(x, z, region) < 12) return null;
  for (let i = 0; i < region.pois.length; i++) {
    const p = region.pois[i];
    if (p.type === 'hazard') continue;
    const dx = x - p.x;
    const dz = z - p.z;
    if (dx * dx + dz * dz < 26 * 26) return null;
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
