"""API とジョブ管理。Blender の代わりに、決まった出力をする偽物を使う。"""
import json
import threading

import pytest
from fastapi.testclient import TestClient

from assetforge import api, blender, jobs
from conftest import CATALOG, wait_for
from test_core import report


class FakeRun:
    mode = "ok"
    sandbox = "fake"

    def __init__(self, _path, folder, on_line, _timeout):
        self.folder, self.on_line, self.reason, self._stop = folder, on_line, None, threading.Event()

    def wait(self):
        self.on_line("AF|" + json.dumps(dict(kind="stage", t=0, stage="形状を生成", progress=.1)))
        if self.mode == "hang":
            self._stop.wait(10)
            return -15
        if self.mode == "fail":
            self.on_line("AF|" + json.dumps(dict(kind="error", t=0, message="わざと失敗", trace="Traceback")))
            return 3
        parts = json.loads((self.folder / "job.json").read_text())["spec"]["parts"]
        (self.folder / "report.json").write_text(json.dumps(report() | dict(
            parts=dict(core="a", lever=json.dumps(parts["lever"])), components={k: [p["component"], "1.0.0"] for k, p in parts.items()})))
        (self.folder / "asset.glb").write_bytes(b"x")
        return 0

    def stop(self, reason="cancelled"):
        self.reason = reason
        self._stop.set()


@pytest.fixture
def client(data, monkeypatch):
    FakeRun.mode = "ok"
    monkeypatch.setattr(blender, "locate", lambda manual=None: blender.BlenderInfo("/x", "5.1.2", "t", True))
    monkeypatch.setattr(jobs, "catalog", lambda info: CATALOG)
    with TestClient(api.create_app(FakeRun)) as c:
        yield c


def start(client, spec):
    pid = client.get("/api/projects").json()[0]["id"]
    return client.post("/api/generate", json=dict(project_id=pid, specs=[spec])).json()[0]


def job(client, jid):
    return next(j for j in client.get("/api/jobs").json() if j["id"] == jid)


def finished(client, jid, status):
    return wait_for(lambda: (j := job(client, jid))["status"] == status and j)


def test_generate_revise_and_decide(client, spec):
    r = start(client, spec)
    finished(client, r["job"]["id"], "done")
    vid = r["version"]["id"]
    assert "形状を生成" in client.get(f"/api/jobs/{r['job']['id']}/log").json()["text"]
    new = client.post(f"/api/versions/{vid}/revise", json=dict(patch={"parts": {"lever": {"params": {"length": .6}}}}, note="長く")).json()
    finished(client, new["job"]["id"], "done")
    v = client.get(f"/api/versions/{new['version']['id']}").json()
    assert v["number"] == 2 and v["changed_parts"] == ["lever"] and v["changes"][0]["path"] == "parts.lever.params.length"
    assert client.get("/api/assets").json()[0]["adopted_version"] is None   # 自動で採用しない
    assert client.post(f"/api/versions/{vid}/decision", json=dict(decision="adopted")).status_code == 200
    assert client.get("/api/assets").json()[0]["adopted_version"] == vid


def test_cancel_running_and_queued_then_retry(client, spec):
    FakeRun.mode = "hang"
    a, b = start(client, spec), start(client, spec)
    finished(client, a["job"]["id"], "running")
    assert client.post(f"/api/jobs/{b['job']['id']}/cancel").json()["status"] == "cancelled"
    client.post(f"/api/jobs/{a['job']['id']}/cancel")
    finished(client, a["job"]["id"], "cancelled")
    assert client.post(f"/api/jobs/{a['job']['id']}/cancel").status_code == 409
    FakeRun.mode = "ok"
    again = client.post(f"/api/jobs/{a['job']['id']}/retry").json()
    finished(client, again["id"], "done")
    assert client.get(f"/api/versions/{a['version']['id']}").json()["status"] == "done"


def test_failure_is_reported_and_next_job_runs(client, spec):
    FakeRun.mode = "fail"
    a = start(client, spec)
    assert finished(client, a["job"]["id"], "failed")["error"] == "わざと失敗"
    assert client.post(f"/api/versions/{a['version']['id']}/decision", json=dict(decision="adopted")).status_code == 409
    FakeRun.mode = "ok"
    finished(client, start(client, spec)["job"]["id"], "done")


def test_bad_requests(client, spec):
    pid = client.get("/api/projects").json()[0]["id"]
    bad = spec | {"parts": {"x": {"component": "nope"}}}
    assert client.post("/api/generate", json=dict(project_id=pid, specs=[bad])).status_code == 422
    assert client.post("/api/generate", json=dict(project_id="none", specs=[spec])).status_code == 404
    assert client.get("/api/assets").json() == []


def test_only_local_pages_can_call(client):
    assert client.get("/api/jobs", headers={"host": "evil.example"}).status_code == 403
    assert client.post("/api/projects", json=dict(name="x"), headers={"origin": "https://evil.example"}).status_code == 403


def test_files_stay_inside_the_version(client, spec):
    r = start(client, spec)
    finished(client, r["job"]["id"], "done")
    base = f"/api/versions/{r['version']['id']}/files/"
    assert client.get(base + "asset.glb").status_code == 200
    assert client.get(base + "%2e%2e/%2e%2e/assetforge.sqlite3").status_code == 404
    assert client.get(base + f"job_{r['job']['id']}.log").status_code == 404


def test_interrupted_jobs_are_marked_after_restart(data, spec):
    from assetforge.registry import Registry
    from assetforge import config
    r = Registry(config.data_dir())
    a = r.add_asset(r.add_project("p")["id"], "t", "x")
    j = r.add_job(r.add_version(a["id"], spec, "draft")["id"])
    r.update_job(j["id"], status="running")
    assert r.recover() == 1
    assert r.job(j["id"])["status"] == "interrupted" and r.version(j["version_id"])["status"] == "interrupted"

def test_same_spec_is_rebuilt_only_when_a_component_is_newer(client, spec, monkeypatch):
    r = start(client, spec)
    finished(client, r["job"]["id"], "done")
    url = f"/api/versions/{r['version']['id']}/revise"
    lever = spec["parts"]["lever"]["component"]

    def versions(newest):
        return CATALOG | dict(components=[c | dict(version=newest if c["id"] == lever else "1.0.0") for c in CATALOG["components"]])
    monkeypatch.setattr(jobs, "catalog", lambda info: versions("1.0.0"))
    assert client.post(url, json=dict(patch={})).status_code == 422
    monkeypatch.setattr(jobs, "catalog", lambda info: versions("1.0.1"))
    assert client.post(url, json=dict(patch={})).status_code == 200
