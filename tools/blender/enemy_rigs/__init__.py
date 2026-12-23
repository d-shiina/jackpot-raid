"""敵ごとの骨・ウェイト・動きの定義。1 ファイルに 1 体（または同じ動きの形態違い）、SPECS に敵の id → 定義を入れる。書き方は kit.py。"""
import importlib
import os

SPECS = {}
for _f in sorted(os.listdir(os.path.dirname(__file__))):
    if _f.endswith(".py") and _f not in ("__init__.py", "kit.py"):
        SPECS.update(importlib.import_module("enemy_rigs." + _f[:-3]).SPECS)
