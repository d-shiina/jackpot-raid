class_name PlayerPortrait
extends TextureRect
## いま選ばれているプレイヤーキャラクターの顔。キャラクターを切り替えると一緒に替わる（PlayerCharacter3D.cycle）。

var data: CharacterData:
	set(value):
		data = value
		texture = value.portrait if value != null else null


func _ready() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_to_group(PlayerCharacter3D.GROUP)
	data = load(PlayerCharacter3D.ROSTER[PlayerCharacter3D.selected])
