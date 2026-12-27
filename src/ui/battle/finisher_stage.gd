class_name FinisherStage
extends RefCounted
## 締めの一撃（放電・3 スピンの組み合わせ・真覚醒の一撃）の見せ方（表示層）。
## BattleFinishers が付けた fx の名前で、動き・VFX・音・構図を変える。計算は済んでいて、ここでは見せるだけ。
## 使う VFX の部品はすべて BattleWarmup で準備済みのもの。

## 見せ方。色、溜めの音、着弾の音、着弾の形。無い名前は combo の既定。
const LOOKS := {
	&"discharge": {"color": Color(1.0, 0.84, 0.22), "ready": &"battle_charge", "hit": &"battle_thunder", "shape": &"storm"},
	&"overcharge": {"color": Color(1.0, 0.92, 0.45), "ready": &"battle_charge", "hit": &"battle_thunder", "shape": &"storm"},
	&"elemental": {"color": Color(1.0, 0.78, 0.18), "ready": &"battle_swing_heavy", "hit": &"battle_thunder", "shape": &"thunder_cut"},
	&"judgement": {"color": Color(1.0, 0.80, 0.42), "ready": &"battle_guard_up", "hit": &"battle_smash", "shape": &"ram"},
	&"bulwark": {"color": Color(0.36, 0.68, 1.0), "ready": &"battle_guard_up", "hit": &"battle_smash", "shape": &"ram"},
	&"bash": {"color": Color(0.36, 0.68, 1.0), "ready": &"battle_guard_up", "hit": &"battle_smash", "shape": &"ram"},
	&"blood_rite": {"color": Color(1.0, 0.16, 0.24), "ready": &"battle_charge", "hit": &"battle_slash_heavy", "shape": &"blood"},
	&"aurora": {"color": Color(0.35, 0.95, 0.85), "ready": &"battle_summon", "hit": &"battle_finale", "shape": &"aurora"},
	&"overflow": {"color": Color(0.36, 1.0, 0.52), "ready": &"rest_heal", "hit": &"magic_hit", "shape": &"bloom"},
	&"blood_fang": {"color": Color(1.0, 0.14, 0.24), "ready": &"battle_charge", "hit": &"battle_slash_heavy", "shape": &"fangs"},
	&"awaken_thunder_legacy": {"color": Color(1.0, 0.86, 0.30), "ready": &"battle_charge", "hit": &"battle_thunder", "shape": &"god_thunder", "shout": "雷雲よ、集え"},
	&"awaken_blood_pact": {"color": Color(1.0, 0.16, 0.26), "ready": &"battle_summon", "hit": &"battle_slash_heavy", "shape": &"feast", "shout": "流した血を、力に"},
	&"awaken_maw_feast": {"color": Color(0.66, 0.26, 1.0), "ready": &"battle_summon", "hit": &"battle_smash", "shape": &"maw", "shout": "喰らい尽くせ"},
	&"awaken_orrery_core": {"color": Color(0.36, 0.76, 1.0), "ready": &"meteor_chant", "hit": &"battle_finale", "shape": &"planets", "shout": "星々よ、一列に"},
	# 主人公の回し方の技（CharacterArt）
	&"art_edge": {"color": Color(0.45, 0.95, 1.0), "ready": &"battle_swing_heavy", "hit": &"battle_slash_heavy", "shape": &"iai"},
	&"art_magazine": {"color": Color(1.0, 0.72, 0.30), "ready": &"battle_charge", "hit": &"battle_smash", "shape": &"volley"},
	&"art_chant_bolt": {"color": Color(1.0, 0.84, 0.22), "ready": &"meteor_chant", "hit": &"battle_thunder", "shape": &"god_thunder"},
	&"art_chant_gem": {"color": Color(0.72, 0.52, 1.0), "ready": &"meteor_chant", "hit": &"battle_finale", "shape": &"planets"},
	&"art_chant_shield": {"color": Color(0.36, 0.68, 1.0), "ready": &"meteor_chant", "hit": &"battle_smash", "shape": &"ram"},
	&"art_chant_heart": {"color": Color(0.36, 1.0, 0.52), "ready": &"meteor_chant", "hit": &"magic_hit", "shape": &"bloom"},
	&"art_chant_skull": {"color": Color(0.66, 0.26, 1.0), "ready": &"meteor_chant", "hit": &"battle_smash", "shape": &"maw"},
	&"art_chant_sword": {"color": Color(0.45, 0.95, 1.0), "ready": &"meteor_chant", "hit": &"battle_slash_heavy", "shape": &"rain"},
	&"art_chant_blood": {"color": Color(1.0, 0.16, 0.26), "ready": &"meteor_chant", "hit": &"battle_slash_heavy", "shape": &"feast"},
}
const DEFAULT := {"color": Color(0.90, 0.80, 0.42), "ready": &"battle_swing_heavy", "hit": &"battle_slash_heavy", "shape": &"cut"}

