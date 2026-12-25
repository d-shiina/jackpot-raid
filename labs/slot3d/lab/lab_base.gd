extends Node3D
## 3 つの試作が共通で使う土台。
## 空気（光・霧）、カメラ、敵と主人公のかんたんな戦闘、画面の文字、音、
## デバッグ操作（リーチ・大当たり・RUSH を好きなときに起こす）、自動プレイ。
## ここは抽選のしかたを決めない。抽選と操作は試作ごとのファイルにある。

const Sym := preload("res://lab/sym.gd")

const TEAL := Color(0.25, 0.9, 0.8)
const GOLD := Color(0.95, 0.74, 0.30)
const RED := Color(1.0, 0.25, 0.15)

const MOODS := {
	"normal": {"bg": Color(0.015, 0.05, 0.055), "amb": Color(0.30, 0.55, 0.50), "sun": Color(0.80, 1.0, 0.95), "fog": Color(0.03, 0.11, 0.11), "e": 0.9},
	"reach": {"bg": Color(0.01, 0.01, 0.03), "amb": Color(0.22, 0.22, 0.45), "sun": Color(0.6, 0.6, 1.0), "fog": Color(0.02, 0.02, 0.08), "e": 0.6},
	"hot": {"bg": Color(0.06, 0.0, 0.0), "amb": Color(0.6, 0.2, 0.2), "sun": Color(1.0, 0.5, 0.4), "fog": Color(0.15, 0.02, 0.02), "e": 0.7},
	"rush": {"bg": Color(0.30, 0.13, 0.02), "amb": Color(1.0, 0.75, 0.35), "sun": Color(1.0, 0.85, 0.5), "fog": Color(0.45, 0.22, 0.05), "e": 1.5},
	"upper": {"bg": Color(0.10, 0.14, 0.45), "amb": Color(0.85, 0.9, 1.0), "sun": Color(1.0, 1.0, 1.0), "fog": Color(0.35, 0.45, 0.95), "e": 1.8},
}


class Enemy:
	var node: Node3D
	var body: MeshInstance3D
	var bar: MeshInstance3D
	var label: Label3D
	var hp := 1
	var hp_max := 1
	var atk := 6
	var alive := true
	var home := Vector3.ZERO
	var big := 1.0


# ---- 状態 ----
var cam: Camera3D
var cam_pos := Vector3(0, 6, 10)
var cam_look := Vector3.ZERO
var cam_fov := 55.0
var _cam_look_now := Vector3.ZERO
var _shake := 0.0
var env: Environment
var sun: DirectionalLight3D
var floor_mat: StandardMaterial3D
var mood := "normal"

var enemies: Array[Enemy] = []
var hero: Node3D
var hero_hp := 60
var hero_hp_max := 60
var hero_block := 0
var atk_pct := 100
var kills := 0

var rush_rank := -1          # -1 通常 / 0 RUSH / 1 上位 RUSH
var rush_spins := 0
var rush_total := 0
var tempo := 1.0             # 試作の時間の進み（演出のスロー用）
var busy := false            # 結果を見せている間（操作を受け付けない）
var auto := false            # 自動プレイ
var demo := false            # 録画用の筋書き
var spins := 0
var perfects := 0
var _spin_t0 := 0.0
var _spin_sum := 0.0
var _spin_n := 0
var _t := 0.0
var rng := RandomNumberGenerator.new()

var _hud: CanvasLayer
var _title: Label
var _mode: Label
var _stats: Label
var _hero_l: Label
var _hint: Label
var _debug: Label
var _banner: Label
var _toast: Label
var _flash: ColorRect
var _vig: TextureRect
var _players: Array[AudioStreamPlayer] = []
var _pi := 0
var _bgm: AudioStreamPlayer
var _bgm_name := ""
var _loop: AudioStreamPlayer
var _sounds := {}
var _demo_plan: Array = []
var _want := ""              # 押されたデバッグ操作（結果を見せている間は、終わるまで待つ）


