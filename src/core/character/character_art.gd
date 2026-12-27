class_name CharacterArt
extends RefCounted
## キャラクターごとの「回し方」（docs/CHARACTER_PLAYSTYLES.md）。1 回転ごとに呼ばれ、その回転に足す技（SpinAction.skills）を返す。
## 種類は 3 つ。どれもボタンも確認も増やさず、いつもの回転から勝手にたまり、勝手に放たれる。
##   edge     … 剣気。攻撃役と PERFECT でたまり、ターンの最後の回転で攻撃役をそろえると一閃になる（1 ターンで区切る）
##   chant    … 詠唱。そろえた役が材料になり、決まった数で大魔法が出る（ターンをまたいでたまる）
##   magazine … 弾倉。攻撃役で撃ち、それ以外の回転で装填する（1 回転ごとに残りが動く）
## 値は CharacterAbility.art_values（tools/data/gen_characters.py）に、真覚醒の AwakenStyleData.heroes の art を重ねたもの。
## 乱数・時刻・ノードに依存しない。計算は整数だけ。

var kind: StringName = &""
## いま効いている値（基本 + 真覚醒）。
var v: Dictionary = {}
## 剣気の量、または残りの弾数。
var value: int = 0
## 詠唱の材料（役の名前。血の材料は &"blood"）。
var pot: Array[StringName] = []
## RUSH の回転で続いている数。
var streak: int = 0
## 雑食装填: 次の射撃の弾の種類（役の名前か &"miss"）。
var loaded: StringName = &""
## このターンにそろえた役と、大きい技を放ったか。
var seen: Array[StringName] = []
var fired: bool = false
var _base: Dictionary = {}


func _init(p_kind: StringName = &"", values: Dictionary = {}) -> void:
	kind = p_kind
	_base = values
	v = values.duplicate()


func copy() -> CharacterArt:
	var c := CharacterArt.new(kind, _base)
	c.v = v.duplicate()
	c.value = value
	c.pot = pot.duplicate()
	c.streak = streak
	c.loaded = loaded
	c.seen = seen.duplicate()
	c.fired = fired
	return c


## 真覚醒の値を重ねる（{} なら基本に戻す）。たまっている量は変えない。
func tune(over: Dictionary) -> void:
	v = _base.duplicate()
	v.merge(over, true)


func n(key: String, fallback: int = 0) -> int:
	return int(v.get(key, fallback))


func begin_battle() -> void:
	value = n("cap") if kind == &"magazine" else 0
	pot.clear()
	streak = 0
	loaded = &""
	begin_turn()


func begin_turn() -> void:
	seen.clear()
	fired = false
	if kind == &"magazine" and n("blood") == 0:
		value = maxi(value, n("quick"))   # 空のまま始まるターンはない


