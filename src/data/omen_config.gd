class_name OmenConfig
extends Resource
## 予告演出（違和感・弱・強・激熱）と運命干渉（時間停止・超スロー）の抽選の調整値。見せ方だけの値で、結果には効かない。
## 抽選は告知用の乱数（RngService.announce）だけを使う。
##
## 期待度 = その予告が出たときに対象のボーナスが内部成立している条件付き確率（bp）。
## 成立時の発生率（flagged_bp）をデータで決め、非成立時の発生率はその回転の内部抽選の確率から
## 期待度が目標どおりになるように毎回計算する（OmenPlanner）。発生率と期待度は別の値。
## 仕様: docs/FATE_SYSTEM.md

## レバーオンで決める予告の段階（弱い順）。
const LEVER_TIERS: Array[StringName] = [&"oddity", &"weak", &"strong", &"hot"]
## 第 2 停止でボーナス絵柄のリーチがあるときに決める運命干渉の段階。
const FATE_TIERS: Array[StringName] = [&"time_stop", &"super_slow"]

## 目標の期待度（bp）。
@export var expect_bp: Dictionary = {
	&"oddity": 1500, &"weak": 3000, &"strong": 5000, &"hot": 7500,
	&"time_stop": 7500, &"super_slow": 9000,
}
## 予告の対象のボーナス（空ならボーナスすべて）。段階ごと。
@export var target_roles: Dictionary = {}
## 対象のボーナスが成立している回転での発生率（bp）。レバーの予告は 4 段階のどれか 1 つ（合計 10000 以下）。
@export var flagged_bp: Dictionary = {
	&"oddity": 1500, &"weak": 1500, &"strong": 1200, &"hot": 800,
	&"time_stop": 2500, &"super_slow": 1500,
}
## 告知カスタムごとの上書き（無いモードは flagged_bp）。{ モード: { 段階: bp } }
@export var flagged_bp_by_mode: Dictionary = {
	&"complete": {&"oddity": 0, &"weak": 0, &"strong": 0, &"hot": 0, &"time_stop": 0, &"super_slow": 0},
	&"simple": {&"oddity": 0, &"weak": 0, &"strong": 0, &"hot": 0, &"time_stop": 1500, &"super_slow": 500},
	&"oddity": {&"oddity": 4000, &"weak": 1500, &"strong": 800, &"hot": 500, &"time_stop": 2000, &"super_slow": 1000},
}
## 運命干渉の発生率の倍率（%）。時空シリーズのセット効果などで上がる。成立時・非成立時の両方に掛けるので期待度は変わらない。
@export var fate_rate_percent: int = 100
## 段階ごとの出しどころ（AnnounceConfig.TIMINGS のどれか）。
@export var tier_timings: Dictionary = {
	&"oddity": [&"lever", &"reel_start"],
	&"weak": [&"lever", &"reel_start", &"first_stop"],
	&"strong": [&"reel_start", &"first_stop", &"second_stop"],
	&"hot": [&"first_stop", &"second_stop"],
}
## 段階ごとの演出の部品（表示側が見せ方を決める）。
@export var tier_cues: Dictionary = {
	&"oddity": [&"lever_gem_flicker", &"odd_lever_sound", &"reel_start_hitch", &"mol_glance", &"wind_stop", &"glyph_flash"],
	&"weak": [&"lever_vibration", &"low_resonance", &"mana_gather", &"button_gem_pulse"],
	&"strong": [&"desaturate", &"ambience_fade", &"mana_surge", &"enemy_slow", &"circuit_glow", &"bgm_lowpass"],
	&"hot": [&"bgm_stop", &"heartbeat", &"space_warp", &"background_freeze", &"gold_mana_run", &"reels_only_moving"],
	&"time_stop": [&"fate_time_stop"],
	&"super_slow": [&"fate_super_slow"],
}
## リーチの起こりやすさ（bp）。運命干渉の非成立時の発生率の計算に使う。{ 絵柄: [成立時, 非成立時] }
## プレイヤーの押し方で変わるので、tools/sim/omen_sim.gd の実測値で合わせる（目押しの腕前の想定は docs/FATE_SYSTEM.md）。
## 2026-12-21 の実測（2 万回転 × 4 条件）: BAR 成立時 31〜43% / 非成立時 1.1〜1.2%、赤 7・虹 7 の非成立時のリーチはほぼ 0。
## 赤 7・虹 7 は非成立でリーチがほとんど出ない（蹴飛ばし）ので、リーチそのものが強い示唆になり、運命干渉の期待度は目標より上がる（U-603）。
@export var reach_bp: Dictionary = {
	&"bar": PackedInt32Array([3500, 115]),
	&"seven": PackedInt32Array([1500, 3]),
	&"rainbow_seven": PackedInt32Array([2000, 3]),
}


func flagged_rate(tier: StringName, mode: StringName) -> int:
	var over: Dictionary = flagged_bp_by_mode.get(mode, {})
	var bp := int(over.get(tier, flagged_bp.get(tier, 0)))
	if FATE_TIERS.has(tier):
		bp = bp * fate_rate_percent / 100
	return clampi(bp, 0, 10000)


func targets(tier: StringName, bonus_roles: Array[StringName]) -> Array[StringName]:
	var t: Array = target_roles.get(tier, [])
	if t.is_empty():
		return bonus_roles.duplicate()
	var out: Array[StringName] = []
	for r: StringName in t:
		out.append(r)
	return out