# ---- 試作ごとに上書きするもの ----
func proto_title() -> String: return ""
func hint_text() -> String: return ""
func setup() -> void: pass
func press(_what: String) -> void: pass
func dbg_reach() -> void: pass
func dbg_jackpot() -> void: pass
func on_rush_changed() -> void: pass
func bot(_delta: float) -> void: pass
func tick(_delta: float) -> void: pass
func debug_text() -> String: return ""
func can_debug() -> bool: return not busy and rush_rank < 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	demo = "demo" in args
	rng.seed = 20261225 if demo else int(Time.get_ticks_usec())
	_world()
	_build_hud()
	setup()
	_cam_look_now = cam_look
	cam.position = cam_pos
	cam.look_at(cam_look)
	bgm("bgm_battle", -16.0)
	_refresh()
	if demo:
		auto = true
		_demo_plan = [[7.0, "reach"], [14.0, "jackpot"], [30.0, "upper"], [41.0, "end"], [47.0, "quit"]]


func _world() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = MOODS.normal.bg
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = MOODS.normal.amb
	env.ambient_light_energy = 0.9
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.15
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_light_color = MOODS.normal.fog
	env.fog_density = 0.018
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.light_color = MOODS.normal.sun
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = cam_fov
	cam.far = 200.0
	add_child(cam)
	cam.make_current()
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	floor_mi.mesh = pm
	floor_mat = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.05, 0.09, 0.09)
	floor_mat.roughness = 0.55
	floor_mat.metallic = 0.3
	floor_mi.material_override = floor_mat
	floor_mi.position.y = -0.02
	add_child(floor_mi)
	hero = _figure(Color(0.85, 0.8, 0.65), TEAL, 1.0)
	add_child(hero)


func _figure(body_c: Color, eye_c: Color, s: float) -> Node3D:
	var n := Node3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.38 * s
	cap.height = 1.5 * s
	var b := MeshInstance3D.new()
	b.name = "B"
	b.mesh = cap
	b.material_override = Sym.mat(body_c, 0.05, 0.1, 0.6)
	b.position.y = 0.75 * s
	n.add_child(b)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.33 * s
	sm.height = 0.66 * s
	head.mesh = sm
	head.material_override = b.material_override
	head.position.y = 1.75 * s
	n.add_child(head)
	for x in [-0.13, 0.13]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.06 * s
		em.height = 0.12 * s
		eye.mesh = em
		eye.material_override = Sym.mat(eye_c, 2.5)
		eye.position = Vector3(x * s, 1.8 * s, 0.28 * s)
		n.add_child(eye)
	return n


# ---- 敵 ----
func add_enemy(pos: Vector3, hp: int, big := 1.0, atk := 6, face_z := 1.0) -> Enemy:
	var e := Enemy.new()
	e.node = _figure(Color(0.22, 0.12, 0.3), Color(1.0, 0.3, 0.2), 1.25 * big)
	e.body = e.node.get_node("B")
	e.node.position = pos
	if face_z < 0.0:
		e.node.rotation.y = PI
	e.home = pos
	e.hp = hp
	e.hp_max = hp
	e.atk = atk
	e.big = big
	add_child(e.node)
	var back := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.7 * big, 0.16)
	back.mesh = q
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0, 0, 0, 0.75)
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	back.material_override = bm
	back.position.y = 3.0 * big
	e.node.add_child(back)
	e.bar = MeshInstance3D.new()
	var q2 := QuadMesh.new()
	q2.size = Vector2(1.62 * big, 0.1)
	e.bar.mesh = q2
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 1.0, 0.5)
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.no_depth_test = true
	fm.render_priority = 2
	e.bar.material_override = fm
	e.bar.position.y = 3.0 * big
	e.node.add_child(e.bar)
	e.label = Label3D.new()
	e.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	e.label.font_size = 44
	e.label.outline_size = 10
	e.label.pixel_size = 0.008 * maxf(1.0, big * 0.8)
	e.label.position.y = 3.3 * big
	e.label.no_depth_test = true
	e.node.add_child(e.label)
	_enemy_bar(e)
	enemies.append(e)
	return e


