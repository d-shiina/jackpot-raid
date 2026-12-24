class_name FateFx
extends Node
## 予告演出と運命干渉（FATE INTERVENTION）・神域干渉（DIVINE INTERVENTION）の見た目と音。結果には関与しない。
## 何をいつ出すかは、内部成立を見たうえでロジック側の演出抽選が決める（別ブランチで実装中）。
## ここは「出せと言われたものを出し、必ず元へ戻す」係。抽選がつながるまではデバッグキーと仮の条件から呼ぶ。
##
## 守ること: リールの速さ・表示位置・入力には触れない。リール窓の上に絵を重ねない。
## 終了・やり直し・戦闘終了では reset() で速さ・音・色をすべて戻す。二重に始まらないよう active で守る。

enum Cue { NONE, ODD, WEAK, STRONG, HOT, PREMIUM }
const CUE_NAMES := ["なし", "違和感", "弱", "強", "激熱", "プレミア"]

var stage: SlotStage3D
var time: TimeDirector
var equip: EquipVfx
var attack: AttackFx3D
var cue: Cue = Cue.NONE
## 運命干渉の最中か。
var active := false
var divine := false

var _vignette: Vignette
var _caption: Label
var _seq: Tween


func setup(p_stage: SlotStage3D, p_time: TimeDirector, p_equip: EquipVfx, p_attack: AttackFx3D, layer: CanvasLayer) -> void:
	stage = p_stage
	time = p_time
	equip = p_equip
	attack = p_attack
	_vignette = Vignette.new()
	layer.add_child(_vignette)
	_caption = Label.new()
	_caption.add_theme_font_size_override("font_size", 30)
	_caption.add_theme_color_override("font_color", Color(1.0, 0.90, 0.60))
	_caption.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.04))
	_caption.add_theme_constant_override("outline_size", 8)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_caption.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_caption.position.y = 150
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.visible = false
	layer.add_child(_caption)


## 予告演出を出す。次の end_cue() / reset() まで続く（違和感だけは一瞬で終わる）。
func play_cue(p_cue: Cue) -> void:
	if active or divine:
		return
	_clear_cue()
	cue = p_cue
	match p_cue:
		Cue.ODD:
			# 気付かない人もいる程度: 宝石が一瞬だけ明滅する
			stage.cabinet.flash_gems(0.35)
			cue = Cue.NONE
		Cue.WEAK:
			AudioManager.play(&"announce_normal", -2.0)
			stage.cabinet.flash_gems(0.7)
			equip.set_boost(0.35, Color(0.55, 0.95, 0.90))
		Cue.STRONG:
			AudioManager.play(&"announce_strong")
			AudioManager.duck_bgm(-16.0, 0.4)
			stage.backdrop.tint = Color(0.62, 0.66, 0.78)
			time.set_scale(TimeDirector.WORLD, 0.45, 0.5)
			equip.set_boost(0.7, Color(0.60, 0.90, 1.0))
		Cue.HOT:
			AudioManager.play(&"announce_strong")
			AudioManager.pause_bgm(0.05)
			AudioManager.start_loop(&"heartbeat", -2.0, 0.05)
			stage.backdrop.tint = Color(0.42, 0.46, 0.62)
			time.set_scale(TimeDirector.WORLD, 0.0, 0.25)
			equip.set_boost(1.0)
			_vignette.show_ring(Color(1.0, 0.80, 0.35), 0.55)
		Cue.PREMIUM:
			AudioManager.pause_bgm(0.05)
			AudioManager.play(&"announce_premium")
			stage.backdrop.tint = Color(0.95, 0.72, 0.95)
			time.set_scale(TimeDirector.WORLD, 0.0, 0.1)
			time.set_scale(TimeDirector.VFX, 0.25, 0.1)
			equip.set_boost(1.3, Color(1.0, 0.95, 0.75))
			_vignette.show_ring(Color(1.0, 0.92, 0.70), 0.7)


func end_cue() -> void:
	if active or divine:
		return
	_clear_cue()


## 運命干渉の開始: 周りの時間が止まり、鼓動だけが聞こえる。最後のリールは実時間のまま回り続ける。
func begin_intervention() -> bool:
	if active or divine:
		return false
	_clear_cue()
	active = true
	AudioManager.play(&"fate_enter")
	AudioManager.set_slow_motion(true)
	AudioManager.start_loop(&"heartbeat", 0.0, 0.05)
	AudioManager.start_loop(&"clock_tick", -4.0, 0.3)
	AudioManager.play(&"fate_metal_far", -4.0)
	stage.backdrop.tint = Color(0.36, 0.40, 0.58)
	stage.backdrop.set_lanterns(0.7)
	time.set_scale(TimeDirector.WORLD, 0.04, 0.3)
	time.set_scale(TimeDirector.VFX, 0.35, 0.3)
	equip.set_boost(1.1)
	_vignette.show_ring(Color(1.0, 0.82, 0.38), 0.65)
	_show_caption("FATE INTERVENTION")
	return true


