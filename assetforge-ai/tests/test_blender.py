"""本物の Blender を起動するテスト。Blender が無い環境では飛ばす。"""
import json

import pytest

from assetforge import blender, config, inspector

INFO = blender.locate()
pytestmark = [pytest.mark.blender, pytest.mark.skipif(INFO is None or not INFO.supported, reason="Blender がありません")]


def run(folder, job, timeout=240):
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "job.json").write_text(json.dumps(job))
    lines = []
    r = blender.Run(INFO.path, folder, lines.append, timeout)
    return r.wait(), lines, r


def gear(radius=.2, density=1.0):
    return dict(schema="assetforge.spec/1", id="test_gear", title="歯車", category="machine", seed=3, detail=dict(density=density), glow={},
                parts=dict(gear=dict(component="detail.gear", params=dict(radius=radius)), rivets=dict(component="detail.rivet_path", params={})),
                materials=dict(metal=dict(preset="aged_brass", overrides={})))


def test_small_asset_from_spec_to_glb(data, tmp_path):
    results = []
    for name, spec in (("a", gear()), ("b", gear()), ("c", gear(.3))):
        code, lines, _ = run(tmp_path / name, dict(action="generate", spec=spec, quality="draft", views=["hero:studio"]))
        assert code == 0, "\n".join(lines[-15:])
        results.append(json.loads((tmp_path / name / "report.json").read_text()))
    a, b, c = results
    assert a["parts"] == b["parts"]                       # 同じ仕様なら同じ形
    assert a["parts"]["gear"] != c["parts"]["gear"]
    assert a["parts"]["rivets"] == c["parts"]["rivets"]   # 変えていない部品は同じ
    got = inspector.inspect(gear(), a, tmp_path / "a/asset.glb")
    assert got["usable"], [x for x in got["checks"] if x["level"] == "fail"]
    assert (tmp_path / "a/renders/hero_studio.png").stat().st_size > 10_000
    assert (tmp_path / "a/asset.blend").exists()


@pytest.mark.skipif(blender.sandbox_kind() == "none", reason="この OS には隔離の仕組みがありません")
def test_sandbox_blocks_network_and_files(data, tmp_path, monkeypatch):
    """生成コードの代わりに、わざと外へ出ようとするコードを動かす。"""
    engine = tmp_path / "engine"
    engine.mkdir()
    secret = config.ROOT / "README.md"
    outside = tmp_path / "outside.txt"
    (engine / "run_job.py").write_text(f"""
import socket
def attempt(name, fn):
    try:
        fn(); print("LEAK", name)
    except PermissionError:
        print("BLOCKED", name)
    except OSError as e:
        print("LEAK", name, e)
attempt("read", lambda: open({str(secret)!r}).read())
attempt("write", lambda: open({str(outside)!r}, "w"))
attempt("net", lambda: socket.create_connection(("127.0.0.1", 9), 2))
""")
    assert secret.exists()
    monkeypatch.setattr(config, "ENGINE", engine)
    code, lines, _ = run(tmp_path / "job", {}, 60)
    text = "\n".join(lines)
    assert code == 0 and "LEAK" not in text and text.count("BLOCKED") == 3 and not outside.exists(), text


def test_timeout_stops_blender(data, tmp_path, monkeypatch):
    engine = tmp_path / "engine"
    engine.mkdir()
    (engine / "run_job.py").write_text("import time\ntime.sleep(60)\n")
    monkeypatch.setattr(config, "ENGINE", engine)
    code, _, r = run(tmp_path / "job", {}, 4)
    assert r.reason == "timeout" and code != 0
