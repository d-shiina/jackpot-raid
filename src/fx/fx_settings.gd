extends Node
## 演出に関するユーザー設定（アクセシビリティ含む）。autoload 名: FxSettings
## 演出側のコードはここを見て強さを決める。ゲームロジックからは参照しない。

signal changed

## 画面振動・リール振動を有効にするか。
var shake_enabled: bool = true:
	set(v):
		shake_enabled = v
		changed.emit()
## 振動の強さの倍率。
var shake_scale: float = 1.0:
	set(v):
		shake_scale = v
		changed.emit()
## モーションブラーを有効にするか。
var motion_blur_enabled: bool = true:
	set(v):
		motion_blur_enabled = v
		changed.emit()
## モーションブラーの強さの倍率。
var motion_blur_scale: float = 1.0:
	set(v):
		motion_blur_scale = v
		changed.emit()
## 点滅軽減。true のとき全画面フラッシュや高速点滅を弱める。
var reduce_flashing: bool = false:
	set(v):
		reduce_flashing = v
		changed.emit()
## 演出スキップ。true のとき始動演出（フリーズ等）を最短にする。
var skip_long_fx: bool = false:
	set(v):
		skip_long_fx = v
		changed.emit()

## 戦闘の演出の速さ。リールの速さ・目押しの判定・結果には影響しない。
enum BattleTempo { CINEMATIC, STANDARD, FAST, MINIMAL }
var battle_tempo: int = BattleTempo.STANDARD:
	set(v):
		battle_tempo = clampi(v, 0, 3)
		changed.emit()
## 必殺技（大当たりの一撃）の専用演出を、いつ流すか。
enum SpecialMode { ALWAYS, FIRST_ONLY, NEVER }
var special_mode: int = SpecialMode.ALWAYS:
	set(v):
		special_mode = clampi(v, 0, 2)
		changed.emit()
## 戦闘のダメージの数字の大きさ。
var damage_number_scale: float = 1.0:
	set(v):
		damage_number_scale = clampf(v, 0.6, 1.5)
		changed.emit()
## ボスの登場演出を見せるか（切ると、ふつうの敵と同じ短い登場になる）。
var boss_intro: bool = true:
	set(v):
		boss_intro = v
		changed.emit()
## キャラクターの吹き出し（ReactionBubbles）を出すか。
var reactions: bool = true:
	set(v):
		reactions = v
		changed.emit()
## 背景のぼかし（被写界深度）を使うか。
var dof_enabled: bool = true:
	set(v):
		dof_enabled = v
		changed.emit()

## VFX の品質（0 低 / 1 中 / 2 高）。粒の数・浮遊物の数・模様の細かさを変える。結果には関与しない。
var vfx_quality: int = 2:
	set(v):
		vfx_quality = clampi(v, 0, 2)
		changed.emit()

## 目押しガイド（判定ラインの照準）を出すか。
var aim_guide: bool = true:
	set(v):
		aim_guide = v
		changed.emit()
## 停止直後の判定に、ずれの大きさ（ミリ秒）と、狙った絵柄が止まった段も出すか。
var aim_detail: bool = false:
	set(v):
		aim_detail = v
		changed.emit()

## ---- ここから 3 つは目押しの遊びやすさの設定。演出ではないが、保存と画面が同じなのでここに置く。
## ロジックはここを読まない。表示側（Cabinet3D・main_3d・練習モード）が SlotMachine と SlotGame へ渡す。 ----
## リールの基準の速さ（SlotConfig.SPEED_MODES の番号）。次の回転から反映。
var reel_speed_mode: int = SlotConfig.SPEED_DEFAULT:
	set(v):
		reel_speed_mode = clampi(v, 0, SlotConfig.SPEED_MODES.size() - 1)
		changed.emit()
