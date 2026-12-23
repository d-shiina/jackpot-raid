class_name ResonanceRules
extends Resource
## 縦役（共鳴）と複合役の調整値（data/resonance.tres）。判定は ResonanceJudge、反映は Battle.resonate。

## ラインのビット。横（上・中・下）、斜め（右下がり・右上がり）、縦（左・中央・右）。
const TOP := 1
const CENTER := 2
const BOTTOM := 4
const DIAG_DOWN := 8
const DIAG_UP := 16
const VERTICAL := 32   # << リール番号

@export var effects: Array[ResonanceEffect] = []
## 複合役。並びが優先順で、同じ絵柄には先に条件を満たした 1 つだけが効く。
@export var formations: Array[FormationData] = []

@export_group("PERFECT 共鳴")
## 共鳴の強さに足す（%）。50 = 1.5 倍。
@export var perfect_add_percent: int = 50
@export var perfect_mana: int = 1

@export_group("ワイルド")
## 縦役で通常の絵柄の代わりになれるワイルドの枚数。これより多ければワイルドの共鳴になる。
@export var vertical_max_wild: int = 1
## FULL BOARD に含まれてよいワイルドの枚数（9 マスの合計）。
@export var full_max_wild: int = 1

@export_group("上限")
## 共鳴で得る魔力（1 ターン）、共鳴による回復（1 ターン、最大 HP の %）、ゴールド（1 戦闘、+%）、RUSH のストック（1 戦闘）。
@export var mana_turn_cap: int = 3
## 偽なら縦役と複合役を判定しない（入れる前との比較・調査用）。
@export var enabled: bool = true
@export var heal_turn_cap_percent: int = 30
@export var gold_battle_cap: int = 40
## ドクロの共鳴のレリックで増える攻撃力の上限（1 戦闘、%）。
@export var rage_battle_cap: int = 50
@export var rush_stock_battle_cap: int = 2
## 同じ戦闘で n 回目の FULL BOARD の報酬の強さ（%）。最後の値がそれ以降も続く。
@export var full_repeat_percent: PackedInt32Array = PackedInt32Array([100, 70, 50])


func effect_of(symbol: StringName) -> ResonanceEffect:
	for e in effects:
		if e.symbol == symbol:
			return e
	return null


## 有効ラインのビット。段の並びで決める（ファイルの順番には依存しない）。形の決まっていないラインは 0（本数だけ数える）。
static func line_bit(line: Payline) -> int:
	match Array(line.rows):
		[-1, -1, -1]: return TOP
		[0, 0, 0]: return CENTER
		[1, 1, 1]: return BOTTOM
		[-1, 0, 1]: return DIAG_DOWN
		[1, 0, -1]: return DIAG_UP
	return 0


## 成立しているラインの組から、いちばん上の複合役を 1 つだけ選ぶ。無ければ null。
func formation_for(mask: int, lines: int, is_full: bool) -> FormationData:
	if lines < 2 and not is_full:
		return null
	for f in formations:
		if f.matches(mask, lines, is_full):
			return f
	return null


func full_repeat(count: int) -> int:
	return full_repeat_percent[clampi(count, 0, full_repeat_percent.size() - 1)]
