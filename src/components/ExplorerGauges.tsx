import React from 'react';
import type { HudSnapshot } from '../game/types';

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

/**
 * 1. Destination Parchment Banner (from HUD Assets spec)
 * Organic parchment ribbon (#C29B61 -> #7A5427) with dark leather outline (#4A3214),
 * route progress track, and explorer-orange bearing diamond (#E85D2A).
 */
interface ParchmentBannerProps {
  targetLabelFa: string;
  targetDistMeters: number;
  cardinalLabel: string;
  bearingPct: number; // 8..92
}

export const DestinationParchmentBanner: React.FC<ParchmentBannerProps> = ({
  targetLabelFa,
  targetDistMeters,
  cardinalLabel,
  bearingPct,
}) => {
  // Map bearingPct (0..100) into SVG line coords x: 56..394
  const markerX = 56 + (Math.max(4, Math.min(96, bearingPct)) / 100) * 338;
  const distText =
    targetDistMeters >= 1000
      ? `${(targetDistMeters / 1000).toFixed(2)} km`
      : `${targetDistMeters} m`;

  return (
    <div className="relative w-full max-w-[265px] lg:max-w-[360px] select-none">
      <svg
        viewBox="0 0 450 82"
        className="w-full h-auto block drop-shadow-md"
        aria-hidden="true"
      >
        <defs>
          <linearGradient id="knParchmentGrad" x1="0%" y1="0%" x2="0%" y2="100%">
            <stop offset="0%" stopColor="#C8A267" />
            <stop offset="50%" stopColor="#A67B43" />
            <stop offset="100%" stopColor="#7A5427" />
          </linearGradient>
        </defs>
        {/* Worn parchment silhouette */}
        <path
          d="M15,9 Q55,4 105,11 T225,7 T345,11 T435,9 L442,38 L433,69 Q345,76 225,72 T15,69 L7,41 Z"
          fill="url(#knParchmentGrad)"
          stroke="#4A3214"
          strokeWidth="3.2"
        />
        {/* Inner decorative cartography hairline */}
        <path
          d="M24,16 L426,16 M24,64 L426,64"
          stroke="#4A3214"
          strokeWidth="0.9"
          strokeOpacity="0.38"
        />
        {/* Route bearing track line */}
        <line
          x1="56"
          y1="52"
          x2="394"
          y2="52"
          stroke="#4A3214"
          strokeWidth="3.2"
          strokeLinecap="round"
        />
        {/* West / Center / East compass ticks */}
        <line x1="225" y1="47" x2="225" y2="57" stroke="#4A3214" strokeWidth="2" />
        <text
          x="36"
          y="56"
          fill="#2A1D0B"
          fontSize="12"
          fontWeight="700"
          textAnchor="middle"
          fontFamily="Vazirmatn, sans-serif"
        >
          غ
        </text>
        <text
          x="414"
          y="56"
          fill="#2A1D0B"
          fontSize="12"
          fontWeight="700"
          textAnchor="middle"
          fontFamily="Vazirmatn, sans-serif"
        >
          شر
        </text>
        {/* Explorer-orange target bearing diamond */}
        <polygon
          points={`${markerX},43 ${markerX + 8.5},52 ${markerX},61 ${markerX - 8.5},52`}
          fill="#E85D2A"
          stroke="#FFF8F5"
          strokeWidth="1.8"
        />
      </svg>

      {/* Crisp Persian target label, cardinal badge & distance overlaid on upper parchment band */}
      <div className="absolute inset-x-4 lg:inset-x-6 top-[19%] flex items-center justify-between gap-1.5 text-[9px] lg:text-xs">
        <span className="font-extrabold text-[#211408] truncate">{targetLabelFa}</span>
        <div className="flex items-center gap-1 shrink-0">
          <span className="px-1.5 py-0.2 rounded bg-[#3B2A12] text-[#F5E6CC] text-[8px] lg:text-[9px] font-bold border border-[#C5A059]/60">
            {cardinalLabel}
          </span>
          <span className="font-mono-num font-bold text-[#211408] bg-[#F5E6CC]/80 px-1.5 rounded">
            {distText}
          </span>
        </div>
      </div>
    </div>
  );
};

/**
 * 2. Classic Dual Bronze Speedometer & Auxiliary Gauge Cluster (from HUD Assets spec)
 * Main bronze speedometer dial with animated explorer-orange needle + curved lower fuel arc,
 * paired with secondary bronze telemetry dial (engine temp arc, hull %, slope, suspension %, surface).
 */
