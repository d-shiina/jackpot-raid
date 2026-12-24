"""Job Manager：生成ジョブを 1 件ずつ順番に実行する（GPU を取り合わないため）。"""
from __future__ import annotations

import hashlib
import json
import queue
import shutil
import threading
from pathlib import Path

from . import blender, config, inspector, sheet
from .registry import Registry, now

MIN_FREE_BYTES = 2 * 1024 ** 3


class JobManager:
    def __init__(self, registry: Registry, runner=blender.Run):
        self._closing = False
        self.reg, self._runner = registry, runner
        self._queue: queue.Queue[str | None] = queue.Queue()
        self._lock = threading.Lock()
        self._current: tuple[str, object] | None = None
        self._cancelled: set[str] = set()
        self._thread: threading.Thread | None = None

    def start(self):
        self.reg.recover()
        self._thread = threading.Thread(target=self._loop, name="assetforge-jobs", daemon=True)
        self._thread.start()

    def stop(self):
        self._closing = True
        self._queue.put(None)
        with self._lock:
            if self._current:
                self._current[1].stop("shutdown")
        if self._thread:
            self._thread.join(10)

    def blender(self) -> blender.BlenderInfo | None:
        return blender.locate(self.reg.setting("blender_path"))

    def submit(self, version_id: str) -> dict:
        job = self.reg.add_job(version_id)
        self._queue.put(job["id"])
        return job

    def cancel(self, job_id: str) -> bool:
        with self._lock:
            job = self.reg.job(job_id)
            if job is None or job["status"] not in ("queued", "running"):
                return False
            self._cancelled.add(job_id)
            if self._current and self._current[0] == job_id:
                self._current[1].stop("cancelled")
            elif job["status"] == "queued":
                self._finish(job, "cancelled", None)
        return True

    def log_path(self, job: dict) -> Path:
        return self.reg.dir(job["version_id"]) / f"job_{job['id']}.log"

    def _finish(self, job, status, error):
        self.reg.update_job(job["id"], status=status, error=error, finished=now())
        if status != "done":
            self.reg.finish_version(job["version_id"], status)

    def _loop(self):
        while (jid := self._queue.get()) is not None:
            job = self.reg.job(jid)
            if job is None or job["status"] != "queued":
                continue
            try:
                self._execute(job)
            except Exception as e:  # noqa: BLE001  1 件の失敗で、残りのジョブを止めない
                self._finish(job, "failed", f"{type(e).__name__}: {e}")

    def _sheet(self, job, version, folder, info):
        jid = job["id"]
        stages = ["四面図の切り出し", "立体の生成", "彫刻・軽量化", "基準の描画",
                  "輪郭の補正", "補正結果の比較", "無着色の検査"]
        index = 0
        reason = None

        def execute(script, load, flags, location):
            nonlocal index, reason
            prepared = sheet.stage_command(info.path, folder, script, load, flags, location)
            with self.log_path(job).open("a", encoding="utf8") as log:
                with self._lock:
                    if jid in self._cancelled or self._closing:
                        reason = "cancelled" if jid in self._cancelled else "shutdown"
                        raise InterruptedError
                    run = self._runner(info.path, folder, lambda line: print(line, file=log),
                                       3600, prepared=prepared)
                    self._current = (jid,run)
                    self.reg.update_job(jid, status="running", stage=stages[index],
                                        progress=index/len(stages), sandbox=run.sandbox)
                    index += 1
                try:
                    code = run.wait()
                finally:
                    with self._lock:
                        self._current = None
                reason = run.reason
                if reason or code:
                    raise RuntimeError(f"{script}: {reason or code}")

        self.reg.finish_version(version["id"], "running")
        self.reg.update_job(jid, started=now())
        try:
            report = sheet.generate(version["spec"]["profile"], folder, execute)
        except (InterruptedError, RuntimeError):
            if reason in ("cancelled", "shutdown"):
                return self._finish(job, "cancelled" if reason=="cancelled" else "interrupted", None)
            raise
        with self._lock:
            if jid in self._cancelled:
                return self._finish(job, "cancelled", None)
            if not (folder / "asset.glb").is_file():
                raise ValueError("GLB がありません")
            self.reg.finish_version(version["id"], "done", report)
            self.reg.update_job(jid, status="done", progress=1.0, stage="完了", finished=now())

    def _execute(self, job):
        info = self.blender()
        if info is None:
            return self._finish(job, "failed", "Blender が見つかりません。設定で実行ファイルの場所を指定してください")
        if not info.supported:
            return self._finish(job, "failed", f"Blender {info.version} は古すぎます（{'.'.join(map(str, blender.MIN_VERSION))} 以上が必要）")
        if shutil.disk_usage(self.reg.root).free < MIN_FREE_BYTES:
            return self._finish(job, "failed", "ディスクの空きが 2GB を切っています")
        version = self.reg.version(job["version_id"])
        folder = self.reg.dir(version["id"])
        if version["spec"].get("schema") == "assetforge.sheet/1":
            return self._sheet(job, version, folder, info)
        (folder / "job.json").write_text(json.dumps(dict(action="generate", spec=version["spec"], quality=version["quality"]), ensure_ascii=False))
        failure: dict = {}
        with open(self.log_path(job), "a", encoding="utf-8") as log:
            def on_line(line):
                if not line.startswith("AF|"):
                    log.write(line + "\n")
                    return
                e = json.loads(line[3:])
                if e["kind"] == "stage":
                    self.reg.update_job(job["id"], stage=e["stage"], progress=e["progress"])
                    log.write(f"[{e['t']:6.1f}s] ■ {e['stage']}\n")
                elif e["kind"] == "error":
                    failure.update(e)
                    log.write(e["trace"] + "\n")
                else:
                    log.write(f"[{e['t']:6.1f}s] {e.get('message') or '保存 ' + e.get('file', '')}\n")
                log.flush()
            with self._lock:
                if job["id"] in self._cancelled:
                    return self._finish(job, "cancelled", None)
                run = self._runner(info.path, folder, on_line, config.JOB_TIMEOUT[version["quality"]])
                self._current = (job["id"], run)
                self.reg.update_job(job["id"], status="running", started=now(), sandbox=run.sandbox)
                self.reg.finish_version(version["id"], "running")
            try:
                code = run.wait()
            finally:
                with self._lock:
                    self._current = None
        if run.reason == "cancelled":
            return self._finish(job, "cancelled", None)
        if run.reason == "shutdown":
            return self._finish(job, "interrupted", "アプリの終了で中断しました")
        if run.reason == "timeout":
            return self._finish(job, "failed", "制限時間を超えたため止めました")
        report_file = folder / "report.json"
        if code != 0 or not report_file.exists() or not (folder / "asset.glb").exists():
            return self._finish(job, "failed", failure.get("message") or f"Blender が異常終了しました（終了コード {code}）")
        report = json.loads(report_file.read_text())
        result = inspector.inspect(version["spec"], report, folder / "asset.glb")
        self.reg.finish_version(version["id"], "done", report, result)
        self.reg.update_job(job["id"], status="done", progress=1.0, stage="完了", finished=now())


