import { getRegion, SURFACES } from './regions';
import {
  getNearbyObstacles,
  getNearbySolidColliders,
  getPoisInRadius,
  getSurfaceType,
  getTerrainHeight,
  getTerrainSlopeAndNormal,
} from './terrain';
import type {
  ControlInput,
  DifficultyMode,
  HudSnapshot,
  RegionId,
  SimToastEvent,
  SurfaceId,
  SuspensionConfig,
  TirePressureMode,
  Vec2,
  VehicleSimState,
  WheelSimState,
} from './types';

export const WHEEL_OFFSETS: ReadonlyArray<{ lx: number; lz: number; isFront: boolean }> = [
  { lx: -0.95, lz: -1.42, isFront: true },  // FL
  { lx: 0.95, lz: -1.42, isFront: true },   // FR
  { lx: -0.95, lz: 1.38, isFront: false },  // RL
  { lx: 0.95, lz: 1.38, isFront: false },   // RR
];

export const WHEEL_RADIUS = 0.46;
export const REST_CLEARANCE = 0.62;
export const MAX_FUEL_LITERS = 45;

let toastCounter = 1;

function createWheel(): WheelSimState {
  return {
    compression: 0.4737,
    groundY: 0.6,
    surface: 1,
    grounded: true,
    spinAngle: 0,
    steerAngle: 0,
  };
}

export function wrapAngle(a: number): number {
  let r = a;
  while (r > Math.PI) r -= Math.PI * 2;
  while (r < -Math.PI) r += Math.PI * 2;
  return r;
}

export function createInitialVehicleState(regionId: RegionId): VehicleSimState {
  const region = getRegion(regionId);
  const sx = region.startPos.x;
  const sz = region.startPos.z;
  const groundY = getTerrainHeight(sx, sz, regionId);
  const dest = region.pois.find((p) => p.type === 'destination') ?? region.pois[region.pois.length - 1];
  const distToDest = Math.hypot(dest.x - sx, dest.z - sz);

  return {
    x: sx,
    y: groundY + REST_CLEARANCE,
    z: sz,
    vy: 0,
    heading: region.startHeading,
    forwardSpeed: 0,
    lateralSpeed: 0,
    speedKmh: 0,
    pitch: 0,
    roll: 0,
    pitchVel: 0,
    rollVel: 0,
    rpm: 850,
    gear: 1,
    steerVisual: 0,
    fuel: MAX_FUEL_LITERS,
    maxFuel: MAX_FUEL_LITERS,
    engineTemp: 62,
    hullHealth: 100,
    sinkDepth: 0,
    lowRange4L: false,
    diffLock: false,
    tirePressure: 'normal',
    surface: 6,
    slopeDeg: 0,
    suspensionPct: 35,
    distanceTraveled: 0,
    distanceToDest: distToDest,
    rangeEstimateKm: 3.4,
    elapsedSec: 0,
    collectedPoiIds: [],
    discoveredPoiIds: [region.pois[0].id],
    wheels: [createWheel(), createWheel(), createWheel(), createWheel()],
    hitstopTimer: 0,
    trauma: 0,
    recoveryCooldown: 0,
    inHeatZone: false,
    isOverheated: false,
    sandstormPhase: 'clear',
    sandstormTimer: 48,
    sandstormIntensity: 0,
    timeOfDay: 0.34, // golden morning desert sun
    failReason: null,
    lastImpactStrength: 0,
    lastPickupKind: null,
    toast: null,
    toastTimer: 0,
  };
}

export function getTirePressureModifiers(mode: TirePressureMode): {
  sinkMult: number;
  gripSandBonus: number;
  dragMult: number;
  fuelMult: number;
  labelFa: string;
} {
  if (mode === 'low') {
    return {
      sinkMult: 0.28,
      gripSandBonus: 0.24,
      dragMult: 1.12,
      fuelMult: 1.12,
      labelFa: 'کم (ماسه)',
    };
  }
  if (mode === 'high') {
    return {
      sinkMult: 1.55,
      gripSandBonus: -0.1,
      dragMult: 0.9,
      fuelMult: 0.94,
      labelFa: 'زیاد (جاده)',
    };
  }
  return {
    sinkMult: 1.0,
    gripSandBonus: 0,
    dragMult: 1.0,
    fuelMult: 1.0,
    labelFa: 'عادی',
  };
}

