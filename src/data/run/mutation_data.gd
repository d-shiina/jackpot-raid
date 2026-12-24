class_name MutationData
extends Resource
## 敵の変異 1 種（docs/ENEMIES.md 9 章）。効果は EnemyMutations が id で分ける。数値は params。

@export var id: StringName
## 名前の前に付ける短い言葉（「狂暴な」など）と、一覧に出す名前。
@export var prefix: String = ""
@export var display_name: String = ""
@export_multiline var text: String = ""
@export_multiline var counter_text: String = ""
@export var params: Dictionary = {}
## 出やすさ、出始める幕、必要な敵の数。
@export var weight: int = 10
@export var min_act: int = 1
@export var min_enemies: int = 1
## いっしょには付かない変異。
@export var excludes: Array[StringName] = []
## 見た目: オーラの色と、画面に出す印。
@export var aura: Color = Color(1, 1, 1)
@export var icon: StringName = &"skull"


func param(key: StringName, fallback: int = 0) -> int:
	return int(params.get(key, fallback))