## 入力の補正（ミリ秒、-100〜+100、5 刻み）。+ にすると、押した時刻をその分だけ早かったとみなす（いつも「遅い」と出る人は +）。
## 目押しの評価だけに効く。リールが止まる位置は変わらない。
const OFFSET_LIMIT := 100
const OFFSET_STEP := 5
var input_offset_ms: int = 0:
	set(v):
		input_offset_ms = clampi(roundi(v / float(OFFSET_STEP)) * OFFSET_STEP, -OFFSET_LIMIT, OFFSET_LIMIT)
		changed.emit()
## 「狙え！」の絵柄を、その回転の間だけ自動で刻印するか。見た目だけで、評価の基準は変えない。
var auto_mark: bool = true:
	set(v):
		auto_mark = v
		changed.emit()

## 刻印した絵柄の見せ方。FRAME = A 金の光（既定）/ OUTLINE = B 輪郭だけ / PLATE = C 背景の反転。
enum MarkStyle { FRAME, OUTLINE, PLATE }
const MARK_STYLE_NAMES: Array[String] = ["A 金の光", "B 輪郭の光", "C 背景の反転"]
var mark_style: int = MarkStyle.FRAME:
	set(v):
		mark_style = clampi(v, 0, 2)
		changed.emit()

## 刻印した絵柄の PERFECT の幅（%。GameRules.aim_window_choices のどれか）。
var aim_window_percent: int = 100:
	set(v):
		aim_window_percent = clampi(v, 100, 150)
		changed.emit()
## 連続 PERFECT のあいだ、次のリールの幅を少し広げるか。
var aim_chain: bool = false:
	set(v):
		aim_chain = v
		changed.emit()
## 目で追う補助（刻印の残像・ラインへ寄る光・窓に入る前の光）を出すか。値は data/aim_assist.tres。
var aim_visual: bool = true:
	set(v):
		aim_visual = v
		changed.emit()
## 予兆音。正解の瞬間は鳴らさず、その手前だけを知らせる（docs/AIM_TUNING.md 9 章）。
enum AimCue { OFF, PULSE, APPROACH, SINGLE }
const AIM_CUE_NAMES: Array[String] = ["なし", "A 周期音", "B 接近音", "C 先行音"]
var aim_cue: int = AimCue.APPROACH:
	set(v):
		aim_cue = clampi(v, 0, AIM_CUE_NAMES.size() - 1)
		changed.emit()
## 先行音（C）を、中心より何ミリ秒前に鳴らすか。
var aim_cue_lead_ms: int = 250:
	set(v):
		aim_cue_lead_ms = clampi(v, 50, 400)
		changed.emit()
## 予兆音の音量（0〜1）。
var aim_cue_volume: float = 0.7:
	set(v):
		aim_cue_volume = clampf(v, 0.0, 1.0)
		changed.emit()

## 比較用の組み合わせ（A 現行 / B 視覚だけ / C 音だけ / D 視覚と音 / E 視覚と音と幅）。
const AIM_PRESET_WIDTH := 120
const AIM_PRESET_NAMES: Array[String] = ["A 現行", "B 視覚", "C 音", "D 視覚＋音", "E 視覚＋音＋幅"]


func apply_aim_preset(i: int) -> void:
	aim_visual = i in [1, 3, 4]
	aim_cue = AimCue.APPROACH if i in [2, 3, 4] else AimCue.OFF
	aim_window_percent = AIM_PRESET_WIDTH if i == 4 else 100
	aim_chain = false


## いまの設定に当てはまる組み合わせ（-1 はどれでもない）。
func aim_preset() -> int:
	var cue := aim_cue != AimCue.OFF
	if aim_chain:
		return -1
	if aim_window_percent != 100:
		return 4 if aim_visual and cue and aim_window_percent == AIM_PRESET_WIDTH else -1
	return (1 if aim_visual else 0) + (2 if cue else 0)

## 演出専用の乱数。ゲーム進行用の乱数とは別系列。
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()


func shake_amount(base: float) -> float:
	return base * shake_scale if shake_enabled else 0.0


func flash_amount(base: float) -> float:
	return base * (0.25 if reduce_flashing else 1.0)


func blur_amount(base: float) -> float:
	return base * motion_blur_scale if motion_blur_enabled else 0.0