interface SpeedFuelClusterProps {
  hud: HudSnapshot;
}

export const SpeedFuelCluster: React.FC<SpeedFuelClusterProps> = ({ hud }) => {
  // Speed needle sweeps cleanly across the upper arc (-170 deg -> -10 deg) so it never covers digital speed below hub
  const speedNorm = Math.max(0, Math.min(1, hud.speedKmh / 100));
  const needleDeg = -170 + speedNorm * 160;
  const needleRad = (needleDeg * Math.PI) / 180;
  const cx = 160;
  const cy = 94;
  const nx = cx + Math.cos(needleRad) * 50;
  const ny = cy + Math.sin(needleRad) * 50;

  // Fuel arc (bottom of main speedometer, radius 52, spanning ~100deg)
  const fuelPct = Math.max(0, Math.min(1, hud.fuel / hud.maxFuel));
  const fuelArcLen = 84;
  const fuelDash = fuelPct * fuelArcLen;
  const lowFuel = fuelPct < 0.24;

  // Engine temperature arc on secondary dial (left dial, cx=60, cy=96, r=36)
  const tempPct = Math.max(0, Math.min(1, (hud.engineTemp - 45) / 75));
  const tempArcLen = 112;
  const tempDash = tempPct * tempArcLen;

  return (
    <div className="flex flex-col items-end gap-1 select-none">
      {/* Dual Bronze Circular Gauge SVG */}
      <div className="relative w-[176px] lg:w-[234px]">
        <svg viewBox="0 0 250 184" className="w-full h-auto block drop-shadow-lg" aria-hidden="true">
          <defs>
            <radialGradient id="knGaugeBg" cx="50%" cy="48%" r="54%">
              <stop offset="0%" stopColor="#2B231A" />
              <stop offset="82%" stopColor="#1A140E" />
              <stop offset="100%" stopColor="#0F0B07" />
            </radialGradient>
            <linearGradient id="knBronzeRing" x1="0%" y1="0%" x2="100%" y2="100%">
              <stop offset="0%" stopColor="#C5A059" />
              <stop offset="50%" stopColor="#8C6D3F" />
              <stop offset="100%" stopColor="#4A3418" />
            </linearGradient>
          </defs>

          {/* Secondary Left Auxiliary Dial (Engine Temp + Hull) */}
          <circle
            cx="58"
            cy="96"
            r="48"
            fill="url(#knGaugeBg)"
            stroke="url(#knBronzeRing)"
            strokeWidth="5.5"
          />
          <circle
            cx="58"
            cy="96"
            r="40"
            fill="none"
            stroke="#C5A059"
            strokeOpacity="0.4"
            strokeWidth="1.2"
            strokeDasharray="2 5"
          />
          {/* Temp arc track & live fill */}
          <path
            d="M28,118 A36,36 0 1,1 88,118"
            fill="none"
            stroke="#3B2A12"
            strokeWidth="5.5"
            strokeLinecap="round"
          />
          <path
            d="M28,118 A36,36 0 1,1 88,118"
            fill="none"
            stroke={hud.isOverheated ? '#E85D2A' : hud.engineTemp > 92 ? '#E88D2A' : '#83D4CF'}
            strokeWidth="5.5"
            strokeLinecap="round"
            strokeDasharray={`${tempDash} 200`}
          />

          {/* Main Right Speedometer & Fuel Dial */}
          <circle
            cx={cx}
            cy={cy}
            r="78"
            fill="url(#knGaugeBg)"
            stroke="url(#knBronzeRing)"
            strokeWidth="7.5"
          />
          <circle
            cx={cx}
            cy={cy}
            r="67"
            fill="none"
            stroke="#C5A059"
            strokeWidth="1.6"
            strokeDasharray="2 6"
            strokeOpacity="0.7"
          />

          {/* Curved Fuel Gauge Arc along bottom of main dial */}
          <path
            d="M122,146 A52,52 0 0,0 198,146"
            fill="none"
            stroke="#4A3418"
            strokeWidth="7.5"
            strokeLinecap="round"
          />
          <path
            d="M122,146 A52,52 0 0,0 198,146"
            fill="none"
            stroke={lowFuel ? '#BA1A1A' : '#E88D2A'}
            strokeWidth="7.5"
            strokeLinecap="round"
            strokeDasharray={`${fuelDash} 160`}
          />
          {/* Fuel arc endpoints */}
          <circle cx="122" cy="146" r="2.2" fill="#E85D2A" />
          <circle cx="198" cy="146" r="2.2" fill="#83D4CF" />

          {/* Animated Explorer-Orange Speedometer Needle (upper semicircle) */}
          <line
            x1={cx}
            y1={cy}
            x2={nx}
            y2={ny}
            stroke="#E85D2A"
            strokeWidth="3.4"
            strokeLinecap="round"
          />
          <circle cx={cx} cy={cy} r="6" fill="#C5A059" stroke="#2A1D0B" strokeWidth="1.5" />
        </svg>

        {/* Secondary Dial Text Overlay (strictly centered inside cx=58 inner ring) */}
        <div
          className="absolute flex flex-col items-center justify-center text-center pointer-events-none"
          style={{ left: '10%', top: '31%', width: '26.5%', height: '42%' }}
        >
          <span
            className={`font-mono-num text-[11px] lg:text-sm font-bold leading-none ${
              hud.isOverheated ? 'text-[#FFB4AB]' : 'text-[#F5E6CC]'
            }`}
          >
            {hud.engineTemp}°
          </span>
          <span className="text-[7px] lg:text-[9px] text-[#C5A059] leading-tight">دما</span>
          <span className="mt-1 font-mono-num text-[8px] lg:text-[10px] font-bold text-[#E5C187] leading-none">
            {hud.hullHealth}%
          </span>
          <span className="text-[6.5px] lg:text-[8px] text-[#DFC0B6] leading-tight">بدنه</span>
        </div>

        {/* Gear badge crest at top of main speedometer bezel (above needle sweep) */}
        <div
          className="absolute flex justify-center pointer-events-none"
          style={{ left: '54%', top: '3%', width: '20%' }}
        >
          <span className="font-mono-num text-[8px] lg:text-[10px] font-bold px-1.5 lg:px-2 py-0.2 rounded-full bg-[#3B2A12] border border-[#C5A059] text-[#F5E6CC] shadow">
            {hud.gear === -1 ? 'R' : `G${hud.gear}`}
          </span>
        </div>

        {/* Main Speedometer Digital Readout & Fuel (neatly below center hub, clear of needle) */}
        <div
          className="absolute flex flex-col items-center justify-between pointer-events-none"
          style={{ left: '46%', top: '56%', width: '36%', height: '30%' }}
        >
          <div className="flex items-baseline gap-0.5">
            <span
              data-testid="hud-speed"
              className="font-mono-num text-base lg:text-2xl font-extrabold leading-none text-[#F5E6CC] hud-text-shadow"
            >
              {hud.speedKmh}
            </span>
            <span className="text-[7px] lg:text-[8px] text-[#C5A059]">کم/س</span>
          </div>

          <div className="text-[8px] lg:text-[10px] font-bold text-[#E88D2A] font-mono-num leading-none">
            {Math.round(hud.fuel)}L
          </div>
        </div>
      </div>

      {/* Compact Bronze Expedition Data Strip below gauges (surface, trip km, slope, coords) */}
      <div className="bg-[#231910]/92 border border-[#8C6D3F] rounded-lg px-2 py-1 w-[176px] lg:w-[234px] text-[8px] lg:text-[10px] text-[#F5E6CC] flex flex-col gap-0.5 shadow">
        <div className="flex items-center justify-between gap-1">
          <span className="font-bold text-[#E5C187] truncate">{hud.surfaceNameFa}</span>
          <span className="text-[#DFC0B6] flex items-center gap-0.5 shrink-0">
            <span>برد</span>
            <span dir="ltr" className="font-mono-num text-[#83D4CF] inline-block">
              ~{hud.rangeEstimateKm.toFixed(1)} km
            </span>
          </span>
        </div>
        <div className="flex items-center justify-between text-[#DFC0B6] border-t border-[#5C4422]/60 pt-0.5">
          <span dir="ltr" className="tabular-nums font-mono-num inline-block">
            <strong className="text-[#F5E6CC]">{hud.distanceTraveledKm.toFixed(2)}</strong> / {hud.totalTripKm.toFixed(1)} km
          </span>
          <span>
            شیب <strong dir="ltr" className="font-mono-num text-[#E5C187] inline-block">{hud.slopeDeg}°</strong>
          </span>
        </div>
        <div className="hidden lg:flex items-center justify-between text-[9px] text-[#C5A059]">
          <span dir="ltr" className="font-mono-num inline-block">
            {hud.x}, {hud.z}
          </span>
          {hud.sinkDepth > 25 ? (
            <span className="text-[#FFB59B] font-bold">گیرکردن {hud.sinkDepth}٪</span>
          ) : (
            <span>کمک‌فنر {hud.suspensionPct}٪</span>
          )}
        </div>
      </div>
    </div>
  );
};

