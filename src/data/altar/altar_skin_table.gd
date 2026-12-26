class_name AltarSkinTable
extends Resource
## 装備と祭壇の見た目の対応表（docs/FATE_ENGINE.md）。見た目だけで、装備の効果・セットの判定には関与しない。
## 部位ごとに別々に決まるので、違うシリーズを混ぜても成り立つ。

## 装備 ID → { series: 形のシリーズ, tint: 宝石の色に掛ける色（省略可） }
@export var items: Dictionary = {
	&"shrine_cabinet": {"series": &"shrine"},
	&"thunder_eye_cabinet": {"series": &"thunder"},
	&"blood_altar_cabinet": {"series": &"blood"},
	&"bastion_cabinet": {"series": &"bastion"},
	&"thunder_lever": {"series": &"thunder"},
	&"blood_lever": {"series": &"blood"},
	&"iron_lever": {"series": &"bastion"},
	&"golden_lever": {"series": &"shrine", "tint": Color(3.2, 0.92, 0.36)},
	&"hourglass_lever": {"series": &"shrine", "tint": Color(2.1, 0.62, 1.22)},
	&"thunder_button": {"series": &"thunder"},
	&"fang_button": {"series": &"blood"},
	&"heart_button": {"series": &"blood", "tint": Color(1.0, 2.4, 2.6)},
	&"stone_button": {"series": &"shrine"},
	&"sword_button": {"series": &"bastion"},
	&"maw_cabinet": {"series": &"maw"},
	&"maw_lever": {"series": &"maw"},
	&"maw_button": {"series": &"maw"},
	&"orrery_cabinet": {"series": &"orrery"},
	&"orrery_lever": {"series": &"orrery"},
	&"orrery_button": {"series": &"orrery"},
	&"kaisen_cabinet": {"series": &"kaisen"},
	&"kaisen_lever": {"series": &"kaisen"},
	&"kaisen_button": {"series": &"kaisen"},
	&"cursed_idol_button": {"series": &"blood", "tint": Color(0.62, 1.4, 4.4)},
}
## シリーズ（セット）ID → 形のシリーズ。鍛冶屋でシリーズを変えた装備は、こちらの形になる。
@export var sets: Dictionary = {&"thunder_legacy": &"thunder", &"blood_pact": &"blood", &"maw_feast": &"maw", &"orrery_core": &"orrery", &"kaisen_don": &"kaisen"}
## 何も付けていない部位の形。
@export var default_series: StringName = &"shrine"
## シリーズごとの光。color 回路と魔法陣、accent 起動の光、kind 魔法陣の骨組み（altar_circle.gdshader）、
## jitter 放電、beat 脈動（1 秒あたり。0 で無し）、low 光る部分の強さの補正、heart 起動核の中心の光の強さ（省くと 1。中の飾りを見せたいときに下げる）。
@export var series: Dictionary = {
	&"shrine": {"color": Color(0.26, 0.95, 0.80), "accent": Color(1.0, 0.86, 0.50), "kind": 0, "jitter": 0.0, "beat": 0.0, "rune": Color(1.0, 0.80, 0.38)},
	&"thunder": {"color": Color(0.42, 0.72, 1.0), "accent": Color(1.0, 0.93, 0.55), "kind": 1, "jitter": 1.0, "beat": 0.0, "rune": Color(1.0, 0.86, 0.42)},
	&"blood": {"color": Color(1.0, 0.16, 0.20), "accent": Color(1.0, 0.45, 0.36), "kind": 2, "jitter": 0.0, "beat": 1.05, "rune": Color(1.0, 0.36, 0.28)},
	&"bastion": {"color": Color(0.56, 0.80, 1.0), "accent": Color(1.0, 0.94, 0.82), "kind": 3, "jitter": 0.0, "beat": 0.0, "rune": Color(0.80, 0.92, 1.0)},
	&"maw": {"color": Color(1.0, 0.50, 0.12), "accent": Color(1.0, 0.74, 0.34), "kind": 4, "jitter": 0.0, "beat": 0.7, "rune": Color(1.0, 0.62, 0.24)},
	&"orrery": {"color": Color(0.46, 0.42, 1.0), "accent": Color(1.0, 0.86, 0.58), "kind": 5, "jitter": 0.0, "beat": 0.0, "rune": Color(1.0, 0.88, 0.56)},
	&"kaisen": {"color": Color(0.26, 0.80, 1.0), "accent": Color(1.0, 0.62, 0.36), "kind": 0, "jitter": 0.0, "beat": 0.0, "rune": Color(1.0, 0.84, 0.46), "heart": 0.25},
}
## 魔導基板 ID → 回路の流れ方。color を書くと筐体のシリーズの色より優先する。
@export var boards: Dictionary = {
	&"": {"speed": 0.22, "beads": 9.0},
	&"fever_board": {"speed": 0.60, "beads": 14.0, "color": Color(1.0, 0.56, 0.22)},
	&"afterglow_board": {"speed": 0.10, "beads": 5.0, "color": Color(1.0, 0.80, 0.46)},
	&"reverse_board": {"speed": -0.30, "beads": 9.0, "color": Color(0.72, 0.52, 1.0)},
	&"ceiling_board": {"speed": 0.16, "beads": 22.0, "color": Color(0.50, 0.86, 1.0)},
	&"chain_board": {"speed": 0.42, "beads": 18.0, "color": Color(0.50, 1.0, 0.62)},
	&"kakuhen_board": {"speed": 0.50, "beads": 7.0, "color": Color(1.0, 0.46, 0.72)},
}


## 装備 1 つの見た目。set_id は鍛冶屋で変えたあとのシリーズ（変えていなければ装備の元のシリーズ）。
func look_of(item: EquipmentData, set_id: StringName) -> Dictionary:
	if item == null:
		return {"series": default_series, "tint": Color.WHITE}
	var d: Dictionary = items.get(item.id, {})
	if set_id != item.set_id and sets.has(set_id):
		return {"series": sets[set_id], "tint": Color.WHITE}
	return {"series": d.get("series", sets.get(set_id, default_series)), "tint": d.get("tint", Color.WHITE)}
