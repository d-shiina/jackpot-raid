class_name AltarItem3D
extends RefCounted
## 店の棚や整備台に置く、祭壇の部品の見本。戦闘の祭壇と同じモデルと色（data/altar_skins.tres）を使う。
## 動かさない置物なので、処理は止めておく。

const FX: AltarFxConfig = preload("res://data/altar_fx.tres")


## 部位（cabinet / lever / button）と装備から見本を作る。対応する形がなければ null。
static func make(kind: StringName, item: EquipmentData) -> Node3D:
	var look := FateEngine3D.SKINS.look_of(item, item.set_id)
	var skin: Dictionary = FateEngine3D.SKINS.series[look.series]
	var root := Node3D.new()
	match kind:
		&"lever":
			var core := ActivationCore3D.new()
			root.add_child(core)
			core.build(FX)
			core.set_look(look, skin)
			core.ready_glow = true
			core._process(0.0)
			core.rotation_degrees.x = 58.0
		&"button":
			var button := StopCrystal3D.new()
			root.add_child(button)
			button.build(FX, "", 1)
			button.set_look(look, skin)
			button._process(0.0)
			button.rotation_degrees.x = 58.0
		&"cabinet":
			AltarLib.place(root, "Body", "reel_%s" % look.series)
			for i in 3:
				var drum := PropLib.place(root, &"item_reel", Vector3((i - 1) * Cabinet3D.MODEL_LCD_PITCH, 0.86, 0.10), 0.0, 0.5)
				drum.name = "Drum%d" % i
		_:
			root.free()
			return null
	for l: Light3D in root.find_children("*", "Light3D", true, false):
		l.visible = false
	# 魔法陣と波紋の板は、置物の大きさを測る邪魔になるので外す（このあと処理は動かない）
	for n: String in ["Circle", "Ripple"]:
		for disc: Node in root.find_children(n, "MeshInstance3D", true, false):
			disc.free()
	root.process_mode = Node.PROCESS_MODE_DISABLED
	return root
