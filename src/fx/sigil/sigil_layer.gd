@tool
class_name SigilLayer
extends MeshInstance3D
## PERFECT 魔法陣の 1 層（円環・幾何学模様・縁の金属・窓の枠）。回転・傾き・光の強さ・描画の進みを層ごとに持つ。
## 値はインスペクターでも、AnimationPlayer（draw / lit / energy / charge）でも、コードからでも動かせる。
## マテリアルは層ごとに複製するので、1 つを変えてもほかの層に影響しない。

## どの停止で現れる層か（1 = 第 1 停止、2 = 第 2 停止、3 = 完成したとき）。
@export_range(1, 3) var step: int = 1
## 回る速さ（ラジアン/秒）。正で時計回り、負で反時計回り。
@export var spin_speed: float = 0.15
## ロックで止まる角度の刻み（度）。いちばん近い倍数で噛み合う。
@export var lock_step_deg: float = 30.0
## 面の傾きの揺れ（度）。層ごとに変えると、動いたとき奥行きが見える。
@export var tilt_deg: float = 0.0
@export var tilt_speed: float = 0.4
@export var energy: float = 1.0
@export_range(0.0, 1.0) var draw: float = 1.0
@export_range(0.0, 1.2) var lit: float = 1.2
## 充填の度合い（窓の枠と、幾何学模様の圧縮の波）。
@export_range(0.0, 1.0) var charge: float = 0.0
## 魔力の流れる量。
@export var flow: float = 0.6
## リール窓と停止ボタンの上を抜くか（筐体より手前に置く層は必ず真）。
@export var keep_reels_clear: bool = false

var angle: float = 0.0
var _mat: ShaderMaterial
var _from := 0.0
var _to := 0.0
var _tilt := 0.0
var _rest: Basis


func _ready() -> void:
	_rest = transform.basis
	_mat = (material_override as ShaderMaterial).duplicate()
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 1 コマ進める。boost は全体の速さの倍率、clock は魔力の流れの時刻。
func tick(delta: float, boost: float, clock: float) -> void:
	angle = wrapf(angle + spin_speed * boost * delta, -PI, PI)
	_tilt += delta * tilt_speed
	_pose()
	_mat.set_shader_parameter("clock", clock)
	_mat.set_shader_parameter("inner_turn", -angle * 2.3)


## いまの角度から、いちばん近い噛み合う角度へ向かい始める。
func begin_lock() -> void:
	var s := deg_to_rad(maxf(lock_step_deg, 1.0))
	_from = angle
	# 回っていた向きへ進んで噛み合う（逆戻りしない）
	_to = (ceilf(angle / s) if spin_speed >= 0.0 else floorf(angle / s)) * s


## ロックの進み（0〜1。1 を少し超えると行き過ぎ）。
func set_lock(k: float) -> void:
	angle = lerpf(_from, _to, k)
	_tilt = lerpf(_tilt, 0.0, clampf(k, 0.0, 1.0))
	_pose()
	_mat.set_shader_parameter("inner_turn", -angle * 2.3 * (1.0 - clampf(k, 0.0, 1.0)))


## 光の強さなどをシェーダーへ渡す。gain は魔法陣全体の明るさ、mask は窓を抜く度合い。
func push(gain: float, crack: float, scatter: float, mask: float) -> void:
	var e := energy * gain
	visible = e > 0.004 and (draw > 0.001 or charge > 0.001)
	if not visible:
		return
	_mat.set_shader_parameter("energy", e)
	_mat.set_shader_parameter("draw", draw)
	_mat.set_shader_parameter("lit", lit)
	_mat.set_shader_parameter("charge", charge)
	_mat.set_shader_parameter("squeeze", charge)
	_mat.set_shader_parameter("flow", flow)
	_mat.set_shader_parameter("crack", crack)
	_mat.set_shader_parameter("scatter", scatter)
	_mat.set_shader_parameter("mask_on", mask if keep_reels_clear else 0.0)


func set_param(param: StringName, value: Variant) -> void:
	_mat.set_shader_parameter(param, value)


func _pose() -> void:
	var t := deg_to_rad(tilt_deg)
	transform.basis = Basis.from_euler(Vector3(sin(_tilt) * t, cos(_tilt * 0.8) * t, 0.0)) * Basis(Vector3.BACK, -angle) * _rest