/**
 * 3. Wooden/Leather-Framed Steering Buttons (from HUD Assets spec)
 */
interface WoodenSteeringPadsProps {
  leftActive: boolean;
  rightActive: boolean;
  onLeft: (pressed: boolean) => void;
  onRight: (pressed: boolean) => void;
}

export const WoodenSteeringPads: React.FC<WoodenSteeringPadsProps> = ({
  leftActive,
  rightActive,
  onLeft,
  onRight,
}) => {
  return (
    <div className="pointer-events-auto flex items-end gap-1.5 lg:gap-2" dir="ltr">
      <button
        type="button"
        tabIndex={-1}
        data-active={leftActive}
        aria-label="فرمان به چپ"
        {...bindTouchHold(onLeft)}
        className="touch-control relative w-[58px] h-[58px] lg:w-[74px] lg:h-[74px] cursor-pointer p-0 bg-transparent border-0"
      >
        <svg viewBox="0 0 88 88" className="w-full h-full drop-shadow-lg" aria-hidden="true">
          <rect
            x="4"
            y="4"
            width="80"
            height="80"
            rx="16"
            fill={leftActive ? '#634321' : '#4A3219'}
            stroke={leftActive ? '#E85D2A' : '#24170B'}
            strokeWidth="4"
          />
          <rect
            x="10"
            y="10"
            width="68"
            height="68"
            rx="12"
            fill="none"
            stroke="#75522E"
            strokeWidth="1.8"
          />
          <polygon
            points="54,26 27,44 54,62"
            fill={leftActive ? '#E85D2A' : '#24170B'}
            stroke="#C5A059"
            strokeWidth="2.2"
            strokeLinejoin="round"
          />
        </svg>
        <span className="sr-only">چپ</span>
      </button>

      <button
        type="button"
        tabIndex={-1}
        data-active={rightActive}
        aria-label="فرمان به راست"
        {...bindTouchHold(onRight)}
        className="touch-control relative w-[58px] h-[58px] lg:w-[74px] lg:h-[74px] cursor-pointer p-0 bg-transparent border-0"
      >
        <svg viewBox="0 0 88 88" className="w-full h-full drop-shadow-lg" aria-hidden="true">
          <rect
            x="4"
            y="4"
            width="80"
            height="80"
            rx="16"
            fill={rightActive ? '#634321' : '#4A3219'}
            stroke={rightActive ? '#E85D2A' : '#24170B'}
            strokeWidth="4"
          />
          <rect
            x="10"
            y="10"
            width="68"
            height="68"
            rx="12"
            fill="none"
            stroke="#75522E"
            strokeWidth="1.8"
          />
          <polygon
            points="34,26 61,44 34,62"
            fill={rightActive ? '#E85D2A' : '#24170B'}
            stroke="#C5A059"
            strokeWidth="2.2"
            strokeLinejoin="round"
          />
        </svg>
        <span className="sr-only">راست</span>
      </button>
    </div>
  );
};

