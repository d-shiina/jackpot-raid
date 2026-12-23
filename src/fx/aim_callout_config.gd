class_name AimCalloutConfig
extends Resource
## 「狙え！」の見せ方の調整値（AimCallout）。見た目だけで、結果には関与しない。位置と大きさは画面の高さに対する比。

@export_group("飛び込み")
## 帯が飛び込んで止まるまでの秒。
@export var slam_time: float = 0.22
## 大きく出しておく秒（リールが回り始めて停止を受け付けるまでに、おおむね終わる長さ）。
@export var hold_time: float = 1.0
## 小さな札へ縮む秒。
@export var settle_time: float = 0.25
## 帯の中心の高さ・帯の太さ。リール窓の上端（約 0.40）にかけない。
@export var band_y: float = 0.265
@export var band_height: float = 0.205
@export var shake: float = 0.35
@export var flash: float = 0.4

@export_group("札")
## 全リールが止まるまで残す札の、中心の高さと、飛び込みに対する大きさ。
@export var badge_y: float = 0.178
@export var badge_scale: float = 0.5
## 札のゆっくりした明滅の周期（秒）と深さ。リールの位置とは無関係。
@export var pulse_time: float = 1.1
@export var pulse_amount: float = 0.35
