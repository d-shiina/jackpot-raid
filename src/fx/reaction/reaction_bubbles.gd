class_name ReactionBubbles
extends Node
## キャラクターが吹き出しで反応する（D-084、docs/REACTIONS.md）。BattlePresenter と main_3d が、画面に見せた出来事を say() で知らせる。
## 見せ方だけ。まだ見せていない結果は渡さないこと（吹き出しが先に当たりを教えてしまうため）。
##
## 場所: 戦場では頭のそば。筐体の画面では、リールの左にある背景の中の頭のそば。頭が映っていなければ、顔を付けて左に出す。
## リールの窓には決して重ねない。

const TABLE: ReactionTable = preload("res://data/reactions.tres")

var p: BattlePresenter
## いま出ている吹き出し（1 人に 1 つ）。
var bubbles: Array[ReactionBubble] = []

var _layer: CanvasLayer
var _last := {}            # [だれ, 場面] → 最後にしゃべった時刻
var _clock := 0.0
var _streak := 0
var _reached := false
var _aimed := false
var _later: Array[Dictionary] = []


func setup(presenter: BattlePresenter) -> void:
	p = presenter
	_layer = CanvasLayer.new()
	_layer.layer = 8   # 題字・数字（9）と HUD（10）の下
	add_child(_layer)


## member（0 = 主人公、1〜 = 仲間、−1 = 1 体目の敵 …）が場面 id の反応をする。after は遅らせる秒。
func say(id: StringName, member: int = 0, after: float = 0.0) -> void:
	if after > 0.0:
		_later.append({"id": id, "member": member, "left": after})
		return
	var cue := TABLE.find(id)
	if cue == null:
		push_warning("ReactionBubbles: 場面がありません: " + id)
		return
	if not FxSettings.reactions or p.fast or _silent(member):
		return
	var key := [member, id]
	if cue.cooldown > 0.0 and _last.has(key) and _clock - float(_last[key]) < cue.cooldown:
		return
	var old := of(member)
	if old != null:
		if old.cue.priority > cue.priority and old.age < old.until:
			return
		_remove(old)
	_last[key] = _clock
	var b := ReactionBubble.new()
	b.setup(cue, member)
	b.until = cue.hold
	_layer.add_child(b)
	bubbles.append(b)
	_place(b)


## いまその人が出している吹き出し。
func of(member: int) -> ReactionBubble:
	for b in bubbles:
		if b.member == member:
			return b
	return null


func clear() -> void:
	for b in bubbles.duplicate():
		_remove(b)
	_later.clear()
	_last.clear()
	_streak = 0
	_reached = false
	_aimed = false


func _remove(b: ReactionBubble) -> void:
	bubbles.erase(b)
	b.queue_free()


# ---------------------------------------------------------------- 筐体の画面の合図

## 回転の始まり。前の回転の吹き出しは、目押しの前に片付ける。
func on_lever() -> void:
	_later.clear()
	for b in bubbles:
		if b.age > 0.0:   # 「狙え！」や予告は、レバーと同じ瞬間に出る
			b.until = minf(b.until, b.age + TABLE.cut_time)


## 「狙え！」が出た。
func on_aim() -> void:
	_aimed = true
	say(&"aim")


func on_reach() -> void:
	if not _reached:
		_reached = true
		say(&"reach")


## 告知・予告（SlotGame.announce_cue）。演出と同じ強さで反応し、演出より多くのことは教えない。
func on_announce(c: Dictionary) -> void:
	match c.get("kind", &""):
		&"confirm": say(&"confirm")
		&"omen":
			match c.get("tier", &"weak"):
				&"strong", &"hot": say(&"omen_strong")
				_: say(&"omen_weak")


## 1 回転の結果を画面に出した瞬間（大当たりは祝福演出の解放の瞬間）。
func on_outcome(result: Dictionary, tier: WinFx.Tier) -> void:
	var action := result.get("action") as SpinAction
	var hit := tier != WinFx.Tier.NONE or (action != null and not action.is_miss())
	_streak = 0 if hit else _streak + 1
	var before := of(0)   # 回転中の反応（リーチなど）は、結果が出たら役目を終える
	if before != null:
		before.until = minf(before.until, before.age)
	if tier == WinFx.Tier.JACKPOT:
		say(&"jackpot")
		if p.stage.field.count == 1:   # 何体もいるときは、名札と混み合うので出さない
			say(&"foe_shock", -1, 0.35)
	elif _blundered(action, hit):
		say(&"blunder")
	elif _reached:
		say(&"near_miss")
	elif action != null and action.grades.size() == 3 and action.grades.all(func(g: int) -> bool: return g == 0):
		say(&"perfect")
	elif tier == WinFx.Tier.BIG:
		say(&"big")
	elif _streak >= TABLE.miss_streak:
		_streak = 0
		say(&"miss")
	_reached = false
	_aimed = false


