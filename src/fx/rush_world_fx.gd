class_name RushWorldFx
extends Node3D
## RUSH 中の世界の変化（見た目だけ。結果には一切関与しない）。
## 筐体の覚醒（亀裂の光・黄金の水晶・蝶の羽）、黄金の夕焼け、浮遊する石片と粒、敵を縛る魔法陣、
## 突入・継続・SECOND WIND の演出をまとめて持つ。RushFx が状態（段階）と出来事を渡す。
## すべて 3D 空間の物として置く（画面に色の板を重ねる方法は使わない）。リールの絵柄の前には何も出さない。

const AWAKEN := preload("res://shaders/rush_awaken.gdshader")
const WING := preload("res://shaders/rush_wing.gdshader")
const RING := preload("res://shaders/rush_ring.gdshader")
const GEM := preload("res://shaders/rush_gem.gdshader")
const SKY := preload("res://shaders/rush_sky.gdshader")
const BOLT := preload("res://shaders/rush_bolt.gdshader")
const FAR_TEX := "res://assets/art/backgrounds/ruins_hall_far.png"
## RUSH 専用の背景画像。置けばそのまま使う（無ければ通常の遠景を夕焼けの色へ置き換えて描く）。
const RUSH_FAR_TEX := "res://assets/art/backgrounds/rush_far.png"

const GOLD := Color(1.0, 0.74, 0.25)
const PALE := Color(1.0, 0.96, 0.80)
const STAGE_NAMES: PackedStringArray = ["通常", "STAGE 1 黄金の覚醒", "STAGE 2 装甲解放", "STAGE 3 黄金の羽化", "STAGE 4 神域接近", "STAGE 5 因果超越"]

## 段階が上がる連チャン数（STAGE 1〜5 の下限）。見た目だけの区切りで、上位 RUSH への抽選とは無関係。
@export var stage_chains: PackedInt32Array = PackedInt32Array([0, 4, 7, 10, 20])
## 蝶の紋章の位置（ワールド）。羽の付け根と、亀裂の光が広がる中心。
@export var emblem_position: Vector3 = Vector3(0.0, 2.22, 1.02)
@export var entry_time: float = 1.6
@export var wing_span: float = 3.2

var stage: SlotStage3D
var equip: EquipVfx
var time_director: TimeDirector

## いまの段階（0 は RUSH でない）。
var current_stage: int = 0

# 各要素の出具合（0〜1）。段階に合わせて動かし、_process でまとめて反映する。
var _gold := 0.0       # 亀裂の光・水晶・粒・夕焼け・拘束リング
var _armor := 0.0      # 浮遊する石片・追加の魔法陣
var _wing := 0.0       # 蝶の羽
var _god := 0.0        # 天体・白金の光
var _beyond := 0.0     # 彩度の低下
var _spread := 9.0     # 亀裂の光が届いている距離
var _wing_dissolve := 0.0
var _emblem := 0.0     # 紋章の光（脈動の強さ）
var _ember := 0.0      # SECOND WIND 中、1 つだけ残る水晶
var _flap := 0.0       # 一時的な強い羽ばたき
var _env := 1.0        # 空と光の変化の出具合（突入では「解決」の拍まで 0 に保つ）
var _dim := 0.0        # 溜めの間の周囲の暗さ（負の値は一瞬の明るさ）
var _punch := 0.0      # 解放の瞬間の彩度の押し上げ
var _dim_used := false
var _time := 0.0
var _world_scale := 1.0

var _awaken_mat: ShaderMaterial
var _gem_mats: Array[ShaderMaterial] = []
var _sky_mat: ShaderMaterial
var _sky_quad: MeshInstance3D
var _wing_pivots: Array[Node3D] = []
var _wing_mats: Array[ShaderMaterial] = []
var _rings: Array[MeshInstance3D] = []
var _ring_mats: Array[ShaderMaterial] = []
var _sky_ring: MeshInstance3D
var _sky_ring_mat: ShaderMaterial
var _floor_ring: MeshInstance3D
var _floor_ring_mat: ShaderMaterial
var _wave: MeshInstance3D
var _wave_mat: ShaderMaterial
var _bolt: MeshInstance3D
var _bolt_mat: ShaderMaterial
var _emblem_glow: MeshInstance3D
var _emblem_mat: StandardMaterial3D
var _shards: Array[MeshInstance3D] = []
var _shard_seed: PackedFloat32Array = PackedFloat32Array()
var _motes: GPUParticles3D
var _wing_dust: GPUParticles3D
var _lever_mist: GPUParticles3D
var _gather: GPUParticles3D
var _burst: GPUParticles3D
var _gold_light: OmniLight3D
var _title: Node3D
var _title_labels: Array[Label3D] = []
var _seq: Tween
var _mix: Tween
var _fx: Tween
var _base: Dictionary = {}
var _button_was: Array[bool] = [false, false, false]


