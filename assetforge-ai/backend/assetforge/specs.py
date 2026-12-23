"""アセット仕様の検査と、部分的な変更。Blender を起動する前に、書き間違いをここで止める。"""
from __future__ import annotations

import copy
import re

SCHEMA = "assetforge.spec/1"


class SpecError(ValueError):
    pass


def validate(spec: dict, catalog: dict) -> None:
    if spec.get("schema") != SCHEMA:
        raise SpecError(f"schema は {SCHEMA} にしてください")
    if not re.fullmatch(r"[a-z][a-z0-9_]{0,40}", str(spec.get("id", ""))):
        raise SpecError("id は半角の小文字・数字・_ だけで書いてください")
    comps = {c["id"]: c for c in catalog["components"]}
    presets = {m["id"] for m in catalog["materials"]}
    parts = spec.get("parts")
    if not isinstance(parts, dict) or not parts:
        raise SpecError("parts がありません")
    for name, part in parts.items():
        c = comps.get(part.get("component"))
        if c is None:
            raise SpecError(f"{name}: コンポーネント {part.get('component')} は登録されていません")
        for k, v in part.get("params", {}).items():
            p = c["params"].get(k)
            if p is None:
                raise SpecError(f"{name}: 未知のパラメーター {k}")
            if isinstance(v, bool) or not isinstance(v, (int, float)) or not p["min"] <= v <= p["max"]:
                raise SpecError(f"{name}.{k} は {p['min']}〜{p['max']} の数にしてください")
    for slot, m in spec.get("materials", {}).items():
        preset = m if isinstance(m, str) else m.get("preset")
        if preset not in presets:
            raise SpecError(f"{slot}: 材質 {preset} は登録されていません")
    for slot, g in spec.get("glow", {}).items():
        if slot == "reel_backlight":
            ok = isinstance(g, (int, float)) and 0 <= g <= 5
        else:
            ok = isinstance(g, dict) and len(g.get("color", [])) == 3 and all(0 <= x <= 1 for x in g["color"]) and 0 <= g.get("strength", -1) <= 50
        if not ok:
            raise SpecError(f"発光 {slot} の値が範囲の外です")
    if not .25 <= spec.get("detail", {}).get("density", 1.0) <= 2:
        raise SpecError("ディテール密度は 0.25〜2 にしてください")


def merge(spec: dict, patch: dict) -> dict:
    """RFC 7396 と同じ重ね方。None は削除。元の仕様は変えない。"""
    out = copy.deepcopy(spec)

    def walk(dst, src):
        for k, v in src.items():
            if v is None:
                dst.pop(k, None)
            elif isinstance(v, dict) and isinstance(dst.get(k), dict):
                walk(dst[k], v)
            else:
                dst[k] = copy.deepcopy(v)
    walk(out, patch)
    return out


def diff(a: dict, b: dict, path: str = "") -> list[dict]:
    out = []
    for k in sorted(set(a) | set(b)):
        p = f"{path}.{k}" if path else k
        x, y = a.get(k), b.get(k)
        if isinstance(x, dict) and isinstance(y, dict):
            out += diff(x, y, p)
        elif x != y:
            out.append(dict(path=p, before=x, after=y))
    return out
