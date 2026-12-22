"""効果音をすべて合成して assets/audio/sfx/ に WAV（48kHz / 16bit / ステレオ）で書き出す。

使い方（リポジトリの直下で）:
    pip install numpy scipy matplotlib
    python3 tools/audio/build_sfx.py              # すべて
    python3 tools/audio/build_sfx.py jackpot_     # ID の前方一致で一部だけ
    python3 tools/audio/build_sfx.py --plots      # 波形とスペクトログラムの PNG も出す（build/audio_plots/）

書き出すもの:
    assets/audio/sfx/<id>.wav          音源（Godot がそのまま読み込む）
    assets/audio/sfx/sfx_manifest.json 一覧（分類・バス・説明・候補グループ・既定の候補・VFX 同期の時刻）
    docs/reports/AUDIO_REPORT.md       検証レポート（長さ・ピーク・トゥルーピーク・音量・高域・継ぎ目）
    build/audio_preview/*.wav          試聴用のまとめ（候補を並べたもの、通常スピン→大当たり→RUSH の通し）
"""
from __future__ import annotations

import json
import sys
import wave
from pathlib import Path

import numpy as np
from scipy import signal

sys.path.insert(0, str(Path(__file__).resolve().parent))
import dsp  # noqa: E402
from dsp import SR  # noqa: E402
import sounds  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/audio/sfx"
REPORT = ROOT / "docs/reports/AUDIO_REPORT.md"
PREVIEW = ROOT / "build/audio_preview"
PLOTS = ROOT / "build/audio_plots"

CEILING_DBTP = -1.0  # トゥルーピークの上限
# 分類ごとの「いちばん大きい 300ms の音量（dBFS RMS）」の目標。
# 大きさだけに頼らず、重要な音ほど少し大きく、繰り返す音・ループは小さく。
LOUDNESS = {
    "通常操作": -21.0, "先告知": -17.0, "大当たり確定": -15.0, "RUSH突入": -14.0, "RUSH継続": -18.0,
    "運命干渉": -20.0, "SECOND WIND": -16.0, "役成立": -19.0, "目押し": -20.0, "ストック": -18.0,
    "装備": -18.0, "戦闘": -15.0, "演出": -17.0, "UI": -23.0,
}
# パチスロ全開版の目標（通常版より 4〜6dB 大きい）
HOT_LOUDNESS = {"先告知": -12.0, "大当たり確定": -10.0, "RUSH突入": -9.5}
PER_ID = {"reel_spin_3": -27.0, "reel_spin_2": -28.0, "reel_spin_1": -29.0, "stop_button": -24.0,
          "button_empty": -26.0, "heartbeat": -19.0, "clock_tick": -24.0, "fate_metal_far": -24.0,
          "reel_stop_3_win": -20.0, "count": -26.0, "spark": -22.0, "hum": -20.0,
          "glow": -21.0, "hit": -18.0, "run_won": -17.0, "run_lost": -19.0, "relic_gain": -21.0,
          "rest_heal": -22.0}


def db(x: float) -> float:
    return 20 * np.log10(max(x, 1e-12))


def true_peak(x: np.ndarray) -> float:
    up = signal.resample_poly(x, 4, 1, axis=0)
    return float(np.max(np.abs(up)))


def max_rms(x: np.ndarray, win: float = 0.3) -> float:
    m = x.mean(axis=1) if x.ndim == 2 else x
    w = dsp.n_of(win)
    if len(m) <= w:
        return float(np.sqrt(np.mean(m ** 2)))
    c = np.cumsum(np.concatenate([[0], m ** 2]))
    return float(np.sqrt(np.max((c[w:] - c[:-w]) / w)))


