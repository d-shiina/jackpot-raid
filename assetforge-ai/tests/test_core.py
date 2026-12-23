"""Blender を使わない部分：輪郭の計算、仕様、Blender の検出、履歴、品質判定。"""
import json
import math
import struct
from pathlib import Path

import pytest

from afengine import poly as P
from assetforge import blender, inspector, specs
from assetforge.registry import Registry


def test_offset_moves_outward_by_the_given_distance():
    sq = P.rect(2, 2)
    assert P.area(sq) == pytest.approx(4)
    assert P.area(P.offset(sq, .5)) == pytest.approx(9)
    assert P.area(P.offset(sq, -.5)) == pytest.approx(1)


def test_shapes_are_counter_clockwise():
    for shape in (P.circle(1), P.rrect(2, 1, .2), P.chamfer_rect(2, 1, .2), P.gear(12, 1, .2), P.arch(1, 2), P.arch(1, 2, pointed=.3)):
        assert P.area(P.ccw(shape)) > 0
        assert len(set(shape)) == len(shape)


def test_resample_spacing_is_even():
    pts = P.resample([(0, 0), (1, 0), (1, 1)], .25)
    gaps = [math.dist(a, b) for a, b in zip(pts, pts[1:])]
    assert len(pts) == 9 and max(gaps) == pytest.approx(.25) and pts[-1] == pytest.approx((1, 1))


def test_spec_validation(spec, catalog):
    specs.validate(spec, catalog)
    for patch in ({"parts": {"lever": {"params": {"length": 9}}}}, {"parts": {"lever": {"params": {"nope": 1}}}}, {"parts": {"lever": {"component": "x.y"}}},
                  {"materials": {"primary": {"preset": "plastic"}}}, {"glow": {"glow_main": {"strength": -1}}}, {"detail": {"density": 5}}, {"id": "../x"}, {"schema": "other"}):
        with pytest.raises(specs.SpecError):
            specs.validate(specs.merge(spec, patch), catalog)


def test_merge_and_diff_touch_only_the_patch(spec):
    before = json.dumps(spec)
    out = specs.merge(spec, {"parts": {"lever": {"params": {"length": .6}}}, "concept": None})
    assert json.dumps(spec) == before
    assert "concept" not in out and out["parts"]["shell"] == spec["parts"]["shell"]
    assert [d["path"] for d in specs.diff(spec, out)] == ["concept", "parts.lever.params.length"]


def _fake(path: Path, version: str):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(f"#!/bin/sh\necho 'Blender {version}'\n")
    path.chmod(0o755)
    return str(path)


def test_locate_prefers_manual_and_never_falls_back_silently(tmp_path, monkeypatch):
    old, new = _fake(tmp_path / "a/blender", "4.2.1"), _fake(tmp_path / "b/blender", "5.1.2")
    monkeypatch.delenv("ASSETFORGE_BLENDER", raising=False)
    monkeypatch.setattr(blender.shutil, "which", lambda _n: old)
    monkeypatch.setattr(blender, "candidates", lambda: [new, str(tmp_path / "missing")])
    assert blender.locate().version == "5.1.2"
    assert blender.locate(old).source == "手動指定"
    assert blender.locate(str(tmp_path / "missing")) is None
    monkeypatch.setenv("ASSETFORGE_BLENDER", old)
    assert blender.locate().version == "4.2.1"


def test_old_blender_is_reported_as_unsupported(tmp_path):
    assert blender.probe(_fake(tmp_path / "blender", "3.6.0"), "x").supported is False


def test_candidates_cover_each_os(tmp_path, monkeypatch):
    seen = []
    monkeypatch.setattr(blender.glob, "glob", lambda p: seen.append(p) or [])
    for system, word in (("Darwin", "Blender.app/Contents/MacOS"), ("Windows", "blender.exe"), ("Linux", "/usr/bin/blender")):
        seen.clear()
        blender.candidates(system, tmp_path)
        assert any(word in s for s in seen), system


