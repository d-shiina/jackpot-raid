class_name PlayerCharacter3D
extends Node3D
## 3D のプレイヤーキャラクター。待機・移動・攻撃・被弾・勝利・RUSH の動きと、装備の取り付け位置を持つ。
## 見せ方だけで、戦闘の結果や入力には関与しない。前は +Z、足元が原点。
## 使い方: scenes/characters/player_character.tscn を置き、data を差し替えると別のキャラクターになる。

## 1 回きりの動きが終わり、待機（または移動）へ戻った。
signal action_finished(action: StringName)

const SCENE := "res://scenes/characters/player_character.tscn"
## いるキャラクターの一覧。増やすときはここへ足す。
const ROSTER: Array[String] = [
	"res://data/characters/explorer.tres",
	"res://data/characters/mage.tres",
	"res://data/characters/sakai.tres",   # 隠しキャラ（D-120）。いつも末尾に置く
]
const GROUP := &"player_character"

## 装備を付けられる場所 → 骨の名前。
const SOCKETS := {
	&"head": &"Head",
	&"chest": &"Chest",
	&"back": &"Chest",
	&"hips": &"Hips",
	&"hand_l": &"LeftHand",
	&"hand_r": &"RightHand",
	&"forearm_l": &"LeftLowerArm",
	&"forearm_r": &"RightLowerArm",
}
## 歩き・走りの 1 秒あたりの移動量（全高 1.0 のとき）。足が滑って見えないよう再生速度を合わせる。
const WALK_SPEED := 1.05
const RUN_SPEED := 2.2
const BLEND := 0.15

## 銃を持つ人の動きの読み替え: 呼ばれた動き → [体の動き, 銃の構え]。呼ぶ側（演出）は剣か杖の動きの名前のままでよい。
const GUN_MOVES := {
	&"stance": [&"gun_stance", &"low"], &"staff": [&"gun_stance", &"low"],
	&"iai_ready": [&"gun_aim", &"aim"], &"gather": [&"gun_aim", &"aim"], &"gun_aim": [&"gun_aim", &"aim"],
	&"chant": [&"gun_up", &"up"], &"rise": [&"gun_up", &"up"], &"gun_up": [&"gun_up", &"up"],
	&"guard": [&"guard", &"block"], &"blown": [&"blown", &"block"],
}
## 隠しキャラを含めた人数のうち、隠しコマンドを入れるまで選べる人数。
const OPEN_COUNT := 2

## 隠しキャラを選べるか（Collection.secret の写し）。
static var secret_open := false

## いま表示しているキャラクター（ROSTER の番号）。見た目だけの状態で、セーブには入れない。
static var selected := 0

@export var data: CharacterData:
	set(value):
		data = value
		if is_node_ready():
			_build()
## 色分け（協力の仲間。専用のモデルができるまでの仮の見分け）。
@export var tint := Color.WHITE
## 主人公の切り替え（cycle）で一緒に替わるか。協力の仲間は替わらない。
var follows_selection := true
## 見た目の全高（メートル）。
@export var height: float = 1.0:
	set(value):
		height = value
		_apply_scale()

## 動きの速さの倍率（戦闘の演出の速さに合わせる）。
var time_scale := 1.0:
	set(value):
		time_scale = value
		if _anim != null:
			_anim.speed_scale = value
		if _gun != null:
			_gun.rate = value

var _model: Node3D
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _materials: Array[Material] = []
var _sockets: Dictionary[StringName, BoneAttachment3D] = {}
var _base: StringName = &"idle"
var _base_rate := 1.0
var _action: StringName = &""
var _glow_tween: Tween
var _rig: HeroRig3D
var _gun: GunRig3D


## いま選ばれているキャラクターを作る。
static func create(p_height: float) -> PlayerCharacter3D:
	var c: PlayerCharacter3D = (load(SCENE) as PackedScene).instantiate()
	c.data = load(ROSTER[selected])
	c.height = p_height
	return c


## いま選べる人数（ROSTER の先頭から）。
static func open_count() -> int:
	return ROSTER.size() if secret_open else OPEN_COUNT


## 次のキャラクターに切り替え、画面に出ているぶんも差し替える。
static func cycle(tree: SceneTree) -> void:
	show_as(tree, (selected + 1) % open_count())


## i 番のキャラクターの見た目にする。
static func show_as(tree: SceneTree, i: int) -> void:
	selected = i
	tree.set_group(GROUP, &"data", load(ROSTER[selected]))


func _ready() -> void:
	if follows_selection:
		add_to_group(GROUP)
	_build()


