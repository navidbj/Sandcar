import test from 'node:test';
import assert from 'node:assert/strict';
import { getRegion, SUSPENSION_PRESETS } from './regions';
import {
  buildHudSnapshot,
  createInitialVehicleState,
  emitToast,
  stepVehicleSimulation,
  triggerRecoveryBoard,
  WHEEL_OFFSETS,
  WHEEL_RADIUS,
} from './physics';
import { getNearbySolidColliders, getPoisInRadius, getTerrainHeight } from './terrain';
import { REGIONS } from './regions';

const neutralInput = { throttle: 0, brake: 0, steer: 0, handbrake: false };
const fullThrottle = { throttle: 1, brake: 0, steer: 0, handbrake: false };

test('vehicle survives idle start without sinking or losing control', () => {
  const state = createInitialVehicleState('lut');
  const susp = SUSPENSION_PRESETS.balanced.config;
  for (let i = 0; i < 60; i++) {
    const res = stepVehicleSimulation(state, neutralInput, 'lut', susp, 'survival', 1 / 60);
    assert.equal(res.outcome, 'playing');
  }
  assert.ok(state.fuel > 40);
  assert.ok(state.hullHealth === 100);
  assert.ok(Math.abs(state.speedKmh) < 3);
});

test('throttle accelerates vehicle forward along -Z and consumes fuel', () => {
  const state = createInitialVehicleState('lut');
  const susp = SUSPENSION_PRESETS.balanced.config;
  const startZ = state.z;
  const startFuel = state.fuel;

  for (let i = 0; i < 120; i++) {
    stepVehicleSimulation(state, fullThrottle, 'lut', susp, 'survival', 1 / 60);
  }
  assert.ok(state.z < startZ - 10, `Expected vehicle to move north (-Z), moved to ${state.z}`);
  assert.ok(state.speedKmh > 25, `Expected speed > 25 km/h, got ${state.speedKmh}`);
  assert.ok(state.fuel < startFuel, 'Fuel should decrease when accelerating');
  assert.ok(state.distanceTraveled > 10);
});

test('4L low-range limits top speed while delivering strong climbing pull', () => {
  const s4h = createInitialVehicleState('rig_jenn');
  const s4l = createInitialVehicleState('rig_jenn');
  s4l.lowRange4L = true;
  const susp = SUSPENSION_PRESETS.balanced.config;

  for (let i = 0; i < 300; i++) {
    stepVehicleSimulation(s4h, fullThrottle, 'rig_jenn', susp, 'survival', 1 / 60);
    stepVehicleSimulation(s4l, fullThrottle, 'rig_jenn', susp, 'survival', 1 / 60);
  }
  assert.ok(s4l.speedKmh <= 42, `4L top speed should cap around ~40 km/h, got ${s4l.speedKmh}`);
  assert.ok(s4h.speedKmh > s4l.speedKmh, '4H should reach higher top speed than 4L');
});

test('teal fuel cache replenishes fuel and triggers pickup event', () => {
  const region = getRegion('lut');
  const fuelPoi = region.pois.find((p) => p.type === 'fuel')!;
  const state = createInitialVehicleState('lut');
  state.fuel = 10;
  state.x = fuelPoi.x;
  state.z = fuelPoi.z;

  stepVehicleSimulation(state, neutralInput, 'lut', SUSPENSION_PRESETS.balanced.config, 'survival', 1 / 60);
  assert.ok(state.fuel > 25, `Expected fuel to increase after cache pickup, got ${state.fuel}`);
  assert.equal(state.lastPickupKind, 'fuel');
  assert.ok(state.collectedPoiIds.includes(fuelPoi.id));
});

test('reaching destination camp triggers victory outcome', () => {
  const region = getRegion('maranjab');
  const dest = region.pois.find((p) => p.type === 'destination')!;
  const state = createInitialVehicleState('maranjab');
  state.x = dest.x;
  state.z = dest.z;

  const res = stepVehicleSimulation(state, neutralInput, 'maranjab', SUSPENSION_PRESETS.balanced.config, 'survival', 1 / 60);
  assert.equal(res.outcome, 'victory');
});

test('running out of fuel when stopped triggers gameover with fuel reason', () => {
  const state = createInitialVehicleState('lut');
  state.fuel = 0;
  state.forwardSpeed = 0;
  const res = stepVehicleSimulation(state, neutralInput, 'lut', SUSPENSION_PRESETS.balanced.config, 'survival', 1 / 60);
  assert.equal(res.outcome, 'gameover');
  assert.equal(state.failReason, 'fuel');
});

test('recovery board resets sand sink depth and sets cooldown', () => {
  const state = createInitialVehicleState('rig_jenn');
  state.sinkDepth = 0.78;
  const ok = triggerRecoveryBoard(state, 'rig_jenn');
  assert.equal(ok, true);
  assert.equal(state.sinkDepth, 0);
  assert.ok(state.recoveryCooldown > 0);
  assert.equal(triggerRecoveryBoard(state, 'rig_jenn'), false);
});

test('HUD snapshot formats integer speed and bearing cleanly', () => {
  const state = createInitialVehicleState('lut');
  const snap = buildHudSnapshot(state, 'lut', null);
  assert.equal(typeof snap.speedKmh, 'number');
  assert.equal(Math.floor(snap.speedKmh), snap.speedKmh);
  assert.ok(snap.targetDistMeters > 1000);
});

