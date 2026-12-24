class_name FateEngine3D
extends Node3D
## 運命機関（祭壇）の組み立てと、部品どうしの合図の受け渡し（docs/FATE_ENGINE.md）。見た目だけ。
##
##   FateEngine
##   ├ AltarBody / Board          祭壇本体と魔導基板
##   ├ ReelAssembly               リールの金枠
##   ├ ActivationCore             起動核（CoreBase / OuterRing / InnerRing / CoreCrystal / CoreEmission）
##   ├ FateShardRack              運命の欠片（Socket01〜03 / ExtraCounter）
##   ├ StopButtons/Left・Center・Right
##   ├ UltimateSeal / FateLever   必殺技の封印ボタンと、運命解放のレバー（戦闘の画面だけ。show_triggers）
##   ├ MagicCircuits              魔力の回路
##   ├ AwakeningParts             真覚醒で出る冠・古代文字・大魔法陣
##   └ Ascension                  上位 RUSH の変形（石の質感・羽根の刃・冠・歯車の輪）
## 装備の部位ごとに形が変わる（AltarSkinTable）。操作の可否も残り回転数も持たず、Cabinet3D から渡されたものを映す。

signal parts_changed
## 真覚醒の演出が始まった（カメラと音は表示側がつなぐ）。
signal awakening_started(series: StringName)

const CONFIG: AltarFxConfig = preload("res://data/altar_fx.tres")
const SKINS: AltarSkinTable = preload("res://data/altar_skins.tres")
const BUTTON_SLOTS: Array[StringName] = [&"button_left", &"button_center", &"button_right"]
const SLOTS: Array[StringName] = [&"cabinet", &"lever", &"button_left", &"button_center", &"button_right"]
## 起動核のシリーズごとに、起動の音へ薄く重ねる音。
const CORE_SOUND := {&"thunder": &"core_thunder", &"blood": &"core_blood", &"bastion": &"core_bastion", &"maw": &"core_blood", &"orrery": &"core_thunder"}
const ALTAR_LAYER := 2
const CROWN_AT := Vector3(0.0, 1.656, 0.428)

var core: ActivationCore3D
var rack: FateShardRack3D
var buttons: Array[StopCrystal3D] = []
var fate_lever: FateLever3D
var seal: UltimateSeal3D
var circuits: MagicCircuits3D
var ascension: AltarAscension3D
## 右の円盤にはめた魔力の計器。
var mana_dial: ManaDial3D
## 部品名 → MeshInstance3D（装備の光・RUSH の膜を重ねる相手）
var parts: Dictionary = {}
## 部位 → { series, tint }
var looks: Dictionary = {}
var board_id: StringName = &""
## 光らせる強さ（flash_gems など）。
var gem_flash := 0.0
## 祭壇の灯り（1 = ふだん、0 = 消灯）。祝福演出の暗転用。見た目だけ。
var lamp := 1.0
## 大当たりのターンの突入で、祭壇全体が一時的に目を覚ます量（0〜1。BattlePresenter が動かす）と、その色。
var surge := 0.0
var surge_color := Color(1.0, 0.80, 0.40):
	set(v):
		surge_color = v
		_halo_mat.set_shader_parameter("color", AltarLib.vec(v))
var dim := 0.0:
	set(v):
		dim = v
		core.dim = v
		rack.dim = v
		circuits.level = 1.0 - v
		for b in buttons:
			b.dim = v
		fate_lever.dim = v
		seal.dim = v

var _body: MeshInstance3D
var _board: MeshInstance3D
var _reels: MeshInstance3D
var _crown: MeshInstance3D
var _runes: MeshInstance3D
var _runes_mat: ShaderMaterial
var _halo: MeshInstance3D
var _halo_mat: ShaderMaterial
var _gem_mats: Array[ShaderMaterial] = []
var _reel_mats: Array[ShaderMaterial] = []
var _reel_glow := 0.0
var _queue: Array[Dictionary] = []       # { t, call }: 押してからの時刻に合わせた合図
var _awake := 0.0                        # 真覚醒の出具合
var _awake_target := 0.0
var _awake_t := -1.0                     # 演出中なら経過秒
var _awake_series: StringName = &""
var _resonance_t := -1.0
var _resonance_slots: Array[StringName] = []
var _resonance_color := Color.WHITE
var _bonus_seen := -1
var _pending_awaken := false
var _pending_resonance := false
var _time := 0.0