func _build() -> void:
	if _model != null:
		remove_child(_model)
		_model.queue_free()
	_model = null
	_anim = null
	_skeleton = null
	_rig = null
	_gun = null
	_materials.clear()
	_sockets.clear()
	_action = &""
	if data == null or data.model == null:
		push_warning("PlayerCharacter3D: キャラクターのデータがありません")
		return
	_model = data.model.instantiate()
	add_child(_model)
	_apply_scale()
	_skeleton = _model.find_children("*", "Skeleton3D", true, false).front()
	_anim = _model.find_children("*", "AnimationPlayer", true, false).front()
	var parts := HeroLook.fits(_skeleton)
	if parts:
		HeroLook.wear(_model)
		_rig = HeroRig3D.new()
		_skeleton.add_child(_rig)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i).duplicate() as StandardMaterial3D
			if parts:
				var own := HeroLook.make(mat, tint)
				mi.set_surface_override_material(i, own)
				if mat.resource_name == "cloth":
					_materials.append(own)
				continue
			if mat.resource_name == "face" and mat.albedo_texture != null and data.id in [&"mage", &"explorer"]:
				var face := ShaderMaterial.new()
				face.shader = FigureLook.FACE if FigureLook.enabled else preload("res://shaders/hero_face.gdshader")
				face.set_shader_parameter("paint", mat.albedo_texture)
				face.set_shader_parameter("skin", Color("e8c7b3") if data.id == &"mage" else Color("e9b380"))
				face.set_shader_parameter("tint", tint)
				mi.set_surface_override_material(i, face)
				continue
			mat.albedo_color *= tint
			var skin := FigureLook.make(mat)
			mi.set_surface_override_material(i, skin)
			_materials.append(skin)
	_anim.speed_scale = time_scale
	_set_glow(data.glow)
	for loop: StringName in [&"idle", &"walk", &"run"]:
		if _anim.has_animation(loop):
			_anim.get_animation(loop).loop_mode = Animation.LOOP_LINEAR
	_anim.add_animation_library(&"battle", BattleMoves.library(_skeleton, _anim.get_node(_anim.root_node).get_path_to(_skeleton)))
	_anim.animation_finished.connect(_on_animation_finished)
	_play_base(0.0)


func _apply_scale() -> void:
	if _model != null:
		_model.scale = Vector3.ONE * height * data.scale


# ---- 動き ----

func play_idle() -> void:
	_set_base(&"idle", 1.0)


## 移動。speed は実際の移動の速さ（メートル毎秒）。遅ければ歩き、速ければ走り。
func play_move(speed: float) -> void:
	var s := speed / maxf(height, 0.01)
	if s < (WALK_SPEED + RUN_SPEED) * 0.5:
		_set_base(&"walk", clampf(s / WALK_SPEED, 0.6, 1.6))
	else:
		_set_base(&"run", clampf(s / RUN_SPEED, 0.7, 1.5))


func play_attack() -> void:
	play_action(&"attack")


func play_hit() -> void:
	play_action(&"hit")


## 勝利と RUSH は決めの姿で止まる。play_idle() か play_move() で戻る。
func play_victory() -> void:
	play_action(&"victory")


func play_rush() -> void:
	play_action(&"rush")
	_fade_glow(data.glow_rush, 0.7)


func has_action(action: StringName) -> bool:
	return _anim != null and _anim.has_animation(action)


## GLB に入っている動きを名前で再生する（動きを足したときは名前を渡すだけでよい）。
func play_action(action: StringName) -> void:
	if not has_action(action):
		push_warning("PlayerCharacter3D: 動きがありません: " + action)
		action_finished.emit.call_deferred(action)
		return
	_action = action
	_anim.stop(true)
	_anim.play(action, BLEND)


## 戦闘の動き（BattleMoves の名前）。振り始めを遅らせないよう、つなぎは短い。
## 終わったら武器の構えへ戻る（踏み込みの走りへ戻ると、敵の前でその場走りになる）。
func play_battle(move: StringName, blend: float = 0.03) -> void:
	if _anim == null:
		return
	_base = _stance()
	_base_rate = 1.0
	if is_gunner():
		var plan: Array = GUN_MOVES.get(move, [&"gun_fire", &"aim"])
		var shots: Array[float] = []
		if plan[0] == &"gun_fire":
			shots.append(BattleMoves.hit_time(move))   # 当たる時刻は、呼ばれた動きに合わせる
		if _gun != null:
			_gun.play(plan[1], shots)
		move = plan[0]
	_action = StringName("battle/" + move)
	_anim.stop(true)
	_anim.play(_action, blend)


## 武器を構えた待機（剣か杖か）。戦闘の間はこれが基本の姿。
func play_stance() -> void:
	_set_base(_stance(), 1.0)


func _stance() -> StringName:
	return &"battle/staff" if is_magic() else &"battle/gun_stance" if is_gunner() else &"battle/stance"


## 通常攻撃が、その場から撃つ魔法か（CharacterData.attack_style）。
func is_magic() -> bool:
	return data != null and data.attack_style == &"magic"


## 銃で戦うか。
func is_gunner() -> bool:
	return data != null and data.attack_style == &"gun"


## 敵に駆け寄らず、その場から攻撃するか（魔法か銃）。
func is_ranged() -> bool:
	return is_magic() or is_gunner()


