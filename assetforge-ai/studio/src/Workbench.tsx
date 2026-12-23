import { useEffect, useMemo, useState } from "react";
import type { Ctx } from "./App";
import { api, DECISION, fileUrl, GLOWS, MODES, PARTS, QUALITY, SLOTS, STATUS, VIEWS, type Catalog, type Decision, type Glow, type Quality, type Spec, type Version } from "./api";
import { Viewport } from "./Viewport";

type Tab = "edit" | "check" | "history" | "files";
const TABS: [Tab, string][] = [["edit", "調整"], ["check", "検査"], ["history", "履歴"], ["files", "画像と書き出し"]];
const LEVELS = { fail: "要修正", warn: "注意", info: "参考", pass: "合格", skip: "未検査" } as const;
const size = (n: number) => (n > 1e6 ? `${(n / 1e6).toFixed(1)} MB` : `${Math.round(n / 1e3)} KB`);

export function Workbench({ data, reload, go, fail, sel, onSelect }: Ctx & { sel: { asset: string; version?: string } | null; onSelect: (a: string, v?: string) => void }) {
  const asset = data.assets.find((a) => a.id === sel?.asset) ?? data.assets[0];
  const row = asset?.versions.find((v) => v.id === sel?.version) ?? asset?.versions.find((v) => v.status === "done") ?? asset?.versions[0];
  const [version, setVersion] = useState<Version | null>(null);
  const [tab, setTab] = useState<Tab>("edit");
  const id = row?.id, stamp = `${row?.status}${row?.decision}`;
  useEffect(() => {
    if (!id) return;
    let live = true;
    api.version(id).then((v) => live && setVersion(v)).catch(fail);
    return () => { live = false; };
  }, [id, stamp, fail]);
  if (!asset || !row) return <div className="page"><h2>ライブラリ</h2><p className="lead">まだアセットがありません。</p><button className="primary" onClick={() => go("generate")}>最初のアセットを生成</button></div>;
  const v = version?.id === row.id ? version : null;
  return (
    <div className="bench">
      <aside className="library">
        {data.projects.map((p) => { const list = data.assets.filter((a) => a.project_id === p.id); return list.length > 0 && (
          <section key={p.id}><h3>{p.name}</h3>
            {list.map((a) => { const done = a.versions.find((x) => x.status === "done"); return (
              <button key={a.id} aria-current={a.id === asset.id} onClick={() => onSelect(a.id)}>
                {done ? <img src={fileUrl(done.id, "renders/hero_studio.png")} alt="" loading="lazy" /> : <span className="blank" />}
                <span><strong>{a.title}</strong><small>v{a.versions[0]?.number}　{a.adopted_version ? "採用あり" : STATUS[a.versions[0]?.status]}</small></span>
              </button>); })}
          </section>); })}
      </aside>
      <Viewport url={row.status === "done" ? fileUrl(row.id, "asset.glb") : null} />
      <aside className="inspector">
        <div className="title"><h2>{asset.title}</h2>
          <select aria-label="版" value={row.id} onChange={(e) => onSelect(asset.id, e.target.value)}>{asset.versions.map((x) => <option key={x.id} value={x.id}>v{x.number}（{QUALITY[x.quality]}・{x.status === "done" ? DECISION[x.decision] : STATUS[x.status]}）</option>)}</select></div>
        <div className="tabs" role="tablist">{TABS.map(([k, l]) => <button key={k} role="tab" aria-selected={tab === k} onClick={() => setTab(k)}>{l}</button>)}</div>
        <div className="tab-body">
          {!v ? <p className="note">読み込んでいます…</p>
            : tab === "edit" ? (data.catalog ? <Edit key={v.id} v={v} catalog={data.catalog} fail={fail} onSent={async () => { await reload(); go("jobs"); }} /> : <p className="note">部品の一覧を読み込んでいます…</p>)
              : tab === "check" ? <Checks v={v} />
                : tab === "history" ? <History v={v} rows={asset.versions} onSelect={(x) => onSelect(asset.id, x)} decide={(d, c) => api.decide(v.id, d, c).then(reload).catch(fail)} />
                  : <Files v={v} />}
        </div>
      </aside>
    </div>
  );
}

const hex = (c: number[]) => "#" + c.map((x) => Math.round(255 * Math.pow(x, 1 / 2.2)).toString(16).padStart(2, "0")).join("");
const linear = (h: string) => [1, 3, 5].map((i) => Math.round(Math.pow(parseInt(h.slice(i, i + 2), 16) / 255, 2.2) * 1e4) / 1e4);

