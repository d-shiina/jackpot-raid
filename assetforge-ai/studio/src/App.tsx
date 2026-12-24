import { useCallback, useEffect, useRef, useState } from "react";
import { api, type Asset, type Catalog, type Job, type Project, type Status } from "./api";
import { Compare } from "./Compare";
import { Generate } from "./Generate";
import { Jobs } from "./Jobs";
import { Settings } from "./Settings";
import { Viewport } from "./Viewport";
import { Workbench } from "./Workbench";

type Page = "sheets" | "generate" | "library" | "compare" | "jobs" | "settings";
const PAGES: [Page, string][] = [["generate", "生成"], ["sheets", "四面図"], ["library", "ライブラリ"], ["compare", "候補の比較"], ["jobs", "ジョブ"], ["settings", "設定"]];
export type Data = { status: Status | null; catalog: Catalog | null; projects: Project[]; assets: Asset[]; jobs: Job[] };
export type Ctx = { data: Data; reload: () => Promise<void>; open: (asset: string, version?: string) => void; go: (p: Page) => void; fail: (e: unknown) => void };

export function App() {
  const [preview, setPreview] = useState<string | null>(null);
  const sheets = useRef<HTMLIFrameElement>(null);
  useEffect(() => {
    const receive = (event: MessageEvent) => {
      if (event.origin === location.origin && sheets.current && event.source === sheets.current.contentWindow
          && event.data?.type === "sheet-view" && /^[a-f0-9]{12}$/.test(event.data.id)) {
        setPreview(event.data.id);
      }
    };
    window.addEventListener("message", receive);
    return () => window.removeEventListener("message", receive);
  }, []);
  const [page, setPage] = useState<Page>("library");
  const [data, setData] = useState<Data>({ status: null, catalog: null, projects: [], assets: [], jobs: [] });
  const [sel, setSel] = useState<{ asset: string; version?: string } | null>(null);
  const [error, setError] = useState<string | null>(null);
  const fail = useCallback((e: unknown) => setError(e instanceof Error ? e.message : String(e)), []);
  const signature = useRef("");

  const reload = useCallback(async () => {
    const [projects, assets, jobs] = await Promise.all([api.projects(), api.assets(), api.jobs()]);
    signature.current = jobs.map((j) => j.id + j.status).join();
    setData((d) => ({ ...d, projects, assets, jobs }));
  }, []);

  useEffect(() => {
    reload().catch(fail);
    api.status().then((status) => {
      setData((d) => ({ ...d, status }));
      if (status.blender) return api.catalog().then((catalog) => setData((d) => ({ ...d, catalog })));
    }).catch(fail);
  }, [reload, fail]);

  // 動いているジョブがある間は 1 秒、無いときは 5 秒ごとに見る
  const busy = data.jobs.some((j) => j.status === "running" || j.status === "queued");
  useEffect(() => {
    const t = setInterval(async () => {
      try {
        const jobs = await api.jobs();
        if (jobs.map((j) => j.id + j.status).join() !== signature.current) await reload();
        else setData((d) => ({ ...d, jobs }));
      } catch { /* 次の回で取り直す */ }
    }, busy ? 1000 : 5000);
    return () => clearInterval(t);
  }, [busy, reload]);

  const ctx: Ctx = { data, reload, fail, go: setPage, open: (asset, version) => {
    if (version && data.jobs.some(j => j.version_id === version && j.category === "sheet")) {
      setPreview(version);
      return;
    }
    setSel({ asset, version }); setPage("library"); } };
  const running = data.jobs.find((j) => j.status === "running");
  return (
    <div className="app">
      <header>
        <h1><svg viewBox="0 0 32 32" aria-hidden="true"><path d="M16 3 28 10v12L16 29 4 22V10z" /><path className="hole" d="M16 10l6 3.5v5L16 22l-6-3.5v-5z" /></svg>AssetForge</h1>
        <nav>{PAGES.map(([k, l]) => <button key={k} aria-current={page === k ? "page" : undefined} onClick={() => setPage(k)}>{l}</button>)}</nav>
        <div className="live">
          {running ? <button className="running" onClick={() => setPage("jobs")}><progress max={1} value={running.progress} />{running.title}：{running.stage || "準備中"}</button>
            : data.status && (data.status.blender ? <span>Blender {data.status.blender.version}・{data.status.device}</span> : <span className="bad">Blender が見つかりません</span>)}
        </div>
      </header>
      {error && <div className="error" role="alert">{error}<button onClick={() => setError(null)}>閉じる</button></div>}
      <main>
        {page === "sheets" && <iframe ref={sheets} title="四面図から生成" src="/api/sheet-studio"
          style={{width:"100%",height:"100%",border:0,gridColumn:"1 / -1"}} />}
        {page === "generate" && <Generate {...ctx} />}
        {page === "library" && <Workbench {...ctx} sel={sel} onSelect={(asset, version) => setSel({ asset, version })} />}
        {page === "compare" && <Compare {...ctx} />}
        {page === "jobs" && <Jobs {...ctx} />}
        {page === "settings" && <Settings {...ctx} onStatus={(status) => setData((d) => ({ ...d, status }))} />}
      </main>
      {preview && <dialog ref={d => { if (d && !d.open) d.showModal(); }} onClose={() => setPreview(null)}
        style={{width:"94vw",height:"90vh",padding:12,border:"1px solid #38515c",background:"#14191f"}}>
        <button onClick={() => setPreview(null)}>閉じる</button>
        <div style={{height:"calc(100% - 44px)",display:"grid",marginTop:8}}>
          <Viewport url={`/api/versions/${preview}/files/asset.glb`} />
        </div>
      </dialog>}
    </div>
  );
}

