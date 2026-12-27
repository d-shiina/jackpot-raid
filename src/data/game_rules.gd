class_name GameRules
extends Resource
## 役・抽選・目押し・戦闘の調整値（暫定）。結果に効く値はすべてここに置く。数値はすべて整数。

@export_group("内部抽選")
## ボーナス役の絵柄。レバーオン時の内部抽選で成立したときだけ有効ラインに揃う（未成立なら蹴飛ばす）。
## 抽選の確率は data/bonus_lottery.tres（BonusLotteryRules）。
@export var bonus_symbols: Array[StringName] = [&"bar", &"seven", &"rainbow_seven"]
## 旧仕様の「大当たり」の絵柄（赤 7）。F3 の強制成立などで使う。
@export var jackpot_symbol: StringName = &"seven"
## 旧仕様の大当たり確率（未使用。内部抽選は BonusLotteryRules に移った）。
@export var jackpot_odds: int = 10
## 何の代わりにもなる絵柄（大当たり絵柄の代わりにはならない）。
@export var wild_symbol: StringName = &"wild"
## 同時成立の倍率に数えるラインの、ワイルドの枚数の上限（D-128）。これより多いラインも、役としては成立する。
@export var line_bonus_max_wild: int = 2
## 役にならない絵柄。
@export var blank_symbol: StringName = &"blank"

## 通常の絵柄（剣・盾など）を引き込んでくれる最大コマ数。大きいほど揃いやすい。大当たり絵柄は常に最大滑りまで引き込む。
@export_range(0, 4) var assist_slip: int = 2
## フォロー役: 刻印した絵柄がもう揃わないときに、ほかの役を引き込んでくれる最大コマ数（D-111）。assist_slip 以下なら働かない。
@export_range(0, 4) var follow_slip: int = 4
## 内部成立中のボーナス絵柄を引き込む最大コマ数。-1 なら最大滑り（SlotConfig.max_slip）まで。
## 検証用（引き込みの影響を分けて測る。tools/sim/aim_sim.gd）。本番は -1。
@export_range(-1, 4) var bonus_pull_slip: int = -1

@export_group("目押し判定")
## 目押しの評価の幅。入力した瞬間の位置と、狙った絵柄（マーキング）の中心との距離（1 コマ = 1000mk）で決める。
## 中心の前後で対称。滑り・止まった絵柄・内部成立は使わない。距離がこの値以下なら PERFECT / GREAT / GOOD、超えたら MISS。
## ボーナスの報酬の判定だけは、これまでどおり止まった絵柄との距離をこの幅で測る（SlotGame の stop_grade）。
## 暫定 ±500 / ±1000 / ±1500mk（U-501、2026-12-21 の人間の指示。旧 ±50 / ±150 / ±300）。
## 判定は評価だけで、絵柄が揃うかどうか（滑り制御・役判定）とは分けたまま。
@export var aim_window_mk: PackedInt32Array = PackedInt32Array([500, 1000, 1500])
## 設定で選べる PERFECT の幅（%）。100 が aim_window_mk そのまま。広げたぶんの距離を GREAT と GOOD にも同じだけ足す（docs/AIM_TUNING.md 4 章）。
@export var aim_window_choices: PackedInt32Array = PackedInt32Array([100, 120, 130, 150])
## 連続 PERFECT で次のリールの幅に足す量（%）。並びは 1 本目・2 本目・3 本目。設定で入れたときだけ使う。中心の位置は動かさない。
@export var aim_chain_percent: PackedInt32Array = PackedInt32Array([0, 15, 30])
## 狙いが決まっていない回転の幅。いちばん近いコマの中心との距離で決める。どのコマでもよいので距離は最大 500mk しかなく、
## 上の幅を使うと全部 PERFECT になる。適当に押したときの割合と通常役の倍率が、修正前と同じくらいになる値（docs/DECISIONS.md D-046）。
@export var aim_window_free_mk: PackedInt32Array = PackedInt32Array([135, 270, 400])
@export var aim_grade_names: PackedStringArray = PackedStringArray(["PERFECT", "GREAT", "GOOD", "MISS"])
## 通常役の効果（%）。[PERFECT, GREAT, GOOD, MISS]。
@export var aim_effect_percent: PackedInt32Array = PackedInt32Array([150, 125, 100, 100])
## 狙い撃ち: 刻印した絵柄を PERFECT で止めたのに、その役が揃わなかった回転でも出る、その役 1 ライン（中段）ぶんの効果（%）。
## 並びは PERFECT だったリールの数（0〜3 本）。3 本なら役が成立した回転として数える（連撃・組み合わせ・魔力）。docs/FATE_RELEASE.md 8 章。
@export var snipe_percent: PackedInt32Array = PackedInt32Array([0, 0, 50, 100])
## 3 リールの集計。通常役の効果 = 3 リールの効果の平均。ボーナスの判定 = 3 リールのうち最も悪い判定。
## （提案。docs/SLOT_SPEC.md 7 章）
## 旧仕様: 滑りコマ数（0〜4）ごとの倍率（%）。互換のために残す（grade_percent / grade_name）。
@export var grade_percent_by_slip: PackedInt32Array = PackedInt32Array([200, 150, 100, 75, 50])
@export var grade_name_by_slip: PackedStringArray = PackedStringArray(["PERFECT", "GREAT", "GOOD", "GOOD", "MISS"])

