class_name CharacterAbility
extends Resource
## キャラクターの固有能力。使わない効果は空・0 のままにする。計算は CharacterState。
## RUSH の回転と運命解放中の回転では働かない（魔力が魔力を呼ぶ循環と、RUSH の倍率との掛け算を防ぐため）。

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""

@export_group("連撃: 同じターンの攻撃役の成立回数で攻撃力が上がる")
## 段階ごとの与ダメージの増加（%）。先頭が 1 段目。最後の値が上限。空なら連撃なし。
@export var chain_percent: PackedInt32Array = []
## ALL PERFECT の攻撃役で、余分に進む段階。
@export var chain_perfect_steps: int = 0
## そのターンの n 回目の攻撃役で得る魔力。先頭が 1 回目。
@export var chain_mana: PackedInt32Array = []

## 次のターンへ持ち越す連撃の段階（武器「双牙の剣」）。
@export var chain_carry: int = 0
## 雷の成立した回転ごとに、必殺技がほかの敵へ届く割合が増える（%。武器「避雷の杖」）。
@export var bolt_spread_percent: int = 0

@export_group("回し方（CharacterArt、docs/CHARACTER_PLAYSTYLES.md）")
## edge（剣気）/ chant（詠唱）/ magazine（弾倉）。空なら無し。
@export var art: StringName = &""
@export var art_name: String = ""
@export var art_values: Dictionary = {}

@export_group("縦役（共鳴）・複合役との相性")
## 得意な絵柄の共鳴に続く追撃（共鳴の威力の %）。
@export var chase_role: StringName = &""
@export var chase_percent: int = 0
## 攻撃役の複合役で、余分に進む連撃の段階。
@export var formation_chain_steps: int = 0
## PERFECT 共鳴 1 つで得る魔力（必殺技の準備）。共鳴の魔力の上限に数える。
@export var perfect_resonance_mana: int = 0
## 決まった絵柄の共鳴で、固有能力の魔力を追加で得る（固有能力と同じ 1 ターンの上限に数える）。
@export var resonance_mana: Dictionary[StringName, int] = {}
## 宝石の共鳴で、宝石の段階を足す。
@export var gem_resonance_stacks: int = 0
## 複合役が成立するたび、次の必殺技の威力に足す（%）と、その上限。
@export var formation_ultimate_percent: int = 0
@export var formation_ultimate_cap: int = 0

@export_group("魔力共鳴: 決まった役の成立で魔力を得る")
@export var mana_roles: Array[StringName] = []
## 成立したスピン 1 回で得る魔力と、ALL PERFECT だったときに足す魔力。
@export var mana_per_spin: int = 0
@export var mana_perfect_add: int = 0
## 1 ターンに共鳴で得られる魔力の上限（0 = 上限なし）。
@export var mana_turn_cap: int = 0
