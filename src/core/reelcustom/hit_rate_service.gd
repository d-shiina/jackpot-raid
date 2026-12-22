class_name HitRateService
extends RefCounted
## 成立率の試算（HitRateSim）を別スレッドで行い、結果を覚えておく。画面は request() で頼み、毎フレーム poll() を呼ぶ。
## 結果は入力だけで決まるので、いつ・どのスレッドで計算しても同じ。

const CACHE_LIMIT := 1500

class Job extends RefCounted:
	var key: int
	var input: Dictionary
	var profiles: Array
	var result: Array = []
	var task: int = -1

	func work() -> void:
		var out := []
		for p: Dictionary in profiles:
			out.append(HitRateSim.run(input, p))
		result = out

var _cache: Dictionary = {}
var _jobs: Dictionary = {}


## 結果（profiles と同じ並び）。まだなら空の配列を返して計算を始める。
func request(input: Dictionary, profiles: Array) -> Array:
	var key := HitRateSim.key_of(input, profiles)
	if _cache.has(key):
		return _cache[key]
	if not _jobs.has(key):
		var j := Job.new()
		j.key = key
		j.input = input
		j.profiles = profiles
		j.task = WorkerThreadPool.add_task(j.work)
		_jobs[key] = j
	return []


## その場で計算する（テスト・シミュレーション用）。
func compute(input: Dictionary, profiles: Array) -> Array:
	var key := HitRateSim.key_of(input, profiles)
	if not _cache.has(key):
		_store(key, profiles.map(func(p: Dictionary) -> Dictionary: return HitRateSim.run(input, p)))
	return _cache[key]


## 終わった計算を取り込む。新しい結果があれば true。
func poll() -> bool:
	var got := false
	for key: int in _jobs.keys():
		var j: Job = _jobs[key]
		if WorkerThreadPool.is_task_completed(j.task):
			WorkerThreadPool.wait_for_task_completion(j.task)
			_store(key, j.result)
			_jobs.erase(key)
			got = true
	return got


func busy() -> bool:
	return not _jobs.is_empty()


## 残りの計算が終わるのを待つ（画面を閉じるとき）。
func finish() -> void:
	for key: int in _jobs.keys():
		var j: Job = _jobs[key]
		WorkerThreadPool.wait_for_task_completion(j.task)
		_store(key, j.result)
	_jobs.clear()


func _store(key: int, value: Array) -> void:
	if _cache.size() >= CACHE_LIMIT:
		_cache.clear()
	_cache[key] = value