func _enemy_bar(e: Enemy) -> void:
	var r := clampf(float(e.hp) / float(e.hp_max), 0.0, 1.0)
	e.bar.scale.x = maxf(r, 0.001)
	e.label.text = "%d / %d" % [maxi(e.hp, 0), e.hp_max]


func alive_enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for e in enemies:
		if e.alive:
			out.append(e)
	return out


func first_alive() -> Enemy:
	for e in enemies:
		if e.alive:
			return e
	return null


## 敵にダメージ。攻撃力（宝石）と RUSH の倍率はここで掛ける。
func hit(e: Enemy, base: int, color := Color.WHITE, heavy := false) -> int:
	if e == null or not e.alive:
		return 0
	var mult := [100, 200, 300][rush_rank + 1] as int
	var dmg := maxi(1, base * atk_pct / 100 * mult / 100)
	e.hp -= dmg
	_enemy_bar(e)
	number(e.node.global_position + Vector3(rng.randf_range(-0.4, 0.4), 2.4 * e.big, 0.3), str(dmg), color, 1.0 + minf(dmg / 40.0, 1.6))
	shake(0.12 + minf(dmg / 120.0, 0.5))
	var tw := create_tween()
	e.node.scale = Vector3.ONE * (1.25 if heavy else 1.12)
	tw.tween_property(e.node, "scale", Vector3.ONE, 0.18)
	if e.hp <= 0:
		e.alive = false
		kills += 1
		sfx("overkill", 1.0, -6.0)
		var t2 := create_tween()
		t2.tween_property(e.node, "scale", Vector3(1.3, 0.02, 1.3), 0.3).set_delay(0.15)
		t2.tween_callback(func() -> void:
			if is_instance_valid(e.node):
				e.node.visible = false)
	return dmg


func number(pos: Vector3, text: String, color := Color.WHITE, size := 1.0) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 96
	l.outline_size = 24
	l.modulate = color
	l.pixel_size = 0.009 * size
	l.render_priority = 5
	l.outline_render_priority = 4
	add_child(l)
	l.global_position = pos
	var tw := create_tween()
	tw.tween_property(l, "position:y", pos.y + 1.6, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.55)
	tw.tween_callback(l.queue_free)


func hero_gain_block(v: int) -> void:
	hero_block += v
	number(hero.global_position + Vector3(0.9, 2.0, 0), "盾 +%d" % v, Sym.COLORS[Sym.SHIELD], 0.6)
	_refresh()


func hero_heal(v: int) -> void:
	hero_hp = mini(hero_hp_max, hero_hp + v)
	number(hero.global_position + Vector3(-0.9, 2.0, 0), "回復 +%d" % v, Sym.COLORS[Sym.HEART], 0.6)
	_refresh()


func hero_power(v: int) -> void:
	atk_pct += v
	number(hero.global_position + Vector3(0, 2.6, 0), "攻撃力 +%d%%" % v, Sym.COLORS[Sym.GEM], 0.6)
	_refresh()


## 敵の番。生きている敵が順に殴る。全滅していたら次の敵を出す。
func enemy_turn() -> void:
	busy = true
	if alive_enemies().is_empty():
		await get_tree().create_timer(0.5).timeout
		respawn()
		busy = false
		return
	await get_tree().create_timer(0.25).timeout
	for e in alive_enemies():
		var tw := create_tween()
		var to := e.home.lerp(hero.global_position, 0.22)
		tw.tween_property(e.node, "position", to, 0.12)
		tw.tween_property(e.node, "position", e.home, 0.2)
		await get_tree().create_timer(0.12).timeout
		var d := maxi(0, e.atk - hero_block)
		hero_block = maxi(0, hero_block - e.atk)
		if d > 0:
			hero_hp -= d
			sfx("battle_hurt", 1.0, -6.0)
			shake(0.25)
			number(hero.global_position + Vector3(0, 2.2, 0), "-%d" % d, RED, 0.8)
		else:
			sfx("battle_block", 1.0, -6.0)
			number(hero.global_position + Vector3(0, 2.2, 0), "防いだ", Sym.COLORS[Sym.SHIELD], 0.6)
		_refresh()
		await get_tree().create_timer(0.22).timeout
	hero_block = 0
	if hero_hp <= 0:
		banner("力尽きた… やり直し", RED, 1.4)
		await get_tree().create_timer(1.2).timeout
		hero_hp = hero_hp_max
		atk_pct = 100
		respawn()
	_refresh()
	busy = false