var p: BattlePresenter
## いま見せているか（確認用）。
var busy := false


func _init(presenter: BattlePresenter) -> void:
	p = presenter


## events: 同じ締めの一撃の出来事。主人公は元の位置にいる。戻り値は続けてよいか。
func play(events: Array, token: int) -> bool:
	busy = true
	var ok := await _play(events, token)
	busy = false
	return ok


func _play(events: Array, token: int) -> bool:
	var fx: StringName = &""
	var label := ""
	var hits := {}   # 敵 → 合計
	var loud: Array[Dictionary] = []
	for e: Dictionary in events:
		if e.has("finisher"):
			fx = e.fx
			label = e.finisher
		match e.type:
			&"damage_enemy":
				var i := int(e.get("unit", 0))
				hits[i] = int(hits.get(i, 0)) + int(e.amount)
				if int(e.get("shield", 0)) > 0:
					p._pending.append({"type": &"shield", "unit": i, "amount": e.shield})
			&"break_gain", &"trait_gauge": p._pending.append(e)
			&"heal", &"max_hp_gain", &"volt", &"awaken_gauge", &"awaken_burst", &"damage_player": pass
			_: loud.append(e)
	if hits.is_empty():
		p._flush_pending()
		return await p._play_loud(loud, token)
	var look: Dictionary = LOOKS.get(fx, DEFAULT)
	var burst := String(fx).begins_with("awaken_")
	var full := burst and p._want_special(fx)
	if not hits.has(p.stage.field.focus):
		p._focus(hits.keys()[0])
	if not await _ready_up(look, label, full, token):
		return false
	if not await _strike(look, hits, full, burst, token):
		return false
	var healed := 0
	for e: Dictionary in events:
		if e.type == &"heal" or e.type == &"max_hp_gain":
			healed += int(e.amount)
	if healed > 0:
		_drink(healed, look.color)
	if not await p._play_loud(loud, token):
		return false
	var go := await p._wait(0.30 if burst else 0.12, token)
	if look.shape == &"iai":
		p.stage.field.reset_ally()
	return go


## 溜め。真覚醒の一撃だけは、暗転と口上が付く。
func _ready_up(look: Dictionary, label: String, full: bool, token: int) -> bool:
	var field := p.stage.field
	var color: Color = look.color
	if full:
		p._set_special(true)
		p._hush = true
		AudioManager.pause_bgm(0.05)
		field.set_dim(0.55, 0.2)
		p.director.shot(&"CHANT" if field.ally.is_magic() else &"FACE", 0.0)
		p._show_title(str(look.shout), 0.6, color.lerp(Color.WHITE, 0.55))
		var foot := p.fx.ally_foot()
		BattleVfx.column(field.fx_layer, foot, 1.1, 6.0, color, 1.0, 0.8)
		BattleVfx.gather(field.fx_layer, foot + Vector3(0, 1.4, 0), 2.6, 90, color, 0.6)
		AudioManager.play(&"altar_awaken", -4.0)
		if not await p._wait(0.62, token):
			return false
	p._show_title(label, 1.0 if full else 0.6, color.lerp(Color.WHITE, 0.4))
	AudioManager.play(look.ready, -4.0)
	field.ally.play_battle(&"gun_aim" if field.ally.is_gunner() else &"cast" if field.ally.is_magic() or look.shape in [&"storm", &"god_thunder", &"aurora", &"planets", &"bloom", &"maw"] else &"slash_c")
	p.fx.charge(color, 2 if full else 1, 0.25)
	if field.ally.is_ranged() and not full:   # 離れて撃つ人は、放つ姿を先に見せてから着弾へ切り替える
		p.director.shot(&"GUN" if field.ally.is_gunner() else &"CHANT", 0.0)
	else:
		p.director.shot(&"WIDE" if look.shape in [&"storm", &"god_thunder", &"aurora", &"planets"] else &"IMPACT", 0.0 if full else 0.18)
	return await p._wait(0.42 if full else 0.24, token)


