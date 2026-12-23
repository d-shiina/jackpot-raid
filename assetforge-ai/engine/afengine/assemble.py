"""仕様書 → 材質つきの編集用シーン（修飾は適用しない）。"""
import os

import bpy

from . import materials, symbols
from .components.slot_core import KOMA, SHIFTS

DEFAULT_SLOTS = dict(void="void_black", primary="walnut", secondary="dark_bronze", metal="aged_brass", accent="polished_gold", inlay="ivory", leather="leather")


def make_materials(ctx, out_dir, reel_px):
    mats, bake = {}, {}
    given = DEFAULT_SLOTS | {k: v for k, v in ctx.spec.get("materials", {}).items()}
    used = {ob["af_slot"] for ob in ctx.objects}
    for i, (slot, value) in enumerate(sorted(given.items())):
        if slot not in used:
            continue
        preset, over = (value, {}) if isinstance(value, str) else (value["preset"], value.get("overrides", {}))
        mats[slot], bake[slot] = materials.build(f"AF_{slot}_{preset}", preset, over, ctx.seed + i)
    glow = ctx.spec.get("glow", {})
    for ob in ctx.objects:
        slot, node = ob["af_slot"], ob["af_node"]
        if slot.startswith("glow"):
            g = glow.get(slot) or glow.get("glow_main") or dict(color=(.4, .8, 1.0), strength=5)
            # 発光はノードごとに材質を分け、1 か所ずつ点けられるようにする
            key = f"{node}:{slot}"
            if key not in mats:
                mats[key] = materials.glow(f"{node}" if slot == "glow_main" else f"{node}_{slot[5:]}", g["color"], g["strength"])
        elif slot.startswith("reel_"):
            key = slot
            if key not in mats:
                mats[key] = _reel_material(slot[-1], out_dir, reel_px, float(glow.get("reel_backlight", .35)))
        else:
            key = slot
        ob.data.materials.clear()
        ob.data.materials.append(mats[key])
        ob["af_mat"] = key
        for m in ob.modifiers:
            if m.type == "NODES":
                sock = next(s for s in m.node_group.interface.items_tree if s.name == "Material" and s.in_out == "INPUT")
                m[sock.identifier] = mats[key]
    return mats, bake


def _reel_material(key, out_dir, px, backlight):
    img = symbols.strip(KOMA, px, SHIFTS[key], os.path.join(out_dir, f"reel_{key}.png"))
    mat = bpy.data.materials.new(f"Reel_{key}")
    if not mat.node_tree:
        mat.use_nodes = True
    nt = mat.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    nt.links.new(t.outputs[0], b.inputs["Base Color"])
    nt.links.new(t.outputs[0], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = backlight
    b.inputs["Roughness"].default_value = .38
    return mat
