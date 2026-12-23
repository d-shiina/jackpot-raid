"""Material Engine：摩耗・汚れ・経年変化を含むプロシージャル材質。

1 つの共通グラフを、値の表（PRESETS）で使い分ける。Base Color / Metallic / Roughness / 凹凸を
別々の出力として持つので、そのまま PBR テクスチャへ焼ける。
"""
import bpy

DEFAULTS = dict(
    c1=(.5, .5, .5), c2=(.4, .4, .4), var_scale=6.0, metallic=0.0, rough=.5, rough_var=.12,
    edge_col=(.8, .8, .8), edge_amt=.6, edge_rough=.3, edge_metal=None, edge_radius=.007,
    cav_col=(.02, .02, .02), cav_amt=.7, cav_dist=.035,
    patina_col=(.2, .4, .35), patina_amt=0.0, patina_scale=5.0, patina_rough=.85,
    micro=.15, micro_scale=140.0, hammer=0.0, hammer_scale=45.0, scratch=.12,
    pattern="none", pattern_scale=1.0, pattern_bump=.3, coat=0.0,
)

PRESETS = {
    "aged_brass": dict(title="古びた真鍮", version="1.0.0", c1=(.60, .37, .13), c2=(.42, .24, .075), metallic=1, rough=.34, edge_col=(.95, .70, .33), edge_amt=.85, edge_rough=.18, cav_col=(.045, .025, .012), cav_amt=.9, scratch=.2, hammer=.05),
    "polished_gold": dict(title="磨いた金", version="1.0.0", c1=(.92, .62, .24), c2=(.80, .48, .16), metallic=1, rough=.20, rough_var=.08, edge_col=(1, .80, .45), edge_amt=.6, edge_rough=.12, cav_col=(.12, .05, .015), cav_amt=.8, scratch=.08, micro=.05),
    "pale_gold": dict(title="淡い金", version="1.0.0", c1=(.83, .66, .42), c2=(.68, .50, .30), metallic=1, rough=.25, rough_var=.1, edge_col=(1, .88, .66), edge_amt=.7, edge_rough=.14, cav_col=(.08, .045, .03), cav_amt=.85, scratch=.1, micro=.06),
    "dark_bronze": dict(title="黒ずんだ青銅", version="1.0.0", c1=(.155, .095, .055), c2=(.085, .055, .036), metallic=1, rough=.44, edge_col=(.66, .40, .18), edge_amt=.9, edge_rough=.24, cav_col=(.012, .01, .008), cav_amt=.8, hammer=.10, scratch=.22),
    "verdigris_copper": dict(title="緑青の銅", version="1.0.0", c1=(.50, .20, .095), c2=(.30, .115, .06), metallic=1, rough=.40, edge_col=(.90, .46, .25), edge_amt=.9, edge_rough=.22, patina_col=(.085, .30, .25), patina_amt=.72, patina_scale=5.5, cav_col=(.03, .11, .09), cav_amt=.75, hammer=.28, hammer_scale=26, scratch=.18),
    "polished_copper": dict(title="磨いた銅", version="1.0.0", c1=(.86, .40, .22), c2=(.66, .27, .13), metallic=1, rough=.23, edge_col=(1, .62, .42), edge_amt=.6, edge_rough=.14, patina_col=(.12, .36, .30), patina_amt=.18, patina_scale=6, cav_col=(.06, .025, .015), cav_amt=.85, scratch=.12),
    "dark_iron": dict(title="鍛えた黒鉄", version="1.0.0", c1=(.075, .078, .085), c2=(.042, .043, .048), metallic=1, rough=.50, edge_col=(.48, .48, .50), edge_amt=.85, edge_rough=.28, cav_col=(.02, .012, .008), cav_amt=.7, hammer=.18, hammer_scale=36, scratch=.2),
    "walnut": dict(title="黒胡桃", version="1.0.0", c1=(.155, .062, .026), c2=(.052, .020, .010), metallic=0, rough=.40, edge_col=(.34, .17, .08), edge_amt=.55, edge_rough=.46, edge_metal=0, cav_col=(.008, .004, .002), cav_amt=.75, pattern="wood", pattern_scale=1.0, pattern_bump=.22, micro=.05, scratch=.08),
    "white_marble": dict(title="白大理石", version="1.0.0", c1=(.72, .70, .66), c2=(.60, .57, .53), metallic=0, rough=.32, edge_col=(.86, .84, .80), edge_amt=.35, edge_rough=.5, edge_metal=0, cav_col=(.14, .105, .075), cav_amt=.7, pattern="marble", pattern_scale=1.0, pattern_bump=.04, micro=.04, scratch=.05),
    "obsidian": dict(title="黒曜石", version="1.0.0", c1=(.007, .006, .011), c2=(.017, .010, .028), var_scale=3, metallic=0, rough=.13, rough_var=.10, edge_col=(.17, .14, .24), edge_amt=.6, edge_rough=.22, edge_metal=0, cav_col=(.004, .003, .006), cav_amt=.5, pattern="obsidian", pattern_scale=1.0, pattern_bump=.35, micro=.02, scratch=.10),
    "ivory": dict(title="象牙", version="1.0.0", c1=(.74, .64, .46), c2=(.60, .48, .31), metallic=0, rough=.38, edge_col=(.86, .78, .62), edge_amt=.4, edge_rough=.3, edge_metal=0, cav_col=(.12, .06, .025), cav_amt=.85, pattern="wood", pattern_scale=2.4, pattern_bump=.04, micro=.05, scratch=.1),
    "leather": dict(title="なめし革", version="1.0.0", c1=(.145, .050, .026), c2=(.075, .026, .015), metallic=0, rough=.56, edge_col=(.36, .17, .09), edge_amt=.6, edge_rough=.42, edge_metal=0, cav_amt=.7, pattern="leather", pattern_scale=1.0, pattern_bump=.5, micro=.1),
    "void_black": dict(title="内部の黒", version="1.0.0", c1=(.012, .012, .014), c2=(.008, .008, .010), metallic=.0, rough=.7, edge_amt=.15, edge_col=(.06, .06, .07), edge_metal=0, cav_amt=.3, micro=.05, scratch=0),
    "bone": dict(title="骨", version="1.0.0", c1=(.62, .52, .37), c2=(.42, .32, .20), metallic=0, rough=.58, edge_col=(.78, .70, .55), edge_amt=.45, edge_rough=.45, edge_metal=0, cav_col=(.07, .035, .015), cav_amt=.95, pattern="leather", pattern_scale=.5, pattern_bump=.2, micro=.2),
}


