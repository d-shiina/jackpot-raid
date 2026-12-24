"""Quality Inspector の判定側。

level: pass（問題なし）/ info（用途しだい）/ warn（直したほうがよい）/ fail（このままでは使えない）/ skip（検査していない）
用途で許される構造が違うので、薄い板の境界辺などは一律に失敗としない。
"""
from __future__ import annotations

import json
import struct
from pathlib import Path

BUDGETS = {  # カテゴリーごとの三角形の目安 (推奨, 上限)
    "slot_cabinet": (120_000, 200_000), "weapon": (25_000, 60_000), "chest": (30_000, 80_000), "default": (50_000, 150_000),
}
REQUIRED = {"slot_cabinet": ["Reel_L", "Reel_C", "Reel_R", "Lever", "Btn_Stop_L", "Btn_Stop_C", "Btn_Stop_R", "Btn_Ultimate"]}
REQUIRED_ANIM = {"slot_cabinet": ["pull_lever", "press_stop_L", "press_stop_C", "press_stop_R", "press_ultimate", "spin_reel_L", "spin_reel_C", "spin_reel_R"]}
REEL_CENTRES = {"Reel_L": (-.285, .20, 1.30), "Reel_C": (0, .20, 1.30), "Reel_R": (.285, .20, 1.30)}


def read_glb(path: Path) -> dict:
    """Blender とは別に、GLB の中身を直接読む。"""
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError("GLB が短すぎます")
    magic, version, length = struct.unpack_from("<4sII", data)
    if magic != b"glTF" or version != 2 or length != len(data):
        raise ValueError("GLB の見出しが正しくありません")
    size, kind = struct.unpack_from("<I4s", data, 12)
    if kind != b"JSON":
        raise ValueError("GLB の JSON がありません")
    return json.loads(data[20:20 + size])


