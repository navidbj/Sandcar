import * as THREE from 'three';
import { getPaintFinish } from './regions';
import { WHEEL_OFFSETS, WHEEL_RADIUS } from './physics';
import type { PaintFinishId, VehicleSimState } from './types';

export interface VehicleRig {
  root: THREE.Group;
  bodyGroup: THREE.Group;
  wheelSteerPivots: THREE.Group[];
  wheelSpinMeshes: THREE.Group[];
  contactShadow: THREE.Mesh;
  paintMaterial: THREE.MeshPhysicalMaterial;
  brakeLightMaterial: THREE.MeshStandardMaterial;
  headlightMaterial: THREE.MeshStandardMaterial;
  headlightSpots: THREE.SpotLight[];
  setPaintFinish: (finish: PaintFinishId) => void;
  syncFromState: (state: VehicleSimState, braking: boolean, nightFactor: number) => void;
  dispose: () => void;
}

function createContactShadowTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 128;
  canvas.height = 128;
  const ctx = canvas.getContext('2d')!;
  const grad = ctx.createRadialGradient(64, 64, 12, 64, 64, 60);
  grad.addColorStop(0, 'rgba(18, 12, 8, 0.72)');
  grad.addColorStop(0.55, 'rgba(18, 12, 8, 0.42)');
  grad.addColorStop(1, 'rgba(18, 12, 8, 0.0)');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, 128, 128);
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function buildWheelGroup(
  tireMat: THREE.MeshStandardMaterial,
  rimMat: THREE.MeshStandardMaterial,
  hubMat: THREE.MeshStandardMaterial,
  castShadow: boolean,
): THREE.Group {
  const wheelGroup = new THREE.Group();

  // Chunky off-road tire (cylinder rotated so axle is along X)
  const tireGeo = new THREE.CylinderGeometry(WHEEL_RADIUS, WHEEL_RADIUS, 0.34, 18);
  tireGeo.rotateZ(Math.PI / 2);
  const tire = new THREE.Mesh(tireGeo, tireMat);
  tire.castShadow = castShadow;
  wheelGroup.add(tire);

  // Sidewall tread rings for mechanical read
  const treadGeo = new THREE.TorusGeometry(WHEEL_RADIUS - 0.04, 0.045, 8, 18);
  treadGeo.rotateY(Math.PI / 2);
  const treadL = new THREE.Mesh(treadGeo, tireMat);
  treadL.position.x = -0.14;
  const treadR = new THREE.Mesh(treadGeo, tireMat);
  treadR.position.x = 0.14;
  wheelGroup.add(treadL, treadR);

  // Metallic alloy rim disc
  const rimGeo = new THREE.CylinderGeometry(WHEEL_RADIUS * 0.56, WHEEL_RADIUS * 0.56, 0.36, 12);
  rimGeo.rotateZ(Math.PI / 2);
  const rim = new THREE.Mesh(rimGeo, rimMat);
  wheelGroup.add(rim);

  // Center locking hubcap (adds crisp spin visibility)
  const hubGeo = new THREE.BoxGeometry(0.38, 0.11, 0.34);
  const hub = new THREE.Mesh(hubGeo, hubMat);
  wheelGroup.add(hub);

  return wheelGroup;
}

