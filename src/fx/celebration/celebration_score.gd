class_name CelebrationScore
extends RefCounted
## 祝福演出 1 本ぶんの時刻表。音（CelebrationVoices）と映像（CelebrationFx）は、どちらもこれだけを見て動く。
## 元の値は tools/audio/celebration.py が書き出す score.json（音の拍と文字の着地が同じ数字から決まる）。
##
## フェーズ: 予感 → 蓄積 → 静止（完全な無音・時間停止）→ 解放 → 祝福 → 余韻

enum Phase { ANTICIPATION, CHARGE, STILL, RELEASE, FESTIVAL, AFTERGLOW }

const PATH := "res://assets/audio/celebration/score.json"
const DIR := "res://assets/audio/celebration/"
const PHASE_NAMES: PackedStringArray = ["予感", "蓄積", "静止", "解放", "祝福", "余韻"]
const TIERS: Array[StringName] = [&"normal", &"bar", &"seven", &"rainbow", &"rush", &"upper", &"top"]
## 「長い演出を短くする」設定のときの長さ。静止は短くしない。
const SHORT_PHASES: PackedFloat32Array = [0.25, 0.45, 0.2, 0.4, 1.0, 0.5]
const OWN_BURST: Array[StringName] = [&"upper", &"top"]
const SHORT_FADE := 0.35

static var _data: Dictionary = {}

## 見た目と題字を決める段階（解放と祝福を受け持つほう）。
var tier: StringName
## 予感・蓄積・静止と解放の音を受け持つ段階（赤 7 から RUSH へ入るときは seven）。
var lead_tier: StringName
var label: String
var phases: PackedFloat32Array
var charge_at: float
var still_at: float
## 静止の前に画面がプツンと消える段階か（RUSH 突入・虹 7・上位・最上位）。消えない段階は、暗くなって止まるだけ。
var blackout := false
## 画面が消え始める時刻（still_at までに消え切る）と、リールの灯りが左から順に落ちる時刻（空なら落ちない）。
var cut_at: float
var lamps_off: PackedFloat32Array = []
var release: float
var festival_at: float
var after_at: float
var end: float
## 文字と衝撃が着地する時刻。
var hits: PackedFloat32Array = []
## RUSH の BGM が入る時刻（拍に乗っている）。負なら BGM は変えず、元の曲へ戻す。
var bgm_at: float = -1.0
## [{ layer, file, at, limit }]。at は音源の頭の時刻（負なら頭を切る）。limit はここから先を鳴らさない時刻（無音を守る）。
var segments: Array[Dictionary] = []
var short := false


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		if parsed is Dictionary:
			_data = parsed
		else:
			push_error("CelebrationScore: %s を読めません" % PATH)
			_data = {"lock": 0.04, "fest_at": 0.4, "cut": 0.135, "layers": {}, "tiers": {}}
	return _data


static func layers() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: String in data().layers:
		out.append(StringName(k))
	return out


static func layer_label(layer: StringName) -> String:
	return data().layers[String(layer)].label


static func layer_bus(layer: StringName) -> StringName:
	return StringName(data().layers[String(layer)].bus)