func _init() -> void:
	name = "FateEngine"


func build() -> void:
	_body = AltarLib.place(self, "AltarBody", "body_shrine")
	_board = AltarLib.place(self, "Board", "board_shrine")
	_board.transform = AltarLib.deck_transform(AltarLib.BOARD_X)
	mana_dial = ManaDial3D.new()
	mana_dial.name = "ManaDial"
	mana_dial.transform = _board.transform
	add_child(mana_dial)
	_reels = AltarLib.place(self, "ReelAssembly", "reel_shrine", Vector3(0.0, Cabinet3D.REEL_LIFT, 0.0))
	circuits = MagicCircuits3D.new()
	circuits.name = "MagicCircuits"
	add_child(circuits)
	circuits.build(CONFIG)
	core = ActivationCore3D.new()
	core.name = "ActivationCore"
	add_child(core)
	core.transform = AltarLib.deck_transform(AltarLib.CORE_X)
	core.build(CONFIG)
	rack = FateShardRack3D.new()
	rack.name = "FateShardRack"
	add_child(rack)
	rack.position = AltarLib.RACK
	rack.build(CONFIG)
	rack.core_point = rack.to_local(core.to_global(Vector3(0, 0.05, 0))) if is_inside_tree() else core.position - rack.position
	rack.absorbed.connect(func() -> void: core.absorb(1.0))
	rack.gained.connect(func(_n: int) -> void:
		AudioManager.play(&"shard_gain", -2.0)
		circuits.pulse(&"shard", 1.0))
	var holder := Node3D.new()
	holder.name = "StopButtons"
	add_child(holder)
	for i in 3:
		var b := StopCrystal3D.new()
		b.name = ["Left", "Center", "Right"][i]
		holder.add_child(b)
		b.transform = AltarLib.deck_transform(AltarLib.BUTTON_X[i])
		b.build(CONFIG, ["J", "K", "L"][i], i)
		buttons.append(b)
	seal = UltimateSeal3D.new()
	seal.name = "UltimateSeal"
	seal.position = AltarLib.SEAL
	fate_lever = FateLever3D.new()
	fate_lever.name = "FateLever"
	fate_lever.position = AltarLib.LEVER
	for n: Node3D in [seal, fate_lever]:
		n.scale = Vector3.ONE * AltarLib.TRIGGER_SIZE
		n.visible = false
		add_child(n)
	seal.build(CONFIG)
	fate_lever.build(CONFIG)
	var aw := Node3D.new()
	aw.name = "AwakeningParts"
	aw.position.y = Cabinet3D.REEL_LIFT
	add_child(aw)
	_crown = AltarLib.place(aw, "Crown", "reel_awaken_shrine", CROWN_AT)
	_runes = AltarLib.place(aw, "Runes", "runes")
	_runes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_runes_mat = AltarLib.own(_runes, "rune")
	_runes_mat.set_shader_parameter("sweep_half", 1.9)
	_halo_mat = AltarLib.disc(aw, "Halo", AltarLib.CIRCLE, 3.1, Vector3(0, 1.22, -0.55))
	_halo = aw.get_node("Halo")
	_halo.rotation.x = PI * 0.5
	_halo_mat.set_shader_parameter("fine", 0.006)
	ascension = AltarAscension3D.new()
	ascension.name = "Ascension"
	ascension.position.y = Cabinet3D.REEL_LIFT
	add_child(ascension)
	ascension.build(CONFIG)
	_split_layers()
	apply_looks({}, &"")


