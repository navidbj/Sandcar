export type GamePhase = 'title' | 'playing' | 'paused' | 'victory' | 'gameover';

export type RegionId = 'lut' | 'kaluts' | 'maranjab' | 'rig_jenn';

export type SurfaceId =
  | 0 // soft_sand
  | 1 // firm_sand
  | 2 // gravel
  | 3 // salt_dry
  | 4 // salt_wet
  | 5 // clay_rock
  | 6; // trail

export interface SurfaceDef {
  id: SurfaceId;
  nameFa: string;
  grip: number;
  sinkRate: number;
  fuelMult: number;
  dragMult: number;
  colorHex: number;
  dustHex: number;
}

export type PoiType = 'camp' | 'fuel' | 'oasis' | 'viewpoint' | 'landmark' | 'hazard' | 'destination';

export interface PoiDef {
  id: string;
  type: PoiType;
  nameFa: string;
  x: number;
  z: number;
  radius: number;
  fuelAmount?: number;
  revealRadius?: number;
  isProcedural?: boolean;
}

export interface Vec2 {
  x: number;
  z: number;
}

export interface RegionDef {
  id: RegionId;
  nameFa: string;
  subtitleFa: string;
  descriptionFa: string;
  difficultyFa: 'متوسط' | 'سخت' | 'بسیار سخت';
  difficultyLevel: 1 | 2 | 3;
  seed: number;
  distanceKm: number;
  worldRadius: number;
  startPos: Vec2;
  startHeading: number; // radians, 0 = -Z (North)
  ambientHeat: number; // 0..1 base ambient desert heat
  sandstormChance: number;
  baseSkyTopHex: number;
  baseSkyHorizonHex: number;
  trailPoints: Vec2[];
  pois: PoiDef[];
}

export type PaintFinishId = 'terracotta' | 'sand' | 'white' | 'olive';

export interface PaintFinishDef {
  id: PaintFinishId;
  nameFa: string;
  hex: number;
  css: string;
}

export type SuspensionPresetId = 'soft' | 'balanced' | 'firm';

export interface SuspensionConfig {
  preset: SuspensionPresetId;
  stiffness: number; // 0.6 .. 1.5
  damping: number;   // 0.6 .. 1.5
  rideHeight: number; // 0.85 .. 1.25
}

export type TirePressureMode = 'low' | 'normal' | 'high';

export type CameraMode = 'chase' | 'hood' | 'overhead' | 'cabin';

export type DifficultyMode = 'survival' | 'relaxed';

export interface ControlInput {
  throttle: number; // 0..1
  brake: number;    // 0..1 (also reverse when stopped)
  steer: number;    // -1 (left) .. +1 (right)
  handbrake: boolean;
}

export interface WheelSimState {
  compression: number; // 0..1
  groundY: number;
  surface: SurfaceId;
  grounded: boolean;
  spinAngle: number;
  steerAngle: number;
}

export interface SimToastEvent {
  id: number;
  textFa: string;
  tone: 'teal' | 'ochre' | 'terracotta' | 'error';
}

export interface VehicleSimState {
  x: number;
  y: number;
  z: number;
  vy: number;
  heading: number; // radians (0 = facing -Z North, positive = turning left/CCW)
  forwardSpeed: number; // m/s
  lateralSpeed: number; // m/s
  speedKmh: number;
  pitch: number; // radians
  roll: number; // radians
  pitchVel: number;
  rollVel: number;
  rpm: number; // 800..5600
  gear: number; // -1 = R, 1..5
  steerVisual: number; // smoothed steer -1..1
  fuel: number; // liters
  maxFuel: number;
  engineTemp: number; // 40..120 C
  hullHealth: number; // 0..100
  sinkDepth: number; // 0..1
  lowRange4L: boolean;
  diffLock: boolean;
  tirePressure: TirePressureMode;
  surface: SurfaceId;
  slopeDeg: number;
  suspensionPct: number; // 0..100
  distanceTraveled: number; // meters
  distanceToDest: number; // meters
  rangeEstimateKm: number;
  elapsedSec: number;
  collectedPoiIds: string[];
  discoveredPoiIds: string[];
  wheels: [WheelSimState, WheelSimState, WheelSimState, WheelSimState];
  hitstopTimer: number;
  trauma: number; // 0..1 camera shake
  recoveryCooldown: number;
  inHeatZone: boolean;
  isOverheated: boolean;
  sandstormPhase: 'clear' | 'warning' | 'active';
  sandstormTimer: number;
  sandstormIntensity: number; // 0..1
  timeOfDay: number; // 0..1 (0.28 = morning, 0.5 = noon, 0.72 = sunset, 0.92 = night)
  failReason: 'fuel' | 'damage' | null;
  lastImpactStrength: number; // transient pulse for audio/particles
  lastPickupKind: 'fuel' | 'oasis' | 'viewpoint' | 'landmark' | null;
  toast: SimToastEvent | null;
  toastTimer: number;
}

export interface HudSnapshot {
  speedKmh: number;
  gear: number;
  rpm: number;
  fuel: number;
  maxFuel: number;
  rangeEstimateKm: number;
  distanceTraveledKm: number;
  distanceToDestKm: number;
  totalTripKm: number;
  slopeDeg: number;
  suspensionPct: number;
  engineTemp: number;
  hullHealth: number;
  sinkDepth: number;
  x: number;
  z: number;
  heading: number;
  targetBearingDeg: number;
  targetDistMeters: number;
  targetLabelFa: string;
  surfaceNameFa: string;
  surfaceId: SurfaceId;
  lowRange4L: boolean;
  diffLock: boolean;
  tirePressure: TirePressureMode;
  inHeatZone: boolean;
  isOverheated: boolean;
  sandstormPhase: 'clear' | 'warning' | 'active';
  sandstormTimer: number;
  timeOfDay: number;
  elapsedSec: number;
  collectedCount: number;
  discoveredCount: number;
  totalPois: number;
  recoveryCooldown: number;
  toast: SimToastEvent | null;
}

export interface RunSummary {
  outcome: 'victory' | 'gameover';
  failReason: 'fuel' | 'damage' | null;
  regionId: RegionId;
  regionNameFa: string;
  elapsedSec: number;
  distanceTraveledKm: number;
  distanceRemainingKm: number;
  fuelRemaining: number;
  hullRemaining: number;
  poisFound: number;
  totalPois: number;
  isNewBest: boolean;
}

export interface SavedProgress {
  selectedRegion: RegionId;
  paintFinish: PaintFinishId;
  suspension: SuspensionConfig;
  difficulty: DifficultyMode;
  muted: boolean;
  completedRegions: RegionId[];
  bestTimesSec: Partial<Record<RegionId, number>>;
}