class Graph:
    def __init__(self, nt):
        self.nt = nt

    def n(self, kind, **props):
        node = self.nt.nodes.new(kind)
        inputs = props.pop("i", {})
        for k, v in props.items():
            setattr(node, k, v)
        for k, v in inputs.items():
            self.put(node.inputs[k], v)
        return node

    def put(self, sock, v):
        if hasattr(v, "links") and hasattr(v, "node"):
            self.nt.links.new(v, sock)
        elif isinstance(v, tuple) and len(v) == 3 and sock.type == "RGBA":
            sock.default_value = (*v, 1)
        else:
            sock.default_value = v

    def math(self, op, a, b=0.0, clamp=False):
        node = self.n("ShaderNodeMath", operation=op, use_clamp=clamp)
        self.put(node.inputs[0], a)
        self.put(node.inputs[1], b)
        return node.outputs[0]

    def step(self, v, lo, hi):
        node = self.n("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP", i={"Value": v, "From Min": lo, "From Max": hi})
        return node.outputs[0]

    def mix(self, f, a, b, mode="MIX"):
        node = self.n("ShaderNodeMix", data_type="RGBA", blend_type=mode, clamp_factor=True)
        self.put(node.inputs[0], f)
        self.put(node.inputs[6], a)
        self.put(node.inputs[7], b)
        return node.outputs[2]

    def mixf(self, f, a, b):
        node = self.n("ShaderNodeMix", data_type="FLOAT", clamp_factor=True)
        self.put(node.inputs[0], f)
        self.put(node.inputs[2], a)
        self.put(node.inputs[3], b)
        return node.outputs[0]

    def noise(self, vec, scale, detail=4, rough=.55, dist=0.0):
        return self.n("ShaderNodeTexNoise", i={"Vector": vec, "Scale": scale, "Detail": detail, "Roughness": rough, "Distortion": dist}).outputs[0]

    def mapping(self, vec, scale=(1, 1, 1), rot=(0, 0, 0), loc=(0, 0, 0)):
        return self.n("ShaderNodeMapping", i={"Vector": vec, "Scale": scale, "Rotation": rot, "Location": loc}).outputs[0]