func setup(p_stage: SlotStage3D, p_equip: EquipVfx, p_time: TimeDirector) -> void:
	stage = p_stage
	equip = p_equip
	time_director = p_time
	var env := stage.environment
	_base = {
		"ambient": env.ambient_light_color, "ambient_energy": env.ambient_light_energy, "bg": env.background_color,
		"key": stage.key_light.light_color, "key_rot": stage.key_light.rotation_degrees,
		"fill": stage.sky_fill.light_color, "fill_energy": stage.sky_fill.light_energy,
	}
	_build_awaken()
	_build_sky()
	_build_wings()
	_build_rings()
	_build_shards()
	_build_particles()
	_build_charge_particles()
	_build_title()
	_gold_light = OmniLight3D.new()
	_gold_light.position = Vector3(0.0, 1.1, 2.2)
	_gold_light.omni_range = 7.0
	_gold_light.light_color = GOLD
	_gold_light.light_energy = 0.0
	_gold_light.shadow_enabled = false
	add_child(_gold_light)
	FxSettings.changed.connect(_apply_quality)
	_apply_quality()
	_apply()


## 演出用の時間の倍率（TimeDirector の WORLD に登録する）。
var time_scale: float = 1.0:
	set(v):
		time_scale = v
		_world_scale = v


## 連チャン数から段階を決める（1〜5）。
func stage_for_chain(chain: int) -> int:
	var s := 1
	for i in stage_chains.size():
		if chain >= stage_chains[i]:
			s = i + 1
	return s


func stage_name() -> String:
	return STAGE_NAMES[clampi(current_stage, 0, STAGE_NAMES.size() - 1)]


## 段階を切り替える（0 で通常へ戻す）。time 秒かけて移る。
func set_stage(p_stage: int, time: float = 0.8) -> void:
	p_stage = clampi(p_stage, 0, 5)
	current_stage = p_stage
	_kill(_mix)
	if time <= 0.0:
		_gold = 1.0 if p_stage >= 1 else 0.0
		_armor = 1.0 if p_stage >= 2 else 0.0
		_wing = 1.0 if p_stage >= 3 else 0.0
		_god = 1.0 if p_stage >= 4 else 0.0
		_beyond = 1.0 if p_stage >= 5 else 0.0
		_emblem = 1.0 if p_stage >= 1 else 0.0
		_wing_dissolve = 0.0
		_ember = 0.0
		_spread = 9.0
		_env = 1.0
		_dim = 0.0
		_apply()
		return
	_mix = create_tween().set_parallel(true).set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE)
	_mix.tween_property(self, "_gold", 1.0 if p_stage >= 1 else 0.0, time)
	_mix.tween_property(self, "_emblem", 1.0 if p_stage >= 1 else 0.0, time)
	_mix.tween_property(self, "_armor", 1.0 if p_stage >= 2 else 0.0, time)
	_mix.tween_property(self, "_wing", 1.0 if p_stage >= 3 else 0.0, time * 1.4)
	_mix.tween_property(self, "_god", 1.0 if p_stage >= 4 else 0.0, time * 1.6)
	_mix.tween_property(self, "_beyond", 1.0 if p_stage >= 5 else 0.0, time * 1.6)
	_mix.tween_property(self, "_wing_dissolve", 0.0, time)
	_mix.tween_property(self, "_ember", 0.0, time)
	_mix.tween_property(self, "_spread", 9.0, time)
	_mix.tween_property(self, "_env", 1.0, time)
	_mix.tween_property(self, "_dim", 0.0, time)


