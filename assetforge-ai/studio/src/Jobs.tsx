import { useEffect, useRef, useState } from "react";
import type { Ctx } from "./App";
import { api, QUALITY, STATUS } from "./api";

const span = (a: string | null, b: string | null) => {
  if (!a) return "";
  const s = Math.max(0, Math.round(((b ? Date.parse(b) : Date.now()) - Date.parse(a)) / 1000));
  return s < 60 ? `${s} 秒` : `${Math.floor(s / 60)} 分 ${s % 60} 秒`;
};

export function Jobs({ data, reload, open, fail }: Ctx) {
  const [sel, setSel] = useState<string | null>(null);
  const job = data.jobs.find((j) => j.id === sel) ?? data.jobs.find((j) => j.status === "running") ?? data.jobs[0];
  const act = (p: Promise<unknown>) => p.then(reload).catch(fail);
  if (!data.jobs.length) return <div className="page"><h2>ジョブ</h2><p className="lead">まだジョブはありません。「生成」から始めてください。</p></div>;
  return (
    <div className="split">
      <ul className="jobs">
        {data.jobs.map((j) => (
          <li key={j.id}><button aria-current={job?.id === j.id} onClick={() => setSel(j.id)}>
            <strong>{j.title} <em>v{j.number}</em></strong>
            <span className="tag" data-status={j.status}>{STATUS[j.status]}</span>
            <small>{QUALITY[j.quality]}　{new Date(j.created).toLocaleString("ja-JP", { month: "numeric", day: "numeric", hour: "2-digit", minute: "2-digit" })}　{span(j.started, j.finished)}</small>
            {j.status === "running" && <progress max={1} value={j.progress} />}
          </button></li>
        ))}
      </ul>
      {job && <section className="job">
        <div className="job-head">
          <h2>{job.title} <em>v{job.number}</em></h2>
          <span>{STATUS[job.status]}{job.status === "running" && `：${job.stage}（${Math.round(job.progress * 100)}%）`}</span>
          <div className="actions">
            {(job.status === "running" || job.status === "queued") && <button onClick={() => act(api.cancel(job.id))}>中止</button>}
            {["failed", "cancelled", "interrupted"].includes(job.status) && <button onClick={() => act(api.retry(job.id))}>最初からやり直す</button>}
            {job.status === "done" && <button className="primary" onClick={() => open(job.asset_id, job.version_id)}>3D で見る</button>}
          </div>
        </div>
        {job.error && <p className="bad">{job.error}</p>}
        {job.sandbox && <p className="note">隔離: {job.sandbox === "none" ? "なし（この OS では、通信やファイルの制限がかかっていません）" : `${job.sandbox}（通信なし、書き込みは作業フォルダだけ）`}</p>}
        <Log key={job.id} id={job.id} live={job.status === "running" || job.status === "queued"} />
      </section>}
    </div>
  );
}

function Log({ id, live }: { id: string; live: boolean }) {
  const [text, setText] = useState("");
  const next = useRef(0);
  const box = useRef<HTMLPreElement>(null);
  useEffect(() => {
    let stop = false, timer = 0;
    const tick = async () => {
      try {
        const r = await api.log(id, next.current);
        if (stop) return;
        next.current = r.next;
        // Blender の描画の細かい行は省く。全文はログのファイルに残る
        const lines = r.text.split("\n").filter((l) => /^\[|Error|error|Traceback|File "/.test(l)).join("\n");
        if (lines) setText((t) => (t + lines + "\n").slice(-60000));
      } catch { /* 次の回で取り直す */ }
      if (!stop && live) timer = window.setTimeout(tick, 1000);
    };
    tick();
    return () => { stop = true; clearTimeout(timer); };
  }, [id, live]);
  useEffect(() => { if (box.current) box.current.scrollTop = box.current.scrollHeight; }, [text]);
  return <pre className="log" ref={box}>{text || "ログはまだありません"}</pre>;
}
