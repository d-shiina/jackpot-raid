class_name ReelCompare
extends RefCounted
## リール構成の変更前後の比較（数え上げだけ。乱数なし）。確率に関わる値は HitRateSim の結果を別に渡す。


## 1 本のリールの、役 role の並び方。{ total, count, percent_x10（占有率。0.1% 単位）, max_run（最大連続）, max_gap（最大出現間隔。次の同じ絵柄までのコマ数）, lap_ms }
## 円環として数える。max_gap は、1 枚なら 1 周、0 枚なら 0。
static func reel_metrics(roles: Array[StringName], role: StringName, koma_per_sec: float) -> Dictionary:
	var n := roles.size()
	var at := PackedInt32Array()
	for i in n:
		if roles[i] == role:
			at.append(i)
	var gap := 0
	var run := 0
	if not at.is_empty():
		var best := 1
		for i in at.size():
			var d := posmod(at[(i + 1) % at.size()] - at[i], n)
			gap = maxi(gap, d if d > 0 else n)
			var len := 1
			while len < at.size() and posmod(at[(i + len) % at.size()] - at[i], n) == len:
				len += 1
			best = maxi(best, len)
		run = best
	return {"total": n, "count": at.size(), "percent_x10": roundi(at.size() * 1000.0 / maxi(n, 1)), "max_run": run, "max_gap": gap,
		"lap_ms": roundi(n * 1000.0 / koma_per_sec)}


## シナジーの変化。reel を指定すると、そのリールだけの成立・消失も返す。
## { gained: [ID]（0 → 1 以上）, raised: [ID]（重なりが増えた）, lowered: [ID]（重なりが減った）, lost: [ID]（なくなった）,
##   capped: [ID]（リールでは成立したが、上限で効果は増えない）, spare: [ID]（リールからは消えたが、効果は変わらない） }
static func synergy_diff(before: Dictionary, after: Dictionary) -> Dictionary:
	var out := {"gained": [], "raised": [], "lowered": [], "lost": [], "capped": [], "spare": []}
	var ids := {}
	for id in before.counts:
		ids[id] = true
	for id in after.counts:
		ids[id] = true
	for id: StringName in ids:
		var s0 := int(before.stacks.get(id, 0))
		var s1 := int(after.stacks.get(id, 0))
		var c0 := int(before.counts.get(id, 0))
		var c1 := int(after.counts.get(id, 0))
		if s1 > s0:
			(out.gained if s0 == 0 else out.raised).append(id)
		elif s1 < s0:
			(out.lost if s1 == 0 else out.lowered).append(id)
		elif c1 > c0:
			out.capped.append(id)
		elif c1 < c0:
			out.spare.append(id)
	return out


## 効果の倍率など、画面に「前 → 後」で並べる値。[{ label, before, after, unit }]（変わったものだけ）
static func effect_changes(before: SynergyModifiers, after: SynergyModifiers, catalog: SynergyCatalog, gear_power: Dictionary, gear_gold: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var labels := {&"sword": "剣のダメージ", &"bolt": "雷属性ダメージ", &"shield": "盾のブロック", &"heart": "ハートの回復"}
	for role: StringName in labels:
		var g := 100 + int(gear_power.get(role, 0))
		_push(out, labels[role], g + int(before.role_power.get(role, 0)), g + int(after.role_power.get(role, 0)))
	var fb := _follow_map(before)
	var fa := _follow_map(after)
	for id: StringName in fb.merged(fa):
		var b: Dictionary = fb.get(id, {})
		var a: Dictionary = fa.get(id, {})
		var def := catalog.get_synergy(id)
		var sure := def.follow_chance_bp >= 10000
		_push(out, "%s：%s" % [def.display_name, "追加ダメージ" if sure else "追加攻撃の確率"],
			int(b.get("power_percent" if sure else "chance_bp", 0)) / (1 if sure else 100), int(a.get("power_percent" if sure else "chance_bp", 0)) / (1 if sure else 100))
	_push(out, "回復 → ブロック", before.heal_to_block_percent, after.heal_to_block_percent)
	_push(out, "反撃", before.counter_percent, after.counter_percent)
	_push(out, "獲得ゴールド", 100 + gear_gold + before.gold_percent, 100 + gear_gold + after.gold_percent)
	return out


static func _follow_map(m: SynergyModifiers) -> Dictionary:
	var d := {}
	for f in m.follows:
		d[f.id] = f
	return d


static func _push(out: Array[Dictionary], label: String, b: int, a: int) -> void:
	if a != b:
		out.append({"label": label, "before": b, "after": a, "unit": "%"})