## プレイヤーのやらかし: 大当たりを狙う場面で目押しを外した、または外しすぎて何も揃わなかった。
## 目押しは合っていたのに揃わなかった回転は、やらかしとみない。
func _blundered(action: SpinAction, hit: bool) -> bool:
	if action == null:
		return false
	var worst := p.game.rules.aim_windows(false).size()   # MISS の番号
	var missed := action.grades.count(worst)
	return missed >= 1 if _reached or _aimed else (not hit and missed >= TABLE.blunder_reels)


# ---------------------------------------------------------------- 戦場の合図

## 攻撃を受けた。hp・top は受けたあとの HP と最大 HP。倒れるときは、倒れる見せ方に任せる。
func on_hit(member: int, amount: int, blocked: int, hp: int, top: int, heavy: bool) -> void:
	if amount <= 0:
		if blocked > 0:
			say(&"guard", member)
	elif hp > 0 and (heavy or amount * 100 >= top * TABLE.hurt_percent):
		say(&"hurt", member)


## 筐体の画面へ戻った。残りの HP が少なければ焦る。
func on_return(hp: int, top: int) -> void:
	if hp > 0 and hp * 100 <= top * TABLE.danger_percent:
		say(&"danger")


## だれかが倒れた。立っている 1 人が反応する。
func on_down(member: int) -> void:
	for m in p.stage.field.mates.size() + 1:
		if m != member and not _silent(m):
			say(&"ally_down", m, 0.15)
			return


func on_victory() -> void:
	say(&"victory", 0, 0.25)
	for m in p.stage.field.mates.size():
		say(&"victory", m + 1, 0.45 + 0.18 * m)


# ---------------------------------------------------------------- 場所

## しゃべれない（倒れている・いない）。
func _silent(member: int) -> bool:
	if member == 0:
		return p.game.battle.fallen
	if member < 0:
		return -member > p.stage.field.count or p._downed[-member - 1]
	return member > p.stage.field.mates.size() or p.party.panel.hp[member - 1] <= 0


func _body(member: int) -> PlayerCharacter3D:
	return p.stage.field.ally if member == 0 else p.stage.field.mates[member - 1]


## 頭の中心と、頭の半径のぶんだけ上の点（ワールド座標）。
func _head(member: int) -> Array[Vector3]:
	var field := p.stage.field
	if member < 0:
		var size := field.enemy_size(-member - 1)
		var c := field.enemy_center(-member - 1) + Vector3(0, size * 0.22, 0)
		return [c, c + Vector3(0, size * 0.24, 0)]
	var who := _body(member)
	var at := who.socket(&"head")
	var tall := who.height * who.data.scale
	var c := (at.global_position if at != null else who.global_position + Vector3(0, tall * 0.7, 0)) + Vector3(0, tall * 0.13, 0)
	return [c, c + Vector3(0, tall * 0.17, 0)]


func _slot_view() -> bool:
	return p.director.view == BattleCameraDirector.View.SLOT


## 筐体の画面で主人公の吹き出しを出してよい範囲。上は「このターンの役」の下、右はリールの枠の手前、下は必殺技の札の上。
func slot_rect() -> Rect2:
	var screen := p.stage.get_viewport().get_visible_rect().size
	var cab := p.stage.cabinet
	var edge := cab.to_global(Vector3(-Cabinet3D.LCD_PITCH - Cabinet3D.LCD_WINDOW.x, Cabinet3D.LCD_Y, Cabinet3D.LCD_Z))
	var u := screen.y / 1080.0
	var left := 20.0 * u
	if p.game.rush.is_active() and p.game.party == null:
		left = 338.0 * u   # 1 人のときの RUSH の札（RushFx.set_panel_side）を避ける
	var right := p.stage.camera.unproject_position(edge).x - 26.0 * u
	return Rect2(left, 304.0 * u, maxf(right - left, 40.0 * u), 396.0 * u)   # 横に狭い画面でも裏返らない


## 敵の吹き出しを出してよい範囲（筐体の画面）。リールの右、「まとめ」の下。
func _slot_foe_rect() -> Rect2:
	var screen := p.stage.get_viewport().get_visible_rect().size
	var left := slot_rect().end.x
	return Rect2(screen.x - left, screen.y * 0.19, left - screen.y * 0.02, screen.y * 0.45)


