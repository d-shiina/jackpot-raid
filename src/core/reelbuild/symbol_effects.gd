class_name SymbolEffects
extends RefCounted
## 特殊絵柄・エンチャント・強化の効果の解決。効果は「部品」の組み合わせ（データ）で、絵柄ごとの分岐を書かない。
##
## 部品（SymbolData.effect / EnchantData.effect のキー）:
##   power_percent      そのラインの威力（%、100 基準。複数のコマは差分を足す）
##   hits               攻撃の回数（ラインの中で最大のもの）
##   self_damage        自分の HP を消費（コマごと 1 回）
##   lifesteal_percent  そのコマを含むラインの与ダメージの % を回復（コマごと 1 回）
##   reflect_percent    このターン、ブロックで防いだダメージの % を反撃（最大値）
##   charge_next_percent 同じ役の次の成立の威力 +%（コマごと 1 回、次の成立で消える）
##   max_hp_gain        ラン中の最大 HP +（コマごと 1 回）
##   gold_percent       ゴールド獲得量 +%
##   chase_percent      同じターンにその役が先に成立した回数（最大 GameRules.chase_cap）× ラインの与ダメージの % の追撃（コマごと 1 回）
##   wound_percent      失っている HP の割合に応じて、そのラインの威力 +%（HP が 0 に近いほど、この値に近づく）
##   volt               電力をためる（コマごと 1 回）。GameRules.volt_cap までたまると敵全体へ放電
##   shock              狙っている敵に脆弱を付ける（コマごと 1 回）
##   bash_percent       ターンの最後に、いまのブロックの % で殴る（最大値）
##   keep_block_percent 敵の行動のあとに残ったブロックの % を次のターンへ（最大値）
##   share_block_percent そのコマを含むラインのブロックの % を、いちばん傷ついた仲間にも（コマごと 1 回）
##   overheal_percent   そのコマを含むラインの、あふれた回復の % をターンの最後の打撃にする（コマごと 1 回）
##   splash_percent     このターンの攻撃役が、ほかの敵にも % 届く（最大値）
##   golden             黄金化したコマ。戦闘後のゴールド +%（共鳴のゴールドと同じ上限に数える）
##
## 重複発動のルール（docs/REEL_BUILD.md 5 章）:
##   - 威力系（power_percent・hits・強化）は「ラインごと」に掛かる。同じコマが 2 ラインに乗れば 2 ラインとも強くなる。
##   - 発動系（それ以外）は「1 回転につきコマごと 1 回」。複数ラインに乗っても 1 回だけ。

const LINE_KEYS: Array[StringName] = [&"power_percent", &"hits", &"wound_percent"]
const TRIGGER_KEYS: Array[StringName] = [&"self_damage", &"lifesteal_percent", &"reflect_percent", &"charge_next_percent", &"max_hp_gain", &"gold_percent", &"golden",
	&"chase_percent", &"volt", &"shock", &"bash_percent", &"keep_block_percent", &"share_block_percent", &"overheal_percent", &"splash_percent"]
## 複数の効果が重なったとき、足さずに大きいほうを使う部品。
const MAX_KEYS: Array[StringName] = [&"hits", &"reflect_percent", &"bash_percent", &"keep_block_percent", &"splash_percent"]
const RULES: ReelBuildRules = preload("res://data/reel_build_rules.tres")


## コマ 1 つの効果（定義の効果 ＋ エンチャント ＋ 強化）。
static func cell_effect(cell: ReelCell, catalog: ReelCatalog, upgrade_power_percent: int) -> Dictionary:
	var out := {}
	var def: SymbolData = catalog.get_symbol(cell.symbol_id) if catalog != null else null
	if def != null:
		_merge(out, def.effect)
	if cell.enchantment_id != &"" and catalog != null and catalog.enchants.has(cell.enchantment_id):
		_merge(out, (catalog.enchants[cell.enchantment_id] as EnchantData).effect)
	if cell.upgrade_level > 0:
		out[&"power_percent"] = int(out.get(&"power_percent", 100)) + cell.upgrade_level * upgrade_power_percent
	if cell.golden:
		out[&"power_percent"] = int(out.get(&"power_percent", 100)) + RULES.golden_power
		out[&"golden"] = RULES.golden_gold
	return out


## 1 ラインの威力の修正。cells: そのラインの 3 コマ。{ power_percent, hits, wound（あるときだけ） }
static func line_mods(effects: Array) -> Dictionary:
	var power := 100
	var hits := 1
	var wound := 0
	for e: Dictionary in effects:
		power += int(e.get(&"power_percent", 100)) - 100
		hits = maxi(hits, int(e.get(&"hits", 1)))
		wound = maxi(wound, int(e.get(&"wound_percent", 0)))
	var out := {"power_percent": maxi(power, 0), "hits": hits}
	if wound > 0:
		out["wound"] = wound
	return out


static func _merge(out: Dictionary, add: Dictionary) -> void:
	for k in add:
		var key := StringName(k)
		if key == &"power_percent":
			out[key] = int(out.get(key, 100)) + int(add[k]) - 100
		elif MAX_KEYS.has(key):
			out[key] = maxi(int(out.get(key, 0)), int(add[k]))
		else:
			out[key] = int(out.get(key, 0)) + int(add[k])
