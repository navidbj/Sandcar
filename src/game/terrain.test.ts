import test from 'node:test';
import assert from 'node:assert/strict';
import { REGIONS } from './regions';
import {
  barchanProfile,
  getCellObstacle,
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
