class_name AnnouncePlanner
extends RefCounted
## 内部成立の告知を「いつ・何を見せるか」決める（ロジック層。ただし結果には影響しない）。
## 乱数は告知専用の系列（RngService.announce）だけを使う。内部抽選の乱数を消費しない。
##
## 決まりごと:
## - 確定演出（kind = confirm）は、内部成立しているときだけ出す。必ず内部成立と一致する。
## - 期待演出（kind = expect）は、成立・非成立どちらでも出る。
## - 新しいフラグを告知するかはモードごとの確率（confirm_bp）。告知しないフラグもある（予告なしの大当たり）。
## - 1 つのフラグにつき確定告知は 1 回。告知済みのフラグを持ち越している回転では「狙え！」を出せる。
## - 「次回転開始時」の告知は次のレバーオンで出す。そのときまでに揃っていたら出さない（すでに発動済み）。

var config: AnnounceConfig
## 告知済みのフラグか。
var announced: bool = false
## 次回転のレバーオンで出す予定の確定告知（&"" なら無し）。
var _pending_next: StringName = &""


func _init(p_config: AnnounceConfig) -> void:
	config = p_config


## フラグが解除された（揃った）。
func on_flag_cleared() -> void:
	announced = false
	_pending_next = &""


## レバーオン時に 1 回呼ぶ。flag: 持っているフラグ（&"" なら無し）。new_flag: この回転で成立したか。
## 戻り値: [{ "timing": TIMINGS のどれか, "cue": 部品名, "kind": &"confirm" / &"expect" }]
func plan(flag: StringName, new_flag: bool, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mode := config.mode if config.MODES.has(config.mode) else &"normal"
	# 前の回転で「次回転開始時」に回した告知
	if _pending_next != &"" and flag != &"":
		out.append({"timing": &"lever", "cue": _pending_next, "kind": &"confirm"})
		announced = true
	_pending_next = &""
	if flag != &"" and new_flag and not announced and rng.randi_range(0, 9999) < int(config.confirm_bp.get(mode, 10000)):
		var timing := _pick_timing(mode, rng)
		var cue := _pick_confirm(mode, rng)
		if config.premium_bp > 0 and not config.premium_cues.is_empty() and rng.randi_range(0, 9999) < config.premium_bp:
			cue = config.premium_cues[rng.randi_range(0, config.premium_cues.size() - 1)]
		if timing == &"next_spin":
			_pending_next = cue
		else:
			out.append({"timing": timing, "cue": cue, "kind": &"confirm"})
			announced = true
	# 期待演出（成立していなくても出る）
	var pair: PackedInt32Array = config.expect_bp.get(mode, PackedInt32Array([0, 0]))
	var bp := pair[0] if flag != &"" else pair[1]
	var roll := rng.randi_range(0, 9999)
	if bp > 0 and roll < bp and not config.expect_cues.is_empty():
		var cue: StringName = config.expect_cues[rng.randi_range(0, config.expect_cues.size() - 1)]
		var timing: StringName = AnnounceConfig.TIMINGS[rng.randi_range(0, 3)]   # 期待演出は第 2 停止までに出す
		out.append({"timing": timing, "cue": cue, "kind": &"expect"})
	return out


func _pick_timing(mode: StringName, rng: RandomNumberGenerator) -> StringName:
	var w: PackedInt32Array = config.confirm_timing_weights.get(mode, PackedInt32Array([1, 0, 0, 0, 0, 0]))
	var total := 0
	for v in w:
		total += v
	if total <= 0:
		return &"all_stop"
	var r := rng.randi_range(0, total - 1)
	for i in w.size():
		r -= w[i]
		if r < 0:
			return AnnounceConfig.TIMINGS[i]
	return &"all_stop"


func _pick_confirm(mode: StringName, rng: RandomNumberGenerator) -> StringName:
	var cues: Array = config.confirm_cues_by_mode.get(mode, config.confirm_cues)
	if cues.is_empty():
		cues = config.confirm_cues
	return cues[rng.randi_range(0, cues.size() - 1)]