function Edit({ v, catalog, onSent, fail }: { v: Version; catalog: Catalog; onSent: () => void; fail: (e: unknown) => void }) {
  const [spec, setSpec] = useState<Spec>(() => structuredClone(v.spec));
  const [quality, setQuality] = useState<Quality>(v.quality);
  const [note, setNote] = useState("");
  const [busy, setBusy] = useState(false);
  const edit = (f: (s: Spec) => void) => setSpec((s) => { const n = structuredClone(s); f(n); return n; });
  const patch = useMemo(() => {
    const out: Record<string, unknown> = {};
    for (const k of Object.keys(spec) as (keyof Spec)[]) if (JSON.stringify(spec[k]) !== JSON.stringify(v.spec[k])) out[k] = spec[k];
    return out;
  }, [spec, v.spec]);
  // 作ったあとに部品そのものが改良されていれば、同じ設計のまま作り直せる
  const newer = Object.values(v.report?.components ?? {}).flatMap(([id, ver]) => { const c = catalog.components.find((x) => x.id === id); return c && c.version !== ver ? [`${c.title} ${ver} → ${c.version}`] : []; });
  const dirty = Object.keys(patch).length > 0 || quality !== v.quality || newer.length > 0;
  const send = async () => {
    setBusy(true);
    try {
      // 部品を替えたときに古いパラメーターが残らないよう、消えた項目は null で送る
      for (const [k, part] of Object.entries((patch.parts ?? {}) as Spec["parts"])) {
        const old = v.spec.parts[k]?.params ?? {};
        const params: Record<string, number | null> = { ...part.params };
        for (const n of Object.keys(old)) if (!(n in params)) params[n] = null;
        (patch.parts as Record<string, unknown>)[k] = { component: part.component, params };
      }
      await api.revise(v.id, patch, quality, note);
      onSent();
    } catch (e) { fail(e); } finally { setBusy(false); }
  };
  return (
    <div className="edit">
      <p className="note">変えた所だけが新しい版になります。元の版は残ります。</p>
      {newer.length > 0 && <p className="note">部品が新しくなっています（{newer.join("、")}）。このまま作り直せます。</p>}
      <h3>部品</h3>
      {Object.entries(spec.parts).map(([k, part]) => {
        const comp = catalog.components.find((c) => c.id === part.component);
        const same = catalog.components.filter((c) => c.kind === comp?.kind && c.categories.includes(spec.category));
        return <fieldset key={k}>
          <label className="line"><span>{PARTS[k] ?? k}</span>
            <select value={part.component} disabled={same.length < 2} onChange={(e) => edit((s) => { s.parts[k] = { component: e.target.value, params: {} }; })}>{same.map((c) => <option key={c.id} value={c.id}>{c.title}</option>)}</select></label>
          {Object.entries(comp?.params ?? {}).map(([n, p]) => {
            const val = part.params[n] ?? p.default, whole = Number.isInteger(p.default) && Number.isInteger(p.min) && Number.isInteger(p.max) && p.max < 20;
            return <label key={n} className="line"><span>{p.label}</span>
              <input type="range" min={p.min} max={p.max} step={whole ? 1 : (p.max - p.min) / 100} value={val} onChange={(e) => edit((s) => { s.parts[k].params[n] = Number(e.target.value); })} />
              <output>{whole ? val : Number(val).toFixed(p.max < 1 ? 3 : 2)}</output></label>;
          })}
        </fieldset>;
      })}
      <h3>材質</h3>
      <fieldset>{Object.entries(spec.materials).map(([k, m]) => <label key={k} className="line"><span>{SLOTS[k] ?? k}</span>
        <select value={m.preset} onChange={(e) => edit((s) => { s.materials[k] = { ...s.materials[k], preset: e.target.value }; })}>{catalog.materials.map((x) => <option key={x.id} value={x.id}>{x.title}</option>)}</select></label>)}</fieldset>
      <h3>光</h3>
      <fieldset>{Object.entries(spec.glow).map(([k, g]) => typeof g === "number"
        ? <label key={k} className="line"><span>{GLOWS[k] ?? k}</span><input type="range" min={0} max={1.5} step={.01} value={g} onChange={(e) => edit((s) => { s.glow[k] = Number(e.target.value); })} /><output>{g.toFixed(2)}</output></label>
        : <div key={k} className="line"><span>{GLOWS[k] ?? k}</span>
          <input type="color" aria-label={`${GLOWS[k] ?? k}の色`} value={hex(g.color)} onChange={(e) => edit((s) => { (s.glow[k] as Glow).color = linear(e.target.value); })} />
          <input type="range" aria-label={`${GLOWS[k] ?? k}の強さ`} min={0} max={8} step={.1} value={g.strength} onChange={(e) => edit((s) => { (s.glow[k] as Glow).strength = Number(e.target.value); })} /><output>{g.strength.toFixed(1)}</output></div>)}</fieldset>
      <h3>全体</h3>
      <fieldset>
        <label className="line"><span>装飾の密度</span><input type="range" min={.25} max={2} step={.05} value={spec.detail.density} onChange={(e) => edit((s) => { s.detail.density = Number(e.target.value); })} /><output>{spec.detail.density.toFixed(2)}</output></label>
        <label className="line"><span>シード値</span><input type="number" min={0} max={999999} value={spec.seed} onChange={(e) => edit((s) => { s.seed = Number(e.target.value); })} /></label>
        <label className="line"><span>品質</span><select value={quality} onChange={(e) => setQuality(e.target.value as Quality)}>{(Object.keys(QUALITY) as Quality[]).map((q) => <option key={q} value={q}>{QUALITY[q]}</option>)}</select></label>
        <label className="line"><span>メモ</span><input value={note} placeholder="何を直したか" onChange={(e) => setNote(e.target.value)} /></label>
      </fieldset>
      <div className="sticky"><button className="primary" disabled={!dirty || busy} onClick={send}>{busy ? "送信中…" : "この変更で新しい版を作る"}</button>
        {dirty && <button onClick={() => { setSpec(structuredClone(v.spec)); setQuality(v.quality); }}>戻す</button>}</div>
    </div>
  );
}

