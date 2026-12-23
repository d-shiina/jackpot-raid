class_name ActionCodec
extends RefCounted
## SpinAction と、送受信できる値（辞書）の行き来。中身は数値・文字・配列だけなので、どの端末でも同じ計算になる。

static var _fields: Dictionary = {}


static func _props() -> Dictionary:
	if _fields.is_empty():
		var blank := SpinAction.new()
		for p in (blank.get_script() as Script).get_script_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				_fields[p.name] = typeof(blank.get(p.name))
	return _fields


## 内部成立の情報（flag）は、まだ揃えていない役を仲間に明かすことになるので送らない。
static func encode(a: SpinAction) -> Dictionary:
	var out := {}
	for k: String in _props():
		if k != "flag":
			out[k] = a.get(k)
	return out


## 型が合わない値は捨てる（既定値のまま）。
static func decode(d: Variant) -> SpinAction:
	var a := SpinAction.new()
	if not d is Dictionary:
		return a
	var props := _props()
	for k: String in props:
		if not (d as Dictionary).has(k) or typeof(d[k]) != props[k]:
			continue
		if k == "wins":
			a.wins.clear()
			for w: Variant in d.wins:
				if w is Dictionary and w.has("symbol") and w.has("line"):
					a.wins.append(w)
		else:
			a.set(k, d[k])
	return a


static func encode_all(list: Array[SpinAction]) -> Array:
	return list.map(encode)


static func decode_all(list: Variant) -> Array[SpinAction]:
	var out: Array[SpinAction] = []
	if list is Array:
		for x: Variant in (list as Array).slice(0, 64):
			out.append(decode(x))
	return out
