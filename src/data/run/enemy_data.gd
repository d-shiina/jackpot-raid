class_name EnemyData
extends Resource
## 敵 1 種類の定義（data/enemies/*.tres、docs/RUN_SYSTEM.md 4 章）。

@export var id: StringName
@export var display_name: String = ""
## normal / elite / boss
@export var tier: StringName = &"normal"
## 出てくる幕（1 始まり）。
@export var acts: PackedInt32Array = PackedInt32Array([1])
@export var max_hp: int = 100
## 行動の並び（順に繰り返す）。
@export var actions: Array[EnemyActionData] = []
## 最初の行動を並びのどこから始めるか、ランの乱数で決める。
@export var start_random: bool = false
## 戦闘開始時のブロック。
@export var start_block: int = 0
## 倒したときのゴールド（この範囲で抽選）。
@export var gold_min: int = 10
@export var gold_max: int = 20

@export_group("固有能力（docs/ENEMIES.md）")
## 固有能力の種類（EnemyTraits の分岐。&"" なら無し）と、その数値。
@export var trait_id: StringName = &""
@export var trait_params: Dictionary = {}
## 画面に出す名前・説明・対処のしかた。
@export var trait_name: String = ""
@export_multiline var trait_text: String = ""
@export_multiline var counter_text: String = ""
## 行動の選び方。rotation = 並びどおり / weighted = 条件と重みで選ぶ。
@export var pattern: StringName = &"rotation"
## HP がこの割合（%）以下で第 2 段階。0 なら無し。段階が変わると行動の並びも替わる（空なら同じ）。
@export var phase_hp_percent: int = 0
@export var phase_actions: Array[EnemyActionData] = []
## 弱点の役。ダメージとブレイク値が増える。
@export var weak_roles: Array[StringName] = []
## ブレイクゲージの長さ。0 ならブレイクしない。
@export var break_max: int = 0
## 状態異常の効きにくさ { 状態: % }（100 で無効）。
@export var status_resist: Dictionary = {}
## 部位・核（{ id, name, hp_percent, weak }）。
@export var parts: Array[Dictionary] = []

@export_group("報酬と変異（docs/ENEMIES.md 9〜12 章）")
## 付いている変異（MutationData.id）。定義では空で、出会ったときの複製に入る。
@export var mutations: Array[StringName] = []
## 乱入してくるレア敵か。
@export var rare: bool = false
## このターン数だけ行動すると逃げる（0 なら逃げない）。
@export var flee_turns: int = 0
## 落とす素材と、その確率（%）。
@export var material: StringName = &""
@export var material_percent: int = 0
## 倒したときの特別な報酬（レア敵）。{ relic / relic_choice / equipment: 数, heal: % }
@export var spoils: Dictionary = {}
## 幕の主だけ: マップの予兆に添える、筐体の短いひとこと。
@export_multiline var omen: String = ""
## 図鑑の読み物。
@export_multiline var lore: String = ""

@export_group("見た目（表示側）")
## 3D モデル（assets/models/enemies/<名前>.glb）。無ければ石の番人を、色・大きさ・発光色で見分けて使う。
@export var model: StringName = &"stone_guardian"
@export var tint: Color = Color(1, 1, 1)
@export var scale: float = 1.0
@export var glow: Color = Color(0, 0, 0, 0)
@export_multiline var description: String = ""


## GameRules の旧形式（enemy_intent_kinds / enemy_intent_values）から作る。従来の 1 戦用。
static func from_rules(rules: GameRules) -> EnemyData:
	var e := EnemyData.new()
	e.id = &"legacy"
	e.display_name = rules.enemy_name
	e.max_hp = rules.enemy_max_hp
	for i in rules.enemy_intent_kinds.size():
		var v: int = rules.enemy_intent_values[i] if i < rules.enemy_intent_values.size() else 0
		e.actions.append(EnemyActionData.make(rules.enemy_intent_kinds[i], v))
	return e
