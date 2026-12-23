import json
import sys
import time
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "engine"))


@pytest.fixture
def data(tmp_path, monkeypatch):
    monkeypatch.setenv("ASSETFORGE_DATA", str(tmp_path / "data"))
    return tmp_path / "data"


@pytest.fixture
def spec():
    p = Path(__file__).resolve().parents[1] / "engine/specs/fate_loom.json"
    return json.loads(p.read_text())


CATALOG = dict(engine="t", blender="5.1.2", device="CPU", materials=[dict(id=i) for i in ("walnut", "dark_bronze", "aged_brass", "polished_gold", "ivory", "void_black")],
               components=[dict(id=i, params=p) for i, p in {
                   "core.slot_reel_bay": {}, "shell.fate_loom": {"gears": dict(default=5, min=0, max=7, label="")}, "crown.loom_harp": {}, "deck.loom": {},
                   "lever.shuttle": {"length": dict(default=.52, min=.35, max=.7, label="")}}.items()])


@pytest.fixture
def catalog():
    return CATALOG


def wait_for(fn, seconds=10):
    end = time.time() + seconds
    while time.time() < end:
        if value := fn():
            return value
        time.sleep(.02)
    raise AssertionError("時間内に終わりませんでした")
