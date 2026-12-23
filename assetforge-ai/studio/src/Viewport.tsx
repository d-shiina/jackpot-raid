import { useEffect, useRef, useState } from "react";
import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { EffectComposer } from "three/addons/postprocessing/EffectComposer.js";
import { OutputPass } from "three/addons/postprocessing/OutputPass.js";
import { RenderPass } from "three/addons/postprocessing/RenderPass.js";
import { UnrealBloomPass } from "three/addons/postprocessing/UnrealBloomPass.js";

type Shade = "material" | "texture" | "normal" | "wire";
type Light = "studio" | "game" | "rush";
const SHADES: [Shade, string][] = [["material", "材質"], ["texture", "色だけ"], ["normal", "法線"], ["wire", "ワイヤー"]];
const LIGHTS: [Light, string][] = [["studio", "スタジオ"], ["game", "遺跡"], ["rush", "RUSH"]];
const ANGLES: [string, [number, number, number]][] = [["斜め", [-.55, .22, 1]], ["正面", [0, .04, 1]], ["右", [1, .04, .001]], ["左", [-1, .04, .001]], ["背面", [0, .04, -1]], ["上", [0, 1, .001]]];

/** three.js の場面。React の外で動かし、画面の部品からは関数で操作する。 */
class Stage {
  renderer: THREE.WebGLRenderer;
  scene = new THREE.Scene();
  camera = new THREE.PerspectiveCamera(32, 1, .05, 60);
  controls: OrbitControls;
  composer: EffectComposer;
  bloom: UnrealBloomPass;
  model: THREE.Group | null = null;
  mixer: THREE.AnimationMixer | null = null;
  clips: THREE.AnimationClip[] = [];
  original = new Map<THREE.Mesh, THREE.Material | THREE.Material[]>();
  extra: THREE.Material[] = [];
  lamps = new THREE.Group();
  grid = new THREE.GridHelper(6, 24, 0x59606c, 0x2c3038);
  mark = new THREE.BoxHelper(new THREE.Object3D(), 0xe2b15f);
  observer: ResizeObserver;
  last = 0;
  box = new THREE.Box3();
  dead = false;

  constructor(private host: HTMLDivElement, private onPick: (name: string | null) => void) {
    this.renderer = new THREE.WebGLRenderer({ antialias: true });
    this.renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
    this.renderer.toneMapping = THREE.NeutralToneMapping;
    host.appendChild(this.renderer.domElement);
    this.controls = new OrbitControls(this.camera, this.renderer.domElement);
    this.controls.enableDamping = true;
    this.controls.maxDistance = 20;
    const env = new THREE.PMREMGenerator(this.renderer);
    this.scene.environment = env.fromScene(new RoomEnvironment(), .03).texture;
    env.dispose();
    this.mark.visible = false;
    this.scene.add(this.lamps, this.grid, this.mark);
    const target = new THREE.WebGLRenderTarget(4, 4, { type: THREE.HalfFloatType, samples: 4 });
    this.composer = new EffectComposer(this.renderer, target);
    this.composer.addPass(new RenderPass(this.scene, this.camera));
    this.bloom = new UnrealBloomPass(new THREE.Vector2(4, 4), .3, .5, 1);
    this.composer.addPass(this.bloom);
    this.composer.addPass(new OutputPass());
    this.observer = new ResizeObserver(() => this.resize());
    this.observer.observe(host);
    let down = [0, 0];
    this.renderer.domElement.addEventListener("pointerdown", (e) => (down = [e.clientX, e.clientY]));
    this.renderer.domElement.addEventListener("pointerup", (e) => {
      if (Math.hypot(e.clientX - down[0], e.clientY - down[1]) < 4) this.pick(e);
    });
    this.light("studio");
    this.renderer.setAnimationLoop((t) => {
      const dt = Math.min(.05, (t - this.last) / 1000);
      this.last = t;
      this.mixer?.update(dt);
      this.controls.update();
      if (this.mark.visible) this.mark.update();
      this.composer.render();
    });
  }

  resize() {
    const w = this.host.clientWidth, h = this.host.clientHeight;
    if (!w || !h) return;
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(w, h);
    this.composer.setPixelRatio(this.renderer.getPixelRatio());
    this.composer.setSize(w, h);
  }