def test_child_process_gets_no_secrets(data, tmp_path, monkeypatch):
    monkeypatch.setenv("ANTHROPIC_API_KEY", "secret")
    _, env, _ = blender.command("/x/blender", tmp_path)
    assert "secret" not in env.values()


def test_registry_versions_and_adoption(tmp_path, spec):
    r = Registry(tmp_path)
    a = r.add_asset(r.add_project("p")["id"], "t", "slot_cabinet")
    v1, v2 = r.add_version(a["id"], spec, "draft"), r.add_version(a["id"], spec, "draft", note="2")
    assert [v["number"] for v in r.versions(a["id"])] == [2, 1]
    with pytest.raises(ValueError):
        r.decide(v1["id"], "adopted")
    for v in (v1, v2):
        r.finish_version(v["id"], "done")
        r.decide(v["id"], "adopted")
    assert r.asset(a["id"])["adopted_version"] == v2["id"] and r.version(v1["id"])["decision"] == "pending"
    r.decide(v1["id"], "adopted")   # 以前の版へ戻せる
    assert r.asset(a["id"])["adopted_version"] == v1["id"]
    r.decide(v1["id"], "rejected")
    assert r.asset(a["id"])["adopted_version"] is None


def report(**over):
    names = ["Shell", "Core", *inspector.REQUIRED["slot_cabinet"], "Glow_Crown"]
    mesh = dict(vertices=100, triangles=200, boundary_edges=0, multi_face_edges=0, loose_vertices=0, flipped_edges=0, zero_area_faces=0, duplicate_vertices=0,
                uv_range=[0, 1], materials=["M_shell"])
    base = dict(topology={n: dict(mesh) for n in names}, atlas=dict(shell=dict(uv_fill=.6, pixels=2048)),
                reimport=dict(triangles=90000, vertices=9, dimensions=[1, 1, 2.5], min=[0, 0, 0], materials=["M_shell"], images=[dict(name="a", size=[2048, 2048])], unapplied_scale={},
                              missing_nodes=[], animations=list(inspector.REQUIRED_ANIM["slot_cabinet"]), pivots={k: list(v) for k, v in inspector.REEL_CENTRES.items()}))
    base["topology"]["Glow_Crown"]["uv_range"] = None
    base["reimport"].update(over)
    return base


def levels(r, spec):
    return {c["id"]: c["level"] for c in inspector.inspect(spec, r)["checks"]}


def test_inspector_accepts_a_good_asset(spec):
    got = inspector.inspect(spec, report())
    assert got["usable"] and got["counts"]["warn"] == 0


def test_inspector_finds_problems(spec):
    r = report(triangles=500_000, missing_nodes=["Lever"], animations=[], pivots={"Reel_L": [0, 0, 0]})
    r["topology"]["Shell"].update(flipped_edges=3, uv_range=[-.5, 1])
    del r["topology"]["Btn_Ultimate"]
    got = levels(r, spec)
    assert {k for k, v in got.items() if v == "fail"} == {"triangles", "roundtrip", "animations", "interface", "normals", "uv", "moving"}


def test_open_bottoms_are_not_an_error(spec):
    r = report()
    r["topology"]["Shell"]["boundary_edges"] = 900
    assert levels(r, spec)["boundary"] == "info"


def test_read_glb_rejects_broken_files(tmp_path):
    body = json.dumps({"asset": {"version": "2.0"}}).encode().ljust(32)
    good = struct.pack("<4sII", b"glTF", 2, 20 + len(body)) + struct.pack("<I4s", len(body), b"JSON") + body
    (tmp_path / "a.glb").write_bytes(good)
    assert inspector.read_glb(tmp_path / "a.glb")["asset"]["version"] == "2.0"
    for bad in (good[:-4], b"nope" + good[4:], b""):
        (tmp_path / "b.glb").write_bytes(bad)
        with pytest.raises(ValueError):
            inspector.read_glb(tmp_path / "b.glb")
