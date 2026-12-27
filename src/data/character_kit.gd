class_name CharacterKit
extends Resource
## プレイヤーキャラクター 1 人ぶんの性能（docs/CHARACTERS.md）。ロジック層だけで使えるよう、見た目（CharacterData）とは分けてある。
## 効果はすべて値の組み合わせで表す。新しいキャラクターは tools/data/gen_characters.py の表に足せば作れる。

const DIR := "res://data/characters/kits/"
const DEFAULT := &"explorer"

@export var id: StringName
@export var job: String = ""
@export var difficulty: int = 1
@export_group("能力")
@export var max_hp: int = 60
## 役ごとの効果の増減（%）。レリック・装備・シナジーと同じ段で足す（NetProfile でほかの端末にも届く）。
@export var role_power: Dictionary[StringName, int] = {}
## 初期リール（左・中央・右）。空なら共通の配列（data/slot_config.tres）。
@export var strips: Array[ReelStrip] = []
@export var ability: CharacterAbility
@export var ultimate: UltimateData
## 選んだ心得 { kind, percent }（with_gear が入れる。{} なら無し）。
var creed: Dictionary = {}
@export_group("選択画面の説明")
@export var favored: Array[StringName] = []
@export var build_name: String = ""
@export_multiline var build_text: String = ""
@export_multiline var perfect_text: String = ""
@export_multiline var play_text: String = ""


## 無ければ null。id は通信やセーブからも来るので、英数字だけを通す。
static func load_id(p_id: StringName) -> CharacterKit:
	if p_id == &"" or not String(p_id).is_valid_ascii_identifier():
		return null
	var path := DIR + String(p_id) + ".tres"
	return load(path) as CharacterKit if ResourceLoader.exists(path) else null


## 武器と心得を重ねた写し。もとの性能は変えない。
func with_gear(weapon: CharacterGear, p_creed: CharacterGear) -> CharacterKit:
	var k: CharacterKit = duplicate()
	k.creed = p_creed.creed if p_creed != null and p_creed.fits(id) else {}
	if weapon == null or not weapon.fits(id):
		return k
	if not weapon.ability.is_empty() and ability != null:
		k.ability = ability.duplicate()
		_put(k.ability, weapon.ability)
	if not weapon.ultimate.is_empty() and ultimate != null:
		k.ultimate = ultimate.duplicate()
		_put(k.ultimate, weapon.ultimate)
	return k


static func _put(to: Resource, values: Dictionary) -> void:
	for key: String in values:
		var v: Variant = values[key]
		if key == "chain_percent":
			v = PackedInt32Array(v)
		elif key == "mana_roles":
			var list: Array[StringName] = []
			list.assign(v)
			v = list
		elif key == "art_values":   # 回し方は、変える値だけを重ねる
			v = (to.get(key) as Dictionary).merged(v, true)
		to.set(key, v)


## base の配列だけをこのキャラクターのものに替えた設定。
func config_from(base: SlotConfig) -> SlotConfig:
	if strips.is_empty():
		return base
	var c: SlotConfig = base.duplicate()
	c.strips = strips
	return c
