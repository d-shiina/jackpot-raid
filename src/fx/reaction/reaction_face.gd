class_name ReactionFace
extends RefCounted
## 吹き出しの中の絵。リールの絵柄と同じ判子風の、古代の仮面（tools/art/build_reaction_icons.py で作る）。

const FACES: Dictionary[StringName, Texture2D] = {
	&"smile": preload("res://assets/art/reactions/smile.png"),
	&"joy": preload("res://assets/art/reactions/joy.png"),
	&"star": preload("res://assets/art/reactions/star.png"),
	&"flat": preload("res://assets/art/reactions/flat.png"),
	&"sad": preload("res://assets/art/reactions/sad.png"),
	&"worry": preload("res://assets/art/reactions/worry.png"),
	&"pain": preload("res://assets/art/reactions/pain.png"),
	&"fight": preload("res://assets/art/reactions/fight.png"),
	&"aside": preload("res://assets/art/reactions/aside.png"),
	&"glance": preload("res://assets/art/reactions/glance.png"),
	&"gasp": preload("res://assets/art/reactions/gasp.png"),
	&"shock": preload("res://assets/art/reactions/shock.png"),
}


## at を中心に、半径 r の仮面を描く。
static func draw(on: CanvasItem, kind: StringName, at: Vector2, r: float) -> void:
	on.draw_texture_rect(FACES[kind], Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false)
