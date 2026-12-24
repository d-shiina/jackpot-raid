"""立体復元の方式を、正解の形がわかる四面図で比べる。塗りと書き出しはしない。

python bench/geometry.py -- <フォルダ,…> <結果.json> [res=200] [save=中間データの出力先] [方式の指定 名前=値 …]
フォルダには make_sheet.py が作った sheet.png と truth.npz を置く。

採点（長い辺を 2 とした長さの %、角度は度）:
  acc    できた面から正解の面までの平均距離      comp  正解の見える面からできた面までの平均距離
  f2     どちらも 0.02 以内に収まる割合          normal 面の向きの差
  ripple 正解がなめらかな所での、余計な向きの揺れ  parts  つながっていないかたまりの数
"""
import json
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "engine"))
import bpy  # noqa: F401  (mathutils は bpy と一緒に入る)
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

from recon import analyze, detail, io, mesh, pipeline as P, relief


def outside(v, f, n=70):
    """外から見える面の点と法線。中に隠れた面は採点に入れない。"""
    tree = BVHTree.FromPolygons(v.tolist(), f.tolist())
    s = (np.arange(n) + .5) / n * 2.6 - 1.3
    pts, nor = [], []
    for a in [(x, y, z) for x in (-1, 0, 1) for y in (-1, 0, 1) for z in (-1, 0, 1) if (x, y, z) != (0, 0, 0)]:
        d = np.array(a, float); d /= np.linalg.norm(d)
        r = np.cross(d, (0, 0, 1) if abs(d[2]) < .9 else (0, 1, 0)); r /= np.linalg.norm(r)
        u = np.cross(r, d)
        for p in s:
            for q in s:
                loc, nn, _, _ = tree.ray_cast(Vector(np.array([0, 0, 1.]) + d * 4 + r * p + u * q), Vector(-d))
                if loc is not None:
                    pts.append(loc[:]); nor.append(nn[:] if nn.dot(Vector(d)) > 0 else (-nn)[:])
    return np.array(pts, np.float32), np.array(nor, np.float32)


def nearest(pts, tree, sharp=True):
    d, n = np.empty(len(pts), np.float32), np.empty((len(pts), 3), np.float32)
    for i, p in enumerate(pts):
        _, nn, _, dist = tree.find_nearest(Vector(p.tolist()))
        d[i], n[i] = dist, nn
    return d, n


def pairs(pts, k=6, r=.045):
    t = KDTree(len(pts))
    for i, p in enumerate(pts):
        t.insert(p.tolist(), i)
    t.balance()
    a, b = [], []
    for i in range(0, len(pts), 3):
        for _, j, d in t.find_n(pts[i].tolist(), k):
            if j != i and .004 < d < r:
                a.append(i); b.append(j)
    return np.array(a), np.array(b)


def grade(v, q, truth):
    v0, t0 = truth["v"], truth["t"]
    cache = Path(truth["path"]).with_name("outside.npz")
    if not cache.exists():
        p, n = outside(v0, t0); keep = np.random.default_rng(1).permutation(len(p))[:12000]
        np.savez(cache, p=p[keep], n=n[keep])
    ref = np.load(cache)
    tree, want = BVHTree.FromPolygons(v.tolist(), q.tolist()), BVHTree.FromPolygons(v0.tolist(), t0.tolist())
    p, n = outside(v, q, 45)
    acc, _ = nearest(p, want)
    comp, m = nearest(ref["p"], tree)
    cosine = np.abs((m * ref["n"]).sum(1))                      # 薄い板の裏を拾っても向きは比べられるように
    near = comp < .05
    a, b = pairs(ref["p"])
    ang = lambda x: np.degrees(np.arccos(np.clip((x[a] * x[b]).sum(1), -1, 1)))
    calm = (ang(ref["n"]) < 8) & near[a] & near[b]
    pr, rc = (acc < .02).mean(), (comp < .02).mean()
    return dict(acc=acc.mean() * 50, comp=np.minimum(comp, .5).mean() * 50, f2=2 * pr * rc / max(pr + rc, 1e-6) * 100,
                normal=np.degrees(np.arccos(np.clip(cosine, 0, 1)))[near].mean(), ripple=ang(m)[calm].mean())


def pieces(v, q, least=30):
    from recon.pipeline import components
    return int((components(len(v), q)[1] >= least).sum())


def main(folder, kw, save=None):
    f = Path(folder)
    opt = {**P.DEFAULT, "order": "front,right,back,left", "res": 200}
    opt.update({k: type(P.DEFAULT[k])(x) for k, x in kw.items()})
    views = analyze.analyze(io.load(f / "sheet.png"), opt["order"].split(","))
    seg, _ = detail.clusters(views, opt["colors"])
    net, why = P.collect(P.helper("recon.depthnet", str(f / "sheet.png"), (), opt["order"]))
    if net is None:
        raise SystemExit("奥行きモデルが使えない: " + why)
    cand = relief.candidates(views, net)
    used = opt["relief"] if opt["relief"] in cand else P.choose(views, cand, net)[0]
    t0 = time.time()
    v, q, depth, rep = P.solid(views, cand[used][0], opt, seg, others=P.rivals(cand, used))
    took = time.time() - t0
    if save:
        d = Path(save); d.mkdir(parents=True, exist_ok=True)
        np.savez_compressed(d / f"{f.name}.npz", v=v, q=q, **{"depth_" + k: x for k, x in depth.items()})
    t = np.load(f / "truth.npz")
    row = {k: round(float(x), 3) for k, x in grade(v, q, dict(v=t["v"], t=t["t"], path=f / "truth.npz")).items()}
    return dict(row, parts=pieces(v, q), relief=used, seconds=round(took, 1))


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    kw = dict(x.split("=", 1) for x in a[2:])
    save = kw.pop("save", None)
    out = {}
    for f in a[0].split(","):
        out[Path(f).name] = main(f, kw, save)
        print("結果", Path(f).name, json.dumps(out[Path(f).name], ensure_ascii=False), flush=True)
    Path(a[1]).write_text(json.dumps(out, ensure_ascii=False, indent=1))