  async load(url: string) {
    const gltf = await new GLTFLoader().loadAsync(url);
    if (this.dead) return null;
    this.clear();
    this.model = gltf.scene;
    let triangles = 0;
    gltf.scene.traverse((o) => {
      if (o.name.includes("colonly")) o.visible = false;
      const m = o as THREE.Mesh;
      if (!m.isMesh || !o.visible) return;
      this.original.set(m, m.material);
      triangles += (m.geometry.index?.count ?? m.geometry.attributes.position.count) / 3;
      for (const x of [m.material].flat()) {
        const s = x as THREE.MeshStandardMaterial;
        for (const map of [s.map, s.normalMap, s.roughnessMap]) if (map) map.anisotropy = 8;
        s.userData.glow = s.emissiveIntensity;
      }
    });
    this.scene.add(gltf.scene);
    this.box.setFromObject(gltf.scene);
    this.mixer = new THREE.AnimationMixer(gltf.scene);
    this.clips = gltf.animations;
    this.resize();
    this.angle([-.55, .22, 1]);
    const size = this.box.getSize(new THREE.Vector3());
    return { size, triangles, clips: gltf.animations.map((c) => c.name) };
  }

  clear() {
    this.mark.visible = false;
    if (!this.model) return;
    this.scene.remove(this.model);
    for (const [m, mat] of this.original) {
      m.geometry.dispose();
      for (const x of [mat].flat()) {
        for (const v of Object.values(x)) if (v instanceof THREE.Texture) v.dispose();
        x.dispose();
      }
    }
    this.extra.forEach((m) => m.dispose());
    this.extra = [];
    this.original.clear();
    this.model = null;
  }

  angle(dir: [number, number, number]) {
    const c = this.box.getCenter(new THREE.Vector3()), s = this.box.getSize(new THREE.Vector3());
    const half = THREE.MathUtils.degToRad(this.camera.fov / 2);
    const wide = Math.max(s.y, Math.max(s.x, s.z) / this.camera.aspect);
    const d = (wide / 2 / Math.tan(half)) * 1.12 + Math.max(s.x, s.z) / 2;
    this.controls.target.copy(c);
    this.camera.position.copy(c).add(new THREE.Vector3(...dir).normalize().multiplyScalar(d));
  }

  light(kind: Light) {
    this.lamps.clear();
    const add = (color: number, power: number, x: number, y: number, z: number) => {
      const l = new THREE.DirectionalLight(color, power);
      l.position.set(x, y, z);
      this.lamps.add(l);
    };
    const dark = kind !== "studio";
    this.scene.background = new THREE.Color(dark ? 0x0a0b10 : 0x1d2026);
    this.scene.environmentIntensity = dark ? .16 : .75;
    if (!dark) {
      add(0xfff0dc, 2.2, -3, 4, 4); add(0xdfe9ff, .7, 4, 2, 3); add(0xe4ecff, 1.6, -3, 3, -4);
    } else {
      const k = kind === "rush" ? .5 : 1;
      add(0xffc58a, 1.5 * k, -3, 4, 3); add(0x7da2ff, 1.3 * k, 3, 3, -4); add(0xff9d5a, 1.1 * k, -3, 2, -4);
    }
    this.bloom.strength = kind === "rush" ? .32 : kind === "game" ? .18 : .04;
    this.glow(kind === "rush" ? 4.5 : kind === "game" ? 1.6 : .4);
  }

  glow(k: number) {
    for (const mat of this.original.values()) for (const x of [mat].flat()) {
      const s = x as THREE.MeshStandardMaterial;
      if (s.name.startsWith("Glow_")) s.emissiveIntensity = s.userData.glow * (s.name.includes("ReelLight") ? Math.min(k, 1.5) : k);
      if (s.name.startsWith("Reel_")) s.emissiveIntensity = s.userData.glow * Math.min(k, 2.2);
    }
  }

  shade(kind: Shade) {
    this.extra.forEach((m) => m.dispose());
    this.extra = [];
    const swap = (s: THREE.MeshStandardMaterial): THREE.Material => {
      if (kind === "material") return s;
      const m = kind === "normal" ? new THREE.MeshNormalMaterial({ normalMap: s.normalMap })
        : kind === "wire" ? new THREE.MeshBasicMaterial({ color: s.name.startsWith("Glow_") ? 0xe2b15f : 0x9fb0c6, wireframe: true, toneMapped: false })
          : new THREE.MeshBasicMaterial({ map: s.map, color: s.map ? 0xffffff : s.emissive });
      this.extra.push(m);
      return m;
    };
    for (const [mesh, mat] of this.original) mesh.material = Array.isArray(mat) ? mat.map((m) => swap(m as THREE.MeshStandardMaterial)) : swap(mat as THREE.MeshStandardMaterial);
  }

  pick(e: PointerEvent) {
    const r = this.renderer.domElement.getBoundingClientRect();
    const ray = new THREE.Raycaster();
    ray.setFromCamera(new THREE.Vector2(((e.clientX - r.left) / r.width) * 2 - 1, 1 - ((e.clientY - r.top) / r.height) * 2), this.camera);
    const hit = ray.intersectObjects([...this.original.keys()], false)[0];
    this.select(hit ? hit.object : null);
  }