func _strike(look: Dictionary, hits: Dictionary, full: bool, burst: bool, token: int) -> bool:
	var field := p.stage.field
	var color: Color = look.color
	# 大きい一撃は、当たる前の動きがある
	if full:
		match look.shape:
			&"planets":   # 星の環が、奥から 1 つずつ並ぶ
				for k in 4:
					BattleVfx.ring(field.fx_layer, p.fx.enemy_foot() + Vector3(0, 7.0 - 1.5 * k, 0), 7.0 - 1.3 * k, color.lerp(Color(1.0, 0.75, 0.4), 0.25 * k), 0.6)
					AudioManager.play(&"synergy_tick_%d" % mini(k + 1, 3), -4.0)
					if not await p._wait(0.10, token):
						return false
			&"maw":   # 足元が裂けて、闇があごを開く
				BattleVfx.crack(field.fx_layer, p.fx.enemy_foot(), 5.5, color, 1.6)
				BattleVfx.gather(field.fx_layer, field.enemy_center(), 4.0, 90, color, 0.45)
				if not await p._wait(0.40, token):
					return false
			&"god_thunder":   # 雲の中で先に光る
				for k in 3:
					BattleVfx.arcs(field.fx_layer, p.fx.enemy_foot() + Vector3(1.6 * (k - 1), 7.5, 0), 2.6, 4, color, 0.3)
					AudioManager.play(&"battle_charge", -10.0, 1.2 + 0.2 * k)
					if not await p._wait(0.12, token):
						return false
			&"feast":
				for k in 2:
					BattleVfx.slash(field.fx_layer, field.enemy_center(), p.fx.forward(), 3.2, 40.0 if k == 0 else 140.0, color, 0.35)
					AudioManager.play(&"battle_slash", -4.0)
					if not await p._wait(0.13, token):
						return false
		field.set_dim(0.0, 0.15)
		p._end_hush(0.4)
	if look.shape == &"volley":   # 弾倉からまとめて撃つ
		for k in 9:
			p.gun_shot(color, 0.8, p.fx.contact_point(0.3 * (k % 3 - 1)))
			if not await p._wait(0.045, token):
				return false
	elif look.shape == &"iai":   # 構えてから 1 歩で斬り抜ける
		field.ally.position = p._near_point()
		if not await p._wait(0.05, token):
			return false
	if field.ally.is_ranged() and not full:
		p.director.shot(&"WIDE" if look.shape in [&"storm", &"god_thunder", &"aurora", &"planets"] else &"IMPACT", 0.0)
	var power := 1.0 if burst else 0.6
	for i: int in hits:
		_impact(look.shape, i, color, power)
	AudioManager.play(look.hit, -2.0 if burst else -4.0)
	if burst:
		AudioManager.play(&"battle_finale", -5.0)
		p.stage.flash.flash(color, FxSettings.flash_amount(0.18), 0.3)
	var sum := 0
	for i: int in hits:
		sum += int(hits[i])
		if i != field.focus:
			p._pending.append({"type": &"damage_enemy", "unit": i, "amount": hits[i], "symbol": &"basic"})
	p._land(&"basic", int(hits.get(field.focus, 0)), power, true, 1.2 if burst else 0.9, 0.0, burst)
	if hits.size() > 1 and burst:
		p._show_title("合計 %d" % sum, 0.6, color.lerp(Color.WHITE, 0.5))
	if not await p._wait(0.50 if burst else 0.30, token):
		return false
	if full:
		p._set_special(false)
	return true


## 画面の右の向き。
func stage_right() -> Vector3:
	return p.stage.camera.global_basis.x


