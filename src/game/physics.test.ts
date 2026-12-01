import test from 'node:test';
import assert from 'node:assert/strict';
import { getRegion, SUSPENSION_PRESETS } from './regions';
import {
  buildHudSnapshot,
  createInitialVehicleState,
  emitToast,
  stepVehicleSimulation,
  triggerRecoveryBoard,
} from './physics';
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
