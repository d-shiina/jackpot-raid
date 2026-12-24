class_name AltarFxConfig
extends Resource
## 祭壇の動きと光の時間・強さ（見た目だけ）。どれも入力の受付やリールの始動を待たせない。

@export_group("起動核（押した瞬間からの秒）")
@export var press_depth: float = 0.034
@export var sink_time: float = 0.035
@export var converge_at: float = 0.04       ## 内部の光が中心へ集まる
@export var ring_at: float = 0.08           ## 魔導リングが速く回る
@export var absorb_at: float = 0.12         ## 欠片から魔力が流れ込む
@export var circuit_at: float = 0.16        ## 祭壇の回路に光が走る
@export var reel_at: float = 0.22           ## リールの枠が光る
@export var rise_at: float = 0.20
@export var press_end: float = 0.35         ## 元の位置へ戻る
@export var ring_speed: float = 0.5         ## 操作できる間のリングの回転（ラジアン/秒）
@export var ring_boost: float = 11.0        ## 押した直後の回転

@export_group("運命の欠片")
@export var load_gather: float = 0.10       ## 光が集まる
@export var load_step: float = 0.11         ## 1 個ずつの間隔
@export var load_drop: float = 0.15         ## 1 個が受けに収まるまで。全体は gather + step × 2 + drop ≒ 0.5 秒
@export var spend_flash: float = 0.07       ## 強く光る
@export var spend_crack: float = 0.13       ## 亀裂が入りきる
@export var spend_fly: float = 0.30         ## 粒子が起動核へ届くまで
@export var gain_time: float = 0.45         ## 追加の欠片が組み上がる
@export var gain_label_time: float = 1.1
@export var chips: int = 16                 ## 砕けた破片の数

@export_group("停止結晶")
@export var cap_depth: float = 0.022
@export var ripple_time: float = 0.34
@export var perfect_time: float = 0.75

@export_group("回路と覚醒")
@export var wave_speed: float = 4.2         ## 光の波の速さ（m/秒）
@export var wave_gain: float = 0.35         ## 光の波の強さの倍率（合図ごとの強さに掛ける）
@export var circuit_idle: float = 0.48      ## ふだんの線の明るさ
@export var circuit_dim: float = 0.22
@export var circuit_flow: float = 0.0       ## 線の中を常に流れる光の粒。0 で動かない（D-090）
@export var resonance_time: float = 1.0
@export var awaken_time: float = 1.9
@export var petal_open_deg: float = 62.0

@export_group("運命解放のレバーと必殺技のボタン")
@export var fate_slam_at: float = 0.50      ## レバーを倒しはじめてから叩きつけるまで（音 release_start の時刻と合わせる）
@export var seal_open_deg: float = 118.0    ## 必殺技の蓋の開く角度

@export_group("上位 RUSH の変形")
@export var ascend_time: float = 1.7        ## 開ききるまで
@export var ascend_fold_time: float = 0.7   ## たたむまで
## 刃の開く角度（真上から外へ、度）と大きさ。最後の 1 枚は神域だけ。
@export var ascend_blade_deg: PackedFloat32Array = PackedFloat32Array([15.0, 38.0, 60.0, 81.0, 101.0])
@export var ascend_blade_size: PackedFloat32Array = PackedFloat32Array([0.82, 1.0, 0.95, 0.80, 0.62])
@export var ascend_ring_speed: float = 0.16 ## 神域の歯車の輪の回転（ラジアン/秒）
