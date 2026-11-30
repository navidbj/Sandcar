import React from 'react';

export function KavirLogoLockup({ compact = false }: { compact?: boolean }) {
  return (
    <div className="flex items-center gap-3 select-none">
      <svg
        viewBox="0 0 64 64"
        className={compact ? 'w-11 h-11 shrink-0' : 'w-14 h-14 shrink-0'}
        aria-hidden="true"
      >
        {/* Outer topographic compass ring */}
        <circle cx="32" cy="32" r="30" fill="#211A14" stroke="#E5C187" strokeWidth="2" />
        <circle cx="32" cy="32" r="24" fill="none" stroke="#B84A1E" strokeWidth="1.2" strokeDasharray="4 3" />
        {/* Desert sun */}
        <circle cx="42" cy="21" r="6.5" fill="#FFB59B" />
        {/* Layered Iranian desert dunes & kalut silhouette */}
        <path
          d="M8 40 C16 28, 25 29, 34 36 C41 41, 49 32, 56 38 L56 46 C48 53, 39 56, 32 56 C22 56, 13 50, 8 40 Z"
          fill="#B84A1E"
        />
        <path
          d="M11 44 C20 35, 31 37, 42 43 C47 46, 52 44, 55 42 C51 51, 42 56, 32 56 C22 56, 15 51, 11 44 Z"
          fill="#755A2A"
        />
        {/* Oasis teal compass north needle */}
        <polygon points="32,7 35,16 32,14 29,16" fill="#83D4CF" />
      </svg>
      <div className="flex flex-col text-right">
        <div className="flex items-baseline gap-2">
          <h1
            className={
              compact
                ? 'text-2xl font-extrabold tracking-tight text-[#FFF8F5] hud-text-shadow'
                : 'text-3xl sm:text-4xl font-extrabold tracking-tight text-[#FFF8F5] hud-text-shadow leading-none'
            }
          >
            کویرنورد
          </h1>
          <span className="font-mono-num text-[11px] font-semibold text-[#83D4CF] tracking-wider uppercase">
            4×4
          </span>
        </div>
        <p className="text-xs sm:text-sm font-medium text-[#EFE0D6] hud-text-shadow mt-1">
          بقا و ماجراجویی ۴×۴ در کویرهای ایران
        </p>
      </div>
    </div>
  );
}

export function FuelCanIcon({ className = 'w-4 h-4' }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" className={className} fill="none" aria-hidden="true">
      <path
        d="M6 7.5L9 4.5H17C18.1 4.5 19 5.4 19 6.5V19.5C19 20.6 18.1 21.5 17 21.5H7C5.9 21.5 5 20.6 5 19.5V9.5C5 8.7 5.4 8 6 7.5Z"
        fill="#1F7975"
        stroke="#130D08"
        strokeWidth="1.6"
      />
      <path d="M11 6.5H16" stroke="#ADFFF9" strokeWidth="1.8" strokeLinecap="round" />
      <path d="M9 11L15 17M15 11L9 17" stroke="#ADFFF9" strokeWidth="1.6" strokeLinecap="round" />
    </svg>
  );
}

export function TempGaugeIcon({ className = 'w-4 h-4' }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" className={className} fill="none" aria-hidden="true">
      <path
        d="M14 14.76V5a2 2 0 1 0-4 0v9.76a4 4 0 1 0 4 0Z"
        fill="#E5C187"
        stroke="#130D08"
        strokeWidth="1.6"
      />
      <circle cx="12" cy="17" r="2" fill="#B84A1E" />
      <path d="M12 10v5" stroke="#B84A1E" strokeWidth="1.8" strokeLinecap="round" />
    </svg>
  );
}

export function SuspensionIcon({ className = 'w-4 h-4' }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" className={className} fill="none" aria-hidden="true">
      <path
        d="M8 4h8M12 4v3m-4 2l8 2-8 2 8 2-8 2m4 0v3m-4 0h8"
        stroke="currentColor"
        strokeWidth="1.9"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}

export function MapIcon({ className = 'w-4 h-4' }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" className={className} fill="none" aria-hidden="true">
      <path
        d="M3 6.5L9 4l6 2.5L21 4v13.5L15 20l-6-2.5L3 20V6.5Z"
        stroke="currentColor"
        strokeWidth="1.8"
        strokeLinejoin="round"
      />
      <path d="M9 4v13.5M15 6.5V20" stroke="currentColor" strokeWidth="1.6" />
    </svg>
  );
}

export function CameraIcon({ className = 'w-4 h-4' }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" className={className} fill="none" aria-hidden="true">
      <rect x="3" y="7" width="14" height="10" rx="2" stroke="currentColor" strokeWidth="1.8" />
      <path d="M17 10l4-2.5v9L17 14" stroke="currentColor" strokeWidth="1.8" strokeLinejoin="round" />
    </svg>
  );
}

export function PauseIcon({ className = 'w-4 h-4' }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" className={className} fill="none" aria-hidden="true">
      <rect x="6" y="5" width="4" height="14" rx="1" fill="currentColor" />
      <rect x="14" y="5" width="4" height="14" rx="1" fill="currentColor" />
    </svg>
  );
}

export function SoundIcon({ muted, className = 'w-4 h-4' }: { muted: boolean; className?: string }) {
  return (
    <svg viewBox="0 0 24 24" className={className} fill="none" aria-hidden="true">
      <path
        d="M4 9.5h4l5-4v13l-5-4H4v-5Z"
        stroke="currentColor"
        strokeWidth="1.8"
        strokeLinejoin="round"
      />
      {muted ? (
        <path d="M16.5 9.5l4 5m0-5l-4 5" stroke="#FFB4AB" strokeWidth="1.8" strokeLinecap="round" />
      ) : (
        <path
          d="M16.5 8.5a5 5 0 0 1 0 7M19 6a8.5 8.5 0 0 1 0 12"
          stroke="currentColor"
          strokeWidth="1.8"
          strokeLinecap="round"
        />
      )}
    </svg>
  );
}

export function SunMoonIcon({ isNight, className = 'w-4 h-4' }: { isNight: boolean; className?: string }) {
  return isNight ? (
    <svg viewBox="0 0 24 24" className={className} fill="none" aria-hidden="true">
      <path
        d="M19 14.5A7.5 7.5 0 0 1 9.5 5a7.5 7.5 0 1 0 9.5 9.5Z"
        stroke="currentColor"
        strokeWidth="1.8"
        strokeLinejoin="round"
      />
    </svg>
  ) : (
    <svg viewBox="0 0 24 24" className={className} fill="none" aria-hidden="true">
      <circle cx="12" cy="12" r="4" stroke="currentColor" strokeWidth="1.8" />
      <path
        d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6l1.4 1.4M17 17l1.4 1.4M18.4 5.6L17 7M7 17l-1.4 1.4"
        stroke="currentColor"
        strokeWidth="1.8"
        strokeLinecap="round"
      />
    </svg>
  );
}

export function CompassNeedleIcon({ className = 'w-4 h-4' }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" className={className} fill="none" aria-hidden="true">
      <polygon points="12,3 16,13 12,11 8,13" fill="#B84A1E" />
      <polygon points="12,21 15,13 12,15 9,13" fill="#DFC0B6" />
    </svg>
  );
}

export function ShieldIcon({ className = 'w-4 h-4' }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" className={className} fill="none" aria-hidden="true">
      <path
        d="M12 3l7 3v5c0 4.5-3 8.2-7 10-4-1.8-7-5.5-7-10V6l7-3Z"
        stroke="currentColor"
        strokeWidth="1.8"
        strokeLinejoin="round"
      />
    </svg>
  );
}
