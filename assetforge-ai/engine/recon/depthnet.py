"""絵から見える面の起伏を読む（Depth Anything V2 Small、Apache-2.0、CPU）。

Blender とは別の、仮想環境の Python で動かす。通信はしない。モデルがなければ使わない（なくてもエンジンは動く）。
python -m recon.depthnet <sheet.png> <出力.npz> [order=…]    （PYTHONPATH=engine）
"""
import os
import sys
import time
from pathlib import Path

import numpy as np

from . import analyze
from .arrays import bilinear, blur

MODEL = Path(os.environ.get("ASSETFORGE_DEPTH_MODEL", Path(__file__).resolve().parents[2] / "var/models/depth-anything-v2-small/model.onnx"))
MEAN, STD = np.array([.485, .456, .406], np.float32), np.array([.229, .224, .225], np.float32)


def available():
    try:
        import onnxruntime  # noqa: F401
    except ImportError:
        return False
    return MODEL.is_file()


def session():
    import onnxruntime as ort
    o = ort.SessionOptions()
    # ほかの処理と取り合うと、待ち回りで何十倍も遅くなる。数を控え、待つ間は休ませる
    o.intra_op_num_threads = max(1, (os.cpu_count() or 4) // 2)
    o.add_session_config_entry("session.intra_op.allow_spinning", "0")
    return ort.InferenceSession(str(MODEL), o, providers=["CPUExecutionProvider"])


def infer(sess, color, mask, side=518, ground=.5, pad=.12):
    """1 枚分の相対的な近さ。[z, 横]。"""
    h, w = mask.shape
    L = int(max(h, w) * (1 + 2 * pad))
    n = side // 14 * 14
    v, u = np.meshgrid((np.arange(n) + .5) / n * L - (L - h) / 2 - .5, (np.arange(n) + .5) / n * L - (L - w) / 2 - .5, indexing="ij")
    k = L / n
    c = color * mask[..., None] + ground * (1 - mask[..., None])
    if k > 1:
        c = blur(c.astype(np.float32), k * .4)
    inside = ((u >= 0) & (u <= w - 1) & (v >= 0) & (v <= h - 1))[..., None]
    x = np.where(inside, bilinear(c, u, v), ground)[::-1]
    x = ((x - MEAN) / STD).transpose(2, 0, 1)[None].astype(np.float32)
    d = sess.run(None, {sess.get_inputs()[0].name: x})[0].reshape(n, n)[::-1]
    vv, uu = np.meshgrid(np.arange(h), np.arange(w), indexing="ij")
    return bilinear(d.astype(np.float32), (uu + .5 + (L - w) / 2) / L * n - .5, (vv + .5 + (L - h) / 2) / L * n - .5).astype(np.float32)


def relief(views, sess=None, side=518):
    """図ごとの起伏。背景の明るさで結果が揺れるので、灰色と白の 2 通りを平均する。"""
    sess = sess or session()
    out = {}
    for k, c in views.color.items():
        # back と right は鏡写しで持っているので、絵の左右の向きを元に戻してから読ませる
        f = -1 if k in ("back", "right") else 1
        c, m = c[:, ::f], views.mask[k][:, ::f]
        out[k] = (sum(infer(sess, c, m, side, g) for g in (.5, 1.)) / 2)[:, ::f].astype(np.float32)
    return out


if __name__ == "__main__":
    from PIL import Image
    if not available():
        sys.exit("奥行きモデルか onnxruntime がない")
    opt = dict(x.split("=", 1) for x in sys.argv[3:])
    t = time.time()
    im = np.asarray(Image.open(sys.argv[1]).convert("RGB"), np.float32) / 255
    v = analyze.analyze(im, [s for s in opt.get("order", "").split(",") if s] or None)
    t1 = time.time()
    np.savez_compressed(sys.argv[2], **relief(v))
    print(f"奥行き 解析 {t1 - t:.1f}s 推定 {time.time() - t1:.1f}s", flush=True)
