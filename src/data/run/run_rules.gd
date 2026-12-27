class_name RunRules
extends Resource
## ラン構造の調整値（data/run_rules.tres、docs/RUN_SYSTEM.md）。数値はすべて暫定。

@export_group("ラン")
@export var acts: int = 3
@export var start_gold: int = 60
## 幕のボスを倒したあと、次の幕の開始時に回復する割合（失った HP の %）。
@export var act_heal_percent: int = 100

@export_group("マップ")
## 1 幕の段数（最後の段の次がボス）。
@export var map_rows: int = 12
@export var map_columns: int = 5
## 下から上へ引く道の本数（重なったところは合流する）。
@export var map_paths: int = 5
## 段ごとの種類の重み { 種類: 重み }。固定の段（最初・宝・最後）以外で使う。
@export var node_weights: Dictionary = {&"battle": 31, &"event": 20, &"trial": 13, &"workshop": 13, &"elite": 12, &"shop": 9, &"rest": 9}
## この段より前（0 始まり）にはエリートと休憩を置かない。
@export var elite_min_row: int = 4
@export var rest_min_row: int = 4
## 宝箱を置く段（-1 で置かない）。
@export var treasure_row: int = 6
## 同じ道で続けて置かない種類。
@export var no_repeat: Array[StringName] = [&"elite", &"shop", &"rest", &"trial", &"workshop"]
## どの道を通っても、続けて置く数の上限。battle は強敵も合わせて数える（宝箱・休憩などで途切れる）。
@export var max_streak: Dictionary = {&"battle": 2, &"event": 2}

@export_group("深度")
## 踏破すると 1 つ先が開く難しさの段階（D-090）。0 がこれまでどおり。1 段ごとに敵の HP と攻撃が増える（%）。
@export var depth_max: int = 10
@export var depth_hp_percent: int = 8
@export var depth_attack_percent: int = 5
## この深度から加わる決まり { id: 深度 }。効き目の値は下。
@export var depth_laws: Dictionary = {&"mutation": 2, &"scar": 4, &"price": 6, &"boss_mutation": 8, &"frail": 10}
## mutation: 変異の確率に足す % と、1 戦で変異する敵の上限に足す数。
@export var law_mutation_percent: int = 20
@export var law_mutation_count: int = 1
## scar: 幕のあとの回復が、この割合（%）になる。
@export var law_scar_percent: int = 50
## price: 店の値段に足す %。
@export var law_price_percent: int = 25
## frail: 最大 HP から引く %。
@export var law_frail_percent: int = 15

@export_group("敵")
## すべての敵の HP と攻撃に掛ける割合（%）。リールや報酬の強さを変えたときに、最初の難しさを合わせる（D-113）。
@export var enemy_hp_percent: int = 270
@export var enemy_attack_percent: int = 190
## 戦闘ごとの敵の HP の伸び（%）。同じ幕で戦うほど少し強くなる。[n 戦目] の加算。
@export var hp_growth_percent_per_battle: int = 4

@export_group("報酬")
## 真なら、強敵・宝箱・幕の主の報酬は、レリックと改造を並べた中から 1 つ選んで終わり（D-133）。偽は以前の、1 件ずつ受け取る報酬。比較用。
@export var quick_rewards: bool = true
## そのときの候補の数 [レリック, リールの改造]。幕の主は、さらに魔導基板が 1 つ並ぶ。
@export var elite_pick: PackedInt32Array = PackedInt32Array([2, 1])
@export var treasure_pick: PackedInt32Array = PackedInt32Array([2, 1])
@export var boss_pick: PackedInt32Array = PackedInt32Array([2, 1])
## 強敵を倒すと、魔導基板の制作に使う素材が自動で手に入る数。
@export var elite_dust: int = 1
## 通常戦の「強化」の候補数。1 つ選ぶとその場で効き、リールの配置画面は開かない（BattleBoost）。
@export var boost_choices: int = 3
## 通常戦の 1 回転目までに張れる「賭け札」（D-089）。{ 種類: 条件の値 }（swift = このターン数以内に倒す / clean = 受けるダメージの上限）。空なら出ない。
@export var wagers: Dictionary = {&"swift": 2, &"clean": 0}
## 1 幕に張れる枚数。
@export var wagers_per_act: int = 3
## 賭けに勝ったときに増える強化の数。負けると、その戦闘の強化は無くなる。
@export var wager_win_boosts: int = 2
## 強化の種類の重み（upgrade は絵柄を変えて 2 つ以上並ぶことがある）。
@export var boost_weights: Dictionary = {&"upgrade": 46, &"lean": 18, &"tactic": 16, &"enchant": 14, &"forge": 12, &"material": 3, &"gold": 7}
## 「○○に懸ける」: まとめて +1 段階になるコマの数と、代わりに下がる別の役の効果（%。ランの間）、1 つの役が下がる上限。
@export var lean_cells: int = 9
@export var lean_cut_percent: int = 25
@export var lean_cut_max: int = 50
## 作戦札: 3 スピンの組み合わせの一撃に足す（%。ランの間）。
@export var tactic_percent: int = 100
## 「○○を強化」で +1 段階になるコマの数（1 リール 2 コマずつ）。強化の少ないリールから 1 つずつ配る。
@export var boost_upgrade_cells: int = 6
@export var boost_forge_levels: int = 1
@export var boost_material: int = 1
@export var boost_gold: int = 45
## 強敵・宝箱のリール改造の候補数と、強敵で出る種類の重み（ビルドが変わる品だけ）。
@export var reel_reward_choices: int = 3
@export var elite_reel_weights: Dictionary = {&"add_special": 70, &"enchant": 30}
## 通常戦でレリックが出る確率（%）。
@export var normal_relic_percent: int = 0
## ボスの報酬で選べるレリックの数。
@export var boss_relic_choices: int = 3
## 宝箱・出来事などのリール改造の種類の重み。
@export var reel_offer_weights: Dictionary = {&"add_special": 30, &"add_symbol": 20, &"remove": 20, &"upgrade": 18, &"enchant": 12}
## 報酬で追加できる通常の絵柄。
@export var add_symbols: Array[StringName] = [&"sword", &"shield", &"heart", &"bolt", &"gem", &"skull", &"wild"]

