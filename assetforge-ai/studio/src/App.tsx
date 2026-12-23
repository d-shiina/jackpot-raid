import { useCallback, useEffect, useRef, useState } from "react";
import { api, type Asset, type Catalog, type Job, type Project, type Status } from "./api";
import { Compare } from "./Compare";
import { Generate } from "./Generate";
import { Jobs } from "./Jobs";
import { Settings } from "./Settings";
import { Workbench } from "./Workbench";

type Page = "generate" | "library" | "compare" | "jobs" | "settings";
const PAGES: [Page, string][] = [["generate", "生成"], ["library", "ライブラリ"], ["compare", "候補の比較"], ["jobs", "ジョブ"], ["settings", "設定"]];
export type Data = { status: Status | null; catalog: Catalog | null; projects: Project[]; assets: Asset[]; jobs: Job[] };
export type Ctx = { data: Data; reload: () => Promise<void>; open: (asset: string, version?: string) => void; go: (p: Page) => void; fail: (e: unknown) => void };

export function App() {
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

  const ctx: Ctx = { data, reload, fail, go: setPage, open: (asset, version) => { setSel({ asset, version }); setPage("library"); } };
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
        {page === "generate" && <Generate {...ctx} />}
        {page === "library" && <Workbench {...ctx} sel={sel} onSelect={(asset, version) => setSel({ asset, version })} />}
        {page === "compare" && <Compare {...ctx} />}
        {page === "jobs" && <Jobs {...ctx} />}
        {page === "settings" && <Settings {...ctx} onStatus={(status) => setData((d) => ({ ...d, status }))} />}
      </main>
    </div>
  );
}
