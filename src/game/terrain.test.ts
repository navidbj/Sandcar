import test from 'node:test';
import assert from 'node:assert/strict';
import { REGIONS } from './regions';
import {
  barchanProfile,
  getBiomeWeights,
  getCellObstacle,
  getNearbySolidColliders,
  getPoisInRadius,
  getSurfaceType,
  getTerrainHeight,
  getTerrainSlopeAndNormal,
} from './terrain';

test('barchanProfile produces smooth asymmetrical dune crest in [0, 1]', () => {
  const start = barchanProfile(0);
  const peak = barchanProfile(0.7);
  const slip = barchanProfile(0.85);
  assert.ok(start >= 0 && start <= 0.01);
  assert.ok(peak > 0.99);
  assert.ok(slip > 0.4 && slip < 0.6);
});

test('terrain height is deterministic and flattened at spawn across all 4 regions', () => {
  for (const region of REGIONS) {
    const h1 = getTerrainHeight(0, 0, region.id);
    const h2 = getTerrainHeight(0, 0, region.id);
    assert.equal(h1, h2);
    assert.ok(Number.isFinite(h1));
    assert.ok(Math.abs(h1 - 0.6) < 0.05, `Spawn pad should be flat in ${region.id}`);

    const slopeInfo = getTerrainSlopeAndNormal(0, 0, region.id);
    assert.ok(slopeInfo.slope < 0.08, `Spawn slope should be gentle in ${region.id}`);
    assert.equal(
      getSurfaceType(0, 0, slopeInfo.height, slopeInfo.slope, region.id),
      6,
      `Spawn should be on expedition trail in ${region.id}`,
    );
  }
});

test('no obstacles spawn inside the start camp safety radius', () => {
  for (const region of REGIONS) {
    for (let cx = -1; cx <= 1; cx++) {
      for (let cz = -1; cz <= 1; cz++) {
        const obs = getCellObstacle(cx, cz, region.id);
        if (obs) {
          const dist = Math.hypot(obs.x, obs.z);
          assert.ok(dist >= 36, `Obstacle too close to spawn in ${region.id}: ${dist}`);
        }
      }
    }
  }
});

test('each region produces distinct terrain elevation signatures', () => {
  const lutSample = getTerrainHeight(220, -450, 'lut');
  const kalutSample = getTerrainHeight(220, -450, 'kaluts');
  const maranjabSample = getTerrainHeight(220, -450, 'maranjab');
  const rigSample = getTerrainHeight(220, -450, 'rig_jenn');
  assert.notEqual(lutSample, kalutSample);
  assert.notEqual(maranjabSample, rigSample);
});

test('endless terrain and macro-biomes transition seamlessly at far coordinates', () => {
  const wSum = (x: number, z: number) => {
    const w = getBiomeWeights(x, z, 'lut');
    return w.lut + w.kaluts + w.maranjab + w.rig_jenn;
  };
  assert.ok(Math.abs(wSum(1000, -1000) - 1) < 1e-6);
  assert.ok(Math.abs(wSum(6000, -14000) - 1) < 1e-6);

  // Check continuity across the 1850m..2650m biome transition zone
  for (let r = 1840; r <= 2660; r += 20) {
    const hA = getTerrainHeight(r, 0, 'lut');
    const hB = getTerrainHeight(r + 1, 0, 'lut');
    assert.ok(Number.isFinite(hA) && Number.isFinite(hB));
    assert.ok(Math.abs(hB - hA) < 1.2, `Height discontinuity at r=${r}: ${hA} -> ${hB}`);
  }

  const farInfo = getTerrainSlopeAndNormal(-18000, 9500, 'rig_jenn');
  const farSurf = getSurfaceType(-18000, 9500, farInfo.height, farInfo.slope, 'rig_jenn');
  assert.ok(Number.isFinite(farInfo.height) && Number.isFinite(farInfo.slope));
  assert.ok(farSurf >= 0 && farSurf <= 6);
});

test('endless procedural survival POIs generate deterministically with flat pads', () => {
  const farPois = getPoisInRadius(12000, -15000, 1000, 'lut');
  assert.ok(farPois.length >= 2, `Expected multiple procedural POIs far from origin, got ${farPois.length}`);
  for (const poi of farPois) {
    assert.equal(poi.isProcedural, true);
    if (poi.type !== 'hazard') {
      const slopeInfo = getTerrainSlopeAndNormal(poi.x, poi.z, 'lut');
      assert.ok(slopeInfo.slope < 0.08, `Procedural POI ${poi.id} should sit on a flat pad, slope=${slopeInfo.slope}`);
    }
  }
});

test('solid colliders are never placed at origin spawn (0, 0)', () => {
  for (const region of REGIONS) {
    const cols = getNearbySolidColliders(0, 0, region.id, 30);
    for (const c of cols) {
      const dist = Math.hypot(c.x, c.z);
      assert.ok(dist > c.radius + 2.0, `Collider too close to spawn in ${region.id}: dist=${dist}`);
    }
  }
});