## 突入演出（約 1.6 秒）。第三停止の直後に呼ぶ。終わると p_stage の状態になっている。かかる秒数を返す。
## 「溜め → 無音 → 予想外の衝撃 → 解決」の 4 拍で、突入音（rush_enter）の合図（0.15 / 0.40 / 0.75 / 1.00 / 1.18 / 1.50 秒）に合わせる。
## 溜めの間は周囲を暗くして光を紋章へ集め、空の色は変えない。解決の拍で初めて世界が黄金に変わる（期待を引っぱってから報いる）。
func play_entry(p_stage: int = 1, title: String = "JACKPOT RUSH", sound: StringName = &"rush_enter") -> float:
	_kill(_seq)
	_kill(_mix)
	current_stage = p_stage
	_gold = 0.0
	_armor = 0.0
	_wing = 0.0
	_god = 0.0
	_beyond = 0.0
	_emblem = 0.0
	_spread = 0.0
	_ember = 0.0
	_wing_dissolve = 0.0
	_env = 0.0
	_dim = 0.0
	_punch = 0.0
	var quick := 0.5 if FxSettings.skip_long_fx else 1.0
	_seq = create_tween().set_ignore_time_scale(true)
	# 0.00 溜めの始まり: 突入音（BGM は自動で下がる）。周囲の時間が止まり、暗くなり、光の粒が紋章へ吸い込まれる
	_seq.tween_callback(func() -> void:
		AudioManager.play(sound)
		time_director.set_scale(TimeDirector.WORLD, 0.0, 0.05)
		_tw("_dim", 1.0, 0.7 * quick)
		_gather.restart()
		_gather.emitting = true)
	_seq.tween_interval(0.15 * quick)
	# 0.15 蝶の紋章が光り、低い振動。リールの内側に光が集まる
	_seq.tween_callback(func() -> void:
		stage.camera.shake(0.18, 0.5)
		_tw("_emblem", 1.6, 0.25)
		var inner := create_tween().set_ignore_time_scale(true)
		inner.tween_property(stage.cabinet.interior_light, "light_energy", stage.cabinet.interior_light.light_energy + 1.2, 0.25)
		inner.tween_property(stage.cabinet.interior_light, "light_energy", stage.cabinet.interior_light.light_energy, 0.6))
	_seq.tween_interval(0.25 * quick)
	# 0.40 亀裂から光が漏れ、紋章から左右へ伝わる。ボタンとレバーが黄金に（空はまだ変えない）
	_seq.tween_callback(func() -> void:
		_tw("_gold", 1.0, 0.35)
		_tw("_spread", 5.0, 0.45))
	_seq.tween_interval(0.40 * quick)
	# 0.80 無音: 粒が止まり、紋章の光だけが強く絞られる。何も動かさない 0.2 秒
	_seq.tween_callback(func() -> void:
		_gather.emitting = false
		_tw("_emblem", 2.6, 0.12))
	_seq.tween_interval(0.20 * quick)
	# 1.00 予想外の衝撃: 黄金ではなく青白い衝撃波。暗さが一気に明るさへ反転し、題字が起き上がる
	_seq.tween_callback(func() -> void:
		stage.camera.shake(0.45, 0.3)
		_shockwave(0.9, Color(0.70, 1.0, 0.95))
		_dim = -FxSettings.flash_amount(0.7)
		_show_title(title, 1.3))
	_seq.tween_interval(0.18 * quick)
	# 1.18 解決: 黄金の大きな衝撃波とともに空が夕焼けへ変わり、粒が外へ弾ける。彩度を一瞬押し上げる
	_seq.tween_callback(func() -> void:
		stage.camera.shake(0.3, 0.4)
		_shockwave(1.25)
		_burst.restart()
		_burst.emitting = true
		_tw("_env", 1.0, 0.25)
		_tw("_dim", 0.0, 0.35)
		_punch = FxSettings.flash_amount(1.0)
		_tw("_punch", 0.0, 0.9)
		_tw("_spread", 9.0, 0.3)
		_tw("_emblem", 1.0, 0.5)
		if p_stage >= 2:
			_tw("_armor", 1.0, 0.5)
		if p_stage >= 3:
			_tw("_wing", 1.0, 0.8)
		if p_stage >= 4:
			_tw("_god", 1.0, 1.0)
		if p_stage >= 5:
			_tw("_beyond", 1.0, 1.0))
	_seq.tween_interval(0.32 * quick)
	# 1.50 BGM が戻り、時間が動き出す。操作できる
	_seq.tween_callback(func() -> void:
		AudioManager.set_bgm({&"heavens_gate": &"bgm_heavens", &"gods_domain": &"bgm_gods"}.get(sound, &"bgm_rush"), 0.3)
		time_director.set_scale(TimeDirector.WORLD, 1.0, 0.2))
	return 1.5 * quick + 0.1


## 継続の演出（0.3〜0.6 秒）。毎回違う型を選ぶ。節目（段階が上がった・5 連ごと）は豪華にする。かかる秒数を返す。
## pattern を指定すると、その型を出す（デバッグ用。0 水晶 / 1 羽ばたき / 2 雷 / 3 無音からの再始動）。
func play_continue(chain: int, milestone: bool, pattern: int = -1) -> float:
	_kill(_fx)
	# 継続音は連チャン数で音色と音程が変わる（上限あり）
	AudioManager.play_rush_continue(chain)
	if milestone:
		# 一瞬だけ暗く溜めてから、衝撃波・雷・題字を同時に放つ
		_dim = 0.8
		_fx = create_tween().set_ignore_time_scale(true)
		_fx.tween_interval(0.12)
		_fx.tween_callback(func() -> void:
			_dim = -FxSettings.flash_amount(0.5)
			_tw("_dim", 0.0, 0.3)
			_punch = FxSettings.flash_amount(0.7)
			_tw("_punch", 0.0, 0.7)
			stage.camera.shake(0.25, 0.3)
			_shockwave(0.8)
			_strike()
			_burst.restart()
			_burst.emitting = true
			_show_title("%d 連" % chain, 0.9)
			_flap_now(1.0))
		return 1.1
	if pattern < 0:
		pattern = FxSettings.rng.randi_range(0, 3)
	match pattern:
		0:
			# 水晶が弾ける
			for i in 3:
				SparkBurst3D.spawn(stage.fx_layer, stage.cabinet.button_world_position(i) + Vector3(0.0, 0.15, 0.0), 0.7, 0.5, PALE)
			for m in _gem_mats:
				m.set_shader_parameter("energy", 3.0)
			_fx = create_tween().set_ignore_time_scale(true)
			_fx.tween_method(func(v: float) -> void:
				for m in _gem_mats:
					m.set_shader_parameter("energy", v), 3.0, 1.0, 0.4)
			return 0.35
		1:
			# 蝶の紋章が羽ばたく
			_flap_now(1.0)
			_emblem = 2.2
			_tw("_emblem", 1.0, 0.45)
			return 0.4
		2:
			# 黄金の雷が落ちる
			_strike()
			return 0.35
		_:
			# ふっと音が消えて、再び動き出す
			AudioManager.pause_bgm(0.03)
			var from := _gold
			_gold = 0.25
			_fx = create_tween().set_ignore_time_scale(true)
			_fx.tween_interval(0.22)
			_fx.tween_callback(func() -> void:
				AudioManager.restore_bgm(0.1)
				_shockwave(0.5))
			_fx.tween_property(self, "_gold", from if from > 0.5 else 1.0, 0.15)
			return 0.5


