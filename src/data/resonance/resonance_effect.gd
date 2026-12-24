class_name ResonanceEffect
extends Resource
## 絵柄 1 種類の、縦役（共鳴）と FULL BOARD の効果（docs/RESONANCE.md）。使わない効果は 0 のまま。
## 値は tools/data/gen_resonance.py の表から生成する。

@export var symbol: StringName
@export_multiline var description: String = ""

@export_group("共鳴（強さ % が掛かるもの）")
## 通常役の威力に対する攻撃・ブロックの割合（%）。雷は盤面の雷の数も掛かる。
@export var attack_percent: int = 0
@export var block_percent: int = 0
## 役の威力によらない攻撃。
@export var strike_power: int = 0
## 最大 HP に対する回復（%）。
@export var heal_percent: int = 0
## 戦闘後のゴールド（+%）。
@export var gold_percent: int = 0
## 次に成立する通常役の威力（+%）。重ならず、大きいほうだけが残る。
@export var next_role_percent: int = 0
## この回転の攻撃力（+%）。
@export var spin_attack_percent: int = 0

@export_group("共鳴（決まった量のもの）")
@export var self_damage: int = 0
@export var mana: int = 0
## RUSH 中ならストック、通常時なら次の RUSH の突入時のストック。
@export var rush_stock: int = 0

@export_group("FULL BOARD")
@export var full_attack: int = 0
## 狙っていない敵へ届く割合（%）。
@export var full_others_percent: int = 50
@export var full_block: int = 0
@export var full_heal_percent: int = 0
@export var full_gem: int = 0
@export var full_gold_percent: int = 0
@export var full_self_damage: int = 0
@export var full_mana: int = 0
