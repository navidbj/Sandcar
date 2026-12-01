import React from 'react';
import { getTirePressureModifiers } from '../game/physics';
import type {
  CameraMode,
  HudSnapshot,
  RegionId,
  Vec2,
} from '../game/types';
import {
  DestinationParchmentBanner,
  MetalPedalCluster,
  SpeedFuelCluster,
  WoodenSteeringPads,
} from './ExplorerGauges';
import {
  CameraIcon,
  MapIcon,
  PauseIcon,
  SoundIcon,
  SunMoonIcon,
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
  const tireLabel = getTirePressureModifiers(hud.tirePressure).labelFa;
  const isNight = hud.timeOfDay > 0.78 || hud.timeOfDay < 0.2;
  const lowFuel = fuelPct < 24;

  // Target bearing indicator position along parchment banner (6..94)
  const clampedBearing = Math.max(-90, Math.min(90, -hud.targetBearingDeg));
  const bearingPct = 50 + (clampedBearing / 90) * 44;

  return (
    <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-between safe-pad">
      {/* Subtle low-fuel / overheat / sandstorm peripheral vignette (zero backdrop-filter) */}
      {(lowFuel || hud.isOverheated || hud.sandstormPhase === 'active') && (
        <div
          className="fixed inset-0 pointer-events-none"
          style={{
            boxShadow:
              hud.sandstormPhase === 'active'
                ? 'inset 0 0 90px rgba(184, 133, 76, 0.45)'
                : lowFuel || hud.isOverheated
                ? 'inset 0 0 80px rgba(186, 26, 26, 0.35)'
                : undefined,
          }}
        />
      )}

      {/* TOP BAR: Right Bronze Gauges | Center Parchment Banner | Left Bronze Utilities + Astrolabe Minimap */}
      <div className="flex items-start justify-between gap-2 w-full">
        {/* TOP-RIGHT (RTL start): Classic Dual Bronze Speedometer, Fuel Arc & Telemetry Cluster */}
        <SpeedFuelCluster hud={hud} />

        {/* TOP-CENTER: Worn Parchment Destination Banner + Alert Chips */}
        <div className="flex flex-col items-center gap-1 flex-1 min-w-0 px-1">
          <DestinationParchmentBanner
            targetLabelFa={hud.targetLabelFa}
            targetDistMeters={hud.targetDistMeters}
            cardinalLabel={getCardinalLabel(hud.heading)}
            bearingPct={bearingPct}
          />

          {/* Warning chips (Sandstorm / Heat Zone / Sink / Toast) */}
          {hud.sandstormPhase === 'warning' && (
            <div className="px-2.5 py-0.5 rounded-full bg-[#4A3214] border border-[#C5A059] text-[#F5E6CC] text-[10px] lg:text-[11px] font-bold shadow">
              هشدار توفان شن — {hud.sandstormTimer} ثانیه
            </div>
          )}
          {hud.sandstormPhase === 'active' && (
            <div className="px-2.5 py-0.5 rounded-full bg-[#4A3214] border border-[#C5A059] text-[#F5E6CC] text-[10px] lg:text-[11px] font-bold shadow">
              توفان شن فعال ({hud.sandstormTimer}ث)
            </div>
          )}
          {hud.inHeatZone && (
            <div className="px-2.5 py-0.5 rounded-full bg-[#7A1E14] border border-[#FFB4AB] text-[#FFDAD6] text-[10px] font-bold shadow">
              منطقه داغ گندم بریان
            </div>
          )}
          {hud.sinkDepth > 25 && (
            <div className="lg:hidden px-2.5 py-0.5 rounded-full bg-[#5C1A00] border border-[#E85D2A] text-[#F5E6CC] text-[10px] font-bold shadow">
              گیرکردن در ماسه {hud.sinkDepth}٪ — تخته ماسه بزنید
            </div>
          )}
          {hud.toast && (
            <div
              key={hud.toast.id}
              className={`px-3 py-0.5 lg:py-1 rounded-full text-[10px] lg:text-[11px] font-semibold border shadow-md ${
                hud.toast.tone === 'teal'
                  ? 'bg-[#003735] border-[#83D4CF] text-[#ADFFF9]'
                  : hud.toast.tone === 'error'
                  ? 'bg-[#690005] border-[#FFB4AB] text-[#FFDAD6]'
                  : hud.toast.tone === 'terracotta'
                  ? 'bg-[#5C1A00] border-[#E85D2A] text-[#FFECE6]'
                  : 'bg-[#3B2A12] border-[#C5A059] text-[#F5E6CC]'
              }`}
            >
              {hud.toast.textFa}
            </div>
          )}
        </div>

        {/* TOP-LEFT (RTL end): Bronze-Framed Utility Action Icons + Astrolabe Bronze Minimap */}
        <div className="flex flex-col items-end gap-1.5 shrink-0">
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
              className="w-8 h-8 rounded-lg bg-[#36281C] border border-[#8C6D3F] hover:border-[#C5A059] flex items-center justify-center text-[#E0C89F] shadow cursor-pointer transition-colors"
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
              className="h-8 px-2 rounded-lg bg-[#36281C] border border-[#8C6D3F] hover:border-[#C5A059] flex items-center gap-1 text-[#F5E6CC] text-[10px] font-semibold shadow cursor-pointer transition-colors"
            >
              <CameraIcon className="w-3.5 h-3.5 text-[#E0C89F]" />
              <span className="hidden lg:inline">{CAMERA_LABELS[cameraMode]}</span>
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
              className="w-8 h-8 rounded-lg bg-[#36281C] border border-[#8C6D3F] hover:border-[#C5A059] flex items-center justify-center text-[#E0C89F] shadow cursor-pointer transition-colors"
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
              className="w-8 h-8 rounded-lg bg-[#36281C] border border-[#8C6D3F] hover:border-[#C5A059] flex items-center justify-center text-[#E0C89F] shadow cursor-pointer transition-colors"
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
              className="w-8 h-8 rounded-lg bg-[#36281C] border border-[#8C6D3F] hover:border-[#E85D2A] flex items-center justify-center text-[#F5E6CC] shadow cursor-pointer transition-colors"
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

      {/* BOTTOM BAR: Right Steel Pedals & Handbrake | Center Bronze 4x4 Strip | Left Wooden Steering Pads */}
      <div className="flex items-end justify-between gap-2 w-full">
        {/* BOTTOM-RIGHT (RTL start): Brushed Steel Gas & Brake Pedals + Leather Handbrake Lever */}
        <MetalPedalCluster
          gasActive={touchActive.gas}
          brakeActive={touchActive.brake}
          handbrakeActive={touchActive.handbrake}
          onGas={touchHandlers.onThrottle}
          onBrake={touchHandlers.onBrake}
          onHandbrake={touchHandlers.onHandbrake}
        />

        {/* BOTTOM-CENTER: Dark Bronze 4x4 Mechanical Control Strip (4L, Diff Lock, Tire Pressure, Sand Board) */}
        <div className="pointer-events-auto bg-[#231910]/92 border-2 border-[#8C6D3F] rounded-full px-2 py-1 flex items-center gap-1 lg:gap-1.5 shadow-lg flex-wrap justify-center">
          <button
            type="button"
            tabIndex={-1}
            onClick={(e) => {
              e.currentTarget.blur();
              onToggle4L();
            }}
            aria-pressed={hud.lowRange4L}
            title="دنده سنگین ۴L برای ماسه و شیب (L)"
            className={`px-2 lg:px-2.5 py-1 rounded-full text-[10px] lg:text-[11px] font-bold border transition-colors cursor-pointer ${
              hud.lowRange4L
                ? 'bg-[#B84A1E] border-[#F5E6CC] text-[#FFFFFF]'
                : 'bg-[#36281C] border-[#5C4422] text-[#E0C89F]'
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
            className={`px-2 lg:px-2.5 py-1 rounded-full text-[10px] lg:text-[11px] font-bold border transition-colors cursor-pointer ${
              hud.diffLock
                ? 'bg-[#8C6D3F] border-[#F5E6CC] text-[#FFFFFF]'
                : 'bg-[#36281C] border-[#5C4422] text-[#E0C89F]'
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
            className={`px-2 lg:px-2.5 py-1 rounded-full text-[10px] lg:text-[11px] font-bold border transition-colors cursor-pointer ${
              hud.tirePressure === 'low'
                ? 'bg-[#1F7975] border-[#83D4CF] text-[#FFFFFF]'
                : 'bg-[#36281C] border-[#5C4422] text-[#F5E6CC]'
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
            className={`px-2 lg:px-2.5 py-1 rounded-full text-[10px] lg:text-[11px] font-bold border transition-colors ${
              hud.recoveryCooldown > 0
                ? 'bg-[#1A130C] border-[#3B2A12] text-[#8C6D3F]/60 cursor-not-allowed'
                : hud.sinkDepth > 25
                ? 'bg-[#E85D2A] border-[#FFF8F5] text-[#FFFFFF] cursor-pointer'
                : 'bg-[#36281C] border-[#8C6D3F] text-[#F5E6CC] cursor-pointer'
            }`}
          >
            {hud.recoveryCooldown > 0 ? `تخته (${hud.recoveryCooldown}ث)` : 'تخته ماسه'}
          </button>
        </div>

        {/* BOTTOM-LEFT (RTL end): Wooden/Leather-Framed Steering Buttons */}
        <WoodenSteeringPads
          leftActive={touchActive.left}
          rightActive={touchActive.right}
          onLeft={touchHandlers.onSteerLeft}
          onRight={touchHandlers.onSteerRight}
        />
      </div>
    </div>
  );
};
