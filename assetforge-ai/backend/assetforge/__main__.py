"""python -m assetforge [serve|doctor|validate]"""
import argparse
import json
import shutil
import sys

from . import blender, config, jobs


def doctor():
    info = blender.locate()
    print(f"Blender : {info.version + '（' + info.source + '） ' + info.path if info else '見つかりません'}")
    if info:
        print(f"計算装置: {jobs.catalog(info)['device']}")
    print(f"隔離    : {blender.sandbox_kind()}")
    print(f"保存先  : {config.data_dir()}")
    print(f"画面    : {'ビルド済み' if config.STUDIO_DIST.exists() else '未ビルド（studio で npm run build）'}")
    return 0 if info and info.supported else 1


def validate():
    """部品を実際に作って確かめ、結果を engine/validation.json へ記録する。"""
    info = blender.locate()
    folder = jobs.run_utility(info, "validate", 900)
    shutil.copy(folder / "validation.json", config.ENGINE / "validation.json")
    (config.data_dir() / "catalog.json").unlink(missing_ok=True)
    results = json.loads((config.ENGINE / "validation.json").read_text())["results"]
    for k, r in results.items():
        print("合格  " if r["ok"] else "不合格", k, r["version"])
    return 0


def main():
    ap = argparse.ArgumentParser(prog="assetforge")
    ap.add_argument("command", nargs="?", default="serve", choices=["serve", "doctor", "validate"])
    ap.add_argument("--port", type=int, default=8765)
    a = ap.parse_args()
    if a.command == "doctor":
        return doctor()
    if a.command == "validate":
        return validate()
    import uvicorn
    from .api import create_app
    print(f"AssetForge Studio: http://127.0.0.1:{a.port}")
    uvicorn.run(create_app(), host="127.0.0.1", port=a.port, log_level="warning")
    return 0


if __name__ == "__main__":
    sys.exit(main())
