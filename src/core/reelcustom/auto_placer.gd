class_name AutoPlacer
extends RefCounted
## 絵柄を置く場所を自動で決める（均等・連続）。整備所の自動の並べ替えと、報酬の強化を付けるコマ選びもここ。
## 乱数は使わない。同じリールなら、いつも同じ場所を返す。既存のコマは消さず、別の絵柄にも変えない。

const EVEN := &"even"
const CLUSTER := &"cluster"
const MANUAL := &"manual"
const MODES: Array[StringName] = [EVEN, CLUSTER, MANUAL]
const NAMES := {EVEN: "おまかせ・均等", CLUSTER: "連続配置", MANUAL: "手動配置"}
## 連続配置で、足したあとの続き方 → 良い順（縦 3 つ揃い → あと 1 枚の形 → もう揃っている並びの延長 → 離れたまま）。
const RUN_RANK := {3: 0, 2: 1, 4: 2}


## 絵柄 symbol を足す場所を良い順に。[{ reel, at, run, gap, loss }]
## loss: 既存の縦役・共鳴刻印・シナジーを崩す数。reel は同じリールの候補が続くのではなく、全体で並べる。
static func places(game: SlotGame, build: ReelBuild, symbol: StringName, mode: StringName) -> Array[Dictionary]:
	var role := build.catalog.role_of(symbol)
	var ed := ReelBuildEditor.new(game.build_rules, game.rules, game.base_config)
	ed.begin(build, &"debug", false)
	var strips := build.role_strips()
	var total := 0
	for r in build.reel_count():
		total += int(build.role_counts(r).get(role, 0))
	var out: Array[Dictionary] = []
	for r in build.reel_count():
		if not ed.has_room(r, symbol):
			continue
		var roles := strips[r].symbols
		var n := roles.size()
		var count := roles.count(role)
		var before := _worth_of(game, build, r, roles)
		for at in n:
			var after: Array[StringName] = roles.duplicate()
			after.insert(at, role)
			var run := _run_at(after, at)
			var c := {"reel": r, "at": at, "run": run, "gap": _nearest(after, at), "loss": maxi(before - _worth_after(game, build, r, after, at), 0)}
			if mode == CLUSTER:
				# 同じ続き方なら、その絵柄が多いリールから（次の 1 枚で完成しやすい）
				c["key"] = [int(RUN_RANK.get(run, 9)), c.loss, -count, n, r, at]
			else:
				# 足りないリール → 短いリール → 既存を崩さない → 同じ絵柄からいちばん遠いところ
				c["key"] = [count, n, c.loss, -c.gap, r, at]
			out.append(c)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.key < b.key)
	return out


## 崩したくないものの数: 縦役の停止位置（絵柄ごとに有無）・シナジー・生きている共鳴刻印。
static func _worth_of(game: SlotGame, build: ReelBuild, reel: int, roles: Array[StringName]) -> int:
	var n := _patterns(game, roles)
	for i in build.length(reel):
		n += int(_seal_alive(build, reel, i))
	return n


static func _worth_after(game: SlotGame, build: ReelBuild, reel: int, after: Array[StringName], at: int) -> int:
	var n := _patterns(game, after)
	for i in build.length(reel):
		# 刻印の 3 マス（i-1, i, i+1）の間に割り込むと効かなくなる
		n += int(_seal_alive(build, reel, i) and at != i and at != posmod(i + 1, build.length(reel)))
	return n


static func _patterns(game: SlotGame, roles: Array[StringName]) -> int:
	var strip := ReelStrip.new()
	strip.symbols = roles
	return ResonanceReport.spots([strip] as Array[ReelStrip], game.rules, game.resonance_rules)[0].size() \
		+ SynergyDetector.detect_reel(roles, game.synergies, game.rules.wild_symbol).size()


static func _seal_alive(build: ReelBuild, reel: int, i: int) -> bool:
	var s := build.cell_at(reel, i).seal
	return s > 0 and build.cell_at(reel, i - 1).seal == s and build.cell_at(reel, i + 1).seal == s