def finish(x: np.ndarray, meta: dict) -> tuple[np.ndarray, float]:
    """仕上げ: 直流と超低域を切る→耳に刺さる高域を和らげる→端の処理→音量合わせ→上限を超えないよう抑える。"""
    x = dsp.st(x)
    n = len(x)
    if meta["loop"]:
        x = np.concatenate([x, x, x])  # ループは 3 周つないでフィルターし、真ん中を使う（継ぎ目で段差を作らない）
    x = dsp.hp(x, 28.0, 2)
    if meta.get("hot"):
        x = dsp.shelf_tame(x, 11000.0, 0.8)   # 全開版は高域を残す
    else:
        x = dsp.shelf_tame(x, 9500.0, 0.55)
    x = dsp.lp(x, 17000.0, 2)
    if meta["loop"]:
        x = x[n: 2 * n]
    if not meta["loop"]:
        x = dsp.fade(x, 0.0008, 0.012)
        # 末尾の無音を詰める（-70dB 以下）
        env = np.max(np.abs(x), axis=1)
        idx = np.nonzero(env > 10 ** (-70 / 20) * max(env.max(), 1e-9))[0]
        if len(idx):
            x = dsp.fade(x[: min(len(x), idx[-1] + dsp.n_of(0.02))], 0.0, 0.01)
    target = PER_ID.get(meta["id"], LOUDNESS.get(meta["cat"], -18.0))
    if meta.get("hot"):
        target = HOT_LOUDNESS.get(meta["cat"], target + 5.0)
    gain = 10 ** ((target - db(max_rms(x))) / 20)
    x = x * gain
    tp = true_peak(x)
    ceiling = 10 ** (CEILING_DBTP / 20)
    if tp > ceiling:
        # 軽いソフトリミット（上限の手前から丸める）。それでも超える分は全体を下げる。
        knee = ceiling * 0.7
        a = np.abs(x)
        over = a > knee
        x[over] = np.sign(x[over]) * (knee + (ceiling - knee) * np.tanh((a[over] - knee) / (ceiling - knee)))
        tp = true_peak(x)
        if tp > ceiling:
            x *= ceiling / tp * 0.995
    return x, gain


def write_wav(path: Path, x: np.ndarray) -> None:
    """16bit PCM（TPDF ディザー付き）。"""
    rng = np.random.default_rng(0)
    d = (rng.random(x.shape) - rng.random(x.shape)) / 32768.0
    y = np.clip(np.round((x + d) * 32767.0), -32768, 32767).astype("<i2")
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(y.tobytes())


