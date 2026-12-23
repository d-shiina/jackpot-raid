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
##   golden             黄金化したコマ。戦闘後のゴールド +%（共鳴のゴールドと同じ上限に数える）
##
## 重複発動のルール（docs/REEL_BUILD.md 5 章）:
##   - 威力系（power_percent・hits・強化）は「ラインごと」に掛かる。同じコマが 2 ラインに乗れば 2 ラインとも強くなる。
##   - 発動系（それ以外）は「1 回転につきコマごと 1 回」。複数ラインに乗っても 1 回だけ。

const LINE_KEYS: Array[StringName] = [&"power_percent", &"hits"]
const TRIGGER_KEYS: Array[StringName] = [&"self_damage", &"lifesteal_percent", &"reflect_percent", &"charge_next_percent", &"max_hp_gain", &"gold_percent", &"golden"]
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


## 1 ラインの威力の修正。cells: そのラインの 3 コマ。{ power_percent, hits }
static func line_mods(effects: Array) -> Dictionary:
	var power := 100
	var hits := 1
	for e: Dictionary in effects:
		power += int(e.get(&"power_percent", 100)) - 100
		hits = maxi(hits, int(e.get(&"hits", 1)))
	return {"power_percent": maxi(power, 0), "hits": hits}


static func _merge(out: Dictionary, add: Dictionary) -> void:
	for k in add:
		var key := StringName(k)
		if key == &"power_percent":
			out[key] = int(out.get(key, 100)) + int(add[k]) - 100
		elif key == &"hits" or key == &"reflect_percent":
			out[key] = maxi(int(out.get(key, 0)), int(add[k]))
		else:
			out[key] = int(out.get(key, 0)) + int(add[k])
