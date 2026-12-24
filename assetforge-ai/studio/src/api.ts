export type Quality = "draft" | "standard" | "final";
export type Decision = "pending" | "adopted" | "rejected";
export type Level = "pass" | "info" | "warn" | "fail" | "skip";
export type Param = { default: number; min: number; max: number; label: string };
export type Component = { id: string; version: string; kind: string; title: string; categories: string[]; params: Record<string, Param>; validated: boolean };
export type Material = { id: string; title: string; version: string; color: number[]; metallic: number };
export type Catalog = { engine: string; blender: string; device: string; components: Component[]; materials: Material[] };
export type Glow = { color: number[]; strength: number };
export type Spec = {
  id: string; title: string; concept?: string; category: string; interface?: string; seed: number;
  parts: Record<string, { component: string; params: Record<string, number> }>;
  materials: Record<string, { preset: string; overrides: Record<string, unknown> }>;
  glow: Record<string, Glow | number>;
  detail: { density: number };
};
export type Counts = Record<Level, number>;
export type VersionRow = { id: string; number: number; parent_id: string | null; note: string; quality: Quality; status: string; decision: Decision; comment: string; created: string; counts?: Counts };
export type Asset = { id: string; project_id: string; title: string; category: string; adopted_version: string | null; versions: VersionRow[] };
export type Check = { id: string; title: string; level: Level; value: string | number; note: string };
export type Report = {
  renders?: { view: string; mode: string; file: string }[]; nodes: Record<string, { kind: string; atlas: string; parent: string | null }>;
  topology: Record<string, { triangles: number }>; reimport: { dimensions: number[]; triangles: number }; device: string; seconds: number;
  components: Record<string, [string, string]>; glb_bytes: number; blend_bytes: number;
};
export type Version = VersionRow & { asset_id: string; spec: Spec; report: Report | null; inspection: { checks: Check[]; counts: Counts; usable: boolean } | null; changes: { path: string; before: unknown; after: unknown }[]; changed_parts?: string[] };
export type Job = { category?: string; id: string; version_id: string; asset_id: string; title: string; number: number; quality: Quality; status: string; stage: string; progress: number; error: string | null; sandbox: string | null; created: string; started: string | null; finished: string | null };
export type Status = { blender: { path: string; version: string; source: string; supported: boolean } | null; manual_path: string | null; sandbox: string; device: string | null; engine: string | null; disk_free: number; data_bytes: number };
export type Project = { id: string; name: string; world: string; assets: number };

async function call<T>(path: string, init?: RequestInit): Promise<T> {
  let res: Response;
  try {
    res = await fetch("/api" + path, init && { ...init, headers: { "Content-Type": "application/json" } });
  } catch {
    throw new Error("AssetForge のサーバーにつながりません。起動しているか確かめてください");
  }
  if (!res.ok) {
    const body = await res.json().catch(() => null);
    throw new Error(typeof body?.detail === "string" ? body.detail : `エラー ${res.status}`);
  }
  return res.json();
}
const send = (method: string, body: unknown = {}) => ({ method, body: JSON.stringify(body) });

export const api = {
  status: () => call<Status>("/status"),
  setBlender: (path: string | null) => call<Status>("/settings/blender", send("PUT", { path })),
  catalog: () => call<Catalog>("/catalog"),
  presets: () => call<Spec[]>("/presets"),
  projects: () => call<Project[]>("/projects"),
  addProject: (name: string, world: string) => call<Project>("/projects", send("POST", { name, world })),
  assets: () => call<Asset[]>("/assets"),
  generate: (project_id: string, specs: Spec[], quality: Quality) => call<{ asset: Asset; version: Version; job: Job }[]>("/generate", send("POST", { project_id, specs, quality })),
  version: (id: string) => call<Version>(`/versions/${id}`),
  revise: (id: string, patch: object, quality: Quality, note: string) => call<{ version: Version; job: Job }>(`/versions/${id}/revise`, send("POST", { patch, quality, note })),
  decide: (id: string, decision: Decision, comment: string) => call<Version>(`/versions/${id}/decision`, send("POST", { decision, comment })),
  jobs: () => call<Job[]>("/jobs"),
  log: (id: string, after: number) => call<{ text: string; next: number }>(`/jobs/${id}/log?after=${after}`),
  cancel: (id: string) => call<Job>(`/jobs/${id}/cancel`, send("POST")),
  retry: (id: string) => call<Job>(`/jobs/${id}/retry`, send("POST")),
};
export const fileUrl = (version: string, path: string) => `/api/versions/${version}/files/${path}`;

export const QUALITY: Record<Quality, string> = { draft: "下書き", standard: "標準", final: "仕上げ" };
export const STATUS: Record<string, string> = { queued: "順番待ち", running: "生成中", done: "完成", failed: "失敗", cancelled: "中止", interrupted: "中断" };
export const DECISION: Record<Decision, string> = { pending: "未判断", adopted: "採用", rejected: "却下" };
export const VIEWS: Record<string, string> = { hero: "斜め", front: "正面", side: "側面", back: "背面", play: "プレイ視点", top: "上から", right: "右斜め", crown: "頭部", detail: "操作台" };
export const MODES: Record<string, string> = { studio: "スタジオ", game: "遺跡", rush: "RUSH" };
export const PARTS: Record<string, string> = { core: "リール室", shell: "本体", crown: "頭部", deck: "操作台", lever: "レバー" };
export const SLOTS: Record<string, string> = { primary: "主材", secondary: "副材", metal: "金具", accent: "差し色の金属", inlay: "象嵌", leather: "革", void: "内部" };
export const GLOWS: Record<string, string> = { glow_main: "主な光", glow_accent: "差し色の光", glow_stop: "停止ボタン", glow_ultimate: "必殺技ボタン", glow_reel: "リール照明", reel_backlight: "リールの明るさ" };

