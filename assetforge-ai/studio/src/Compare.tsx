import { useMemo, useState } from "react";
import type { Ctx } from "./App";
import { api, DECISION, fileUrl, MODES, QUALITY, VIEWS, type Decision } from "./api";

const SHOTS = ["hero_studio", "front_studio", "side_studio", "back_studio", "play_game", "hero_rush"];
const label = (s: string) => { const [v, m] = s.split("_"); return `${VIEWS[v]}・${MODES[m]}`; };

export function Compare({ data, reload, open, fail }: Ctx) {
  const latest = useMemo(() => data.assets.flatMap((a) => { const v = a.versions.find((x) => x.status === "done"); return v ? [v.id] : []; }).slice(0, 3).reverse(), [data.assets]);
  const [picked, setPicked] = useState<string[] | null>(null);
  const [shot, setShot] = useState("hero_studio");
  const all = data.assets.flatMap((a) => a.versions.filter((v) => v.status === "done").map((v) => ({ ...v, title: a.title, asset: a.id })));
  const ids = (picked ?? latest).filter((id) => all.some((v) => v.id === id));
  const toggle = (id: string) => setPicked(ids.includes(id) ? ids.filter((x) => x !== id) : [...ids, id].slice(-4));
  const decide = (id: string, d: Decision, c: string) => api.decide(id, d, c).then(reload).catch(fail);
  if (!all.length) return <div className="page"><h2>候補の比較</h2><p className="lead">比べられる完成品がまだありません。</p></div>;
  return (
    <div className="compare">
      <div className="compare-bar">
        <div className="seg">{SHOTS.map((s) => <button key={s} aria-pressed={s === shot} onClick={() => setShot(s)}>{label(s)}</button>)}</div>
        <details><summary>比べる候補を選ぶ（{ids.length} / 4）</summary>
          <div className="pop">{all.map((v) => <label key={v.id}><input type="checkbox" checked={ids.includes(v.id)} onChange={() => toggle(v.id)} />{v.title} v{v.number}（{QUALITY[v.quality]}）</label>)}</div></details>
        <span className="note">どれも同じカメラ・同じ照明・同じ距離で撮っています</span>
      </div>
      <div className="cards" style={{ gridTemplateColumns: `repeat(${Math.max(1, ids.length)}, minmax(0, 1fr))` }}>
        {ids.map((id) => { const v = all.find((x) => x.id === id)!; return (
          <figure key={id} data-decision={v.decision}>
            <button className="shot" onClick={() => open(v.asset, v.id)} title="3D で見る"><img src={fileUrl(id, `renders/${shot}.png`)} alt={`${v.title}（${label(shot)}）`} /></button>
            <figcaption>
              <strong>{v.title} <em>v{v.number}</em></strong>
              <span>{QUALITY[v.quality]}　{DECISION[v.decision]}{v.counts && `　要修正 ${v.counts.fail}・注意 ${v.counts.warn}`}</span>
              <div className="actions">
                <button className="primary" disabled={v.decision === "adopted"} onClick={() => decide(id, "adopted", v.comment)}>採用</button>
                <button disabled={v.decision === "rejected"} onClick={() => decide(id, "rejected", v.comment)}>却下</button>
                {v.decision !== "pending" && <button onClick={() => decide(id, "pending", v.comment)}>判断を取り消す</button>}
              </div>
            </figcaption>
          </figure>); })}
      </div>
    </div>
  );
}