## SECOND WIND: 黄金の魔力が消え、羽が崩れ、石へ戻る。水晶が 1 つだけ灯り直す。
func play_fade() -> float:
	_kill(_seq)
	_kill(_mix)
	AudioManager.pause_bgm(0.3)
	AudioManager.play(&"second_wind_fall")
	_mix = create_tween().set_parallel(true).set_ignore_time_scale(true)
	_mix.tween_property(self, "_wing_dissolve", 1.0, 0.7)
	_mix.tween_property(self, "_gold", 0.0, 0.9)
	_mix.tween_property(self, "_armor", 0.0, 0.9)
	_mix.tween_property(self, "_god", 0.0, 0.9)
	_mix.tween_property(self, "_beyond", 0.0, 0.9)
	_mix.tween_property(self, "_emblem", 0.0, 0.6)
	_mix.chain().tween_callback(func() -> void:
		_wing = 0.0
		AudioManager.start_loop(&"heartbeat", -2.0, 0.1)
		AudioManager.play(&"count", 0.0))
	_mix.tween_property(self, "_ember", 1.0, 0.3)
	return 1.3


## SECOND WIND からの復帰: 黄金の魔力が一気に戻る。終了前の段階（p_stage）へ復元する。
func play_revive(p_stage: int) -> float:
	AudioManager.stop_loop(&"heartbeat", 0.05)
	AudioManager.restore_bgm(0.3)
	AudioManager.play(&"second_wind_return")
	stage.camera.shake(0.4, 0.4)
	_shockwave(1.0)
	_strike()
	_burst.restart()
	_burst.emitting = true
	_punch = FxSettings.flash_amount(1.0)
	_tw("_punch", 0.0, 0.9)
	_wing_dissolve = 0.0
	_spread = 0.0
	set_stage(p_stage, 0.35)
	return 0.8


## RUSH が終わった: 通常の世界へ戻す。
func end(time: float = 1.2) -> void:
	_kill(_seq)
	AudioManager.stop_loop(&"heartbeat", 0.1)
	AudioManager.set_bgm(&"bgm_battle", 1.2)
	time_director.set_scale(TimeDirector.WORLD, 1.0, 0.2)
	set_stage(0, time)


func reset() -> void:
	_kill(_seq)
	_kill(_fx)
	AudioManager.stop_loop(&"heartbeat", 0.05)
	_title.visible = false
	_punch = 0.0
	set_stage(0, 0.0)


## レバーを引いた: 題字を片付ける（世界の状態は残る）。
func on_lever() -> void:
	_title.visible = false


func _process(delta: float) -> void:
	_time += delta
	if _gold <= 0.001 and _ember <= 0.001 and _emblem <= 0.001 and _beyond <= 0.001 and not _sky_quad.visible and not _dim_used:
		return
	_apply()
	var t := _time
	var wt := _time * maxf(_world_scale, 0.0)
	# 羽: ゆっくり羽ばたく
	_flap = move_toward(_flap, 0.0, delta * 2.2)
	var beat := sin(t * 1.5) * 0.10 + sin(t * 9.0) * 0.5 * _flap
	for i in _wing_pivots.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		var hind := i >= 2
		var swing := 0.05 + beat * (0.7 if hind else 1.0)
		_wing_pivots[i].rotation.y = PI + swing if side < 0.0 else -swing
	# リング: 敵のまわりを回る
	for i in _rings.size():
		_ring_mats[i].set_shader_parameter("spin", wt * (0.5 if i % 2 == 0 else -0.35))
	_sky_ring_mat.set_shader_parameter("spin", wt * 0.08)
	_floor_ring_mat.set_shader_parameter("spin", -wt * 0.15)
	# 石片: ゆっくり上下し、回る
	for i in _shards.size():
		var s := _shards[i]
		if not s.visible:
			continue
		var k := _shard_seed[i]
		s.position.y = s.get_meta("base_y") + 0.18 * sin(wt * (0.5 + k * 0.4) + k * 20.0) + (1.0 - s.get_meta("rise", 1.0)) * -2.0
		s.rotation += Vector3(0.2 + k * 0.3, 0.35, 0.1 + k * 0.2) * delta * _world_scale
	# ボタンを押した瞬間の小さな衝撃波
	for i in 3:
		var down: bool = stage.cabinet._button_press[i] > 0.5
		if down and not _button_was[i] and _gold > 0.5:
			SparkBurst3D.spawn(stage.fx_layer, stage.cabinet.button_world_position(i) + Vector3(0.0, 0.12, 0.0), 0.35, 0.3, PALE)
		_button_was[i] = down