  select(o: THREE.Object3D | null) {
    this.mark.visible = !!o;
    if (o) this.mark.setFromObject(o);
    this.onPick(o ? o.name : null);
  }

  play(name: string) {
    const clip = this.clips.find((c) => c.name === name);
    if (!clip || !this.mixer) return;
    const a = this.mixer.clipAction(clip);
    const loop = name.startsWith("spin_");
    if (loop && a.isRunning()) { a.stop(); return; }
    a.reset().setLoop(loop ? THREE.LoopRepeat : THREE.LoopPingPong, loop ? Infinity : name.startsWith("open_") ? 2 : 1).play();
  }

  dispose() {
    this.dead = true;
    this.renderer.setAnimationLoop(null);
    this.observer.disconnect();
    this.controls.dispose();
    this.clear();
    this.composer.dispose();
    this.scene.environment?.dispose();
    this.renderer.dispose();
    this.renderer.domElement.remove();
  }
}

const GROUPS: [string, string, RegExp][] = [
  ["レバー", "pull", /^pull_/], ["左", "sl", /^press_stop_L/], ["中", "sc", /^press_stop_C/], ["右", "sr", /^press_stop_R/],
  ["必殺技", "ult", /^press_ultimate/], ["リール", "reel", /^spin_reel/], ["機構", "works", /^spin_(works|side|halo)/], ["翼", "wing", /^open_wing/],
];

export function Viewport({ url }: { url: string | null }) {
  const host = useRef<HTMLDivElement>(null);
  const stage = useRef<Stage | null>(null);
  const [info, setInfo] = useState<{ size: THREE.Vector3; triangles: number; clips: string[] } | null>(null);
  const [state, setState] = useState<"empty" | "loading" | "ready" | string>("empty");
  const [picked, setPicked] = useState<string | null>(null);
  const [shade, setShade] = useState<Shade>("material");
  const [light, setLight] = useState<Light>("studio");
  const [grid, setGrid] = useState(true);

  useEffect(() => {
    const s = new Stage(host.current!, setPicked);
    stage.current = s;
    return () => { s.dispose(); stage.current = null; };
  }, []);

  useEffect(() => {
    const s = stage.current!;
    setPicked(null);
    setInfo(null);
    if (!url) { s.clear(); setState("empty"); return; }
    let live = true;
    setState("loading");
    s.load(url).then((r) => { if (live && r) { setInfo(r); setState("ready"); s.shade(shade); s.light(light); } })
      .catch((e) => live && setState("読み込めませんでした: " + e.message));
    return () => { live = false; };
    // 表示の設定は、読み込み直しのときに今の値を当てるだけでよい
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [url]);

  return (
    <div className="viewport">
      <div className="canvas" ref={host} data-testid="viewport" data-state={state} />
      <div className="vp-top">
        <div className="seg" role="group" aria-label="表示">{SHADES.map(([k, l]) => <button key={k} aria-pressed={shade === k} onClick={() => { setShade(k); stage.current?.shade(k); }}>{l}</button>)}</div>
        <div className="seg" role="group" aria-label="照明">{LIGHTS.map(([k, l]) => <button key={k} aria-pressed={light === k} onClick={() => { setLight(k); stage.current?.light(k); }}>{l}</button>)}</div>
        <div className="seg"><button aria-pressed={grid} onClick={() => { setGrid(!grid); if (stage.current) stage.current.grid.visible = !grid; }}>グリッド</button></div>
      </div>
      <div className="vp-side seg vertical" role="group" aria-label="向き">{ANGLES.map(([l, d]) => <button key={l} onClick={() => stage.current?.angle(d)}>{l}</button>)}</div>
      {info && <div className="vp-info">
        <span>幅 {info.size.x.toFixed(2)} × 高さ {info.size.y.toFixed(2)} × 奥行 {info.size.z.toFixed(2)} m</span>
        <span>{Math.round(info.triangles).toLocaleString()} 三角形</span>
        {picked && <span className="picked">選択中: {picked}</span>}
      </div>}
      {info && <div className="vp-bottom"><span>動かす</span>{GROUPS.map(([l, k, re]) => {
        const names = info.clips.filter((c) => re.test(c));
        return names.length > 0 && <button key={k} onClick={() => names.forEach((n) => stage.current?.play(n))}>{l}</button>;
      })}</div>}
      {state !== "ready" && <div className="vp-message">{state === "loading" ? "読み込んでいます…" : state === "empty" ? "3D モデルはまだありません" : state}</div>}
    </div>
  );
}