test('emitted toast auto-dismisses after ~3.5 seconds of simulation', () => {
  const state = createInitialVehicleState('lut');
  const susp = SUSPENSION_PRESETS.balanced.config;
  emitToast(state, 'تست اعلان', 'teal');
  assert.ok(state.toast !== null);
  for (let i = 0; i < 60; i++) {
    stepVehicleSimulation(state, neutralInput, 'lut', susp, 'survival', 1 / 60);
  }
  assert.ok(state.toast !== null, 'Toast should still be visible after 1s');
  for (let i = 0; i < 180; i++) {
    stepVehicleSimulation(state, neutralInput, 'lut', susp, 'survival', 1 / 60);
  }
  assert.equal(state.toast, null, 'Toast should auto-clear after 3.5s');
});

test('all 4 Iranian desert regions simulate sustained driving cleanly without NaN', () => {
  const susp = SUSPENSION_PRESETS.balanced.config;
  for (const region of REGIONS) {
    const state = createInitialVehicleState(region.id);
    for (let i = 0; i < 180; i++) {
      const steer = Math.sin(i * 0.05) * 0.4;
      stepVehicleSimulation(
        state,
        { throttle: 1, brake: 0, steer, handbrake: false },
        region.id,
        susp,
        'survival',
        1 / 60,
      );
    }
    assert.ok(Number.isFinite(state.x) && Number.isFinite(state.y) && Number.isFinite(state.z), `${region.id} produced non-finite position`);
    assert.ok(Number.isFinite(state.pitch) && Number.isFinite(state.roll), `${region.id} produced non-finite orientation`);
    assert.ok(state.distanceTraveled > 15, `${region.id} should make meaningful forward progress`);
  }
});

test('vehicle drives endlessly past legacy worldRadius without clamping', () => {
  const region = getRegion('lut');
  const state = createInitialVehicleState('lut');
  state.x = 0;
  state.z = -(region.worldRadius + 900);
  state.y = getTerrainHeight(state.x, state.z, 'lut') + 0.62;
  const startZ = state.z;
  const susp = SUSPENSION_PRESETS.balanced.config;

  for (let i = 0; i < 120; i++) {
    stepVehicleSimulation(state, fullThrottle, 'lut', susp, 'survival', 1 / 60);
  }
  assert.ok(
    state.z < startZ - 10,
    `Expected endless movement past worldRadius (${region.worldRadius}), got z=${state.z}`,
  );
});

test('4-wheel suspension keeps tires planted on sand with zero floating or sinking', () => {
  const susp = SUSPENSION_PRESETS.soft.config; // test non-default rideHeight = 1.12
  const state = createInitialVehicleState('lut');
  // Drive onto uneven dune terrain
  state.x = 180;
  state.z = -410;
  state.y = getTerrainHeight(state.x, state.z, 'lut') + 0.62 * susp.rideHeight;

  for (let i = 0; i < 90; i++) {
    stepVehicleSimulation(state, { throttle: 0.4, brake: 0, steer: 0, handbrake: false }, 'lut', susp, 'survival', 1 / 60);
  }

  const cosPR = Math.cos(state.pitch) * Math.cos(state.roll);
  const sinP = Math.sin(state.pitch);
  const sinR = Math.sin(state.roll);
  const cosP = Math.cos(state.pitch);

  for (let i = 0; i < 4; i++) {
    const w = state.wheels[i];
    const off = WHEEL_OFFSETS[i];
    const travelY = -0.34 + w.compression * 0.38;
    const tireBottomY =
      state.y +
      off.lx * sinR * cosP -
      off.lz * sinP +
      (travelY - WHEEL_RADIUS) * cosPR;
    const err = Math.abs(tireBottomY - w.groundY);
    assert.ok(err < 0.06, `Wheel ${i} tire bottom should sit cleanly on groundY (err=${err.toFixed(4)}m)`);
  }
});

test('solid obstacles physically block/deflect the car and procedural far POIs work', () => {
  const susp = SUSPENSION_PRESETS.balanced.config;
  const state = createInitialVehicleState('kaluts');
  // Find a rock collider near (250, -350)
  const cols = getNearbySolidColliders(250, -350, 'kaluts', 120);
  const rock = cols.find((c) => c.kind === 'rock');
  assert.ok(rock, 'Expected a solid rock collider in kaluts');

  // Place car 6m south of rock, heading north (-Z) straight into it
  state.x = rock.x;
  state.z = rock.z + rock.radius + 6;
  state.y = getTerrainHeight(state.x, state.z, 'kaluts') + 0.62;
  state.heading = 0;
  state.forwardSpeed = 12;

  for (let i = 0; i < 60; i++) {
    stepVehicleSimulation(state, fullThrottle, 'kaluts', susp, 'survival', 1 / 60);
  }
  const distToRock = Math.hypot(state.x - rock.x, state.z - rock.z);
  assert.ok(distToRock >= rock.radius + 0.9, `Car should not pass through rock (dist=${distToRock}, r=${rock.radius})`);
  assert.ok(state.hullHealth < 100, 'High-speed rock impact should damage hull');

  // Test procedural fuel POI far from origin
  const farPois = getPoisInRadius(8000, -8000, 1200, 'lut');
  const farFuel = farPois.find((p) => p.type === 'fuel');
  assert.ok(farFuel, 'Expected a procedural fuel POI far from origin');
  const fuelState = createInitialVehicleState('lut');
  fuelState.fuel = 8;
  fuelState.x = farFuel.x;
  fuelState.z = farFuel.z;
  fuelState.y = getTerrainHeight(farFuel.x, farFuel.z, 'lut') + 0.62;
  stepVehicleSimulation(fuelState, neutralInput, 'lut', susp, 'survival', 1 / 60);
  assert.ok(fuelState.fuel > 25, 'Procedural fuel POI should replenish fuel');
  assert.equal(fuelState.lastPickupKind, 'fuel');
});
