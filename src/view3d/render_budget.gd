extends Node
## 画面の実画素が多いとき（Retina の全画面など）、メインの 3D だけを上限の画素数で描く（autoload: RenderBudget）。
## 60fps を割ると目押しが不利になるため。UI と文字は 2D なので、いつも実際の画素数のまま。見た目だけで、結果には関わらない。


## メインの 3D を描く画素数の上限。Mac（M2 Pro）の実測 1920×1080 で 10.2ms、2880×1620 で 21.5ms から、16.7ms に余裕を残す値にした。
const MAX_PIXELS := 3_000_000.0


func _ready() -> void:
	get_window().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var root := get_window()
	root.scaling_3d_scale = scale_for(Vector2(root.size))


## 3D を縮めて描く比率（1 なら縮めない）。
static func scale_for(pixels: Vector2) -> float:
	var area := pixels.x * pixels.y
	return 1.0 if area <= MAX_PIXELS else sqrt(MAX_PIXELS / area)
