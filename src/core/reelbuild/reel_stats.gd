class_name ReelStats
extends RefCounted
## 改造画面に出す数字。「構成比」（配列に何枚あるか）と「実際の成立確率」（押し方とリール制御を通した結果）を分ける。


## 構成比。[リール] → { 役: { "count", "percent_x10" } }（percent_x10 は 0.1% 単位）
static func composition(build: ReelBuild) -> Array:
	var out := []
	for r in build.reel_count():
		var counts := build.role_counts(r)
		var n := build.length(r)
		var d := {}
		for role in counts:
			d[role] = {"count": counts[role], "percent_x10": int(counts[role]) * 1000 / n}
		out.append(d)
	return out


## 実際の成立確率（無作為に押したとき、内部成立なし、順押し）。全押し位置を数える。
## 戻り値: { "spins": 試した数, "lines": { 役: 成立ライン数の合計 }, "any": 何か揃った回数, "multi": 2 ライン以上 }
static func line_hit_rates(config: SlotConfig, rules: GameRules) -> Dictionary:
	var lens := [config.strips[0].length(), config.strips[1].length(), config.strips[2].length()]
	var lines := {}
	var any := 0
	var multi := 0
	var spins := 0
	for a in lens[0]:
		for b in lens[1]:
			for c in lens[2]:
				var stopped := {}
				var bases := [a, b, c]
				for reel in 3:
					var slip := ReelControl.choose_slip(config, rules, stopped, reel, bases[reel], &"")
					stopped[reel] = posmod(bases[reel] + slip, lens[reel])
				var wins := LineJudge.evaluate(config, rules, PackedInt32Array([stopped[0], stopped[1], stopped[2]]))
				spins += 1
				if not wins.is_empty():
					any += 1
				if wins.size() >= 2:
					multi += 1
				for w in wins:
					lines[w.symbol] = int(lines.get(w.symbol, 0)) + 1
	return {"spins": spins, "lines": lines, "any": any, "multi": multi}
