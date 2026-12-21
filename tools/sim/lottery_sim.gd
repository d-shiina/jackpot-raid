extends SceneTree
## ボーナスの内部抽選の検証。各設定で N 回（既定 100 万回）抽選し、理論値と実測値を比べる。
## 使い方: godot --headless --path . -s tools/sim/lottery_sim.gd -- [回数] [出力先.md]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 1000000
	var out_path: String = args[1] if args.size() > 1 else "res://docs/reports/LOTTERY_REPORT.md"
	var rules: BonusLotteryRules = load("res://data/bonus_lottery.tres")
	var lot := BonusLottery.new(rules)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261221
	var md := PackedStringArray()
	md.append("# ボーナス内部抽選の検証レポート（自動生成）")
	md.append("")
	md.append("`tools/sim/lottery_sim.gd` が生成。各設定 **%d 回** 抽選（`BonusLottery.draw`、本番と同じ処理）。" % n)
	md.append("確率は分母から 100 万分率（ppm）に丸めて使う（1/30 → 33,333 ppm）。z = (実測 − 理論) / 標準偏差。|z| < 3 なら誤差の範囲。")
	md.append("")
	md.append("| 設定 | 役 | 分母 | 理論（ppm を使った確率） | 実測回数 | 実測確率 | 理論回数 | z |")
	md.append("| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |")
	var worst_z := 0.0
	for s in range(1, 7):
		var t := lot.table(s)
		var hits := PackedInt32Array([0, 0, 0, 0])
		for i in n:
			var k := rules.roles.find(lot.draw(rng, t))
			hits[k if k >= 0 else 3] += 1
		var row: PackedInt32Array = rules.denominators[s - 1]
		var miss_p := 1.0
		for k in 3:
			var p := t[k] / 1000000.0
			miss_p -= p
			var sigma := sqrt(n * p * (1.0 - p))
			var z := (hits[k] - n * p) / sigma
			worst_z = maxf(worst_z, absf(z))
			md.append("| %d | %s | 1/%d | %.4f%% | %d | %.4f%% | %.0f | %+.2f |" % [s, rules.roles[k], row[k], p * 100.0, hits[k], 100.0 * hits[k] / n, n * p, z])
		var sm := sqrt(n * miss_p * (1.0 - miss_p))
		var zm := (hits[3] - n * miss_p) / sm
		worst_z = maxf(worst_z, absf(zm))
		md.append("| %d | （外れ） | | %.4f%% | %d | %.4f%% | %.0f | %+.2f |" % [s, miss_p * 100.0, hits[3], 100.0 * hits[3] / n, n * miss_p, zm])
	md.append("")
	md.append("最大の |z| = %.2f（%s）。1 回転に 2 種類以上が同時に成立することは構造上ない（区間を排他に割り当てている）。" % [worst_z, "誤差の範囲" if worst_z < 3.0 else "要確認"])
	md.append("")
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string("\n".join(md))
	f.close()
	print("\n".join(md))
	quit(0)
