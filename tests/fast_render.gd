class_name FastRender
extends RefCounted
## 操作や進行だけを確かめるテストで、3D を粗く描いて速くする（ソフトウェア描画の環境用）。画面の座標と判定は変わらない。
## 静止画を撮る確認では使わない。


static func apply(root: Node) -> void:
	var views: Array[Node] = root.find_children("*", "SubViewport", true, false)
	views.append(root.get_window())
	for v: Viewport in views:
		v.scaling_3d_scale = 0.25
		v.msaa_3d = Viewport.MSAA_DISABLED
		v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
