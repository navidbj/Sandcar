import { useCallback, useEffect, useRef, useState } from 'react';
import { DesertAudioEngine } from './game/audio';
import { KavirDesertScene } from './game/desertScene';
import {
  buildHudSnapshot,
  createInitialVehicleState,
  emitToast,
  stepVehicleSimulation,
  triggerRecoveryBoard,
} from './game/physics';
import { getRegion } from './game/regions';
import { loadProgress, recordExpeditionWin, saveProgress } from './game/storage';
import type {
  CameraMode,
  ControlInput,
  DifficultyMode,
  GamePhase,
  HudSnapshot,
  PaintFinishId,
  RegionId,
  RunSummary,
  SavedProgress,
  SuspensionConfig,
  TirePressureMode,
  Vec2,
  VehicleSimState,
} from './game/types';
import { FullMapModal } from './components/FullMapModal';
import { GameHud } from './components/GameHud';
import type { FogRevealZone } from './components/Minimap';
import {
  OutcomeModal,
  PauseModal,
  PortraitOrientationNudge,
} from './components/StatusModals';
import { TitleOverlay } from './components/TitleOverlay';

const CAMERA_ORDER: CameraMode[] = ['chase', 'hood', 'overhead', 'cabin'];
const TIRE_ORDER: TirePressureMode[] = ['normal', 'low', 'high'];
const TIME_STOPS = [0.34, 0.5, 0.72, 0.94]; // morning, noon, sunset, night