/**
 * 4. Brushed Steel Gas & Brake Pedals + Leather-Grip Handbrake Lever (from HUD Assets spec)
 */
interface MetalPedalClusterProps {
  gasActive: boolean;
  brakeActive: boolean;
  handbrakeActive: boolean;
  onGas: (pressed: boolean) => void;
  onBrake: (pressed: boolean) => void;
  onHandbrake: (pressed: boolean) => void;
}

export const MetalPedalCluster: React.FC<MetalPedalClusterProps> = ({
  gasActive,
  brakeActive,
  handbrakeActive,
  onGas,
  onBrake,
  onHandbrake,
}) => {
  return (
    <div className="pointer-events-auto flex flex-col items-start gap-1 lg:gap-1.5" dir="ltr">
      {/* Top Leather & Steel Handbrake Lever */}
      <button
        type="button"
        tabIndex={-1}
        data-active={handbrakeActive}
        aria-label="ترمز دستی"
        {...bindTouchHold(onHandbrake)}
        className="touch-control relative w-[108px] h-[34px] lg:w-[138px] lg:h-[46px] cursor-pointer p-0 bg-transparent border-0 self-end"
      >
        <svg viewBox="0 0 180 60" className="w-full h-full drop-shadow-lg" aria-hidden="true">
          {/* Housing */}
          <rect
            x="116"
            y="4"
            width="58"
            height="52"
            rx="10"
            fill="#2E241B"
            stroke={handbrakeActive ? '#E85D2A' : '#8C6D3F'}
            strokeWidth="2.5"
          />
          {/* Steel shaft */}
          <line
            x1="145"
            y1="30"
            x2={handbrakeActive ? '62' : '82'}
            y2="30"
            stroke="#A0A0A0"
            strokeWidth="10"
            strokeLinecap="round"
          />
          {/* Leather grip handle */}
          <rect
            x={handbrakeActive ? '8' : '24'}
            y="18"
            width="76"
            height="24"
            rx="8"
            fill={handbrakeActive ? '#7A3516' : '#5C3A21'}
            stroke={handbrakeActive ? '#FFB59B' : '#2E1B0E'}
            strokeWidth="2.4"
          />
          <text
            x={handbrakeActive ? '46' : '62'}
            y="34"
            fill="#F5E6CC"
            fontSize="12"
            fontWeight="700"
            textAnchor="middle"
            fontFamily="Vazirmatn, sans-serif"
          >
            دستی
          </text>
        </svg>
      </button>

      {/* Bottom Row: Ribbed Steel Brake Pedal (left) + Bolted Tall Gas Pedal (right) */}
      <div className="flex items-end gap-1.5 lg:gap-2">
        <button
          type="button"
          tabIndex={-1}
          data-active={brakeActive}
          aria-label="ترمز و دنده عقب"
          {...bindTouchHold(onBrake)}
          className="touch-control relative w-[52px] h-[60px] lg:w-[66px] lg:h-[78px] cursor-pointer p-0 bg-transparent border-0"
        >
          <svg viewBox="0 0 72 86" className="w-full h-full drop-shadow-lg" aria-hidden="true">
            <rect
              x="4"
              y="4"
              width="64"
              height="78"
              rx="10"
              fill={brakeActive ? '#5E5852' : '#7A746D'}
              stroke={brakeActive ? '#E85D2A' : '#2E241B'}
              strokeWidth="3.5"
            />
            <line x1="16" y1="22" x2="56" y2="22" stroke="#2B231A" strokeWidth="4.5" strokeLinecap="round" />
            <line x1="16" y1="36" x2="56" y2="36" stroke="#2B231A" strokeWidth="4.5" strokeLinecap="round" />
            <line x1="16" y1="50" x2="56" y2="50" stroke="#2B231A" strokeWidth="4.5" strokeLinecap="round" />
            <text
              x="36"
              y="72"
              fill="#F5E6CC"
              fontSize="12"
              fontWeight="800"
              textAnchor="middle"
              fontFamily="Vazirmatn, sans-serif"
            >
              ترمز
            </text>
          </svg>
        </button>

        <button
          type="button"
          tabIndex={-1}
          data-active={gasActive}
          aria-label="گاز"
          {...bindTouchHold(onGas)}
          className="touch-control relative w-[58px] h-[78px] lg:w-[74px] lg:h-[100px] cursor-pointer p-0 bg-transparent border-0"
        >
          <svg viewBox="0 0 82 114" className="w-full h-full drop-shadow-lg" aria-hidden="true">
            <rect
              x="4"
              y="4"
              width="74"
              height="106"
              rx="12"
              fill={gasActive ? '#B84A1E' : '#8F8A82'}
              stroke={gasActive ? '#FFB59B' : '#2E241B'}
              strokeWidth="3.5"
            />
            {/* Corner steel bolts */}
            <circle cx="15" cy="15" r="3.5" fill="#2B231A" />
            <circle cx="67" cy="15" r="3.5" fill="#2B231A" />
            <circle cx="15" cy="99" r="3.5" fill="#2B231A" />
            <circle cx="67" cy="99" r="3.5" fill="#2B231A" />
            {/* Grip perforation dots */}
            <circle cx="30" cy="36" r="3" fill="#2B231A" opacity="0.65" />
            <circle cx="52" cy="36" r="3" fill="#2B231A" opacity="0.65" />
            <circle cx="30" cy="52" r="3" fill="#2B231A" opacity="0.65" />
            <circle cx="52" cy="52" r="3" fill="#2B231A" opacity="0.65" />
            <text
              x="41"
              y="82"
              fill="#FFF8F5"
              fontSize="16"
              fontWeight="800"
              textAnchor="middle"
              fontFamily="Vazirmatn, sans-serif"
            >
              گاز
            </text>
          </svg>
        </button>
      </div>
    </div>
  );
};