## 銃の反動を 1 発ぶん足す（連射の演出から）。
func kick(power: float = 1.0) -> void:
	if _gun != null:
		_gun.kick(power)


## ふだんの武器を持たせて、そのノードを返す。
func hold_own() -> Node3D:
	var w := WeaponLook.spawn(data.weapon)
	hold(w)
	return w


func _set_base(anim: StringName, rate: float) -> void:
	if _action == &"" and _base == anim and is_equal_approx(_base_rate, rate):
		return
	if _action == &"rush":
		_fade_glow(data.glow, 0.5)
	_action = &""
	_base = anim
	_base_rate = rate
	_play_base(BLEND)


func _play_base(blend: float) -> void:
	if _gun != null:
		_gun.play(&"low")
	if _anim != null and _anim.has_animation(_base):
		_anim.play(_base, blend, _base_rate)


func _on_animation_finished(anim: StringName) -> void:
	if anim != _action:
		return
	if anim != &"victory" and anim != &"rush" and not (String(anim).begins_with("battle/") and BattleMoves.moves()[StringName(String(anim).trim_prefix("battle/"))].get("stay", false)):
		_action = &""
		_play_base(BLEND)
	action_finished.emit(anim)


# ---- 装備と質感 ----

## 装備の取り付け位置（SOCKETS の名前）。ここへ子として置いた物は骨と一緒に動く。
## 骨の座標なので、向きと位置は置く側で合わせる。大きさは全高 1.0 が基準。
func socket(place: StringName) -> BoneAttachment3D:
	if _skeleton == null or not SOCKETS.has(place):
		return null
	if not _sockets.has(place):
		var at := BoneAttachment3D.new()
		at.name = "Socket_" + place
		_skeleton.add_child(at)
		at.bone_name = SOCKETS[place]
		_sockets[place] = at
	return _sockets[place]


## 右手に武器を持たせる（モデルは +Y が刃先、+Z が刃の向き、原点が握り）。null なら外すだけ。
func hold(weapon: Node3D) -> void:
	var at := socket(&"hand_r")
	if at == null:
		return
	for c in at.get_children():
		at.remove_child(c)
		c.queue_free()
	if _rig != null:
		_rig.grip_right = 0.28 if weapon == null else 1.0
		_rig.grasp.clear()
		_rig.weapon.clear()
	if _gun != null:
		_skeleton.remove_child(_gun)
		_gun.queue_free()
		_gun = null
	if weapon == null:
		return
	if weapon.has_meta(&"gun"):
		_gun = GunRig3D.new()
		_gun.rate = time_scale
		_gun.setup(weapon.get_meta(&"gun"))
		_skeleton.add_child(_gun)
		weapon.transform = GunRig3D.in_hand(_skeleton)
		at.add_child(weapon)
		return
	# 腕を下ろした基本の姿で、刃先が前、刃が下を向く握り
	var hand := _skeleton.get_bone_global_rest(_skeleton.find_bone("RightHand"))
	var tip := Vector3(0.0, -0.30, 0.95).normalized()
	var edge := Vector3(0.0, -0.95, -0.30).normalized()
	if _rig == null:
		weapon.transform = hand.affine_inverse() * Transform3D(Basis(tip.cross(edge), tip, edge), hand.origin + hand.basis.y.normalized() * 0.042)
		at.add_child(weapon)
		return
	# 手のひらに沿う向き（held）で握らせ、見せたい向き（tip）へは手首を曲げて合わせる。
	# 長い杖は、柄の後ろの端がコートの裾に入らないように、先を内へ寄せる
	var fist := HeroRig3D.palm(_skeleton)
	var held := HeroRig3D.settle(fist, tip)
	tip = tip.slerp(fist.basis.y, HeroRig3D.LEAN)
	tip.x = 0.32 if is_magic() else 0.05
	tip = tip.normalized()
	edge = edge.slide(tip).normalized()
	_rig.grasp_rod(_skeleton, fist.origin, held)
	var to_hand := hand.basis.orthonormalized().inverse()
	_rig.wrist = Quaternion(to_hand * held, to_hand * tip)
	var shown := to_hand * Basis(tip.cross(edge), tip, edge)
	weapon.transform = Transform3D(Basis(_rig.wrist.inverse()) * shown, hand.affine_inverse() * fist.origin)
	_rig.robed = is_magic()
	for c: Array in weapon.get_meta(&"core", []):
		_rig.weapon.append([weapon.transform * (c[0] as Vector3), weapon.transform * (c[1] as Vector3), c[2]])
	at.add_child(weapon)


func _fade_glow(to: float, seconds: float) -> void:
	if _glow_tween:
		_glow_tween.kill()
	var from := FigureLook.glow_of(_materials[0]) if not _materials.is_empty() else to
	_glow_tween = create_tween()
	_glow_tween.tween_method(_set_glow, from, to, seconds)


func _set_glow(energy: float) -> void:
	for mat in _materials:
		FigureLook.set_glow(mat, energy)
