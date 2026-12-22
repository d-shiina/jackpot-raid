class_name CelebrationDirector
extends Node
## 大当たり・RUSH 突入・上位 RUSH の祝福演出の進行役（docs/CELEBRATION.md）。
## 時刻表（CelebrationScore）を 1 本の時計で進め、音（CelebrationVoices）と映像（CelebrationFx）へ同じ時刻を渡す。
## 時計は音の再生位置に合わせるので、描画が遅くても、解放の衝撃と閃光はずれない。
## 見せるだけで、抽選・判定・戦闘には一切書き込まない。

signal started(score: CelebrationScore)
## 解放の瞬間（世界の切り替えや、ダメージの表示を合わせるための合図）。
signal released
signal finished

const RUSH_BGM: Dictionary = {&"rush": &"bgm_rush", &"upper": &"bgm_heavens", &"top": &"bgm_gods"}
## 音の位置とこれより離れたら、少しずつではなく一気に合わせる（秒）。
const RESYNC := 0.12

var stage: SlotStage3D
var time_director: TimeDirector
var voices: CelebrationVoices
var fx: CelebrationFx
var score: CelebrationScore
## 再生の速さ（プレビューのスロー再生）。音も同じ割合で遅くなる。
var rate: float = 1.0
var paused := false
var time: float = 0.0

var _playing := false
var _cues: Array[Dictionary] = []       # [{at, action}] 一度だけ起こすこと（揺れ・BGM・合図）
var _next_cue := 0
var _last_usec := 0
var _movie := false
var _world_touched := false
var _tail := false                      # 演出は終わり、音の尾だけが残っている


func setup(p_stage: SlotStage3D, p_world: RushWorldFx, p_time: TimeDirector) -> void:
	stage = p_stage
	time_director = p_time
	voices = CelebrationVoices.new()
	add_child(voices)
	fx = CelebrationFx.new()
	stage.add_child(fx)
	fx.setup(stage, p_world)
	voices.preload_all()
	_movie = OS.has_feature("movie")
	CelebrationTuning.load_once()


func is_playing() -> bool:
	return _playing


## 演出を始め、かかる秒数を返す。lead は、予感〜解放の音を受け持つ段階（赤 7 → RUSH 突入 など）。
func play(tier: StringName, lead: StringName = &"") -> float:
	stop()
	start_score(CelebrationScore.build(tier, lead, FxSettings.skip_long_fx))
	return score.end


func start_score(p_score: CelebrationScore, from: float = 0.0) -> void:
	_stop_tail()
	score = p_score
	voices.prepare(score)
	fx.prepare(score)
	if from < score.release:
		fx.capture_world()
	time = clampf(from, 0.0, score.end)
	paused = false
	_playing = true
	_build_cues()
	_next_cue = 0
	while _next_cue < _cues.size() and _cues[_next_cue].at < time:
		_next_cue += 1
	_apply()
	voices.play(time, rate)
	_last_usec = Time.get_ticks_usec()
	started.emit(score)


## 途中でやめる（やり直し・画面の切り替え）。元の画面と音量へ戻す。
func stop() -> void:
	_stop_tail()
	voices.stop()
	if not _playing:
		return
	_playing = false
	_restore()


## レバーを引いた: 通常当たりの短い余韻が残っていれば片付ける（大当たりの演出中はレバーが引けない）。
func on_lever() -> void:
	if _playing:
		_finish()


## 一時停止と再開（プレビュー用）。
func set_paused(on: bool) -> void:
	if not _playing or paused == on:
		return
	paused = on
	if on:
		voices.stop()
	else:
		voices.play(time, rate)
		_last_usec = Time.get_ticks_usec()


## 指定の時刻へ移る（プレビュー用）。止まっている間は画面だけが変わる。
func seek(t: float) -> void:
	if score == null:
		return
	time = clampf(t, 0.0, score.end)
	_next_cue = 0
	while _next_cue < _cues.size() and _cues[_next_cue].at < time:
		_next_cue += 1
	if _playing and not paused:
		voices.play(time, rate)
	_apply()


