import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { getPaintFinish } from './regions';
import { WHEEL_OFFSETS, WHEEL_RADIUS } from './physics';
import type { PaintFinishId, VehicleSimState } from './types';

export interface VehicleRig {
  root: THREE.Group;
  bodyGroup: THREE.Group;
  wheelSteerPivots: THREE.Group[];
  wheelSpinMeshes: THREE.Group[];
  coilSprings: THREE.Group[];
  driveshaft: THREE.Mesh;
  antennaPivot: THREE.Group;
  contactShadow: THREE.Mesh;
  paintMaterial: THREE.MeshPhysicalMaterial;
  brakeLightMaterial: THREE.MeshStandardMaterial;
  headlightMaterial: THREE.MeshStandardMaterial;
  headlightSpots: THREE.SpotLight[];
  setPaintFinish: (finish: PaintFinishId) => void;
  syncFromState: (state: VehicleSimState, braking: boolean, nightFactor: number, dt: number) => void;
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

/** Build chunky off-road wheel with 12 raised 3D tread lugs, alloy rim, and locking hub */
function buildOffroadWheelGroup(
  tireMat: THREE.MeshStandardMaterial,
  rimMat: THREE.MeshStandardMaterial,
  hubMat: THREE.MeshStandardMaterial,
  castShadow: boolean,
  scale = 1.0,
): THREE.Group {
  const wheelGroup = new THREE.Group();
  const r = WHEEL_RADIUS * scale;
  const w = 0.34 * scale;

  // Main rubber carcass (axle along X)
  const tireGeo = new THREE.CylinderGeometry(r, r, w, 20);
  tireGeo.rotateZ(Math.PI / 2);
  const tire = new THREE.Mesh(tireGeo, tireMat);
  tire.castShadow = castShadow;
  wheelGroup.add(tire);

  // 12 raised chunky off-road tread blocks around tire circumference
  const treadGeo = new THREE.BoxGeometry(0.28 * scale, 0.045 * scale, 0.085 * scale);
  for (let i = 0; i < 12; i++) {
    const angle = ((Math.PI * 2) / 12) * i;
    const tread = new THREE.Mesh(treadGeo, tireMat);
    tread.position.set(0, Math.sin(angle) * r, Math.cos(angle) * r);
    tread.rotation.x = -angle;
    wheelGroup.add(tread);
  }

  // Metallic alloy rim disc
  const rimGeo = new THREE.CylinderGeometry(r * 0.56, r * 0.56, w + 0.025, 12);
  rimGeo.rotateZ(Math.PI / 2);
  const rim = new THREE.Mesh(rimGeo, rimMat);
  wheelGroup.add(rim);

  // Locking hub & spoke bar for crisp spin readability
  const hubGeo = new THREE.BoxGeometry(w + 0.04, 0.1 * scale, 0.32 * scale);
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

  // Procedural fallback group (instant render while GLB loads or if GLB fails)
  const proceduralRoot = new THREE.Group();
  root.add(proceduralRoot);

  const bodyGroup = new THREE.Group();
  proceduralRoot.add(bodyGroup);

  const paintDef = getPaintFinish(initialPaint);

  // Calibrated PBR material palette with strong roughness/metalness contrast
  const paintMaterial = new THREE.MeshPhysicalMaterial({
    color: paintDef.hex,
    roughness: 0.36,
    metalness: 0.18,
    clearcoat: 0.72,
    clearcoatRoughness: 0.24,
  });

  const roofWhiteMat = new THREE.MeshStandardMaterial({
    color: 0xebe6d8,
    roughness: 0.48,
    metalness: 0.08,
  });

  const trimMat = new THREE.MeshStandardMaterial({
    color: 0x221d1a,
    roughness: 0.84,
    metalness: 0.12,
  });

  const steelMat = new THREE.MeshStandardMaterial({
    color: 0x252325,
    roughness: 0.46,
    metalness: 0.78,
  });

  const chromeMat = new THREE.MeshStandardMaterial({
    color: 0xcfcfd2,
    roughness: 0.2,
    metalness: 0.92,
  });

  const springRedMat = new THREE.MeshStandardMaterial({
    color: 0xcc2211,
    roughness: 0.38,
    metalness: 0.52,
  });

  const glassMat = new THREE.MeshStandardMaterial({
    color: 0x1a262c,
    roughness: 0.1,
    metalness: 0.35,
  });

  const tealGearMat = new THREE.MeshStandardMaterial({
    color: 0x167a75,
    roughness: 0.46,
    metalness: 0.16,
  });

  const crateWoodMat = new THREE.MeshStandardMaterial({
    color: 0xb58856,
    roughness: 0.78,
    metalness: 0.04,
  });

  const ochreBoardMat = new THREE.MeshStandardMaterial({
    color: 0xd9a61a,
    roughness: 0.58,
    metalness: 0.1,
  });

  const tireMat = new THREE.MeshStandardMaterial({
    color: 0x161517,
    roughness: 0.88,
    metalness: 0.04,
  });

  const headlightMaterial = new THREE.MeshStandardMaterial({
    color: 0xfff5dc,
    emissive: 0xffe4a8,
    emissiveIntensity: 0.7,
    roughness: 0.15,
    metalness: 0.1,
  });

  const brakeLightMaterial = new THREE.MeshStandardMaterial({
    color: 0x991b1b,
    emissive: 0xff2820,
    emissiveIntensity: 0.28,
    roughness: 0.24,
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
    parent: THREE.Object3D = bodyGroup,
  ): THREE.Mesh => {
    const m = new THREE.Mesh(geo, mat);
    m.position.set(x, y, z);
    m.rotation.set(rx, ry, rz);
    m.castShadow = cast;
    m.receiveShadow = true;
    parent.add(m);
    return m;
  };

  // =========================================================================
  // 1. HIDDEN UNDERCARRIAGE & DRIVETRAIN (visible on jumps & low cameras!)
  // =========================================================================
  const undercarriage = new THREE.Group();
  bodyGroup.add(undercarriage);

  // Twin ladder chassis frame rails + front armored skid plate
  addMesh(new THREE.BoxGeometry(0.14, 0.16, 4.05), steelMat, -0.48, 0.14, 0.0, 0, 0, 0, false, undercarriage);
  addMesh(new THREE.BoxGeometry(0.14, 0.16, 4.05), steelMat, 0.48, 0.14, 0.0, 0, 0, 0, false, undercarriage);
  addMesh(new THREE.BoxGeometry(1.26, 0.09, 0.72), chromeMat, 0, 0.12, -1.96, 0.36, 0, 0, false, undercarriage);

  // Front & rear solid axles + differential housings
  for (const az of [-1.42, 1.38]) {
    addMesh(
      new THREE.CylinderGeometry(0.055, 0.055, 1.78, 10),
      steelMat,
      0,
      -0.08,
      az,
      0,
      0,
      Math.PI / 2,
      false,
      undercarriage,
    );
    addMesh(new THREE.BoxGeometry(0.26, 0.22, 0.26), steelMat, az < 0 ? 0.1 : 0, -0.08, az, 0, 0, 0, false, undercarriage);
  }

  // Spinning chrome driveshaft connecting front & rear differentials
  const driveshaftGeo = new THREE.CylinderGeometry(0.042, 0.042, 2.75, 8);
  driveshaftGeo.rotateX(Math.PI / 2);
  // Add a small U-joint flange crossbar so rotation is visibly readable
  const driveshaft = addMesh(driveshaftGeo, chromeMat, 0, -0.03, -0.02, 0, 0, 0, false, undercarriage);
  const flange = new THREE.Mesh(new THREE.BoxGeometry(0.12, 0.04, 0.14), steelMat);
  flange.position.set(0, 0, 0.6);
  driveshaft.add(flange);

  // Chrome exhaust muffler & angled tailpipe
  addMesh(new THREE.BoxGeometry(0.24, 0.15, 0.62), chromeMat, -0.34, 0.02, 0.72, 0, 0, 0, false, undercarriage);
  addMesh(
    new THREE.CylinderGeometry(0.036, 0.036, 1.25, 8),
    chromeMat,
    -0.42,
    0.04,
    1.62,
    Math.PI / 2 - 0.08,
    0,
    0,
    false,
    undercarriage,
  );

  // =========================================================================
  // 2. SCULPTED LAND CRUISER BODY, CONTRAST WHITE ROOF & WINDOWS
  // =========================================================================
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
  hullGeo.translate(0, 0, -0.86);
  hullGeo.rotateY(Math.PI / 2);
  const hullMesh = new THREE.Mesh(hullGeo, paintMaterial);
  hullMesh.castShadow = enableShadows;
  hullMesh.receiveShadow = true;
  bodyGroup.add(hullMesh);

  // Iconic contrast off-white desert roof panel (reflects desert sun!)
  addMesh(new THREE.BoxGeometry(1.76, 0.09, 2.28), roofWhiteMat, 0, 1.62, 0.68);

  // Engine hood power bulge & front grille
  addMesh(new THREE.BoxGeometry(1.18, 0.1, 1.18), paintMaterial, 0, 0.92, -1.45);
  addMesh(new THREE.BoxGeometry(1.58, 0.34, 0.08), trimMat, 0, 0.64, -2.18);
  addMesh(new THREE.BoxGeometry(1.1, 0.05, 0.1), chromeMat, 0, 0.7, -2.19);
  addMesh(new THREE.BoxGeometry(1.1, 0.05, 0.1), chromeMat, 0, 0.58, -2.19);

  // Tinted cabin windows + crisp A/B/C pillars
  addMesh(new THREE.BoxGeometry(1.58, 0.54, 0.1), glassMat, 0, 1.24, -0.68, -0.52, 0, 0, false);
  addMesh(new THREE.BoxGeometry(1.54, 0.48, 0.1), glassMat, 0, 1.24, 1.96, 0.3, 0, 0, false);
  addMesh(new THREE.BoxGeometry(1.88, 0.44, 2.02), glassMat, 0, 1.26, 0.66, 0, 0, 0, false);
  addMesh(new THREE.BoxGeometry(1.91, 0.46, 0.11), paintMaterial, 0, 1.26, 0.25, 0, 0, 0, false);
  addMesh(new THREE.BoxGeometry(1.91, 0.46, 0.12), paintMaterial, 0, 1.26, 1.15, 0, 0, 0, false);

  // Chrome door handles & two-piece side mirrors
  for (const side of [-1, 1]) {
    addMesh(new THREE.BoxGeometry(0.05, 0.05, 0.18), chromeMat, side * 0.93, 0.84, -0.15, 0, 0, 0, false);
    addMesh(new THREE.BoxGeometry(0.05, 0.05, 0.18), chromeMat, side * 0.93, 0.84, 0.75, 0, 0, 0, false);
    addMesh(new THREE.BoxGeometry(0.18, 0.04, 0.04), trimMat, side * 0.96, 1.04, -0.78, 0, 0, 0, false);
    addMesh(new THREE.BoxGeometry(0.09, 0.17, 0.12), trimMat, side * 1.07, 1.08, -0.78, 0, 0, 0, false);
  }

  // Wheel arch fender flares & rock sliders
  const flareGeo = new THREE.BoxGeometry(0.22, 0.22, 1.08);
  addMesh(flareGeo, trimMat, -0.94, 0.52, -1.42);
  addMesh(flareGeo, trimMat, 0.94, 0.52, -1.42);
  addMesh(flareGeo, trimMat, -0.94, 0.52, 1.38);
  addMesh(flareGeo, trimMat, 0.94, 0.52, 1.38);
  addMesh(new THREE.BoxGeometry(0.16, 0.08, 1.75), steelMat, -0.96, 0.2, -0.02);
  addMesh(new THREE.BoxGeometry(0.16, 0.08, 1.75), steelMat, 0.96, 0.2, -0.02);

  // =========================================================================
  // 3. BUMPERS, BULLBAR, WINCH & LIGHTING
  // =========================================================================
  addMesh(new THREE.BoxGeometry(1.94, 0.22, 0.24), steelMat, 0, 0.36, -2.26);
  addMesh(new THREE.BoxGeometry(1.06, 0.34, 0.08), steelMat, 0, 0.66, -2.32);
  addMesh(new THREE.CylinderGeometry(0.09, 0.09, 0.42, 10), chromeMat, 0, 0.46, -2.34, 0, 0, Math.PI / 2);
  addMesh(new THREE.BoxGeometry(1.92, 0.2, 0.22), steelMat, 0, 0.34, 2.2);

  // Round headlights + rectangular taillights
  for (const side of [-1, 1]) {
    addMesh(
      new THREE.CylinderGeometry(0.12, 0.12, 0.08, 14),
      headlightMaterial,
      side * 0.62,
      0.68,
      -2.18,
      Math.PI / 2,
      0,
      0,
      false,
    );
    addMesh(new THREE.BoxGeometry(0.28, 0.24, 0.08), brakeLightMaterial, side * 0.72, 0.7, 2.15, 0, 0, 0, false);
  }

  // =========================================================================
  // 4. EXPEDITION ROOF RACK, 4 ROOF SPOTLIGHTS, CRATE, JERRYCANS & SAND TRACKS
  // =========================================================================
  addMesh(new THREE.BoxGeometry(1.52, 0.06, 1.98), steelMat, 0, 1.71, 0.68);
  addMesh(new THREE.BoxGeometry(1.54, 0.05, 0.06), steelMat, 0, 1.78, -0.26);
  addMesh(new THREE.BoxGeometry(1.54, 0.05, 0.06), steelMat, 0, 1.78, 1.62);

  // 4 Round chrome-housed expedition roof spotlights
  for (const lx of [-0.45, -0.15, 0.15, 0.45]) {
    addMesh(new THREE.CylinderGeometry(0.085, 0.075, 0.1, 12), steelMat, lx, 1.84, -0.3, Math.PI / 2, 0, 0, false);
    addMesh(new THREE.CylinderGeometry(0.065, 0.065, 0.04, 12), headlightMaterial, lx, 1.84, -0.35, Math.PI / 2, 0, 0, false);
  }

  // Twin oasis-teal jerrycans (with caps) + wooden expedition crate + twin yellow sand tracks
  for (const jx of [-0.44, -0.08]) {
    addMesh(new THREE.BoxGeometry(0.3, 0.26, 0.44), tealGearMat, jx, 1.87, 0.36);
    addMesh(new THREE.CylinderGeometry(0.04, 0.04, 0.06, 8), chromeMat, jx + 0.06, 2.02, 0.22, 0, 0, 0, false);
  }
  addMesh(new THREE.BoxGeometry(0.54, 0.25, 0.62), crateWoodMat, 0.4, 1.86, 0.42);
  addMesh(new THREE.BoxGeometry(0.28, 0.05, 1.06), ochreBoardMat, -0.42, 1.77, 1.08);
  addMesh(new THREE.BoxGeometry(0.28, 0.05, 1.06), ochreBoardMat, 0.42, 1.77, 1.08);

  // Snorkel intake (right A-pillar)
  addMesh(new THREE.CylinderGeometry(0.05, 0.055, 0.92, 8), trimMat, 0.94, 1.18, -0.82, -0.22, 0, 0);
  addMesh(new THREE.BoxGeometry(0.14, 0.13, 0.16), trimMat, 0.94, 1.64, -0.74);

  // Flexible Whip Radio Antenna (rear-left corner, spring-damped jiggle physics!)
  const antennaPivot = new THREE.Group();
  antennaPivot.position.set(-0.82, 0.92, 2.06);
  const antennaRod = new THREE.Mesh(new THREE.CylinderGeometry(0.008, 0.018, 1.48, 6), chromeMat);
  antennaRod.position.y = 0.74;
  const antennaTip = new THREE.Mesh(new THREE.SphereGeometry(0.032, 8, 8), springRedMat);
  antennaTip.position.y = 1.48;
  antennaPivot.add(antennaRod, antennaTip);
  bodyGroup.add(antennaPivot);

  // Rear-mounted full-size treaded spare tire + steel mount
  addMesh(new THREE.BoxGeometry(0.22, 0.24, 0.18), steelMat, 0.24, 0.88, 2.15);
  const spareWheel = buildOffroadWheelGroup(tireMat, chromeMat, steelMat, enableShadows, 0.88);
  spareWheel.rotation.y = Math.PI / 2;
  spareWheel.position.set(0.24, 0.88, 2.3);
  bodyGroup.add(spareWheel);

  // =========================================================================
  // 5. NIGHTTIME TWIN SPOTLIGHTS
  // =========================================================================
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

  // =========================================================================
  // 6. 4 INDEPENDENT WHEELS + TELESCOPING SHOCKS & RED COIL SPRINGS
  // =========================================================================
  const wheelSteerPivots: THREE.Group[] = [];
  const wheelSpinMeshes: THREE.Group[] = [];
  const coilSprings: THREE.Group[] = [];
  const coilTorusGeo = new THREE.TorusGeometry(0.072, 0.016, 6, 12);
  coilTorusGeo.rotateX(Math.PI / 2);

  for (let i = 0; i < 4; i++) {
    const off = WHEEL_OFFSETS[i];

    // Visible shock absorber + 5-ring red coil spring anchored at top mount
    const springUnit = new THREE.Group();
    springUnit.position.set(off.lx * 0.68, 0.32, off.lz);
    const shockRod = new THREE.Mesh(new THREE.CylinderGeometry(0.032, 0.032, 0.44, 8), chromeMat);
    shockRod.position.y = -0.22;
    springUnit.add(shockRod);
    for (let c = 0; c < 5; c++) {
      const coil = new THREE.Mesh(coilTorusGeo, springRedMat);
      coil.position.y = -0.07 - c * 0.068;
      springUnit.add(coil);
    }
    bodyGroup.add(springUnit);
    coilSprings.push(springUnit);

    // Independent wheel steer pivot & spinning off-road treaded wheel
    const steerPivot = new THREE.Group();
    steerPivot.position.set(off.lx, -0.18, off.lz);
    const spinGroup = buildOffroadWheelGroup(tireMat, chromeMat, steelMat, enableShadows, 1.0);
    steerPivot.add(spinGroup);
    proceduralRoot.add(steerPivot);
    wheelSteerPivots.push(steerPivot);
    wheelSpinMeshes.push(spinGroup);
  }

  // =========================================================================
  // 7. SOFT RADIAL CONTACT SHADOW DISC
  // =========================================================================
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

  // Dynamic whip-antenna spring physics state
  let antPitch = 0;
  let antPitchVel = 0;
  let antRoll = 0;
  let antRollVel = 0;
  let prevFwdSpeed = 0;

  // =========================================================================
  // 8. ASYNC BLENDER GLB VEHICLE INTEGRATION (swaps over procedural fallback)
  // =========================================================================
  let currentPaintFinish: PaintFinishId = initialPaint;
  let disposed = false;
  let glbLoaded = false;
  let glbGroup: THREE.Group | null = null;
  let glbBodyPaintMat: THREE.MeshStandardMaterial | THREE.MeshPhysicalMaterial | null = null;
  let glbHeadlightMat: THREE.MeshStandardMaterial | null = null;
  let glbTaillightMat: THREE.MeshStandardMaterial | null = null;
  let glbDriveshaft: THREE.Object3D | null = null;
  let glbAntenna: THREE.Object3D | null = null;
  const glbSteerPivots: THREE.Group[] = [];
  const glbWheelSpinNodes: THREE.Object3D[] = [];
  const glbSprings: THREE.Object3D[] = [];

  const gltfLoader = new GLTFLoader();
  gltfLoader.load(
    '/assets/models/vehicles/landcruiser.glb',
    (gltf) => {
      if (disposed) return;
      const model = gltf.scene;

      model.traverse((obj) => {
        if ((obj as THREE.Mesh).isMesh) {
          const m = obj as THREE.Mesh;
          m.castShadow = enableShadows;
          m.receiveShadow = true;
          const mats = Array.isArray(m.material) ? m.material : [m.material];
          for (const mat of mats) {
            if (!mat) continue;
            if (mat.name === 'Mat_Body_Paint') {
              glbBodyPaintMat = mat as THREE.MeshStandardMaterial;
              glbBodyPaintMat.color.setHex(getPaintFinish(currentPaintFinish).hex);
            } else if (mat.name === 'Mat_Headlight') {
              glbHeadlightMat = mat as THREE.MeshStandardMaterial;
            } else if (mat.name === 'Mat_Taillight') {
              glbTaillightMat = mat as THREE.MeshStandardMaterial;
            }
          }
        }
      });

      const wheelNames = ['Wheel_FL', 'Wheel_FR', 'Wheel_RL', 'Wheel_RR'] as const;
      const caliperNames = ['Caliper_FL', 'Caliper_FR', 'Caliper_RL', 'Caliper_RR'] as const;
      const springNames = ['Spring_FL', 'Spring_FR', 'Spring_RL', 'Spring_RR'] as const;

      for (let i = 0; i < 4; i++) {
        const off = WHEEL_OFFSETS[i];
        const wheelNode = model.getObjectByName(wheelNames[i]);
        const caliperNode = model.getObjectByName(caliperNames[i]);
        const springNode = model.getObjectByName(springNames[i]);

        const steerPivot = new THREE.Group();
        steerPivot.position.set(off.lx, -0.176, off.lz);
        model.add(steerPivot);

        if (wheelNode) {
          wheelNode.position.set(0, 0, 0);
          steerPivot.add(wheelNode);
          glbWheelSpinNodes.push(wheelNode);
        } else {
          glbWheelSpinNodes.push(new THREE.Group());
        }

        if (caliperNode) {
          caliperNode.position.set(0, 0, 0);
          steerPivot.add(caliperNode);
        }

        glbSteerPivots.push(steerPivot);
        if (springNode) {
          glbSprings.push(springNode);
        }
      }

      glbDriveshaft = model.getObjectByName('Driveshaft') ?? null;
      glbAntenna = model.getObjectByName('Antenna_Pivot') ?? null;

      glbGroup = model;
      root.add(glbGroup);
      proceduralRoot.visible = false;
      glbLoaded = true;
    },
    undefined,
    () => {
      // Keep procedural fallback if GLB fails to load
    },
  );

  return {
    root,
    bodyGroup,
    wheelSteerPivots,
    wheelSpinMeshes,
    coilSprings,
    driveshaft,
    antennaPivot,
    contactShadow,
    paintMaterial,
    brakeLightMaterial,
    headlightMaterial,
    headlightSpots,
    setPaintFinish(finish: PaintFinishId) {
      currentPaintFinish = finish;
      const def = getPaintFinish(finish);
      paintMaterial.color.setHex(def.hex);
      if (glbBodyPaintMat) {
        glbBodyPaintMat.color.setHex(def.hex);
      }
    },
    syncFromState(state: VehicleSimState, braking: boolean, nightFactor: number, dt: number) {
      root.position.set(state.x, state.y, state.z);
      root.rotation.set(state.pitch, state.heading, state.roll);

      // Update each independent wheel + compress/extend its visible red coil spring!
      for (let i = 0; i < 4; i++) {
        const w = state.wheels[i];
        const off = WHEEL_OFFSETS[i];
        const travelY = -0.34 + w.compression * 0.38;
        const springScale = Math.max(0.55, Math.min(1.32, 1.28 - w.compression * 0.62));

        if (glbLoaded && glbSteerPivots.length === 4) {
          glbSteerPivots[i].position.set(off.lx, travelY, off.lz);
          glbSteerPivots[i].rotation.y = w.steerAngle;
          glbWheelSpinNodes[i].rotation.x = -w.spinAngle;
          if (glbSprings[i]) {
            glbSprings[i].scale.set(1, springScale, 1);
          }
        } else {
          wheelSteerPivots[i].position.set(off.lx, travelY, off.lz);
          wheelSteerPivots[i].rotation.y = w.steerAngle;
          wheelSpinMeshes[i].rotation.x = -w.spinAngle;
          coilSprings[i].scale.set(1, springScale, 1);
        }
      }

      // Spin undercarriage chrome driveshaft proportionally to forward velocity
      if (glbLoaded && glbDriveshaft) {
        glbDriveshaft.rotation.z += state.forwardSpeed * dt * 5.2;
      } else {
        driveshaft.rotation.z += state.forwardSpeed * dt * 5.2;
      }

      // Second-order spring-damper physics jiggle for rear whip radio antenna!
      const safeDt = Math.min(0.05, Math.max(0.004, dt));
      const accel = (state.forwardSpeed - prevFwdSpeed) / safeDt;
      prevFwdSpeed = state.forwardSpeed;
      const targetAntPitch = Math.max(
        -0.55,
        Math.min(0.55, accel * 0.028 + state.forwardSpeed * 0.014 - state.vy * 0.035),
      );
      const targetAntRoll = Math.max(
        -0.55,
        Math.min(0.55, state.lateralSpeed * 0.075 - state.steerVisual * state.forwardSpeed * 0.015),
      );
      antPitchVel += ((targetAntPitch - antPitch) * 62 - antPitchVel * 5.2) * safeDt;
      antRollVel += ((targetAntRoll - antRoll) * 62 - antRollVel * 5.2) * safeDt;
      antPitch += antPitchVel * safeDt;
      antRoll += antRollVel * safeDt;
      if (glbLoaded && glbAntenna) {
        glbAntenna.rotation.set(antPitch, 0, antRoll);
      } else {
        antennaPivot.rotation.set(antPitch, 0, antRoll);
      }

      // Brake lights glow bright red when braking
      const brakeEmissive = braking ? 2.6 : 0.3;
      brakeLightMaterial.emissiveIntensity = brakeEmissive;
      if (glbTaillightMat) {
        glbTaillightMat.emissiveIntensity = brakeEmissive;
      }

      // Headlights & 4 roof spotlights automatically brighten at dusk/night
      const beamPower = nightFactor > 0.15 ? nightFactor * 42 : 0;
      const headEmissive = 0.65 + nightFactor * 2.4;
      headlightMaterial.emissiveIntensity = headEmissive;
      if (glbHeadlightMat) {
        glbHeadlightMat.emissiveIntensity = headEmissive;
      }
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
      disposed = true;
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
