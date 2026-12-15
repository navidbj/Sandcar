import React, { useEffect, useRef } from 'react';
import { getRegion } from '../game/regions';
import {
  getPoisInRadius,
  getSurfaceType,
  getTerrainColorRGB,
  getTerrainSlopeAndNormal,
} from '../game/terrain';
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

    // 3. Draw POIs (authored + endless procedural POIs, clamped to rim for destination)
    const minimapPois = getPoisInRadius(carX, carZ, VIEW_RANGE_METERS + 40, regionId);
    const destPoi = region.pois.find((p) => p.type === 'destination');
    if (destPoi && !minimapPois.some((p) => p.id === destPoi.id)) {
      minimapPois.push(destPoi);
    }
    for (const poi of minimapPois) {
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

    // 4. Center explorer vehicle arrow (Explorer Red-Orange #D9534F with white border)
    ctx.save();
    ctx.translate(half, half);
    ctx.fillStyle = '#D9534F';
    ctx.strokeStyle = '#FFFFFF';
    ctx.lineWidth = 1.6;
    ctx.beginPath();
    ctx.moveTo(0, -7);
    ctx.lineTo(5.5, 5.5);
    ctx.lineTo(0, 2.5);
    ctx.lineTo(-5.5, 5.5);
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
      className="pointer-events-auto relative w-[108px] h-[108px] lg:w-[128px] lg:h-[128px] rounded-full cursor-pointer shrink-0 p-0 bg-transparent border-0 drop-shadow-lg group"
    >
      {/* Live circular topographic map canvas inset inside bronze bezel */}
      <div className="absolute inset-[10%] rounded-full overflow-hidden bg-[#19120C]">
        <canvas ref={canvasRef} width={MAP_PX} height={MAP_PX} className="block w-full h-full" />
      </div>

      {/* Astrolabe Bronze Compass Frame SVG Overlay (from HUD Assets spec) */}
      <svg
        viewBox="0 0 220 220"
        className="absolute inset-0 w-full h-full pointer-events-none"
        aria-hidden="true"
      >
        <defs>
          <radialGradient id="knBronzeBezel" cx="50%" cy="50%" r="50%">
            <stop offset="76%" stopColor="#8C6D3F" />
            <stop offset="92%" stopColor="#5C4422" />
            <stop offset="100%" stopColor="#3B2A12" />
          </radialGradient>
        </defs>
        {/* Sculpted outer bronze bezel ring (hollow center via evenodd) */}
        <path
          fillRule="evenodd"
          d="M110,5 A105,105 0 1,0 110,215 A105,105 0 1,0 110,5 Z M110,21 A89,89 0 1,1 110,199 A89,89 0 1,1 110,21 Z"
          fill="url(#knBronzeBezel)"
          stroke="#2A1D0B"
          strokeWidth="3.5"
        />
        {/* Inner engraved dashed gold compass degree ring */}
        <circle
          cx="110"
          cy="110"
          r="94"
          fill="none"
          stroke="#C5A059"
          strokeWidth="2"
          strokeDasharray="3 6"
          strokeOpacity="0.9"
        />
        {/* Subtle cardinal rivets at N/E/S/W */}
        <circle cx="110" cy="13" r="3" fill="#C5A059" stroke="#2A1D0B" strokeWidth="1" />
        <circle cx="207" cy="110" r="2.6" fill="#C5A059" stroke="#2A1D0B" strokeWidth="1" />
        <circle cx="13" cy="110" r="2.6" fill="#C5A059" stroke="#2A1D0B" strokeWidth="1" />
        {/* Bottom dark bronze engraved badge plate */}
        <rect
          x="74"
          y="186"
          width="72"
          height="24"
          rx="11"
          fill="#2A1D0B"
          stroke="#C5A059"
          strokeWidth="2"
        />
        <text
          x="110"
          y="202"
          fill="#F5E6CC"
          fontSize="13"
          fontWeight="800"
          textAnchor="middle"
          fontFamily="Vazirmatn, sans-serif"
        >
          نقشه
        </text>
      </svg>
    </button>
  );
};
