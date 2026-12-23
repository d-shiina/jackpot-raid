class_name ManaDial3D
extends Node3D
## 祭壇の右の円盤にはめた魔力の計器。文字盤（FateGaugeFace）を別の画面に描き、ガラスの板として円盤に貼る。
## 下の歯車（装備の基板）は、暗いガラス越しにうっすら見える。見せるだけで、魔力の数え方には関わらない。

const SIZE := 0.310        # 文字盤の直径（m、祭壇の座標）
const HEIGHT := 0.052      # 円盤の面からの高さ
const OFFSET := 0.024      # 高さのぶん奥へずれて見えるので、手前へ寄せて円盤の中心に合わせる

var face: FateGaugeFace


func _ready() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(int(FateGaugeFace.SIDE), int(FateGaugeFace.SIDE))
	view.transparent_bg = true
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	add_child(view)
	face = FateGaugeFace.new()
	view.add_child(face)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * SIZE
	quad.orientation = PlaneMesh.FACE_Y
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = view.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var mi := MeshInstance3D.new()
	mi.name = "Glass"
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, HEIGHT, OFFSET)
	add_child(mi)


## 計器の中心（ワールド座標）。
func center() -> Vector3:
	return to_global(Vector3(0.0, HEIGHT, OFFSET))