func _place(b: ReactionBubble) -> void:
	var screen := p.stage.get_viewport().get_visible_rect().size
	var u := screen.y / 1080.0
	var view := p.director.view
	b.visible = view == BattleCameraDirector.View.SLOT or view == BattleCameraDirector.View.FIELD
	if not b.visible or (b.member > 0 and b.member > p.stage.field.mates.size()):
		b.visible = false
		return
	var cam := p.stage.lcd.camera() if _slot_view() else p.stage.camera
	var head := _head(b.member)
	var behind := cam.is_position_behind(head[0])
	var at := Vector2.INF
	var r := 40.0 * u
	if not behind:
		at = p.stage.lcd.project(head[0]) if _slot_view() else cam.unproject_position(head[0])
		r = maxf(at.distance_to(p.stage.lcd.project(head[1]) if _slot_view() else cam.unproject_position(head[1])), 12.0 * u)
	var room := Rect2(screen * Vector2(0.02, 0.17), screen * Vector2(0.96, 0.62))
	if _slot_view():
		room = slot_rect() if b.member >= 0 else _slot_foe_rect()
	b.font_size = roundi((TABLE.hot_font_size if b.cue.hot else TABLE.font_size) * u)
	var k := minf(1.0, room.size.x / (b.extent().x * 2.0))   # 長い記号は、入る大きさまで縮める
	var shown := not behind and Rect2(Vector2.ZERO, screen).grow(-r * 0.3).has_point(at)
	if _slot_view() and b.member == 0:
		shown = shown and at.x < room.end.x + r * 0.5 and at.y < screen.y * 0.74
	b.face = null
	if not shown:
		if not _slot_view() or b.member != 0:
			b.visible = false
			return
		_place_with_face(b, room, u)
		return
	var box := b.extent() * k
	if b.side == Vector2.ZERO:
		b.side = _pick_side(at, r, box, room, _slot_view())
	var to := at + b.side * (Vector2(r, r) * 1.25 + box)
	if room.size.y > box.y * 2.0:
		to = to.clamp(room.position + box, (room.end - box).max(room.position + box))
	b.position = to
	b.scale = Vector2.ONE * k * _pop(b)
	var gap := to - at
	b.tip = (at + gap.normalized() * minf(r * 1.12, gap.length() * 0.8) - to) / k


## 頭の映っていないとき（敵が何体もいる構図など）: 顔の丸を左下に、吹き出しをその右上に。
func _place_with_face(b: ReactionBubble, room: Rect2, u: float) -> void:
	b.face = _body(b.member).data.portrait
	var r := b.face_radius()
	var box := b.extent()
	var k := minf(1.0, room.size.x / (box.x * 2.0 + r))
	var chip := Vector2(room.position.x + (r + 4.0 * u) * k, room.end.y - (r + 4.0 * u) * k)
	b.position = chip + Vector2(r * 0.55 + box.x, -r * 1.05 - box.y) * k
	b.position.x = minf(b.position.x, room.end.x - box.x * k)
	b.tip = (chip - b.position) / k
	b.scale = Vector2.ONE * k * _pop(b)


## 頭の左上・右上のうち、範囲に収まり、ほかの吹き出しに重ならないほう。
func _pick_side(at: Vector2, r: float, box: Vector2, room: Rect2, up: bool) -> Vector2:
	var best := Vector2.ZERO
	var least := INF
	var faces: Array[Rect2] = []   # ほかの人の顔を隠さない
	if not up:
		for m in p.stage.field.mates.size() + 1:
			var h := _head(m)
			if not p.stage.camera.is_position_behind(h[0]):
				var c := p.stage.camera.unproject_position(h[0])
				var q := c.distance_to(p.stage.camera.unproject_position(h[1]))
				faces.append(Rect2(c - Vector2(q, q), Vector2(q, q) * 2.0))
	for d: Vector2 in ([Vector2(-0.25, -1.0), Vector2(0.45, -1.0), Vector2(-1.0, -0.4)] if up else [Vector2(-0.1, -1.0), Vector2(-0.8, -0.7), Vector2(0.8, -0.7), Vector2(-1.0, 0.1), Vector2(1.0, 0.1)]):
		var c := at + d * (Vector2(r, r) * 1.25 + box)
		var mine := Rect2(c - box, box * 2.0)
		var cost := mine.get_area() - mine.intersection(room).get_area()
		for f in faces:
			cost += mine.intersection(f).get_area() * 2.0
		for o in bubbles:
			if o.side != Vector2.ZERO and o.visible:
				cost += mine.intersection(Rect2(o.position - o.extent(), o.extent() * 2.0)).get_area() * 2.0
		if cost < least - 1.0:
			least = cost
			best = d
	return best


## 出るときの弾み。
func _pop(b: ReactionBubble) -> float:
	var t := clampf(b.age / TABLE.pop_time, 0.0, 1.0)
	return 0.35 + 0.65 * (1.0 + 2.2 * pow(t - 1.0, 3.0) + 1.2 * pow(t - 1.0, 2.0))


func _process(delta: float) -> void:
	if p == null:
		return
	var dt := delta / maxf(Engine.time_scale, 0.01) * (p.director.rate if p.active else 1.0)
	_clock += dt
	for d in _later.duplicate():
		d.left -= dt
		if d.left <= 0.0:
			_later.erase(d)
			say(d.id, d.member)
	for b in bubbles.duplicate():
		b.age += dt
		b.modulate.a = 1.0 - clampf((b.age - b.until) / TABLE.fade_time, 0.0, 1.0)
		if b.age >= b.until + TABLE.fade_time or not FxSettings.reactions:
			_remove(b)
		else:
			_place(b)
