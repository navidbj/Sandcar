import React, { useEffect, useRef } from 'react';
import { getRegion } from '../game/regions';
import { getSurfaceType, getTerrainColorRGB, getTerrainSlopeAndNormal } from '../game/terrain';
import type { RegionId, Vec2 } from '../game/types';

export interface FogRevealZone {
  x: number;
  z: number;
  radius: number;
}

interface MinimapProps {
  regionId: RegionId;
  carX: number;
  carZ: number;
  heading: number;
  collectedPoiIds: string[];
  revealZones: FogRevealZone[];
  customWaypoint: Vec2 | null;
  onOpenFullMap: () => void;
}

const MAP_PX = 108;
const VIEW_RANGE_METERS = 340; // radius shown on minimap

export const Minimap: React.FC<MinimapProps> = ({
  regionId,
  carX,
  carZ,
  heading,
  collectedPoiIds,
  revealZones,
  customWaypoint,
  onOpenFullMap,
}) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const lastDrawRef = useRef<number>(0);

  useEffect(() => {
    const now = performance.now();
    // Redraw at ~3Hz to keep mobile CPU super low
    if (now - lastDrawRef.current < 300) return;
    lastDrawRef.current = now;

    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const region = getRegion(regionId);
    const half = MAP_PX / 2;
    const scale = half / VIEW_RANGE_METERS;
    const sinH = Math.sin(heading);
    const cosH = Math.cos(heading);

    // 1. Render sampled topographic terrain grid rotated so vehicle nose points UP
    const step = 4; // 27x27 sample grid for silky speed
    ctx.fillStyle = '#19120C';
    ctx.fillRect(0, 0, MAP_PX, MAP_PX);

    for (let py = 0; py < MAP_PX; py += step) {
      for (let px = 0; px < MAP_PX; px += step) {
        const dxScreen = px + step * 0.5 - half;
        const dyScreen = py + step * 0.5 - half;
        if (dxScreen * dxScreen + dyScreen * dyScreen > half * half) continue;

        // Screen right = vehicle right, Screen up (-dy) = vehicle forward
        const rightDist = dxScreen / scale;
        const fwdDist = -dyScreen / scale;
        const wx = carX + cosH * rightDist - sinH * fwdDist;
        const wz = carZ - sinH * rightDist - cosH * fwdDist;

        // Check Fog of War visibility
        let revealed = Math.hypot(wx - carX, wz - carZ) < 155;
        if (!revealed) {
          for (let i = 0; i < revealZones.length; i++) {
            const z = revealZones[i];
            const ddx = wx - z.x;
            const ddz = wz - z.z;
            if (ddx * ddx + ddz * ddz < z.radius * z.radius) {
              revealed = true;
              break;
            }
          }
        }

        if (!revealed) {
          ctx.fillStyle = '#231B15';
          ctx.fillRect(px, py, step, step);
          continue;
        }

        const info = getTerrainSlopeAndNormal(wx, wz, regionId, 8);
        const surf = getSurfaceType(wx, wz, info.height, info.slope, regionId);
        const [r, g, b] = getTerrainColorRGB(wx, wz, info.height, info.slope, surf, regionId);
        ctx.fillStyle = `rgb(${Math.round(r * 215)},${Math.round(g * 200)},${Math.round(b * 185)})`;
        ctx.fillRect(px, py, step, step);
      }
    }

    // Helper: convert world (wx, wz) -> rotated minimap screen coordinates
    const worldToMini = (wx: number, wz: number): { sx: number; sy: number; dist: number } => {
      const dx = wx - carX;
      const dz = wz - carZ;
      const right = dx * cosH - dz * sinH;
      const fwd = -dx * sinH - dz * cosH;
      return {
        sx: half + right * scale,
        sy: half - fwd * scale,
        dist: Math.hypot(dx, dz),
      };
    };

    // 2. Draw subtle dashed trail path
    ctx.save();
    ctx.strokeStyle = 'rgba(255, 248, 245, 0.42)';
    ctx.lineWidth = 1.3;
    ctx.setLineDash([3, 3]);
    ctx.beginPath();
    region.trailPoints.forEach((pt, idx) => {
      const p = worldToMini(pt.x, pt.z);
      if (idx === 0) ctx.moveTo(p.sx, p.sy);
      else ctx.lineTo(p.sx, p.sy);
    });
    ctx.stroke();
    ctx.restore();

    // 3. Draw POIs (clamped to rim for destination / custom waypoint)
    for (const poi of region.pois) {
      if (poi.type === 'fuel' && collectedPoiIds.includes(poi.id)) continue;
      const pos = worldToMini(poi.x, poi.z);
      const isTarget = poi.type === 'destination';
      const inside = Math.hypot(pos.sx - half, pos.sy - half) <= half - 6;
      if (!inside && !isTarget) continue;

      let sx = pos.sx;
      let sy = pos.sy;
      if (!inside) {
        const ang = Math.atan2(sy - half, sx - half);
        sx = half + Math.cos(ang) * (half - 7);
        sy = half + Math.sin(ang) * (half - 7);
      }

      ctx.beginPath();
      if (poi.type === 'fuel' || poi.type === 'oasis') {
        ctx.fillStyle = '#45D4CB';
        ctx.arc(sx, sy, 3.5, 0, Math.PI * 2);
      } else if (poi.type === 'hazard') {
        ctx.fillStyle = '#E5C187';
        ctx.arc(sx, sy, 3.2, 0, Math.PI * 2);
      } else if (poi.type === 'destination') {
        ctx.fillStyle = '#FF6B3D';
        ctx.arc(sx, sy, 4.4, 0, Math.PI * 2);
      } else {
        ctx.fillStyle = '#FDD79C';
        ctx.arc(sx, sy, 3.2, 0, Math.PI * 2);
      }
      ctx.fill();
      ctx.strokeStyle = '#19120C';
      ctx.lineWidth = 1.2;
      ctx.stroke();
    }

    // Custom waypoint pin
    if (customWaypoint) {
      const wp = worldToMini(customWaypoint.x, customWaypoint.z);
      const inside = Math.hypot(wp.sx - half, wp.sy - half) <= half - 6;
      let sx = wp.sx;
      let sy = wp.sy;
      if (!inside) {
        const ang = Math.atan2(sy - half, sx - half);
        sx = half + Math.cos(ang) * (half - 7);
        sy = half + Math.sin(ang) * (half - 7);
      }
      ctx.fillStyle = '#FFB59B';
      ctx.strokeStyle = '#19120C';
      ctx.lineWidth = 1.4;
      ctx.beginPath();
      ctx.arc(sx, sy, 4, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
    }

    // 4. Center vehicle triangle pointing North/Up
    ctx.save();
    ctx.translate(half, half);
    ctx.fillStyle = '#FFF8F5';
    ctx.strokeStyle = '#973305';
    ctx.lineWidth = 1.6;
    ctx.beginPath();
    ctx.moveTo(0, -6.5);
    ctx.lineTo(5, 5.5);
    ctx.lineTo(0, 3);
    ctx.lineTo(-5, 5.5);
    ctx.closePath();
    ctx.fill();
    ctx.stroke();
    ctx.restore();
  }, [regionId, carX, carZ, heading, collectedPoiIds, revealZones, customWaypoint]);

  return (
    <button
      type="button"
      onClick={(e) => {
        e.currentTarget.blur();
        onOpenFullMap();
      }}
      tabIndex={-1}
      aria-label="باز کردن نقشه کامل کویر"
      title="باز کردن نقشه کامل (M)"
      className="pointer-events-auto relative rounded-full overflow-hidden border-2 border-[#57423B] bg-[#261E18] shadow-md hover:border-[#E5C187] transition-colors cursor-pointer shrink-0"
      style={{ width: MAP_PX, height: MAP_PX }}
    >
      <canvas ref={canvasRef} width={MAP_PX} height={MAP_PX} className="block w-full h-full" />
      <span className="absolute bottom-1 left-1/2 -translate-x-1/2 bg-[#19120C]/90 text-[#EFE0D6] text-[9px] font-semibold px-1.5 py-0.5 rounded border border-[#57423B]">
        نقشه
      </span>
    </button>
  );
};
