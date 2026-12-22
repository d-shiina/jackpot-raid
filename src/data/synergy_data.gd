class_name SynergyData
extends Resource
## 隣接シナジー 1 種類の定義（data/synergies/*.tres）。同じリールの中で pattern の並びが隣り合うと、停止結果に関係なく常に効く。
## 効果は「部品」の組み合わせ（値）で表す。部品の合算は SynergyModifiers、戦闘での解決は SlotGame / Battle。
## 新しいシナジーは tres を 1 つ足すだけでよく、判定（SynergyDetector）は書き換えない。仕様: docs/REEL_CUSTOMIZATION.md

@export var id: StringName
@export var display_name: String = ""
## 効果の短い説明。数値は {キー} で書くと effect_text() が実際の値に置き換える（キーは下の効果の名前）。
@export var effect_template: String = ""
## 図鑑と一覧の並び順。
@export var order: int = 0
@export var color: Color = Color(1.0, 0.85, 0.4)

@export_group("成立条件")
## 隣り合う絵柄の並び（下のコマ → 上のコマ）。元の絵柄（役）で比べるので、特殊絵柄も元の絵柄として数える。
@export var pattern: Array[StringName] = []
## 逆順の並びでも成立するか。
@export var allow_reverse: bool = true
## 3 リール合計で、効果が重なる上限（1 リールにつき最大 1 回）。
@export_range(1, 3) var max_stacks: int = 2

@export_group("効果（1 つあたり）")
## 役の効果 +%。{ 役: % }。レリック・装備の role_power_bonus と同じ段で足し合わせる。
@export var role_power: Dictionary = {}
## 追加攻撃: follow_role の役で敵にダメージを与えたとき、follow_chance_bp（1/10000）の確率で、
## その役のダメージの follow_power_percent % を follow_symbol の攻撃として与える。
@export var follow_role: StringName = &""
@export var follow_chance_bp: int = 0
@export var follow_power_percent: int = 0
@export var follow_symbol: StringName = &""
## ハートなどで実際に回復した量の何 % をブロックとして得るか。
@export var heal_to_block_percent: int = 0
## ブロックで防いだダメージの何 % を反撃するか。
@export var counter_percent: int = 0
## 戦闘で得るゴールド +%。
@export var gold_percent: int = 0


## いちばん関係の深い役（おすすめ・図鑑の色分け用）。並びで最も多い絵柄。
func main_role() -> StringName:
	var best: StringName = &""
	for s in pattern:
		if best == &"" or pattern.count(s) > pattern.count(best):
			best = s
	return best


## 画面に出す効果の文。stacks: 重なった数。
func effect_text(stacks: int = 1) -> String:
	var values := {
		"role": 0, "chance": follow_chance_bp / 100 * stacks, "power": follow_power_percent * (stacks if follow_chance_bp >= 10000 else 1),
		"block": heal_to_block_percent * stacks, "counter": counter_percent * stacks, "gold": gold_percent * stacks,
	}
	for k in role_power:
		values.role = int(role_power[k]) * stacks
	return effect_template.format(values)
