"""塗りの材質。PBR ではなく、手で塗ったような色を 1 枚のテクスチャに焼く（トゥーン調のゲーム用）。

大きな面は静かに、縁は明るく、くぼみは黒ではなく冷たい色へ寄せる。光と影の段はゲーム側のシェーダーが付ける。
"""
import bpy

from .materials import Graph

# kind はゲーム側での塗り方（stone / metal / enamel / leaf）。色はリニアではなく sRGB で書く
def srgb(c):
    return tuple(x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c)


def build(name, base, warm, dark, light, edge=.9, edge_r=.004, cavity=.85, cav_dist=.035, blotch=5.0, stroke=.35, seed=0, size=1.0):
    """base と warm の間を大きな筆むらで行き来し、dark をくぼみ、light を縁へ置く。size は塗りの大きさ（背景のような大きな物で上げる）。"""
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:
        mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    g = Graph(nt)
    base, warm, dark, light = (srgb(c) for c in (base, warm, dark, light))
    pos = g.mapping(g.n("ShaderNodeTexCoord").outputs["Object"], loc=(seed * 1.7 % 9, seed * 2.3 % 7, seed * .9 % 5))
    pos = g.mapping(pos, (1 / size,) * 3)
    edge_r, cav_dist = edge_r * size, cav_dist * size
    geom = g.n("ShaderNodeNewGeometry").outputs["Normal"]
    # 筆むら: 境目のはっきりした大きな斑と、薄い筆の跡
    big = g.noise(pos, blotch, 3, .5, .8)
    patch = g.math("ADD", g.math("MULTIPLY", g.step(big, .44, .50), .55), g.math("MULTIPLY", g.step(big, .56, .60), .45))
    color = g.mix(patch, base, warm)
    if stroke:
        s = g.noise(g.mapping(pos, (8, 26, 26), (.3, .2, .5)), 1.0, 2, .5, .6)
        color = g.mix(g.math("MULTIPLY", g.step(s, .57, .62), stroke * .55), color, light)
        color = g.mix(g.math("MULTIPLY", g.math("SUBTRACT", 1.0, g.step(s, .37, .42)), stroke * .40), color, dark)
    ao = g.n("ShaderNodeAmbientOcclusion", samples=16, only_local=False, i={"Distance": cav_dist}).outputs["AO"]
    color = g.mix(g.math("MULTIPLY", g.step(g.math("SUBTRACT", 1.0, ao), .10, .72), cavity), color, dark)
    bev = g.n("ShaderNodeBevel", samples=8, i={"Radius": edge_r}).outputs[0]
    wide = g.n("ShaderNodeVectorMath", operation="DOT_PRODUCT", i={0: geom, 1: bev}).outputs["Value"]
    e = g.math("MULTIPLY", g.step(g.math("SUBTRACT", 1.0, wide), .012, .07), g.step(ao, .55, .85))
    chip = g.noise(pos, 30, 3, .6)
    color = g.mix(g.math("MULTIPLY", g.math("MULTIPLY", e, g.step(chip, .30, .42)), edge), color, light)
    emit = g.n("ShaderNodeEmission", i={"Color": color})
    g.n("ShaderNodeOutputMaterial", i={"Surface": emit.outputs[0]})
    return mat