_catalog_lock = threading.Lock()


def engine_fingerprint() -> str:
    h = hashlib.sha256()
    for p in sorted(config.ENGINE.rglob("*.py")):
        h.update(p.read_bytes())
    return h.hexdigest()[:16]


def run_utility(info: blender.BlenderInfo, action: str, timeout=300) -> Path:
    """部品の一覧づくりと検証。結果のフォルダを返す。"""
    folder = config.data_dir() / "utility" / action
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "job.json").write_text(json.dumps(dict(action=action)))
    lines: list[str] = []
    code = blender.Run(info.path, folder, lines.append, timeout).wait()
    (folder / "log.txt").write_text("\n".join(lines))
    if code != 0:
        raise RuntimeError(f"{action} に失敗しました（終了コード {code}）。{folder / 'log.txt'} を見てください")
    return folder


def catalog(info: blender.BlenderInfo) -> dict:
    """エンジンか Blender が変わったときだけ作り直す。"""
    key = f"{engine_fingerprint()}-{info.version}"
    cache = config.data_dir() / "catalog.json"
    with _catalog_lock:
        if cache.exists():
            data = json.loads(cache.read_text())
            if data.get("key") == key:
                return data
        data = json.loads((run_utility(info, "catalog") / "catalog.json").read_text()) | {"key": key}
        check = config.ENGINE / "validation.json"
        results = json.loads(check.read_text())["results"] if check.exists() else {}
        for c in data["components"]:
            r = results.get(c["id"])
            c["validated"] = bool(r and r["ok"] and r["version"] == c["version"])
        cache.write_text(json.dumps(data, ensure_ascii=False))
        return data