export default function App() {
  const mountRef = useRef<HTMLDivElement | null>(null);
  const sceneRef = useRef<KavirDesertScene | null>(null);
  const audioRef = useRef<DesertAudioEngine | null>(null);

  const [progress, setProgress] = useState<SavedProgress>(() => loadProgress());
  const progressRef = useRef<SavedProgress>(progress);
  progressRef.current = progress;

  const autostart =
    typeof window !== 'undefined' &&
    new URLSearchParams(window.location.search).get('autostart') === '1';

  const [phase, setPhase] = useState<GamePhase>(() => (autostart ? 'playing' : 'title'));
  const phaseRef = useRef<GamePhase>(phase);
  phaseRef.current = phase;

  const [cameraMode, setCameraMode] = useState<CameraMode>('chase');
  const cameraModeRef = useRef<CameraMode>('chase');
  cameraModeRef.current = cameraMode;

  const [fullMapOpen, setFullMapOpen] = useState(false);
  const fullMapOpenRef = useRef(false);
  fullMapOpenRef.current = fullMapOpen;

  const [customWaypoint, setCustomWaypoint] = useState<Vec2 | null>(null);
  const customWaypointRef = useRef<Vec2 | null>(null);
  customWaypointRef.current = customWaypoint;

  const [runSummary, setRunSummary] = useState<RunSummary | null>(null);

  // Portrait orientation check for mobile phones (dismissible so any viewport remains usable)
  const [isPortraitMobile, setIsPortraitMobile] = useState(false);
  const [portraitDismissed, setPortraitDismissed] = useState(false);

  // Mutable high-frequency simulation refs (decoupled from React 60Hz reconciliation)
  const simRef = useRef<VehicleSimState>(createInitialVehicleState(progress.selectedRegion));
  const revealZonesRef = useRef<FogRevealZone[]>([
    { x: 0, z: 0, radius: 320 },
  ]);
  const [revealZonesUi, setRevealZonesUi] = useState<FogRevealZone[]>([
    { x: 0, z: 0, radius: 320 },
  ]);
  const [collectedPoisUi, setCollectedPoisUi] = useState<string[]>([]);

  const [hud, setHud] = useState<HudSnapshot>(() =>
    buildHudSnapshot(simRef.current, progress.selectedRegion, null),
  );

  // Unified input state (keyboard + multi-touch pedals)
  const keysHeldRef = useRef<Set<string>>(new Set());
  const touchStateRef = useRef({
    left: false,
    right: false,
    gas: false,
    brake: false,
    handbrake: false,
  });
  const [touchActiveUi, setTouchActiveUi] = useState({
    left: false,
    right: false,
    gas: false,
    brake: false,
    handbrake: false,
  });

  // Sync document.body.dataset.state for deterministic game state tracking
  useEffect(() => {
    const mapped = phase === 'victory' ? 'gameover' : phase;
    document.body.dataset.state = mapped;
  }, [phase]);

  // Monitor mobile portrait vs landscape orientation
  useEffect(() => {
    const checkOrientation = () => {
      const w = window.innerWidth;
      const h = window.innerHeight;
      setIsPortraitMobile(w < 640 && h > w * 1.12);
    };
    checkOrientation();
    window.addEventListener('resize', checkOrientation);
    window.addEventListener('orientationchange', checkOrientation);
    return () => {
      window.removeEventListener('resize', checkOrientation);
      window.removeEventListener('orientationchange', checkOrientation);
    };
  }, []);

  const clearAllInputs = useCallback(() => {
    keysHeldRef.current.clear();
    touchStateRef.current = {
      left: false,
      right: false,
      gas: false,
      brake: false,
      handbrake: false,
    };
    setTouchActiveUi({
      left: false,
      right: false,
      gas: false,
      brake: false,
      handbrake: false,
    });
  }, []);

  const resetExpedition = useCallback(
    (regionId: RegionId, nextPhase: GamePhase) => {
      clearAllInputs();
      const fresh = createInitialVehicleState(regionId);
      simRef.current = fresh;
      const region = getRegion(regionId);
      const initialReveal = [{ x: region.startPos.x, z: region.startPos.z, radius: 320 }];
      revealZonesRef.current = initialReveal;
      setRevealZonesUi(initialReveal);
      setCollectedPoisUi([]);
      setCustomWaypoint(null);
      setFullMapOpen(false);
      setRunSummary(null);
      sceneRef.current?.setRegion(regionId);
      setHud(buildHudSnapshot(fresh, regionId, null));
      phaseRef.current = nextPhase;
      setPhase(nextPhase);
      document.body.dataset.state = nextPhase === 'victory' ? 'gameover' : nextPhase;
    },
    [clearAllInputs],
  );

  const startExpedition = useCallback(() => {
    if (document.activeElement instanceof HTMLElement) {
      document.activeElement.blur();
    }
    audioRef.current?.unlock();
    audioRef.current?.setMuted(progressRef.current.muted);
    // Attempt screen orientation lock on mobile browsers if supported (silently ignored on desktop)
    try {
      const orientation = screen.orientation as unknown as { lock?: (o: string) => Promise<void> };
      void orientation?.lock?.('landscape')?.catch(() => {});
    } catch {
      // Orientation lock optional
    }
    resetExpedition(progressRef.current.selectedRegion, 'playing');
  }, [resetExpedition]);

  const handleSelectRegion = useCallback(
    (regionId: RegionId) => {
      setProgress((prev) => {
        const next = { ...prev, selectedRegion: regionId };
        progressRef.current = next;
        saveProgress(next);
        return next;
      });
      const fresh = createInitialVehicleState(regionId);
      simRef.current = fresh;
      sceneRef.current?.setRegion(regionId);
      setHud(buildHudSnapshot(fresh, regionId, null));
    },
    [],
  );

  const handleSelectPaint = useCallback((paintFinish: PaintFinishId) => {
    setProgress((prev) => {
      const next = { ...prev, paintFinish };
      progressRef.current = next;
      saveProgress(next);
      return next;
    });
    sceneRef.current?.setPaintFinish(paintFinish);
  }, []);

  const handleUpdateSuspension = useCallback((suspension: SuspensionConfig) => {
    setProgress((prev) => {
      const next = { ...prev, suspension };
      progressRef.current = next;
      saveProgress(next);
      return next;
    });
  }, []);

  const handleSelectDifficulty = useCallback((difficulty: DifficultyMode) => {
    setProgress((prev) => {
      const next = { ...prev, difficulty };
      progressRef.current = next;
      saveProgress(next);
      return next;
    });
  }, []);

  const handleToggleMute = useCallback(() => {
    setProgress((prev) => {
      const muted = !prev.muted;
      const next = { ...prev, muted };
      saveProgress(next);
      audioRef.current?.setMuted(muted);
      return next;
    });
  }, []);

  const handleToggle4L = useCallback(() => {
    const s = simRef.current;
    s.lowRange4L = !s.lowRange4L;
    emitToast(
      s,
      s.lowRange4L ? 'دنده سنگین ۴L فعال شد (گشتاور بالا)' : 'دنده عادی ۴H فعال شد',
      'terracotta',
    );
  }, []);

  const handleToggleDiffLock = useCallback(() => {
    const s = simRef.current;
    s.diffLock = !s.diffLock;
    emitToast(
      s,
      s.diffLock ? 'قفل دیفرانسیل فعال شد' : 'قفل دیفرانسیل غیرفعال شد',
      'ochre',
    );
  }, []);

  const handleCycleTirePressure = useCallback(() => {
    const s = simRef.current;
    const idx = TIRE_ORDER.indexOf(s.tirePressure);
    const next = TIRE_ORDER[(idx + 1) % TIRE_ORDER.length];
    s.tirePressure = next;
    emitToast(
      s,
      next === 'low'
        ? 'باد لاستیک کم شد — مناسب ماسه نرم'
        : next === 'high'
        ? 'باد لاستیک زیاد شد — مناسب دشت سفت'
        : 'باد لاستیک در حالت عادی',
      'teal',
    );
  }, []);

  const handleTriggerRecovery = useCallback(() => {
    triggerRecoveryBoard(simRef.current, progressRef.current.selectedRegion);
  }, []);

  const handleCycleCamera = useCallback(() => {
    setCameraMode((prev) => {
      const next = CAMERA_ORDER[(CAMERA_ORDER.indexOf(prev) + 1) % CAMERA_ORDER.length];
      return next;
    });
  }, []);

  const handleCycleTimeOfDay = useCallback(() => {
    const s = simRef.current;
    const nextStop = TIME_STOPS.find((t) => t > s.timeOfDay + 0.05) ?? TIME_STOPS[0];
    s.timeOfDay = nextStop;
    const label =
      nextStop < 0.4
        ? 'صبح کویر'
        : nextStop < 0.6
        ? 'ظهر داغ'
        : nextStop < 0.85
        ? 'غروب طلایی'
        : 'شب کویر (چراغ‌ها روشن)';
    emitToast(s, `زمان به «${label}» تغییر کرد`, 'ochre');
  }, []);

  // Touch control helper
  const makeTouchSetter = useCallback(
    (key: 'left' | 'right' | 'gas' | 'brake' | 'handbrake') => (pressed: boolean) => {
      audioRef.current?.unlock();
      if (touchStateRef.current[key] === pressed) return;
      touchStateRef.current[key] = pressed;
      setTouchActiveUi({ ...touchStateRef.current });
    },
    [],
  );

  // Unified keyboard listener on window
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      const code = e.code;
      const curPhase = phaseRef.current;

      if (curPhase === 'title' && (code === 'Enter' || code === 'Space')) {
        // Avoid hijacking Enter/Space when a route or suspension dialog sheet is open
        if (document.querySelector('[role="dialog"]')) {
          return;
        }
        // Avoid double-triggering if user focused a specific secondary button
        if (!(document.activeElement instanceof HTMLButtonElement && document.activeElement.dataset.start !== 'true')) {
          e.preventDefault();
          startExpedition();
          return;
        }
      }

      if (code === 'Escape' || code === 'KeyP') {
        if (curPhase === 'title') return;
        e.preventDefault();
        if (fullMapOpenRef.current) {
          setFullMapOpen(false);
          return;
        }
        if (curPhase === 'playing') {
          clearAllInputs();
          setPhase('paused');
        } else if (curPhase === 'paused') {
          setPhase('playing');
        }
        return;
      }

      if (curPhase === 'playing') {
        if (!e.repeat && code === 'KeyM') {
          e.preventDefault();
          setFullMapOpen((v) => {
            const next = !v;
            if (next) clearAllInputs();
            return next;
          });
          return;
        }

        // Ignore driving and shortcut keys while Full Map modal is open
        if (fullMapOpenRef.current) {
          return;
        }

        if (!e.repeat) {
          if (code === 'KeyC') {
            e.preventDefault();
            handleCycleCamera();
            return;
          }
          if (code === 'KeyL') {
            e.preventDefault();
            handleToggle4L();
            return;
          }
          if (code === 'KeyK') {
            e.preventDefault();
            handleToggleDiffLock();
            return;
          }
          if (code === 'KeyT') {
            e.preventDefault();
            handleCycleTirePressure();
            return;
          }
          if (code === 'KeyF') {
            e.preventDefault();
            handleTriggerRecovery();
            return;
          }
          if (code === 'KeyH') {
            e.preventDefault();
            handleToggleMute();
            return;
          }
          if (code === 'KeyR') {
            e.preventDefault();
            resetExpedition(progressRef.current.selectedRegion, 'playing');
            return;
          }
        }

        if (
          code === 'ArrowUp' ||
          code === 'ArrowDown' ||
          code === 'ArrowLeft' ||
          code === 'ArrowRight' ||
          code === 'Space'
        ) {
          e.preventDefault();
        }
        audioRef.current?.unlock();
        keysHeldRef.current.add(code);
      }
    };

    const onKeyUp = (e: KeyboardEvent) => {
      keysHeldRef.current.delete(e.code);
    };

    const onBlur = () => {
      clearAllInputs();
    };

    const onVisibility = () => {
      if (document.hidden) clearAllInputs();
    };

    window.addEventListener('keydown', onKeyDown);
    window.addEventListener('keyup', onKeyUp);
    window.addEventListener('blur', onBlur);
    document.addEventListener('visibilitychange', onVisibility);
    return () => {
      window.removeEventListener('keydown', onKeyDown);
      window.removeEventListener('keyup', onKeyUp);
      window.removeEventListener('blur', onBlur);
      document.removeEventListener('visibilitychange', onVisibility);
    };
  }, [
    clearAllInputs,
    handleCycleCamera,
    handleCycleTirePressure,
    handleToggle4L,
    handleToggleDiffLock,
    handleToggleMute,
    handleTriggerRecovery,
    resetExpedition,
    startExpedition,
  ]);

  // Mount Three.js scene + Audio + Simulation Loop ONCE (isolated from React HUD re-renders!)
  useEffect(() => {
    const container = mountRef.current;
    if (!container) return;

    const desertScene = new KavirDesertScene(
      container,
      progressRef.current.selectedRegion,
      progressRef.current.paintFinish,
    );
    sceneRef.current = desertScene;

    const audio = new DesertAudioEngine();
    audio.setMuted(progressRef.current.muted);
    audioRef.current = audio;

    const ro = new ResizeObserver(() => {
      desertScene.resize();
    });
    ro.observe(container);

    let active = true;
    let rafId = 0;
    let timerId = 0;
    let lastTime = performance.now();
    let hudAccum = 0;
    let fogAccum = 0;

    const tick = () => {
      if (!active) return;
      const now = performance.now();
      const rawDt = (now - lastTime) / 1000;
      lastTime = now;
      const dt = Math.min(Math.max(rawDt, 0.004), 0.05);

      const curPhase = phaseRef.current;
      const sim = simRef.current;
      const prog = progressRef.current;

      // Gather unified held inputs
      const keys = keysHeldRef.current;
      const touch = touchStateRef.current;
      const throttle =
        keys.has('KeyW') || keys.has('ArrowUp') || touch.gas ? 1 : 0;
      const brake =
        keys.has('KeyS') || keys.has('ArrowDown') || touch.brake ? 1 : 0;
      const steerLeft = keys.has('KeyA') || keys.has('ArrowLeft') || touch.left;
      const steerRight = keys.has('KeyD') || keys.has('ArrowRight') || touch.right;
      const steer = (steerRight ? 1 : 0) - (steerLeft ? 1 : 0);
      const handbrake = keys.has('Space') || touch.handbrake;

      const input: ControlInput = { throttle, brake, steer, handbrake };

      if (curPhase === 'playing' && !fullMapOpenRef.current) {
        const stepRes = stepVehicleSimulation(
          sim,
          input,
          prog.selectedRegion,
          prog.suspension,
          prog.difficulty,
          dt,
        );

        // Trigger synchronized procedural audio events
        audio.updateContinuous(
          true,
          sim.rpm,
          sim.speedKmh,
          throttle,
          sim.sandstormIntensity,
        );
        if (sim.lastImpactStrength > 0.12) {
          audio.playImpact(sim.lastImpactStrength);
        }
        if (sim.lastPickupKind) {
          audio.playPickup(sim.lastPickupKind);
          setCollectedPoisUi([...sim.collectedPoiIds]);
        }

        // Fog of War reveal along vehicle path (1x/sec) or wide viewpoint burst
        fogAccum += dt;
        if (stepRes.revealedPoiRadius) {
          revealZonesRef.current = [...revealZonesRef.current, stepRes.revealedPoiRadius];
          setRevealZonesUi(revealZonesRef.current);
        } else if (fogAccum >= 1.1) {
          fogAccum = 0;
          const zones = revealZonesRef.current;
          const last = zones[zones.length - 1];
          if (!last || Math.hypot(sim.x - last.x, sim.z - last.z) > 85) {
            const nextZones = [...zones, { x: sim.x, z: sim.z, radius: 175 }];
            revealZonesRef.current = nextZones.slice(-80);
            setRevealZonesUi(revealZonesRef.current);
          }
        }

        // Handle Victory / Defeat transitions
        if (stepRes.outcome === 'victory' || stepRes.outcome === 'gameover') {
          clearAllInputs();
          audio.updateContinuous(false, 800, 0, 0, 0);
          const region = getRegion(prog.selectedRegion);
          let isNewBest = false;
          if (stepRes.outcome === 'victory') {
            audio.playVictory();
            const rec = recordExpeditionWin(prog, prog.selectedRegion, sim.elapsedSec);
            isNewBest = rec.isNewBest;
            setProgress(rec.next);
          }
          setRunSummary({
            outcome: stepRes.outcome,
            failReason: sim.failReason,
            regionId: prog.selectedRegion,
            regionNameFa: region.nameFa,
            elapsedSec: sim.elapsedSec,
            distanceTraveledKm: Math.round((sim.distanceTraveled / 1000) * 100) / 100,
            distanceRemainingKm: Math.round((sim.distanceToDest / 1000) * 100) / 100,
            fuelRemaining: sim.fuel,
            hullRemaining: sim.hullHealth,
            poisFound: sim.collectedPoiIds.length,
            totalPois: region.pois.length,
            isNewBest,
          });
          setHud(buildHudSnapshot(sim, prog.selectedRegion, customWaypointRef.current));
          phaseRef.current = stepRes.outcome;
          setPhase(stepRes.outcome);
        }

        // Throttle React HUD reconciliation to ~10Hz
        hudAccum += dt;
        if (hudAccum >= 0.1) {
          hudAccum = 0;
          setHud(buildHudSnapshot(sim, prog.selectedRegion, customWaypointRef.current));
        }
      } else {
        audio.updateContinuous(false, 800, 0, 0, 0);
      }

      desertScene.renderFrame(
        sim,
        curPhase,
        cameraModeRef.current,
        brake > 0.1 || handbrake,
        dt,
      );

      if (desertScene.isSoftwareGl) {
        desertScene.scheduleAfterDraw(tick, (id) => {
          timerId = id;
        });
      } else {
        rafId = requestAnimationFrame(tick);
      }
    };

    tick();

    return () => {
      active = false;
      cancelAnimationFrame(rafId);
      clearTimeout(timerId);
      ro.disconnect();
      audio.dispose();
      desertScene.dispose();
      sceneRef.current = null;
      audioRef.current = null;
    };
  }, [clearAllInputs]);

  const currentRegion = getRegion(progress.selectedRegion);

  return (
    <main className="relative w-screen h-[100dvh] overflow-hidden bg-[#19120C]">
      {/* Isolated WebGL canvas mount container (never re-rendered by HUD updates) */}
      <div ref={mountRef} className="fixed inset-0 z-0" />

      {/* Title Screen Overlay */}
      {phase === 'title' && (
        <TitleOverlay
          progress={progress}
          onSelectRegion={handleSelectRegion}
          onSelectPaint={handleSelectPaint}
          onUpdateSuspension={handleUpdateSuspension}
          onSelectDifficulty={handleSelectDifficulty}
          onStart={startExpedition}
        />
      )}

      {/* Active Gameplay Landscape HUD */}
      {phase === 'playing' && (
        <GameHud
          hud={hud}
          regionId={progress.selectedRegion}
          cameraMode={cameraMode}
          muted={progress.muted}
          collectedPoiIds={collectedPoisUi}
          revealZones={revealZonesUi}
          customWaypoint={customWaypoint}
          touchActive={touchActiveUi}
          touchHandlers={{
            onSteerLeft: makeTouchSetter('left'),
            onSteerRight: makeTouchSetter('right'),
            onThrottle: makeTouchSetter('gas'),
            onBrake: makeTouchSetter('brake'),
            onHandbrake: makeTouchSetter('handbrake'),
          }}
          onToggle4L={handleToggle4L}
          onToggleDiffLock={handleToggleDiffLock}
          onCycleTirePressure={handleCycleTirePressure}
          onTriggerRecovery={handleTriggerRecovery}
          onCycleCamera={handleCycleCamera}
          onCycleTimeOfDay={handleCycleTimeOfDay}
          onToggleMute={handleToggleMute}
          onOpenFullMap={() => {
            clearAllInputs();
            setFullMapOpen(true);
          }}
          onPause={() => {
            clearAllInputs();
            setPhase('paused');
          }}
        />
      )}

      {/* Full Expedition Map Modal */}
      {phase === 'playing' && fullMapOpen && (
        <FullMapModal
          regionId={progress.selectedRegion}
          carX={hud.x}
          carZ={-hud.z}
          heading={hud.heading}
          collectedPoiIds={collectedPoisUi}
          revealZones={revealZonesUi}
          customWaypoint={customWaypoint}
          onSetWaypoint={(wp) => {
            customWaypointRef.current = wp;
            setCustomWaypoint(wp);
            setHud(buildHudSnapshot(simRef.current, progressRef.current.selectedRegion, wp));
          }}
          onClose={() => setFullMapOpen(false)}
        />
      )}

      {/* Pause Modal */}
      {phase === 'paused' && (
        <PauseModal
          regionNameFa={currentRegion.nameFa}
          onResume={() => setPhase('playing')}
          onRestart={() => resetExpedition(progress.selectedRegion, 'playing')}
          onReturnTitle={() => resetExpedition(progress.selectedRegion, 'title')}
        />
      )}

      {/* Victory / Defeat Modal */}
      {(phase === 'victory' || phase === 'gameover') && runSummary && (
        <OutcomeModal
          summary={runSummary}
          onRetry={() => resetExpedition(progress.selectedRegion, 'playing')}
          onNextRegion={(nextId) => {
            handleSelectRegion(nextId);
            resetExpedition(nextId, 'playing');
          }}
          onReturnTitle={() => resetExpedition(progress.selectedRegion, 'title')}
        />
      )}

      {/* Dismissible Mobile Portrait Orientation Nudge */}
      {isPortraitMobile && !portraitDismissed && (
        <PortraitOrientationNudge onDismiss={() => setPortraitDismissed(true)} />
      )}
    </main>
  );
}
