import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { getRegion, SURFACES } from './regions';
import {
  getCellObstacle,
  getPoiElevation,
  getPoisInRadius,
  getSurfaceType,
  getTerrainColorRGB,
  getTerrainHeight,
  getTerrainSlopeAndNormal,
  OBSTACLE_CELL_SIZE,
} from './terrain';
import { createLandCruiserRig, type VehicleRig } from './vehicleMesh';
import { WHEEL_OFFSETS } from './physics';
import type {
  CameraMode,
  GamePhase,
  PaintFinishId,
  PoiDef,
  RegionId,
  VehicleSimState,
} from './types';

// Reusable scratch objects (zero GC inside render loop)
const _vecA = new THREE.Vector3();
const _vecB = new THREE.Vector3();
const _vecC = new THREE.Vector3();
const _dummy = new THREE.Object3D();
const _color = new THREE.Color();
const _skyTop = new THREE.Color();
const _skyHorizon = new THREE.Color();
const _sunColor = new THREE.Color();
const _fogColor = new THREE.Color();

function detectSoftwareWebGL(): boolean {
  try {
    const gl = document.createElement('canvas').getContext('webgl2');
    if (!gl) return true;
    const ext = gl.getExtension('WEBGL_debug_renderer_info');
    const param = ext ? ext.UNMASKED_RENDERER_WEBGL : gl.RENDERER;
    const gpu = String(gl.getParameter(param));
    gl.getExtension('WEBGL_lose_context')?.loseContext();
    return /SwiftShader|llvmpipe|softpipe|Software|Basic Render/i.test(gpu);
  } catch {
    return true;
  }
}

function createSandBumpTexture(): THREE.CanvasTexture {
  const size = 256;
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d')!;
  const img = ctx.createImageData(size, size);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      // Wind-blown sand ripples + fine mineral grain
      const ripple = Math.sin((y / size) * Math.PI * 16 + Math.sin((x / size) * Math.PI * 4) * 1.4);
      const grain = ((Math.sin(x * 12.9898 + y * 78.233) * 43758.5453) % 1);
      const val = Math.max(0, Math.min(255, Math.floor(128 + ripple * 42 + (grain - 0.5) * 48)));
      const idx = (y * size + x) * 4;
      img.data[idx] = val;
      img.data[idx + 1] = val;
      img.data[idx + 2] = val;
      img.data[idx + 3] = 255;
    }
  }
  ctx.putImageData(img, 0, 0);
  const tex = new THREE.CanvasTexture(canvas);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(1, 1);
  return tex;
}

function createTireTrackTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 64;
  canvas.height = 64;
  const ctx = canvas.getContext('2d')!;
  ctx.clearRect(0, 0, 64, 64);

  // Soft dual-chevron off-road tire tread imprint
  const grad = ctx.createLinearGradient(0, 0, 0, 64);
  grad.addColorStop(0, 'rgba(255,255,255,0)');
  grad.addColorStop(0.2, 'rgba(255,255,255,0.75)');
  grad.addColorStop(0.8, 'rgba(255,255,255,0.75)');
  grad.addColorStop(1, 'rgba(255,255,255,0)');

  ctx.fillStyle = grad;
  ctx.fillRect(10, 4, 16, 56);
  ctx.fillRect(38, 4, 16, 56);

  // Subtle tread lugs
  ctx.fillStyle = 'rgba(255,255,255,0.45)';
  for (let y = 8; y < 54; y += 10) {
    ctx.fillRect(12, y, 40, 4);
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function createSoftParticleTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 64;
  canvas.height = 64;
  const ctx = canvas.getContext('2d')!;
  const g = ctx.createRadialGradient(32, 32, 2, 32, 32, 30);
  g.addColorStop(0, 'rgba(255,255,255,0.85)');
  g.addColorStop(0.5, 'rgba(255,255,255,0.35)');
  g.addColorStop(1, 'rgba(255,255,255,0)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, 64, 64);
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

interface DustParticle {
  x: number;
  y: number;
  z: number;
  vx: number;
  vy: number;
  vz: number;
  life: number;
  maxLife: number;
  r: number;
  g: number;
  b: number;
}

interface PoiVisual {
  poi: PoiDef;
  group: THREE.Group;
  animatedPart?: THREE.Object3D;
  animatedBaseY?: number;
  beacon?: THREE.Mesh;
}

export class KavirDesertScene {
  readonly isSoftwareGl: boolean;
  readonly renderer: THREE.WebGLRenderer;
  readonly scene: THREE.Scene;
  readonly camera: THREE.PerspectiveCamera;
  readonly vehicleRig: VehicleRig;

  private container: HTMLElement;
  private regionId: RegionId;

  // Lighting & Sky
  private sunLight: THREE.DirectionalLight;
  private hemiLight: THREE.HemisphereLight;
  private skyMesh: THREE.Mesh;
  private skyUniforms: {
    uTopColor: { value: THREE.Color };
    uHorizonColor: { value: THREE.Color };
    uSunDir: { value: THREE.Vector3 };
    uSunColor: { value: THREE.Color };
  };
  private fog: THREE.Fog;

  // Multi-LOD endless streaming terrain meshes
  // LOD0: 96m x 96m @ 1.2m spacing (1:1 wheel physics match)
  // LOD1: 360m x 360m @ 4.0m spacing
  // LOD2: 1152m x 1152m @ 16.0m spacing (vast horizon)
  private innerTerrainMesh: THREE.Mesh;
  private innerTerrainGeo: THREE.PlaneGeometry;
  private midTerrainMesh: THREE.Mesh;
  private midTerrainGeo: THREE.PlaneGeometry;
  private farTerrainMesh: THREE.Mesh;
  private farTerrainGeo: THREE.PlaneGeometry;
  private terrainMat: THREE.MeshStandardMaterial;
  private midTerrainMat: THREE.MeshStandardMaterial;
  private farTerrainMat: THREE.MeshStandardMaterial;
  private terrainBumpTex: THREE.CanvasTexture;
  private lastInnerCellX = Number.NaN;
  private lastInnerCellZ = Number.NaN;
  private lastMidCellX = Number.NaN;
  private lastMidCellZ = Number.NaN;
  private lastFarCellX = Number.NaN;
  private lastFarCellZ = Number.NaN;
  private readonly innerSize = 96;
  private readonly innerSegs = 80;
  private readonly innerSnap = 2.4;
  private readonly midSize = 360;
  private readonly midSegs = 90;
  private readonly midSnap = 8.0;
  private readonly farSize = 1152;
  private readonly farSegs = 72;
  private readonly farSnap = 32.0;

  // Tire tracks ring buffer
  private readonly maxTracks = 360;
  private trackInstanced: THREE.InstancedMesh;
  private trackTex: THREE.CanvasTexture;
  private trackCursor = 0;
  private lastTrackX = [Number.NaN, Number.NaN, Number.NaN, Number.NaN];
  private lastTrackZ = [Number.NaN, Number.NaN, Number.NaN, Number.NaN];
  private trackBasisMat = new THREE.Matrix4();
  private trackFwd = new THREE.Vector3();
  private trackRight = new THREE.Vector3();

  // Instanced desert obstacles (rocks + nebka bushes)
  private rockInstanced: THREE.InstancedMesh;
  private bushInstanced: THREE.InstancedMesh;
  private lastObstacleCellX = Number.NaN;
  private lastObstacleCellZ = Number.NaN;

  // POI 3D landmark group & async GLB prop cache
  private poiRoot: THREE.Group;
  private poiVisualMap = new Map<string, PoiVisual>();
  private lastPoiCellX = Number.NaN;
  private lastPoiCellZ = Number.NaN;
  private readonly poiStreamCellSize = 90;
  private readonly poiStreamRadius = 620;
  private gltfLoader = new GLTFLoader();
  private propModelCache = new Map<string, Promise<THREE.Group | null>>();
  private isDisposed = false;

  // Pooled zero-GC dust particle system
  private readonly maxParticles = 160;
  private particles: DustParticle[] = [];
  private particleCursor = 0;
  private particleGeo: THREE.BufferGeometry;
  private particlePositions: Float32Array;
  private particleColors: Float32Array;
  private particlePoints: THREE.Points;
  private particleTex: THREE.CanvasTexture;

  // Camera damping state
  private camPos = new THREE.Vector3(6, 4.5, 9);
  private camLook = new THREE.Vector3(0, 1.2, 0);
  private lastCameraMode: CameraMode = 'chase';
  private lastPhase: GamePhase = 'title';
  private titleOrbitAngle = 0.55;
  private animClockSec = 0;

  // Dynamic quality scaling (mobile protection)
  private frameTimeAvg = 16.6;
  private qualityReduced = false;

  constructor(container: HTMLElement, initialRegion: RegionId, initialPaint: PaintFinishId) {
    this.container = container;
    this.regionId = initialRegion;
    this.isSoftwareGl = detectSoftwareWebGL();

    const width = Math.max(1, container.clientWidth);
    const height = Math.max(1, container.clientHeight);

    this.renderer = new THREE.WebGLRenderer({
      antialias: !this.isSoftwareGl,
      powerPreference: 'high-performance',
    });
    this.renderer.outputColorSpace = THREE.SRGBColorSpace;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.08;
    this.renderer.setPixelRatio(this.isSoftwareGl ? 1 : Math.min(window.devicePixelRatio, 2));
    this.renderer.setSize(width, height);
    this.renderer.shadowMap.enabled = !this.isSoftwareGl;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.renderer.domElement.style.display = 'block';
    this.renderer.domElement.style.width = '100%';
    this.renderer.domElement.style.height = '100%';
    this.renderer.domElement.setAttribute('data-testid', 'kavir-canvas');
    container.appendChild(this.renderer.domElement);

    this.scene = new THREE.Scene();

    // Studio environment map via RoomEnvironment (same intensities on GPU & software GL)
    const pmrem = new THREE.PMREMGenerator(this.renderer);
    this.scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
    pmrem.dispose();

    this.fog = new THREE.Fog(0xe6c39c, 42, 168);
    this.scene.fog = this.fog;

    this.camera = new THREE.PerspectiveCamera(60, width / height, 0.25, 950);

    // Warm/cool balanced outdoor lighting rig (calibrated for rich desert relief without blow-out)
    this.hemiLight = new THREE.HemisphereLight(0x88bae3, 0x7c4e2a, 0.68);
    this.scene.add(this.hemiLight);

    this.sunLight = new THREE.DirectionalLight(0xffddb0, 1.85);
    this.sunLight.position.set(55, 28, 22);
    if (!this.isSoftwareGl) {
      this.sunLight.castShadow = true;
      this.sunLight.shadow.mapSize.set(1024, 1024);
      this.sunLight.shadow.camera.near = 5;
      this.sunLight.shadow.camera.far = 140;
      const d = 26;
      this.sunLight.shadow.camera.left = -d;
      this.sunLight.shadow.camera.right = d;
      this.sunLight.shadow.camera.top = d;
      this.sunLight.shadow.camera.bottom = -d;
      this.sunLight.shadow.bias = -0.0005;
      this.sunLight.shadow.normalBias = 0.02;
    }
    this.scene.add(this.sunLight);
    this.scene.add(this.sunLight.target);

    // Procedural Gradient Sky Dome with Sun Disc (properly tone-mapped & sRGB encoded!)
    this.skyUniforms = {
      uTopColor: { value: new THREE.Color(0x2f6ba8) },
      uHorizonColor: { value: new THREE.Color(0xe6be91) },
      uSunDir: { value: new THREE.Vector3(0.65, 0.34, -0.55).normalize() },
      uSunColor: { value: new THREE.Color(0xfff0c8) },
    };
    const skyGeo = new THREE.SphereGeometry(750, 24, 16);
    const skyMat = new THREE.ShaderMaterial({
      side: THREE.BackSide,
      depthWrite: false,
      fog: false,
      uniforms: this.skyUniforms,
      vertexShader: `
        varying vec3 vWorldDir;
        void main() {
          vec4 wp = modelMatrix * vec4(position, 1.0);
          vWorldDir = normalize(position);
          gl_Position = projectionMatrix * viewMatrix * wp;
        }
      `,
      fragmentShader: `
        uniform vec3 uTopColor;
        uniform vec3 uHorizonColor;
        uniform vec3 uSunDir;
        uniform vec3 uSunColor;
        varying vec3 vWorldDir;
        void main() {
          vec3 dir = normalize(vWorldDir);
          float h = clamp(dir.y, 0.0, 1.0);
          vec3 col = mix(uHorizonColor, uTopColor, pow(h, 0.58));
          float sunDot = max(dot(dir, normalize(uSunDir)), 0.0);
          col += uSunColor * pow(sunDot, 260.0) * 1.5;
          col += uSunColor * pow(sunDot, 14.0) * 0.24;
          gl_FragColor = vec4(col, 1.0);
          #include <tonemapping_fragment>
          #include <colorspace_fragment>
        }
      `,
    });
    this.skyMesh = new THREE.Mesh(skyGeo, skyMat);
    this.scene.add(this.skyMesh);

    // Multi-LOD streaming terrain meshes with linear vertex colors & world-locked sand grain bump map
    this.terrainBumpTex = createSandBumpTexture();
    this.terrainBumpTex.anisotropy = Math.min(8, this.renderer.capabilities.getMaxAnisotropy());

    const makeTerrainGeo = (size: number, segs: number): THREE.PlaneGeometry => {
      const geo = new THREE.PlaneGeometry(size, size, segs, segs);
      geo.rotateX(-Math.PI / 2);
      const count = geo.attributes.position.count;
      geo.setAttribute('color', new THREE.BufferAttribute(new Float32Array(count * 3), 3));
      return geo;
    };

    this.innerTerrainGeo = makeTerrainGeo(this.innerSize, this.innerSegs);
    this.midTerrainGeo = makeTerrainGeo(this.midSize, this.midSegs);
    this.farTerrainGeo = makeTerrainGeo(this.farSize, this.farSegs);

    this.terrainMat = new THREE.MeshStandardMaterial({
      vertexColors: true,
      roughness: 0.94,
      metalness: 0.0,
      envMapIntensity: 0.22,
      bumpMap: this.terrainBumpTex,
      bumpScale: 0.34,
    });
    this.midTerrainMat = this.terrainMat.clone();
    this.midTerrainMat.polygonOffset = true;
    this.midTerrainMat.polygonOffsetFactor = 2;
    this.midTerrainMat.polygonOffsetUnits = 2;

    this.farTerrainMat = this.terrainMat.clone();
    this.farTerrainMat.bumpMap = null;
    this.farTerrainMat.polygonOffset = true;
    this.farTerrainMat.polygonOffsetFactor = 4;
    this.farTerrainMat.polygonOffsetUnits = 4;

    this.innerTerrainMesh = new THREE.Mesh(this.innerTerrainGeo, this.terrainMat);
    this.innerTerrainMesh.receiveShadow = true;
    this.scene.add(this.innerTerrainMesh);

    this.midTerrainMesh = new THREE.Mesh(this.midTerrainGeo, this.midTerrainMat);
    this.midTerrainMesh.receiveShadow = true;
    this.scene.add(this.midTerrainMesh);

    this.farTerrainMesh = new THREE.Mesh(this.farTerrainGeo, this.farTerrainMat);
    this.farTerrainMesh.receiveShadow = false;
    this.scene.add(this.farTerrainMesh);

    // Subtle tire track decals behind wheels
    this.trackTex = createTireTrackTexture();
    const trackGeo = new THREE.PlaneGeometry(0.44, 0.96);
    trackGeo.rotateX(-Math.PI / 2);
    const trackMat = new THREE.MeshBasicMaterial({
      map: this.trackTex,
      color: 0x3f2917,
      transparent: true,
      opacity: 0.32,
      depthWrite: false,
      polygonOffset: true,
      polygonOffsetFactor: -2,
      polygonOffsetUnits: -2,
    });
    this.trackInstanced = new THREE.InstancedMesh(trackGeo, trackMat, this.maxTracks);
    this.trackInstanced.frustumCulled = false;
    this.trackInstanced.renderOrder = 1;
    this.scene.add(this.trackInstanced);

    // Instanced desert rocks & nebka bushes
    const rockGeo = new THREE.DodecahedronGeometry(1.15, 0);
    // Slightly flatten rock base for natural desert boulder silhouette
    rockGeo.scale(1.18, 0.72, 1.05);
    rockGeo.translate(0, 0.55, 0);
    const rockMat = new THREE.MeshStandardMaterial({
      color: 0xffffff,
      roughness: 0.9,
      metalness: 0.04,
      flatShading: true,
    });
    this.rockInstanced = new THREE.InstancedMesh(rockGeo, rockMat, 140);
    this.rockInstanced.castShadow = !this.isSoftwareGl;
    this.rockInstanced.receiveShadow = true;
    this.rockInstanced.frustumCulled = false;
    this.scene.add(this.rockInstanced);

    const bushGeo = new THREE.ConeGeometry(0.9, 1.35, 7);
    bushGeo.translate(0, 0.55, 0);
    const bushMat = new THREE.MeshStandardMaterial({
      color: 0xffffff,
      roughness: 0.92,
      metalness: 0.0,
      flatShading: true,
    });
    this.bushInstanced = new THREE.InstancedMesh(bushGeo, bushMat, 140);
    this.bushInstanced.frustumCulled = false;
    this.scene.add(this.bushInstanced);

    // Asynchronously upgrade instanced rocks & bushes with Blender GLB meshes
    this.upgradeInstancedProp('/assets/models/rock_boulder.glb', this.rockInstanced);
    this.upgradeInstancedProp('/assets/models/nebka_bush.glb', this.bushInstanced);

    // Vehicle rig
    this.vehicleRig = createLandCruiserRig(initialPaint, !this.isSoftwareGl);
    this.scene.add(this.vehicleRig.root);
    this.scene.add(this.vehicleRig.contactShadow);

    // POI landmark root
    this.poiRoot = new THREE.Group();
    this.scene.add(this.poiRoot);

    // Pooled dust particles
    this.particleTex = createSoftParticleTexture();
    this.particlePositions = new Float32Array(this.maxParticles * 3);
    this.particleColors = new Float32Array(this.maxParticles * 3);
    for (let i = 0; i < this.maxParticles; i++) {
      this.particles.push({
        x: 0,
        y: -999,
        z: 0,
        vx: 0,
        vy: 0,
        vz: 0,
        life: 0,
        maxLife: 1,
        r: 0.85,
        g: 0.72,
        b: 0.5,
      });
      this.particlePositions[i * 3 + 1] = -999;
    }
    this.particleGeo = new THREE.BufferGeometry();
    this.particleGeo.setAttribute('position', new THREE.BufferAttribute(this.particlePositions, 3));
    this.particleGeo.setAttribute('color', new THREE.BufferAttribute(this.particleColors, 3));
    const pMat = new THREE.PointsMaterial({
      size: 2.3,
      map: this.particleTex,
      vertexColors: true,
      transparent: true,
      opacity: 0.62,
      depthWrite: false,
      sizeAttenuation: true,
    });
    this.particlePoints = new THREE.Points(this.particleGeo, pMat);
    this.particlePoints.frustumCulled = false;
    this.scene.add(this.particlePoints);

    // Initial world population
    this.setRegion(initialRegion);

    if (!this.isSoftwareGl) {
      this.renderer.compile(this.scene, this.camera);
    }
  }

  setRegion(regionId: RegionId): void {
    this.regionId = regionId;
    this.lastInnerCellX = Number.NaN;
    this.lastInnerCellZ = Number.NaN;
    this.lastMidCellX = Number.NaN;
    this.lastMidCellZ = Number.NaN;
    this.lastFarCellX = Number.NaN;
    this.lastFarCellZ = Number.NaN;
    this.lastObstacleCellX = Number.NaN;
    this.lastObstacleCellZ = Number.NaN;
    this.lastPoiCellX = Number.NaN;
    this.lastPoiCellZ = Number.NaN;
    this.resetTireTracks();
    this.clearPois();
    this.updateTerrainAround(0, 0);
    this.updateObstaclesAround(0, 0);
    this.updatePoisAround(0, 0);
  }

  private resetTireTracks(): void {
    this.trackCursor = 0;
    this.lastTrackX.fill(Number.NaN);
    this.lastTrackZ.fill(Number.NaN);
    _dummy.position.set(0, -999, 0);
    _dummy.scale.setScalar(0.001);
    _dummy.updateMatrix();
    for (let i = 0; i < this.maxTracks; i++) {
      this.trackInstanced.setMatrixAt(i, _dummy.matrix);
    }
    this.trackInstanced.instanceMatrix.needsUpdate = true;
  }

  setPaintFinish(finish: PaintFinishId): void {
    this.vehicleRig.setPaintFinish(finish);
  }

  resize(): void {
    const width = Math.max(1, this.container.clientWidth);
    const height = Math.max(1, this.container.clientHeight);
    this.camera.aspect = width / height;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(width, height);
  }

  private loadPropModel(url: string): Promise<THREE.Group | null> {
    const cached = this.propModelCache.get(url);
    if (cached) return cached;
    const promise = new Promise<THREE.Group | null>((resolve) => {
      this.gltfLoader.load(
        url,
        (gltf) => {
          if (this.isDisposed) {
            resolve(null);
            return;
          }
          gltf.scene.traverse((obj) => {
            if ((obj as THREE.Mesh).isMesh) {
              const m = obj as THREE.Mesh;
              m.castShadow = !this.isSoftwareGl;
              m.receiveShadow = true;
            }
          });
          resolve(gltf.scene);
        },
        undefined,
        () => resolve(null),
      );
    });
    this.propModelCache.set(url, promise);
    return promise;
  }

  private upgradeInstancedProp(url: string, target: THREE.InstancedMesh): void {
    void this.loadPropModel(url).then((group) => {
      if (!group || this.isDisposed) return;
      let firstMesh: THREE.Mesh | null = null;
      group.traverse((obj) => {
        if (!firstMesh && (obj as THREE.Mesh).isMesh) {
          firstMesh = obj as THREE.Mesh;
        }
      });
      if (!firstMesh) return;
      const mesh = firstMesh as THREE.Mesh;
      const oldGeo = target.geometry;
      target.geometry = mesh.geometry;
      oldGeo.dispose();
    });
  }

  private attachPoiGlb(
    url: string,
    pv: PoiVisual,
    fallbackGroup: THREE.Group,
    onAttached?: (cloned: THREE.Group) => void,
  ): void {
    void this.loadPropModel(url).then((template) => {
      if (!template || this.isDisposed || !pv.group.parent) return;
      const cloned = template.clone(true);
      onAttached?.(cloned);
      pv.group.add(cloned);
      fallbackGroup.visible = false;
    });
  }

  private disposePoiVisual(pv: PoiVisual): void {
    this.poiRoot.remove(pv.group);
    pv.group.traverse((obj) => {
      if ((obj as THREE.Mesh).isMesh) {
        const m = obj as THREE.Mesh;
        m.geometry?.dispose();
        if (Array.isArray(m.material)) m.material.forEach((mm) => mm.dispose());
        else m.material?.dispose();
      }
    });
  }

  private clearPois(): void {
    for (const pv of this.poiVisualMap.values()) {
      this.disposePoiVisual(pv);
    }
    this.poiVisualMap.clear();
  }

  private updatePoisAround(vx: number, vz: number): void {
    const cx = Math.round(vx / this.poiStreamCellSize) * this.poiStreamCellSize;
    const cz = Math.round(vz / this.poiStreamCellSize) * this.poiStreamCellSize;
    if (cx === this.lastPoiCellX && cz === this.lastPoiCellZ) return;
    this.lastPoiCellX = cx;
    this.lastPoiCellZ = cz;

    const nearby = getPoisInRadius(cx, cz, this.poiStreamRadius, this.regionId);
    const activeIds = new Set<string>();
    for (const poi of nearby) {
      if (poi.type !== 'hazard') {
        activeIds.add(poi.id);
      }
    }

    for (const [id, pv] of this.poiVisualMap.entries()) {
      if (!activeIds.has(id)) {
        this.disposePoiVisual(pv);
        this.poiVisualMap.delete(id);
      }
    }

    for (const poi of nearby) {
      if (poi.type === 'hazard' || this.poiVisualMap.has(poi.id)) continue;
      this.createPoiVisual(poi);
    }
  }

  private createPoiVisual(poi: PoiDef): void {
    const g = new THREE.Group();
    const gy = getPoiElevation(poi, this.regionId);
    g.position.set(poi.x, gy, poi.z);

      const fallbackGroup = new THREE.Group();
      g.add(fallbackGroup);

      let animatedPart: THREE.Object3D | undefined;
      let beacon: THREE.Mesh | undefined;
      let glbUrl: string | null = null;
      let onGlbAttached: ((cloned: THREE.Group) => void) | undefined;

      if (poi.type === 'camp' || poi.type === 'destination') {
        const isDest = poi.type === 'destination';
        glbUrl = isDest ? '/assets/models/victory_arch.glb' : '/assets/models/camp_tent.glb';
        const tentColor = isDest ? 0xb84a1e : 0xdcc2a3;
        const tentMat = new THREE.MeshStandardMaterial({ color: tentColor, roughness: 0.88 });
        const poleMat = new THREE.MeshStandardMaterial({ color: 0x3b332d, roughness: 0.55, metalness: 0.55 });
        const tealMat = new THREE.MeshStandardMaterial({ color: 0x16a39c, roughness: 0.4, metalness: 0.2 });
        const accentMat = new THREE.MeshStandardMaterial({
          color: isDest ? 0x1f7975 : 0xb84a1e,
          emissive: isDest ? 0x0f4d4a : 0x4a1a08,
          emissiveIntensity: 0.4,
          roughness: 0.45,
        });

        if (isDest) {
          // Tall Destination Victory Archway with beacon
          const pillarGeo = new THREE.CylinderGeometry(0.24, 0.34, 9.5, 8);
          const pL = new THREE.Mesh(pillarGeo, poleMat);
          pL.position.set(-5.2, 4.75, -6);
          const pR = new THREE.Mesh(pillarGeo, poleMat);
          pR.position.set(5.2, 4.75, -6);
          const banner = new THREE.Mesh(new THREE.BoxGeometry(11.0, 1.4, 0.35), accentMat);
          banner.position.set(0, 8.8, -6);
          fallbackGroup.add(pL, pR, banner);

          const beamMat = new THREE.MeshBasicMaterial({
            color: 0xff8c5a,
            transparent: true,
            opacity: 0.34,
            depthWrite: false,
          });
          beacon = new THREE.Mesh(new THREE.CylinderGeometry(0.55, 1.6, 55, 12, 1, true), beamMat);
          beacon.position.y = 27.5;
          g.add(beacon);
        } else {
          // Grounded Side-Staged Expedition Start Camp (keeps forward desert vista 100% open!)
          const flagPole = new THREE.Mesh(new THREE.CylinderGeometry(0.08, 0.12, 7.2, 8), poleMat);
          flagPole.position.set(-7.5, 3.6, -5.5);
          const flag = new THREE.Mesh(new THREE.BoxGeometry(2.4, 0.95, 0.08), accentMat);
          flag.position.set(-6.3, 6.4, -5.5);
          // Trailhead direction signpost on left side of trail
          const signPost = new THREE.Mesh(new THREE.CylinderGeometry(0.08, 0.1, 2.5, 6), poleMat);
          signPost.position.set(-4.6, 1.25, -8.5);
          const signBoard = new THREE.Mesh(new THREE.BoxGeometry(1.8, 0.45, 0.12), tealMat);
          signBoard.position.set(-4.1, 2.15, -8.5);
          signBoard.rotation.y = 0.25;
          fallbackGroup.add(flagPole, flag, signPost, signBoard);
        }

        // Desert expedition canvas tent + supply crates + spare teal jerrycan
        const tent = new THREE.Mesh(new THREE.ConeGeometry(3.2, 2.6, 4), tentMat);
        tent.position.set(-9.5, 1.3, -2.5);
        tent.rotation.y = Math.PI / 4;
        const crateMat = new THREE.MeshStandardMaterial({ color: 0x6e4e31, roughness: 0.9 });
        const crate = new THREE.Mesh(new THREE.BoxGeometry(1.5, 0.9, 1.1), crateMat);
        crate.position.set(-6.8, 0.45, -1.0);
        const spareCan = new THREE.Mesh(new THREE.BoxGeometry(0.55, 0.9, 0.32), tealMat);
        spareCan.position.set(-6.5, 1.35, -1.0);
        fallbackGroup.add(tent, crate, spareCan);
      } else if (poi.type === 'fuel') {
        glbUrl = '/assets/models/fuel_cache.glb';
        // Oasis-Teal Jerrycan Cluster + rotating diamond marker (directly matches attached copy!)
        const tealMat = new THREE.MeshStandardMaterial({
          color: 0x16a39c,
          emissive: 0x0b5955,
          emissiveIntensity: 0.65,
          roughness: 0.35,
          metalness: 0.25,
        });
        const capMat = new THREE.MeshStandardMaterial({ color: 0xf7e3c6, roughness: 0.5 });

        const cluster = new THREE.Group();
        const positions: [number, number, number][] = [
          [0, 0.55, 0],
          [0.95, 0.55, 0.35],
          [-0.85, 0.55, 0.45],
        ];
        for (const [cx, cy, cz] of positions) {
          const can = new THREE.Mesh(new THREE.BoxGeometry(0.66, 1.08, 0.38), tealMat);
          can.position.set(cx, cy, cz);
          const cap = new THREE.Mesh(new THREE.CylinderGeometry(0.08, 0.08, 0.16, 8), capMat);
          cap.position.set(cx + 0.14, cy + 0.6, cz);
          cluster.add(can, cap);
        }
        fallbackGroup.add(cluster);

        // Tall oasis-teal beacon spire so player can visually spot fuel caches across dunes
        const marker = new THREE.Mesh(new THREE.OctahedronGeometry(0.95, 0), tealMat);
        marker.position.y = 4.2;
        fallbackGroup.add(marker);
        animatedPart = marker;

        const beamMat = new THREE.MeshBasicMaterial({
          color: 0x45d4cb,
          transparent: true,
          opacity: 0.28,
          depthWrite: false,
        });
        beacon = new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.5, 28, 8, 1, true), beamMat);
        beacon.position.y = 14;
        g.add(beacon);
      } else if (poi.type === 'oasis') {
        // Turquoise water spring + desert palms
        const waterMat = new THREE.MeshStandardMaterial({
          color: 0x178580,
          emissive: 0x0a3836,
          emissiveIntensity: 0.35,
          roughness: 0.12,
          metalness: 0.25,
        });
        const pool = new THREE.Mesh(new THREE.CircleGeometry(7.2, 20), waterMat);
        pool.rotation.x = -Math.PI / 2;
        pool.position.y = 0.08;
        g.add(pool);

        const trunkMat = new THREE.MeshStandardMaterial({ color: 0x6b4c32, roughness: 0.92 });
        const leafMat = new THREE.MeshStandardMaterial({ color: 0x3b6939, roughness: 0.78 });
        const palmOffsets = [[-6.5, -3.5, 6.2], [6.2, -4.8, 5.4], [-4.8, 5.6, 5.0]] as const;
        for (const [px, pz, h] of palmOffsets) {
          const py = getTerrainHeight(poi.x + px, poi.z + pz, this.regionId) - gy;
          const trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.34, h, 7), trunkMat);
          trunk.position.set(px, py + h * 0.5, pz);
          fallbackGroup.add(trunk);
          for (let f = 0; f < 5; f++) {
            const frond = new THREE.Mesh(new THREE.ConeGeometry(0.9, 2.8, 5), leafMat);
            const ang = (f / 5) * Math.PI * 2;
            frond.position.set(px + Math.cos(ang) * 1.1, py + h + 0.1, pz + Math.sin(ang) * 1.1);
            frond.rotation.z = -Math.cos(ang) * 1.05;
            frond.rotation.x = Math.sin(ang) * 1.05;
            fallbackGroup.add(frond);
          }
        }

        void this.loadPropModel('/assets/models/oasis_palm.glb').then((palmTemplate) => {
          if (!palmTemplate || this.isDisposed || !g.parent) return;
          for (let idx = 0; idx < palmOffsets.length; idx++) {
            const [px, pz] = palmOffsets[idx];
            const py = getTerrainHeight(poi.x + px, poi.z + pz, this.regionId) - gy;
            const palm = palmTemplate.clone(true);
            palm.position.set(px, py - 0.08, pz);
            palm.rotation.y = idx * 2.1;
            g.add(palm);
          }
          fallbackGroup.visible = false;
        });
      } else if (poi.type === 'viewpoint' || poi.type === 'landmark') {
        if (poi.isProcedural && poi.type === 'landmark') {
          let h = 0;
          for (let c = 0; c < poi.id.length; c++) {
            h = (h * 31 + poi.id.charCodeAt(c)) | 0;
          }
          const pick = Math.abs(h) % 3;
          glbUrl =
            pick === 0
              ? '/assets/models/caravanserai_ruin.glb'
              : pick === 1
                ? '/assets/models/abandoned_wreck.glb'
                : '/assets/models/cairn_landmark.glb';
        } else {
          glbUrl = '/assets/models/cairn_landmark.glb';
        }
        // Tall Desert Stone Cairn & Survey Mast (Ochre / Terracotta)
        const stoneMat = new THREE.MeshStandardMaterial({ color: 0x8f5d3c, roughness: 0.9, flatShading: true });
        const mastMat = new THREE.MeshStandardMaterial({
          color: 0xe5c187,
          emissive: 0x755a2a,
          emissiveIntensity: 0.45,
          roughness: 0.4,
          metalness: 0.5,
        });
        const base = new THREE.Mesh(new THREE.CylinderGeometry(1.4, 2.4, 2.6, 7), stoneMat);
        base.position.y = 1.3;
        const mast = new THREE.Mesh(new THREE.CylinderGeometry(0.12, 0.18, 9.5, 8), mastMat);
        mast.position.y = 6.2;
        const topPrism = new THREE.Mesh(new THREE.OctahedronGeometry(1.0, 0), mastMat);
        topPrism.position.y = 11.4;
        fallbackGroup.add(base, mast, topPrism);
        animatedPart = topPrism;
      }

      const pv: PoiVisual = {
        poi,
        group: g,
        animatedPart,
        animatedBaseY: animatedPart ? animatedPart.position.y : undefined,
        beacon,
      };

      if (glbUrl === '/assets/models/fuel_cache.glb' || glbUrl === '/assets/models/cairn_landmark.glb') {
        onGlbAttached = (cloned) => {
          const marker = cloned.getObjectByName('Animated_Marker');
          if (marker) {
            pv.animatedPart = marker;
            pv.animatedBaseY = marker.position.y;
          }
        };
      }

      if (glbUrl) {
        this.attachPoiGlb(glbUrl, pv, fallbackGroup, onGlbAttached);
      }

      this.poiRoot.add(g);
      this.poiVisualMap.set(poi.id, pv);
  }

  private populateTerrainMesh(
    mesh: THREE.Mesh,
    geo: THREE.PlaneGeometry,
    cx: number,
    cz: number,
    halfExtent: number,
    skirtDrop: number,
    sampleStep: number,
    depressCenterX?: number,
    depressCenterZ?: number,
    depressHalfExtent?: number,
    depressDrop = 0,
  ): void {
    mesh.position.set(cx, 0, cz);
    const pos = geo.attributes.position as THREE.BufferAttribute;
    const col = geo.attributes.color as THREE.BufferAttribute;
    const uv = geo.attributes.uv as THREE.BufferAttribute;

    for (let i = 0; i < pos.count; i++) {
      const lx = pos.getX(i);
      const lz = pos.getZ(i);
      const wx = cx + lx;
      const wz = cz + lz;
      const info = getTerrainSlopeAndNormal(wx, wz, this.regionId, sampleStep);
      pos.setY(i, info.height);

      // Lock sand ripple bump map to world coordinates so LOD snaps never swim textures
      uv.setXY(i, wx / 6.4, wz / 6.4);

      const surf = getSurfaceType(wx, wz, info.height, info.slope, this.regionId);
      const [r, g, b] = getTerrainColorRGB(wx, wz, info.height, info.slope, surf, this.regionId);
      // CRITICAL: Convert sRGB palette colors to linear space for Three.js PBR vertexColors!
      _color.setRGB(r, g, b).convertSRGBToLinear();
      col.setXYZ(i, _color.r, _color.g, _color.b);
    }

    geo.computeVertexNormals();

    // Apply downward perimeter skirt and inner-hole depression AFTER computing normals
    // so edge shading stays smooth while seams and z-fighting are completely eliminated.
    const edgeThreshold = halfExtent - 0.05;
    for (let i = 0; i < pos.count; i++) {
      const lx = pos.getX(i);
      const lz = pos.getZ(i);
      let yOffset = 0;

      if (Math.abs(lx) >= edgeThreshold || Math.abs(lz) >= edgeThreshold) {
        yOffset -= skirtDrop;
      } else if (
        depressCenterX !== undefined &&
        depressCenterZ !== undefined &&
        depressHalfExtent !== undefined
      ) {
        const dx = Math.abs(cx + lx - depressCenterX);
        const dz = Math.abs(cz + lz - depressCenterZ);
        if (dx < depressHalfExtent && dz < depressHalfExtent) {
          yOffset -= depressDrop;
        }
      }

      if (yOffset !== 0) {
        pos.setY(i, pos.getY(i) + yOffset);
      }
    }

    pos.needsUpdate = true;
    col.needsUpdate = true;
    uv.needsUpdate = true;
  }

  private updateTerrainAround(vx: number, vz: number): void {
    const icx = Math.round(vx / this.innerSnap) * this.innerSnap;
    const icz = Math.round(vz / this.innerSnap) * this.innerSnap;
    const mcx = Math.round(vx / this.midSnap) * this.midSnap;
    const mcz = Math.round(vz / this.midSnap) * this.midSnap;
    const fcx = Math.round(vx / this.farSnap) * this.farSnap;
    const fcz = Math.round(vz / this.farSnap) * this.farSnap;

    const innerMoved = icx !== this.lastInnerCellX || icz !== this.lastInnerCellZ;
    const midMoved = mcx !== this.lastMidCellX || mcz !== this.lastMidCellZ;
    const farMoved = fcx !== this.lastFarCellX || fcz !== this.lastFarCellZ;

    if (innerMoved) {
      this.lastInnerCellX = icx;
      this.lastInnerCellZ = icz;
      this.populateTerrainMesh(
        this.innerTerrainMesh,
        this.innerTerrainGeo,
        icx,
        icz,
        this.innerSize * 0.5,
        0.5,
        1.2,
      );
    }

    if (midMoved) {
      this.lastMidCellX = mcx;
      this.lastMidCellZ = mcz;
      this.populateTerrainMesh(
        this.midTerrainMesh,
        this.midTerrainGeo,
        mcx,
        mcz,
        this.midSize * 0.5,
        1.6,
        2.5,
        icx,
        icz,
        this.innerSize * 0.5 - 3.5,
        0.55,
      );
    }

    if (farMoved) {
      this.lastFarCellX = fcx;
      this.lastFarCellZ = fcz;
      this.populateTerrainMesh(
        this.farTerrainMesh,
        this.farTerrainGeo,
        fcx,
        fcz,
        this.farSize * 0.5,
        0,
        8.0,
        mcx,
        mcz,
        this.midSize * 0.5 - 12.0,
        1.8,
      );
    }
  }

  private updateTireTracks(state: VehicleSimState): void {
    const sinH = Math.sin(state.heading);
    const cosH = Math.cos(state.heading);
    let dirty = false;

    for (let i = 0; i < 4; i++) {
      const w = state.wheels[i];
      if (!w.grounded) {
        this.lastTrackX[i] = Number.NaN;
        this.lastTrackZ[i] = Number.NaN;
        continue;
      }

      const off = WHEEL_OFFSETS[i];
      const wx = state.x + cosH * off.lx + sinH * off.lz;
      const wz = state.z - sinH * off.lx + cosH * off.lz;

      if (Number.isNaN(this.lastTrackX[i])) {
        this.lastTrackX[i] = wx;
        this.lastTrackZ[i] = wz;
        continue;
      }

      const dist = Math.hypot(wx - this.lastTrackX[i], wz - this.lastTrackZ[i]);
      if (dist < 0.78) continue;

      this.lastTrackX[i] = wx;
      this.lastTrackZ[i] = wz;

      const info = getTerrainSlopeAndNormal(wx, wz, this.regionId, 0.8);
      _vecB.set(info.nx, info.ny, info.nz);
      const yaw = state.heading + w.steerAngle;
      this.trackFwd.set(-Math.sin(yaw), 0, -Math.cos(yaw));
      const dot = this.trackFwd.dot(_vecB);
      this.trackFwd.addScaledVector(_vecB, -dot).normalize();
      this.trackRight.crossVectors(this.trackFwd, _vecB).normalize();

      // Basis columns: +X = right, +Y = normal, +Z = -fwd
      _vecA.copy(this.trackFwd).negate();
      this.trackBasisMat.makeBasis(this.trackRight, _vecB, _vecA);
      this.trackBasisMat.setPosition(wx, info.height + 0.035, wz);

      this.trackInstanced.setMatrixAt(this.trackCursor, this.trackBasisMat);
      this.trackCursor = (this.trackCursor + 1) % this.maxTracks;
      dirty = true;
    }

    if (dirty) {
      this.trackInstanced.instanceMatrix.needsUpdate = true;
    }
  }

  private updateObstaclesAround(vx: number, vz: number): void {
    const cx0 = Math.floor(vx / OBSTACLE_CELL_SIZE);
    const cz0 = Math.floor(vz / OBSTACLE_CELL_SIZE);
    if (cx0 === this.lastObstacleCellX && cz0 === this.lastObstacleCellZ) return;
    this.lastObstacleCellX = cx0;
    this.lastObstacleCellZ = cz0;

    let rockIdx = 0;
    let bushIdx = 0;
    const cellRadius = 6; // 240m x 240m around car
    const baseRockHex = this.regionId === 'kaluts' ? 0x9b593a : this.regionId === 'maranjab' ? 0xa39582 : 0x7c5a43;
    const baseBushHex = this.regionId === 'rig_jenn' ? 0x6f7044 : 0x4e663d;

    for (let dz = -cellRadius; dz <= cellRadius; dz++) {
      for (let dx = -cellRadius; dx <= cellRadius; dx++) {
        const obs = getCellObstacle(cx0 + dx, cz0 + dz, this.regionId);
        if (!obs) continue;

        _dummy.position.set(obs.x, obs.y - 0.12, obs.z);
        _dummy.rotation.set(0, obs.rotY, 0);
        _dummy.scale.set(obs.scale, obs.scale * (0.85 + (obs.tint - 0.85) * 0.8), obs.scale);
        _dummy.updateMatrix();

        if (obs.kind === 'rock' && rockIdx < this.rockInstanced.count) {
          this.rockInstanced.setMatrixAt(rockIdx, _dummy.matrix);
          _color.setHex(baseRockHex).multiplyScalar(obs.tint);
          this.rockInstanced.setColorAt(rockIdx, _color);
          rockIdx++;
        } else if (obs.kind === 'bush' && bushIdx < this.bushInstanced.count) {
          this.bushInstanced.setMatrixAt(bushIdx, _dummy.matrix);
          _color.setHex(baseBushHex).multiplyScalar(obs.tint);
          this.bushInstanced.setColorAt(bushIdx, _color);
          bushIdx++;
        }
      }
    }

    // Hide unused instances below ground
    _dummy.position.set(0, -999, 0);
    _dummy.scale.setScalar(0.001);
    _dummy.updateMatrix();
    for (let i = rockIdx; i < this.rockInstanced.count; i++) {
      this.rockInstanced.setMatrixAt(i, _dummy.matrix);
    }
    for (let i = bushIdx; i < this.bushInstanced.count; i++) {
      this.bushInstanced.setMatrixAt(i, _dummy.matrix);
    }

    this.rockInstanced.instanceMatrix.needsUpdate = true;
    if (this.rockInstanced.instanceColor) this.rockInstanced.instanceColor.needsUpdate = true;
    this.bushInstanced.instanceMatrix.needsUpdate = true;
    if (this.bushInstanced.instanceColor) this.bushInstanced.instanceColor.needsUpdate = true;
  }

  private emitDust(x: number, y: number, z: number, vx: number, vy: number, vz: number, colorHex: number): void {
    const p = this.particles[this.particleCursor];
    this.particleCursor = (this.particleCursor + 1) % this.maxParticles;
    p.x = x;
    p.y = y;
    p.z = z;
    p.vx = vx;
    p.vy = vy;
    p.vz = vz;
    p.maxLife = 0.65 + Math.random() * 0.55;
    p.life = p.maxLife;
    p.r = ((colorHex >> 16) & 255) / 255;
    p.g = ((colorHex >> 8) & 255) / 255;
    p.b = (colorHex & 255) / 255;
  }

  private updateEnvironmentLighting(state: VehicleSimState): number {
    const region = getRegion(this.regionId);
    const tod = state.timeOfDay; // 0.25 sunrise, 0.5 noon, 0.75 sunset, 0.0/1.0 midnight
    const sunAngle = (tod - 0.25) * Math.PI * 2;
    const sunElev = Math.sin(sunAngle); // -1..1
    const sunAz = Math.cos(sunAngle);

    const nightFactor = Math.max(0, Math.min(1, (-sunElev + 0.12) / 0.42));
    const sunsetFactor = Math.max(0, 1 - Math.abs(sunElev - 0.14) * 3.8);

    // Sun direction & warm low-angle lighting (desert photography feel!)
    const clampedElev = Math.max(0.14, sunElev);
    this.skyUniforms.uSunDir.value.set(sunAz * 0.85, clampedElev, -0.55).normalize();

    this.sunLight.position.set(
      state.x + this.skyUniforms.uSunDir.value.x * 65,
      state.y + this.skyUniforms.uSunDir.value.y * 65,
      state.z + this.skyUniforms.uSunDir.value.z * 65,
    );
    this.sunLight.target.position.set(state.x, state.y, state.z);

    // Interpolate sky colors: Day -> Golden Sunset -> Deep Desert Night
    _skyTop.setHex(region.baseSkyTopHex);
    _skyHorizon.setHex(region.baseSkyHorizonHex);
    _sunColor.setHex(0xfff1cf);

    if (sunsetFactor > 0.01) {
      _skyTop.lerp(_color.setHex(0x523954), sunsetFactor * 0.55);
      _skyHorizon.lerp(_color.setHex(0xdc7d42), sunsetFactor * 0.72);
      _sunColor.lerp(_color.setHex(0xff9b54), sunsetFactor * 0.75);
    }
    if (nightFactor > 0.01) {
      _skyTop.lerp(_color.setHex(0x090f1d), nightFactor * 0.94);
      _skyHorizon.lerp(_color.setHex(0x161c2b), nightFactor * 0.92);
      _sunColor.lerp(_color.setHex(0x283652), nightFactor * 0.95);
    }

    // Sandstorm ochre haze override
    const storm = state.sandstormIntensity;
    if (storm > 0.01) {
      _skyTop.lerp(_color.setHex(0xb8854c), storm * 0.85);
      _skyHorizon.lerp(_color.setHex(0xc99657), storm * 0.92);
    }

    this.skyUniforms.uTopColor.value.copy(_skyTop);
    this.skyUniforms.uHorizonColor.value.copy(_skyHorizon);
    this.skyUniforms.uSunColor.value.copy(_sunColor);

    // Fog matches horizon seamlessly!
    _fogColor.copy(_skyHorizon);
    this.fog.color.copy(_fogColor);
    const baseFar = this.qualityReduced ? 125 : 168;
    const nightFar = baseFar * (1 - nightFactor * 0.42);
    this.fog.near = Math.max(8, 38 * (1 - storm * 0.75));
    this.fog.far = Math.max(36, nightFar * (1 - storm * 0.68));

    this.sunLight.color.copy(_sunColor);
    this.sunLight.intensity = Math.max(0.12, (1.9 - sunsetFactor * 0.35) * (1 - nightFactor * 0.9) * (1 - storm * 0.32));
    this.hemiLight.intensity = Math.max(0.14, 0.72 * (1 - nightFactor * 0.78));
    this.hemiLight.color.copy(_skyTop);
    // Dim studio IBL at night so desert floor genuinely darkens and headlights illuminate dunes
    this.scene.environmentIntensity = Math.max(0.14, 1.0 - nightFactor * 0.84);

    this.skyMesh.position.set(state.x, state.y - 2, state.z);
    return nightFactor;
  }

  private updateParticles(state: VehicleSimState, dt: number): void {
    const speed = Math.hypot(state.forwardSpeed, state.lateralSpeed);
    const surfDef = SURFACES[state.surface];

    // Emit sand/dust plumes directly from grounded rear tire contact patches
    if (speed > 2.0) {
      const sinH = Math.sin(state.heading);
      const cosH = Math.cos(state.heading);
      const rearIndices = [2, 3] as const;
      for (let k = 0; k < rearIndices.length; k++) {
        const w = state.wheels[rearIndices[k]];
        if (!w.grounded) continue;
        if (speed < 9 && Math.random() > 0.55) continue;
        const side = k === 0 ? -0.95 : 0.95;
        const wx = state.x + cosH * side + sinH * 1.42;
        const wz = state.z - sinH * side + cosH * 1.42;
        const wy = w.groundY + 0.1;
        this.emitDust(
          wx + (Math.random() - 0.5) * 0.25,
          wy,
          wz + (Math.random() - 0.5) * 0.25,
          sinH * (1.2 + speed * 0.18) + (Math.random() - 0.5) * 1.4,
          0.95 + Math.random() * 1.15 + speed * 0.06,
          cosH * (1.2 + speed * 0.18) + (Math.random() - 0.5) * 1.4,
          SURFACES[w.surface].dustHex,
        );
      }
    }

    // Impact burst
    if (state.lastImpactStrength > 0.15) {
      for (let k = 0; k < 14; k++) {
        const a = Math.random() * Math.PI * 2;
        const sp = 2 + Math.random() * 5;
        this.emitDust(
          state.x,
          state.y + 0.3,
          state.z,
          Math.cos(a) * sp,
          1.5 + Math.random() * 3.5,
          Math.sin(a) * sp,
          surfDef.dustHex,
        );
      }
    }

    // Sandstorm horizontal blowing dust
    if (state.sandstormIntensity > 0.15) {
      for (let k = 0; k < 2; k++) {
        this.emitDust(
          state.x + (Math.random() - 0.5) * 32,
          state.y + 0.5 + Math.random() * 6,
          state.z + (Math.random() - 0.5) * 32,
          14 * state.sandstormIntensity,
          0.3,
          -6 * state.sandstormIntensity,
          0xd4a462,
        );
      }
    }

    // Advance particles in-place
    for (let i = 0; i < this.maxParticles; i++) {
      const p = this.particles[i];
      if (p.life > 0) {
        p.life -= dt;
        p.x += p.vx * dt;
        p.y += p.vy * dt;
        p.z += p.vz * dt;
        p.vy -= 1.2 * dt;
        const fade = Math.max(0, p.life / p.maxLife);
        this.particlePositions[i * 3] = p.x;
        this.particlePositions[i * 3 + 1] = p.y;
        this.particlePositions[i * 3 + 2] = p.z;
        this.particleColors[i * 3] = p.r * (0.7 + 0.3 * fade);
        this.particleColors[i * 3 + 1] = p.g * (0.7 + 0.3 * fade);
        this.particleColors[i * 3 + 2] = p.b * (0.7 + 0.3 * fade);
      } else {
        this.particlePositions[i * 3 + 1] = -999;
      }
    }

    (this.particleGeo.attributes.position as THREE.BufferAttribute).needsUpdate = true;
    (this.particleGeo.attributes.color as THREE.BufferAttribute).needsUpdate = true;
  }

  private updateCamera(
    state: VehicleSimState,
    phase: GamePhase,
    cameraMode: CameraMode,
    dt: number,
  ): void {
    const damp = 1 - Math.exp(-7.5 * dt);

    if (phase === 'title') {
      // Live scenic orbital showcase framing the Land Cruiser on the left-center while keeping
      // the right side (RTL title lockup) over calm desert horizon negative space!
      this.titleOrbitAngle += dt * 0.14;
      const radius = 8.4;
      const orbitA = 0.72 + Math.sin(this.titleOrbitAngle) * 0.42;
      _vecA.set(
        state.x + Math.sin(orbitA) * radius,
        state.y + 2.75 + Math.sin(this.titleOrbitAngle * 0.7) * 0.4,
        state.z + Math.cos(orbitA) * radius,
      );
      // Offset look target slightly to the right in screen space so the vehicle sits on the left half
      // while the RTL title card occupies the right flank cleanly!
      _vecB.set(state.x + 1.9, state.y + 1.15, state.z - 0.8);
      this.camPos.lerp(_vecA, damp);
      this.camLook.lerp(_vecB, damp);
      this.camera.position.copy(this.camPos);
      this.camera.lookAt(this.camLook);
      this.camera.fov += (54 - this.camera.fov) * damp;
      this.camera.updateProjectionMatrix();
      return;
    }

    const sinH = Math.sin(state.heading);
    const cosH = Math.cos(state.heading);
    const fwdX = -sinH;
    const fwdZ = -cosH;
    const rightX = cosH;
    const rightZ = -sinH;

    let desiredFov = 60 + Math.min(12, state.speedKmh * 0.14);

    if (cameraMode === 'chase') {
      const dist = 8.2 + Math.min(1.4, state.speedKmh * 0.018);
      _vecA.set(state.x - fwdX * dist, state.y + 3.45, state.z - fwdZ * dist);
      _vecB.set(state.x + fwdX * 7.5, state.y + 1.25, state.z + fwdZ * 7.5);
    } else if (cameraMode === 'hood') {
      // Positioned cleanly ahead of roof rack/jerrycans looking over the hood bulge & bullbar
      desiredFov = 66 + Math.min(8, state.speedKmh * 0.1);
      _vecA.set(state.x + fwdX * 1.05, state.y + 1.48, state.z + fwdZ * 1.05);
      _vecB.set(state.x + fwdX * 18, state.y + 0.95 + state.pitch * 8, state.z + fwdZ * 18);
    } else if (cameraMode === 'overhead') {
      // Framed so the vehicle stays comfortably clear above the bottom 4x4 strip on mobile landscape
      desiredFov = 54;
      _vecA.set(state.x - fwdX * 8.5, state.y + 16.5, state.z - fwdZ * 8.5);
      _vecB.set(state.x + fwdX * 3.0, state.y + 0.5, state.z + fwdZ * 3.0);
    } else {
      // 'cabin' passenger-side cinematic fender/door view
      desiredFov = 64;
      _vecA.set(
        state.x + rightX * 1.45 - fwdX * 1.1,
        state.y + 1.72,
        state.z + rightZ * 1.45 - fwdZ * 1.1,
      );
      _vecB.set(state.x + fwdX * 15, state.y + 1.05, state.z + fwdZ * 15);
    }

    // Prevent camera from dipping underground on tall dune crests
    const camGround = getTerrainHeight(_vecA.x, _vecA.z, this.regionId);
    if (_vecA.y < camGround + 1.15) {
      _vecA.y = camGround + 1.15;
    }

    const snapped = cameraMode !== this.lastCameraMode || (this.lastPhase === 'title' && phase === 'playing');
    this.lastCameraMode = cameraMode;
    this.lastPhase = phase;

    if (snapped) {
      this.camPos.copy(_vecA);
      this.camLook.copy(_vecB);
    } else {
      const posDamp = cameraMode === 'hood' || cameraMode === 'cabin' ? 1 - Math.exp(-18 * dt) : damp;
      this.camPos.lerp(_vecA, posDamp);
      this.camLook.lerp(_vecB, posDamp);
    }

    // Decaying trauma*trauma camera shake on collisions / hard landings
    const shake = state.trauma * state.trauma;
    _vecC.set(0, 0, 0);
    if (shake > 0.002) {
      const t = this.animClockSec * 42;
      _vecC.set(
        Math.sin(t * 1.3) * shake * 0.45,
        Math.cos(t * 1.9) * shake * 0.32,
        Math.sin(t * 2.1) * shake * 0.28,
      );
    }

    this.camera.position.copy(this.camPos).add(_vecC);
    this.camera.lookAt(this.camLook);

    if (Math.abs(this.camera.fov - desiredFov) > 0.05) {
      this.camera.fov += (desiredFov - this.camera.fov) * damp;
      this.camera.updateProjectionMatrix();
    }
  }

  renderFrame(
    state: VehicleSimState,
    phase: GamePhase,
    cameraMode: CameraMode,
    braking: boolean,
    dt: number,
  ): void {
    this.animClockSec += dt;

    // Adaptive mobile quality guard if GPU FPS dips persistently below 35 FPS
    if (!this.isSoftwareGl && !this.qualityReduced) {
      this.frameTimeAvg = this.frameTimeAvg * 0.96 + dt * 1000 * 0.04;
      if (this.animClockSec > 6 && this.frameTimeAvg > 30) {
        this.qualityReduced = true;
        this.renderer.setPixelRatio(1);
      }
    }

    this.updateTerrainAround(state.x, state.z);
    this.updateObstaclesAround(state.x, state.z);
    this.updatePoisAround(state.x, state.z);
    const nightFactor = this.updateEnvironmentLighting(state);

    // Animate POI markers & hide collected fuel cans
    for (const pv of this.poiVisualMap.values()) {
      const collected = state.collectedPoiIds.includes(pv.poi.id);
      if (pv.poi.type === 'fuel') {
        pv.group.visible = !collected;
      }
      if (pv.animatedPart) {
        pv.animatedPart.rotation.y += dt * 1.8;
        if (pv.animatedBaseY !== undefined) {
          pv.animatedPart.position.y = pv.animatedBaseY + Math.sin(this.animClockSec * 3.2) * 0.35;
        }
      }
      if (pv.beacon && collected && pv.poi.type !== 'destination') {
        pv.beacon.visible = false;
      }
    }

    this.vehicleRig.syncFromState(state, braking, nightFactor, dt);
    if (phase === 'playing') {
      this.updateTireTracks(state);
      this.updateParticles(state, dt);
    }
    this.updateCamera(state, phase, cameraMode, dt);

    this.renderer.render(this.scene, this.camera);
  }

  /** Software WebGL fenceSync pacing from Three.js skill (never starves main thread) */
  scheduleAfterDraw(cb: () => void, setTimerId: (id: number) => void): void {
    const gl = this.renderer.getContext() as WebGL2RenderingContext;
    if (!gl || typeof gl.fenceSync !== 'function') {
      setTimerId(window.setTimeout(cb, 80));
      return;
    }
    const sync = gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE, 0);
    gl.flush();
    const poll = () => {
      const status = sync && gl.getSyncParameter(sync, gl.SYNC_STATUS);
      if (status === gl.UNSIGNALED) {
        setTimerId(window.setTimeout(poll, 6));
      } else {
        if (sync) gl.deleteSync(sync);
        setTimerId(window.setTimeout(cb, 80));
      }
    };
    setTimerId(window.setTimeout(poll, 6));
  }

  dispose(): void {
    this.isDisposed = true;
    this.vehicleRig.dispose();
    this.innerTerrainGeo.dispose();
    this.midTerrainGeo.dispose();
    this.farTerrainGeo.dispose();
    this.terrainMat.dispose();
    this.midTerrainMat.dispose();
    this.farTerrainMat.dispose();
    this.terrainBumpTex.dispose();
    this.trackInstanced.geometry.dispose();
    (this.trackInstanced.material as THREE.Material).dispose();
    this.trackTex.dispose();
    this.rockInstanced.geometry.dispose();
    (this.rockInstanced.material as THREE.Material).dispose();
    this.bushInstanced.geometry.dispose();
    (this.bushInstanced.material as THREE.Material).dispose();
    this.skyMesh.geometry.dispose();
    (this.skyMesh.material as THREE.Material).dispose();
    this.particleGeo.dispose();
    (this.particlePoints.material as THREE.Material).dispose();
    this.particleTex.dispose();
    this.scene.environment?.dispose();
    this.renderer.dispose();
    if (this.renderer.domElement.parentNode === this.container) {
      this.container.removeChild(this.renderer.domElement);
    }
  }
}
