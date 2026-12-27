class_name AimPath
extends RefCounted
## 刻印した絵柄が、次に判定ラインの中心へ来るまでの道のり。予兆音と、目で追う補助が使う（結果には関わらない）。
## 同じ絵柄が 1 本に何枚もあっても、案内するのは 1 周に 1 コマだけ。いちばん長いあき（刻印のない区間）のあとに来るコマを選ぶ。
## 毎周同じコマなので間隔が 1 周の時間そのものになり、周期を覚えられる。ほかの同じ絵柄を押しても評価は同じ。


## 案内するコマの番号。symbols のどれも無ければ -1。
static func guide_index(strip: ReelStrip, symbols: Array[StringName]) -> int:
	var n := strip.length()
	var best := -1
	var best_gap := 0
	for i in n:
		if not symbols.has(strip.symbols[i]):
			continue
		var gap := 1
		while gap < n and not symbols.has(strip.symbols[posmod(i - gap, n)]):
			gap += 1
		if gap > best_gap:
			best_gap = gap
			best = i
	return best


## コマ index の中心が判定ラインへ来るまでの距離（mk、0 〜 1 周未満）。
static func remain_mk(strip: ReelStrip, index: int, pos_mk: int) -> int:
	return posmod(index * ReelModel.MK - pos_mk, strip.length() * ReelModel.MK)


## 中心の before_usec 前まで、あと何マイクロ秒か（過ぎていたら次の周の分）。
static func wait_usec(remain: int, before_usec: int, speed_mk: int, strip_len: int) -> int:
	var lap := strip_len * ReelModel.MK * 1000000 / speed_mk
	return posmod(remain * 1000000 / speed_mk - before_usec, lap)