## 番号 at のコマを含む、同じ絵柄の続き（末尾と先頭はつながっている）。
static func _run_at(roles: Array[StringName], at: int) -> int:
	var n := roles.size()
	var run := 1
	for dir: int in [1, -1]:
		var i := 1
		while run < n and roles[posmod(at + dir * i, n)] == roles[at]:
			run += 1
			i += 1
	return run


## 番号 at のコマから、いちばん近い同じ絵柄までのコマ数（ほかに無ければ 1 周）。
static func _nearest(roles: Array[StringName], at: int) -> int:
	var n := roles.size()
	for d in range(1, n):
		if roles[posmod(at + d, n)] == roles[at] or roles[posmod(at - d, n)] == roles[at]:
			return d
	return n


# ---------------------------------------------------------------- 並べ替え（整備所）

## 並べ替えの次の 1 手（同じリールの 2 コマの交換）。よくなる手が無ければ {}。{ reel, index, index_b, gain }
## ボーナス絵柄・固定・共鳴刻印のコマは動かさず、いまある縦役とシナジーは減らさない。
## room: つながり（bond_count）を、あといくつまで増やしてよいか（整備所では、増やすほど代金がかかるため）。focus: この役の並びだけを良くする。
static func next_swap(game: SlotGame, build: ReelBuild, mode: StringName, room: int = 1 << 30, focus: StringName = &"") -> Dictionary:
	var best := {}
	for r in build.reel_count():
		var roles := build.role_strips()[r].symbols
		var n := roles.size()
		var now := _order_score(game, roles, mode, focus)
		var moves: Array[Dictionary] = []
		for a in n:
			if _fixed(game, build, r, a):
				continue
			for b in range(a + 1, n):
				if roles[a] == roles[b] or _fixed(game, build, r, b):
					continue
				var after: Array[StringName] = roles.duplicate()
				after[a] = roles[b]
				after[b] = roles[a]
				var gain := _order_score(game, after, mode, focus) - now
				if gain > 0 and (best.is_empty() or gain > int(best.gain)):
					moves.append({"reel": r, "index": a, "index_b": b, "gain": gain, "roles": after})
		moves.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return [-x.gain, x.index, x.index_b] < [-y.gain, y.index, y.index_b])
		var worth := _patterns(game, roles)
		var spots := bond_count(game, roles)
		for m in moves:
			if _patterns(game, m.roles) >= worth and bond_count(game, m.roles) - spots <= room:
				m.erase("roles")
				best = m
				break
	return best


## 1 本のリールの「つながり」の数: 同じ絵柄が隣り合うところ（効果のある通常の絵柄だけ）+ 成立しているシナジー。
## 隣り合うと、1 回の停止で 2 段に並んで横役が重なり、3 つ続けば縦役にもなる。整備所の代金は、これが増えたぶん。
static func bond_count(game: SlotGame, roles: Array[StringName]) -> int:
	var n := SynergyDetector.detect_reel(roles, game.synergies, game.rules.wild_symbol).size()
	for i in roles.size():
		n += int(roles[i] == roles[(i + 1) % roles.size()] and _ordinary(game, roles[i]))
	return n


## 並べ方で強さが変わる、効果のある通常の絵柄か（ブランク・ボーナス・ワイルドを除く）。
static func _ordinary(game: SlotGame, role: StringName) -> bool:
	return int(game.rules.role_power.get(role, 0)) > 0 and not game.rules.is_bonus(role) and role != game.rules.wild_symbol


## リール全体の「つながり」の数。
static func bonds_of(game: SlotGame, build: ReelBuild) -> int:
	var n := 0
	for s in build.role_strips():
		n += bond_count(game, s.symbols)
	return n


