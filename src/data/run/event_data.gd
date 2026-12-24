class_name EventData
extends Resource
## マップの「？」で起きる出来事 1 つ（data/events/*.tres）。選択肢ごとの効果は値の組み合わせで表す。
##
## options の 1 要素: { label, description, effects: {...}, chance?: 成功率 %, fail?: {...}, cost_gold?: 必要なゴールド }
## effects のキー（RunState._apply_effects）:
##   gold: 増減 / hp: 増減 / heal_percent: 最大 HP の % 回復 / max_hp: 最大 HP の増減
##   relic: &"random" / &"rare"（レリックを 1 つ得る） / reel_op: &"remove" / &"upgrade" / &"add_special" / &"enchant"
##     / &"add_symbol" / &"exchange" / &"evolve"（いまのリールで進化できる絵柄が無ければ強化になる）
##   rare_op: &"duplicate" など（レア改造を 1 つ。施せる場所が無ければ強化になる）
##   equipment: &"random" / &"rare"（装備を 1 つ得る） / forge: いちばん段階の低い部位を n 段鍛える
##   setting: 設定の増減 / text: 結果の文 / next: 続きの場面の id（結果を出さず、その場面へ進む）
## 文と数値は tools/data/gen_events.py の表で直す。

@export var id: StringName
@export var title: String = ""
@export_multiline var text: String = ""
## 起きる幕（空ならどの幕でも）。
@export var acts: PackedInt32Array = PackedInt32Array()
## 続きの場面（next でだけ開く。マスの抽選には入らない）。
@export var page: bool = false
@export var options: Array[Dictionary] = []
