"""絵の中の部品（装飾・爪・目・リールなど）の輪郭を見つける（SAM 2.1 tiny、Apache-2.0、CPU）。

奥行きモデルと同じく、Blender とは別の仮想環境の Python で動かす。通信はしない。
部品の名前や個体の種類は知らない。点を渡せばその点を含む部品を、渡さなければ見つかったものを全部返す。
"""
import os
from pathlib import Path

import numpy as np

from .arrays import bilinear, blur, iou, label

MODEL = Path(os.environ.get("ASSETFORGE_SEGMENT_MODEL", Path(__file__).resolve().parents[2] / "var/models/sam2.1-hiera-tiny"))
MEAN, STD = np.array([.485, .456, .406], np.float32), np.array([.229, .224, .225], np.float32)
SIDE = 1024


def available():
    try:
        import onnxruntime  # noqa: F401
    except ImportError:
        return False
    return (MODEL / "vision_encoder.onnx").is_file() and (MODEL / "prompt_encoder_mask_decoder.onnx").is_file()


class Segmenter:
    def __init__(self):
        import onnxruntime as ort
        o = ort.SessionOptions()
        o.intra_op_num_threads = max(1, (os.cpu_count() or 4) - 1)
        run = lambda n: ort.InferenceSession(str(MODEL / f"{n}.onnx"), o, providers=["CPUExecutionProvider"])
        self.enc, self.dec = run("vision_encoder"), run("prompt_encoder_mask_decoder")

    def see(self, color, mask, ground=1.0, pad=.05):
        """1 枚の図 [z, 横, RGB] を読み込む。以後の ask はこの図について答える。"""
        self.shape = h, w = mask.shape
        self.L = L = max(h, w) * (1 + 2 * pad)
        self.off = (L - w) / 2, (L - h) / 2
        g = (np.arange(SIDE) + .5) / SIDE * L - .5
        v, u = np.meshgrid(g - self.off[1], g - self.off[0], indexing="ij")
        c = color * mask[..., None] + ground * (1 - mask[..., None])
        inside = ((u >= 0) & (u <= w - 1) & (v >= 0) & (v <= h - 1))[..., None]
        x = np.where(inside, bilinear(c.astype(np.float32), u, v), ground)[::-1]
        x = ((x - MEAN) / STD).transpose(2, 0, 1)[None].astype(np.float32)
        self.emb = self.enc.run(None, {"pixel_values": x})

    def ask(self, points, labels=None):
        """点（横, z の画素）を含む部品の候補を 3 つ。(予想の一致度, ロジット[z, 横]) の一覧。"""
        p = np.asarray(points, np.float32).reshape(-1, 2)
        q = np.stack([(p[:, 0] + .5 + self.off[0]) / self.L * SIDE, SIDE - (p[:, 1] + .5 + self.off[1]) / self.L * SIDE], 1)
        lab = np.ones(len(p), np.int64) if labels is None else np.asarray(labels, np.int64)
        s, m, _ = self.dec.run(None, {
            "input_points": q[None, None].astype(np.float32), "input_labels": lab[None, None], "input_boxes": np.zeros((1, 0, 4), np.float32),
            **{f"image_embeddings.{i}": e for i, e in enumerate(self.emb)}})
        return list(zip(s[0, 0].tolist(), m[0, 0][:, ::-1]))

    def full(self, logit):
        """モデルの低い解像度のロジットを、図の画素に戻す。"""
        h, w = self.shape
        n = logit.shape[0]
        v, u = np.meshgrid((np.arange(h) + .5 + self.off[1]) / self.L * n - .5, (np.arange(w) + .5 + self.off[0]) / self.L * n - .5, indexing="ij")
        return bilinear(logit.astype(np.float32), u, v)


def stability(logit, d=1.0):
    return float((logit > d).sum() / max(1, (logit > -d).sum()))


def solid(m, keep=.15):
    """小さな飛び地を捨て、内側の小さな穴を埋める。"""
    lab, area = label(m)
    if len(area) < 2:
        return m
    ok = area >= area[1:].max() * keep; ok[0] = False
    m = ok[lab]
    lab, area = label(~m)
    rim = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    hole = area < m.sum() * .06; hole[rim] = False; hole[0] = False
    return m | hole[lab]