## 着弾の形。
func _impact(shape: StringName, i: int, color: Color, power: float) -> void:
	var field := p.stage.field
	var layer := field.fx_layer
	var at := field.enemy_center(i)
	var foot := at - Vector3(0, field.enemy_size(i) * 0.48, 0)
	BattleVfx.star(layer, at, 3.0 + 3.0 * power, color, 0.32)
	match shape:
		&"storm", &"thunder_cut":
			BattleVfx.bolt(layer, foot + Vector3(0.6, 11.0, 0), foot, 0.30, color, 0.36, 4)
			BattleVfx.arcs(layer, at, 2.0, 6, color, 0.5)
			if shape == &"thunder_cut":
				BattleVfx.slash(layer, at, p.fx.forward(), 3.0, 60.0, Color(0.12, 0.92, 0.74), 0.4)
		&"god_thunder":
			for k in 3:
				BattleVfx.bolt(layer, foot + Vector3(1.8 * (k - 1), 13.0, -0.6 * k), foot, 0.42, color, 0.45, 5, 0.05 * k)
			BattleVfx.column(layer, foot, 1.7, 10.0, color, 0.8)
			BattleVfx.crack(layer, foot, 4.6, color, 2.2)
			BattleVfx.arcs(layer, at, 3.0, 10, color, 0.7)
		&"ram":
			BattleVfx.ring(layer, at, 6.0, color, 0.45)
			BattleVfx.debris(layer, at, p.fx.forward() + Vector3.UP, 34, 9.0, 0.28)
			BattleVfx.crack(layer, foot, 3.2, color, 2.0)
		&"fangs":   # 上下から噛みつく
			for side: float in [-1.0, 1.0]:
				for k: float in [-1.0, 1.0]:
					BattleVfx.slash(layer, at + stage_right() * 0.5 * k + Vector3(0, 0.5 * side, 0), p.fx.forward(), 2.6, 90.0 + 14.0 * k * side, color, 0.45)
			BattleVfx.sparks(layer, at, Vector3.UP, 90, 9.0, color, 85.0, 0.7, 1.4)
		&"iai":   # 長い 1 本の線と、遅れて散る火花
			BattleVfx.slash(layer, at, p.fx.forward(), 5.2, 12.0, color, 0.5)
			BattleVfx.slash(layer, at, p.fx.forward(), 3.6, 168.0, color.lerp(Color.WHITE, 0.5), 0.4)
			BattleVfx.sparks(layer, at, p.fx.forward(), 90, 11.0, color, 50.0)
		&"volley":
			BattleVfx.sparks(layer, at, Vector3.UP, 90, 9.0, color, 80.0)
			BattleVfx.debris(layer, at, p.fx.forward() + Vector3.UP, 26, 8.0, 0.24)
			BattleVfx.ring(layer, at, 5.0, color, 0.4)
		&"rain":   # 光の剣が降る
			for k in 5:
				var to := foot + stage_right() * (0.7 * (k - 2))
				BattleVfx.bolt(layer, to + Vector3(0.8, 9.0, 0), to, 0.34, color, 0.34, 0, 0.04 * k)
			BattleVfx.sparks(layer, at, Vector3.UP, 60, 8.0, color, 70.0)
		&"blood":
			BattleVfx.slash(layer, at, p.fx.forward(), 3.2, 90.0, color, 0.42)
			BattleVfx.sparks(layer, at, Vector3.UP, 60, 8.0, color, 80.0)
		&"feast":
			BattleVfx.slash(layer, at, p.fx.forward(), 4.4, 90.0, color, 0.5)
			BattleVfx.sparks(layer, at, Vector3.UP, 120, 11.0, color, 85.0, 0.8, 1.6)
			BattleVfx.column(layer, foot, 1.3, 6.0, color, 0.7)
		&"maw":   # 上下のあごが閉じる
			for side: float in [-1.0, 1.0]:
				BattleVfx.slash(layer, at + Vector3(0, 0.9 * side, 0), p.fx.forward(), 4.0, 90.0 + 90.0 * side, color, 0.5)
			BattleVfx.gather(layer, at, 3.6, 80, color, 0.4)
			BattleVfx.debris(layer, at, Vector3.UP, 40, 8.0, 0.3)
			BattleVfx.ring(layer, at, 7.0, color, 0.5)
		&"planets":
			for k in 3:
				BattleVfx.ring(layer, at, 4.0 + 2.5 * k, color.lerp(Color(1.0, 0.75, 0.4), 0.4 * k), 0.5 + 0.1 * k)
			BattleVfx.column(layer, foot, 1.5, 12.0, color, 0.9)
			BattleVfx.motes(layer, foot, 2.4, 80, color, 1.6, 3.6)
		&"aurora":
			for k in 3:
				BattleVfx.column(layer, foot + Vector3(0.9 * (k - 1), 0, -0.4 * k), 0.7, 7.0, [Color(0.3, 1.0, 0.7), Color(0.3, 0.75, 1.0), Color(0.9, 0.45, 1.0)][k], 0.8)
		&"bloom":
			BattleVfx.column(layer, foot, 1.0, 5.0, color, 0.7)
			BattleVfx.motes(layer, foot, 1.8, 60, color, 1.2, 3.0)
		_:
			BattleVfx.slash(layer, at, p.fx.forward(), 3.4, 65.0, color, 0.42)
			BattleVfx.sparks(layer, at, Vector3.UP, 50, 8.0, color, 70.0)


