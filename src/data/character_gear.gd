class_name CharacterGear
extends Resource
## キャラクター専用の永続の装備 1 つ（武器か心得。docs/CHARACTERS.md）。
## 数値の成長は付けない。固有能力・必殺技の形を変え、得るものと失うものがある（決定 D-069）。
## 値は tools/data/gen_characters.py の表から作る。

const WEAPON := &"weapon"
const CREED := &"creed"

@export var id: StringName
## 使えるキャラクター。空なら全員。
@export var hero: StringName = &""
@export var slot: StringName = WEAPON
@export var display_name: String = ""
@export var gain_text: String = ""
@export var cost_text: String = ""
## 達成条件 { 項目: 値 }。空なら最初から持っている。判定は CharacterGearTable.earned。
@export var unlock: Dictionary = {}
@export var unlock_text: String = ""
## 固有能力・必殺技で置き換える値 { CharacterAbility / UltimateData の変数名: 値 }。
@export var ability: Dictionary = {}
@export var ultimate: Dictionary = {}
## 心得: { kind, percent }。計算は CharacterState.creed_percent。
@export var creed: Dictionary = {}


func fits(p_hero: StringName) -> bool:
	return hero == &"" or hero == p_hero
