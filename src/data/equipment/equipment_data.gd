class_name EquipmentData
extends Resource
## 装備 1 個の定義（data/equipment/*.tres、docs/EQUIPMENT_SYSTEM.md 8.2）。
## 効果は既存のレリックの型（BattleRelicData / RushRelicData / TimeRelicData）をそのまま使う。
## 同じ値の組み合わせで効くので、効果の計算に装備専用の分岐は無い（RUSH の設定増減など「取得時に 1 回」の効果は装備では使わない）。

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
## cabinet / lever / button / core_board
@export var slot_kind: StringName = &"button"
## common / uncommon / rare / epic / legendary / cursed（出やすさ・色・演出の格だけ。効果の強さはデータで決める）
@export var rarity: StringName = &"common"
## シリーズ（単品・特殊装備は空）。
@export var set_id: StringName = &""
## この主人公で遊ぶときだけ出る（店・報酬・設計図・制作の一覧）。空なら誰でも。
@export var hero: StringName = &""
## 基本効果。
@export var base_effects: Array[Resource] = []
## 部位強化 +1 / +2 / +3 で加わる効果（段階ごと。下の段階の効果も累積する）。
@export var upgrade_effects: Array[Resource] = []
## upgrade_effects の各要素が何段目の効果か（upgrade_effects と同じ並び）。
@export var upgrade_levels: PackedInt32Array = PackedInt32Array()
## ユニーク活用型の覚醒（2 部位 + 2 部位 + この単品）で加わる効果。単品の装備だけ。
@export var unique_awaken_effects: Array[Resource] = []
@export var unique_awaken_text: String = ""
## 永続の制作に要る素材 { 素材 ID: 個数 }（空なら制作できない。ラン内の入手だけ）。
@export var recipe: Dictionary = {}

@export_group("見た目（表示側）")
@export var glow: Color = Color(0, 0, 0, 0)
@export var model: StringName = &""


## 強化段階 level のときに効く効果（基本＋段階 1〜level）。
func effects_at(level: int) -> Array[Resource]:
	var out: Array[Resource] = []
	out.append_array(base_effects)
	for i in upgrade_effects.size():
		var lv: int = upgrade_levels[i] if i < upgrade_levels.size() else i + 1
		if lv <= level:
			out.append(upgrade_effects[i])
	return out
