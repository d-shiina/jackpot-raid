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
## このシリーズを落とすボス（EnemyData.id）。ボス報酬の装備はこのシリーズを優先する。
@export var boss_ids: Array[StringName] = []
