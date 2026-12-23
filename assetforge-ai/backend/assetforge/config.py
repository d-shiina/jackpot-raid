"""置き場所と設定。環境変数で上書きできる。"""
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ENGINE = ROOT / "engine"
SPECS = ENGINE / "specs"
STUDIO_DIST = ROOT / "studio" / "dist"


def data_dir() -> Path:
    """生成物・データベース・ログ。Git には入れない。"""
    p = Path(os.environ.get("ASSETFORGE_DATA", ROOT / "var")).resolve()
    p.mkdir(parents=True, exist_ok=True)
    return p


# 1 件の生成にかけてよい時間（秒）
JOB_TIMEOUT = dict(draft=600, standard=1200, final=3600)