## 部位ごとの見た目を差し替える。同じなら何もしない。
func apply_looks(p_looks: Dictionary, p_board: StringName) -> void:
	var next := {}
	for s in SLOTS:
		next[s] = p_looks.get(s, {"series": SKINS.default_series, "tint": Color.WHITE})
	if next == looks and p_board == board_id:
		return
	looks = next
	board_id = p_board
	var body: StringName = looks[&"cabinet"].series
	var skin := skin_of(&"cabinet")
	AltarLib.swap(_body, "body_%s" % body)
	AltarLib.swap(_board, "board_%s" % body)
	AltarLib.swap(_reels, "reel_%s" % body)
	AltarLib.swap(_crown, "reel_awaken_%s" % body)
	core.set_look(looks[&"lever"], skin_of(&"lever"))
	rack.set_look(looks[&"cabinet"], skin)
	circuits.set_look(skin, SKINS.boards.get(board_id, SKINS.boards[&""]))
	for i in 3:
		buttons[i].set_look(looks[BUTTON_SLOTS[i]], skin_of(BUTTON_SLOTS[i]))
	seal.set_look(looks[&"cabinet"], skin)
	fate_lever.set_look(looks[&"cabinet"], skin)
	_gem_mats.clear()
	for mi: MeshInstance3D in [_body, _board, _reels, _crown]:
		var m := AltarLib.own(mi, "gem")
		if m != null:
			_gem_mats.append(m)
	_reel_mats.clear()
	for key: String in ["gold", "brass"]:
		var m := AltarLib.own(_reels, key)
		if m != null:
			_reel_mats.append(m)
	_apply_awake_look()
	ascension.cover([_body, _board, core.base, buttons[0].base, buttons[1].base, buttons[2].base])
	parts = {"AltarBody": _body, "Board": _board, "ReelAssembly": _reels, "Core_Base": core.base, "Core_Crystal": core.crystal}
	for i in 3:
		parts["Button_Base_%d" % i] = buttons[i].base
		parts["Button_Cap_%d" % i] = buttons[i].cap
	parts_changed.emit()


## リールの内側の灯りが操作台を照らさないよう、リールの枠以外を別の層に置く。
func _split_layers() -> void:
	for mi: VisualInstance3D in find_children("*", "GeometryInstance3D", true, false):
		if mi != _reels:
			mi.layers = ALTAR_LAYER


## リールの窓（枠と紋）。
func reel_assembly() -> MeshInstance3D:
	return _reels


## 真覚醒でリールの後ろに広がる光輪。
func halo() -> MeshInstance3D:
	return _halo


func skin_of(slot: StringName) -> Dictionary:
	return SKINS.series[looks[slot].series]


## 装備の構成から、見た目・セットの共鳴・覚醒を決める。セットと覚醒の判定は Loadout のものをそのまま使う。
func apply_loadout(loadout: Loadout) -> void:
	var next := {}
	for s in SLOTS:
		next[s] = SKINS.look_of(loadout.equipped(s), loadout.set_of(int(loadout.slots.get(s, -1))))
	var board := loadout.equipped(&"core_board")
	apply_looks(next, board.id if board != null else &"")
	# セットの効果がいくつ有効か（増えたら共鳴する）
	var counts := loadout.set_counts()
	var bonus := 0
	var lead: StringName = &""
	for sid: StringName in counts:
		var sd: EquipmentSetData = loadout.catalog.sets.get(sid)
		if sd == null:
			continue
		var n := 0
		for need in sd.bonus_counts:
			if int(counts[sid]) >= need:
				n += 1
		bonus += n
		if n > 0 and (lead == &"" or int(counts[sid]) > int(counts[lead])):
			lead = sid
	if _bonus_seen >= 0 and bonus > _bonus_seen:
		_resonance_slots.clear()
		for s in SLOTS:
			if loadout.set_of(int(loadout.slots.get(s, -1))) == lead:
				_resonance_slots.append(s)
		_resonance_color = SKINS.series[SKINS.sets.get(lead, SKINS.default_series)].color
		_pending_resonance = true
	var aw := loadout.awakening()
	var on: bool = aw.type in [&"true", &"fusion"]
	if on:
		_awake_series = SKINS.sets.get(aw.main_set, looks[&"cabinet"].series)
	if on and _awake_target < 0.5 and _bonus_seen >= 0:
		_pending_awaken = true
		_pending_resonance = false
	elif on:
		_awake = 1.0
	_awake_target = 1.0 if on else 0.0
	_bonus_seen = bonus
	_apply_awake_look()


