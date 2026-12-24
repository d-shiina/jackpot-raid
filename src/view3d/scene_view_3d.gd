class_name SceneView3D
extends Control
## 画面に重ねる立体の情景の土台（野営地・マップ・ショップ）。
## SubViewportContainer の stretch は UI の座標（1920×1080 相当）の大きさで描いて引き伸ばすので、
## Retina など実際の画素が多い画面では輪郭が荒れる。ここでは実際の画素数で描き、縁のギザギザを抑える設定も揃える。
## 画面の位置と 3D の位置の変換は size / _vp.size の比で行う（to_view）。

## 3D を描く画素数の上限（2560×1440 相当。これを超える画面では縮めて描く）。
## 目押しをしない画面なので、メインの 3D（RenderBudget）より上限を高くしている。速さは未測定。
const MAX_PIXELS := 3_700_000.0

var _vp: SubViewport

## 出ている情景（奥の画面の 3D を休ませるかの判断に使う）。
static var _all: Array[SceneView3D] = []


func setup_view() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.handle_input_locally = false
	apply_quality(_vp)
	add_child(_vp)
	resized.connect(_fit_view)
	get_viewport().size_changed.connect(_fit_view)
	_fit_view()
	_all.append(self)
	visibility_changed.connect(_rest_hidden)
	tree_exited.connect(func() -> void:
		_all.erase(self)
		_rest_hidden())
	_rest_hidden()


## いちばん手前の情景だけを描く。情景は画面いっぱいで透けないので、その奥にある戦闘の 3D とほかの情景は、見えないのに描くだけ無駄になる。
static func _rest_hidden() -> void:
	var front: SceneView3D = null
	for v in _all:
		if v.is_inside_tree() and v.is_visible_in_tree() and (front == null or v._over(front)):
			front = v
	for v in _all:
		if v == front or v.is_visible_in_tree():
			v._vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if v == front else SubViewport.UPDATE_DISABLED
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.disable_3d = front != null


## 情景をいまの絵のまま止める（目押しの試練で、回転中のコマ落ちを防ぐ）。false で動かし直す。
func hold(on: bool) -> void:
	if on:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		_rest_hidden()


## other より手前に描かれるか。
func _over(other: SceneView3D) -> bool:
	var a := get_canvas_layer_node()
	var b := other.get_canvas_layer_node()
	var la := a.layer if a != null else 0
	var lb := b.layer if b != null else 0
	return la > lb if la != lb else is_greater_than(other)


## 3D の輪郭をなめらかにする設定。メインの画面（project.godot）と同じ値にそろえる。
static func apply_quality(vp: Viewport) -> void:
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	vp.use_debanding = true
	vp.anisotropic_filtering_level = Viewport.ANISOTROPY_8X


func _fit_view() -> void:
	if not is_inside_tree() or size.x < 1.0 or size.y < 1.0:
		return
	var px := size * get_viewport().get_screen_transform().get_scale().abs()
	var over := px.x * px.y / MAX_PIXELS
	if over > 1.0:
		px /= sqrt(over)
	_vp.size = Vector2i(maxi(roundi(px.x), 2), maxi(roundi(px.y), 2))
	queue_redraw()


func _draw() -> void:
	if _vp != null:
		draw_texture_rect(_vp.get_texture(), Rect2(Vector2.ZERO, size), false)
