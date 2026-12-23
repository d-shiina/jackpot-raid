class_name ReactionCue
extends Resource
## 吹き出しの出る場面 1 つ。言葉と形は tools/data/gen_reactions.py の表で直す。

## 吹き出しの形: TALK = 丸い吹き出し / SHOUT = とげのある叫び / MUTTER = もくもくした小声。
enum Shape { TALK, SHOUT, MUTTER }

@export var id: StringName
@export var shape: Shape = Shape.TALK
## 文字を赤くして大きく出すか（大当たりなど）。
@export var hot: bool = false
## 大きいほど優先。出ている吹き出しより低い場面は出さない。
@export var priority: int = 1
## 出しておく秒。
@export var hold: float = 1.0
## 同じ人が同じ場面でもう一度しゃべるまでの秒。
@export var cooldown: float = 0.0
## キャラクターの id → 言葉の候補。&"" はだれでも使う言葉。
@export var lines: Dictionary[StringName, PackedStringArray] = {}


func lines_for(character: StringName) -> PackedStringArray:
	return lines.get(character, lines.get(&"", PackedStringArray()))