## いまの出具合を、マテリアル・光・環境へ反映する。
func _apply() -> void:
	var g := _gold
	var pulse := 0.5 + 0.5 * sin(_time * 3.2)
	# 筐体の亀裂の光（白飛びしない強さに抑え、段階で少しずつ強める）
	var power := 0.62 + 0.14 * _armor + 0.10 * _wing + 0.14 * _beyond
	_awaken_mat.set_shader_parameter("amount", g * power)
	_awaken_mat.set_shader_parameter("spread", _spread)
	_awaken_mat.set_shader_parameter("flow", 0.6 + 0.5 * _armor)
	var c := GOLD.lerp(Color(1.0, 0.93, 0.78), 0.55 * _god)
	_awaken_mat.set_shader_parameter("color", Vector3(c.r, c.g, c.b))
	# 水晶（ボタンとレバー）
	for i in _gem_mats.size():
		var a := g
		if i == 1:
			a = maxf(a, _ember)
		_gem_mats[i].set_shader_parameter("amount", a)
	# 紋章の脈動
	var e := _emblem * (0.55 + 0.45 * pulse)
	_emblem_mat.albedo_color = Color(1.0 * e, 0.78 * e, 0.32 * e)
	_emblem_glow.visible = e > 0.01
	# 羽
	for i in _wing_mats.size():
		_wing_mats[i].set_shader_parameter("open", _wing)
		_wing_mats[i].set_shader_parameter("dissolve", _wing_dissolve)
		_wing_mats[i].set_shader_parameter("amount", 0.80 + 0.2 * _god)
		_wing_pivots[i].visible = _wing > 0.01 and _wing_dissolve < 0.99
	_wing_dust.emitting = _wing > 0.6 and _wing_dissolve < 0.3
	# 空・光・環境
	var ge := g * _env
	_sky_quad.visible = ge > 0.005
	_sky_mat.set_shader_parameter("amount", ge)
	_sky_mat.set_shader_parameter("celestial", _god)
	_sky_mat.set_shader_parameter("platinum", _god)
	_sky_mat.set_shader_parameter("time_scale", _world_scale)
	var env := stage.environment
	env.ambient_light_color = (_base.ambient as Color).lerp(Color(0.86, 0.66, 0.72), ge)
	env.ambient_light_energy = lerpf(_base.ambient_energy, 0.52, ge)
	env.background_color = (_base.bg as Color).lerp(Color(0.42, 0.24, 0.50), ge)
	stage.key_light.light_color = (_base.key as Color).lerp(Color(1.0, 0.72, 0.42), ge)
	stage.key_light.rotation_degrees = (_base.key_rot as Vector3).lerp(Vector3(-22.0, 18.0, 0.0), ge)
	stage.sky_fill.light_color = (_base.fill as Color).lerp(Color(0.78, 0.52, 0.92), ge)
	stage.sky_fill.light_energy = lerpf(_base.fill_energy, 0.42, ge)
	stage.backdrop.tint = Color.WHITE.lerp(Color(0.92, 0.66, 0.58), ge)
	_gold_light.light_energy = g * (0.9 + 0.25 * pulse) + _ember * 0.25
	# 彩度の低下（STAGE 5）。黄金の光は加算なので相対的に強く残る
	# 溜めの間は周囲を暗く・色を薄くし、解放の瞬間に明るさと彩度を押し上げる（溜めと解放の落差を作る）
	var dim := clampf(_dim, -1.0, 1.0)
	if absf(dim) > 0.001 or _dim_used:
		stage.backdrop.set_lanterns(1.0 - 0.6 * dim if dim >= 0.0 else 1.0 - 0.8 * dim)
		_dim_used = absf(dim) > 0.001
	env.adjustment_enabled = _beyond > 0.01 or absf(dim) > 0.01 or _punch > 0.01
	env.adjustment_saturation = lerpf(1.0, 0.45, _beyond) * (1.0 - 0.35 * maxf(dim, 0.0)) + 0.35 * _punch
	env.adjustment_brightness = 1.0 + 0.10 * _punch
	env.adjustment_contrast = lerpf(1.0, 1.08, _beyond)
	# 敵の拘束リング・空と床の魔法陣
	for i in _rings.size():
		var on := g if i < 2 else g * _armor
		_ring_mats[i].set_shader_parameter("amount", on * 0.9)
		_rings[i].visible = on > 0.01
		_rings[i].scale = Vector3.ONE * lerpf(0.4, 1.0, ease(on, 0.4))
	_sky_ring_mat.set_shader_parameter("amount", g * 0.55)
	_sky_ring.visible = g > 0.01
	_sky_ring.scale = Vector3.ONE * lerpf(0.5, 1.0, ease(g, 0.4))
	_floor_ring_mat.set_shader_parameter("amount", g * (0.35 + 0.35 * _armor))
	_floor_ring.visible = g > 0.01
	# 粒・石片
	_motes.emitting = g > 0.3
	_lever_mist.emitting = g > 0.5
	var count := _shard_count()
	for i in _shards.size():
		var rise := g if i < 4 else g * _armor
		_shards[i].visible = i < count and rise > 0.02
		_shards[i].set_meta("rise", rise)


func _shard_count() -> int:
	return [6, 12, 20][FxSettings.vfx_quality]


func _apply_quality() -> void:
	var q := FxSettings.vfx_quality
	if _awaken_mat:
		_awaken_mat.set_shader_parameter("detail", 0.0 if q == 0 else 1.0)
	for m in _wing_mats:
		m.set_shader_parameter("veins", [0.5, 0.85, 1.0][q])
	if _motes:
		_motes.amount_ratio = [0.3, 0.65, 1.0][q]
		_wing_dust.amount_ratio = [0.3, 0.65, 1.0][q]


