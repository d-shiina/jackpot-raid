class_name PowerTransfer
extends Node
## 3 回の抽選のあと、筐体に貯まった力が主人公へ渡るところの見せ方（D-082、docs/BATTLE_PHASE.md）。BattlePresenter が突入の前後に呼ぶ。見た目だけ。
##
## 流れ: 役の光が起動核へ集まる → 核が開き、光の帯が液晶の中の主人公へ伸びる → 帯を引いたまま戦場へ入る → 主人公が受け取り、武器に力が宿る。
## 長い版は、戦闘の最初のターンと、組み合わせが成立したターン。ほかのターンは短い版。

const FLASH := preload("res://shaders/battle/hit_flash.gdshader")
const FAINT := Color(0.22, 0.60, 0.56)

var p: BattlePresenter
## 長い版で見せているか。
var full := false

var _stream := PowerStream3D.new()
var _colors: Array[Color] = []
var _head_speed := 0.0
var _tail_speed := 0.0
var _blade: ShaderMaterial          # 武器に宿った光
var _kindled: Array[MeshInstance3D] = []
var _heat := 0.0
var _heat_to := 0.0
var _shade := 0.0
var _shade_to := 0.0


func setup(presenter: BattlePresenter) -> void:
	p = presenter
	p.stage.add_child(_stream)
	_stream.from = _source
	_stream.to = _goal
	_blade = ShaderMaterial.new()
	_blade.shader = FLASH


func _config() -> BattleStageConfig:
	return p.stage.BATTLE_CONFIG


## 演出そのものを省く設定か（「最短」）。
func brief_only() -> bool:
	return FxSettings.battle_tempo == FxSettings.BattleTempo.MINIMAL


## 筐体の画面での前半。終わったら、呼んだ側が液晶へ飛び込む。
func pour(plan: Dictionary, token: int) -> bool:
	_colors.clear()
	for e: Dictionary in p.stage.stock_panel.entries:
		if not (e.action as SpinAction).is_miss():
			_colors.append(BattlePresenter.FX_COLOR.get((e.action as SpinAction).lead_role(), e.color))
	full = not _colors.is_empty() and not brief_only() and (p.game.battle.turn <= 1 or not (plan.combos as Array).is_empty())
	var c := _config()
	var time := c.power_gather_time * (1.0 if full else c.power_brief)
	var k := maxf(p.director.rate * c.speed, 0.01)
	var engine := p.stage.cabinet.engine
	p.stage.stock_panel.flash(time)
	AudioManager.play(&"glow", -5.0)
	for i in p.stage.stock_panel.entries.size():
		var e: Dictionary = p.stage.stock_panel.entries[i]
		var color: Color = e.color if not (e.action as SpinAction).is_miss() else FAINT
		p.energy.launch(p.stage.panel_point(p.stage.stock_panel, p.stage.stock_panel.slot_uv(i)), core_point(), color, i * time * 0.16 / k, time * 0.62 / k, func() -> void:
			engine.core.absorb(0.7)
			engine.circuits.pulse(&"main", 1.2))
	engine.core.release_to(0.35, time / k)
	_shade_to = 0.55 if full else 0.35   # 奥の戦場を沈めて、光の帯を浮かび上がらせる
	if not await p._wait(time, token):
		return false
	return await open(_colors, c.power_pour_time * (1.0 if full else c.power_brief), token)


## 核が開き、光の帯が主人公へ伸びる。届いた瞬間に主人公が応える。
func open(colors: Array[Color], time: float, token: int) -> bool:
	_colors = colors.duplicate()
	if _colors.is_empty():
		_colors.append(FAINT)
	var k := maxf(p.director.rate * _config().speed, 0.01)
	var engine := p.stage.cabinet.engine
	engine.core.release_to(1.0, 0.16 / k)
	engine.gem_flash = maxf(engine.gem_flash, 0.8 if full else 0.4)
	AudioManager.play(&"power_release", -2.0 if full else -7.0)
	p.stage.lcd.keep_live(time / k + 0.5)
	_stream.colors = _colors
	_stream.clear()
	_head_speed = 1.0 / maxf(time * 0.62, 0.05)
	_tail_speed = 0.0
	if not await p._wait(time * 0.62, token):
		return false
	var field := p.stage.field
	var color := blend()
	var foot := p.fx.ally_foot()
	field.ally.play_battle(&"chant", 0.08)
	BattleVfx.column(field.fx_layer, foot, 0.8, 3.4, color, 0.7, 0.55)
	BattleVfx.ring(field.fx_layer, field.ally_center(), 2.6, color, 0.4)
	BattleVfx.motes(field.fx_layer, foot, 1.0, 24, color, 0.9, 2.2)
	p.stage.lcd.pulse(0.35)
	return await p._wait(time * 0.38, token)


## 液晶へ飛び込むので、沈めていた戦場を明るく戻す。
func brighten() -> void:
	_shade_to = 0.0