## 段階の時刻表を作る。lead を渡すと、予感〜解放の音をその段階のものにして、祝福から p_tier へつなぐ。
static func build(p_tier: StringName, lead: StringName = &"", p_short: bool = false) -> CelebrationScore:
	CelebrationTuning.load_once()
	var s := CelebrationScore.new()
	s.tier = p_tier
	s.lead_tier = lead if lead != &"" else p_tier
	var info: Dictionary = data().tiers[String(p_tier)]
	var lead_info: Dictionary = data().tiers[String(s.lead_tier)]
	s.label = info.label
	s.short = p_short and p_tier != &"normal"
	var ph := PackedFloat32Array(info.phases)
	if CelebrationTuning.phases.has(p_tier):
		ph = (CelebrationTuning.phases[p_tier] as PackedFloat32Array).duplicate()
	if s.short:
		ph = SHORT_PHASES.duplicate()
	if p_tier != &"normal":
		ph[2] = maxf(ph[2], CelebrationTuning.MIN_STILL)
	s.phases = ph
	s.charge_at = ph[0]
	s.still_at = s.charge_at + ph[1]
	s.release = s.still_at + ph[2]
	s.cut_at = s.still_at - float(data().get("cut", 0.135))
	s.blackout = info.get("blackout", false)
	for before: float in lead_info.get("lamps", []):
		s.lamps_off.append(maxf(s.still_at - before, 0.0))
	s.festival_at = s.release + ph[3]
	s.after_at = s.festival_at + ph[4]
	s.end = s.after_at + ph[5]
	for h: float in info.hits:
		if s.release + h < s.end - 0.3:
			s.hits.append(s.release + h)
	if float(info.bgm_at) >= 0.0:
		# 短縮時は、終わりに間に合う拍へ繰り上げる
		var beat := 60.0 / float(info.bpm)
		var at := float(info.bgm_at)
		while s.release + at > s.end - 0.2 and at > beat:
			at -= beat
		s.bgm_at = s.release + at
	var lead_files: Dictionary = lead_info.files
	for layer: String in lead_files.get("build", {}):
		s._add(layer, lead_files.build[layer], s.still_at - 1.8, s.cut_at if s.blackout else s.still_at)
	# プツンは見た目の段階の音（赤 7 だけなら消えず、赤 7 から RUSH へ入るときは消える）
	for layer: String in (info.files as Dictionary).get("cut", {}):
		s._add(layer, info.files.cut[layer], s.cut_at, s.still_at)
	for layer: String in lead_files.get("lock", {}):
		s._add(layer, lead_files.lock[layer], s.release - float(data().lock), s.release)
	# 解放の衝撃は当たりの音のまま。ただし上位 RUSH は空間が割れるので、必ず専用の音にする
	var burst_files: Dictionary = info.files if p_tier in OWN_BURST else lead_files
	for layer: String in burst_files.get("burst", {}):
		s._add(layer, burst_files.burst[layer], s.release, INF)
	for layer: String in (info.files as Dictionary).get("fest", {}):
		s._add(layer, info.files.fest[layer], s.release + float(data().fest_at), INF)
	return s


func _add(layer: String, file: String, at: float, limit: float) -> void:
	segments.append({"layer": StringName(layer), "file": file, "at": at, "limit": limit})


func phase_at(t: float) -> Phase:
	if t < charge_at:
		return Phase.ANTICIPATION
	if t < still_at:
		return Phase.CHARGE
	if t < release:
		return Phase.STILL
	if t < festival_at:
		return Phase.RELEASE
	if t < after_at:
		return Phase.FESTIVAL
	return Phase.AFTERGLOW


## 静止の間は進まない「見た目の時刻」。粒や揺らぎはこれで動かすので、空中でぴたりと止まる。
func visual_time(t: float) -> float:
	return t if t < still_at else maxf(still_at, t - (release - still_at))


## ゲームの音全体（BGM・環境音・効果音）の音量（dB）とローパス（Hz）。演出の時刻だけで決まる。
func world_level(t: float) -> Vector2:
	if tier == &"normal":
		return Vector2(-4.0 * (1.0 - smoothstep(0.35, end, t)), 20000.0)
	if t < charge_at:
		var a := t / maxf(charge_at, 0.01)
		return Vector2(lerpf(0.0, -16.0, a), 20000.0 * pow(0.045, a))
	if t < cut_at:
		return Vector2(lerpf(-16.0, -44.0, (t - charge_at) / maxf(cut_at - charge_at, 0.01)), 900.0)
	var back := bgm_at if bgm_at >= 0.0 else after_at
	if t < back:
		return Vector2(-80.0, 900.0)
	var b := clampf((t - back) / maxf(end - back, 0.05), 0.0, 1.0)
	return Vector2(lerpf(-22.0, 0.0, sqrt(b)), 20000.0 * pow(0.06, 1.0 - b) if b < 1.0 else 20000.0)