export function emitToast(
  state: VehicleSimState,
  textFa: string,
  tone: SimToastEvent['tone'],
): void {
  state.toast = { id: ++toastCounter, textFa, tone };
  state.toastTimer = 3.5;
}

/** Recovery nudge ("تخته ماسه") to break free from deep sand or upright the rig */
export function triggerRecoveryBoard(state: VehicleSimState, regionId: RegionId): boolean {
  if (state.recoveryCooldown > 0) return false;
  const gY = getTerrainHeight(state.x, state.z, regionId);
  state.sinkDepth = 0;
  state.y = Math.max(state.y, gY + REST_CLEARANCE + 0.35);
  state.vy = 1.6;
  state.roll *= 0.2;
  state.pitch *= 0.2;
  state.forwardSpeed = Math.max(state.forwardSpeed, 4.5);
  state.lateralSpeed = 0;
  state.recoveryCooldown = 6;
  emitToast(state, 'تخته ماسه زیر چرخ‌ها قرار گرفت — رها شدی!', 'teal');
  return true;
}

export interface StepResult {
  outcome: 'playing' | 'victory' | 'gameover';
  revealedPoiRadius: { x: number; z: number; radius: number } | null;
}

export function stepVehicleSimulation(
  state: VehicleSimState,
  input: ControlInput,
  regionId: RegionId,
  suspension: SuspensionConfig,
  difficulty: DifficultyMode,
  rawDt: number,
): StepResult {
  const dt = Math.min(Math.max(rawDt, 0.001), 0.05);
  state.lastImpactStrength = 0;
  state.lastPickupKind = null;

  // Decay trauma, toast timer, and hitstop in real dt
  state.trauma = Math.max(0, state.trauma - dt * 1.65);
  if (state.toastTimer > 0) {
    state.toastTimer = Math.max(0, state.toastTimer - dt);
    if (state.toastTimer === 0) {
      state.toast = null;
    }
  }
  if (state.recoveryCooldown > 0) {
    state.recoveryCooldown = Math.max(0, state.recoveryCooldown - dt);
  }
  if (state.hitstopTimer > 0) {
    state.hitstopTimer = Math.max(0, state.hitstopTimer - dt);
    return { outcome: 'playing', revealedPoiRadius: null };
  }

  const region = getRegion(regionId);
  state.elapsedSec += dt;

  // Gentle day-night cycle (~6 minutes full cycle)
  state.timeOfDay = (state.timeOfDay + dt / 360) % 1;

  // Sandstorm state machine
  state.sandstormTimer -= dt;
  if (state.sandstormPhase === 'clear' && state.sandstormTimer <= 0) {
    if (difficulty === 'survival' && region.sandstormChance > 0) {
      state.sandstormPhase = 'warning';
      state.sandstormTimer = 10;
      emitToast(state, 'هشدار: توفان شن تا ۱۰ ثانیه دیگر می‌رسد!', 'ochre');
    } else {
      state.sandstormTimer = 60;
    }
  } else if (state.sandstormPhase === 'warning' && state.sandstormTimer <= 0) {
    state.sandstormPhase = 'active';
    state.sandstormTimer = 22;
    emitToast(state, 'توفان شن آغاز شد — دید محدود است', 'ochre');
  } else if (state.sandstormPhase === 'active' && state.sandstormTimer <= 0) {
    state.sandstormPhase = 'clear';
    state.sandstormTimer = 65;
    emitToast(state, 'توفان شن فروکش کرد', 'teal');
  }

  const targetStorm =
    state.sandstormPhase === 'active' ? 1 : state.sandstormPhase === 'warning' ? 0.22 : 0;
  state.sandstormIntensity += (targetStorm - state.sandstormIntensity) * Math.min(1, dt * 1.4);

  // Direction basis in Three.js coordinates (heading 0 = -Z)
  const sinH = Math.sin(state.heading);
  const cosH = Math.cos(state.heading);
  const fwdX = -sinH;
  const fwdZ = -cosH;
  const rightX = cosH;
  const rightZ = -sinH;

  // 1. Sample 4 wheels against terrain height & surface
  const restHeight = REST_CLEARANCE * suspension.rideHeight;
  const sinP = Math.sin(state.pitch);
  const cosP = Math.cos(state.pitch);
  const sinR = Math.sin(state.roll);
  const cosR = Math.cos(state.roll);
  const cosPR = Math.max(0.5, cosP * cosR);

  let avgGroundY = 0;
  let groundedCount = 0;
  let totalComp = 0;
  let frontGroundY = 0;
  let rearGroundY = 0;
  let leftGroundY = 0;
  let rightGroundY = 0;
  let maxWheelPenetration = 0;

  for (let i = 0; i < 4; i++) {
    const off = WHEEL_OFFSETS[i];
    const wx = state.x + rightX * off.lx - fwdX * off.lz;
    const wz = state.z + rightZ * off.lx - fwdZ * off.lz;
    const info = getTerrainSlopeAndNormal(wx, wz, regionId, 1.5);
    const surf = getSurfaceType(wx, wz, info.height, info.slope, regionId);

    // Exact world Y of wheel mount (ly = 0) under YXZ Euler (pitch, heading, roll)
    const wheelMountY = state.y + off.lx * sinR * cosP - off.lz * sinP;
    const sinkOffset = state.sinkDepth * 0.16;
    const groundTargetY = info.height - sinkOffset;
    const distAboveGround = wheelMountY - groundTargetY;

    // Match vehicleMesh.ts travelY = -0.34 + compression * 0.38 so tire bottom sits on groundTargetY
    const neededTravelY = WHEEL_RADIUS - distAboveGround / cosPR;
    const rawComp = Math.max(0, Math.min(1, (neededTravelY + 0.34) / 0.38));
    const grounded = distAboveGround <= 0.80 * cosPR + 0.08;

    // Track if wheel bump stop (travelY = +0.04, bottom = -0.42) is penetrating terrain
    const minWheelMountY = groundTargetY + 0.42 * cosPR;
    if (wheelMountY < minWheelMountY) {
      maxWheelPenetration = Math.max(maxWheelPenetration, minWheelMountY - wheelMountY);
    }

    const w = state.wheels[i];
    w.groundY = info.height;
    w.surface = surf;
    w.grounded = grounded;
    w.compression += (rawComp - w.compression) * Math.min(1, dt * 24);

    avgGroundY += info.height;
    if (grounded) groundedCount++;
    totalComp += w.compression;
    if (i < 2) frontGroundY += info.height * 0.5;
    else rearGroundY += info.height * 0.5;
    if (i === 0 || i === 2) leftGroundY += info.height * 0.5;
    else rightGroundY += info.height * 0.5;
  }

  avgGroundY *= 0.25;
  const centerInfo = getTerrainSlopeAndNormal(state.x, state.z, regionId, 1.8);
  const centerSurf: SurfaceId = getSurfaceType(
    state.x,
    state.z,
    centerInfo.height,
    centerInfo.slope,
    regionId,
  );
  state.surface = centerSurf;
  const surfDef = SURFACES[centerSurf];
  const tireMod = getTirePressureModifiers(state.tirePressure);

  // 2. Vertical spring-damper suspension physics
  const targetY = avgGroundY + restHeight - state.sinkDepth * 0.22;
  const springK = 36 * suspension.stiffness;
  const damperC = 9.2 * suspension.damping;

  if (state.y <= targetY + 0.34) {
    const disp = targetY - state.y;
    const accelY = disp * springK - state.vy * damperC;
    state.vy += accelY * dt;
    state.y += state.vy * dt;
    // Prevent clipping into terrain (chassis floor & wheel bump-stop)
    const floorMin = Math.max(avgGroundY + 0.28, state.y + maxWheelPenetration - 0.02);
    if (state.y < floorMin) {
      if (state.vy < -3.2) {
        state.trauma = Math.min(1, state.trauma + Math.min(0.45, Math.abs(state.vy) * 0.06));
        state.lastImpactStrength = Math.max(state.lastImpactStrength, Math.min(0.7, Math.abs(state.vy) * 0.1));
      }
      state.y = floorMin;
      state.vy = Math.max(0, state.vy * -0.15);
    }
  } else {
    // Airborne gravity!
    state.vy -= 18.5 * dt;
    state.y += state.vy * dt;
  }

  // Target pitch & roll from terrain geometry + squat/dive/body-roll
  const wheelbase = 2.8;
  const trackWidth = 1.9;
  const terrainPitch = Math.atan2(frontGroundY - rearGroundY, wheelbase);
  const terrainRoll = Math.atan2(rightGroundY - leftGroundY, trackWidth);

  const accelPitchBias = (input.throttle * 0.055 - input.brake * 0.065) / suspension.stiffness;
  const steerRollBias = (state.lateralSpeed * 0.025 + state.steerVisual * state.forwardSpeed * 0.008) / suspension.stiffness;

  const targetPitch = Math.max(-0.55, Math.min(0.55, terrainPitch + accelPitchBias));
  const targetRoll = Math.max(-0.52, Math.min(0.52, terrainRoll + steerRollBias));

  const rotSpring = 24 * suspension.stiffness;
  const rotDamp = 7.4 * suspension.damping;
  state.pitchVel += ((targetPitch - state.pitch) * rotSpring - state.pitchVel * rotDamp) * dt;
  state.rollVel += ((targetRoll - state.roll) * rotSpring - state.rollVel * rotDamp) * dt;
  state.pitch += state.pitchVel * dt;
  state.roll += state.rollVel * dt;

  // Slope angle in degrees (positive = climbing uphill)
  const forwardSlope = (frontGroundY - rearGroundY) / wheelbase;
  state.slopeDeg = Math.round(Math.atan(forwardSlope) * (180 / Math.PI));
  state.suspensionPct = Math.round(Math.max(0, Math.min(100, (totalComp / 4) * 100)));

  // 3. Sand sinking mechanics
  const absSpeed = Math.abs(state.forwardSpeed);
  if (surfDef.sinkRate > 0 && groundedCount >= 2) {
    const lowSpeedPenalty = absSpeed < 4.5 ? (1 - absSpeed / 4.5) : 0;
    const lockMitigation = (state.lowRange4L ? 0.55 : 1) * (state.diffLock ? 0.65 : 1);
    const diffMult = difficulty === 'relaxed' ? 0.35 : 1.0;
    const sinkGain = surfDef.sinkRate * tireMod.sinkMult * lockMitigation * diffMult * lowSpeedPenalty * (0.14 + input.throttle * 0.25);
    const sinkRecover = absSpeed > 5.5 ? 0.28 : 0.06;
    state.sinkDepth = Math.max(0, Math.min(0.85, state.sinkDepth + (sinkGain - sinkRecover) * dt));
  } else {
    state.sinkDepth = Math.max(0, state.sinkDepth - 0.55 * dt);
  }

  // 4. Engine power, torque curve, 4L low-range, overheating & fuel
  const hasFuel = state.fuel > 0.01;
  const topSpeedMs = state.lowRange4L ? 11.2 : 25.5; // ~40 km/h in 4L, ~92 km/h in 4H
  const speedRatio = Math.min(1, absSpeed / topSpeedMs);

  // Automatic 5-speed gearbox
  if (state.forwardSpeed < -0.4) {
    state.gear = -1;
  } else {
    const g = Math.min(5, Math.max(1, Math.floor(speedRatio * 4.8) + 1));
    state.gear = g;
  }

  const gearNorm = state.gear === -1 ? Math.min(1, absSpeed / 8) : ((speedRatio * 5) % 1);
  const targetRpm = 850 + (hasFuel ? input.throttle * 1200 : 0) + gearNorm * 3200 + (state.lowRange4L ? 700 : 0);
  state.rpm += (Math.min(5600, targetRpm) - state.rpm) * Math.min(1, dt * 8);

  // Torque curve: peaks in mid RPM (2400..4200)
  const rpmFactor = 0.72 + 0.36 * Math.sin(Math.min(1, (state.rpm - 800) / 4600) * Math.PI);
  const lowRangeBoost = state.lowRange4L ? 1.72 : 1.0;
  const diffLockBoost = state.diffLock ? 1.18 : 1.0;
  const overheatFactor = state.isOverheated ? 0.45 : 1.0;
  const sinkPenalty = 1 - state.sinkDepth * (state.diffLock ? 0.35 : 0.65);

  const effectiveGrip = Math.min(
    1.0,
    Math.max(
      0.22,
      surfDef.grip +
        (centerSurf === 0 || centerSurf === 1 ? tireMod.gripSandBonus : 0) +
        (state.diffLock ? 0.14 : 0),
    ),
  );

  // Gravity slope force along heading
  const slopeGravity = -forwardSlope * 14.5;

  // Longitudinal acceleration
  let driveAccel = 0;
  if (groundedCount > 0 && hasFuel) {
    if (input.throttle > 0.01) {
      const baseAccel = 12.8 * input.throttle * rpmFactor * lowRangeBoost * diffLockBoost * overheatFactor * sinkPenalty;
      const tractionCap = effectiveGrip * (state.lowRange4L ? 22 : 16.5);
      driveAccel += Math.min(baseAccel, tractionCap);
    }
    if (input.brake > 0.01) {
      if (state.forwardSpeed > 0.6) {
        driveAccel -= 22.0 * input.brake * effectiveGrip;
      } else {
        // Reverse gear
        driveAccel -= 8.8 * input.brake * lowRangeBoost * effectiveGrip * sinkPenalty;
      }
    }
  } else if (groundedCount > 0 && input.brake > 0.01 && state.forwardSpeed > 0.2) {
    driveAccel -= 18.0 * input.brake * effectiveGrip;
  }

  // Rolling drag + aerodynamic drag + handbrake
  const rollingDrag = (1.15 * surfDef.dragMult * tireMod.dragMult + state.sinkDepth * 3.8) * Math.sign(state.forwardSpeed);
  const aeroDrag = 0.018 * state.forwardSpeed * Math.abs(state.forwardSpeed);
  const hbDrag = input.handbrake ? 13.5 * Math.sign(state.forwardSpeed) * effectiveGrip : 0;

  let nextFwd = state.forwardSpeed + (driveAccel + slopeGravity - aeroDrag - hbDrag) * dt;
  if (Math.abs(state.forwardSpeed) > 0.05) {
    const dragStep = rollingDrag * dt;
    if (Math.abs(dragStep) >= Math.abs(nextFwd) && input.throttle < 0.05 && input.brake < 0.05) {
      nextFwd = 0;
    } else {
      nextFwd -= dragStep;
    }
  } else if (input.throttle < 0.05 && input.brake < 0.05 && Math.abs(slopeGravity) < 1.2) {
    nextFwd = 0;
  }

  // Soft speed cap
  nextFwd = Math.max(-9.5, Math.min(topSpeedMs, nextFwd));
  state.forwardSpeed = nextFwd;

  // 5. Steering & Lateral slip (drifting on wet salt or handbrake!)
  const steerLerp = 1 - Math.exp(-9.5 * dt);
  state.steerVisual += (input.steer - state.steerVisual) * steerLerp;

  // Damage pulls steering slightly if hull < 40%
  const damagePull = state.hullHealth < 40 ? ((40 - state.hullHealth) / 40) * 0.12 : 0;
  const effectiveSteer = Math.max(-1, Math.min(1, state.steerVisual + damagePull));

  const speedSteerFactor = Math.min(1, Math.abs(state.forwardSpeed) / 3.2);
  const highSpeedTame = 1 / (1 + Math.abs(state.forwardSpeed) * 0.048);
  const diffLockSteerPenalty = state.diffLock ? 0.78 : 1.0;
  const reverseSign = state.forwardSpeed >= -0.05 ? 1 : -1;

  // Negative steer = left = positive heading delta
  const yawRate = -effectiveSteer * 2.15 * speedSteerFactor * highSpeedTame * diffLockSteerPenalty * reverseSign;
  if (groundedCount > 0) {
    state.heading = wrapAngle(state.heading + yawRate * dt);
    // Lateral velocity induced by turning & side slope
    const sideSlope = (rightGroundY - leftGroundY) / trackWidth;
    state.lateralSpeed += (yawRate * state.forwardSpeed * 0.18 - sideSlope * 6.5) * dt;
    // Lateral grip damping (lower on wet salt or handbrake!)
    const latGrip = effectiveGrip * (input.handbrake ? 0.25 : 1.0);
    const latDamp = Math.exp(-latGrip * 7.8 * dt);
    state.lateralSpeed *= latDamp;
  }

  // Integrate world X/Z displacement
  const newSinH = Math.sin(state.heading);
  const newCosH = Math.cos(state.heading);
  const moveFwdX = -newSinH;
  const moveFwdZ = -newCosH;
  const moveRightX = newCosH;
  const moveRightZ = -newSinH;

  const dx = (moveFwdX * state.forwardSpeed + moveRightX * state.lateralSpeed) * dt;
  const dz = (moveFwdZ * state.forwardSpeed + moveRightZ * state.lateralSpeed) * dt;
  state.x += dx;
  state.z += dz;

  const stepDist = Math.hypot(dx, dz);
  state.distanceTraveled += stepDist;
  state.speedKmh = Math.round(Math.hypot(state.forwardSpeed, state.lateralSpeed) * 3.6);

  // Spin & visually steer wheels synced strictly to distance traveled
  const spinDelta = (state.forwardSpeed * dt) / WHEEL_RADIUS;
  for (let i = 0; i < 4; i++) {
    state.wheels[i].spinAngle += spinDelta;
    state.wheels[i].steerAngle = WHEEL_OFFSETS[i].isFront ? -effectiveSteer * 0.48 : 0;
  }

  // 6. Obstacle & solid POI collisions (2D capsule-circle response + soft bush drag)
  const obstacles = getNearbyObstacles(state.x, state.z, regionId, 1);
  for (let i = 0; i < obstacles.length; i++) {
    const obs = obstacles[i];
    if (obs.kind !== 'bush') continue;
    const dist = Math.hypot(state.x - obs.x, state.z - obs.z);
    if (dist < 1.35 + obs.radius) {
      state.forwardSpeed *= Math.pow(0.55, dt * 4);
    }
  }

  const colliders = getNearbySolidColliders(state.x, state.z, regionId, 45);
  const carHalfLen = 1.15;
  const carHalfWidth = 1.05;
  for (let i = 0; i < colliders.length; i++) {
    const col = colliders[i];
    // Project collider center onto car centerline segment [-carHalfLen, +carHalfLen]
    const relX = col.x - state.x;
    const relZ = col.z - state.z;
    const proj = Math.max(-carHalfLen, Math.min(carHalfLen, relX * moveFwdX + relZ * moveFwdZ));
    const closestX = state.x + moveFwdX * proj;
    const closestZ = state.z + moveFwdZ * proj;

    const ox = closestX - col.x;
    const oz = closestZ - col.z;
    const dist = Math.hypot(ox, oz);
    const minDist = carHalfWidth + col.radius;
    if (dist < minDist) {
      const nx = dist > 1e-4 ? ox / dist : -moveFwdX;
      const nz = dist > 1e-4 ? oz / dist : -moveFwdZ;
      const overlap = minDist - dist;
      state.x += nx * (overlap + 0.03);
      state.z += nz * (overlap + 0.03);

      let vx = moveFwdX * state.forwardSpeed + moveRightX * state.lateralSpeed;
      let vz = moveFwdZ * state.forwardSpeed + moveRightZ * state.lateralSpeed;
      const vn = vx * nx + vz * nz;

      if (vn < 0) {
        const restitution = 0.22;
        const impulse = -(1 + restitution) * vn;
        vx += nx * impulse;
        vz += nz * impulse;

        // Tangential scrape friction
        const tx = -nz;
        const tz = nx;
        const vt = (vx * tx + vz * tz) * 0.88;
        const vnAfter = vx * nx + vz * nz;
        vx = vnAfter * nx + vt * tx;
        vz = vnAfter * nz + vt * tz;

        state.forwardSpeed = vx * moveFwdX + vz * moveFwdZ;
        state.lateralSpeed = vx * moveRightX + vz * moveRightZ;

        // Off-center glancing blow induces slight yaw deflection
        const sideDot = nx * moveRightX + nz * moveRightZ;
        const yawKick = proj * sideDot * Math.min(1, Math.abs(vn) / 10) * 0.28;
        state.heading = wrapAngle(state.heading + yawKick);

        const impactSpeed = Math.abs(vn);
        if (impactSpeed > 2.8) {
          const strength = Math.min(1, (impactSpeed - 2.3) / 14);
          state.trauma = Math.min(1, state.trauma + 0.3 + strength * 0.55);
          state.hitstopTimer = strength > 0.4 ? 0.045 : 0;
          state.lastImpactStrength = Math.max(state.lastImpactStrength, strength);
          const dmgMult = difficulty === 'relaxed' ? 0.45 : 1.0;
          const dmg = Math.round((4 + strength * 16) * dmgMult);
          state.hullHealth = Math.max(0, state.hullHealth - dmg);
          if (dmg >= 10) {
            const label = col.kind === 'rock' ? 'صخره' : 'مانع';
            emitToast(state, `برخورد با ${label}! سلامت بدنه ${Math.round(state.hullHealth)}٪`, 'error');
          }
        }
      }
    }
  }

  // 7. Fuel consumption & range estimate
  const load =
    0.045 +
    input.throttle * 0.36 +
    (state.lowRange4L ? 0.08 : 0) +
    Math.max(0, forwardSlope) * 0.28 +
    state.sinkDepth * 0.16;
  const diffFuelMult = difficulty === 'relaxed' ? 0.55 : 1.0;
  // Calibrated so a full 45L tank gives ~2.2-3.0km range depending on driving & surfaces,
  // encouraging players to pick up at least one teal fuel cache on 1.6-1.85km expeditions
  const fuelBurnRate = load * surfDef.fuelMult * tireMod.fuelMult * diffFuelMult * 0.58; // L/sec
  state.fuel = Math.max(0, state.fuel - fuelBurnRate * dt);

  const estSpeedKmPerSec = Math.max(0.011, Math.abs(state.forwardSpeed) / 1000);
  const instantRangeKm = (state.fuel / Math.max(0.05, fuelBurnRate)) * estSpeedKmPerSec;
  state.rangeEstimateKm += (Math.min(12, Math.max(0, instantRangeKm)) - state.rangeEstimateKm) * Math.min(1, dt * 1.5);

  // 8. Engine temperature & Heat Zone
  let inHeatZone = false;
  let inOasisZone = false;
  let revealedPoiRadius: { x: number; z: number; radius: number } | null = null;
  let reachedDest = false;

  const nearbyPois = getPoisInRadius(state.x, state.z, 260, regionId);
  for (let i = 0; i < nearbyPois.length; i++) {
    const p = nearbyPois[i];
    const dist = Math.hypot(state.x - p.x, state.z - p.z);

    if (p.type === 'hazard' && (regionId === 'lut' || p.isProcedural) && dist < p.radius) {
      inHeatZone = true;
    }

    if (dist < p.radius + 8 && !state.discoveredPoiIds.includes(p.id)) {
      state.discoveredPoiIds.push(p.id);
    }

    if (p.type === 'oasis' && dist < p.radius + 6) {
      inOasisZone = true;
      if (!state.collectedPoiIds.includes(p.id)) {
        state.collectedPoiIds.push(p.id);
        state.lastPickupKind = 'oasis';
        emitToast(state, `${p.nameFa} — موتور خنک شد`, 'teal');
      }
    } else if (p.type === 'fuel' && dist < p.radius + 2 && !state.collectedPoiIds.includes(p.id)) {
      state.collectedPoiIds.push(p.id);
      const added = p.fuelAmount ?? 22;
      state.fuel = Math.min(state.maxFuel, state.fuel + added);
      state.lastPickupKind = 'fuel';
      emitToast(state, `+${added} لیتر سوخت از ${p.nameFa}`, 'teal');
    } else if (p.type === 'viewpoint' && dist < p.radius + 4 && !state.collectedPoiIds.includes(p.id)) {
      state.collectedPoiIds.push(p.id);
      state.lastPickupKind = 'viewpoint';
      revealedPoiRadius = { x: p.x, z: p.z, radius: p.revealRadius ?? 580 };
      emitToast(state, `${p.nameFa} فتح شد — بخش وسیعی از نقشه آشکار شد`, 'terracotta');
    } else if (p.type === 'landmark' && dist < p.radius + 4 && !state.collectedPoiIds.includes(p.id)) {
      state.collectedPoiIds.push(p.id);
      state.hullHealth = Math.min(100, state.hullHealth + 25);
      state.lastPickupKind = 'landmark';
      emitToast(state, `کشف ${p.nameFa} (+۲۵٪ تعمیر بدنه)`, 'terracotta');
    } else if (p.type === 'camp' && dist < p.radius && state.elapsedSec > 12) {
      // Returning to base camp tops off hull & cools engine
      state.engineTemp = Math.max(55, state.engineTemp - 25 * dt);
      state.hullHealth = Math.min(100, state.hullHealth + 12 * dt);
    } else if (p.type === 'destination' && dist < p.radius) {
      reachedDest = true;
    }
  }

  state.inHeatZone = inHeatZone;

  // Midday sun peak around tod = 0.5
  const noonHeat = Math.max(0, 1 - Math.abs(state.timeOfDay - 0.5) * 4);
  const ambientTemp = 54 + region.ambientHeat * 18 + noonHeat * 10 + (inHeatZone ? 16 : 0);
  const heatLoad =
    (input.throttle * 14 +
      (centerSurf === 0 ? 7 : 0) +
      state.sinkDepth * 12 +
      (state.lowRange4L ? 4 : 0) +
      (state.hullHealth < 50 ? 6 : 0)) *
    (difficulty === 'relaxed' ? 0.55 : 1.0);
  const airflowCool = Math.min(14, absSpeed * 0.65) + (inOasisZone ? 35 : 0);
  const targetTemp = Math.max(48, Math.min(118, ambientTemp + heatLoad - airflowCool));
  state.engineTemp += (targetTemp - state.engineTemp) * Math.min(1, dt * (inOasisZone ? 1.8 : 0.35));

  if (!state.isOverheated && state.engineTemp >= 104) {
    state.isOverheated = true;
    emitToast(state, 'هشدار داغ‌کردن موتور! سرعت را کم کن یا به واحه برو', 'ochre');
  } else if (state.isOverheated && state.engineTemp <= 92) {
    state.isOverheated = false;
  }

  // Distance to destination
  const dest = region.pois.find((p) => p.type === 'destination') ?? region.pois[region.pois.length - 1];
  state.distanceToDest = Math.hypot(dest.x - state.x, dest.z - state.z);

  if (reachedDest) {
    return { outcome: 'victory', revealedPoiRadius };
  }

  if (state.hullHealth <= 0) {
    state.failReason = 'damage';
    return { outcome: 'gameover', revealedPoiRadius };
  }

  if (state.fuel <= 0.01 && Math.abs(state.forwardSpeed) < 0.35) {
    state.failReason = 'fuel';
    return { outcome: 'gameover', revealedPoiRadius };
  }

  return { outcome: 'playing', revealedPoiRadius };
}

