import { useEffect, useState } from "react";
import type { Ctx } from "./App";
import { api, PARTS, QUALITY, type Quality, type Spec } from "./api";

export function Generate({ data, reload, go, fail }: Ctx) {
  const [presets, setPresets] = useState<Spec[]>([]);
  const [chosen, setChosen] = useState<Set<string>>(new Set());
  const [quality, setQuality] = useState<Quality>("draft");
  const [project, setProject] = useState("");
  const [seed, setSeed] = useState("");
  const [sending, setSending] = useState(false);
  useEffect(() => { api.presets().then((p) => { setPresets(p); setChosen(new Set(p.map((x) => x.id))); }).catch(fail); }, [fail]);
  const pid = project || data.projects[0]?.id || "";
  const run = async () => {
    setSending(true);
    try {
      const specs = presets.filter((p) => chosen.has(p.id)).map((p) => (seed === "" ? p : { ...p, seed: Number(seed) }));
      await api.generate(pid, specs, quality);
      await reload();
      go("jobs");
    } catch (e) { fail(e); } finally { setSending(false); }
  };
  const toggle = (id: string) => setChosen((c) => { const n = new Set(c); if (!n.delete(id)) n.add(id); return n; });
  return (
    <div className="page">
      <h2>設計を選んで生成</h2>
      <p className="lead">選んだ設計ごとに 1 つのアセットを作ります。形・材質・光は、できたあとに部品ごとに直せます。</p>
      <div className="designs">
        {presets.map((p) => (
          <label key={p.id} className="design" data-on={chosen.has(p.id)}>
            <input type="checkbox" checked={chosen.has(p.id)} onChange={() => toggle(p.id)} />
            <span className="swatches">{Object.values(p.materials).slice(0, 5).map((m, i) => {
              const c = data.catalog?.materials.find((x) => x.id === m.preset)?.color ?? [.3, .3, .3];
              return <i key={i} title={data.catalog?.materials.find((x) => x.id === m.preset)?.title} style={{ background: `rgb(${c.map((v) => Math.round(255 * Math.pow(v, 1 / 2.2))).join()})` }} />;
            })}</span>
            <strong>{p.title}</strong>
            <span>{p.concept}</span>
            <small>{Object.entries(p.parts).map(([k, v]) => `${PARTS[k] ?? k}: ${v.component}`).join("　")}</small>
          </label>
        ))}
      </div>
      <div className="form-row">
        <label>プロジェクト<select value={pid} onChange={(e) => setProject(e.target.value)}>{data.projects.map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}</select></label>
        <label>品質<select value={quality} onChange={(e) => setQuality(e.target.value as Quality)}>
          {(Object.keys(QUALITY) as Quality[]).map((q) => <option key={q} value={q}>{QUALITY[q]}</option>)}</select></label>
        <label>シード値<input type="number" min={0} max={999999} placeholder="設計のまま" value={seed} onChange={(e) => setSeed(e.target.value)} /></label>
        <button className="primary" disabled={!chosen.size || !pid || sending || !data.status?.blender} onClick={run}>{sending ? "送信中…" : `${chosen.size} 案を生成`}</button>
      </div>
      <p className="note">言葉での指示からの設計は、まだ使えません（Phase 2 で Claude Code につなぐ予定です）。</p>
    </div>
  );
}
