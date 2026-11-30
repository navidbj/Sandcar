import React from 'react';
import { getTirePressureModifiers } from '../game/physics';
import type {
  CameraMode,
  HudSnapshot,
  RegionId,
  Vec2,
} from '../game/types';
import {
  CameraIcon,
  CompassNeedleIcon,
  FuelCanIcon,
  MapIcon,
  PauseIcon,
  ShieldIcon,
  SoundIcon,
  SunMoonIcon,
  TempGaugeIcon,
} from './Icons';
import { Minimap, type FogRevealZone } from './Minimap';

export interface TouchInputHandlers {
  onSteerLeft: (pressed: boolean) => void;
  onSteerRight: (pressed: boolean) => void;
  onThrottle: (pressed: boolean) => void;
  onBrake: (pressed: boolean) => void;
  onHandbrake: (pressed: boolean) => void;
}

interface GameHudProps {
  hud: HudSnapshot;
  regionId: RegionId;
  cameraMode: CameraMode;
  muted: boolean;
  collectedPoiIds: string[];
  revealZones: FogRevealZone[];
  customWaypoint: Vec2 | null;
  touchActive: {
    left: boolean;
    right: boolean;
    gas: boolean;
    brake: boolean;
    handbrake: boolean;
  };
  touchHandlers: TouchInputHandlers;
  onToggle4L: () => void;
  onToggleDiffLock: () => void;
  onCycleTirePressure: () => void;
  onTriggerRecovery: () => void;
  onCycleCamera: () => void;
  onCycleTimeOfDay: () => void;
  onToggleMute: () => void;
  onOpenFullMap: () => void;
  onPause: () => void;
}

const CAMERA_LABELS: Record<CameraMode, string> = {
  chase: 'عقب',
  hood: 'کاپوت',
  overhead: 'بالا',
  cabin: 'جانبی',
};

function getCardinalLabel(headingRad: number): string {
  // heading 0 = North (-Z), +PI/2 = West (-X), -PI/2 = East (+X), PI = South (+Z)
  const deg = ((-headingRad * 180) / Math.PI + 360) % 360;
  if (deg >= 337.5 || deg < 22.5) return 'ش';
  if (deg < 67.5) return 'ش‌شر';
  if (deg < 112.5) return 'شر';
  if (deg < 157.5) return 'ج‌شر';
  if (deg < 202.5) return 'ج';
  if (deg < 247.5) return 'ج‌غ';
  if (deg < 292.5) return 'غ';
  return 'ش‌غ';
}

function bindTouchHold(cb: (pressed: boolean) => void) {
  return {
    onPointerDown: (e: React.PointerEvent<HTMLButtonElement>) => {
      e.preventDefault();
      try {
        e.currentTarget.setPointerCapture(e.pointerId);
      } catch {
        // Ignore capture failures
      }
      cb(true);
    },
    onPointerUp: (e: React.PointerEvent<HTMLButtonElement>) => {
      e.preventDefault();
      cb(false);
    },
    onPointerCancel: (e: React.PointerEvent<HTMLButtonElement>) => {
      e.preventDefault();
      cb(false);
    },
    onLostPointerCapture: () => {
      cb(false);
    },
    onContextMenu: (e: React.MouseEvent) => e.preventDefault(),
  };
}