## 1 回転ぶん。roles: そろえた役、perfect: PERFECT のリールの数、last: ターンの最後の通常の回転か、rush: RUSH の回転か。
func on_spin(roles: Array, perfect: int, last: bool, rush: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match kind:
		&"edge": _edge(roles, perfect, last, rush, out)
		&"chant": _chant(roles, perfect, last, rush, out)
		&"magazine": _magazine(roles, perfect, last, rush, out)
	if not rush:
		for r: StringName in roles:
			if not seen.has(r):
				seen.append(r)
	return out


## 必殺技の回数に足す数。
func ultimate_hits() -> int:
	return value / maxi(n("ultimate_div", 1), 1) if kind == &"magazine" else 0


## 必殺技を放った（弾倉は空になる）。
func on_ultimate() -> void:
	if kind == &"magazine":
		value = 0


static func _attacks(roles: Array) -> bool:
	return roles.any(func(r: StringName) -> bool: return not SpinAction.is_support(r))


## 技 1 つ。big なら、ターンの最後に締めの一撃として見せる。
func _skill(label: String, role: StringName, power: int, more: Dictionary = {}) -> Dictionary:
	var s := {"art": kind, "label": label, "role": role, "power": power, "hits": 1, "echo": 0, "others": 0, "pay": 0, "leech": 0, "heal": 0, "block": 0,
		"volt": 0, "pierce": false, "big": false, "fx": StringName("art_" + String(kind))}
	s.merge(more, true)
	return s


# ---------------------------------------------------------------- 剣気

func _edge(roles: Array, perfect: int, last: bool, rush: bool, out: Array[Dictionary]) -> void:
	var attack := _attacks(roles)
	if rush:   # 連撃が途切れるまで、斬る回数が増えていく
		streak = mini(streak + 1, n("rush_cap")) if attack else streak / 2
		if attack:
			out.append(_skill("連撃乱舞", &"sword", n("rush_power"), {"hits": streak, "echo": streak * n("rush_echo")}))
		return
	if attack:
		value += n("per_attack") + perfect * n("per_perfect")
	elif roles.is_empty():
		value += n("per_miss")
	elif n("per_new") == 0:
		value += perfect * n("per_perfect_guard")
	for r: StringName in roles:
		if not seen.has(r):
			value += n("per_new")
	value = mini(value, n("cap"))
	if not last:
		return
	if value < maxi(n("least", 1), 1) or not (attack or (n("any_role") > 0 and not roles.is_empty())):
		value = value * n("carry", 50) / 100
		return
	out.append(_skill(str(v.get("name", "一閃")), StringName(str(v.get("role", "sword"))), value * n("power"),
		{"big": true, "echo": value * n("echo"), "others": n("others"), "pay": n("pay"), "leech": n("leech"), "block": value * n("block"), "count": value,
			"fx": StringName(str(v.get("fx", "art_edge")))}))
	value = 0
	fired = true


# ---------------------------------------------------------------- 詠唱

func _chant(roles: Array, perfect: int, last: bool, rush: bool, out: Array[Dictionary]) -> void:
	if rush:   # 役がそろうたび、魔法が 1 つずつ長くつながる
		streak = mini(streak + 1, n("rush_cap")) if not roles.is_empty() else streak / 2
		if not roles.is_empty():
			out.append(_skill("魔法連鎖", &"bolt", n("rush_power"), {"hits": streak, "echo": streak * n("rush_echo"), "others": n("rush_others")}))
		return
	var add: Array[StringName] = []
	for r: StringName in roles:
		add.append(r)
	if n("need_perfect") > 0 and perfect == 0:
		add.clear()
	if roles.is_empty() and n("miss_copy") > 0:
		add.append(pot.back() if not pot.is_empty() else &"bolt")
	if not add.is_empty() and perfect >= n("double_at", 3):
		add.append(add[0])
	pot.append_array(add)
	if last and not fired and n("blood") > 0 and not pot.is_empty() and pot.size() < n("size"):
		pot.append(&"blood")
	var kinds := {}
	for r in pot:
		kinds[r] = true
	if pot.size() >= n("size") or (n("fuse") > 0 and kinds.size() >= n("fuse")):
		out.append(_spell())
		pot.clear()
		fired = true


## 材料から大魔法を組む。雷は広がり、宝石は強さ、盾は壁、ハートは回復。いちばん多い材料が名前になる。
func _spell() -> Dictionary:
	var count := {}
	for r in pot:
		count[r] = int(count.get(r, 0)) + 1
	var most: StringName = pot[0]
	for r: StringName in count:
		if int(count[r]) > int(count[most]):
			most = r
	var powers: Dictionary = v.get("powers", {})
	var power := 0
	for r in pot:
		power += int(powers.get(String(r), powers.get("other", 0)))
	var scale := 100 + int(count.get(&"gem", 0)) * n("gem_percent") + (count.size() - 1) * n("variety") + (n("fusion") if n("fuse") > 0 and count.size() >= n("fuse") else 0)
	var name: String = {&"bolt": "雷霆の大魔法", &"gem": "星輝の大魔法", &"shield": "星壁の大魔法", &"heart": "月癒の大魔法", &"skull": "冥府の大魔法", &"sword": "剣雨の大魔法", &"blood": "血潮の大魔法"}.get(most, "混成の大魔法")
	return _skill(str(v.get("name", name)), &"bolt", power * scale / 100, {"big": true, "bank": true, "echo": _echo(count) * scale / 100, "count": pot.size(), "pot": pot.duplicate(),
		"others": mini(n("others") + int(count.get(&"bolt", 0)) * n("bolt_spread"), 100), "pay": int(count.get(&"blood", 0)) * n("blood"), "leech": n("leech"),
		"block": int(count.get(&"shield", 0)) * n("shield_block") * scale / 100, "heal": int(count.get(&"heart", 0)) * n("heart_heal") * scale / 100,
		"fx": StringName(str(v.get("fx", "art_chant_" + String(most))))})


## 大魔法に乗る、これまでに与えたダメージの割合。攻撃の材料ほど多く乗る。
func _echo(count: Dictionary) -> int:
	var out := 0
	for r: StringName in count:
		out += int(count[r]) * (n("echo_support") if SpinAction.is_support(r) else n("echo"))
	return out


# ---------------------------------------------------------------- 弾倉

func _magazine(roles: Array, perfect: int, last: bool, rush: bool, out: Array[Dictionary]) -> void:
	var attack := _attacks(roles)
	var want := n("burst") + perfect * n("per_perfect")
	if rush:   # 弾が減らない
		if attack:
			streak = mini(streak + 1, n("rush_cap"))
			out.append(_shots("無限弾倉", want + streak * n("rush_step"), n("round")))
		return
	if not attack:
		if n("special") > 0:
			loaded = roles[0] if not roles.is_empty() else &"miss"
		if n("blood") == 0:
			value = mini(value + n("reload"), n("cap"))
		_volley(roles, last, out)
		return
	if want > 0 and value <= 0 and n("blood") > 0:   # 血弾: 空になった弾倉を、自分の血で撃つ
		var s := _shots("血弾", want, n("round") * n("blood_percent") / 100)
		s.echo = int(s.echo) * n("blood_percent") / 100
		s.pay = n("blood")
		s.leech = n("leech")
		out.append(s)
	elif want > 0:
		if value <= 0:
			value = n("quick")
		var fire := mini(want, value)
		value -= fire
		var s := _shots(str(v.get("name", "三点射")), fire, n("round"))
		if value == 0:
			_boost(s, n("last_percent"))
			s.label = "撃ち尽くし"
		s.others = n("others")
		s.pierce = n("pierce") > 0
		s.role = StringName(str(v.get("role", "sword")))
		if loaded != &"":
			_special(s)
			loaded = &""
		out.append(s)
	_volley(roles, last, out)


## fire 発を、3 発ずつのまとまりにした射撃。
func _shots(label: String, fire: int, each: int) -> Dictionary:
	var hits := maxi((fire + 2) / 3, 1)
	return _skill(label, &"sword", fire * each / hits, {"hits": hits, "count": fire, "echo": fire * n("echo")})


static func _boost(s: Dictionary, percent: int) -> void:
	s.power = int(s.power) * (100 + percent) / 100
	s.echo = int(s.echo) * (100 + percent) / 100


## 雑食装填: 直前に食べた役が、弾の性質になる。
func _special(s: Dictionary) -> void:
	match loaded:
		&"shield":
			s.label = "装甲弾"
			s.block = n("special_block")
			s.pierce = true
		&"heart":
			s.label = "癒し弾"
			s.leech = int(s.leech) + n("special_leech")
		&"gem":
			s.label = "宝石弾"
			_boost(s, n("special_gem"))
		_:
			s.label = "炸裂弾"
			s.others = 100
			_boost(s, n("special_miss"))


## 斉射: このターンに出した違う役の数だけ、最後の回転で弾倉からまとめて撃つ。
func _volley(roles: Array, last: bool, out: Array[Dictionary]) -> void:
	if not last or n("volley") == 0:
		return
	var kinds := seen.duplicate()
	for r: StringName in roles:
		if not kinds.has(r):
			kinds.append(r)
	if kinds.size() < 2:
		return
	var fire := mini(kinds.size() * n("volley"), maxi(value, n("quick")))
	value = maxi(value - fire, 0)
	var s := _shots("星弾斉射", fire, n("volley_round"))
	s.echo = fire * n("volley_echo")
	s.merge({"big": true, "others": n("volley_others"), "kinds": kinds.size(), "fx": StringName(str(v.get("fx", "art_magazine")))}, true)
	out.append(s)
	fired = true


## 画面用。{ kind, name, value, max, pot, streak, loaded, ready }
func view() -> Dictionary:
	var top := n("size") if kind == &"chant" else n("cap")
	var now := pot.size() if kind == &"chant" else value
	return {"kind": kind, "value": now, "max": top, "pot": pot.duplicate(), "streak": streak, "loaded": loaded,
		"least": maxi(n("least", 1), 1) if kind == &"edge" else 0}