## 敵を出し直す。試作ごとに敵の置き方が違うので上書きする。
func respawn() -> void:
	pass


func clear_enemies() -> void:
	for e in enemies:
		e.alive = false
		e.node.queue_free()
	enemies.clear()


# ---- カメラ・空気 ----
func shake(v: float) -> void:
	_shake = maxf(_shake, v)


func set_mood(m: String, dur := 0.6) -> void:
	if mood == m:
		return
	mood = m
	var d: Dictionary = MOODS[m]
	var tw := create_tween().set_parallel()
	tw.tween_property(env, "background_color", d.bg, dur)
	tw.tween_property(env, "ambient_light_color", d.amb, dur)
	tw.tween_property(env, "ambient_light_energy", d.e, dur)
	tw.tween_property(env, "fog_light_color", d.fog, dur)
	tw.tween_property(sun, "light_color", d.sun, dur)
	tw.tween_property(_vig, "modulate:a", 1.0 if m in ["reach", "hot"] else 0.0, dur)


func base_mood() -> String:
	return ["normal", "rush", "upper"][rush_rank + 1]


func _process(delta: float) -> void:
	_t += delta
	var k := 1.0 - exp(-delta * 6.0)
	cam.position = cam.position.lerp(cam_pos, k)
	_cam_look_now = _cam_look_now.lerp(cam_look, k)
	cam.fov = lerpf(cam.fov, cam_fov, k)
	var off := Vector3.ZERO
	if _shake > 0.001:
		off = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0) * _shake * 0.35
		_shake *= exp(-delta * 9.0)
	cam.look_at(_cam_look_now + off)
	if demo:
		while not _demo_plan.is_empty() and _t >= float(_demo_plan[0][0]):
			var what: String = _demo_plan.pop_front()[1]
			match what:
				"reach": _want = "reach"
				"jackpot": _want = "jackpot"
				"upper": enter_rush(1)
				"end": end_rush()
				"quit": get_tree().quit()
	if _want != "" and can_debug():
		var w := _want
		_want = ""
		if w == "reach":
			dbg_reach()
		else:
			dbg_jackpot()
	tick(delta * tempo)
	if auto:
		bot(delta * tempo)
	_debug.text = debug_text()


# ---- 回転の記録（テンポを数字で見る） ----
func spin_begin() -> void:
	_spin_t0 = _t


func spin_end() -> void:
	spins += 1
	if rush_rank < 0:
		_spin_sum += _t - _spin_t0
		_spin_n += 1
	_refresh()


# ---- RUSH ----
func enter_rush(rank: int) -> void:
	var was := rush_rank
	rush_rank = clampi(rank, 0, 1)
	if was < 0:
		rush_spins = 0
	set_mood(base_mood(), 0.8)
	flash(Color(1, 0.95, 0.7), 0.5)
	shake(0.9)
	if rush_rank == 1:
		banner("上位 RUSH  ─ HEAVEN'S GATE ─", Color(0.8, 0.9, 1.0), 2.0, 1.2)
		sfx("altar_awaken")
		bgm("bgm_heavens", -9.0)
	else:
		banner("JACKPOT RUSH 突入！", GOLD, 2.0, 1.3)
		sfx("full_burst")
		bgm("bgm_rush", -9.0)
	loop_sfx("")
	on_rush_changed()
	_refresh()


