"""Asset Registry：アセット・版・ジョブ・判断の記録（SQLite）。"""
from __future__ import annotations

import json
import sqlite3
import threading
import uuid
from datetime import datetime, timezone
from pathlib import Path

SCHEMA = """
CREATE TABLE IF NOT EXISTS projects(id TEXT PRIMARY KEY, name TEXT NOT NULL, world TEXT NOT NULL DEFAULT '', created TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS assets(id TEXT PRIMARY KEY, project_id TEXT NOT NULL REFERENCES projects(id), title TEXT NOT NULL, category TEXT NOT NULL,
  adopted_version TEXT, created TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS versions(id TEXT PRIMARY KEY, asset_id TEXT NOT NULL REFERENCES assets(id), number INTEGER NOT NULL, parent_id TEXT,
  spec TEXT NOT NULL, note TEXT NOT NULL DEFAULT '', quality TEXT NOT NULL, status TEXT NOT NULL, decision TEXT NOT NULL DEFAULT 'pending',
  comment TEXT NOT NULL DEFAULT '', report TEXT, inspection TEXT, created TEXT NOT NULL, UNIQUE(asset_id, number));
CREATE TABLE IF NOT EXISTS jobs(id TEXT PRIMARY KEY, version_id TEXT NOT NULL REFERENCES versions(id), status TEXT NOT NULL, stage TEXT NOT NULL DEFAULT '',
  progress REAL NOT NULL DEFAULT 0, error TEXT, sandbox TEXT, created TEXT NOT NULL, started TEXT, finished TEXT);
CREATE TABLE IF NOT EXISTS settings(key TEXT PRIMARY KEY, value TEXT NOT NULL);
"""


def now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def new_id():
    return uuid.uuid4().hex[:12]


class Registry:
    def __init__(self, root: Path):
        self.root = root
        self.files = root / "versions"
        self.files.mkdir(parents=True, exist_ok=True)
        self._lock = threading.RLock()
        self._db = sqlite3.connect(root / "assetforge.sqlite3", check_same_thread=False)
        self._db.row_factory = sqlite3.Row
        self._db.execute("PRAGMA foreign_keys=ON")
        self._db.executescript(SCHEMA)

    def close(self):
        self._db.close()

    def _all(self, sql, *a):
        with self._lock:
            return [self._row(r) for r in self._db.execute(sql, a)]

    def _one(self, sql, *a):
        rows = self._all(sql, *a)
        return rows[0] if rows else None

    def _run(self, sql, *a):
        with self._lock, self._db:
            return self._db.execute(sql, a).rowcount

    @staticmethod
    def _row(r):
        d = dict(r)
        for k in ("spec", "report", "inspection"):
            if d.get(k):
                d[k] = json.loads(d[k])
        return d

    # 設定
    def setting(self, key, default=None):
        r = self._one("SELECT value FROM settings WHERE key=?", key)
        return r["value"] if r else default

    def set_setting(self, key, value):
        if value is None:
            self._run("DELETE FROM settings WHERE key=?", key)
        else:
            self._run("INSERT INTO settings VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value", key, value)

    # プロジェクトとアセット
    def add_project(self, name, world=""):
        pid = new_id()
        self._run("INSERT INTO projects VALUES(?,?,?,?)", pid, name, world, now())
        return self._one("SELECT * FROM projects WHERE id=?", pid)

    def projects(self):
        return self._all("SELECT p.*, (SELECT count(*) FROM assets a WHERE a.project_id=p.id) AS assets FROM projects p ORDER BY created")

    def add_asset(self, project_id, title, category):
        aid = new_id()
        self._run("INSERT INTO assets VALUES(?,?,?,?,NULL,?)", aid, project_id, title, category, now())
        return self.asset(aid)

    def asset(self, aid):
        return self._one("SELECT * FROM assets WHERE id=?", aid)

    def assets(self):
        return self._all("SELECT * FROM assets ORDER BY created DESC")

    # 版。上書きはしない。直すたびに新しい番号を足す
    def add_version(self, asset_id, spec, quality, parent_id=None, note=""):
        vid = new_id()
        with self._lock, self._db:
            n = self._db.execute("SELECT coalesce(max(number),0)+1 FROM versions WHERE asset_id=?", (asset_id,)).fetchone()[0]
            self._db.execute("INSERT INTO versions(id,asset_id,number,parent_id,spec,note,quality,status,created) VALUES(?,?,?,?,?,?,?,'queued',?)",
                             (vid, asset_id, n, parent_id, json.dumps(spec, ensure_ascii=False), note, quality, now()))
        self.dir(vid).mkdir(parents=True)
        return self.version(vid)

    def dir(self, vid) -> Path:
        return self.files / vid

    def version(self, vid):
        return self._one("SELECT * FROM versions WHERE id=?", vid)

    def versions(self, asset_id):
        return self._all("SELECT * FROM versions WHERE asset_id=? ORDER BY number DESC", asset_id)

    def finish_version(self, vid, status, report=None, inspection=None):
        enc = lambda v: json.dumps(v, ensure_ascii=False) if v is not None else None
        self._run("UPDATE versions SET status=?, report=?, inspection=? WHERE id=?", status, enc(report), enc(inspection), vid)

    def decide(self, vid, decision, comment=""):
        """採用・却下はユーザーの操作だけで決まる。採用はアセットごとに 1 つ。"""
        if decision not in ("pending", "adopted", "rejected"):
            raise ValueError(decision)
        v = self.version(vid)
        if decision == "adopted" and v["status"] != "done":
            raise ValueError("完成していない版は採用できません")
        with self._lock, self._db:
            if decision == "adopted":
                self._db.execute("UPDATE versions SET decision='pending' WHERE asset_id=? AND decision='adopted'", (v["asset_id"],))
                self._db.execute("UPDATE assets SET adopted_version=? WHERE id=?", (vid, v["asset_id"]))
            else:
                self._db.execute("UPDATE assets SET adopted_version=NULL WHERE id=? AND adopted_version=?", (v["asset_id"], vid))
            self._db.execute("UPDATE versions SET decision=?, comment=? WHERE id=?", (decision, comment, vid))
        return self.version(vid)

    # ジョブ
    def add_job(self, version_id):
        jid = new_id()
        self._run("INSERT INTO jobs(id,version_id,status,created) VALUES(?,?,'queued',?)", jid, version_id, now())
        return self.job(jid)

    def job(self, jid):
        return self._one("SELECT * FROM jobs WHERE id=?", jid)

    def jobs(self, limit=60):
        return self._all("SELECT j.*, v.asset_id, v.number, v.quality, a.title, a.category FROM jobs j JOIN versions v ON v.id=j.version_id JOIN assets a ON a.id=v.asset_id "
                         "ORDER BY j.created DESC, j.rowid DESC LIMIT ?", limit)

    def update_job(self, jid, **kw):
        self._run(f"UPDATE jobs SET {', '.join(k + '=?' for k in kw)} WHERE id=?", *kw.values(), jid)

    def recover(self):
        """前回の終了で途切れたジョブを「中断」にする。再実行はユーザーが選ぶ。"""
        self._run("UPDATE versions SET status='interrupted' WHERE id IN (SELECT version_id FROM jobs WHERE status IN ('queued','running'))")
        return self._run("UPDATE jobs SET status='interrupted', finished=? WHERE status IN ('queued','running')", now())

