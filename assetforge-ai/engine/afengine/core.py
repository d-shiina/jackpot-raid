"""コンポーネントの登録簿と、1 回の生成の文脈。"""
import random

import bpy
from mathutils import Vector

REGISTRY = {}


def component(cid, version, kind, categories, title, params=None):
    """再利用できる生成部品を登録する。

    params は {名前: (初期値, 最小, 最大, 説明)}。範囲の外の値は受け付けない。
    """
    def deco(fn):
        if cid in REGISTRY:
            raise ValueError(f"コンポーネント ID が重複しています: {cid}")
        REGISTRY[cid] = dict(id=cid, version=version, kind=kind, categories=list(categories), title=title,
                             params=params or {}, fn=fn)
        return fn
    return deco


def resolve_params(entry, given):
    out = {}
    unknown = set(given) - set(entry["params"])
    if unknown:
        raise ValueError(f"{entry['id']}: 未知のパラメーター {sorted(unknown)}")
    for name, (default, lo, hi, _) in entry["params"].items():
        value = given.get(name, default)
        if not lo <= value <= hi:
            raise ValueError(f"{entry['id']}.{name} = {value} は範囲 {lo}〜{hi} の外です")
        out[name] = type(default)(value)
    return out


def catalog():
    return [{k: v for k, v in e.items() if k != "fn"} | {
        "params": {n: dict(default=p[0], min=p[1], max=p[2], label=p[3]) for n, p in e["params"].items()}}
        for e in REGISTRY.values()]


class Ctx:
    """生成中の状態。部品（part）とゲーム内のノード（node）を分けて持つ。

    part … 仕様書のどの部品が作ったか（部分修正の単位）
    node … GLB で独立して動かす・光らせる単位
    """

    def __init__(self, spec):
        self.spec = spec
        self.seed = int(spec.get("seed", 0))
        self.density = float(spec.get("detail", {}).get("density", 1.0))
        self.part = "core"
        self.nodes = {"Core": dict(pivot=Vector((0, 0, 0)), parent=None, kind="static", atlas="core")}
        self.current = "Core"
        self.objects = []
        self.sockets = {}
        self.actions = []
        self.rng = random.Random(self.seed)

    def begin_part(self, name):
        self.part = name
        # 部品ごとに乱数を分け、1 部品の変更がほかの部品へ波及しないようにする
        self.rng = random.Random(f"{self.seed}:{name}")

    def node(self, name, pivot=(0, 0, 0), parent=None, kind="static", atlas=None):
        """以後のメッシュを入れるノードを切り替える。無ければ作る。"""
        if name not in self.nodes:
            self.nodes[name] = dict(pivot=Vector(pivot), parent=parent, kind=kind,
                                    atlas=atlas or ("core" if kind in ("reel",) else "shell"))
        self.current = name
        return self

    def socket(self, name, loc, rot=(0, 0, 0)):
        self.sockets[name] = (Vector(loc), rot)

    def add(self, obj, slot):
        glow = slot.startswith("glow")
        kind = self.nodes[self.current]["kind"]
        if glow and kind != "glow":
            raise ValueError(f"発光材質 {slot} は glow ノードにだけ置けます（いま {self.current}）")
        obj["af_part"], obj["af_node"], obj["af_slot"] = self.part, self.current, slot
        self.objects.append(obj)
        return obj

    def build(self):
        for name, part in self.spec["parts"].items():
            entry = REGISTRY.get(part["component"])
            if entry is None:
                raise ValueError(f"コンポーネントがありません: {part['component']}")
            self.begin_part(name)
            self.current = "Core"
            entry["fn"](self, **resolve_params(entry, part.get("params", {})))


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.preferences.filepaths.save_version = 0