def build(name, preset, overrides=None, seed=0):
    """材質を作り、(材質, 焼き込み用の出力) を返す。"""
    if preset not in PRESETS:
        raise ValueError(f"材質プリセットがありません: {preset}")
    p = DEFAULTS | PRESETS[preset]
    for k, v in (overrides or {}).items():
        if k not in DEFAULTS:
            raise ValueError(f"材質 {preset}: 未知の項目 {k}")
        p[k] = tuple(v) if isinstance(v, list) else v
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:
        mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    g = Graph(nt)
    obj = g.n("ShaderNodeTexCoord").outputs["Object"]
    pos = g.mapping(obj, loc=(seed * 1.7 % 9, seed * 2.3 % 7, seed * .9 % 5))

    # 使い込みの指標：縁（Bevel ノードとの法線の差）とくぼみ（AO）
    geom = g.n("ShaderNodeNewGeometry").outputs["Normal"]
    bev = g.n("ShaderNodeBevel", samples=6, i={"Radius": p["edge_radius"]}).outputs[0]
    dot = g.n("ShaderNodeVectorMath", operation="DOT_PRODUCT", i={0: geom, 1: bev}).outputs["Value"]
    sharp = g.step(g.math("SUBTRACT", 1.0, dot), .03, .16)
    breakup = g.noise(pos, 22, 5, .65)
    edge = g.math("MULTIPLY", g.math("MULTIPLY", sharp, g.step(breakup, .30, .62)), p["edge_amt"], True)
    ao = g.n("ShaderNodeAmbientOcclusion", samples=6, only_local=False, i={"Distance": p["cav_dist"]}).outputs["AO"]
    grime = g.noise(pos, 9, 5, .6)
    cavity = g.math("MULTIPLY", g.math("ADD", g.step(g.math("SUBTRACT", 1.0, ao), .18, .85), g.math("MULTIPLY", g.step(grime, .56, .80), .22)), p["cav_amt"], True)

    large = g.step(g.noise(pos, p["var_scale"], 5, .6), .30, .70)
    height = g.math("MULTIPLY", g.noise(pos, p["micro_scale"], 3, .6), p["micro"] * .25)
    color = g.mix(large, p["c1"], p["c2"])
    s = p["pattern_scale"]
    if p["pattern"] == "wood":
        warp = g.mapping(pos, (7 * s, 7 * s, .55 * s))
        rings = g.noise(warp, 2.2, 5, .55, 1.2)
        fibre = g.noise(g.mapping(pos, (260 * s, 260 * s, 7 * s)), 1.0, 3, .7)
        band = g.step(g.math("FRACT", g.math("MULTIPLY", rings, 7.0)), .0, .9)
        color = g.mix(g.math("MULTIPLY", band, .75), p["c1"], p["c2"])
        color = g.mix(g.math("MULTIPLY", g.step(fibre, .5, .78), .55), color, p["c2"])
        height = g.math("ADD", height, g.math("MULTIPLY", g.math("SUBTRACT", 1.0, g.step(fibre, .48, .75)), p["pattern_bump"] * .5))
    elif p["pattern"] == "marble":
        n1 = g.noise(pos, 2.1 * s, 7, .58, 2.4)
        vein = g.math("SUBTRACT", 1.0, g.step(g.math("ABSOLUTE", g.math("SUBTRACT", n1, .5)), .0, .045))
        n2 = g.noise(pos, 6.5 * s, 6, .6, 1.6)
        vein2 = g.math("SUBTRACT", 1.0, g.step(g.math("ABSOLUTE", g.math("SUBTRACT", n2, .5)), .0, .022))
        color = g.mix(g.math("MULTIPLY", vein, .62), color, (.20, .185, .19))
        color = g.mix(g.math("MULTIPLY", vein2, .28), color, (.34, .27, .19))
    elif p["pattern"] == "obsidian":
        flake = g.n("ShaderNodeTexVoronoi", feature="SMOOTH_F1", i={"Vector": pos, "Scale": 7 * s, "Smoothness": .35}).outputs["Distance"]
        ripple = g.math("SINE", g.math("MULTIPLY", g.math("ADD", flake, g.noise(pos, 5 * s, 3, .5)), 30.0))
        height = g.math("ADD", height, g.math("ADD", g.math("MULTIPLY", flake, p["pattern_bump"]), g.math("MULTIPLY", ripple, p["pattern_bump"] * .012)))
        sheen = g.step(g.noise(pos, 4 * s, 4, .6, 1.0), .52, .75)
        color = g.mix(g.math("MULTIPLY", sheen, .5), color, p["c2"])
    elif p["pattern"] == "leather":
        cell = g.n("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE", i={"Vector": pos, "Scale": 150 * s}).outputs["Distance"]
        crease = g.step(cell, .0, .16)
        height = g.math("ADD", height, g.math("MULTIPLY", crease, p["pattern_bump"] * .5))
        color = g.mix(g.math("MULTIPLY", g.math("SUBTRACT", 1.0, crease), .6), color, p["cav_col"])
    if p["hammer"]:
        dent = g.n("ShaderNodeTexVoronoi", feature="SMOOTH_F1", i={"Vector": pos, "Scale": p["hammer_scale"], "Smoothness": .6}).outputs["Distance"]
        height = g.math("ADD", height, g.math("MULTIPLY", dent, p["hammer"]))
    if p["scratch"]:
        a = g.noise(g.mapping(pos, (9, 9, 420), (.5, .3, .2)), 1.0, 2, .5)
        b = g.noise(g.mapping(pos, (380, 12, 12), (.2, .7, .5)), 1.0, 2, .5)
        lines = g.math("MULTIPLY", g.math("MAXIMUM", g.step(a, .70, .78), g.step(b, .70, .78)), g.step(breakup, .42, .62))
        height = g.math("SUBTRACT", height, g.math("MULTIPLY", lines, p["scratch"] * .30))
    else:
        lines = 0.0

    metal = p["metallic"]
    rough = g.math("ADD", p["rough"], g.math("MULTIPLY", g.math("SUBTRACT", g.noise(pos, 14, 6, .65), .5), p["rough_var"] * 3), True)
    if p["patina_amt"]:
        spread = g.math("ADD", g.math("MULTIPLY", g.noise(pos, p["patina_scale"], 8, .68, .6), 1.0), g.math("MULTIPLY", g.math("SUBTRACT", 1.0, ao), .30))
        mask = g.math("MULTIPLY", g.step(spread, .66 - p["patina_amt"] * .28, .80 - p["patina_amt"] * .20), g.math("SUBTRACT", 1.0, edge), True)
        tone = g.mix(g.step(g.noise(pos, 30, 5, .7), .35, .7), p["patina_col"], tuple(min(1, c * 1.9 + .03) for c in p["patina_col"]))
        color = g.mix(mask, color, tone)
        metal = g.mixf(mask, metal, 0.0)
        rough = g.mixf(mask, rough, p["patina_rough"])
        height = g.math("ADD", height, g.math("MULTIPLY", mask, .10))
    color = g.mix(cavity, color, p["cav_col"])
    rough = g.mixf(cavity, rough, .82)
    if p["metallic"]:
        metal = g.mixf(g.math("MULTIPLY", cavity, .7), metal, 0.0)
    color = g.mix(edge, color, p["edge_col"])
    rough = g.mixf(edge, rough, p["edge_rough"])
    metal = g.mixf(edge, metal, p["metallic"] if p["edge_metal"] is None else p["edge_metal"])
    if p["scratch"]:
        rough = g.math("ADD", rough, g.math("MULTIPLY", lines, .10), True)

    bump = g.n("ShaderNodeBump", i={"Strength": .55, "Distance": .004, "Height": height}).outputs[0]
    bsdf = g.n("ShaderNodeBsdfPrincipled", i={"Base Color": color, "Metallic": metal, "Roughness": rough, "Normal": bump})
    out = g.n("ShaderNodeOutputMaterial", i={"Surface": bsdf.outputs[0]})
    emit = g.n("ShaderNodeEmission")
    # Float の出力は、そのまま Color へつなぐと灰色になる
    channels = {"base": color, "rough": rough, "metal": metal}
    return mat, dict(bsdf=bsdf.outputs[0], out=out.inputs["Surface"], emit=emit, channels=channels, graph=g)


def glow(name, color, strength):
    """発光の材質。GLB では KHR_materials_emissive_strength になり、Godot から個別に変えられる。"""
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:
        mat.use_nodes = True
    b = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*(c * .6 for c in color), 1)
    b.inputs["Roughness"].default_value = .12
    b.inputs["Emission Color"].default_value = (*color, 1)
    b.inputs["Emission Strength"].default_value = strength
    return mat


def glass(name, tint=(.85, .95, 1.0), alpha=.16):
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:
        mat.use_nodes = True
    b = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*tint, 1)
    b.inputs["Roughness"].default_value = .04
    b.inputs["Alpha"].default_value = alpha
    mat.surface_render_method = "BLENDED"
    return mat


def catalog():
    return [dict(id=k, title=v["title"], version=v["version"], pattern=v.get("pattern", "none"),
                 metallic=v["metallic"], color=v["c1"]) for k, v in PRESETS.items()]