def everything(seg, mask, step=22, lo=.0012, hi=.4, good=.72, firm=.8, same=.72):
    """格子の点を順に渡して、見つかった部品を重なりなしの候補にまとめる。[(点数, マスク)]"""
    h, w = mask.shape
    total = mask.sum()
    ys, xs = np.meshgrid(np.arange(step // 2, h, step), np.arange(step // 2, w, step), indexing="ij")
    pts = [(x, y) for x, y in zip(xs.ravel(), ys.ravel()) if mask[y, x]]
    found = []
    for p in pts:
        for s, l in seg.ask([p]):
            st = stability(l)
            if s < good or st < firm:
                continue
            m = (seg.full(l) > 0) & mask
            a = m.sum() / total
            if lo < a < hi and m[p[1], p[0]]:
                found.append((s * st, m))
    found.sort(key=lambda t: -t[0])
    kept = []
    small = lambda m: m[::3, ::3]
    for s, m in found:
        if all(iou(small(m), small(k)) < same for _, k in kept):
            kept.append((s, solid(m)))
    return kept, len(pts)


def pick(seg, mask, x, z, level=None):
    """点を含む部品 1 つ。level を省くと、いちばん確かな候補を選ぶ（0 小さい … 2 大きい）。"""
    got = [(s * stability(l), l) for s, l in seg.ask([(x, z)])]
    if level is not None:
        return solid((seg.full(sorted(got, key=lambda t: (t[1] > 0).sum())[level][1]) > 0) & mask)
    total = max(1, mask.sum())
    best = None
    for s, l in got:
        m = (seg.full(l) > 0) & mask
        if m[z, x] and m.sum() < .5 * total and (best is None or s > best[0]):
            best = s, m
    return solid(best[1]) if best else np.zeros_like(mask)


def polygon(pts, shape):
    from PIL import Image, ImageDraw
    im = Image.new("1", shape[::-1])
    ImageDraw.Draw(im).polygon([tuple(p) for p in pts], fill=1)
    return np.array(im)


def prompted(views, groups):
    """groups: {名前: [[x, y] か [x, y, 大きさの段階] か 多角形 [[x, y], …], …]}（元の画像の画素）。{(名前, 図): マスク} と、外れた点を返す。"""
    seg, out, lost = None, {}, []       # 囲み線だけなら、学習モデルはいらない
    todo = {}
    for name, pts in groups.items():
        for p in pts:
            if isinstance(p[0], (list, tuple)):         # 囲んだ線（多角形）はそのまま使う
                # 角が図の枠をはみ出していてもよい。いちばん広く重なる図のものとする
                got = {k: polygon([views.locate(*q, view=k)[1:] for q in p], m.shape) & m for k, m in views.mask.items()}
                k = max(got, key=lambda k: got[k].sum())
                m = got[k]
                if not m.any():
                    lost.append([name, p]); continue
                out[name, k] = out.get((name, k), False) | m
                continue
            at = views.locate(p[0], p[1])
            if at is None:
                lost.append([name, *p]); continue
            todo.setdefault(at[0], []).append((name, at[1], at[2], p[2] if len(p) > 2 else None))
    for k, rows in todo.items():
        if seg is None:
            if not available():
                raise SystemExit("点から部品を見分けるモデルか onnxruntime がない（囲み線での指定なら、なくても動く）")
            seg = Segmenter()
        seg.see(views.color[k], views.mask[k])
        for name, x, z, level in rows:
            m = pick(seg, views.mask[k], x, z, level)
            if not m.any():
                lost.append([name, k, x, z]); continue
            out[name, k] = out.get((name, k), False) | m
    return out, lost


if __name__ == "__main__":      # python -m recon.segment <sheet.png> <parts.json> <出力.npz> [order=…]
    import json
    import sys
    from PIL import Image
    from . import analyze
    opt = dict(x.split("=", 1) for x in sys.argv[4:])
    im = np.asarray(Image.open(sys.argv[1]).convert("RGB"), np.float32) / 255
    v = analyze.analyze(im, [s for s in opt.get("order", "").split(",") if s] or None)
    got, lost = prompted(v, json.loads(Path(sys.argv[2]).read_text()))
    np.savez_compressed(sys.argv[3], lost=json.dumps(lost, ensure_ascii=False), **{f"{n}|{k}": m for (n, k), m in got.items()})
