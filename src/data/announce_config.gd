class_name AnnounceConfig
extends Resource
## 内部成立の告知演出の抽選（見せ方だけの値。結果には効かない）。
## 告知の抽選は RngService.announce を使い、内部抽選の乱数（game）には触れない。
## 告知カスタム（モード）を変えても、内部抽選の確率と報酬は変わらない。
## 仕様: docs/SLOT_SPEC.md 8 章

## 告知のタイミング（この並びが重みの添字）。
const TIMINGS: Array[StringName] = [&"lever", &"reel_start", &"first_stop", &"second_stop", &"all_stop", &"next_spin"]
const MODES: Array[StringName] = [&"normal", &"pre", &"complete", &"post", &"oddity", &"simple"]

## 選んでいる告知カスタム。
@export var mode: StringName = &"normal"
## モードごとの、確定告知のタイミングの重み（TIMINGS の並び）。
@export var confirm_timing_weights: Dictionary = {
	&"normal": PackedInt32Array([20, 10, 10, 15, 30, 15]),
	&"pre": PackedInt32Array([70, 30, 0, 0, 0, 0]),
	&"complete": PackedInt32Array([100, 0, 0, 0, 0, 0]),
	&"post": PackedInt32Array([0, 0, 0, 0, 60, 40]),
	&"oddity": PackedInt32Array([10, 15, 20, 25, 20, 10]),
	&"simple": PackedInt32Array([0, 0, 0, 0, 100, 0]),
}
## モードごとの、新しく成立したフラグを確定告知する確率（bp）。告知しないフラグは「予告なしの大当たり」になる
## （docs/FATE_SYSTEM.md。完全告知とシンプルは必ず告知する）。
@export var confirm_bp: Dictionary = {
	&"normal": 6000, &"pre": 6000, &"complete": 10000, &"post": 6000, &"oddity": 4000, &"simple": 10000,
}
## 確定告知のうちプレミア演出にする確率（bp）。
@export var premium_bp: int = 500
## プレミア演出の部品（成立時だけ。確定告知の一種）。
@export var premium_cues: Array[StringName] = [&"mol_time_stop", &"world_freeze", &"sky_color_shift", &"glyph_reverse", &"engine_awaken"]
## モードごとの、期待演出（確定ではない）が出る確率（bp）。[成立時, 非成立時]。
## 期待度をそろえた予告（OmenPlanner / OmenConfig）に置き換えたので既定は 0。期待度の管理外の演出を足したいときだけ使う。
@export var expect_bp: Dictionary = {
	&"normal": PackedInt32Array([0, 0]),
	&"pre": PackedInt32Array([0, 0]),
	&"complete": PackedInt32Array([0, 0]),
	&"post": PackedInt32Array([0, 0]),
	&"oddity": PackedInt32Array([0, 0]),
	&"simple": PackedInt32Array([0, 0]),
}
## 先バレ（レバーオン・リール始動の確定告知）の音を、起動の音から何秒あとに鳴らすか。その間 BGM を消しておく。
@export var sakibare_delay: float = 0.12
## 確定演出の部品（成立時だけ出る）。
@export var confirm_cues: Array[StringName] = [&"confirm_sound", &"long_freeze", &"announce_lamp", &"glyph_glow"]
## 期待演出の部品（成立・非成立どちらでも出る）。
@export var expect_cues: Array[StringName] = [&"start_sound_change", &"lever_delay", &"backlight_off", &"silence", &"reel_lock", &"reverse_spin", &"dealer_reaction"]
## モードごとに使う確定演出（空なら confirm_cues すべて）。シンプルは告知ランプだけ。
@export var confirm_cues_by_mode: Dictionary = {
	&"simple": [&"announce_lamp"],
	&"complete": [&"announce_lamp", &"confirm_sound"],
}
