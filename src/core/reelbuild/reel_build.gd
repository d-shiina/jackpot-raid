class_name ReelBuild
extends RefCounted
## 1 人ぶんのリール構成（ラン中の個体データ）。3 本のリール × 各 15〜30 コマの ReelCell。
## 役の判定・滑り制御・抽選は role_strips()（元の絵柄の配列）を使う。特殊能力は cell_at() でコマを引いて解決する。
## マルチプレイでは各プレイヤーが 1 つずつ持ち、to_dict() で観戦側へ送れる。

var reels: Array = []          # Array[Array[ReelCell]]
var next_id: int = 1
var catalog: ReelCatalog


func _init(p_catalog: ReelCatalog = null) -> void:
	catalog = p_catalog


## いまの配列（ReelStrip）から作る。コマには通し番号を振る。
static func from_strips(strips: Array, p_catalog: ReelCatalog) -> ReelBuild:
	var b := ReelBuild.new(p_catalog)
	for strip: ReelStrip in strips:
		var cells: Array = []
		for sym in strip.symbols:
			cells.append(ReelCell.make(b.next_id, sym))
			b.next_id += 1
		b.reels.append(cells)
	return b


func reel_count() -> int:
	return reels.size()


func length(reel: int) -> int:
	return (reels[reel] as Array).size()


## 停止位置 index で縦に見えている 3 コマの、共鳴の強さへの上乗せ（%）。共鳴刻印は 3 コマとも同じ番号のときだけ、黄金は 1 コマでもあれば。
func resonance_add(reel: int, index: int, rules: ReelBuildRules) -> int:
	var cells := [cell_at(reel, index - 1), cell_at(reel, index), cell_at(reel, index + 1)]
	var add := 0
	if cells[0].seal > 0 and cells[0].seal == cells[1].seal and cells[1].seal == cells[2].seal:
		add += rules.seal_strength
	if cells.any(func(c: ReelCell) -> bool: return c.golden):
		add += rules.golden_power
	return add


## 停止位置と同じ数え方（配列長で剰余）でコマを引く。
func cell_at(reel: int, index: int) -> ReelCell:
	var cells: Array = reels[reel]
	return cells[posmod(index, cells.size())]


func find(instance_id: int) -> Vector2i:
	for r in reels.size():
		var cells: Array = reels[r]
		for i in cells.size():
			if (cells[i] as ReelCell).instance_id == instance_id:
				return Vector2i(r, i)
	return Vector2i(-1, -1)


func new_cell(symbol: StringName) -> ReelCell:
	var c := ReelCell.make(next_id, symbol)
	next_id += 1
	return c


## 役の判定に使う配列（特殊絵柄は元の絵柄に置き換える）。
func role_strips() -> Array[ReelStrip]:
	var out: Array[ReelStrip] = []
	for cells: Array in reels:
		var s := ReelStrip.new()
		var arr: Array[StringName] = []
		for c: ReelCell in cells:
			arr.append(catalog.role_of(c.symbol_id) if catalog != null else c.symbol_id)
		s.symbols = arr
		out.append(s)
	return out


## 表示用: コマの見た目の情報（位置は停止位置と同じ数え方）。
## { instance_id, symbol_id, role, upgrade_level, element, enchantment_id, rarity, is_locked }
func cell_visual(reel: int, index: int) -> Dictionary:
	var c := cell_at(reel, index)
	var def: SymbolData = catalog.get_symbol(c.symbol_id) if catalog != null else null
	var elem := c.element
	if elem == &"none" and def != null:
		elem = def.element
	return {"instance_id": c.instance_id, "symbol_id": c.symbol_id, "role": catalog.role_of(c.symbol_id) if catalog != null else c.symbol_id,
		"upgrade_level": c.upgrade_level, "element": elem, "enchantment_id": c.enchantment_id,
		"rarity": def.rarity if def != null else &"common", "is_locked": c.is_locked, "seal": c.seal, "golden": c.golden,
		"stage": 0 if def == null or def.evolves_from == &"" else 2 if def.evolved_only else 1, "path": def.evolve_path if def != null else "", "glow": def.glow_color if def != null else Color.WHITE}


## 表示用: コマの絵柄 ID の配列（特殊絵柄はそのまま。判定用は role_strips）。
func display_symbols(reel: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for c: ReelCell in reels[reel]:
		out.append(c.symbol_id)
	return out


## 役の絵柄ごとの枚数。{ 役: 枚数 }
func role_counts(reel: int) -> Dictionary:
	var out := {}
	for c: ReelCell in reels[reel]:
		var role := catalog.role_of(c.symbol_id) if catalog != null else c.symbol_id
		out[role] = int(out.get(role, 0)) + 1
	return out


func copy() -> ReelBuild:
	var b := ReelBuild.new(catalog)
	b.next_id = next_id
	for cells: Array in reels:
		var arr: Array = []
		for c: ReelCell in cells:
			arr.append(c.copy())
		b.reels.append(arr)
	return b


## 中身を other で置き換える（参照を保ったまま。確定のとき使う）。
func assign(other: ReelBuild) -> void:
	reels = other.copy().reels
	next_id = other.next_id


## セーブ用（JSON にそのまま書ける形）。
func to_dict() -> Dictionary:
	var rs: Array = []
	for cells: Array in reels:
		var arr: Array = []
		for c: ReelCell in cells:
			arr.append(c.to_dict())
		rs.append(arr)
	return {"version": 1, "next_id": next_id, "reels": rs}


static func from_dict(d: Dictionary, p_catalog: ReelCatalog) -> ReelBuild:
	var b := ReelBuild.new(p_catalog)
	b.next_id = int(d.get("next_id", 1))
	for arr: Array in d.get("reels", []):
		var cells: Array = []
		for cd: Dictionary in arr:
			cells.append(ReelCell.from_dict(cd))
		b.reels.append(cells)
	return b
