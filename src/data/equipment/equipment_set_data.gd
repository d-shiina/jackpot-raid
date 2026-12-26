class_name EquipmentSetData
extends Resource
## 装備シリーズ（data/equipment/sets/*.tres）。同じシリーズの装備数で効果が発動する（2 / 3 / 5 部位、下位は累積）。

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
## 部位数ごとの効果。bonus_counts[i] 部位以上で bonus_effects[i] が効く。
@export var bonus_counts: PackedInt32Array = PackedInt32Array([2, 3, 5])
@export var bonus_effects: Array[Resource] = []
## 画面用の説明（bonus_counts と同じ並び）。
@export var bonus_texts: PackedStringArray = PackedStringArray()
## このシリーズのボスが落とす素材の ID（永続の制作に使う）。
@export var material_id: StringName = &""
## この主人公で遊ぶときだけ選べる（鍛冶屋のシリーズ変更）。空なら誰でも。
@export var hero: StringName = &""
@export_group("覚醒（7 章）")
## 真覚醒（同じシリーズ 5 部位・全部位が最大強化）。
@export var true_awaken_effects: Array[Resource] = []
@export var true_awaken_text: String = ""
## 融合覚醒（3 部位 + 2 部位）の主（3 部位側）と副（2 部位側）の効果。融合覚醒 = 主 A + 副 B。
@export var fusion_main_effects: Array[Resource] = []
@export var fusion_main_text: String = ""
@export var fusion_sub_effects: Array[Resource] = []
@export var fusion_sub_text: String = ""

## 真覚醒・融合覚醒の戦い方。
@export var style: AwakenStyleData

## このシリーズを落とすボス（EnemyData.id）。ボス報酬の装備はこのシリーズを優先する。
@export var boss_ids: Array[StringName] = []
