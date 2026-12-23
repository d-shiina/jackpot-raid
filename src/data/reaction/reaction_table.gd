class_name ReactionTable
extends Resource
## 吹き出しの場面の一覧と、大きさ・位置・時間（data/reactions.tres）。見た目だけで、結果には関わらない。

@export var cues: Array[ReactionCue] = []

@export_group("大きさ（画面の高さ 1080 のとき）")
@export var font_size: int = 74
@export var hot_font_size: int = 92
@export_group("時間（秒）")
@export var pop_time: float = 0.16
@export var fade_time: float = 0.14
## 次の回転を始めたときに、前の回転の吹き出しが消えるまで。
@export var cut_time: float = 0.10
@export_group("条件")
## 主人公の HP がこの割合（%）以下なら「危ない」。
@export var danger_percent: int = 30
## 最大 HP のこの割合（%）以上を一度に受けたら痛がる。
@export var hurt_percent: int = 15
## 揃わなかった回転で、目押しの MISS が何本あれば「やらかし」とみるか（リーチと「狙え！」では 1 本でも）。
@export var blunder_reels: int = 2
## 何回続けてハズレたら、黙り込むか。
@export var miss_streak: int = 3


func find(id: StringName) -> ReactionCue:
	for c in cues:
		if c.id == id:
			return c
	return null
