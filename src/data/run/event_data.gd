class_name EventData
extends Resource
## マップの「？」で起きる出来事 1 つ（data/events/*.tres）。選択肢ごとの効果は値の組み合わせで表す。
##
## options の 1 要素: { label, description, effects: {...}, chance?: 成功率 %, fail?: {...}, cost_gold?: 必要なゴールド }
## effects のキー（RunState._apply_effects）:
##   gold: 増減 / hp: 増減 / heal_percent: 最大 HP の % 回復 / max_hp: 最大 HP の増減
##   relic: &"random" / &"rare"（レリックを 1 つ得る） / reel_op: &"remove" / &"upgrade" / &"add_special" / &"enchant"
##   setting: 設定の増減 / text: 結果の文

@export var id: StringName
@export var title: String = ""
@export_multiline var text: String = ""
## 起きる幕（空ならどの幕でも）。
@export var acts: PackedInt32Array = PackedInt32Array()
@export var options: Array[Dictionary] = []