func _tw(prop: String, to: float, time: float) -> void:
	create_tween().set_ignore_time_scale(true).tween_property(self, prop, to, time).set_trans(Tween.TRANS_SINE)


func _kill(t: Tween) -> void:
	if t:
		t.kill()


func _flap_now(amount: float) -> void:
	_flap = amount


## 床を広がる黄金の衝撃波。
func _shockwave(power: float, color: Color = PALE) -> void:
	_wave.visible = true
	_wave_mat.set_shader_parameter("color", _vec(color))
	_wave.scale = Vector3.ONE * 0.2
	_wave_mat.set_shader_parameter("amount", 1.4 * power)
	var t := create_tween().set_parallel(true).set_ignore_time_scale(true)
	t.tween_property(_wave, "scale", Vector3.ONE * 9.0 * power, 0.55).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_method(func(v: float) -> void: _wave_mat.set_shader_parameter("amount", v), 1.4 * power, 0.0, 0.55)
	t.chain().tween_callback(func() -> void: _wave.visible = false)


## 黄金の雷を筐体の屋根へ落とす。
func _strike() -> void:
	_bolt.visible = true
	_bolt.position.x = FxSettings.rng.randf_range(-0.9, 0.9)
	_bolt_mat.set_shader_parameter("seed", FxSettings.rng.randf() * 50.0)
	_bolt_mat.set_shader_parameter("amount", 1.6)
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_interval(0.07)
	t.tween_callback(func() -> void: _bolt_mat.set_shader_parameter("seed", FxSettings.rng.randf() * 50.0))
	t.tween_method(func(v: float) -> void: _bolt_mat.set_shader_parameter("amount", v), 1.6, 0.0, 0.22)
	t.tween_callback(func() -> void: _bolt.visible = false)


## 立体の題字（筐体の上の空間に置く。奥行きのある文字が手前へ起き上がる）。
func _show_title(text: String, hold: float) -> void:
	for l in _title_labels:
		l.text = text
	_title.visible = true
	_title.scale = Vector3.ONE * 0.2
	_title.rotation.x = -1.3
	_title.position = Vector3(0.0, 2.30, 1.3)
	for l in _title_labels:
		l.modulate.a = 1.0
		l.outline_modulate.a = 1.0
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_property(_title, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_title, "rotation:x", 0.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_title, "rotation:y", 0.12, hold * 0.5).set_trans(Tween.TRANS_SINE)
	t.tween_property(_title, "rotation:y", -0.06, hold * 0.5).set_trans(Tween.TRANS_SINE)
	t.tween_property(_title, "position:y", 2.9, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_method(func(a: float) -> void:
		for l in _title_labels:
			l.modulate.a = a
			l.outline_modulate.a = a, 1.0, 0.0, 0.25)
	t.tween_callback(func() -> void: _title.visible = false)


func _vec(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


func _build_awaken() -> void:
	_awaken_mat = ShaderMaterial.new()
	_awaken_mat.shader = AWAKEN
	_awaken_mat.set_shader_parameter("origin", emblem_position)
	equip.set_extra_pass(_awaken_mat)
	# ボタンの水晶とレバーの玉は、黄金の膜を重ねる（部品ごとに別のマテリアル）
	var cab := stage.cabinet
	for key: String in ["Button_Cap_0", "Button_Cap_1", "Button_Cap_2", "Lever_Knob"]:
		if not cab.parts.has(key):
			continue
		var m := ShaderMaterial.new()
		m.shader = GEM
		(cab.parts[key] as MeshInstance3D).material_overlay = m
		_gem_mats.append(m)
	# 蝶の紋章の光（紋章の前に置く、ふちの柔らかい光の板）
	_emblem_glow = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5, 0.9)
	_emblem_glow.mesh = quad
	_emblem_glow.position = emblem_position + Vector3(0.0, 0.0, 0.06)
	_emblem_mat = StandardMaterial3D.new()
	_emblem_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_emblem_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_emblem_mat.albedo_texture = _soft_dot()
	_emblem_mat.albedo_color = Color.BLACK
	_emblem_mat.no_depth_test = false
	_emblem_glow.material_override = _emblem_mat
	_emblem_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_emblem_glow)


func _build_sky() -> void:
	_sky_quad = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(288.0, 162.0)
	_sky_quad.mesh = quad
	_sky_quad.position = Vector3(0.0, 9.0, -43.6)
	_sky_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY
	if ResourceLoader.exists(RUSH_FAR_TEX):
		_sky_mat.set_shader_parameter("tex", load(RUSH_FAR_TEX))
		_sky_mat.set_shader_parameter("grade", 0.0)
	elif ResourceLoader.exists(FAR_TEX):
		_sky_mat.set_shader_parameter("tex", load(FAR_TEX))
	_sky_quad.material_override = _sky_mat
	_sky_quad.visible = false
	add_child(_sky_quad)