## 吸った命が主人公へ戻る。
func _drink(amount: int, color: Color) -> void:
	var foot := p.fx.ally_foot()
	p._player_hp = mini(p._player_hp + amount, p.game.battle.player_max_hp)
	p.hud.show_player(p._player_hp, p._block)
	BattleVfx.gather(p.stage.field.fx_layer, foot + Vector3(0, 1.2, 0), 2.4, 60, color, 0.5)
	p._number(foot + Vector3(0, 2.0, 0), "回復 +%d" % amount, 0.4, Color(0.62, 1.0, 0.70))
	AudioManager.play(&"rest_heal", -6.0)


## RUSH のあいだの回し方の技（連撃乱舞・魔法連鎖・無限弾倉）。続くほど手数が増えるのを、液晶の中の敵に見せる。待たせない。
func rush_combo(skills: Array) -> void:
	for s: Dictionary in skills:
		if s.big:
			continue
		var hits := clampi(int(s.hits), 1, 8)
		p._show_title("%s ×%d" % [s.label, hits], 0.6, Color(1.0, 0.92, 0.62))
		var tw := p.create_tween().set_ignore_time_scale(true)
		for k in hits:
			tw.tween_callback(_rush_hit.bind(StringName(s.art), k))
			tw.tween_interval(0.07)


func _rush_hit(art: StringName, k: int) -> void:
	var field := p.stage.field
	if field.focus >= field.count:
		return
	var at := field.enemy_center() + stage_right() * (0.35 * (k % 3 - 1)) + Vector3(0, 0.25 * (k % 2), 0)
	match art:
		&"edge":
			BattleVfx.slash(field.fx_layer, at, p.fx.forward(), 2.8, 30.0 + 65.0 * k, LOOKS[&"art_edge"].color, 0.3)
			AudioManager.play(&"battle_slash", -9.0, 1.0 + 0.05 * k)
		&"chant":
			var tone: Color = [Color(1.0, 0.84, 0.22), Color(0.72, 0.52, 1.0), Color(0.36, 0.76, 1.0)][k % 3]
			BattleVfx.bolt(field.fx_layer, at + Vector3(0.8 * (k % 3 - 1), 8.0, 0), at, 0.24, tone, 0.3, 3)
			BattleVfx.star(field.fx_layer, at, 2.4, tone, 0.25)
			AudioManager.play(&"magic_hit", -9.0, 1.0 + 0.06 * k)
		&"magazine":
			BattleVfx.sparks(field.fx_layer, at, Vector3.UP, 22, 7.0, LOOKS[&"art_magazine"].color, 70.0)
			BattleVfx.star(field.fx_layer, at, 1.6, LOOKS[&"art_magazine"].color, 0.14)
			AudioManager.play(&"gun_shot", -9.0, FxSettings.rng.randf_range(0.95, 1.06))


## RUSH の回転で放たれたとき: 筐体の画面のまま、液晶の中の敵に着弾だけを見せる。待たせない。
func flash_in_slot(events: Array) -> void:
	var seen := {}
	for e: Dictionary in events:
		if e.type != &"damage_enemy" or not e.has("finisher") or seen.has([e.spin, e.unit]):
			continue
		seen[[e.spin, e.unit]] = true
		var look: Dictionary = LOOKS.get(e.fx, DEFAULT)
		_impact(look.shape, int(e.unit), look.color, 0.8)
		AudioManager.play(look.hit, -6.0)
		p._show_title(e.finisher, 0.6, (look.color as Color).lerp(Color.WHITE, 0.4))
