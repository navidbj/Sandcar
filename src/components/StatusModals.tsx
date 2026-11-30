import React from 'react';
import { REGIONS } from '../game/regions';
import type { RegionId, RunSummary } from '../game/types';

function formatClock(sec: number): string {
  const m = Math.floor(sec / 60);
  const s = Math.floor(sec % 60);
  return `${m}:${String(s).padStart(2, '0')}`;
}

interface PauseModalProps {
  regionNameFa: string;
  onResume: () => void;
  onRestart: () => void;
  onReturnTitle: () => void;
}

export const PauseModal: React.FC<PauseModalProps> = ({
  regionNameFa,
  onResume,
  onRestart,
  onReturnTitle,
}) => {
  return (
    <div
      className="fixed inset-0 z-40 flex items-center justify-center bg-[#130D08]/80 p-4"
      role="dialog"
      aria-modal="true"
      aria-label="توقف سفر"
    >
      <div className="hud-panel-solid rounded-2xl w-full max-w-sm p-5 flex flex-col gap-4 shadow-2xl">
        <div className="text-center space-y-1">
          <div className="text-xs font-semibold text-[#E5C187]">توقف موقت</div>
          <h2 className="text-xl font-extrabold text-[#FFF8F5]">{regionNameFa}</h2>
        </div>

        <div className="flex flex-col gap-2">
          <button
            type="button"
            onClick={onResume}
            className="w-full py-2.5 rounded-xl bg-[#973305] hover:bg-[#B84A1E] text-[#FFFFFF] font-bold text-sm cursor-pointer"
          >
            ادامه رانندگی
          </button>
          <button
            type="button"
            onClick={onRestart}
            className="w-full py-2.5 rounded-xl bg-[#302822] hover:bg-[#3C332D] border border-[#57423B] text-[#EFE0D6] font-semibold text-sm cursor-pointer"
          >
            شروع مجدد مسیر
          </button>
          <button
            type="button"
            onClick={onReturnTitle}
            className="w-full py-2.5 rounded-xl bg-[#211A14] hover:bg-[#302822] border border-[#57423B] text-[#DFC0B6] font-semibold text-sm cursor-pointer"
          >
            بازگشت به منوی اصلی
          </button>
        </div>
      </div>
    </div>
  );
};

interface OutcomeModalProps {
  summary: RunSummary;
  onRetry: () => void;
  onNextRegion: (nextId: RegionId) => void;
  onReturnTitle: () => void;
}

