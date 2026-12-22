class_name CharacterData
extends Resource
## プレイヤーキャラクター 1 人ぶんの見た目のデータ。見た目だけで、抽選・戦闘・セーブには関わらない。
## 骨の名前と動きは全キャラ共通（tools/blender/build_character.py）。増やすときは GLB とこのデータを足すだけでよい。

@export var id: StringName = &""
@export var display_name: String = ""
@export var model: PackedScene
## HUD の顔（512×512、透過）。いまは 3D モデルから撮ったもの（tools/blender/render_portrait.py）。
@export var portrait: Texture2D
## 全高 1.0 のモデルに掛ける大きさの補正（帽子などで背が変わるぶん）。
@export var scale: float = 1.0
## 動力石の発光の強さ（ふだん / RUSH の動きのとき）。
@export var glow: float = 1.6
@export var glow_rush: float = 4.5
## 瞳の位置（全高を 1 としたときの、中心からの横・高さ・前）。必殺技で図柄を映すのに使う。
@export var eye := Vector3(0.0425, 0.796, 0.09)
