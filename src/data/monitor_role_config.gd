class_name MonitorRoleConfig
extends Resource
## 役が揃ったときのモニター（リールの後ろの戦場の映像）の演出の値（data/monitor_role.tres）。見た目だけで、結果には関わらない。

@export_group("時間（秒）")
## リールのラインが光り始めてから、モニターへ伝わるまで。
@export_range(0.0, 0.6, 0.01) var delay: float = 0.10
## 演出の長さ（ふつうの当たり・大きい当たり）。
@export_range(0.3, 3.0, 0.05) var time: float = 1.15
@export_range(0.3, 3.0, 0.05) var big_time: float = 1.55
## 次の回転を始めたときに消えるまで。目押しの邪魔をしないように短くする。
@export_range(0.0, 0.5, 0.01) var cut_time: float = 0.12

@export_group("強さ")
@export_range(0.0, 1.5, 0.05) var amount: float = 0.85
@export_range(0.0, 1.5, 0.05) var big_amount: float = 1.1
## 点滅軽減の設定のときに掛ける割合。
@export_range(0.0, 1.0, 0.05) var calm: float = 0.45
## 戦場の主人公のまわりに出す粒の数（画質「低」では出さない）。
@export var motes: int = 26
@export var light_energy: float = 2.6

@export_group("絵柄の像")
## 中心（画面に対する割合）、高さ、並べる間隔（高さに対する割合）。リールの窓の上端（0.41）より上に収める。
## 大きい当たりでは「3 LINES!」などの文字と敵の行動予告の間に小さめに出す。
@export var symbol_place: Vector4 = Vector4(0.5, 0.265, 0.225, 0.26)
@export var big_symbol_place: Vector4 = Vector4(0.5, 0.187, 0.115, 0.90)

@export_group("模様")
## 役 → 模様の種類（shaders/monitor_role.gdshaderinc の role_kind）。無い役は 0（金の光条）。
@export var kinds: Dictionary[StringName, int] = {&"sword": 1, &"shield": 2, &"heart": 3, &"bolt": 4, &"skull": 5, &"gem": 6}
