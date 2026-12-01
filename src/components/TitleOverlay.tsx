import React, { useEffect, useState } from 'react';
import {
  getRegion,
  PAINT_FINISHES,
  REGIONS,
  SUSPENSION_PRESETS,
} from '../game/regions';
import type {
  DifficultyMode,
  PaintFinishId,
  RegionId,
  SavedProgress,
  SuspensionConfig,
  SuspensionPresetId,
} from '../game/types';
import { KavirLogoLockup, MapIcon, SuspensionIcon } from './Icons';

interface TitleOverlayProps {
  progress: SavedProgress;
  onSelectRegion: (id: RegionId) => void;
  onSelectPaint: (paint: PaintFinishId) => void;
  onUpdateSuspension: (config: SuspensionConfig) => void;
  onSelectDifficulty: (mode: DifficultyMode) => void;
  onStart: () => void;
}

function formatTime(sec: number): string {
  const m = Math.floor(sec / 60);
  const s = sec % 60;
  return `${m}:${String(s).padStart(2, '0')}`;
}

export const TitleOverlay: React.FC<TitleOverlayProps> = ({
  progress,
  onSelectRegion,
  onSelectPaint,
  onUpdateSuspension,
  onSelectDifficulty,
  onStart,
}) => {
  const [activeSheet, setActiveSheet] = useState<'none' | 'routes' | 'suspension'>('none');
  const currentRegion = getRegion(progress.selectedRegion);

  useEffect(() => {
    if (activeSheet === 'none') return;
    const onEsc = (e: KeyboardEvent) => {
      if (e.code === 'Escape') {
        e.preventDefault();
        setActiveSheet('none');
      }
    };
    window.addEventListener('keydown', onEsc);
    return () => window.removeEventListener('keydown', onEsc);
  }, [activeSheet]);

  const applyPreset = (presetId: SuspensionPresetId) => {
    onUpdateSuspension({ ...SUSPENSION_PRESETS[presetId].config });
  };

  return (
    <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-between safe-pad">
      {/* Main asymmetric layout: Right flank holds RTL expedition title & actions; left 55% showcases live 3D Land Cruiser */}
      <div className="flex-1 flex items-center justify-start px-2 sm:px-6 min-h-0">
        {activeSheet === 'none' && (
          <div className="pointer-events-auto w-full max-w-[360px] flex flex-col gap-3.5">
            <KavirLogoLockup />

            {/* Selected expedition summary strip */}
            <div className="hud-panel rounded-xl px-3.5 py-2.5 flex items-center justify-between gap-3">
              <div>
                <div className="text-[11px] font-medium text-[#E5C187]">مسیر انتخاب‌شده</div>
                <div className="text-sm font-bold text-[#FFF8F5]">
                  {currentRegion.nameFa} — {currentRegion.subtitleFa}
                </div>
              </div>
              <div className="text-left shrink-0">
                <div className="font-mono-num text-xs font-bold text-[#83D4CF]">
                  {currentRegion.distanceKm.toFixed(1)} km
                </div>
                <div className="text-[10px] text-[#DFC0B6]">{currentRegion.difficultyFa}</div>
              </div>
            </div>

            {/* Primary & Secondary Action Stack (<= 3 menu actions) */}
            <div className="flex flex-col gap-2">
              <button
                type="button"
                data-start="true"
                onClick={onStart}
                className="w-full py-3 px-5 rounded-xl bg-[#973305] hover:bg-[#B84A1E] active:scale-[0.98] text-[#FFFFFF] font-bold text-base border border-[#FFB59B]/35 shadow-lg transition-transform cursor-pointer flex items-center justify-center gap-2"
              >
                <span>شروع سفر</span>
                <span className="font-mono-num text-[11px] opacity-80 hidden lg:inline">
                  [Enter]
                </span>
              </button>

              <div className="grid grid-cols-2 gap-2">
                <button
                  type="button"
                  onClick={() => setActiveSheet('routes')}
                  className="hud-panel hover:border-[#E5C187] active:scale-[0.98] rounded-xl py-2.5 px-3 text-xs sm:text-sm font-semibold text-[#FFF8F5] flex items-center justify-center gap-2 cursor-pointer transition-colors"
                >
                  <MapIcon className="w-4 h-4 text-[#83D4CF]" />
                  <span>انتخاب مسیر</span>
                </button>

                <button
                  type="button"
                  onClick={() => setActiveSheet('suspension')}
                  className="hud-panel hover:border-[#E5C187] active:scale-[0.98] rounded-xl py-2.5 px-3 text-xs sm:text-sm font-semibold text-[#FFF8F5] flex items-center justify-center gap-2 cursor-pointer transition-colors"
                >
                  <SuspensionIcon className="w-4 h-4 text-[#E5C187]" />
                  <span>تنظیم کمک‌فنر</span>
                </button>
              </div>
            </div>

            {/* Concise grounded fuel instruction from reference copy */}
            <p className="text-[11px] sm:text-xs text-[#EFE0D6] bg-[#19120C]/78 border border-[#57423B]/80 rounded-xl px-3 py-2 leading-relaxed">
              قوطی‌های فیروزه‌ای سوخت‌اند؛ به سمتشان برو و پیش از تمام‌شدن بنزین به مقصد برس.
            </p>
          </div>
        )}

        {/* Route & Vehicle Paint Selector Sheet */}
        {activeSheet === 'routes' && (
          <div
            className="pointer-events-auto hud-panel-solid rounded-2xl w-full max-w-2xl max-h-[82dvh] flex flex-col overflow-hidden shadow-2xl"
            role="dialog"
            aria-label="انتخاب مسیر و رنگ خودرو"
          >
            <div className="flex items-center justify-between px-4 py-2.5 border-b border-[#57423B] bg-[#211A14]">
              <h2 className="text-sm sm:text-base font-bold text-[#FFF8F5]">
                انتخاب مسیر کویری و رنگ بدنه
              </h2>
              <button
                type="button"
                onClick={() => setActiveSheet('none')}
                className="px-3 py-1 rounded-lg text-xs font-bold bg-[#302822] text-[#EFE0D6] border border-[#57423B] hover:border-[#E5C187] cursor-pointer"
              >
                بازگشت
              </button>
            </div>

            <div className="p-3 overflow-y-auto kn-scroll space-y-3">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                {REGIONS.map((region) => {
                  const selected = progress.selectedRegion === region.id;
                  const completed = progress.completedRegions.includes(region.id);
                  const bestSec = progress.bestTimesSec[region.id];
                  return (
                    <button
                      key={region.id}
                      type="button"
                      onClick={() => onSelectRegion(region.id)}
                      className={`text-right rounded-xl p-3 border transition-colors cursor-pointer flex flex-col gap-1.5 ${
                        selected
                          ? 'bg-[#302822] border-[#B84A1E] ring-1 ring-[#B84A1E]'
                          : 'bg-[#211A14] border-[#57423B] hover:border-[#8B7169]'
                      }`}
                    >
                      <div className="flex items-center justify-between gap-2">
                        <span className="font-bold text-sm text-[#FFF8F5]">{region.nameFa}</span>
                        <div className="flex items-center gap-1.5">
                          {completed && (
                            <span className="text-[10px] font-semibold px-1.5 py-0.5 rounded bg-[#005F5C] text-[#ADFFF9]">
                              تکمیل‌شده
                            </span>
                          )}
                          <span className="text-[10px] font-semibold px-1.5 py-0.5 rounded bg-[#3C332D] text-[#E5C187]">
                            {region.difficultyFa}
                          </span>
                        </div>
                      </div>
                      <div className="text-[11px] font-medium text-[#FFB59B]">
                        {region.subtitleFa}
                      </div>
                      <p className="text-[11px] text-[#DFC0B6] leading-relaxed line-clamp-2">
                        {region.descriptionFa}
                      </p>
                      <div className="flex items-center justify-between pt-1 border-t border-[#57423B]/50 text-[11px]">
                        <span className="font-mono-num text-[#83D4CF]">
                          {region.distanceKm.toFixed(1)} km · {region.pois.length} نقطه
                        </span>
                        {bestSec !== undefined && (
                          <span className="font-mono-num text-[#E5C187]">
                            بهترین: {formatTime(bestSec)}
                          </span>
                        )}
                      </div>
                    </button>
                  );
                })}
              </div>

              {/* Paint finish selector */}
              <div className="flex flex-wrap items-center justify-between gap-2 pt-2 border-t border-[#57423B]">
                <span className="text-xs font-semibold text-[#EFE0D6]">رنگ بدنه لندکروزر:</span>
                <div className="flex items-center gap-2">
                  {PAINT_FINISHES.map((p) => {
                    const active = progress.paintFinish === p.id;
                    return (
                      <button
                        key={p.id}
                        type="button"
                        onClick={() => onSelectPaint(p.id)}
                        className={`flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs border cursor-pointer ${
                          active
                            ? 'bg-[#302822] border-[#FFB59B] text-[#FFF8F5] font-bold'
                            : 'bg-[#211A14] border-[#57423B] text-[#DFC0B6]'
                        }`}
                      >
                        <span
                          className="w-3.5 h-3.5 rounded-full border border-[#130D08]"
                          style={{ backgroundColor: p.css }}
                        />
                        <span>{p.nameFa}</span>
                      </button>
                    );
                  })}
                </div>
              </div>
            </div>

            <div className="px-4 py-2.5 border-t border-[#57423B] bg-[#211A14] flex justify-end">
              <button
                type="button"
                data-start="true"
                onClick={onStart}
                className="px-5 py-2 rounded-xl bg-[#973305] hover:bg-[#B84A1E] text-[#FFFFFF] text-xs sm:text-sm font-bold cursor-pointer"
              >
                شروع سفر در {currentRegion.nameFa}
              </button>
            </div>
          </div>
        )}

        {/* Suspension & Survival Difficulty Sheet */}
        {activeSheet === 'suspension' && (
          <div
            className="pointer-events-auto hud-panel-solid rounded-2xl w-full max-w-xl max-h-[82dvh] flex flex-col overflow-hidden shadow-2xl"
            role="dialog"
            aria-label="تنظیم کمک‌فنر و سختی بقا"
          >
            <div className="flex items-center justify-between px-4 py-2.5 border-b border-[#57423B] bg-[#211A14]">
              <h2 className="text-sm sm:text-base font-bold text-[#FFF8F5]">
                تنظیم کمک‌فنر و حالت بقا
              </h2>
              <button
                type="button"
                onClick={() => setActiveSheet('none')}
                className="px-3 py-1 rounded-lg text-xs font-bold bg-[#302822] text-[#EFE0D6] border border-[#57423B] hover:border-[#E5C187] cursor-pointer"
              >
                تأیید و بازگشت
              </button>
            </div>

            <div className="p-3.5 overflow-y-auto kn-scroll space-y-3.5">
              {/* Presets */}
              <div className="grid grid-cols-3 gap-2">
                {(['soft', 'balanced', 'firm'] as SuspensionPresetId[]).map((pid) => {
                  const item = SUSPENSION_PRESETS[pid];
                  const active = progress.suspension.preset === pid;
                  return (
                    <button
                      key={pid}
                      type="button"
                      onClick={() => applyPreset(pid)}
                      className={`p-2 rounded-xl border text-right cursor-pointer transition-colors ${
                        active
                          ? 'bg-[#302822] border-[#B84A1E] text-[#FFF8F5]'
                          : 'bg-[#211A14] border-[#57423B] text-[#DFC0B6]'
                      }`}
                    >
                      <div className="text-xs font-bold">{item.nameFa}</div>
                      <div className="text-[10px] text-[#DFC0B6] mt-0.5 leading-snug">
                        {item.hintFa}
                      </div>
                    </button>
                  );
                })}
              </div>

              {/* 3 Mechanical Sliders from Roadmap 5.1 */}
              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 bg-[#211A14] p-3 rounded-xl border border-[#57423B]">
                <label className="flex flex-col gap-1.5 text-xs">
                  <div className="flex justify-between">
                    <span className="font-semibold text-[#EFE0D6]">سختی فنر</span>
                    <span className="font-mono-num text-[#E5C187]">
                      {Math.round(progress.suspension.stiffness * 100)}٪
                    </span>
                  </div>
                  <input
                    type="range"
                    min={0.6}
                    max={1.5}
                    step={0.05}
                    value={progress.suspension.stiffness}
                    onChange={(e) =>
                      onUpdateSuspension({
                        ...progress.suspension,
                        stiffness: Number(e.target.value),
                      })
                    }
                    className="kn-slider"
                  />
                </label>

                <label className="flex flex-col gap-1.5 text-xs">
                  <div className="flex justify-between">
                    <span className="font-semibold text-[#EFE0D6]">دمپینگ (میرایی)</span>
                    <span className="font-mono-num text-[#E5C187]">
                      {Math.round(progress.suspension.damping * 100)}٪
                    </span>
                  </div>
                  <input
                    type="range"
                    min={0.6}
                    max={1.5}
                    step={0.05}
                    value={progress.suspension.damping}
                    onChange={(e) =>
                      onUpdateSuspension({
                        ...progress.suspension,
                        damping: Number(e.target.value),
                      })
                    }
                    className="kn-slider"
                  />
                </label>

                <label className="flex flex-col gap-1.5 text-xs">
                  <div className="flex justify-between">
                    <span className="font-semibold text-[#EFE0D6]">ارتفاع شاسی</span>
                    <span className="font-mono-num text-[#E5C187]">
                      {Math.round(progress.suspension.rideHeight * 100)}٪
                    </span>
                  </div>
                  <input
                    type="range"
                    min={0.85}
                    max={1.25}
                    step={0.05}
                    value={progress.suspension.rideHeight}
                    onChange={(e) =>
                      onUpdateSuspension({
                        ...progress.suspension,
                        rideHeight: Number(e.target.value),
                      })
                    }
                    className="kn-slider"
                  />
                </label>
              </div>

              {/* Survival vs Relaxed Difficulty Mode */}
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 bg-[#211A14] p-3 rounded-xl border border-[#57423B]">
                <div>
                  <div className="text-xs font-bold text-[#FFF8F5]">حالت سختی بقا</div>
                  <div className="text-[11px] text-[#DFC0B6]">
                    در حالت آسان مصرف سوخت، غرق‌شدن ماسه و توفان شن ملایم‌تر است.
                  </div>
                </div>
                <div className="flex gap-2 shrink-0">
                  <button
                    type="button"
                    onClick={() => onSelectDifficulty('survival')}
                    className={`px-3 py-1.5 rounded-lg text-xs font-bold border cursor-pointer ${
                      progress.difficulty === 'survival'
                        ? 'bg-[#973305] border-[#FFB59B] text-[#FFFFFF]'
                        : 'bg-[#261E18] border-[#57423B] text-[#DFC0B6]'
                    }`}
                  >
                    بقا (واقع‌گرایانه)
                  </button>
                  <button
                    type="button"
                    onClick={() => onSelectDifficulty('relaxed')}
                    className={`px-3 py-1.5 rounded-lg text-xs font-bold border cursor-pointer ${
                      progress.difficulty === 'relaxed'
                        ? 'bg-[#005F5C] border-[#83D4CF] text-[#ADFFF9]'
                        : 'bg-[#261E18] border-[#57423B] text-[#DFC0B6]'
                    }`}
                  >
                    حالت آسان
                  </button>
                </div>
              </div>
            </div>
          </div>
        )}
      </div>

      {/* Single flat borderless bottom control hint line */}
      <div className="flex justify-center pb-0.5">
        <div className="px-3.5 py-1 rounded-full bg-[#19120C]/78 text-[11px] text-[#EFE0D6] font-medium">
          WASD / کلیدهای جهت و دکمه‌های لمسی رانندگی · Space ترمز دستی · L دنده ۴L · M نقشه · C دوربین · Esc توقف
        </div>
      </div>
    </div>
  );
};