func _build_wings() -> void:
	# 前羽 2 枚（長い）と後ろ羽 2 枚（丸い）。付け根は蝶の紋章。筐体の子にして 3D 座標に付ける。
	var root := Node3D.new()
	root.name = "RushWings"
	add_child(root)
	root.position = Vector3(0.0, emblem_position.y + 0.36, 0.75)
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var hind := i >= 2
		var pivot := Node3D.new()
		# 左の羽は縦軸で半回転させて反対へ伸ばす（拡大率を負にしない）
		pivot.rotation = Vector3(0.0, PI if side < 0.0 else 0.0, -0.14 if hind else 0.10)
		root.add_child(pivot)
		var mi := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(wing_span * (0.62 if hind else 1.0), wing_span * (0.30 if hind else 0.34))
		quad.center_offset = Vector3(quad.size.x * 0.5, 0.0, 0.0)
		mi.mesh = quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = WING
		m.set_shader_parameter("lower", 1.0 if hind else 0.0)
		m.set_shader_parameter("open", 0.0)
		mi.material_override = m
		pivot.add_child(mi)
		pivot.visible = false
		_wing_pivots.append(pivot)
		_wing_mats.append(m)


func _ring(size: float, params: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = RING
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	mi.material_override = m
	mi.visible = false
	add_child(mi)
	return mi


func _build_rings() -> void:
	# 敵を縛る輪（傾けた 2 本。STAGE 2 でもう 1 本）
	var center := stage.boss_position + Vector3(0.0, 2.1, 0.2)
	var tilts := [Vector3(-1.25, 0.0, 0.30), Vector3(-1.25, 0.0, -0.30), Vector3(-1.52, 0.0, 0.0)]
	var sizes := [6.4, 6.4, 7.6]
	for i in 3:
		var r := _ring(sizes[i], {"radius": 0.90, "width": 0.11, "glyph_count": 44.0})
		r.position = center + Vector3(0.0, 0.25 if i == 2 else 0.0, 0.0)
		r.rotation = tilts[i]
		_rings.append(r)
		_ring_mats.append(r.material_override)
	# 空の巨大な魔法陣（敵の後ろに立つ）
	_sky_ring = _ring(15.0, {"radius": 0.86, "width": 0.09, "glyph_count": 60.0, "inner": 1.0})
	_sky_ring.position = stage.boss_position + Vector3(0.0, 3.4, -2.6)
	_sky_ring_mat = _sky_ring.material_override
	# 床の魔法陣（筐体の足元）
	_floor_ring = _ring(7.5, {"radius": 0.84, "width": 0.10, "glyph_count": 48.0, "inner": 0.6})
	_floor_ring.position = Vector3(0.0, 0.115, 0.6)
	_floor_ring.rotation.x = -PI * 0.5
	_floor_ring_mat = _floor_ring.material_override
	# 衝撃波（床を広がる輪。刻みなし）
	_wave = _ring(1.6, {"radius": 0.80, "width": 0.22, "glyphs": 0.0, "color": _vec(PALE)})
	_wave.position = Vector3(0.0, 0.13, 0.8)
	_wave.rotation.x = -PI * 0.5
	_wave_mat = _wave.material_override
	# 雷
	_bolt = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.4, 7.0)
	_bolt.mesh = quad
	_bolt.position = Vector3(0.0, 2.5 + 3.5, 0.4)
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt_mat = ShaderMaterial.new()
	_bolt_mat.shader = BOLT
	_bolt.material_override = _bolt_mat
	_bolt.visible = false
	add_child(_bolt)


func _build_shards() -> void:
	# 浮遊する石片（筐体の左右と上。リールの前には置かない）
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.66, 0.60, 0.50)
	mat.roughness = 0.9
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 20:
		var mi := MeshInstance3D.new()
		# 角の少ない球をつぶして、割れた石のかけらに見せる
		var mesh := SphereMesh.new()
		var s := rng.randf_range(0.10, 0.24)
		mesh.radius = s
		mesh.height = s * 2.0
		mesh.radial_segments = 5
		mesh.rings = 2
		mi.scale = Vector3(1.0, rng.randf_range(0.6, 1.3), rng.randf_range(0.5, 1.0))
		mi.mesh = mesh
		mi.material_override = mat
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * rng.randf_range(2.0, 5.2)
		var y := rng.randf_range(0.9, 4.6)
		var z := rng.randf_range(-2.6, 1.4)
		mi.position = Vector3(x, y, z)
		mi.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		mi.set_meta("base_y", y)
		mi.set_meta("rise", 0.0)
		mi.visible = false
		add_child(mi)
		_shards.append(mi)
		_shard_seed.append(rng.randf())


func _particles(amount: int, lifetime: float, size: float, color: Color) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.emitting = false
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.albedo_texture = _soft_dot()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = false
	quad.material = m
	p.draw_pass_1 = quad
	add_child(p)
	return p