func set_rate(p_rate: float) -> void:
	rate = clampf(p_rate, 0.05, 2.0)
	if _playing and not paused:
		voices.play(time, rate)


func _process(delta: float) -> void:
	if not _playing or paused:
		return
	var now := Time.get_ticks_usec()
	# Engine.time_scale（スローモーション）に左右されない実時間で進める。動画の書き出し中だけは 1 コマの長さで進める
	var step := delta / maxf(Engine.time_scale, 0.01) if _movie else (now - _last_usec) / 1000000.0
	_last_usec = now
	time += step * rate
	if not _movie:
		_follow_audio()
	while _playing and _next_cue < _cues.size() and time >= _cues[_next_cue].at:
		_next_cue += 1
		(_cues[_next_cue - 1].action as Callable).call()
	if not _playing:
		return
	if time >= score.end:
		_finish()
		return
	_apply()


## 時計を、耳に届いている音の位置へ寄せる。
func _follow_audio() -> void:
	var at := voices.position()
	if at < 0.0:
		return                                  # 音が鳴っていない（音声出力がない環境など）なら実時間のまま
	at -= CelebrationTuning.video_ms / 1000.0
	var gap := at - time
	if absf(gap) > RESYNC:
		time = maxf(at, 0.0)
	else:
		time += gap * 0.2


func _apply() -> void:
	fx.apply(time)
	var level := score.world_level(time)
	AudioManager.set_world_level(level.x, level.y)
	_world_touched = true
	if score.tier == &"normal":
		return
	# 世界の時間: 蓄積でだんだん遅くなり、静止で完全に止まり、解放で動き出す
	var world := 1.0
	if time >= score.still_at and time < score.release:
		world = 0.0
	elif time < score.still_at:
		world = lerpf(1.0, 0.25, clampf((time - score.charge_at) / maxf(score.still_at - score.charge_at, 0.01), 0.0, 1.0))
	time_director.set_scale(TimeDirector.WORLD, world)
	time_director.set_scale(TimeDirector.VFX, world)


func _build_cues() -> void:
	_cues.clear()
	var look := CelebrationFx.config.look(score.tier)
	var shake: float = look.shake
	if score.tier == &"normal":
		_cue(0.0, func() -> void: stage.cabinet.flash_gems(1.0))
		return
	_cue(0.0, func() -> void: stage.camera.stop_shake())
	_cue(score.charge_at, func() -> void: stage.camera.shake(0.16, score.still_at - score.charge_at))
	_cue(score.still_at, func() -> void: stage.camera.stop_shake())
	_cue(score.release, func() -> void:
		stage.camera.shake(shake, 0.55)
		stage.cabinet.flash_gems(3.0)
		released.emit())
	for i in score.hits.size():
		_cue(score.hits[i], func() -> void:
			stage.camera.shake(shake * (0.34 + 0.05 * i), 0.22)
			stage.cabinet.flash_gems(1.6))
	if RUSH_BGM.has(score.tier) and score.bgm_at >= 0.0:
		_cue(score.bgm_at, func() -> void:
			# 合図に気づくのが遅れたぶんだけ曲の途中から始めて、祝福の拍とそろえる
			AudioManager.play_bgm(RUSH_BGM[score.tier], 0.05, maxf(time - score.bgm_at, 0.0)))
	_cues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)


func _cue(at: float, action: Callable) -> void:
	_cues.append({"at": at, "action": action})


func _finish() -> void:
	_playing = false
	time = score.end
	_restore()
	if voices.is_playing():
		_tail = true
		voices.stop(CelebrationScore.SHORT_FADE)
	finished.emit()


func _stop_tail() -> void:
	if _tail:
		_tail = false
		voices.stop()


func _restore() -> void:
	fx.clear()
	if _world_touched:
		_world_touched = false
		AudioManager.set_world_level(0.0)
		if score.tier != &"normal":
			time_director.set_scale(TimeDirector.WORLD, 1.0)
			time_director.set_scale(TimeDirector.VFX, 1.0)


func _exit_tree() -> void:
	if _world_touched:
		AudioManager.set_world_level(0.0)