def read_wav(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as w:
        assert w.getframerate() == SR and w.getsampwidth() == 2
        ch = w.getnchannels()
        y = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(float) / 32768.0
    return y.reshape(-1, ch)


def analyze(x: np.ndarray, meta: dict) -> dict:
    m = x.mean(axis=1)
    f, pxx = signal.welch(m, SR, nperseg=min(4096, len(m)))
    total = np.sum(pxx) + 1e-20
    hf = float(np.sum(pxx[f > 8000]) / total)
    lo = float(np.sum(pxx[f < 150]) / total)
    centroid = float(np.sum(f * pxx) / total)
    diffs = np.abs(np.diff(x, axis=0))
    res = dict(
        dur=len(x) / SR, peak=db(np.max(np.abs(x))), tpeak=db(true_peak(x)), rms=db(max_rms(x)),
        clip=int(np.sum(np.abs(x) >= 0.999)), dc=float(np.max(np.abs(x.mean(axis=0)))),
        start=float(np.max(np.abs(x[0]))), end=float(np.max(np.abs(x[-1]))), hf=hf, low=lo, centroid=centroid,
    )
    if meta["loop"]:
        seam = float(np.max(np.abs(x[0] - x[-1])))
        res["seam"] = seam
        res["seam_ratio"] = seam / (float(np.percentile(diffs, 99.9)) + 1e-9)
    return res


def contrast(x: np.ndarray, before: tuple[float, float], after: tuple[float, float]) -> dict:
    """期待（before 区間）と解放（after 区間）の対比: 音量差・帯域の広がり・ステレオの広がり。"""
    def seg(a, b):
        return x[int(a * SR): int(b * SR)]

    def width(s):
        m, sd = s.mean(axis=1), (s[:, 0] - s[:, 1]) / 2
        return float(np.sqrt(np.mean(sd ** 2)) / (np.sqrt(np.mean(m ** 2)) + 1e-9))

    def band(s):
        f, p = signal.welch(s.mean(axis=1), SR, nperseg=min(2048, len(s)))
        c = np.cumsum(p) / (np.sum(p) + 1e-20)
        lo, hi = f[np.searchsorted(c, 0.05)], f[min(len(f) - 1, np.searchsorted(c, 0.95))]
        return float(np.log2(max(hi, 1) / max(lo, 1)))

    b, a = seg(*before), seg(*after)
    rms = lambda s: db(float(np.sqrt(np.mean(s ** 2))))
    return dict(jump=rms(a) - rms(b), oct_before=band(b), oct_after=band(a), width_before=width(b), width_after=width(a))


CONTRAST = {"jackpot_confirm_": ((0.23, 0.6), (0.65, 0.95)), "rush_enter_": ((0.15, 0.8), (1.0, 1.4))}


def plot(path: Path, x: np.ndarray, meta: dict) -> None:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    m = x.mean(axis=1)
    t = np.arange(len(m)) / SR
    fig, (a1, a2) = plt.subplots(2, 1, figsize=(10, 5), sharex=True)
    a1.plot(t, x[:, 0], lw=0.4, color="#2a9d8f")
    a1.plot(t, x[:, 1], lw=0.4, color="#c9a227", alpha=0.7)
    a1.set_ylim(-1, 1)
    a1.set_title(meta["id"])
    for at, name in meta["markers"]:
        a1.axvline(at, color="r", lw=0.6)
        a2.axvline(at, color="r", lw=0.6)
    a2.specgram(m, NFFT=1024, Fs=SR, noverlap=768, cmap="magma", vmin=-130)
    a2.set_ylim(0, 16000)
    a2.set_xlabel("sec")
    fig.tight_layout()
    path.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(path, dpi=80)
    plt.close(fig)


def concat(parts: list[tuple[np.ndarray, float]]) -> np.ndarray:
    """(音, 後ろに空ける秒) を並べる。"""
    out = []
    for x, gap in parts:
        out.append(x)
        out.append(np.zeros((dsp.n_of(gap), 2)))
    return np.concatenate(out)


def build_previews(rendered: dict[str, np.ndarray]) -> None:
    """試聴用のまとめファイル。ゲームでは使わない（build/ は Git に入れない）。"""
    PREVIEW.mkdir(parents=True, exist_ok=True)
    groups: dict[str, list[str]] = {}
    for meta in sounds.REGISTRY:
        groups.setdefault(meta["group"], []).append(meta["id"])
    for g in ["announce_normal", "announce_strong", "announce_premium", "jackpot_confirm", "rush_enter", "rush_continue",
              "reel_stop"]:
        ids = [i for i in groups.get(g, []) if i in rendered]
        if ids:
            write_wav(PREVIEW / f"compare_{g}.wav", concat([(rendered[i], 0.9) for i in ids]))
    if all(i in rendered for i in ["announce_normal_a", "announce_normal_b", "announce_strong_a", "announce_strong_b",
                                   "announce_premium_a", "announce_premium_b"]):
        write_wav(PREVIEW / "compare_announce_all.wav", concat([(rendered[i], 0.8) for i in [
            "announce_normal_a", "announce_strong_a", "announce_premium_a",
            "announce_normal_b", "announce_strong_b", "announce_premium_b"]]))
    hot = ["announce_normal_d", "announce_strong_d", "announce_premium_d", "jackpot_confirm_g", "rush_enter_e"]
    if all(i in rendered for i in hot):
        write_wav(PREVIEW / "hot_pachislot_all.wav", concat([(rendered[i], 0.9) for i in hot]))
    # 通常スピン→大当たり→RUSH 突入 の通し（ゲームと同じ重ね方を近似）
    need = ["lever_on", "reel_start", "reel_spin_3", "reel_spin_2", "reel_spin_1", "stop_button", "reel_stop_1",
            "reel_stop_2", "reel_stop_3", "announce_strong_a", "jackpot_confirm_g", "rush_enter_e", "reel_stop_3_win", "announce_strong_d"]
    if all(i in rendered for i in need):
        mix = dsp.Mix(14.0)

        def spin(at, stops, win=False, announce=None):
            mix.add(at, rendered["lever_on"])
            if announce:
                mix.add(at + 0.12, rendered[announce])
            mix.add(at + 0.05, rendered["reel_start"])
            loops = [rendered["reel_spin_3"], rendered["reel_spin_2"], rendered["reel_spin_1"]]
            seg_start = at + 0.3
            for k, s in enumerate(stops):
                lp = np.tile(loops[k], (4, 1))[: dsp.n_of(s - seg_start)]
                mix.add(seg_start, dsp.fade(lp, 0.02, 0.03))
                mix.add(s - 0.01, rendered["stop_button"])
                mix.add(s, rendered[f"reel_stop_{k + 1}"])
                seg_start = s
            if win:
                mix.add(stops[-1], rendered["reel_stop_3_win"])

        spin(0.2, [1.4, 1.85, 2.3], win=True)
        spin(3.5, [4.7, 5.15, 5.6], announce="announce_strong_d")
        mix.add(5.6, rendered["jackpot_confirm_g"])
        mix.add(8.0, rendered["rush_enter_e"])
        write_wav(PREVIEW / "sequence_spin_jackpot_rush.wav", np.clip(mix.out()[: dsp.n_of(11.0)], -0.98, 0.98))


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    want_plots = "--plots" in sys.argv
    OUT.mkdir(parents=True, exist_ok=True)
    rendered: dict[str, np.ndarray] = {}
    results = []
    for meta in sounds.REGISTRY:
        if args and not any(meta["id"].startswith(a) for a in args):
            continue
        raw = meta["fn"]()
        x, gain = finish(np.asarray(raw, dtype=float), meta)
        write_wav(OUT / f"{meta['id']}.wav", x)
        back = read_wav(OUT / f"{meta['id']}.wav")
        rendered[meta["id"]] = back
        r = analyze(back, meta)
        results.append((meta, r))
        print(f"{meta['id']:<22} {r['dur']:5.2f}s  peak {r['peak']:6.1f}  tp {r['tpeak']:6.1f}  rms300 {r['rms']:6.1f}"
              f"  hf>8k {r['hf'] * 100:4.1f}%" + (f"  seam {r['seam_ratio']:.2f}" if meta["loop"] else ""))
        if want_plots:
            plot(PLOTS / f"{meta['id']}.png", back, meta)
    if not args:
        manifest = [{k: v for k, v in m.items() if k != "fn"} | {"length": round(len(rendered[m["id"]]) / SR, 3)}
                    for m in sounds.REGISTRY]
        (OUT / "sfx_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        write_report(results, rendered)
    build_previews(rendered)


def write_report(results, rendered) -> None:
    lines = [
        "# 効果音の検証レポート（自動生成）", "",
        "`python3 tools/audio/build_sfx.py` が書き出した WAV を読み戻して測った値。",
        "**数値の検証だけで、人の耳では聴いていない。** 音の良し悪し・気持ちよさは未確認。", "",
        "- 形式: WAV / 48kHz / 16bit PCM / ステレオ（TPDF ディザー）",
        f"- トゥルーピーク上限: {CEILING_DBTP} dBTP（4 倍オーバーサンプリングで測定）",
        "- 音量: いちばん大きい 300ms の RMS（dBFS）。分類ごとに目標をそろえた",
        "- 高域: 8kHz より上のエネルギーの割合（耳に刺さる音の目安。数 % 以下を目標）",
        "- 継ぎ目: ループの最後と最初のサンプル差 ÷ 音源内の隣り合うサンプル差（99.9 パーセンタイル）。1 未満なら段差は通常の波形の変化より小さい",
        "", "| ID | 分類 | バス | 長さ | ピーク | トゥルーピーク | 最大RMS | 8kHz超 | 150Hz未満 | 重心 | クリップ | 先頭/末尾 | 継ぎ目 |",
        "| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |",
    ]
    for meta, r in results:
        seam = f"{r['seam_ratio']:.2f}" if meta["loop"] else "-"
        lines.append(
            f"| {meta['id']} | {meta['cat']} | {meta['bus']} | {r['dur']:.2f}s | {r['peak']:.1f} | {r['tpeak']:.1f} | "
            f"{r['rms']:.1f} | {r['hf'] * 100:.1f}% | {r['low'] * 100:.0f}% | {r['centroid']:.0f}Hz | {r['clip']} | "
            f"{r['start']:.4f}/{r['end']:.4f} | {seam} |")
    lines += ["", "## 期待と解放の対比（確定音・RUSH 突入）", "",
              "溜め（確定音 0.23〜0.60 秒、RUSH 突入 0.15〜0.80 秒）と解放（確定音 0.65〜0.95 秒、RUSH 突入 1.00〜1.40 秒）を比べた値。",
              "音量差は RMS の差、帯域は全エネルギーの 5〜95% が入る幅（オクターブ）、ステレオ幅はサイド÷ミッド。",
              "**脳の反応を測ったものではない。** 研究で快感と結び付けられている音の性質（急な音量の増加・音域の拡大・空間の広がり）が入っているかの確認。", "",
              "| ID | 音量差 dB | 帯域 溜め→解放（oct） | ステレオ幅 溜め→解放 |", "| --- | --- | --- | --- |"]
    for meta, r in results:
        for prefix, (bf, af) in CONTRAST.items():
            if meta["id"].startswith(prefix):
                c = contrast(rendered[meta["id"]], bf, af)
                lines.append(f"| {meta['id']} | {c['jump']:+.1f} | {c['oct_before']:.1f} → {c['oct_after']:.1f} | "
                             f"{c['width_before']:.2f} → {c['width_after']:.2f} |")
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