function Checks({ v }: { v: Version }) {
  if (!v.inspection) return <p className="note">{STATUS[v.status]}のため、検査結果はありません。</p>;
  const order = ["fail", "warn", "info", "pass", "skip"] as const;
  return <div>
    <p className="note">Blender と GLB から実際に測った値です。見た目の良し悪しは含みません。</p>
    <ul className="checks">{order.flatMap((l) => v.inspection!.checks.filter((c) => c.level === l)).map((c) => (
      <li key={c.id}><span className="tag" data-level={c.level}>{LEVELS[c.level]}</span><div><strong>{c.title}</strong><span className="value">{typeof c.value === "number" ? c.value.toLocaleString() : c.value}</span>{c.note && <small>{c.note}</small>}</div></li>))}</ul>
  </div>;
}

function History({ v, rows, onSelect, decide }: { v: Version; rows: { id: string; number: number; note: string; status: string; decision: Decision; quality: Quality; parent_id: string | null }[]; onSelect: (id: string) => void; decide: (d: Decision, c: string) => void }) {
  const [comment, setComment] = useState(v.comment);
  const parent = rows.find((r) => r.id === v.parent_id);
  return <div>
    <h3>この版の判断</h3>
    <textarea rows={2} aria-label="コメント" placeholder="採用・却下の理由や、直してほしい所" value={comment} onChange={(e) => setComment(e.target.value)} />
    <div className="actions">
      <button className="primary" disabled={v.status !== "done"} onClick={() => decide("adopted", comment)}>採用</button>
      <button onClick={() => decide("rejected", comment)}>却下</button>
      <button onClick={() => decide("pending", comment)}>未判断のままコメントを保存</button></div>
    {parent && <><h3>v{parent.number} からの変更</h3>
      {parent.status === "done" && v.status === "done" && <div className="before-after"><img src={fileUrl(parent.id, "renders/hero_studio.png")} alt={`変更前 v${parent.number}`} /><img src={fileUrl(v.id, "renders/hero_studio.png")} alt={`変更後 v${v.number}`} /></div>}
      <ul className="plain">{v.changes.map((c) => <li key={c.path}><code>{c.path}</code><br /><small>{c.before == null ? "設計のまま" : JSON.stringify(c.before)} → {c.after == null ? "設計のまま" : JSON.stringify(c.after)}</small></li>)}</ul>
      {v.changed_parts && <p className="note">形が変わった部品: {v.changed_parts.map((p) => PARTS[p] ?? p).join("、") || "なし（材質・光だけの変更）"}</p>}</>}
    <h3>すべての版</h3>
    <ul className="versions">{rows.map((r) => <li key={r.id}><button aria-current={r.id === v.id} onClick={() => onSelect(r.id)}><strong>v{r.number}</strong><span>{r.note || "メモなし"}</span><small>{r.status === "done" ? DECISION[r.decision] : STATUS[r.status]}</small></button></li>)}</ul>
  </div>;
}

function Files({ v }: { v: Version }) {
  if (!v.report) return <p className="note">{STATUS[v.status]}のため、書き出したファイルはありません。</p>;
  const name = `${v.spec.id}_v${v.number}`;
  const items: [string, string, string][] = [["asset.glb", `${name}.glb`, `ゲーム用の GLB（${size(v.report.glb_bytes)}）`], ["asset.blend", `${name}.blend`, `編集用の Blender ファイル（${size(v.report.blend_bytes)}）`], ["report.json", `${name}.json`, "計測値の JSON"]];
  return <div>
    <ul className="downloads">{items.map(([f, n, l]) => <li key={f}><a href={fileUrl(v.id, f)} download={n}>{l}</a></li>)}</ul>
    <h3>レンダリング</h3>
    <div className="thumbs">{v.report.renders?.map((r) => <a key={r.file} href={fileUrl(v.id, r.file)} target="_blank" rel="noreferrer"><img src={fileUrl(v.id, r.file)} alt="" loading="lazy" /><small>{VIEWS[r.view]}・{MODES[r.mode]}</small></a>)}</div>
    <h3>使った部品</h3>
    <ul className="plain">{Object.entries(v.report.components).map(([k, [c, ver]]) => <li key={k}><small>{PARTS[k] ?? k}: <code>{c}</code> {ver}</small></li>)}</ul>
  </div>;
}
