class_name RushFxConfig
extends Resource
## RUSH 演出の段取り（見た目・音だけの値。結果には効かない）。
## RushController / SlotGame.rush_event の出来事を「演出の合図（キュー）」へ対応づける。
## 表示側（FxDirector3D・HUD・AudioManager）は cue_for() の戻り値の parts を順に再生する。
## すべての演出は短縮・スキップできる（skip_level）。所要時間はシミュレーションの消化時間にも使う。

enum SkipLevel { FULL, SHORT, SKIP }

@export var skip_level: SkipLevel = SkipLevel.FULL
## 合図ごとの演出の部品（表示側が実装する単位）。仕様 docs/RUSH_SYSTEM.md 7 章。
@export var cue_parts: Dictionary = {
	&"enter_jackpot_rush": PackedStringArray(["bgm_jackpot_rush", "cabinet_element_glow_up", "stop_sound_jackpot_rush", "hud_chain", "hud_total_damage"]),
	&"enter_heavens_gate": PackedStringArray(["reels_reverse", "silence", "sky_gate_appear", "gate_open_light", "bgm_heavens_gate_chorus", "enchant_silver_gold"]),
	&"enter_gods_domain": PackedStringArray(["special_freeze", "time_stop", "temple_awaken", "cabinet_final_form", "enchant_rainbow", "bgm_gods_domain", "confirm_sound"]),
	&"continue_jackpot_rush": PackedStringArray(["chain_count_up"]),
	&"continue_heavens_gate": PackedStringArray(["chain_count_up"]),
	&"continue_gods_domain": PackedStringArray(["chain_count_up"]),
	&"stock_revive_jackpot_rush": PackedStringArray(["stock_consume"]),
	&"stock_revive_heavens_gate": PackedStringArray(["gate_closing", "gate_reopen", "stock_consume"]),
	&"stock_revive_gods_domain": PackedStringArray(["stock_consume"]),
	&"stock_gain": PackedStringArray(["stock_gain"]),
	&"second_wind_start": PackedStringArray(["cabinet_glow_off", "bgm_stop", "wind_ambient", "glyph_flicker", "hud_second_wind_left"]),
	&"second_wind_spin": PackedStringArray(["hud_second_wind_left"]),
	&"second_wind_return": PackedStringArray(["wind_reverse", "enchant_relight"]),
	&"rush_end": PackedStringArray(["rush_result"]),
	&"heaven_door": PackedStringArray(["setting_max_flash"]),
	&"setting_changed": PackedStringArray(["setting_change"]),
}
## 合図ごとの所要時間（ミリ秒）。[フル, 短縮]。スキップは 0。
@export var cue_ms: Dictionary = {
	&"enter_jackpot_rush": PackedInt32Array([4000, 1200]),
	&"enter_heavens_gate": PackedInt32Array([9000, 2000]),
	&"enter_gods_domain": PackedInt32Array([12000, 2500]),
	&"continue_jackpot_rush": PackedInt32Array([300, 100]),
	&"continue_heavens_gate": PackedInt32Array([300, 100]),
	&"continue_gods_domain": PackedInt32Array([300, 100]),
	&"stock_revive_jackpot_rush": PackedInt32Array([1500, 500]),
	&"stock_revive_heavens_gate": PackedInt32Array([3500, 800]),
	&"stock_revive_gods_domain": PackedInt32Array([1500, 500]),
	&"stock_gain": PackedInt32Array([800, 200]),
	&"second_wind_start": PackedInt32Array([3000, 800]),
	&"second_wind_spin": PackedInt32Array([300, 100]),
	&"second_wind_return": PackedInt32Array([3000, 800]),
	&"rush_end": PackedInt32Array([2500, 800]),
	&"heaven_door": PackedInt32Array([1500, 500]),
	&"setting_changed": PackedInt32Array([800, 300]),
}


## 出来事 1 件に対応する合図。合図が無い出来事は { "cue": &"" }。
## 戻り値: { "cue": StringName, "parts": PackedStringArray, "ms": int }
func cue_for(event: Dictionary, rules: RushRules) -> Dictionary:
	var cue: StringName = &""
	match event.type:
		&"rush_enter":
			cue = StringName("enter_%s" % _rank_id(rules, event.rank))
		&"rank_up":
			cue = StringName("enter_%s" % _rank_id(rules, event.to))
		&"continue_roll":
			if event.success:
				cue = StringName("continue_%s" % _rank_id(rules, event.rank))
		&"stock_consume":
			cue = StringName("stock_revive_%s" % _rank_id(rules, event.get("rank", 0)))
		&"stock_gain", &"second_wind_start", &"second_wind_spin", &"second_wind_return", &"rush_end", &"heaven_door", &"setting_changed":
			cue = event.type
	if cue == &"" or not cue_parts.has(cue):
		return {"cue": &"", "parts": PackedStringArray(), "ms": 0}
	return {"cue": cue, "parts": cue_parts[cue], "ms": duration_ms(cue)}


func duration_ms(cue: StringName) -> int:
	if skip_level == SkipLevel.SKIP or not cue_ms.has(cue):
		return 0
	var pair: PackedInt32Array = cue_ms[cue]
	return pair[mini(int(skip_level), pair.size() - 1)]


func _rank_id(rules: RushRules, rank: int) -> StringName:
	return rules.rank_ids[clampi(rank, 0, rules.rank_ids.size() - 1)]