## 運命干渉の決着。success は確定済みの結果（揃ったか）を渡すだけで、ここでは結果を変えない。
func resolve_intervention(success: bool) -> void:
	if not active:
		return
	active = false
	AudioManager.stop_loop(&"heartbeat", 0.02)
	AudioManager.stop_loop(&"clock_tick", 0.05)
	AudioManager.set_slow_motion(false, 0.15 if success else 0.3)
	_kill_seq()
	_seq = create_tween().set_ignore_time_scale(true)
	if success:
		# 短い静寂 → 一気に解放
		_seq.tween_interval(0.05 if FxSettings.skip_long_fx else 0.15)
		_seq.tween_callback(func() -> void:
			AudioManager.play(&"aim_release")
			stage.flash.flash(Color(1.0, 0.92, 0.65), FxSettings.flash_amount(0.5), 0.5)
			stage.cabinet.flash_gems(2.0)
			equip.set_boost(1.6)
			attack.play(&"gem", &"gold", 1.0)
			_restore_world(0.0))
		_seq.tween_interval(0.6)
		_seq.tween_callback(func() -> void:
			equip.set_boost(0.0)
			AudioManager.restore_bgm(0.4))
	else:
		# 失敗は短く: 魔力が散って、すぐ通常へ
		equip.set_boost(0.3)
		_restore_world(0.2)
		_seq.tween_interval(0.25)
		_seq.tween_callback(func() -> void:
			equip.set_boost(0.0)
			AudioManager.restore_bgm(0.3))


## 神域干渉（極めて希少なプレミア演出）の見た目。門は仮で、空の魔法陣で代用している。
func play_divine() -> bool:
	if active or divine:
		return false
	_clear_cue()
	divine = true
	AudioManager.pause_bgm(0.02)
	AudioManager.play(&"announce_premium")
	AudioManager.play(&"fate_metal_far")
	time.set_scale(TimeDirector.WORLD, 0.0, 0.0)
	time.set_scale(TimeDirector.VFX, 0.0, 0.0)
	stage.backdrop.tint = Color(1.0, 0.84, 0.55)
	stage.backdrop.set_circle_energy(1.6)
	equip.set_boost(1.8, Color(1.0, 0.85, 0.35))
	_vignette.show_ring(Color(1.0, 0.90, 0.55), 0.8)
	_show_caption("DIVINE INTERVENTION")
	stage.battle_camera.go(BattleCameraController.State.JACKPOT, 1.2)
	return true


## すべて元へ戻す。演出の終了・レバーオン・やり直し・戦闘終了で呼ぶ。何度呼んでもよい。
func reset() -> void:
	_kill_seq()
	var was_divine := divine
	active = false
	divine = false
	AudioManager.stop_loop(&"heartbeat", 0.02)
	AudioManager.stop_loop(&"clock_tick", 0.05)
	AudioManager.set_slow_motion(false, 0.1)
	_clear_cue()
	if was_divine:
		stage.backdrop.set_circle_energy(0.0)
	AudioManager.restore_bgm(0.3)


func describe() -> String:
	if divine:
		return "神域干渉"
	if active:
		return "運命干渉"
	return "予告：%s" % CUE_NAMES[cue]


func _clear_cue() -> void:
	cue = Cue.NONE
	_restore_world(0.15)
	equip.set_boost(0.0)
	AudioManager.stop_loop(&"heartbeat", 0.02)


func _restore_world(duration: float) -> void:
	time.set_scale(TimeDirector.WORLD, 1.0, duration)
	time.set_scale(TimeDirector.VFX, 1.0, duration)
	stage.backdrop.tint = Color.WHITE
	stage.backdrop.set_lanterns(1.0)
	_vignette.hide_ring()
	_caption.visible = false


func _show_caption(text: String) -> void:
	_caption.text = text
	_caption.visible = true


func _kill_seq() -> void:
	if _seq:
		_seq.kill()
		_seq = null


## 画面の縁だけを染める枠。中央（リール窓）は透明のままにする。
class Vignette extends Control:
	var _color := Color.WHITE
	var _amount := 0.0
	var _tween: Tween

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		material = ReelCutout.material()

	func show_ring(color: Color, amount: float) -> void:
		_color = color
		_fade(FxSettings.flash_amount(amount) if FxSettings.reduce_flashing else amount)

	func hide_ring() -> void:
		_fade(0.0)

	func _fade(to: float) -> void:
		if _tween:
			_tween.kill()
		_tween = create_tween().set_ignore_time_scale(true)
		_tween.tween_method(func(v: float) -> void:
			_amount = v
			queue_redraw(), _amount, to, 0.2)

	func _draw() -> void:
		if _amount <= 0.002:
			return
		var s := get_viewport_rect().size
		var w := s.y * 0.16
		var c0 := Color(_color.r, _color.g, _color.b, 0.55 * _amount)
		var c1 := Color(_color.r, _color.g, _color.b, 0.0)
		# 上下左右の帯（外側が濃く、内側へ消える）
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, w), Vector2(0, w)]), PackedColorArray([c0, c0, c1, c1]))
		draw_polygon(PackedVector2Array([Vector2(0, s.y), Vector2(s.x, s.y), Vector2(s.x, s.y - w), Vector2(0, s.y - w)]), PackedColorArray([c0, c0, c1, c1]))
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(0, s.y), Vector2(w, s.y), Vector2(w, 0)]), PackedColorArray([c0, c0, c1, c1]))
		draw_polygon(PackedVector2Array([Vector2(s.x, 0), Vector2(s.x, s.y), Vector2(s.x - w, s.y), Vector2(s.x - w, 0)]), PackedColorArray([c0, c0, c1, c1]))