export const OutcomeModal: React.FC<OutcomeModalProps> = ({
  summary,
  onRetry,
  onNextRegion,
  onReturnTitle,
}) => {
  const isWin = summary.outcome === 'victory';
  const currentIdx = REGIONS.findIndex((r) => r.id === summary.regionId);
  const nextRegion = REGIONS[(currentIdx + 1) % REGIONS.length];

  return (
    <div
      className="fixed inset-0 z-40 flex items-center justify-center bg-[#130D08]/84 p-4"
      role="dialog"
      aria-modal="true"
      aria-label={isWin ? 'پایان موفق اکسپدیشن' : 'توقف اکسپدیشن'}
    >
      <div className="hud-panel-solid rounded-2xl w-full max-w-md p-5 flex flex-col gap-4 shadow-2xl">
        <div className="text-center space-y-1">
          <div
            className={`text-xs font-bold ${
              isWin ? 'text-[#83D4CF]' : 'text-[#FFB4AB]'
            }`}
          >
            {isWin
              ? summary.isNewBest
                ? 'اکسپدیشن موفق · رکورد جدید!'
                : 'اکسپدیشن با موفقیت به پایان رسید'
              : summary.failReason === 'damage'
              ? 'خسارت شدید به شاسی خودرو'
              : 'سوخت خودرو در میانه کویر تمام شد'}
          </div>
          <h2 className="text-2xl font-extrabold text-[#FFF8F5]">
            {isWin ? `فتح ${summary.regionNameFa}` : 'توقف در کویر'}
          </h2>
        </div>

        {/* 3 tabular-nums Stat Tiles */}
        <div className="grid grid-cols-3 gap-2">
          <div className="bg-[#211A14] border border-[#57423B] rounded-xl p-2.5 text-center">
            <div className="text-[10px] text-[#DFC0B6]">زمان سفر</div>
            <div className="font-mono-num text-base font-bold text-[#FFF8F5] mt-0.5">
              {formatClock(summary.elapsedSec)}
            </div>
          </div>

          <div className="bg-[#211A14] border border-[#57423B] rounded-xl p-2.5 text-center">
            <div className="text-[10px] text-[#DFC0B6]">
              {isWin ? 'سوخت باقی‌مانده' : 'فاصله تا مقصد'}
            </div>
            <div className="font-mono-num text-base font-bold text-[#83D4CF] mt-0.5">
              {isWin
                ? `${Math.round(summary.fuelRemaining)} L`
                : `${summary.distanceRemainingKm.toFixed(2)} km`}
            </div>
          </div>

          <div className="bg-[#211A14] border border-[#57423B] rounded-xl p-2.5 text-center">
            <div className="text-[10px] text-[#DFC0B6]">
              {isWin ? 'سلامت بدنه' : 'مسافت طی‌شده'}
            </div>
            <div className="font-mono-num text-base font-bold text-[#E5C187] mt-0.5">
              {isWin
                ? `${Math.round(summary.hullRemaining)}%`
                : `${summary.distanceTraveledKm.toFixed(2)} km`}
            </div>
          </div>
        </div>

        <div className="flex flex-col gap-2">
          {isWin ? (
            <button
              type="button"
              data-start="true"
              onClick={() => onNextRegion(nextRegion.id)}
              className="w-full py-2.5 rounded-xl bg-[#973305] hover:bg-[#B84A1E] text-[#FFFFFF] font-bold text-sm cursor-pointer"
            >
              مسیر بعدی: {nextRegion.nameFa}
            </button>
          ) : (
            <button
              type="button"
              data-start="true"
              onClick={onRetry}
              className="w-full py-2.5 rounded-xl bg-[#973305] hover:bg-[#B84A1E] text-[#FFFFFF] font-bold text-sm cursor-pointer"
            >
              تلاش مجدد
            </button>
          )}

          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              onClick={onRetry}
              className="py-2 rounded-xl bg-[#302822] hover:bg-[#3C332D] border border-[#57423B] text-[#EFE0D6] font-semibold text-xs cursor-pointer"
            >
              تکرار همین مسیر
            </button>
            <button
              type="button"
              onClick={onReturnTitle}
              className="py-2 rounded-xl bg-[#211A14] hover:bg-[#302822] border border-[#57423B] text-[#DFC0B6] font-semibold text-xs cursor-pointer"
            >
              منوی اصلی
            </button>
          </div>
        </div>
      </div>
    </div>
  );
};

interface PortraitNudgeProps {
  onDismiss: () => void;
}

export const PortraitOrientationNudge: React.FC<PortraitNudgeProps> = ({ onDismiss }) => {
  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-[#19120C]/95 p-6 text-center">
      <div className="hud-panel-solid rounded-2xl p-6 max-w-xs flex flex-col items-center gap-4 shadow-2xl">
        <svg viewBox="0 0 64 64" className="w-14 h-14 text-[#E5C187]" fill="none" aria-hidden="true">
          <rect x="18" y="8" width="28" height="48" rx="5" stroke="currentColor" strokeWidth="2.5" strokeDasharray="4 3" opacity="0.45" />
          <rect x="8" y="20" width="48" height="26" rx="5" stroke="#FFB59B" strokeWidth="2.8" fill="#261E18" />
          <circle cx="50" cy="33" r="2" fill="#83D4CF" />
          <path d="M40 12c5 1 9 5 10 10" stroke="#83D4CF" strokeWidth="2.2" strokeLinecap="round" />
        </svg>
        <div className="space-y-1.5">
          <h2 className="text-lg font-extrabold text-[#FFF8F5]">گوشی را افقی بچرخان</h2>
          <p className="text-xs text-[#DFC0B6] leading-relaxed">
            کویرنورد برای تجربه کامل رانندگی ۴×۴، کنترل لمسی دوطرفه و مینی‌مپ در حالت افقی (Landscape) طراحی شده است.
          </p>
        </div>
        <button
          type="button"
          onClick={onDismiss}
          className="px-4 py-2 rounded-xl bg-[#302822] border border-[#57423B] text-xs font-bold text-[#EFE0D6] hover:border-[#E5C187] cursor-pointer"
        >
          ادامه در حالت فعلی
        </button>
      </div>
    </div>
  );
};
