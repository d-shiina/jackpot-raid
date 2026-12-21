class_name EquipVfxConfig
extends Resource
## 装備の強化・覚醒・系統の発光の調整値（見た目だけ）。結果には影響しない。
## 仕様: 強化 +0〜+3、エンチャント覚醒、真覚醒、系統（雷神・炎帝・氷結・血族・精霊・時空・守護・黄金）。

## 強化段階ごとの設定。添字が強化値（+0〜+3）。
@export var levels: Array[Dictionary] = [
	{"intensity": 0.0, "face": 0.0, "band": 0.0, "pulse": 0.0, "particles": 0, "light": 0.0},
	{"intensity": 0.55, "face": 0.0, "band": 0.0, "pulse": 0.25, "particles": 0, "light": 0.3},
	{"intensity": 0.85, "face": 0.04, "band": 0.35, "pulse": 0.20, "particles": 10, "light": 0.6},
	{"intensity": 1.15, "face": 0.08, "band": 0.6, "pulse": 0.15, "particles": 26, "light": 1.0},
]
## エンチャント覚醒: 流れる帯とオーラの膜が加わる。
@export var enchant: Dictionary = {"intensity": 1.4, "face": 0.10, "band": 0.9, "pulse": 0.25, "particles": 48, "light": 1.5, "shell": 0.012, "iridescence": 0.0}
## 真覚醒: 玉虫色に変わり、粒が増える。
@export var true_awaken: Dictionary = {"intensity": 1.7, "face": 0.14, "band": 1.0, "pulse": 0.30, "particles": 90, "light": 2.2, "shell": 0.02, "iridescence": 0.65}
## 系統ごとの色とゆらぎ。tint が主の色、tint2 が流れる帯の色。
@export var elements: Dictionary = {
	&"none": {"name": "無", "tint": Color(0.55, 0.85, 1.0), "tint2": Color(1.0, 1.0, 1.0), "noise": 0.0, "scroll": 0.35},
	&"thunder": {"name": "雷神", "tint": Color(0.75, 0.70, 1.0), "tint2": Color(1.0, 1.0, 0.55), "noise": 0.9, "scroll": 1.6},
	&"flame": {"name": "炎帝", "tint": Color(1.0, 0.42, 0.12), "tint2": Color(1.0, 0.85, 0.30), "noise": 0.7, "scroll": 0.8},
	&"frost": {"name": "氷結", "tint": Color(0.55, 0.85, 1.0), "tint2": Color(0.90, 1.0, 1.0), "noise": 0.15, "scroll": 0.15},
	&"blood": {"name": "血族", "tint": Color(0.85, 0.08, 0.16), "tint2": Color(1.0, 0.35, 0.45), "noise": 0.35, "scroll": 0.25},
	&"spirit": {"name": "精霊", "tint": Color(0.40, 1.0, 0.55), "tint2": Color(0.90, 1.0, 0.60), "noise": 0.25, "scroll": 0.30},
	&"time": {"name": "時空", "tint": Color(0.60, 0.40, 1.0), "tint2": Color(0.40, 0.95, 1.0), "noise": 0.4, "scroll": -0.30},
	&"guard": {"name": "守護", "tint": Color(0.45, 0.65, 1.0), "tint2": Color(0.95, 0.95, 1.0), "noise": 0.0, "scroll": 0.20},
	&"gold": {"name": "黄金", "tint": Color(1.0, 0.78, 0.25), "tint2": Color(1.0, 0.97, 0.75), "noise": 0.1, "scroll": 0.45},
}

## 攻撃の見た目。成立役 → 形（slash 斬撃 / bolt 稲妻 / shield 盾 / ring 輪）。見た目だけで、与えるダメージには関与しない。
@export var attack_shapes: Dictionary = {
	&"sword": &"slash", &"bolt": &"bolt", &"shield": &"shield", &"skull": &"slash", &"seven": &"slash", &"wild": &"slash",
	&"heart": &"ring", &"gem": &"ring",
}
## 系統（筐体）ごとの攻撃の癖。count 回数、gap 間隔（秒）、size 大きさ、speed 速さ、roll 1 発ごとの傾き（度）。
@export var attack_styles: Dictionary = {
	&"none": {"count": 1, "gap": 0.0, "size": 1.0, "speed": 1.0, "roll": 0.0},
	&"thunder": {"count": 2, "gap": 0.07, "size": 0.9, "speed": 1.7, "roll": 70.0},
	&"flame": {"count": 1, "gap": 0.0, "size": 1.5, "speed": 0.75, "roll": 0.0},
	&"frost": {"count": 1, "gap": 0.0, "size": 1.1, "speed": 0.9, "roll": 0.0},
	&"blood": {"count": 2, "gap": 0.12, "size": 1.1, "speed": 1.0, "roll": 100.0},
	&"spirit": {"count": 1, "gap": 0.0, "size": 1.0, "speed": 1.0, "roll": 0.0},
	&"time": {"count": 4, "gap": 0.14, "size": 0.9, "speed": 1.1, "roll": 45.0},
	&"guard": {"count": 1, "gap": 0.0, "size": 1.3, "speed": 0.9, "roll": 0.0, "shape": &"shield"},
	&"gold": {"count": 1, "gap": 0.0, "size": 1.2, "speed": 1.0, "roll": 0.0},
}