func end_rush() -> void:
	if rush_rank < 0:
		return
	rush_rank = -1
	rush_total += rush_spins
	set_mood("normal", 1.2)
	banner("RUSH 終了  %d 連" % rush_spins, TEAL, 1.6, 0.9)
	bgm("bgm_battle", -16.0)
	on_rush_changed()
	_refresh()


## RUSH の 1 回転が終わるたびに呼ぶ。続くなら true。
func rush_roll() -> bool:
	rush_spins += 1
	var rate := 0.72 if rush_rank == 0 else 0.86
	var go := rng.randf() < rate or rush_spins < 3
	if go and rush_rank == 0 and rng.randf() < 0.06:
		enter_rush(1)
	_refresh()
	return go


# ---- 画面の文字 ----
func _label(size: int, color := Color.WHITE, outline := 8) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(l)
	return l


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	_vig = TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0, 0, 0, 0.92))
	g.add_point(0.55, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 0.5)
	_vig.texture = gt
	_vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vig.stretch_mode = TextureRect.STRETCH_SCALE
	_vig.modulate.a = 0.0
	_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_vig)
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_flash)
	_title = _label(30, GOLD)
	_title.position = Vector2(28, 18)
	_title.text = proto_title()
	_mode = _label(26, TEAL)
	_mode.position = Vector2(28, 62)
	_stats = _label(20, Color(0.8, 0.9, 0.88), 6)
	_stats.position = Vector2(28, 102)
	_hero_l = _label(30, Color.WHITE)
	_hero_l.anchor_top = 1.0
	_hero_l.anchor_bottom = 1.0
	_hero_l.offset_top = -118
	_hero_l.offset_left = 28
	_hint = _label(24, Color(0.92, 0.95, 0.9))
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_top = -52
	_hint.offset_bottom = -12
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.text = hint_text()
	_debug = _label(19, Color(0.75, 0.85, 0.8), 6)
	_debug.anchor_left = 1.0
	_debug.anchor_right = 1.0
	_debug.offset_left = -470
	_debug.offset_right = -20
	_debug.offset_top = 18
	_debug.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_banner = _label(84, GOLD, 22)
	_banner.anchor_right = 1.0
	_banner.anchor_bottom = 1.0
	_banner.offset_right = 0
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.offset_bottom = -260
	_banner.modulate.a = 0.0
	_toast = _label(46, Color.WHITE, 14)
	_toast.anchor_right = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_right = 0
	_toast.offset_bottom = 0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.offset_top = 330
	_toast.modulate.a = 0.0


func debug_help() -> String:
	return "── 試すための操作 ──\n1  リーチを起こす\n2  大当たりを起こす\n3  RUSH に入る\n4  上位 RUSH に入る\n5  RUSH を終える\n0  自動プレイ %s\nR  戦闘をやり直す\nEsc  試作の一覧へ" % ("ON" if auto else "OFF")


func _refresh() -> void:
	_mode.text = ["通常", "JACKPOT RUSH ×2", "上位 RUSH ×3"][rush_rank + 1]
	_mode.add_theme_color_override("font_color", [TEAL, GOLD, Color(0.8, 0.9, 1.0)][rush_rank + 1])
	if rush_rank >= 0:
		_mode.text += "   %d 連" % rush_spins
	var avg := (_spin_sum / _spin_n) if _spin_n > 0 else 0.0
	_stats.text = "回転 %d   通常時の平均 %.1f 秒/回転   PERFECT %d   撃破 %d" % [spins, avg, perfects, kills]
	_hero_l.text = "HP %d / %d    盾 %d    攻撃力 %d%%" % [maxi(hero_hp, 0), hero_hp_max, hero_block, atk_pct]