@export_group("役の効果")
## 絵柄ごとの基本値。剣=ダメージ、盾=ブロック、ハート=回復、雷=1個あたりのダメージ、
## ドクロ=ダメージ、宝石=倍率段階、紅の環=ダメージ、ワイルド=ダメージ。
@export var role_power: Dictionary = {
	&"sword": 6, &"shield": 6, &"heart": 5, &"bolt": 3, &"skull": 14, &"gem": 1, &"seven": 40, &"wild": 12,
	&"bar": 20, &"rainbow_seven": 60,
}
## 追撃の剣: 1 ターンに数える「先に成立した回数」の上限。
@export var chase_cap: int = 3
## 電力: たまると敵全体へ放電する量と、電力 1 あたりの放電の威力（雷の強化・宝石が乗る）。
@export var volt_cap: int = 6
@export var volt_power: int = 7
## 感電で付ける脆弱が続くターン数。
@export var shock_turns: int = 2
## ドクロ成立時に自分が受けるダメージ。
@export var skull_self_damage: int = 4
## 宝石1段階あたりの与ダメージ増加（%）。戦闘中ずっと残る。
@export var gem_bonus_percent: int = 25
## 宝石の与ダメージ増加の上限（%）。1 ターン 3 回転で積みやすくなったため（U-210 の提案どおり +200%）。0 で上限なし。
@export var gem_bonus_cap_percent: int = 200

@export_group("戦闘")
## 1 ターンに回せる回数。使い切ると敵が 1 回行動する。
@export_range(1, 9) var spins_per_turn: int = 3
@export var player_max_hp: int = 60
@export var enemy_name: String = "宵の番人"
## 1 ターン 3 スピン制に合わせた暫定値（2026-12-21、tools/sim/sim_battle.gd の試算で、狙わずに止める打ち手の撃破率が 4 割強）。
@export var enemy_max_hp: int = 210
## 敵の行動の並び（順に繰り返す）。attack = 攻撃、guard = ブロック。
@export var enemy_intent_kinds: Array[StringName] = [&"attack", &"attack", &"guard", &"attack"]
@export var enemy_intent_values: PackedInt32Array = PackedInt32Array([10, 14, 16, 22])

@export_group("防御回転（docs/BATTLE_SYSTEM.md 4 章）")
## 防御回転で確定で得るブロック（U-201 の提案: 盾 1 ライン GOOD と同じくらい）。
@export var guard_spin_block: int = 6
## 防御回転の敵へのダメージ（%）。回復・ブロック・宝石には掛けない（U-202 の提案）。
@export var guard_spin_attack_percent: int = 50


func is_bonus(symbol: StringName) -> bool:
	return bonus_symbols.has(symbol)


## 押し位置と絵柄の中心の距離（mk）から判定の段階（0 = PERFECT 〜 3 = MISS）。free: 狙いが決まっていない回転の幅を使う。
## percent: 刻印ありの PERFECT の幅（%）。free には効かない（広げると、どこで押しても PERFECT になる）。
func aim_grade(distance_mk: int, free: bool = false, percent: int = 100) -> int:
	var windows := aim_windows(free, percent)
	for i in windows.size():
		if distance_mk <= windows[i]:
			return i
	return windows.size()


func aim_windows(free: bool, percent: int = 100) -> PackedInt32Array:
	if free:
		return aim_window_free_mk
	var out := aim_window_mk.duplicate()
	var wider := aim_window_mk[0] * (percent - 100) / 100
	for i in out.size():
		out[i] += wider
	return out


func aim_grade_name(grade: int) -> String:
	return aim_grade_names[clampi(grade, 0, aim_grade_names.size() - 1)]


func aim_effect(grade: int) -> int:
	return aim_effect_percent[clampi(grade, 0, aim_effect_percent.size() - 1)]


func grade_percent(slip: int) -> int:
	return grade_percent_by_slip[clampi(slip, 0, grade_percent_by_slip.size() - 1)]


func grade_name(slip: int) -> String:
	return grade_name_by_slip[clampi(slip, 0, grade_name_by_slip.size() - 1)]
