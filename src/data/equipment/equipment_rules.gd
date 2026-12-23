class_name EquipmentRules
extends Resource
## 装備の調整値（data/equipment_rules.tres）。数値はすべて暫定。

## 部位強化の最大段階。
@export var max_upgrade: int = 3
## 覚醒に必要な、各部位の強化段階（試作の比較用。いまの決まりは最大の 3）。
@export var awaken_level: int = 3
## 部位強化の費用（ゴールド）。[+1 にする, +2 にする, +3 にする]
@export var upgrade_gold: PackedInt32Array = PackedInt32Array([60, 90, 130])
## 装備のスロット（並びは効果の適用順。EQUIPMENT_SYSTEM.md 8.3: 筐体 → 基板 → レバー → 左 → 中 → 右）。
@export var slots: Array[StringName] = [&"cabinet", &"core_board", &"lever", &"button_left", &"button_center", &"button_right"]
## 部位強化の対象になるスロット（魔導基板は対象外、U-119）。
@export var upgradable_slots: Array[StringName] = [&"cabinet", &"lever", &"button_left", &"button_center", &"button_right"]
## ラン開始時に必ず付いている筐体（U-131）。
@export var starter_cabinet: StringName = &"shrine_cabinet"
## 強敵の報酬で装備が出る確率（%）。
@export var elite_drop_percent: int = 60
## ボスの報酬で装備を選べる数（そのボスのシリーズを優先）。
@export var boss_choices: int = 3
## ショップに並ぶ装備の数。
@export var shop_count: int = 1
## レアリティごとの値段。
@export var price: Dictionary = {&"common": 90, &"uncommon": 130, &"rare": 180, &"epic": 240, &"legendary": 320, &"cursed": 150}
## レアリティごとの出やすさ。
@export var rarity_weights: Dictionary = {&"common": 40, &"uncommon": 32, &"rare": 18, &"epic": 8, &"legendary": 2, &"cursed": 6}
## ボスを倒したときに得る素材の数（永続）。
@export var boss_material: int = 1
## シリーズを持たないボスが落とす素材。
@export var default_material: StringName = &"moth_dust"
## エンチャント覚醒（全 5 部位が最大強化）で、型に関係なく加わる効果。
@export var enchant_awaken_effects: Array[Resource] = []
@export var enchant_awaken_text: String = ""
## 鍛冶屋（ショップ）でのシリーズ変更の値段（U-121。ラン内だけ）。
@export var series_change_gold: int = 80
## 持ち込みなしで始めたランの、ボス素材の追加数（U-129）。
@export var no_bring_material_bonus: int = 1
## 素材の表示名。
@export var material_names: Dictionary = {}
## ふつうの敵をこの回数倒すたびに、その素材を使う設計図を 1 つ得る（強敵・ボス・レア敵は毎回）。
@export var blueprint_kills: int = 3
## 休憩の「部位を鍛える」で上がる段階。
@export var rest_upgrade_levels: int = 1
## 持ち込みなしでランを始めたときの、レア装備の候補数（7B.2 B）。
@export var no_bring_choices: int = 3


func slot_kind_of(slot: StringName) -> StringName:
	if String(slot).begins_with("button_"):
		return &"button"
	return slot