export function createLandCruiserRig(
  initialPaint: PaintFinishId,
  enableShadows: boolean,
): VehicleRig {
  const root = new THREE.Group();
  root.rotation.order = 'YXZ';

  const bodyGroup = new THREE.Group();
  root.add(bodyGroup);

  const paintDef = getPaintFinish(initialPaint);

  // Calibrated PBR materials with strong roughness/metalness contrast
  const paintMaterial = new THREE.MeshPhysicalMaterial({
    color: paintDef.hex,
    roughness: 0.34,
    metalness: 0.18,
    clearcoat: 0.72,
    clearcoatRoughness: 0.24,
  });

  const trimMat = new THREE.MeshStandardMaterial({
    color: 0x221d1a,
    roughness: 0.84,
    metalness: 0.12,
  });

  const steelMat = new THREE.MeshStandardMaterial({
    color: 0x2f2b28,
    roughness: 0.42,
    metalness: 0.72,
  });

  const chromeMat = new THREE.MeshStandardMaterial({
    color: 0xc9c3ba,
    roughness: 0.22,
    metalness: 0.88,
  });

  const glassMat = new THREE.MeshStandardMaterial({
    color: 0x1a262c,
    roughness: 0.1,
    metalness: 0.35,
  });

  const tealGearMat = new THREE.MeshStandardMaterial({
    color: 0x1f7975,
    roughness: 0.45,
    metalness: 0.15,
  });

  const ochreBoardMat = new THREE.MeshStandardMaterial({
    color: 0xd9963b,
    roughness: 0.65,
    metalness: 0.08,
  });

  const tireMat = new THREE.MeshStandardMaterial({
    color: 0x1c1a19,
    roughness: 0.9,
    metalness: 0.04,
  });

  const headlightMaterial = new THREE.MeshStandardMaterial({
    color: 0xfff5dc,
    emissive: 0xffe4a8,
    emissiveIntensity: 0.6,
    roughness: 0.15,
    metalness: 0.1,
  });

  const brakeLightMaterial = new THREE.MeshStandardMaterial({
    color: 0x991b1b,
    emissive: 0xff2820,
    emissiveIntensity: 0.25,
    roughness: 0.25,
    metalness: 0.1,
  });

  const addMesh = (
    geo: THREE.BufferGeometry,
    mat: THREE.Material,
    x: number,
    y: number,
    z: number,
    rx = 0,
    ry = 0,
    rz = 0,
    cast = enableShadows,
  ): THREE.Mesh => {
    const m = new THREE.Mesh(geo, mat);
    m.position.set(x, y, z);
    m.rotation.set(rx, ry, rz);
    m.castShadow = cast;
    m.receiveShadow = true;
    bodyGroup.add(m);
    return m;
  };

  // 1. Heavy steel ladder chassis & front skid plate
  addMesh(new THREE.BoxGeometry(1.56, 0.22, 4.18), steelMat, 0, 0.16, 0.02);
  addMesh(new THREE.BoxGeometry(1.24, 0.1, 0.72), chromeMat, 0, 0.12, -1.96, 0.38, 0, 0);

  // 2. Sculpted Land Cruiser lower body hull (beveled ExtrudeGeometry side profile)
  const hullShape = new THREE.Shape();
  hullShape.moveTo(-2.12, 0.24);
  hullShape.lineTo(2.14, 0.24);
  hullShape.lineTo(2.16, 0.86);
  hullShape.lineTo(0.84, 0.9);
  hullShape.lineTo(0.45, 1.56);
  hullShape.lineTo(-1.82, 1.56);
  hullShape.lineTo(-2.06, 0.9);
  hullShape.lineTo(-2.12, 0.24);

  const hullGeo = new THREE.ExtrudeGeometry(hullShape, {
    depth: 1.72,
    bevelEnabled: true,
    bevelThickness: 0.06,
    bevelSize: 0.05,
    bevelSegments: 2,
  });
  // Center along X and orient so +X of shape becomes -Z (front nose of car)
  hullGeo.translate(0, 0, -0.86);
  hullGeo.rotateY(Math.PI / 2);
  const hullMesh = new THREE.Mesh(hullGeo, paintMaterial);
  hullMesh.castShadow = enableShadows;
  hullMesh.receiveShadow = true;
  bodyGroup.add(hullMesh);

  // 3. Engine hood power bulge & front grille
  addMesh(new THREE.BoxGeometry(1.18, 0.1, 1.18), paintMaterial, 0, 0.92, -1.45);
  addMesh(new THREE.BoxGeometry(1.58, 0.34, 0.08), trimMat, 0, 0.64, -2.18);
  // Horizontal grille slats
  addMesh(new THREE.BoxGeometry(1.1, 0.05, 0.1), chromeMat, 0, 0.7, -2.19);
  addMesh(new THREE.BoxGeometry(1.1, 0.05, 0.1), chromeMat, 0, 0.58, -2.19);

  // 4. Tinted cabin windows (front windshield, rear glass, side windows + B/C pillars)
  addMesh(new THREE.BoxGeometry(1.58, 0.54, 0.1), glassMat, 0, 1.24, -0.68, -0.52, 0, 0, false);
  addMesh(new THREE.BoxGeometry(1.54, 0.48, 0.1), glassMat, 0, 1.24, 1.96, 0.3, 0, 0, false);
  // Proud side glass strip + pillar dividers for authentic Land Cruiser silhouette
  addMesh(new THREE.BoxGeometry(1.88, 0.44, 2.02), glassMat, 0, 1.26, 0.66, 0, 0, 0, false);
  addMesh(new THREE.BoxGeometry(1.91, 0.46, 0.11), paintMaterial, 0, 1.26, 0.25, 0, 0, 0, false);
  addMesh(new THREE.BoxGeometry(1.91, 0.46, 0.12), paintMaterial, 0, 1.26, 1.15, 0, 0, 0, false);
  // Expedition LED lightbar above windshield
  addMesh(new THREE.BoxGeometry(1.22, 0.09, 0.12), steelMat, 0, 1.69, -0.34, 0, 0, 0, false);
  addMesh(new THREE.BoxGeometry(1.12, 0.05, 0.06), headlightMaterial, 0, 1.69, -0.4, 0, 0, 0, false);

  // 5. Matte wheel arch fender flares (4 corners)
  const flareGeo = new THREE.BoxGeometry(0.18, 0.24, 1.06);
  addMesh(flareGeo, trimMat, -0.94, 0.52, -1.42);
  addMesh(flareGeo, trimMat, 0.94, 0.52, -1.42);
  addMesh(flareGeo, trimMat, -0.94, 0.52, 1.38);
  addMesh(flareGeo, trimMat, 0.94, 0.52, 1.38);

  // Side rock sliders (step bars)
  addMesh(new THREE.BoxGeometry(0.16, 0.08, 1.75), steelMat, -0.96, 0.2, -0.02);
  addMesh(new THREE.BoxGeometry(0.16, 0.08, 1.75), steelMat, 0.96, 0.2, -0.02);

  // 6. Heavy-duty front off-road bullbar & winch drum
  addMesh(new THREE.BoxGeometry(1.94, 0.22, 0.24), steelMat, 0, 0.36, -2.26);
  addMesh(new THREE.BoxGeometry(0.96, 0.34, 0.08), steelMat, 0, 0.66, -2.32);
  addMesh(new THREE.CylinderGeometry(0.1, 0.1, 0.46, 10), chromeMat, 0, 0.44, -2.34, 0, 0, Math.PI / 2);
  // Rear bumper
  addMesh(new THREE.BoxGeometry(1.9, 0.2, 0.22), steelMat, 0, 0.34, 2.2);

  // 7. Expedition roof rack + Oasis-Teal Jerrycans + Ochre Recovery Sand Boards
  addMesh(new THREE.BoxGeometry(1.52, 0.07, 1.98), steelMat, 0, 1.68, 0.68);
  addMesh(new THREE.BoxGeometry(1.54, 0.06, 0.06), steelMat, 0, 1.76, -0.26);
  addMesh(new THREE.BoxGeometry(1.54, 0.06, 0.06), steelMat, 0, 1.76, 1.62);
  // Twin oasis-teal fuel jerrycans on roof
  addMesh(new THREE.BoxGeometry(0.32, 0.26, 0.44), tealGearMat, -0.44, 1.84, 1.15);
  addMesh(new THREE.BoxGeometry(0.32, 0.26, 0.44), tealGearMat, -0.06, 1.84, 1.15);
  // Sand recovery boards strapped on right side of roof
  addMesh(new THREE.BoxGeometry(0.42, 0.07, 1.15), ochreBoardMat, 0.45, 1.76, 0.72);

  // 8. Snorkel intake (right A-pillar) & side mirrors
  addMesh(new THREE.CylinderGeometry(0.055, 0.06, 0.92, 8), trimMat, 0.94, 1.18, -0.82, -0.22, 0, 0);
  addMesh(new THREE.BoxGeometry(0.14, 0.12, 0.14), trimMat, 0.94, 1.62, -0.74);
  addMesh(new THREE.BoxGeometry(0.22, 0.14, 0.1), trimMat, -1.04, 1.06, -0.82);
  addMesh(new THREE.BoxGeometry(0.22, 0.14, 0.1), trimMat, 1.04, 1.06, -0.82);

  // 9. Rear-mounted spare tire
  const spareGeo = new THREE.CylinderGeometry(0.42, 0.42, 0.26, 16);
  spareGeo.rotateX(Math.PI / 2);
  addMesh(spareGeo, tireMat, 0.26, 0.88, 2.24);
  const spareRimGeo = new THREE.CylinderGeometry(0.22, 0.22, 0.28, 12);
  spareRimGeo.rotateX(Math.PI / 2);
  addMesh(spareRimGeo, chromeMat, 0.26, 0.88, 2.24);

  // 10. Headlights & Brake lights
  addMesh(new THREE.BoxGeometry(0.32, 0.18, 0.08), headlightMaterial, -0.62, 0.68, -2.18, 0, 0, 0, false);
  addMesh(new THREE.BoxGeometry(0.32, 0.18, 0.08), headlightMaterial, 0.62, 0.68, -2.18, 0, 0, 0, false);
  addMesh(new THREE.BoxGeometry(0.28, 0.24, 0.08), brakeLightMaterial, -0.72, 0.7, 2.15, 0, 0, 0, false);
  addMesh(new THREE.BoxGeometry(0.28, 0.24, 0.08), brakeLightMaterial, 0.72, 0.7, 2.15, 0, 0, 0, false);

  // 11. Nighttime twin spotlights attached to vehicle nose
  const headlightSpots: THREE.SpotLight[] = [];
  for (const sx of [-0.62, 0.62]) {
    const spot = new THREE.SpotLight(0xffe9bc, 0, 58, Math.PI / 5, 0.55, 1.4);
    spot.position.set(sx, 0.72, -2.25);
    const target = new THREE.Object3D();
    target.position.set(sx * 1.4, -0.8, -22);
    bodyGroup.add(target);
    spot.target = target;
    bodyGroup.add(spot);
    headlightSpots.push(spot);
  }

  // 12. 4 Independent articulated wheel assemblies (steer pivot -> spin group)
  const wheelSteerPivots: THREE.Group[] = [];
  const wheelSpinMeshes: THREE.Group[] = [];
  for (let i = 0; i < 4; i++) {
    const off = WHEEL_OFFSETS[i];
    const steerPivot = new THREE.Group();
    steerPivot.position.set(off.lx, -0.18, off.lz);
    const spinGroup = buildWheelGroup(tireMat, chromeMat, steelMat, enableShadows);
    steerPivot.add(spinGroup);
    root.add(steerPivot);
    wheelSteerPivots.push(steerPivot);
    wheelSpinMeshes.push(spinGroup);
  }

  // 13. Soft radial contact shadow disc directly beneath the vehicle
  const shadowTex = createContactShadowTexture();
  const shadowGeo = new THREE.PlaneGeometry(3.2, 5.2);
  shadowGeo.rotateX(-Math.PI / 2);
  const shadowMat = new THREE.MeshBasicMaterial({
    map: shadowTex,
    transparent: true,
    depthWrite: false,
    opacity: 0.52,
  });
  const contactShadow = new THREE.Mesh(shadowGeo, shadowMat);
  contactShadow.renderOrder = 2;

  return {
    root,
    bodyGroup,
    wheelSteerPivots,
    wheelSpinMeshes,
    contactShadow,
    paintMaterial,
    brakeLightMaterial,
    headlightMaterial,
    headlightSpots,
    setPaintFinish(finish: PaintFinishId) {
      const def = getPaintFinish(finish);
      paintMaterial.color.setHex(def.hex);
    },
    syncFromState(state: VehicleSimState, braking: boolean, nightFactor: number) {
      root.position.set(state.x, state.y, state.z);
      root.rotation.set(state.pitch, state.heading, state.roll);

      // Update each independent wheel's suspension compression, steering angle, and spin
      for (let i = 0; i < 4; i++) {
        const w = state.wheels[i];
        const off = WHEEL_OFFSETS[i];
        const travelY = -0.34 + w.compression * 0.38;
        wheelSteerPivots[i].position.set(off.lx, travelY, off.lz);
        wheelSteerPivots[i].rotation.y = w.steerAngle;
        wheelSpinMeshes[i].rotation.x = -w.spinAngle;
      }

      // Brake lights glow bright red when braking
      brakeLightMaterial.emissiveIntensity = braking ? 2.6 : 0.3;

      // Headlights automatically brighten at dusk/night
      const beamPower = nightFactor > 0.15 ? nightFactor * 42 : 0;
      headlightMaterial.emissiveIntensity = 0.55 + nightFactor * 2.4;
      for (const spot of headlightSpots) {
        spot.intensity = beamPower;
      }

      // Keep radial contact shadow grounded right above average terrain height
      const avgG =
        (state.wheels[0].groundY +
          state.wheels[1].groundY +
          state.wheels[2].groundY +
          state.wheels[3].groundY) *
        0.25;
      contactShadow.position.set(state.x, avgG + 0.06, state.z);
      contactShadow.rotation.y = state.heading;
      const heightGap = Math.max(0, state.y - avgG - 0.55);
      (contactShadow.material as THREE.MeshBasicMaterial).opacity = Math.max(
        0.15,
        0.54 - heightGap * 0.25,
      );
    },
    dispose() {
      root.traverse((obj) => {
        if ((obj as THREE.Mesh).isMesh) {
          const m = obj as THREE.Mesh;
          m.geometry.dispose();
          if (Array.isArray(m.material)) m.material.forEach((mm) => mm.dispose());
          else m.material.dispose();
        }
      });
      contactShadow.geometry.dispose();
      (contactShadow.material as THREE.MeshBasicMaterial).dispose();
      shadowTex.dispose();
    },
  };
}