## 起動核を押した。受け付けたときだけ、合図を時刻どおりに送る。
func press_core(accepted: bool) -> void:
	core.press(accepted)
	if not accepted:
		return
	_queue.clear()
	if CORE_SOUND.has(looks[&"lever"].series):
		AudioManager.play(CORE_SOUND[looks[&"lever"].series], -7.0)
	_at(CONFIG.ring_at, func() -> void: AudioManager.play(&"core_ring", -4.0))
	_at(CONFIG.absorb_at, func() -> void: circuits.pulse(&"shard", 1.1))
	_at(CONFIG.circuit_at, func() -> void:
		circuits.pulse(&"main", 1.4)
		circuits.pulse(&"wings", 0.9))
	_at(CONFIG.reel_at, func() -> void:
		_reel_glow = 1.0
		for i in 3:
			circuits.pulse(StringName("reel_%d" % i), 1.2))


## 右の台の仕掛けを出す（戦闘の画面だけ。練習や試練、情景の筐体には無い）。
func show_triggers(ultimate: bool, release: bool) -> void:
	seal.visible = ultimate
	fate_lever.visible = release


## 祭壇じゅうの回路に、いちどに光を走らせる。
func wake_circuits(strength: float) -> void:
	for g: StringName in MagicCircuits3D.GROUPS:
		circuits.pulse(g, strength, 0.0)
	_reel_glow = 1.0


## 停止結晶を押した。
func press_stop(i: int, accepted: bool) -> void:
	buttons[i].press(accepted)
	if accepted:
		circuits.pulse(StringName("reel_%d" % i), 1.5)
		if looks[BUTTON_SLOTS[i]].series == &"bastion":
			AudioManager.play(&"stop_bastion", -8.0)


func perfect(i: int) -> void:
	buttons[i].perfect()
	circuits.pulse(StringName("reel_%d" % i), 2.0, 0.05)


func _at(t: float, action: Callable) -> void:
	_queue.append({"t": t, "call": action})


## 一時的な目覚めを終え、光輪の色をもとへ戻す。
func end_surge() -> void:
	surge = 0.0
	_apply_awake_look()


## 確認用: 覚醒の演出を見せる。
func play_awakening(series: StringName = &"") -> void:
	if series != &"":
		_awake_series = series
	_awake_target = 1.0
	_apply_awake_look()
	_begin_awakening()


func play_resonance(slots: Array[StringName], color: Color) -> void:
	_resonance_slots = slots
	_resonance_color = color
	_begin_resonance()


func reset_awakening() -> void:
	_awake_target = 0.0
	_awake = 0.0
	_awake_t = -1.0


func _begin_awakening() -> void:
	_pending_awaken = false
	_awake = 0.0
	_awake_t = 0.0
	AudioManager.play(&"altar_awaken")
	circuits.pulse(&"wings", 2.0, 0.35)
	circuits.pulse(&"main", 2.0, 0.15)
	awakening_started.emit(_awake_series)


func _begin_resonance() -> void:
	_pending_resonance = false
	_resonance_t = 0.0
	AudioManager.play(&"set_resonance", -2.0)
	for g: StringName in MagicCircuits3D.GROUPS:
		circuits.pulse(g, 1.6, 0.25)


