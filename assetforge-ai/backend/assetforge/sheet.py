"""Run from assetforge-ai with PYTHONPATH=backend python -m assetforge.sheet."""
import argparse
import json
import shutil
import subprocess
from pathlib import Path

from . import blender, config


def promote(out):
    """Keep the original on marginal gains, lost material slots or view regressions."""
    stage = out / "candidate"
    base = json.loads((out / "quality.json").read_text())
    trial = json.loads((stage / "quality.json").read_text())
    before, after = base["silhouette_iou"], trial["silhouette_iou"]
    gain = [after[n]-before[n] for n in ("front","left","back","right")]
    accept = (sum(gain)/4 > .001 and min(gain) >= -.002
              and base["materials"] == trial["materials"]
              and base["triangles"] == trial["triangles"])
    if accept:
        for name in ("asset.glb", "game_front.png", "game_left.png", "game_back.png",
                     "game_right.png", "game_hero.png"):
            shutil.copyfile(stage/name, out/name)
    data = trial if accept else base
    data["fit"] = dict(before=before, candidate=after, accepted=accept)
    (out / "quality.json").write_text(json.dumps(data,indent=2))
    return data


def generate(profile, out, execute):
    sculpt, blend = {"mol": ("stone_mol", "stone.blend"),
                     "moss": ("mosslim", "moss.blend")}[profile]
    def run(script, load=False, *flags, location=out):
        execute(script, out / blend if load else None, flags, location)

    run("cut_sheet")
    run(sculpt + "_from_sheet", False, "--mesh-only")
    run("game_asset", True)
    run("check_views")
    run("refine")
    run("check_views", location=out / "candidate")
    promote(out)
    run("clay")
    report = out / "quality.json"
    data = json.loads(report.read_text())
    data["godot"] = "not tested"
    report.write_text(json.dumps(data, indent=2))
    return data


def stage_command(executable, out, script, load, flags, location):
    cmd, env, kind = blender.command(executable, out)
    i = cmd.index("--python")
    cmd[i:] = [*([str(load)] if load else []),
               "--python", str(config.ENGINE / "sheet" / (script + ".py")),
               "--", str(location), *flags]
    return cmd, env, kind


def build(source, profile, out, godot=None):
    info = blender.locate()
    if not info or not info.supported:
        raise RuntimeError("Blender 4.2+ が必要です")
    out = out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    shutil.copyfile(source, out / "sheet.png")

    def execute(script, load, flags, location):
        cmd, env, _ = stage_command(info.path, out, script, load, flags, location)
        subprocess.run(cmd, cwd=out, env=env, check=True, timeout=3600)

    data = generate(profile, out, execute)
    report = out / "quality.json"
    if godot:
        subprocess.run([godot, "--headless", "--script", str(config.ENGINE / "sheet/check_godot.gd"),
                        "--", str(out / "asset.glb"), profile], check=True, timeout=120, cwd=out)
    data["godot"] = "pass" if godot else "not tested"
    report.write_text(json.dumps(data, indent=2))
    return data


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("profile", choices=["mol","moss"])
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--godot", help="Godot executable name or absolute path")
    args = parser.parse_args()
    print(build(args.source, args.profile, args.output, args.godot))
