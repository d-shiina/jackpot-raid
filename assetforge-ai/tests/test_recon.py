"""四面図から作るエンジン（engine/recon）のテスト。絵は図形で描くので、学習モデルも素材もいらない。"""
import json
import os
import struct
import subprocess
import sys
from pathlib import Path

import pytest

np = pytest.importorskip("numpy")
from PIL import Image, ImageDraw

from recon import analyze, mesh, parts, segment

ROOT = Path(__file__).resolve().parents[1]
CELL = 400
# 2×2 の並び: 正面・左 / 背面・右。体は幅 200 × 奥行き 160 × 高さ 280、頭の上に玉、正面に縦に回る円筒が 2 つ。
AT = dict(front=(0, 0), left=(1, 0), back=(0, 1), right=(1, 1))
BALL = {k: (200 if k in ("front", "back") else (180 if k == "left" else 220), 70, 34) for k in AT}
REELS = {"Reel_1": (130, 190, 190, 260), "Reel_2": (210, 190, 270, 260)}


def at(k, x, y):
    return [AT[k][0] * CELL + x, AT[k][1] * CELL + y]


def circle(k, n=24):
    x, y, r = BALL[k]
    return [at(k, x + r * np.cos(t), y + r * np.sin(t)) for t in np.linspace(0, 2 * np.pi, n, endpoint=False)]


def box(k, x0, y0, x1, y1):
    return [at(k, *p) for p in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]


SPEC = dict(parts=[dict(name="Ball", points=[circle(k) for k in AT])] + [dict(name=n, spin="x", points=[box("front", *b)]) for n, b in REELS.items()])


@pytest.fixture(scope="module")
def sheet(tmp_path_factory):
    im = Image.new("RGB", (2 * CELL, 2 * CELL), (236, 235, 230))
    d = ImageDraw.Draw(im)
    for k in AT:
        half = 100 if k in ("front", "back") else 80
        d.rounded_rectangle([*at(k, 200 - half, 90), *at(k, 200 + half, 370)], 24, (150, 120, 80))
        x, y, r = BALL[k]
        d.ellipse([*at(k, x - r, y - r), *at(k, x + r, y + r)], (30, 150, 140))
    for x0, y0, x1, y1 in REELS.values():
        d.rectangle([*at("front", x0, y0), *at("front", x1, y1)], (200, 150, 40))
        d.line([*at("front", x0 + 15, y0 + 20), *at("front", x1 - 15, y1 - 20)], (90, 20, 20), 8)
    p = tmp_path_factory.mktemp("sheet") / "sheet.png"
    im.save(p)
    return p


@pytest.fixture(scope="module")
def views(sheet):
    return analyze.analyze(np.asarray(Image.open(sheet).convert("RGB"), np.float32) / 255, list(AT))


@pytest.fixture(scope="module")
def cut(views):
    masks, lost = segment.prompted(views, {p["name"]: p["points"] for p in SPEC["parts"]})
    assert not lost
    return masks, *parts.split(views, masks, SPEC)


def closed(q):
    e = np.sort(np.concatenate([q[:, [i, (i + 1) % 4]] for i in range(4)]), 1)
    e = e[e[:, 0] != e[:, 1]]
    return (np.unique(e, axis=0, return_counts=True)[1] % 2 == 0).all()


def test_locate_keeps_the_view_outside_its_frame(views):
    k, x, z = views.locate(*at("front", 200, 300))
    assert k == "front"
    assert views.locate(*at("front", 200, 395)) is None
    out = views.locate(*at("front", 200, 395), view="front")
    assert out[0] == "front" and abs(out[1] - x) <= 1 and out[2] < z


def test_polygon_is_not_flattened_by_corners_outside_the_picture(views):
    """枠の外へ出た角を捨てると、囲みが線につぶれる（台座が薄い板になった不具合）。"""
    m, lost = segment.prompted(views, {"Base": [box("front", 80, 320, 320, 395)]})
    m = m["Base", "front"]
    assert not lost
    want = 200 * 50 * (views.size[2] * analyze.RES / 334) ** 2
    assert m.sum() == pytest.approx(want, rel=.08)


def test_points_in_no_picture_are_reported(views):
    m, lost = segment.prompted(views, {"X": [box("front", 2, 2, 10, 10)]})
    assert not m and lost[0][0] == "X"


def test_parts_leave_the_body_and_the_body_is_filled_behind_them(views, cut):
    masks, plist, whole, own, _ = cut
    ball = next(p for p in plist if p.name == "Ball")
    reel = next(p for p in plist if p.name == "Reel_1")
    assert set(ball.masks) == set(AT)
    for k in AT:
        assert not (own.mask[k] & masks["Ball", k]).any()
    assert whole.mask["front"][reel.masks["front"]].mean() > .95        # リールの後ろに体はある
    top = max(np.flatnonzero(whole.mask["front"].any(1)))
    assert top < max(np.flatnonzero(views.mask["front"].any(1))) - 20      # 玉は体に残らない