func _apply_awake_look() -> void:
	if _awake_series == &"" or _halo_mat == null:
		return
	var skin: Dictionary = SKINS.series[_awake_series]
	_halo_mat.set_shader_parameter("color", AltarLib.vec(skin.color))
	_halo_mat.set_shader_parameter("kind", skin.kind)
	_runes_mat.set_shader_parameter("color", AltarLib.vec(skin.rune))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_time += real
	for q in _queue:
		q.t -= real
	while not _queue.is_empty() and float(_queue[0].t) <= 0.0:
		var q: Dictionary = _queue.pop_front()
		(q.call as Callable).call()
	if _pending_awaken:
		_begin_awakening()
	elif _pending_resonance:
		_begin_resonance()
	ascension.step(real)
	_step_awakening(real)
	_reel_glow = move_toward(_reel_glow, 0.0, real * 2.0)
	gem_flash = move_toward(gem_flash, 0.0, real * 1.8)
	# 共鳴: 同じシリーズの部品が、時間差で同じ色に光る
	var res := {}
	if _resonance_t >= 0.0:
		_resonance_t += real
		for k in _resonance_slots.size():
			var t := _resonance_t - 0.09 * k
			res[_resonance_slots[k]] = smoothstep(0.0, 0.08, t) * exp(-maxf(t - 0.08, 0.0) * 3.2) if t > 0.0 else 0.0
		if _resonance_t > CONFIG.resonance_time + 0.6:
			_resonance_t = -1.0
		if res.has(&"lever"):
			core.absorb(float(res[&"lever"]))
		for i in 3:
			if float(res.get(BUTTON_SLOTS[i], 0.0)) > 0.5:
				buttons[i].press(false) if buttons[i]._t > 0.6 else null
	var body_res: float = res.get(&"cabinet", 0.0)
	var g := 0.45 + 0.14 * sin(_time * 1.7) - 0.30 * dim + 1.2 * gem_flash + 1.4 * body_res + 0.5 * maxf(_awake, ascension.progress) + 1.3 * surge
	for m in _gem_mats:
		m.set_shader_parameter("glow", maxf(g, 0.05) * lamp)
	for m in _reel_mats:
		m.set_shader_parameter("glow", (0.10 + 0.85 * _reel_glow + 0.35 * minf(gem_flash, 1.5) + 0.6 * body_res + 0.12 * _awake + 0.7 * surge) * lamp)
	circuits.boost = 0.9 * maxf(_awake, ascension.progress) + 0.8 * body_res + 0.5 * minf(gem_flash, 1.0) + 2.2 * surge


## 真覚醒: 溜め（回路に古代文字が走る）→ 装甲が開く → 冠と大魔法陣。
func _step_awakening(real: float) -> void:
	var sweep := 1.0
	var flare := 0.0
	if _awake_t >= 0.0:
		_awake_t += real
		var total := CONFIG.awaken_time
		sweep = clampf(_awake_t / (total * 0.42), 0.0, 1.0)
		var k := clampf((_awake_t - total * 0.40) / (total * 0.35), 0.0, 1.0)
		_awake = 1.0 - pow(1.0 - k, 3.0)
		flare = exp(-maxf(_awake_t - total * 0.42, 0.0) * 2.2) * AltarLib.since(total * 0.40, _awake_t)
		core.absorb(maxf(flare, 0.6 * sweep * (1.0 - k)))
		if _awake_t > total + 1.0:
			_awake_t = -1.0
	else:
		_awake = move_toward(_awake, _awake_target, real * 1.5)
	core.open = maxf(maxf(_awake, ascension.progress), surge)
	# 上位 RUSH の冠が立っている間は、真覚醒の冠を引っ込める（同じ場所に重なるため）
	var crown := _awake * (1.0 - smoothstep(0.4, 0.6, ascension.progress))
	_crown.visible = crown > 0.01
	_crown.scale = Vector3(lerpf(0.7, 1.0, crown), maxf(crown, 0.01), 1.0)
	_runes.visible = _awake > 0.01 or _awake_t >= 0.0
	_runes_mat.set_shader_parameter("sweep", sweep)
	_runes_mat.set_shader_parameter("amount", 0.55 * (1.0 - 0.5 * dim) + 0.9 * flare if _awake_t >= 0.0 else 0.50 * _awake * (1.0 - 0.5 * dim))
	var halo_open := maxf(_awake, surge)
	_halo.visible = halo_open > 0.01
	_halo_mat.set_shader_parameter("open", halo_open)
	_halo_mat.set_shader_parameter("spin", _time * 0.12 + 1.6 * surge)
	_halo_mat.set_shader_parameter("amount", 0.42 * _awake + 0.9 * flare + 1.1 * surge)
	_halo.scale = Vector3.ONE * (lerpf(0.6, 1.0, halo_open) + 0.12 * flare)