var _banner_tw: Tween
func banner(text: String, color := GOLD, dur := 1.2, size := 1.0) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner.add_theme_font_size_override("font_size", int(84 * size))
	_banner.pivot_offset = _banner.size * 0.5
	if _banner_tw:
		_banner_tw.kill()
	_banner.modulate.a = 1.0
	_banner.scale = Vector2(1.7, 1.7)
	_banner_tw = create_tween()
	_banner_tw.tween_property(_banner, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tw.tween_property(_banner, "modulate:a", 0.0, 0.3).set_delay(dur)


var _toast_tw: Tween
func toast(text: String, color := Color.WHITE, dur := 0.7) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	if _toast_tw:
		_toast_tw.kill()
	_toast.modulate.a = 1.0
	_toast_tw = create_tween()
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.25).set_delay(dur)


func flash(c: Color, dur := 0.3) -> void:
	_flash.color = Color(c.r, c.g, c.b, 0.75)
	create_tween().tween_property(_flash, "color:a", 0.0, dur)


# ---- 音 ----
func _stream(name: String) -> AudioStream:
	if not _sounds.has(name):
		var path := "res://sfx/%s.wav" % name
		_sounds[name] = load(path) if ResourceLoader.exists(path) else null
	return _sounds[name]


func sfx(name: String, pitch := 1.0, db := -4.0) -> void:
	var s := _stream(name)
	if s == null:
		return
	if _players.is_empty():
		for i in 12:
			var p := AudioStreamPlayer.new()
			add_child(p)
			_players.append(p)
	var pl := _players[_pi]
	_pi = (_pi + 1) % _players.size()
	pl.stream = s
	pl.pitch_scale = pitch
	pl.volume_db = db
	pl.play()


func bgm(name: String, db := -12.0) -> void:
	if _bgm == null:
		_bgm = AudioStreamPlayer.new()
		add_child(_bgm)
		_bgm.finished.connect(func() -> void: _bgm.play())
	if _bgm_name == name:
		return
	_bgm_name = name
	_bgm.stream = _stream(name)
	_bgm.volume_db = db
	_bgm.play()


## リーチ中の鳴り続ける音。空の名前で止める。
func loop_sfx(name: String, db := -8.0) -> void:
	if _loop == null:
		_loop = AudioStreamPlayer.new()
		add_child(_loop)
		_loop.finished.connect(func() -> void:
			if _loop.stream != null:
				_loop.play())
	if name == "":
		_loop.stream = null
		_loop.stop()
		return
	if _loop.stream == _stream(name) and _loop.playing:
		return
	_loop.stream = _stream(name)
	_loop.volume_db = db
	_loop.play()


# ---- 物を飛ばす ----
func fly(node: Node3D, to: Vector3, dur: float, arc := 0.0) -> Tween:
	var from := node.global_position
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(node):
			var p := from.lerp(to, t)
			p.y += sin(t * PI) * arc
			node.global_position = p, 0.0, 1.0, dur).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	return tw


func burst(pos: Vector3, color: Color, amount := 24, power := 4.0) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.6
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = power * 0.5
	p.initial_velocity_max = power
	p.gravity = Vector3(0, -6, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var m := SphereMesh.new()
	m.radius = 0.07
	m.height = 0.14
	m.radial_segments = 6
	m.rings = 3
	m.material = Sym.mat(color, 3.0)
	p.mesh = m
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


# ---- 入力 ----
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_ESCAPE: get_tree().change_scene_to_file("res://lab/hub.tscn")
			KEY_1: _want = "reach"
			KEY_2: _want = "jackpot"
			KEY_3: enter_rush(0)
			KEY_4: enter_rush(1)
			KEY_5: end_rush()
			KEY_0:
				auto = not auto
			KEY_R:
				hero_hp = hero_hp_max
				atk_pct = 100
				respawn()
				_refresh()
			KEY_SPACE, KEY_ENTER: press("start")
			KEY_J, KEY_LEFT: press("a")
			KEY_K, KEY_DOWN, KEY_UP: press("b")
			KEY_L, KEY_RIGHT: press("c")
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		press("start")
