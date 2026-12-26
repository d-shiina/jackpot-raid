class_name BattleRelicData
extends Resource
## 戦闘・役の判定に効くレリック 1 種類（data/relics/battle/*.tres）。効果は値の組み合わせで表す。
## RUSH 用（RushRelicData）・時間干渉用（TimeRelicData）と並ぶ 3 つ目の種類。足し込み先は BattleModifiers。

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""

@export_group("役の成立条件（GAME_DESIGN.md D-016）")
## 通常役が何個そろえば成立するか（3 = 通常。2 = 3 つのうち同じ絵柄が 2 つで成立）。ボーナス役には効かない。
@export_range(0, 3) var min_match: int = 0
## ワイルドとして扱う絵柄（裏切りの仮面: ドクロ）。そのラインの役は残りの絵柄で決まる。
@export var extra_wild_symbols: Array[StringName] = []
## 中央リールの中段のコマが、すべての通常役を兼ねる。
@export var center_wild: bool = false
## 判定のとき、右リールの 3 コマを左リールと同じものとして扱う（盤面の変換）。
@export var copy_left_to_right: bool = false

@export_group("倍率")
## 斜めのライン（段がそろっていないライン）の効果（%）。300 = 3 倍。0 は変化なし。
@export var diagonal_line_percent: int = 0
## 絵柄ごとの効果の増減（%）。{ 絵柄: +% }
@export var role_power_bonus: Dictionary = {}
## 宝石 1 段階の与ダメージ増加に足す（%）。
@export var gem_bonus_add: int = 0
## 敵へのダメージに足す（%）。
@export var attack_bonus_percent: int = 0
## 目押しが PERFECT だったリールの効果に足す（%。通常役の効果の平均に入る）。
@export var perfect_effect_add: int = 0

@export_group("戦闘")
## 3 スピンの組み合わせの一撃に足す（%）。{ TurnComboData.id: +% }（作戦札）
@export var combo_strike_bonus: Dictionary = {}
## 最大 HP に足す（そのぶん回復もする）。
@export var max_hp_add: int = 0
## 戦闘開始時のブロック（最初の敵の行動まで残る）。
@export var start_block: int = 0
## 戦闘に勝ったあとの回復。
@export var heal_after_battle: int = 0
## 1 ターンの回転権に足す。
@export var spins_per_turn_add: int = 0
## 防御回転の基礎ブロックに足す。
@export var guard_block_add: int = 0
## ドクロの自傷ダメージに足す（負で軽減）。
@export var skull_self_damage_add: int = 0

@export_group("共鳴（縦役）・複合役")
## 共鳴（縦役）の強さに足す（%）。PERFECT 共鳴の +50% などと足し算。
@export var resonance_power_add: int = 0
## 同じ回転で共鳴が 2 つ以上そろうと、威力がこの値の追撃。
@export var twin_strike_power: int = 0
## CROSS が成立したときに得る魔力（共鳴の魔力と同じ上限に数える）。
@export var cross_mana: int = 0
## 雷の共鳴に続く追加の雷撃（共鳴の威力の %）。
@export var bolt_resonance_chase: int = 0
## ハートの共鳴であふれた回復を、ブロックに変える割合（%）。
@export var heart_overflow_block: int = 0
## ドクロの共鳴で HP を払うたび、この戦闘の攻撃力に足す（%。上限は ResonanceRules）。
@export var skull_rage_percent: int = 0
## 1 戦闘に 1 回、複合役が成立すると追加の回転を 1 つ得る。
@export var formation_free_spin: bool = false
## リール編集で、共鳴にできる場所を強調する。
@export var resonance_sight: bool = false
## このレリックが品ぞろえに混ざる条件: リールに、この絵柄の共鳴になる場所があること（&"any" はどの絵柄でも。空なら条件なし）。
## 縦役を育てていないランで、効果の出ないレリックが選択肢をふさぐのを防ぐ。
@export var needs_vertical: StringName = &""

@export_group("遊び方を変えるもの（セット効果、D-131）")
## ハートの役が揃った通常の回転で得る魔力。
@export var heart_mana: int = 0
## 必殺技を使っても、次に要る魔力が増えない。
@export var ultimate_flat_cost: bool = false
## 必殺技の威力に足す（%）。
@export var ultimate_power_percent: int = 0
## 盾の役が、ブロックの代わりにこの割合（%）の回復になる（0 なら通常どおり）。
@export var shield_eat_percent: int = 0

@export_group("ラン")
## 戦闘で得るゴールドに足す（%）。
@export var gold_percent: int = 0
## ショップの値段の増減（%）。-20 = 2 割引。
@export var shop_price_percent: int = 0