def inspect(spec: dict, report: dict, glb: Path | None = None) -> dict:
    cat = spec.get("category", "default")
    out = []

    def add(cid, title, level, value, note=""):
        out.append(dict(id=cid, title=title, level=level, value=value, note=note))

    topo, imp = report["topology"], report["reimport"]
    solid = {n: t for n, t in topo.items() if not n.startswith(("Glow_", "Reel_"))}
    total = lambda key, src=topo: sum(t[key] for t in src.values())
    soft, hard = BUDGETS.get(cat, BUDGETS["default"])
    tris = imp["triangles"]
    add("triangles", "三角形の数", "pass" if tris <= soft else "warn" if tris <= hard else "fail", tris, f"目安 {soft:,}、上限 {hard:,}")
    add("vertices", "頂点の数（GLB）", "info", imp["vertices"], "GLB は UV や法線の境目で頂点を分けるため、元の形より多くなります")
    f = total("flipped_edges")
    add("normals", "面の向きの不一致", "pass" if not f else "fail", f, "隣り合う面の表裏が食い違う辺の数")
    d, v = total("duplicate_vertices"), total("vertices")
    add("duplicates", "同じ位置の頂点", "pass" if d < v * .002 else "info" if d < v * .03 else "warn", d, "部品どうしが触れている所も数に入ります")
    m = total("multi_face_edges")
    add("non_manifold", "3 枚以上の面が集まる辺", "pass" if not m else "warn", m, "見た目には出にくいですが、簡略化や彫刻で崩れやすくなります")
    b = total("boundary_edges", solid)
    add("boundary", "開いた縁（可動部・本体）", "pass" if not b else "info", b, "鋲や刻文は、埋まって見えない底の面を省いています")
    z = total("zero_area_faces")
    add("zero_area", "面積のない面", "pass" if not z else "info" if z < tris * .005 else "warn", z)
    add("loose", "孤立した頂点", "pass" if not total("loose_vertices") else "warn", total("loose_vertices"))
    baked = {n: t for n, t in topo.items() if "M_core" in t["materials"] or "M_shell" in t["materials"] or n.startswith("Reel_")}
    bad_uv = [n for n, t in topo.items() if not n.startswith("Glow_") and (t["uv_range"] is None or t["uv_range"][0] < -.001 or t["uv_range"][1] > 1.001)]
    add("uv", "UV が 0〜1 に収まる", "pass" if not bad_uv else "fail", ", ".join(bad_uv) or f"{len(baked) or len(solid)} ノード", "発光部品はテクスチャを使わないので対象外")
    measured = [t for n, t in topo.items() if not n.startswith("Glow_") and "collapsed_uv" in t]
    collapsed = sum(t["collapsed_uv"] for t in measured)
    add("uv_area", "UV が線や点につぶれた三角形", "warn" if collapsed else "pass" if measured else "skip",
        collapsed if measured else "未計測", "座標が範囲内でも模様が伸びる原因になります")
    for name, a in report.get("atlas", {}).items():
        add(f"uv_fill_{name}", f"アトラス {name} の使用率", "pass" if a["uv_fill"] >= .45 else "info", round(a["uv_fill"], 2), f"{a['pixels']}px 角")
    imgs = imp["images"]
    odd = [i["name"] for i in imgs if not i["name"].startswith("reel_") and any(s & (s - 1) for s in i["size"])]
    add("textures", "テクスチャ", "pass" if imgs and not odd else "warn", len(imgs), "2 の累乗でないもの: " + ", ".join(odd) if odd else "アトラスは 2 の累乗の大きさ")
    glows = [x for x in imp["materials"] if x.startswith("Glow_")]
    base = len(imp["materials"]) - len(glows)
    add("materials", "マテリアルの数", "pass" if base <= 8 else "warn", len(imp["materials"]), f"通常 {base}、発光 {len(glows)}。発光は 1 か所ずつ点けるために分けています")
    bad = [n for n in topo if not n.replace("_", "").isalnum() or not n.isascii()]
    add("names", "ノードの名前", "pass" if not bad else "warn", ", ".join(bad) or "半角英数字だけ")
    add("scale", "拡大縮小の適用", "pass" if not imp["unapplied_scale"] else "warn", len(imp["unapplied_scale"]))
    h = imp["dimensions"][2]
    add("size", "大きさ（幅×奥行×高さ m）", "pass" if .02 < h < 30 else "fail", " × ".join(f"{x:.2f}" for x in imp["dimensions"]))
    add("ground", "底が高さ 0 にある", "pass" if abs(imp["min"][2]) < .01 else "warn", imp["min"][2])
    add("roundtrip", "GLB を読み直して部品がそろう", "pass" if not imp["missing_nodes"] else "fail", ", ".join(imp["missing_nodes"]) or f"{len(topo)} ノード")
    need = REQUIRED.get(cat, [])
    lack = [n for n in need if n not in topo]
    if need:
        add("moving", "可動部が独立している", "pass" if not lack else "fail", ", ".join(lack) or f"{len(need)} か所")
        lack_a = [n for n in REQUIRED_ANIM[cat] if n not in imp["animations"]]
        add("animations", "可動部のアニメーション", "pass" if not lack_a else "fail", ", ".join(lack_a) or f"{len(imp['animations'])} 個")
        off = [n for n, c in REEL_CENTRES.items() if n in imp["pivots"] and max(abs(a - b) for a, b in zip(c, imp["pivots"][n])) > .002]
        add("interface", "交換用の規格（リールの位置）", "pass" if not off and spec.get("interface") == "AF-SLOT-1" else "fail", ", ".join(off) or spec.get("interface", "なし"))
    if glb is not None:
        try:
            g = read_glb(glb)
            ext = set(g.get("extensionsRequired", []))
            add("glb", "GLB の構造（別の読み取りで確認）", "pass" if not ext else "info", f"{glb.stat().st_size / 1e6:.1f} MB", "必須の拡張: " + ", ".join(sorted(ext)) if ext else "必須の拡張なし")
            up = g.get("asset", {}).get("version") == "2.0"
            add("axes", "座標系", "pass" if up else "fail", "Y が上・手前が +Z", "Godot 4 と同じ向き")
        except (ValueError, OSError) as e:
            add("glb", "GLB の構造（別の読み取りで確認）", "fail", str(e))
    add("interior", "見えない内部の形状", "skip", "未検査", "自動の検査はまだありません")
    order = ["fail", "warn", "info", "pass", "skip"]
    counts = {k: sum(c["level"] == k for c in out) for k in order}
    return dict(checks=out, counts=counts, usable=counts["fail"] == 0)