def test_solid_is_closed_and_as_big_as_drawn(views, cut):
    _, plist, *_ = cut
    ball = next(p for p in plist if p.name == "Ball")
    opt = dict(groove=0., form=0., bevel=0.)
    seg = {k: np.zeros(m.shape, int) for k, m in views.mask.items()}
    flat = {k: np.zeros(m.shape, np.float32) for k, m in views.mask.items()}
    v, q, look = parts.solid(views, seg, np.zeros((1, 3), np.float32), ball, flat, lambda k: flat[k], {}, opt)
    assert closed(q)
    r = 34 / 334 * views.size[2]
    assert np.ptp(v[:, 0]) == pytest.approx(2 * r, rel=.16) and np.ptp(v[:, 1]) == pytest.approx(2 * r, rel=.16)     # 体の側へ少し食い込む分だけ大きい
    n = mesh.normals(v, q)
    assert ((v - v.mean(0)) * n).sum(1).mean() > 0                         # 面は外を向く
    c = look(v, n)[:, :3].mean(0)
    assert c[1] > c[0] and c[2] > c[0]                                     # 玉の色が付く


def test_drum_is_closed_and_repeats():
    v, q, uv = parts._drum(-.1, .1, .3, np.zeros((60, 30), np.float32), 3)
    assert closed(q) and len(uv) == len(q)
    assert np.hypot(v[:, 1], v[:, 2]).max() == pytest.approx(.3, abs=1e-3)
    assert np.ptp(uv[..., 1]) == pytest.approx(3, abs=.1)


def test_widen_uses_the_back_view_for_what_a_wing_hides(views):
    """側面で部品に隠れた体は、背面に見えている奥行きまで広げる。部品の外へは広げない。"""
    h, w = views.mask["left"].shape
    y = (np.arange(w) + .5) / analyze.RES + views.lo[1]
    own = {k: m.copy() for k, m in views.mask.items()}
    own["left"] &= y[None] < 0
    whole = parts.Views(views.color, dict(own), views.lo, views.size, views.report, views.place, views.sheet)
    base = {"back": np.full(views.mask["back"].shape, .25, np.float32)}
    got = parts.widen(views, whole, whole, base).mask["left"]
    row = np.flatnonzero(got[h // 2])
    assert y[row[-1]] == pytest.approx(.25, abs=.02)
    assert not (got & ~views.mask["left"]).any()


def glb(path):
    raw = path.read_bytes()
    n = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20:20 + n])


@pytest.mark.blender
def test_sheet_to_glb_with_separate_and_spinning_parts(sheet, tmp_path):
    """絵から GLB まで。体・飾り・リールが別々の部品で、リールだけが回る。"""
    pytest.importorskip("bpy")
    spec = tmp_path / "parts.json"
    spec.write_text(json.dumps(SPEC))
    run = subprocess.run([sys.executable, str(ROOT / "engine/recon/pipeline.py"), "--", str(sheet), str(tmp_path / "out"), "net=0", "res=128", "tris=20000", "tex=256", "preview=0", f"parts={spec}", "order=" + ",".join(AT)],
                         capture_output=True, text=True, timeout=240, env={**os.environ, "ASSETFORGE_PYTHON": sys.executable})
    assert run.returncode == 0, run.stderr[-2000:] + run.stdout[-500:]
    doc = glb(tmp_path / "out/asset.glb")
    nodes = {n["name"]: n for n in doc["nodes"]}
    assert {"Body", "Ball", "Reel_1", "Reel_2"} <= set(nodes)
    assert {doc["nodes"][i]["name"] for i in nodes["Body"]["children"]} == {"Ball", "Reel_1", "Reel_2"}
    turned = {doc["nodes"][c["target"]["node"]]["name"] for a in doc["animations"] for c in a["channels"]}
    assert turned == {"Reel_1", "Reel_2"}
    rep = json.loads((tmp_path / "out/report.json").read_text())
    assert rep["triangles"] <= 20000 and not rep["points_lost"]
    assert rep["quality"]["health"]["open_edges"] == 0


def test_limb_carved_away_by_another_view_comes_back():
    """横の図の奥行きで消えた腕は、正面の輪郭どおりに戻る。体の形は変えず、輪郭の外へも出ない。"""
    from recon import volume
    ax = [np.linspace(-1, 1, 81), np.linspace(-1, 1, 81), np.linspace(0, 2, 81)]
    x, z = np.meshgrid(ax[0], ax[2], indexing="ij")
    body, arm = np.minimum(.4 - abs(x), .8 - abs(z - 1)), .1 - np.hypot(np.maximum(abs(x - .6) - .25, 0), z - 1.2)
    sf = np.maximum(body, arm).astype(np.float32)
    ss = np.minimum(.4 - abs(x), .8 - abs(z - 1)).astype(np.float32)
    f = np.minimum(volume.hull(sf, ss), .42 - ax[0][:, None, None]).astype(np.float32)       # 横から x>.42 をすべて削る
    assert (f.max(1)[60:66] <= 0).all()
    g = volume.regrow(f.copy(), sf, ss, ax)
    core = (arm > .05) & (x > .45)
    assert (g.max(1)[core] > 0).mean() > .95
    assert not (g.max(1)[sf < -.03] > 0).any()
    assert ((g[:55] > 0) != (f[:55] > 0)).mean() < .002


def test_thickness_does_not_leak_in_from_the_picture_border():
    """画像の端に近い細い部位が、いちばん太い部位と同じ太さと見なされない。"""
    from recon import volume
    from recon.arrays import edt
    m = np.zeros((80, 80), bool)
    m[20:60, 10:50] = True
    m[38:42, 50:78] = True
    r = volume.medial(edt(m).astype(np.float32), 1.)
    assert r[35, 30] > 15 and r[40, 74] < 5