@export_group("レア改造")
## 強敵・宝箱で出る確率（%）。ボスは必ず出る。ふつうの戦闘では出ない。
## 図柄の進化: リール改造の報酬に、いまのリールで進化できる絵柄を混ぜる確率（%）。枝分かれがあれば 2 つ並べて選ばせる。
@export var evolve_normal_percent: int = 25
@export var evolve_elite_percent: int = 70
## 2 段目へ進める絵柄があるとき、それだけから選ぶ確率（%）。
@export var evolve_deep_percent: int = 70
## ショップのリール改造の 1 枠が進化になる確率（%）と値段（1 段目・2 段目）。
@export var evolve_shop_percent: int = 40
@export var evolve_price: PackedInt32Array = PackedInt32Array([90, 140])
@export var rare_reel_elite_percent: int = 30
@export var rare_reel_treasure_percent: int = 25
@export var rare_reel_choices: int = 2
@export var rare_reel_weights: Dictionary = {&"duplicate": 22, &"align": 12, &"transplant": 20, &"engrave": 16, &"gild": 16, &"convert": 14}
## ショップに 1 つ並ぶ高額品の値段。
@export var rare_reel_price: Dictionary = {&"duplicate": 190, &"align": 240, &"transplant": 170, &"engrave": 180, &"gild": 160, &"convert": 150}

@export_group("レリックの希少度")
## { レリック ID: common / uncommon / rare }。載っていなければ common。
@export var relic_rarity: Dictionary = {}
## 希少度ごとの出やすさ（エリート・宝箱・ショップ）。
@export var rarity_weights: Dictionary = {&"common": 60, &"uncommon": 30, &"rare": 10}
## 出さないレリック（デバッグ用・セット効果など）。
@export var relic_excluded: Array[StringName] = []

@export_group("ショップ")
@export var shop_relics: int = 3
## 店に並ぶレア改造の数（整列・移植・共鳴刻印・黄金化から）。装備と部位の強化を店からなくしたぶん、ビルドを変える品を増やす。
@export var shop_rare_mods: int = 2
## 店に必ず並ぶリールの品（足す・特殊絵柄・削る・替える・強化）。進化が出たときは最後の品と入れ替わる。
@export var shop_reel_kinds: Array[StringName] = [&"add_symbol", &"add_special", &"remove", &"exchange", &"upgrade"]
@export var relic_price: Dictionary = {&"common": 120, &"uncommon": 160, &"rare": 220}
@export var reel_offer_price: Dictionary = {&"add_special": 70, &"add_symbol": 45, &"remove": 60, &"upgrade": 55, &"enchant": 80, &"exchange": 100}
## 削除は買うたびに値上がりする。
@export var remove_price_step: int = 20
## 回復の品（最大 HP の % を回復）。
@export var shop_heal_percent: int = 30
@export var shop_heal_price: int = 50
## 値段のゆらぎ（±%）。
@export var price_jitter_percent: int = 10

@export_group("休憩")
@export var rest_heal_percent: int = 30

@export_group("目押しの試練")
@export var trial_spins: int = 3
## 停止 1 回の点数。並びは [PERFECT, GREAT, GOOD, MISS]。
@export var trial_points: PackedInt32Array = PackedInt32Array([2, 1, 1, 0])
## 狙った絵柄が有効ラインにそろった回転に足す点。3 回転ともそろえば、止めた評価によらずレリックの段階に届く値にする。
@export var trial_line_points: int = 3
## 点数の合計ごとの報酬 { need: この点から, gold, relic: なし / &"random" / &"rare" }。need の小さい順。届いたうちのいちばん上だけを受け取る。
@export var trial_tiers: Array[Dictionary] = [
	{"need": 0, "gold": 25}, {"need": 4, "gold": 55}, {"need": 8, "gold": 20, "relic": &"random"},
	{"need": 14, "gold": 60, "relic": &"random"}, {"need": 22, "gold": 80, "relic": &"rare"}]

@export_group("工房")
## 工房の「強化」で続けて強化できるコマの数。
@export var workshop_upgrades: int = 2
