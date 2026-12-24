"""形だけを手早く確かめる。塗りと軽量化は省き、正解（truth.npz）があれば採点する。

python bench/shape.py -- <sheet.png> <出力.png> [truth=truth.npz] [parts=parts.json] [relief=…] [core=…]
"""
import json
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "engine"))
import numpy as np

from recon import analyze, detail, evaluate, io, parts, pipeline as P, relief, render, score

a = sys.argv[sys.argv.index("--") + 1:]
kw = dict(x.split("=", 1) for x in a[2:])
truth = kw.pop("truth", None)
opt = {**P.DEFAULT, **{k: type(P.DEFAULT[k])(v) for k, v in kw.items()}}
views = analyze.analyze(io.load(a[0]), [s for s in opt["order"].split(",") if s] or None)
seg, _ = detail.clusters(views, opt["colors"])
net, why = P.collect(P.helper("recon.depthnet", a[0], (), opt["order"]))
whole = own = views
opening, plist = {}, []
if opt["parts"]:
    spec = json.loads(Path(opt["parts"]).read_text())
    ask = {p["name"]: p["points"] for p in spec["parts"]}
    ask.update({n: spec[n] for n in ("opening", "ignore") if spec.get(n)})
    q = Path(tempfile.mkdtemp()) / "points.json"; q.write_text(json.dumps(ask))
    got, bad = P.collect(P.helper("recon.segment", a[0], (q,), opt["order"]))
    got.pop("lost")
    plist, whole, own, opening = parts.split(views, {tuple(k.split("|")): m for k, m in got.items()}, spec)
cand = relief.candidates(views, net)
used = opt["relief"] if opt["relief"] in cand else P.choose(views, cand, net)[0]
rel = cand[used][0]
if plist:
    rel, _ = parts.anchor(views, plist, rel)
    whole = parts.widen(views, whole, own, rel)
table = np.zeros((opt["colors"], 3), np.float32)
cuts = parts.rotors(views, seg, table, [p for p in plist if p.spin], rel, opt)[1] if plist else []
below = parts.under(whole, own, rel) if plist else rel
v, q, depth, rep = P.solid(whole, below, opt, seg, own, (lambda f, ax: parts.cavity(f, ax, views, cuts, opening)) if cuts else None)
row = dict(sheet=Path(a[0]).parent.name + "/" + Path(a[0]).stem, relief=used, net=why or "使用")
if truth:
    t = np.load(truth)
    want = [t[k] for k in t.files]
    s = score.compare(score.cast(v, q, 110), score.cast(want[0], want[1], 110))
    row.update({f"{g}_{k}": s[g][k] for g in ("axis", "oblique") for k in ("iou", "depth", "normal")})
print("結果", json.dumps(row, ensure_ascii=False), flush=True)
render.reset(); render.add_mesh("m", v, q); render.studio(420, 8, True)
ps = []
for i, (x, y) in enumerate(((0, 0), (40, 15), (90, 0), (140, 25), (180, 0))):
    ps.append(Path(a[1]).with_suffix(f".{i}.png")); render.shot(ps[-1], x, y, (0, 0, views.size[2] / 2), 2.15)
render.tile(ps, a[1])
for p in ps:
    p.unlink()
