class_name TimeDirector
extends Node
## 演出用の時間制御（VISUAL_SLOW）。敵・背景・粒などを個別に遅くする。Engine.time_scale は使わない。
## リールの回転、表示位置、目押しの判定、入力の受付には一切触れない（それらは実時間のまま）。
## リールの実速度を落とす ASSIST_SLOW はゲーム効果なので、ここではなくロジック側が持つ。
##
## 対象は「time_scale プロパティ」か「set_time_scale(scale)」を持つノード。チャンネルごとに倍率を持つ。

const WORLD := &"world"   # 敵、背景、環境の粒
const VFX := &"vfx"       # 筐体まわりの魔力の粒など

var _targets: Dictionary = {WORLD: [], VFX: []}
var _scale: Dictionary = {WORLD: 1.0, VFX: 1.0}
var _tweens: Dictionary = {}


func register(channel: StringName, node: Node) -> void:
	if not _targets.has(channel):
		_targets[channel] = []
		_scale[channel] = 1.0
	_targets[channel].append(node)
	_apply(channel)


func get_scale(channel: StringName) -> float:
	return _scale.get(channel, 1.0)


## チャンネルの倍率を変える。duration 秒（実時間）かけて移る。0 ならすぐ。
func set_scale(channel: StringName, scale: float, duration: float = 0.0) -> void:
	if _tweens.has(channel) and _tweens[channel]:
		(_tweens[channel] as Tween).kill()
	if duration <= 0.0:
		_set_scale(scale, channel)
		return
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_method(_set_scale.bind(channel), float(_scale[channel]), scale, duration)
	_tweens[channel] = tw


## すべて通常の速さへ戻す（演出の終了・戦闘の終了・やり直しで必ず呼ぶ）。
func reset() -> void:
	for channel: StringName in _scale:
		set_scale(channel, 1.0, 0.0)


func _set_scale(scale: float, channel: StringName) -> void:
	_scale[channel] = clampf(scale, 0.0, 4.0)
	_apply(channel)


func _apply(channel: StringName) -> void:
	var s: float = _scale[channel]
	for node: Node in _targets[channel]:
		if not is_instance_valid(node):
			continue
		if node.has_method(&"set_time_scale"):
			node.call(&"set_time_scale", s)
		else:
			node.set(&"time_scale", s)