static func _fixed(game: SlotGame, build: ReelBuild, reel: int, index: int) -> bool:
	var c := build.cell_at(reel, index)
	return c.is_locked or c.seal > 0 or game.rules.is_bonus(build.catalog.role_of(c.symbol_id))


## 並びの良さ。連続: 3 つ続きがいちばん高く、2 つ続きが次。均等: 同じ絵柄どうしの間隔がそろうほど高い。
static func _order_score(game: SlotGame, roles: Array[StringName], mode: StringName, focus: StringName) -> int:
	var n := roles.size()
	var at := {}
	for i in n:
		if _ordinary(game, roles[i]) and (focus == &"" or roles[i] == focus):
			if not at.has(roles[i]):
				at[roles[i]] = PackedInt32Array()
			at[roles[i]].append(i)
	var score := 0
	for role: StringName in at:
		var list: PackedInt32Array = at[role]
		if list.size() < 2:
			continue
		for i in list.size():
			var d := posmod(list[(i + 1) % list.size()] - list[i], n)
			if mode == CLUSTER:
				if d == 1:
					var again := posmod(list[(i + 2) % list.size()] - list[(i + 1) % list.size()], n) == 1 and list.size() > 2
					score += 25 + (75 if again else 0)
			else:
				score -= d * d
	return score


# ---------------------------------------------------------------- 報酬の強化を付けるコマ

## 役 role の絵柄のうち、強化できるコマを count 個。強化の少ないリールから 1 つずつ配る。[Vector2i(リール, 番号)]
static func upgrade_cells(game: SlotGame, build: ReelBuild, role: StringName, count: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var load := PackedInt32Array()
	for r in build.reel_count():
		var sum := 0
		for c: ReelCell in build.reels[r]:
			sum += c.upgrade_level if build.catalog.role_of(c.symbol_id) == role else 0
		load.append(sum)
	while out.size() < count:
		var best := Vector2i(-1, -1)
		var key := []
		for r in build.reel_count():
			for i in build.length(r):
				var c := build.cell_at(r, i)
				if build.catalog.role_of(c.symbol_id) != role or c.is_locked or c.upgrade_level >= game.build_rules.max_upgrade or out.has(Vector2i(r, i)):
					continue
				var k := [load[r], c.upgrade_level, r, i]
				if key.is_empty() or k < key:
					key = k
					best = Vector2i(r, i)
		if best.x < 0:
			break
		out.append(best)
		load[best.x] += 1
	return out


## 刻印を付けるコマ: まだ刻印の無い役 role のうち、いちばん強化されたもの（同じなら刻印の少ないリール）。無ければ (-1, -1)。
static func enchant_cell(build: ReelBuild, role: StringName) -> Vector2i:
	var best := Vector2i(-1, -1)
	var key := []
	for r in build.reel_count():
		var had := (build.reels[r] as Array).filter(func(c: ReelCell) -> bool: return c.enchantment_id != &"").size()
		for i in build.length(r):
			var c := build.cell_at(r, i)
			if build.catalog.role_of(c.symbol_id) != role or c.is_locked or c.enchantment_id != &"":
				continue
			var k := [-c.upgrade_level, had, r, i]
			if key.is_empty() or k < key:
				key = k
				best = Vector2i(r, i)
	return best


## 進化させるコマ: 進化元がいちばん多いリールの、いちばん強化されたもの。無ければ (-1, -1)。
static func evolve_cell(build: ReelBuild, into: StringName) -> Vector2i:
	var def := build.catalog.get_symbol(into)
	var best := Vector2i(-1, -1)
	if def == null:
		return best
	var key := []
	for r in build.reel_count():
		var at := range(build.length(r)).filter(func(i: int) -> bool: return build.cell_at(r, i).symbol_id == def.evolves_from and not build.cell_at(r, i).is_locked)
		for i: int in at:
			var k := [-at.size(), -build.cell_at(r, i).upgrade_level, r, i]
			if key.is_empty() or k < key:
				key = k
				best = Vector2i(r, i)
	return best
