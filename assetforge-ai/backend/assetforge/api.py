"""HTTP API。このパソコンの中からだけ使う前提で、127.0.0.1 で待ち受ける。"""
from __future__ import annotations

import json
import io
from pathlib import Path
from PIL import Image
import shutil
from contextlib import asynccontextmanager
from typing import Literal
from urllib.parse import urlparse

from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import FileResponse, JSONResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

from . import blender, config, jobs, specs
from .registry import Registry

Quality = Literal["draft", "standard", "final"]
LOCAL = {"127.0.0.1", "localhost", "::1", "testserver"}


class ProjectIn(BaseModel):
    name: str = Field(min_length=1, max_length=80)
    world: str = Field("", max_length=4000)


class GenerateIn(BaseModel):
    project_id: str
    specs: list[dict] = Field(min_length=1, max_length=8)
    quality: Quality = "draft"


class ReviseIn(BaseModel):
    patch: dict
    quality: Quality = "draft"
    note: str = Field("", max_length=2000)


class DecisionIn(BaseModel):
    decision: Literal["pending", "adopted", "rejected"]
    comment: str = Field("", max_length=2000)


class BlenderIn(BaseModel):
    path: str | None = None


def create_app(runner=blender.Run) -> FastAPI:
    reg = Registry(config.data_dir())
    mgr = jobs.JobManager(reg, runner)

    @asynccontextmanager
    async def life(_app):
        if not reg.projects():
            reg.add_project("JACKPOT RAID", "「運命機関（Fate Engine）」に依存して発展した文明。古代文明と魔導技術の融合。")
        mgr.start()
        yield
        mgr.stop()
        reg.close()

    app = FastAPI(title="AssetForge AI", lifespan=life)
    app.state.manager, app.state.registry = mgr, reg

    @app.middleware("http")
    async def local_only(request: Request, call_next):
        # ほかのサイトのページから、このパソコンの Blender を動かされないようにする
        host = urlparse("//" + request.headers.get("host", "")).hostname
        origin = request.headers.get("origin")
        if host not in LOCAL or (origin and urlparse(origin).hostname not in LOCAL):
            return JSONResponse({"detail": "このパソコンの中からだけ使えます"}, 403)
        return await call_next(request)

    def need_blender():
        info = mgr.blender()
        if info is None:
            raise HTTPException(409, "Blender が見つかりません。設定で実行ファイルの場所を指定してください")
        return info

    def need_version(vid):
        v = reg.version(vid)
        if v is None:
            raise HTTPException(404, "版が見つかりません")
        return v

    def check(spec):
        try:
            specs.validate(spec, jobs.catalog(need_blender()))
        except specs.SpecError as e:
            raise HTTPException(422, str(e)) from e
        except RuntimeError as e:
            raise HTTPException(500, str(e)) from e

    @app.get("/api/status")
    def status():
        info = mgr.blender()
        cat = jobs.catalog(info) if info and info.supported else None
        disk = shutil.disk_usage(reg.root)
        used = sum(p.stat().st_size for p in reg.root.rglob("*") if p.is_file())
        return dict(blender=info.dict() if info else None, manual_path=reg.setting("blender_path"), sandbox=blender.sandbox_kind(),
                    device=cat["device"] if cat else None, engine=cat["engine"] if cat else None, disk_free=disk.free, data_bytes=used)

    @app.put("/api/settings/blender")
    def set_blender(body: BlenderIn):
        if body.path:
            info = blender.probe(body.path, "手動指定")
            if info is None:
                raise HTTPException(422, "この場所の Blender を起動できませんでした")
        reg.set_setting("blender_path", body.path or None)
        return status()

    @app.get("/api/catalog")
    def get_catalog():
        return jobs.catalog(need_blender())

    @app.get("/api/presets")
    def presets():
        return [json.loads(p.read_text()) for p in sorted(config.SPECS.glob("*.json"))]

    @app.get("/api/projects")
    def projects():
        return reg.projects()

    @app.post("/api/projects")
    def add_project(body: ProjectIn):
        return reg.add_project(body.name, body.world)

    @app.get("/api/assets")
    def assets():
        return [a | {"versions": [{k: v[k] for k in ("id", "number", "parent_id", "note", "quality", "status", "decision", "comment", "created")}
                                  | {"counts": (v["inspection"] or {}).get("counts")} for v in reg.versions(a["id"])]} for a in reg.assets() if a["category"] != "sheet"]

    @app.get("/api/sheet-studio")
    @app.get("/sheets")
    def sheet_page():
        return FileResponse(Path(__file__).with_name("sheets.html"), media_type="text/html")

    @app.get("/api/sheets")
    def sheet_list():
        latest = {}
        for job in reg.jobs(limit=1000):
            latest.setdefault(job["version_id"], job)
        return [dict(id=v["id"], title=a["title"], project=a["project_id"],
                     profile=v["spec"]["profile"], status=v["status"], job=latest.get(v["id"]),
                     report=v["report"], created=v["created"])
                for a in reg.assets() if a["category"]=="sheet"
                for v in reg.versions(a["id"]) if v["spec"].get("schema")=="assetforge.sheet/1"]

    @app.post("/api/sheets/{profile}")
    async def sheet_upload(profile: Literal["mol","moss"], project_id: str, request: Request):
        if project_id not in {p["id"] for p in reg.projects()}:
            raise HTTPException(404, "プロジェクトが見つかりません")
        if request.headers.get("content-type") != "image/png":
            raise HTTPException(415, "PNG を指定してください")
        body = bytearray()
        async for chunk in request.stream():
            if len(body)+len(chunk) > 16*1024*1024:
                raise HTTPException(413, "PNG は 16 MB までです")
            body.extend(chunk)
        try:
            with Image.open(io.BytesIO(body), formats=["PNG"]) as im:
                if im.size != (1536,1024) or im.is_animated:
                    raise HTTPException(422,"1536 × 1024 の静止画が必要です")
                im.load()
                clean = io.BytesIO()
                im.convert("RGBA").save(clean, format="PNG")
        except (OSError, ValueError, Image.DecompressionBombError) as exc:
            raise HTTPException(422, "PNG を読み込めません") from exc
        need_blender()
        title = "モル" if profile=="mol" else "モスリム"
        a = reg.add_asset(project_id, title, "sheet")
        v = reg.add_version(a["id"], dict(schema="assetforge.sheet/1", profile=profile),
                            "final", note="四面図から生成")
        (reg.dir(v["id"]) / "sheet.png").write_bytes(clean.getvalue())
        return mgr.submit(v["id"])

    @app.post("/api/generate")
    def generate(body: GenerateIn):
        if body.project_id not in {p["id"] for p in reg.projects()}:
            raise HTTPException(404, "プロジェクトが見つかりません")
        for s in body.specs:
            if s.get("category")=="sheet":
                raise HTTPException(422, "四面図タブを使ってください")
            check(s)
        out = []
        for s in body.specs:
            asset = reg.add_asset(body.project_id, s.get("title") or s["id"], s.get("category", "default"))
            v = reg.add_version(asset["id"], s, body.quality, note="最初の生成")
            out.append(dict(asset=asset, version=v, job=mgr.submit(v["id"])))
        return out

    @app.get("/api/versions/{vid}")
    def version(vid: str):
        v = need_version(vid)
        parent = reg.version(v["parent_id"]) if v["parent_id"] else None
        v["changes"] = specs.diff(parent["spec"], v["spec"]) if parent else []
        if parent and parent.get("report") and v.get("report"):
            a, b = parent["report"]["parts"], v["report"]["parts"]
            v["changed_parts"] = sorted(k for k in set(a) | set(b) if a.get(k) != b.get(k))
        return v

    def outdated(v) -> bool:
        """作ったあとに部品の版が上がっていれば、仕様が同じでも作り直せる。"""
        now = {c["id"]: c.get("version") for c in jobs.catalog(need_blender())["components"]}
        return any(now.get(cid, ver) != ver for cid, ver in ((v.get("report") or {}).get("components") or {}).values())

    @app.post("/api/versions/{vid}/revise")
    def revise(vid: str, body: ReviseIn):
        v = need_version(vid)
        spec = specs.merge(v["spec"], body.patch)
        if spec == v["spec"] and body.quality == v["quality"] and not outdated(v):
            raise HTTPException(422, "変更がありません")
        check(spec)
        new = reg.add_version(v["asset_id"], spec, body.quality, vid, body.note)
        return dict(version=new, job=mgr.submit(new["id"]))

    @app.post("/api/versions/{vid}/decision")
    def decide(vid: str, body: DecisionIn):
        need_version(vid)
        try:
            return reg.decide(vid, body.decision, body.comment)
        except ValueError as e:
            raise HTTPException(409, str(e)) from e

    @app.get("/api/versions/{vid}/files/{path:path}")
    def files(vid: str, path: str):
        need_version(vid)
        base = reg.dir(vid).resolve()
        target = (base / path).resolve()
        if not target.is_relative_to(base) or not target.is_file():
            raise HTTPException(404, "ファイルがありません")
        kinds = {".glb": "model/gltf-binary", ".png": "image/png", ".json": "application/json", ".blend": "application/octet-stream"}
        if target.suffix not in kinds:
            raise HTTPException(404, "ファイルがありません")
        return FileResponse(target, media_type=kinds[target.suffix])

    @app.get("/api/jobs")
    def list_jobs():
        return reg.jobs()

    @app.get("/api/jobs/{jid}/log")
    def job_log(jid: str, after: int = 0):
        job = reg.job(jid)
        if job is None:
            raise HTTPException(404, "ジョブが見つかりません")
        path = mgr.log_path(job)
        if not path.exists():
            return dict(text="", next=0)
        with open(path, "rb") as f:
            f.seek(max(0, after))
            data = f.read(400_000)
        # 途中で切れた文字は次回へ回す
        cut = data.rfind(b"\n") + 1
        return dict(text=data[:cut].decode("utf-8", "replace"), next=max(0, after) + cut)

    @app.post("/api/jobs/{jid}/cancel")
    def cancel(jid: str):
        if not mgr.cancel(jid):
            raise HTTPException(409, "このジョブは止められません（すでに終わっています）")
        return reg.job(jid)

    @app.post("/api/jobs/{jid}/retry")
    def retry(jid: str):
        job = reg.job(jid)
        if job is None or job["status"] not in ("failed", "cancelled", "interrupted"):
            raise HTTPException(409, "失敗・中断したジョブだけをやり直せます")
        reg.finish_version(job["version_id"], "queued")
        return mgr.submit(job["version_id"])

    if config.STUDIO_DIST.exists():
        app.mount("/", StaticFiles(directory=config.STUDIO_DIST, html=True), name="studio")
    else:
        @app.get("/")
        def sheets_home():
            return RedirectResponse("/sheets")
    return app

