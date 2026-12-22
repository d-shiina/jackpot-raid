class_name PerfectSigilConfig
extends Resource
## PERFECT 魔法陣演出（docs/PERFECT_SIGIL.md）の調整値。見せ方だけで、結果には効かない。
## 層ごとの回転・光、粒の量、音ごとの音量は scenes/fx/perfect_sigil.tscn の各ノードにある。

@export_group("色")
@export var gold: Color = Color(1.0, 0.76, 0.30)
@export var teal: Color = Color(0.22, 1.0, 0.90)

@export_group("完成の時刻（第 3 停止からの秒数）")
## 円環が噛み合うまで。
@export var still_at: float = 0.10
## 静止と完全な無音が終わり、解放する時刻。still_at から 0.2 秒を下回らせない。
@export var release_at: float = 0.30
## ALL PERFECT の文字が着地する時刻（音の着地は解放の 0.2 秒後に入っている）。
@export var title_at: float = 0.50
## 魔力が敵へ届き、ダメージと攻撃を見せる時刻。
@export var strike_at: float = 0.78
## 大当たりのとき、祝福演出へ引き継ぐ時刻。これより前に魔法陣の音は消えている。
@export var handoff_at: float = 1.20
@export var end_at: float = 1.50
## 「長い演出を短くする」設定のとき、解放のあとを縮める割合。静止の長さは変えない。
@export_range(0.2, 1.0) var short_scale: float = 0.6

@export_group("途中の段階")
## 充填が満ちるまでの秒数（第 2 停止から）。満ちても、止めるまで待ち続ける。
@export var charge_time: float = 2.6
## 第 2 停止のあとの、画面周辺の暗さ。
@export_range(0.0, 1.0) var dim: float = 0.42
## 運命干渉など、ほかの演出が同時に出ているときに魔法陣を控える割合。
@export_range(0.0, 1.0) var yield_level: float = 0.62
@export var break_time: float = 0.75
## レバーを引いたとき、残っている余韻を消す秒数。
@export var clear_time: float = 0.14

## 静止の間の暗さ。1 に近いほど、中央の光だけになる（止まった魔法陣がうっすら見える程度にしてある）。
@export_range(0.0, 1.0) var still_dark: float = 0.86

@export_group("解放")
@export var shake: float = 0.95
@export var shake_time: float = 0.34
@export_range(0.0, 1.0) var flash: float = 0.5
@export var refraction: float = 1.25
## 解放で魔法陣が広がる倍率。
@export var burst_scale: float = 2.5