## 戦場に着いてからの後半。残りの帯を吸い込み、武器に力が宿る。title: 宿る瞬間に出す文字（組み合わせの名前）。
func receive(token: int, title: String = "") -> bool:
	var c := _config()
	var field := p.stage.field
	var color := blend()
	var time := c.power_receive_time * (1.0 if full else c.power_brief)
	if brief_only():
		stop()
		return true
	p.stage.cabinet.engine.core.release_to(0.0, 0.0)   # 筐体はもう映っていない。戻ったときは閉じた姿
	_stream.head = PowerStream3D.END
	_shade_to = 0.0
	_head_speed = 0.0
	_stream.tail = -1.2 if full else 0.0   # 長い版は、背中へ流れ込むところをしばらく見せる
	_tail_speed = (PowerStream3D.END - _stream.tail) / maxf(time * 0.60, 0.05)
	if full:
		p.director.shot(&"BESTOW", 0.30)
		UltimateFx.sigil(field.fx_layer, p.fx.ally_foot() + Vector3(0, 0.05, 0), 1.7, color, time + 0.5)
		BattleVfx.glow(field.fx_layer, field.ally_center(), 2.4, color, time * 0.75, 0.6)
		BattleVfx.gather(field.fx_layer, field.ally_center(), 2.2, 70, color, minf(time * 0.6, 0.6))
		field.ally.play_battle(&"chant", 0.10)
	if not await p._wait(time * 0.55, token):
		return false
	# 宿る
	AudioManager.play(&"power_receive", -1.0 if full else -6.0)
	kindle(color)
	var at := field.ally_center()
	BattleVfx.star(field.fx_layer, p.fx.weapon_tip(), 2.6 if full else 1.6, color, 0.32)
	BattleVfx.ring(field.fx_layer, at, 4.4 if full else 2.6, color, 0.42)
	BattleVfx.light(field.fx_layer, at + Vector3(0, 0.5, 0.8), color, 3.0 if full else 1.6, 6.0, 0.5)
	if full:
		BattleRing3D.shockwave(field.fx_layer, p.fx.ally_foot(), 3.6, color, 0.55)
		BattleVfx.dust(field.fx_layer, p.fx.ally_foot(), 1.6, 14)
		for i in _colors.size():
			BattleVfx.column(field.fx_layer, p.fx.ally_foot(), 0.55 + 0.22 * i, 4.2 - 0.7 * i, _colors[i], 0.75, 0.32, 0.05 * i)
		p.stage.camera.shake(0.25, 0.25)
		p._show_title(title, 0.7)
	if not await p._wait(time * 0.45, token):
		return false
	field.ally.play_stance()
	return true


## 宿る力の色。混ぜると濁るので、いちばん新しい役の色にする（ほかの色は帯と気の柱に残る）。
func blend() -> Color:
	return FAINT if _colors.is_empty() else _colors[-1]


## 武器に光を宿す。攻撃が終わる（calm）まで残る。
func kindle(color: Color) -> void:
	_drop()
	_blade.set_shader_parameter("tint", BattleVfx._v(color))
	_heat = 1.6
	_heat_to = 0.75
	for mi: MeshInstance3D in p.stage.field.weapon.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = _blade
		_kindled.append(mi)


## 力を使い切った。
func calm() -> void:
	_heat_to = 0.0


## 途中の演出を捨てる（やり直し・次の戦闘・筐体へ戻るとき）。
func stop() -> void:
	_stream.clear()
	_head_speed = 0.0
	_tail_speed = 0.0
	if _shade > 0.0:
		p.stage.lcd.hush = 0.0
	_shade = 0.0
	_shade_to = 0.0
	p.stage.cabinet.engine.core.release_to(0.0, 0.0)


func reset() -> void:
	stop()
	_drop()


func _drop() -> void:
	for mi in _kindled:
		if is_instance_valid(mi):
			mi.material_overlay = null
	_kindled.clear()
	_heat = 0.0
	_heat_to = 0.0


## 核の結晶の少し上（光の出口）。
func core_point() -> Vector3:
	return p.stage.cabinet.engine.core.release_point()


## 帯の出どころ。筐体は画面の手前にあるので、戦場に入ったあとは手前の下から続けて流れ込む。
func _source() -> Vector3:
	return _below_screen() if p.director.in_field() else core_point()


func _goal() -> Vector3:
	return p.stage.field.ally_center() if p.director.in_field() else _ally_in_lcd()


## 液晶に映っている主人公の体の位置を、核と同じ奥行きの点にして返す。
func _ally_in_lcd() -> Vector3:
	var cam := p.stage.camera
	var depth := maxf(-(cam.global_transform.affine_inverse() * core_point()).z, 1.0)
	return cam.project_position(p.stage.lcd.project(p.stage.field.ally_center()), depth)


func _below_screen() -> Vector3:
	var cam := p.stage.camera
	return cam.project_position(cam.get_viewport().get_visible_rect().size * Vector2(0.42, 1.12), 2.4)


func _process(delta: float) -> void:
	if p == null:
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	if _shade != _shade_to:
		_shade = move_toward(_shade, _shade_to, real * p.director.rate * _config().speed * 2.2)
		p.stage.lcd.hush = _shade
	if _stream.head > 0.0 or _head_speed > 0.0:
		var dt := real * p.director.rate * _config().speed
		_stream.head = minf(_stream.head + _head_speed * dt, PowerStream3D.END)
		_stream.tail += _tail_speed * dt
		if p.director.in_field():
			_stream.leave = Vector2(0.10, 0.02)
			_stream.enter = Vector2(-0.05, 0.05)
		else:   # 主人公の頭の上へ噴き上がり、弧を描いて降りる
			_stream.leave = Vector2(0.06, 0.34)
			_stream.enter = Vector2(-0.16, 0.30)
		_stream.step(dt)
		if _stream.tail >= PowerStream3D.END:
			_stream.clear()
			_head_speed = 0.0
			_tail_speed = 0.0
	if not _kindled.is_empty():
		_heat = move_toward(_heat, _heat_to, real * 2.4)
		_blade.set_shader_parameter("amount", _heat)
		if _heat <= 0.0:
			_drop()
