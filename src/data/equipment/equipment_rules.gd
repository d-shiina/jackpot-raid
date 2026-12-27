class_name EquipmentRules
extends Resource
## 装備の調整値（data/equipment_rules.tres）。数値はすべて暫定。

@export_group("永続装備と段階的な覚醒（D-132）")
## 真なら、制作した装備は無くならず、5 部位すべてを付けてランを始める。セット効果と覚醒は幕の主を倒すたびに開く。
## 偽は以前の決まり（持ち込み 1 つ、部位を鍛えきると覚醒）。比較用に残してある。
@export var staged: bool = true
## ランの中で装備を手に入れ、付け替え、部位ごとに鍛えるか（以前の決まり）。
@export var manual_forge: bool = false
## 段階（0 = 1 幕、1 = 2 幕、2 = 3 幕）ごとの、効くセット効果の部位数の上限。
@export var stage_pieces: PackedInt32Array = PackedInt32Array([2, 3, 5])
## 部位の強化の上がり方: act（幕の主を倒すたび、全部位が growth_levels の段へ）/ wins（growth_wins 勝ごとに全部位 +1）/ none（上がらない）。
@export var growth: StringName = &"act"
@export var growth_levels: PackedInt32Array = PackedInt32Array([0, 1, 3])
@export var growth_wins: int = 5
## はじめから持っている装備。ほかを作っていない部位はこれが付く。
@export var starter_items: Array[StringName] = [&"shrine_cabinet", &"iron_lever", &"sword_button", &"stone_button", &"heart_button"]
## キャラクターごとに保存できる編成の数。
@export var preset_count: int = 3

@export_group("ランの中の強化（以前の決まり）")
## 部位強化の最大段階。
@export var max_upgrade: int = 3
## 覚醒に必要な、各部位の強化段階（試作の比較用。いまの決まりは最大の 3）。
@export var awaken_level: int = 1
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
## 永続装備のランで得る数（作った装備は無くならないので、そのぶん多めに集まる）。
@export var staged_boss_material: int = 2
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
