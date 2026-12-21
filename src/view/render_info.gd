class_name RenderInfo
extends RefCounted
## レンダラーごとの差を吸収する小さなヘルパー。


## 2D キャンバスがリニア色空間（HDR 2D）で合成されているか。
## Forward+ / Mobile で HDR 2D が有効なとき true。Compatibility では HDR 2D が
## 効かず sRGB のまま合成されるため false（Godot 4.8 で実測）。
static func linear_canvas(viewport: Viewport) -> bool:
	return viewport.use_hdr_2d and RenderingServer.get_current_rendering_method() != "gl_compatibility"