export const GameHud: React.FC<GameHudProps> = ({
  hud,
  regionId,
  cameraMode,
  muted,
  collectedPoiIds,
  revealZones,
  customWaypoint,
  touchActive,
  touchHandlers,
  onToggle4L,
  onToggleDiffLock,
  onCycleTirePressure,
  onTriggerRecovery,
  onCycleCamera,
  onCycleTimeOfDay,
  onToggleMute,
  onOpenFullMap,
  onPause,
}) => {
  const fuelPct = Math.max(0, Math.min(100, (hud.fuel / hud.maxFuel) * 100));
  const tempPct = Math.max(0, Math.min(100, ((hud.engineTemp - 45) / 75) * 100));
  const tireLabel = getTirePressureModifiers(hud.tirePressure).labelFa;
  const isNight = hud.timeOfDay > 0.78 || hud.timeOfDay < 0.2;
  const lowFuel = fuelPct < 24;

  // Target bearing indicator position along compass bar (-100%..+100%)
  const clampedBearing = Math.max(-90, Math.min(90, -hud.targetBearingDeg));
  const bearingPct = 50 + (clampedBearing / 90) * 44;

  return (
    <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-between safe-pad">
      {/* Subtle low-fuel / overheat peripheral vignette (zero backdrop-filter) */}
      {(lowFuel || hud.isOverheated || hud.sandstormPhase === 'active') && (
        <div
          className="fixed inset-0 pointer-events-none"
          style={{
            boxShadow: hud.sandstormPhase === 'active'
              ? 'inset 0 0 90px rgba(184, 133, 76, 0.45)'
              : lowFuel || hud.isOverheated
              ? 'inset 0 0 80px rgba(186, 26, 26, 0.35)'
              : undefined,
          }}
        />
      )}

      {/* TOP BAR: Right Telemetry | Center Compass | Left Utilities + Minimap */}
      <div className="flex items-start justify-between gap-2 w-full">
        {/* TOP-RIGHT (RTL start): Compact Vehicle & Survival Telemetry */}
        <div className="hud-panel rounded-xl px-2.5 py-2 w-[188px] sm:w-[216px] flex flex-col gap-1.5 shadow-md">
          {/* Speed + Gear + Surface */}
          <div className="flex items-end justify-between gap-2">
            <div className="flex items-baseline gap-1.5">
              <span
                data-testid="hud-speed"
                className="font-mono-num text-2xl sm:text-3xl font-bold leading-none text-[#FFF8F5]"
              >
                {hud.speedKmh}
              </span>
              <span className="text-[10px] text-[#DFC0B6] font-medium">کم/س</span>
            </div>

            <div className="flex items-center gap-1.5">
              <span className="text-[10px] px-1.5 py-0.5 rounded bg-[#302822] text-[#E5C187] border border-[#57423B] truncate max-w-[82px]">
                {hud.surfaceNameFa}
              </span>
              <span className="font-mono-num text-xs font-bold w-6 h-6 rounded-md bg-[#973305] text-[#FFFFFF] flex items-center justify-center">
                {hud.gear === -1 ? 'R' : hud.gear}
              </span>
            </div>
          </div>

          {/* Fuel bar */}
          <div className="space-y-0.5">
            <div className="flex items-center justify-between text-[10px]">
              <span className="flex items-center gap-1 font-semibold text-[#EFE0D6]">
                <FuelCanIcon className="w-3.5 h-3.5" />
                <span>سوخت</span>
                <span className="font-mono-num text-[#83D4CF]">{Math.round(hud.fuel)}</span>
                <span>لیتر</span>
              </span>
              <span className="text-[#DFC0B6] flex items-center gap-1">
                <span>برد</span>
                <span className="font-mono-num">~{hud.rangeEstimateKm.toFixed(1)} km</span>
              </span>
            </div>
            <div className="h-1.5 w-full rounded-full bg-[#3C332D] overflow-hidden">
              <div
                className="h-full rounded-full transition-all duration-150"
                style={{
                  width: `${fuelPct}%`,
                  backgroundColor: lowFuel ? '#BA1A1A' : '#1F7975',
                }}
              />
            </div>
          </div>

          {/* Engine Temp + Hull Health compact row */}
          <div className="grid grid-cols-2 gap-1.5 pt-0.5">
            <div className="space-y-0.5">
              <div className="flex items-center justify-between text-[10px]">
                <span className="flex items-center gap-0.5 text-[#DFC0B6]">
                  <TempGaugeIcon className="w-3 h-3" />
                  <span>دما</span>
                </span>
                <span
                  className={`font-mono-num font-semibold ${
                    hud.isOverheated ? 'text-[#FFB4AB]' : 'text-[#E5C187]'
                  }`}
                >
                  {hud.engineTemp}°
                </span>
              </div>
              <div className="h-1 w-full rounded-full bg-[#3C332D] overflow-hidden">
                <div
                  className="h-full rounded-full"
                  style={{
                    width: `${tempPct}%`,
                    backgroundColor: hud.isOverheated ? '#BA1A1A' : hud.engineTemp > 92 ? '#E5C187' : '#83D4CF',
                  }}
                />
              </div>
            </div>

            <div className="space-y-0.5">
              <div className="flex items-center justify-between text-[10px]">
                <span className="flex items-center gap-0.5 text-[#DFC0B6]">
                  <ShieldIcon className="w-3 h-3 text-[#E5C187]" />
                  <span>بدنه</span>
                </span>
                <span className="font-mono-num font-semibold text-[#EFE0D6]">
                  {hud.hullHealth}%
                </span>
              </div>
              <div className="h-1 w-full rounded-full bg-[#3C332D] overflow-hidden">
                <div
                  className="h-full rounded-full"
                  style={{
                    width: `${hud.hullHealth}%`,
                    backgroundColor: hud.hullHealth < 35 ? '#BA1A1A' : '#B84A1E',
                  }}
                />
              </div>
            </div>
          </div>

          {/* Distance, Slope, Suspension %, Coordinates (honors attached HUD copy) */}
          <div className="flex items-center justify-between text-[10px] text-[#DFC0B6] pt-0.5 border-t border-[#57423B]/60">
            <span className="tabular-nums">
              مسافت{' '}
              <strong className="font-mono-num text-[#FFF8F5]">
                {hud.distanceTraveledKm.toFixed(2)}
              </strong>{' '}
              / {hud.totalTripKm.toFixed(1)}
            </span>
            <span className="font-mono-num text-[9px] text-[#A68B82]">
              {hud.x},{hud.z}
            </span>
          </div>
          <div className="flex items-center justify-between text-[10px] text-[#DFC0B6]">
            <span>
              شیب <strong className="font-mono-num text-[#E5C187]">{hud.slopeDeg}°</strong> ·
              کمک‌فنر{' '}
              <strong className="font-mono-num text-[#E5C187]">{hud.suspensionPct}٪</strong>
            </span>
            {hud.sinkDepth > 25 && (
              <span className="text-[#FFB59B] font-bold">گیرکردن {hud.sinkDepth}٪</span>
            )}
          </div>
        </div>

        {/* TOP-CENTER: Compass Ribbon + Destination Distance + Alert Chip */}
        <div className="flex flex-col items-center gap-1.5 max-w-[270px] sm:max-w-[320px] flex-1 min-w-0">
          <div className="hud-panel rounded-xl px-3 py-1.5 w-full flex flex-col gap-1 shadow-md">
            <div className="flex items-center justify-between text-[10px]">
              <span className="flex items-center gap-1 text-[#FFF8F5] font-semibold truncate">
                <CompassNeedleIcon className="w-3.5 h-3.5 shrink-0" />
                <span className="truncate">{hud.targetLabelFa}</span>
              </span>
              <div className="flex items-center gap-2 shrink-0 mr-2">
                <span className="px-1.5 py-0.2 rounded bg-[#302822] text-[#E5C187] text-[9px] font-bold">
                  {getCardinalLabel(hud.heading)}
                </span>
                <span className="font-mono-num font-bold text-[#FFB59B]">
                  {hud.targetDistMeters >= 1000
                    ? `${(hud.targetDistMeters / 1000).toFixed(2)} km`
                    : `${hud.targetDistMeters} m`}
                </span>
              </div>
            </div>

            {/* Linear compass bearing track (diamond never obscures cardinal label) */}
            <div className="relative h-3.5 rounded-md bg-[#19120C] border border-[#57423B]/70 overflow-hidden flex items-center justify-between px-2 text-[9px] font-bold text-[#A68B82]">
              <span>غ</span>
              <span className="w-px h-2 bg-[#57423B]" />
              <span>شر</span>
              {/* Target chevron positioned along compass */}
              <div
                className="absolute top-0 bottom-0 flex items-center -translate-x-1/2 transition-all duration-100"
                style={{ left: `${bearingPct}%` }}
              >
                <span className="w-2 h-2 rotate-45 bg-[#FF6B3D] border border-[#FFF8F5]" />
              </div>
            </div>
          </div>

          {/* Warning chips (Sandstorm / Heat Zone / Overheat / Toast) */}
          {hud.sandstormPhase === 'warning' && (
            <div className="px-2.5 py-1 rounded-full bg-[#5B4314] border border-[#E5C187] text-[#FDD79C] text-[11px] font-bold shadow">
              هشدار توفان شن — {hud.sandstormTimer} ثانیه
            </div>
          )}
          {hud.sandstormPhase === 'active' && (
            <div className="px-2.5 py-1 rounded-full bg-[#5B4314] border border-[#E5C187] text-[#FDD79C] text-[11px] font-bold shadow">
              توفان شن فعال ({hud.sandstormTimer}ث)
            </div>
          )}
          {hud.inHeatZone && (
            <div className="px-2.5 py-0.5 rounded-full bg-[#93000A] border border-[#FFB4AB] text-[#FFDAD6] text-[10px] font-bold">
              منطقه داغ گندم بریان
            </div>
          )}
          {hud.toast && (
            <div
              key={hud.toast.id}
              className={`px-3 py-1 rounded-full text-[11px] font-semibold border shadow-md ${
                hud.toast.tone === 'teal'
                  ? 'bg-[#003735] border-[#83D4CF] text-[#ADFFF9]'
                  : hud.toast.tone === 'error'
                  ? 'bg-[#690005] border-[#FFB4AB] text-[#FFDAD6]'
                  : hud.toast.tone === 'terracotta'
                  ? 'bg-[#5C1A00] border-[#FFB59B] text-[#FFECE6]'
                  : 'bg-[#422C01] border-[#E5C187] text-[#FDD79C]'
              }`}
            >
              {hud.toast.textFa}
            </div>
          )}
        </div>

        {/* TOP-LEFT (RTL end): Utility Action Icons + Live Topographic Minimap */}
        <div className="flex flex-col items-end gap-1.5">
          <div className="pointer-events-auto flex items-center gap-1">
            <button
              type="button"
              tabIndex={-1}
              onClick={(e) => {
                e.currentTarget.blur();
                onOpenFullMap();
              }}
              aria-label="نقشه کامل"
              title="نقشه کامل (M)"
              className="hud-panel hover:border-[#83D4CF] w-8 h-8 rounded-lg flex items-center justify-center text-[#83D4CF] cursor-pointer"
            >
              <MapIcon className="w-4 h-4" />
            </button>

            <button
              type="button"
              tabIndex={-1}
              onClick={(e) => {
                e.currentTarget.blur();
                onCycleCamera();
              }}
              aria-label={`تغییر دوربین (${CAMERA_LABELS[cameraMode]})`}
              title="تغییر دوربین (C)"
              className="hud-panel hover:border-[#E5C187] h-8 px-2 rounded-lg flex items-center gap-1 text-[#EFE0D6] text-[10px] font-semibold cursor-pointer"
            >
              <CameraIcon className="w-3.5 h-3.5 text-[#E5C187]" />
              <span className="hidden sm:inline">{CAMERA_LABELS[cameraMode]}</span>
            </button>

            <button
              type="button"
              tabIndex={-1}
              onClick={(e) => {
                e.currentTarget.blur();
                onCycleTimeOfDay();
              }}
              aria-label="تغییر زمان روز و شب"
              title="تغییر زمان روز/غروب/شب"
              className="hud-panel hover:border-[#E5C187] w-8 h-8 rounded-lg flex items-center justify-center text-[#E5C187] cursor-pointer"
            >
              <SunMoonIcon isNight={isNight} className="w-4 h-4" />
            </button>

            <button
              type="button"
              tabIndex={-1}
              onClick={(e) => {
                e.currentTarget.blur();
                onToggleMute();
              }}
              aria-label={muted ? 'فعال کردن صدا' : 'بی‌صدا کردن'}
              title="صدا (H)"
              className="hud-panel hover:border-[#E5C187] w-8 h-8 rounded-lg flex items-center justify-center text-[#EFE0D6] cursor-pointer"
            >
              <SoundIcon muted={muted} className="w-4 h-4" />
            </button>

            <button
              type="button"
              tabIndex={-1}
              onClick={(e) => {
                e.currentTarget.blur();
                onPause();
              }}
              aria-label="توقف بازی"
              title="توقف (Esc / P)"
              className="hud-panel hover:border-[#FFB59B] w-8 h-8 rounded-lg flex items-center justify-center text-[#FFF8F5] cursor-pointer"
            >
              <PauseIcon className="w-4 h-4" />
            </button>
          </div>

          <Minimap
            regionId={regionId}
            carX={hud.x}
            carZ={-hud.z}
            heading={hud.heading}
            collectedPoiIds={collectedPoiIds}
            revealZones={revealZones}
            customWaypoint={customWaypoint}
            onOpenFullMap={onOpenFullMap}
          />
        </div>
      </div>

      {/* BOTTOM BAR: Right Touch Pedals | Center 4x4 Mechanical Chips | Left Steering Touch Pads */}
      <div className="flex items-end justify-between gap-2 w-full">
        {/* BOTTOM-RIGHT (RTL start): Gas, Brake/Reverse & Handbrake Pedals */}
        <div className="pointer-events-auto flex items-end gap-1.5">
          <button
            type="button"
            tabIndex={-1}
            data-active={touchActive.gas}
            aria-label="گاز"
            {...bindTouchHold(touchHandlers.onThrottle)}
            className="touch-control w-16 h-16 sm:w-[70px] sm:h-[70px] rounded-2xl bg-[#973305]/90 border-2 border-[#FFB59B]/60 text-[#FFFFFF] font-extrabold text-sm flex flex-col items-center justify-center shadow-lg cursor-pointer"
          >
            <span>گاز</span>
            <span className="font-mono-num text-[9px] opacity-80">W / ▲</span>
          </button>

          <div className="flex flex-col gap-1.5">
            <button
              type="button"
              tabIndex={-1}
              data-active={touchActive.handbrake}
              aria-label="ترمز دستی"
              {...bindTouchHold(touchHandlers.onHandbrake)}
              className="touch-control w-14 h-7 rounded-xl bg-[#422C01]/90 border border-[#E5C187]/70 text-[#FDD79C] font-bold text-[10px] flex items-center justify-center shadow cursor-pointer"
            >
              دستی
            </button>
            <button
              type="button"
              tabIndex={-1}
              data-active={touchActive.brake}
              aria-label="ترمز و دنده عقب"
              {...bindTouchHold(touchHandlers.onBrake)}
              className="touch-control w-14 h-12 sm:h-13 rounded-2xl bg-[#261E18]/92 border-2 border-[#8B7169] text-[#EFE0D6] font-bold text-xs flex flex-col items-center justify-center shadow-lg cursor-pointer"
            >
              <span>ترمز</span>
              <span className="font-mono-num text-[8px] opacity-70">S / ▼</span>
            </button>
          </div>
        </div>

        {/* BOTTOM-CENTER: Compact 4x4 Mechanical Chip Bar (4L, Diff Lock, Tire Pressure, Sand Board) */}
        <div className="pointer-events-auto hud-panel rounded-full px-2 py-1 flex items-center gap-1 sm:gap-1.5 shadow-md flex-wrap justify-center">
          <button
            type="button"
            tabIndex={-1}
            onClick={(e) => {
              e.currentTarget.blur();
              onToggle4L();
            }}
            aria-pressed={hud.lowRange4L}
            title="دنده سنگین ۴L برای ماسه و شیب (L)"
            className={`px-2.5 py-1 rounded-full text-[11px] font-bold border transition-colors cursor-pointer ${
              hud.lowRange4L
                ? 'bg-[#973305] border-[#FFB59B] text-[#FFFFFF]'
                : 'bg-[#211A14] border-[#57423B] text-[#DFC0B6]'
            }`}
          >
            <span className="font-mono-num">4L</span> سنگین
          </button>

          <button
            type="button"
            tabIndex={-1}
            onClick={(e) => {
              e.currentTarget.blur();
              onToggleDiffLock();
            }}
            aria-pressed={hud.diffLock}
            title="قفل دیفرانسیل برای خروج از ماسه (K)"
            className={`px-2.5 py-1 rounded-full text-[11px] font-bold border transition-colors cursor-pointer ${
              hud.diffLock
                ? 'bg-[#755A2A] border-[#FDD79C] text-[#FFFFFF]'
                : 'bg-[#211A14] border-[#57423B] text-[#DFC0B6]'
            }`}
          >
            قفل دیف
          </button>

          <button
            type="button"
            tabIndex={-1}
            onClick={(e) => {
              e.currentTarget.blur();
              onCycleTirePressure();
            }}
            title="تنظیم فشار باد لاستیک (T)"
            className={`px-2.5 py-1 rounded-full text-[11px] font-bold border transition-colors cursor-pointer ${
              hud.tirePressure === 'low'
                ? 'bg-[#005F5C] border-[#83D4CF] text-[#ADFFF9]'
                : 'bg-[#211A14] border-[#57423B] text-[#EFE0D6]'
            }`}
          >
            باد: {tireLabel}
          </button>

          <button
            type="button"
            tabIndex={-1}
            disabled={hud.recoveryCooldown > 0}
            onClick={(e) => {
              e.currentTarget.blur();
              onTriggerRecovery();
            }}
            title="تخته ماسه برای رهایی از گیرکردن (F)"
            className={`px-2.5 py-1 rounded-full text-[11px] font-bold border transition-colors ${
              hud.recoveryCooldown > 0
                ? 'bg-[#19120C] border-[#3C332D] text-[#8B7169] cursor-not-allowed'
                : hud.sinkDepth > 25
                ? 'bg-[#B84A1E] border-[#FFB59B] text-[#FFFFFF] cursor-pointer'
                : 'bg-[#211A14] border-[#57423B] text-[#E5C187] cursor-pointer'
            }`}
          >
            {hud.recoveryCooldown > 0 ? `تخته (${hud.recoveryCooldown}ث)` : 'تخته ماسه'}
          </button>
        </div>

        {/* BOTTOM-LEFT (RTL end): Ergonomic Left/Right Steering Touch Pads */}
        <div className="pointer-events-auto flex items-end gap-1.5" dir="ltr">
          <button
            type="button"
            tabIndex={-1}
            data-active={touchActive.left}
            aria-label="فرمان به چپ"
            {...bindTouchHold(touchHandlers.onSteerLeft)}
            className="touch-control w-16 h-14 sm:w-[68px] sm:h-[60px] rounded-2xl bg-[#261E18]/92 border-2 border-[#8B7169] text-[#FFF8F5] font-bold text-lg flex flex-col items-center justify-center shadow-lg cursor-pointer"
          >
            <span>◀</span>
            <span className="text-[9px] text-[#DFC0B6] font-medium">چپ</span>
          </button>
          <button
            type="button"
            tabIndex={-1}
            data-active={touchActive.right}
            aria-label="فرمان به راست"
            {...bindTouchHold(touchHandlers.onSteerRight)}
            className="touch-control w-16 h-14 sm:w-[68px] sm:h-[60px] rounded-2xl bg-[#261E18]/92 border-2 border-[#8B7169] text-[#FFF8F5] font-bold text-lg flex flex-col items-center justify-center shadow-lg cursor-pointer"
          >
            <span>▶</span>
            <span className="text-[9px] text-[#DFC0B6] font-medium">راست</span>
          </button>
        </div>
      </div>
    </div>
  );
};
