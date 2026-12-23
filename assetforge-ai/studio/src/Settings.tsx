import { useState } from "react";
import type { Ctx } from "./App";
import { api, type Status } from "./api";

const gb = (n: number) => `${(n / 1e9).toFixed(1)} GB`;

export function Settings({ data, reload, fail, onStatus }: Ctx & { onStatus: (s: Status) => void }) {
  const s = data.status;
  const [path, setPath] = useState<string | null>(null);
  const [name, setName] = useState("");
  const [world, setWorld] = useState("");
  const value = path ?? s?.manual_path ?? "";
  const save = (v: string | null) => api.setBlender(v).then((r) => { onStatus(r); setPath(null); }).catch(fail);
  return (
    <div className="page settings">
      <h2>Blender</h2>
      {s && <dl>
        <dt>使っている Blender</dt><dd>{s.blender ? `${s.blender.version}（${s.blender.source}）` : "見つかりません"}</dd>
        <dt>場所</dt><dd>{s.blender?.path ?? "—"}</dd>
        <dt>計算装置</dt><dd>{s.device === "CPU" ? "CPU（GPU が使えないため）" : s.device ?? "—"}</dd>
        <dt>隔離</dt><dd>{s.sandbox === "none" ? "なし" : s.sandbox}</dd>
        <dt>生成物の容量</dt><dd>{gb(s.data_bytes)}（ディスクの空き {gb(s.disk_free)}）</dd>
      </dl>}
      <div className="form-row">
        <label className="wide">実行ファイルの場所（空なら自動検出）<input value={value} placeholder="/Applications/Blender.app/Contents/MacOS/Blender" onChange={(e) => setPath(e.target.value)} /></label>
        <button onClick={() => save(value.trim() || null)}>保存</button>
      </div>
      <h2>プロジェクト</h2>
      <ul className="plain">{data.projects.map((p) => <li key={p.id}><strong>{p.name}</strong>　アセット {p.assets} 個<br /><small>{p.world}</small></li>)}</ul>
      <div className="form-row">
        <label>名前<input value={name} onChange={(e) => setName(e.target.value)} /></label>
        <label className="wide">世界観<input value={world} onChange={(e) => setWorld(e.target.value)} /></label>
        <button disabled={!name.trim()} onClick={() => api.addProject(name.trim(), world).then(() => { setName(""); setWorld(""); return reload(); }).catch(fail)}>追加</button>
      </div>
      <h2>コンポーネント</h2>
      <table><thead><tr><th>名前</th><th>ID</th><th>版</th><th>検証</th></tr></thead>
        <tbody>{data.catalog?.components.map((c) => <tr key={c.id}><td>{c.title}</td><td><code>{c.id}</code></td><td>{c.version}</td><td>{c.validated ? "合格" : "未検証"}</td></tr>)}</tbody></table>
    </div>
  );
}
