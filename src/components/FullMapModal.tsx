import React, { useEffect, useRef } from 'react';
import { getRegion } from '../game/regions';
import { getSurfaceType, getTerrainColorRGB, getTerrainSlopeAndNormal } from '../game/terrain';
import type { RegionId, Vec2 } from '../game/types';
import type { FogRevealZone } from './Minimap';

interface FullMapModalProps {
  regionId: RegionId;
  carX: number;
  carZ: number;
  heading: number;
  collectedPoiIds: string[];
  revealZones: FogRevealZone[];
  customWaypoint: Vec2 | null;
  onSetWaypoint: (wp: Vec2 | null) => void;
  onClose: () => void;
}

const W = 460;
const H = 310;
const WORLD_MIN_X = -650;
const WORLD_MAX_X = 650;
const WORLD_MIN_Z = -2000;
const WORLD_MAX_Z = 200;

export const FullMapModal: React.FC<FullMapModalProps> = ({
  regionId,
  carX,
  carZ,
  heading,
  collectedPoiIds,
  revealZones,
  customWaypoint,
  onSetWaypoint,
  onClose,
}) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const region = getRegion(regionId);

  const worldToCanvas = (wx: number, wz: number) => ({
    cx: ((wx - WORLD_MIN_X) / (WORLD_MAX_X - WORLD_MIN_X)) * W,
    cy: ((wz - WORLD_MIN_Z) / (WORLD_MAX_Z - WORLD_MIN_Z)) * H,
  });

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    ctx.fillStyle = '#1E1712';
    ctx.fillRect(0, 0, W, H);

    const cell = 6;
    for (let py = 0; py < H; py += cell) {
      const wz = WORLD_MIN_Z + ((py + cell * 0.5) / H) * (WORLD_MAX_Z - WORLD_MIN_Z);
      for (let px = 0; px < W; px += cell) {
        const wx = WORLD_MIN_X + ((px + cell * 0.5) / W) * (WORLD_MAX_X - WORLD_MIN_X);

        let revealed = Math.hypot(wx - carX, wz - carZ) < 220;
        if (!revealed) {
          for (let i = 0; i < revealZones.length; i++) {
            const z = revealZones[i];
            if ((wx - z.x) ** 2 + (wz - z.z) ** 2 < z.radius * z.radius) {
              revealed = true;
              break;
            }
          }
        }

        const info = getTerrainSlopeAndNormal(wx, wz, regionId, 12);
        const surf = getSurfaceType(wx, wz, info.height, info.slope, regionId);
        const [r, g, b] = getTerrainColorRGB(wx, wz, info.height, info.slope, surf, regionId);
        const dim = revealed ? 1.0 : 0.36;
        ctx.fillStyle = `rgb(${Math.round(r * 215 * dim)},${Math.round(g * 200 * dim)},${Math.round(b * 182 * dim)})`;
        ctx.fillRect(px, py, cell, cell);
      }
    }

    // Subtle topographic grid lines
    ctx.strokeStyle = 'rgba(239, 224, 214, 0.08)';
    ctx.lineWidth = 1;
    for (let gx = 46; gx < W; gx += 46) {
      ctx.beginPath();
      ctx.moveTo(gx, 0);
      ctx.lineTo(gx, H);
      ctx.stroke();
    }
    for (let gy = 50; gy < H; gy += 50) {
      ctx.beginPath();
      ctx.moveTo(0, gy);
      ctx.lineTo(W, gy);
      ctx.stroke();
    }

    // Expedition trail polyline
    ctx.save();
    ctx.strokeStyle = 'rgba(255, 248, 245, 0.6)';
    ctx.lineWidth = 2;
    ctx.setLineDash([6, 4]);
    ctx.beginPath();
    region.trailPoints.forEach((pt, idx) => {
      const p = worldToCanvas(pt.x, pt.z);
      if (idx === 0) ctx.moveTo(p.cx, p.cy);
      else ctx.lineTo(p.cx, p.cy);
    });
    ctx.stroke();
    ctx.restore();

    // POIs
    ctx.font = '600 10px Vazirmatn, sans-serif';
    ctx.textAlign = 'center';
    for (const poi of region.pois) {
      const p = worldToCanvas(poi.x, poi.z);
      const collected = collectedPoiIds.includes(poi.id);

      if (poi.type === 'hazard') {
        const radPx = (poi.radius / (WORLD_MAX_X - WORLD_MIN_X)) * W;
        ctx.fillStyle = 'rgba(229, 193, 135, 0.2)';
        ctx.strokeStyle = 'rgba(229, 193, 135, 0.65)';
        ctx.lineWidth = 1.2;
        ctx.beginPath();
        ctx.arc(p.cx, p.cy, radPx, 0, Math.PI * 2);
        ctx.fill();
        ctx.stroke();
      }

      ctx.beginPath();
      if (poi.type === 'fuel') {
        ctx.fillStyle = collected ? '#57423B' : '#45D4CB';
        ctx.arc(p.cx, p.cy, 5, 0, Math.PI * 2);
      } else if (poi.type === 'oasis') {
        ctx.fillStyle = '#83D4CF';
        ctx.arc(p.cx, p.cy, 5.5, 0, Math.PI * 2);
      } else if (poi.type === 'destination') {
        ctx.fillStyle = '#FF6B3D';
        ctx.arc(p.cx, p.cy, 6.5, 0, Math.PI * 2);
      } else if (poi.type === 'viewpoint' || poi.type === 'landmark') {
        ctx.fillStyle = '#E5C187';
        ctx.arc(p.cx, p.cy, 5, 0, Math.PI * 2);
      } else if (poi.type === 'camp') {
        ctx.fillStyle = '#FFF8F5';
        ctx.arc(p.cx, p.cy, 5, 0, Math.PI * 2);
      } else {
        ctx.fillStyle = '#E5C187';
        ctx.arc(p.cx, p.cy, 4, 0, Math.PI * 2);
      }
      ctx.fill();
      ctx.strokeStyle = '#19120C';
      ctx.lineWidth = 1.5;
      ctx.stroke();

      ctx.fillStyle = collected && poi.type === 'fuel' ? 'rgba(223,192,182,0.5)' : '#FFF8F5';
      ctx.fillText(poi.nameFa, p.cx, p.cy - 9);
    }

    // Custom waypoint
    if (customWaypoint) {
      const wp = worldToCanvas(customWaypoint.x, customWaypoint.z);
      ctx.strokeStyle = '#FFB59B';
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(wp.cx, wp.cy, 8, 0, Math.PI * 2);
      ctx.stroke();
      ctx.fillStyle = '#B84A1E';
      ctx.beginPath();
      ctx.arc(wp.cx, wp.cy, 4, 0, Math.PI * 2);
      ctx.fill();
    }

    // Vehicle marker (Explorer Red-Orange #D9534F matching minimap)
    const vp = worldToCanvas(carX, carZ);
    ctx.save();
    ctx.translate(vp.cx, vp.cy);
    ctx.rotate(-heading);
    ctx.fillStyle = '#D9534F';
    ctx.strokeStyle = '#FFFFFF';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(0, -8);
    ctx.lineTo(6, 6);
    ctx.lineTo(0, 3);
    ctx.lineTo(-6, 6);
    ctx.closePath();
    ctx.fill();
    ctx.stroke();
    ctx.restore();
  }, [regionId, region, carX, carZ, heading, collectedPoiIds, revealZones, customWaypoint]);

  const handleCanvasClick = (e: React.MouseEvent<HTMLCanvasElement>) => {
    const rect = e.currentTarget.getBoundingClientRect();
    const nx = (e.clientX - rect.left) / rect.width;
    const ny = (e.clientY - rect.top) / rect.height;
    const wx = WORLD_MIN_X + nx * (WORLD_MAX_X - WORLD_MIN_X);
    const wz = WORLD_MIN_Z + ny * (WORLD_MAX_Z - WORLD_MIN_Z);
    onSetWaypoint({ x: wx, z: wz });
  };

  return (
    <div
      className="fixed inset-0 z-40 flex items-center justify-center bg-[#130D08]/85 p-3 safe-pad"
      role="dialog"
      aria-modal="true"
      aria-label="نقشه کامل اکسپدیشن"
    >
      <div className="hud-panel-solid rounded-2xl w-full max-w-3xl max-h-[94dvh] flex flex-col overflow-hidden shadow-2xl">
        <div className="flex items-center justify-between px-4 py-2.5 border-b border-[#57423B] bg-[#211A14]">
          <div className="flex items-center gap-2.5">
            <h2 className="text-base font-bold text-[#FFF8F5]">
              نقشه اکسپدیشن — {region.nameFa}
            </h2>
            <span className="text-xs text-[#DFC0B6] hidden sm:inline">
              روی نقشه بزن تا نقطه هدف قطب‌نما تنظیم شود
            </span>
          </div>
          <div className="flex items-center gap-2">
            {customWaypoint && (
              <button
                type="button"
                onClick={() => onSetWaypoint(null)}
                className="px-2.5 py-1 rounded-lg text-xs font-semibold bg-[#302822] text-[#FFB59B] border border-[#57423B] hover:border-[#B84A1E] cursor-pointer"
              >
                حذف نشانگر
              </button>
            )}
            <button
              type="button"
              onClick={onClose}
              className="px-3 py-1 rounded-lg text-xs font-bold bg-[#973305] text-[#FFFFFF] hover:bg-[#B84A1E] cursor-pointer"
            >
              بستن (M)
            </button>
          </div>
        </div>

        <div className="flex-1 min-h-0 flex flex-col sm:flex-row gap-3 p-3 overflow-auto kn-scroll">
          <div className="flex-1 min-w-0 flex items-center justify-center bg-[#130D08] rounded-xl border border-[#57423B] p-1.5">
            <canvas
              ref={canvasRef}
              width={W}
              height={H}
              onClick={handleCanvasClick}
              className="block max-w-full max-h-[62dvh] w-auto h-auto rounded-lg cursor-crosshair"
              style={{ aspectRatio: `${W} / ${H}` }}
            />
          </div>

          <div className="sm:w-52 shrink-0 flex flex-col justify-between gap-2 text-xs">
            <div className="space-y-2">
              <div className="font-bold text-[#E5C187] text-[13px]">راهنمای علائم</div>
              <div className="grid grid-cols-2 sm:grid-cols-1 gap-1.5 text-[#EFE0D6]">
                <div className="flex items-center gap-2">
                  <span className="w-2.5 h-2.5 rounded-full bg-[#45D4CB] inline-block shrink-0" />
                  <span>انبار سوخت فیروزه‌ای (+۲۲ لیتر)</span>
                </div>
                <div className="flex items-center gap-2">
                  <span className="w-2.5 h-2.5 rounded-full bg-[#83D4CF] inline-block shrink-0" />
                  <span>چاه آب / واحه (خنک‌کردن موتور)</span>
                </div>
                <div className="flex items-center gap-2">
                  <span className="w-2.5 h-2.5 rounded-full bg-[#E5C187] inline-block shrink-0" />
                  <span>نقطه دیدبانی / منطقه خطر</span>
                </div>
                <div className="flex items-center gap-2">
                  <span className="w-2.5 h-2.5 rounded-full bg-[#FF6B3D] inline-block shrink-0" />
                  <span>کمپ مقصد اکسپدیشن</span>
                </div>
                <div className="flex items-center gap-2">
                  <span className="w-2.5 h-2.5 rounded-full bg-[#FFF8F5] inline-block shrink-0" />
                  <span>موقعیت خودروی ۴×۴ شما</span>
                </div>
              </div>
            </div>

            <div className="p-2.5 rounded-xl bg-[#211A14] border border-[#57423B] text-[11px] text-[#DFC0B6] leading-relaxed">
              خط‌چین سفید مسیر طبیعی مسیل را نشان می‌دهد؛ مسیر امن‌تر و کم‌مصرف‌تر است، اما می‌توانی میان‌بر بزنی.
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};