func _fade_curve() -> CurveTexture:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.0))
	curve.add_point(Vector2(0.2, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	var ct := CurveTexture.new()
	ct.curve = curve
	return ct


func _build_particles() -> void:
	# 空間に漂う黄金の粒（筐体の左右と奥。リール窓の前の空間は避ける）
	_motes = _particles(140, 5.0, 0.07, Color(1.0, 0.80, 0.38))
	_motes.position = Vector3(0.0, 2.4, -1.2)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(7.0, 2.6, 1.6)
	pm.direction = Vector3.UP
	pm.spread = 25.0
	pm.initial_velocity_min = 0.08
	pm.initial_velocity_max = 0.30
	pm.gravity = Vector3(0.0, 0.05, 0.0)
	pm.scale_min = 0.4
	pm.scale_max = 1.3
	pm.scale_curve = _fade_curve()
	_motes.process_material = pm
	_motes.visibility_aabb = AABB(Vector3(-9, -4, -4), Vector3(18, 9, 8))
	# 羽から散る粒
	_wing_dust = _particles(70, 2.2, 0.05, Color(1.0, 0.90, 0.60))
	_wing_dust.position = emblem_position + Vector3(0.0, 0.4, -0.2)
	var wm := ParticleProcessMaterial.new()
	wm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	wm.emission_box_extents = Vector3(wing_span * 0.85, 0.5, 0.1)
	wm.direction = Vector3.DOWN
	wm.spread = 30.0
	wm.initial_velocity_min = 0.1
	wm.initial_velocity_max = 0.4
	wm.gravity = Vector3(0.0, -0.25, 0.0)
	wm.scale_min = 0.5
	wm.scale_max = 1.2
	wm.scale_curve = _fade_curve()
	_wing_dust.process_material = wm
	_wing_dust.visibility_aabb = AABB(Vector3(-6, -3, -2), Vector3(12, 5, 4))
	# レバーから立ちのぼる魔力
	_lever_mist = _particles(26, 1.4, 0.06, Color(1.0, 0.82, 0.40))
	_lever_mist.position = stage.cabinet.lever_world_position()
	var lm := ParticleProcessMaterial.new()
	lm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	lm.emission_sphere_radius = 0.12
	lm.direction = Vector3.UP
	lm.spread = 12.0
	lm.initial_velocity_min = 0.3
	lm.initial_velocity_max = 0.7
	lm.gravity = Vector3(0.0, 0.3, 0.0)
	lm.scale_min = 0.5
	lm.scale_max = 1.2
	lm.scale_curve = _fade_curve()
	_lever_mist.process_material = lm


## 溜めの粒（紋章へ吸い込まれる）と、解放の粒（紋章から外へ弾ける）。
func _build_charge_particles() -> void:
	_gather = _particles(90, 0.75, 0.07, Color(1.0, 0.90, 0.60))
	_gather.position = emblem_position + Vector3(0.0, 0.0, 0.2)
	var gm := ParticleProcessMaterial.new()
	gm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	gm.emission_sphere_radius = 3.6
	gm.gravity = Vector3.ZERO
	gm.initial_velocity_min = 0.0
	gm.initial_velocity_max = 0.0
	gm.radial_accel_min = -13.0
	gm.radial_accel_max = -11.0
	gm.scale_min = 0.6
	gm.scale_max = 1.3
	gm.scale_curve = _fade_curve()
	_gather.process_material = gm
	_gather.visibility_aabb = AABB(Vector3(-5, -5, -5), Vector3(10, 10, 10))
	_burst = _particles(130, 1.1, 0.08, Color(1.0, 0.86, 0.45))
	_burst.position = emblem_position + Vector3(0.0, 0.0, 0.3)
	_burst.one_shot = true
	_burst.explosiveness = 0.95
	var bm := ParticleProcessMaterial.new()
	bm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	bm.emission_sphere_radius = 0.3
	bm.direction = Vector3(0.0, 0.3, 0.0)
	bm.spread = 180.0
	bm.initial_velocity_min = 3.0
	bm.initial_velocity_max = 7.5
	bm.damping_min = 3.0
	bm.damping_max = 5.0
	bm.gravity = Vector3(0.0, -0.6, 0.0)
	bm.scale_min = 0.5
	bm.scale_max = 1.5
	bm.scale_curve = _fade_curve()
	_burst.process_material = bm
	_burst.visibility_aabb = AABB(Vector3(-8, -5, -6), Vector3(16, 10, 12))


func _build_title() -> void:
	_title = Node3D.new()
	_title.visible = false
	add_child(_title)
	# 奥へ重ねた文字で厚みを作る（手前が明るい黄金、奥が濃い茶）
	var layers := 7
	for i in layers:
		var l := Label3D.new()
		l.font_size = 150
		l.pixel_size = 0.0027
		l.outline_size = 22 if i == layers - 1 else 10
		l.position.z = -0.035 * (layers - 1 - i)
		var k := float(i) / float(layers - 1)
		l.modulate = Color(0.45, 0.22, 0.05).lerp(Color(1.0, 0.86, 0.42), k * k)
		l.outline_modulate = Color(0.25, 0.10, 0.02) if i < layers - 1 else Color(0.32, 0.13, 0.02)
		l.shaded = false
		l.double_sided = true
		l.no_depth_test = true
		l.render_priority = 2 + i
		l.outline_render_priority = 1 + i
		_title.add_child(l)
		_title_labels.append(l)


static var _dot_tex: Texture2D


## ふちの柔らかい丸い光のテクスチャ。
static func _soft_dot() -> Texture2D:
	if _dot_tex:
		return _dot_tex
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(0, 0, 0, 1))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_dot_tex = t
	return t
