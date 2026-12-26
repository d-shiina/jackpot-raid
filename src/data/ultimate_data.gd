class_name UltimateData
extends Resource
## 必殺技。魔力を払って予約し、ターンの最後の攻撃として 1 回だけ出る。目押しの出来は威力に関わらない。

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
## 見せ方の種類（BattlePresenter / PartyStage）。&"blade" = 連続斬り、&"meteor" = 詠唱と隕石、&"gun" = 連射。
@export var style: StringName = &"blade"

@export_group("魔力")
@export var cost: int = 5
## 同じ戦闘で使うたびに増える魔力（上限は魔力の最大値）。
@export var cost_step: int = 2

@export_group("威力")
## どの役の攻撃として扱うか（弱点・役の効果の増加・ブレイク値）。
@export var role: StringName = &"sword"
## 1 発の威力と回数。
@export var power: int = 10
@export var hits: int = 1
## 連撃の段階 1 つごとに増える回数。
@export var hits_per_chain: int = 0
## 狙った敵のほかの敵全員にも当てる割合（%）。0 なら狙った敵だけ（倒したら次の敵へ続く）。
@export var others_percent: int = 0
## 宝石 1 段階ごとに、宝石のふだんの倍率に加えて増える威力（%）と、その上限（%）。
@export var gem_percent: int = 0
@export var gem_cap_percent: int = 0
## 当たった敵にためるブレイク値（1 発ごと）。
@export var break_points: int = 0

## 味方全員（自分も含む）の回復とブロック（武器「祈りの杖」）。
@export var party_heal: int = 0
@export var party_block: int = 0
## 放ったあと、自分だけが得るブロック（魔法使いの「星の障壁」）。敵の攻撃の前に張られる。
@export var self_block: int = 0


## SpinAction に載せる確定した値。ほかの端末にもこのまま送るので、数値と文字だけにする。
func pack(chain: int, spread: int = 0) -> Dictionary:
	return {"id": id, "name": display_name, "style": style, "role": role, "power": power, "hits": hits + hits_per_chain * chain,
		"others": others_percent if spread <= 0 else mini(others_percent + spread, 100), "gem": gem_percent, "gem_cap": gem_cap_percent, "break": break_points, "chain": chain,
		"heal": party_heal, "block": party_block, "ward": self_block}