export function buildHudSnapshot(
  state: VehicleSimState,
  regionId: RegionId,
  customWaypoint: Vec2 | null,
): HudSnapshot {
  const region = getRegion(regionId);
  const dest = region.pois.find((p) => p.type === 'destination') ?? region.pois[region.pois.length - 1];

  const targetX = customWaypoint ? customWaypoint.x : dest.x;
  const targetZ = customWaypoint ? customWaypoint.z : dest.z;
  const targetLabelFa = customWaypoint ? 'نقطه نشانه‌گذاری‌شده' : dest.nameFa;

  const dx = targetX - state.x;
  const dz = targetZ - state.z;
  const targetDistMeters = Math.hypot(dx, dz);
  const targetHeading = Math.atan2(-dx, -dz);
  const relBearingRad = wrapAngle(targetHeading - state.heading);
  const targetBearingDeg = Math.round((relBearingRad * 180) / Math.PI);

  return {
    speedKmh: Math.round(state.speedKmh),
    gear: state.gear,
    rpm: Math.round(state.rpm),
    fuel: Math.round(state.fuel * 10) / 10,
    maxFuel: state.maxFuel,
    rangeEstimateKm: Math.round(state.rangeEstimateKm * 10) / 10,
    distanceTraveledKm: Math.round((state.distanceTraveled / 1000) * 100) / 100,
    distanceToDestKm: Math.round((state.distanceToDest / 1000) * 100) / 100,
    totalTripKm: region.distanceKm,
    slopeDeg: state.slopeDeg,
    suspensionPct: state.suspensionPct,
    engineTemp: Math.round(state.engineTemp),
    hullHealth: Math.round(state.hullHealth),
    sinkDepth: Math.round(state.sinkDepth * 100),
    x: Math.round(state.x),
    z: Math.round(-state.z), // North-positive expedition coordinate
    heading: state.heading,
    targetBearingDeg,
    targetDistMeters: Math.round(targetDistMeters),
    targetLabelFa,
    surfaceNameFa: SURFACES[state.surface].nameFa,
    surfaceId: state.surface,
    lowRange4L: state.lowRange4L,
    diffLock: state.diffLock,
    tirePressure: state.tirePressure,
    inHeatZone: state.inHeatZone,
    isOverheated: state.isOverheated,
    sandstormPhase: state.sandstormPhase,
    sandstormTimer: Math.ceil(state.sandstormTimer),
    timeOfDay: state.timeOfDay,
    elapsedSec: Math.floor(state.elapsedSec),
    collectedCount: state.collectedPoiIds.length,
    discoveredCount: state.discoveredPoiIds.length,
    totalPois: region.pois.length,
    recoveryCooldown: Math.ceil(state.recoveryCooldown),
    toast: state.toast,
  };
}
