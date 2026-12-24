class_name PartyPanel
extends Control
## 協力の仲間の様子。筐体の画面では左の列（「このターンの役」の下）に、名前・HP・回しているリール・成立役・RUSH・準備完了を出す。
## 戦場では下に小さく並べる。仲間を待つ間は、見ている 1 人の筐体を中央に大きく映す。
## 仲間のスピンはターンの始めに決まっているので、ここは時刻表（PartyAlly.timeline）を時間に合わせて見せるだけ。

const WIDTH := 300.0
const ROW := 128.0
const GAP := 10.0
const RUSH_COLOR := Color(1.0, 0.56, 0.36)

var party: Party
var atlas: SymbolAtlas
var symbol_set: SymbolSet
## ターンの始めからの経過（ms）。
var elapsed := 0.0
## 時間を進めてよいか（メニューや戦闘の演出の間は止める）。
var running := false
## 全員を待っている（自分のスピンは終わった）。
var waiting := false
## 戦場を映している。
var field := false
## 見せている HP とブロック（仲間の番号 − 1）。演出に合わせて PartyStage が書き換える。
var hp: Array[int] = []
var block: Array[int] = []
## 待つ間に映す仲間。-1 なら、まだ回している人を順に選ぶ。
var watching := -1

## 支援を渡す相手を選べるか（自分の番の間だけ）。
var can_aid := false

var _clock := 0.0
var _pop: Array[float] = []
var _seen: Array[int] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(p: Party) -> void:
	party = p
	visible = p != null
	watching = -1
	sync()
	begin_turn()


## 筐体の画面で、仲間の列の下端（画面の上から）。仲間がいなければ 0。
func column_bottom() -> float:
	return 308.0 + party.allies.size() * (ROW + GAP) + 28.0 if party != null else 0.0   # 下に「支援を渡す相手」の 1 行が入る


## HP とブロックを、いまの戦闘の状態へ合わせる。
func sync() -> void:
	hp.clear()
	block.clear()
	if party != null:
		for a in party.allies:
			hp.append(a.game.battle.player_hp)
			block.append(a.game.battle.player_block)
	queue_redraw()


func begin_turn() -> void:
	elapsed = 0.0
	waiting = false
	var n := party.allies.size() if party != null else 0
	_pop.resize(n)
	_seen.resize(n)
	_pop.fill(0.0)
	_seen.fill(0)
	queue_redraw()


func all_ready() -> bool:
	return party == null or (party.can_resolve() if party.online else elapsed >= party.ready_ms())


## 待たずに、全員ぶんを見せ終わったことにする。
func finish_now() -> void:
	if party != null and not party.online:
		elapsed = maxf(elapsed, party.ready_ms())


## 仲間 i がこのターンのスピンを終えたか。
func ready_at(i: int) -> bool:
	return elapsed >= party.allies[i].ready_ms()


## 待つ間に映す仲間を替える。
func cycle_watch(step: int) -> void:
	if party != null:
		watching = posmod(_watched() + step, party.allies.size())
		queue_redraw()


func _watched() -> int:
	if watching >= 0:
		return mini(watching, party.allies.size() - 1)
	for i in party.allies.size():
		if not ready_at(i):
			return i
	return party.allies.size() - 1


## 画面の点 at にある仲間の札（無ければ -1）。
func row_at(at: Vector2) -> int:
	if party == null or field or not is_visible_in_tree():
		return -1
	for i in party.allies.size():
		if Rect2(28.0, 308.0 + i * (ROW + GAP), WIDTH, ROW).has_point(at):
			return i
	return -1


## 仲間 i に支援を渡しているか。
func aided(i: int) -> bool:
	var a := party.allies[i].game.battle
	return hp[i] > 0 and a.everyone().any(func(b: Battle) -> bool: return b.member == 0 and b.aid == a.order())


func _process(delta: float) -> void:
	if party == null or not is_visible_in_tree():
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_clock += real
	if party.online:
		elapsed = (party as NetParty).now_ms()   # 仲間は実際の時刻で動く。こちらの演出やメニューでは止まらない
	elif running:
		elapsed += real * 1000.0
	for i in party.allies.size():
		var n := party.allies[i].done_at(int(elapsed))
		if n > _seen[i]:
			_seen[i] = n
			var t := party.allies[i].timeline[n - 1]
			_pop[i] = 1.0
			if t.bonus != &"" or (t.rush_after and not t.rush):
				AudioManager.play(&"perfect", -12.0)
		_pop[i] = move_toward(_pop[i], 0.0, real * 2.2)
	queue_redraw()


func _draw() -> void:
	if party == null:
		return
	if field:
		for i in party.allies.size():
			_compact(i, Rect2(376.0 + i * 270.0, size.y - 92.0, 256.0, 66.0))
		return
	for i in party.allies.size():
		_row(i, Rect2(28.0, 308.0 + i * (ROW + GAP), WIDTH, ROW))
	if can_aid:
		OrnateDraw.text(self, GameTheme.sans(true), Vector2(30.0, 308.0 + party.allies.size() * (ROW + GAP) + 14.0), "C：支援（盾・ハート・宝石）を渡す相手", 16, GameTheme.SUB)
	if waiting:
		_spectate(_watched())


func _name(a: PartyAlly) -> String:
	return a.data.display_name


## まだ届いていないスピンがある仲間の残り回数。
func _left(a: PartyAlly, done: int) -> String:
	if not a is NetAlly:
		return "残り %d 回" % (a.timeline.size() - done)
	return "これから回す" if a.timeline.is_empty() else "残り %d 回" % ((a as NetAlly).left + (0 if done == a.timeline.size() else 1))


func _face(a: PartyAlly, r: Rect2, dim: bool) -> void:
	var d: CharacterData = load("res://data/characters/%s.tres" % a.data.character)
	draw_rect(r, Color(0.05, 0.13, 0.15, 0.9))
	draw_texture_rect(d.portrait, r, false, a.data.tint * (Color(0.35, 0.35, 0.4) if dim else Color.WHITE))
	draw_rect(r, Color(GameTheme.GOLD, 0.85), false, 1.5)


func _bar(i: int, r: Rect2) -> void:
	var top := maxi(party.allies[i].game.battle.player_max_hp, 1)
	draw_rect(r.grow(1.5), Color(0.02, 0.05, 0.06, 0.92))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(hp[i] / float(top), 0.0, 1.0), r.size.y)), Color(0.36, 0.80, 0.60))
	draw_rect(r.grow(1.5), Color(GameTheme.GOLD, 0.6), false, 1.2)


func _hp_text(i: int) -> String:
	if party.allies[i].game.battle.absent:
		return "部屋を出た"
	return "倒れている" if hp[i] <= 0 else "%d / %d" % [hp[i], party.allies[i].game.battle.player_max_hp] + ("　盾 %d" % block[i] if block[i] > 0 else "")


## 戦場の下に並べる小さな札。
func _compact(i: int, r: Rect2) -> void:
	var a := party.allies[i]
	var sans := GameTheme.sans(true)
	draw_rect(r, OrnateDraw.BACK)
	_face(a, Rect2(r.position, Vector2(r.size.y, r.size.y)), hp[i] <= 0)
	var x := r.position.x + r.size.y + 10.0
	var w := r.end.x - x - 8.0
	OrnateDraw.text(self, GameTheme.serif(), Vector2(x, r.position.y + 21), _name(a), OrnateDraw.fit(GameTheme.serif(), _name(a), 18, w), GameTheme.TEXT)
	_bar(i, Rect2(x, r.position.y + 29, w, 9))
	OrnateDraw.text(self, sans, Vector2(x, r.position.y + 58), _hp_text(i), 17, GameTheme.BAD if hp[i] <= 0 else GameTheme.TEXT)


## 筐体の画面の 1 人ぶん。上に名前と HP、下に回転ごとの結果（回っている間は小さなリール）。
func _row(i: int, r: Rect2) -> void:
	var a := party.allies[i]
	var sans := GameTheme.sans(true)
	var down := hp[i] <= 0
	var ready := ready_at(i) and not down
	var done := a.done_at(int(elapsed))
	var rush := _in_rush(a, done)
	draw_rect(r, OrnateDraw.BACK)
	if rush:
		draw_rect(r, Color(RUSH_COLOR, 0.12 + 0.05 * sin(_clock * 6.0)))
	draw_rect(r, Color(RUSH_COLOR if rush else GameTheme.MANA if ready else GameTheme.GOLD, 0.8 if ready or rush else 0.45), false, 1.5)
	var face := Rect2(r.position + Vector2(8, 8), Vector2(52, 52))
	_face(a, face, down)
	var x := face.end.x + 10.0
	var w := r.end.x - x - 12.0
	OrnateDraw.text(self, GameTheme.serif(), Vector2(x, r.position.y + 25), _name(a), OrnateDraw.fit(GameTheme.serif(), _name(a), 18, w), GameTheme.TEXT)
	_bar(i, Rect2(x, r.position.y + 34, w, 8))
	OrnateDraw.text(self, sans, Vector2(x, r.position.y + 61), _hp_text(i), 16, GameTheme.BAD if down else GameTheme.SUB)
	if down:
		OrnateDraw.text(self, sans, Vector2(r.position.x + 12, r.end.y - 20), "残りの仲間で戦う" if a.game.battle.absent else "戦闘に勝つと起き上がる", 17, GameTheme.SUB)
		return
	if aided(i):   # 支援の宛先
		var green := Color(0.48, 1.0, 0.66)
		draw_rect(r.grow(3), Color(green, 0.75 + 0.2 * sin(_clock * 4.0)), false, 3.0)
		draw_rect(Rect2(r.end.x - 104, r.position.y - 12, 100, 24), Color(0.03, 0.16, 0.12, 0.96))
		OrnateDraw.text(self, sans, Vector2(r.end.x - 97, r.position.y + 6), "支援を渡す", 17, green)
	var tag := "準備完了" if ready else _left(a, done)
	OrnateDraw.text_right(self, sans, Vector2(r.end.x - 12, r.position.y + 61), "RUSH　" + tag if rush else tag, 16, RUSH_COLOR.lightened(0.2) if rush else GameTheme.MANA if ready else GameTheme.SUB)
	# 結果は新しい 3 つまで。RUSH で多く回したら「+n」で始める
	var from := maxi(mini(done, a.timeline.size() - 1) - 2, 0) if not ready else maxi(a.timeline.size() - 3, 0)
	var cell := (r.size.x - 24.0) / 3.0
	for k in 3:
		var n := from + k
		if n >= a.timeline.size():
			break
		var c := Rect2(r.position.x + 12.0 + k * cell, r.position.y + 70.0, cell - 5.0, 50.0)
		draw_rect(c, Color(0.03, 0.09, 0.10, 0.75))
		if n < done:
			_result(c, a.timeline[n], _pop[i] if n == done - 1 else 0.0)
		elif n == done and int(elapsed) >= int(a.timeline[n].lever):
			_reels(a, a.timeline[n], n, c.grow(-3), false)
		else:
			OrnateDraw.text(self, sans, c.get_center() + Vector2(-6, 7), "―", 18, Color(GameTheme.SUB, 0.45))
	if from > 0:
		OrnateDraw.text(self, sans, Vector2(r.position.x + 12, r.position.y + 84), "+%d" % from, 14, GameTheme.HILITE)


func _in_rush(a: PartyAlly, done: int) -> bool:
	if done < a.timeline.size() and int(elapsed) >= int(a.timeline[done].lever):
		return a.timeline[done].rush
	return done > 0 and a.timeline[done - 1].rush_after


func _result(c: Rect2, t: Dictionary, pop: float) -> void:
	var a: SpinAction = t.action
	var sans := GameTheme.sans(true)
	if a.is_miss():
		var word := "防御" if a.guard_spin else "ハズレ"
		OrnateDraw.text(self, sans, c.get_center() + Vector2(-sans.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x * 0.5, 6), word, 17, Color(0.52, 0.76, 1.0) if a.guard_spin else Color(GameTheme.SUB, 0.75))
		return
	var roles := a.shown().keys()
	if roles.is_empty():
		return
	var color: Color = StockPanel.CATEGORY_COLOR.get(SpinAction.category(roles[0]), GameTheme.HILITE)
	draw_rect(c, Color(color, 0.16 + 0.5 * pop))
	draw_rect(c, Color(color, 0.8), false, 1.5)
	var n := mini(roles.size(), 2)
	var s := 38.0 * (1.0 + 0.2 * pop)
	for k in n:
		var at := c.get_center() + Vector2((k - (n - 1) * 0.5) * 40.0, 0)
		StockPanel.draw_symbol(self, atlas, symbol_set, roles[k], Rect2(at - Vector2(s, s) * 0.5, Vector2(s, s)))


## 回っている（止まった）リール 3 本。full なら 3 段、そうでなければ中段だけ。
func _reels(a: PartyAlly, t: Dictionary, _n: int, r: Rect2, full: bool) -> void:
	var config := a.game.machine.config
	var w := r.size.x / 3.0
	var h := r.size.y / 3.0 if full else r.size.y
	var ms := int(elapsed)
	for reel in 3:
		var box := Rect2(r.position + Vector2(reel * w, 0), Vector2(w, r.size.y)).grow_individual(-2, 0, -2, 0)
		draw_rect(box, Color(0.88, 0.82, 0.66))
		var strip := config.strips[reel]
		var stopped: bool = ms >= int(t.stops[reel])
		var pos := float(t.indices[reel])
		if not stopped:
			pos += (int(t.stops[reel]) - ms) * 0.001 * config.reel_speed   # 止まる位置へ、実際の速さで流れ込む
		var base := floori(pos)
		var shift := pos - base
		for row in ([-1, 0, 1] if full else [0]):
			var y: float = r.position.y + ((row + 1) if full else 0) * h
			var s := minf(w - 4.0, h) * (0.92 if stopped else 0.86)
			var symbol: StringName = strip.symbols[posmod(base - row, strip.length())]
			var c := Vector2(box.get_center().x, y + h * 0.5 + (shift - 0.5) * h * (0.5 if not stopped else 0.0))
			StockPanel.draw_cell(self, atlas, symbol_set, symbol, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)))
		if not stopped:
			draw_rect(box, Color(0.88, 0.82, 0.66, 0.45))   # 回っている間は薄く
		draw_rect(box, Color(GameTheme.MANA if stopped else GameTheme.GOLD, 0.9), false, 2.0)
	if full:
		for line in config.paylines:
			for win: Dictionary in ((t.action as SpinAction).wins if ms >= int(t.done) else []):
				if config.paylines.find(line) == int(win.line):
					var pts := PackedVector2Array()
					for reel in 3:
						pts.append(r.position + Vector2((reel + 0.5) * w, (line.rows[reel] + 1.5) * h))
					draw_polyline(pts, Color(1.0, 0.86, 0.4, 0.55 + 0.35 * sin(_clock * 8.0)), 5.0, true)


## 仲間を待つ間: 見ている 1 人の筐体を中央に大きく映す（自分のリールはもう止まっている）。
func _spectate(i: int) -> void:
	var a := party.allies[i]
	var r := Rect2(size.x * 0.5 - 300.0, 500.0, 600.0, 390.0)
	draw_rect(r, Color(0.015, 0.045, 0.055, 0.90))
	OrnateDraw.frame(self, r)
	var sans := GameTheme.sans(true)
	var done := a.done_at(int(elapsed))
	var ready := ready_at(i)
	OrnateDraw.heading(self, r, "%s の筐体" % _name(a))
	if hp[i] <= 0 or a.timeline.is_empty():
		_center(sans, _hp_text(i) if hp[i] <= 0 else "まだ回していない", 26, r.get_center(), GameTheme.SUB)
	else:
		var n := mini(done, a.timeline.size() - 1)
		if done > 0 and not ready and int(elapsed) < int(a.timeline[n].lever):
			n = done - 1   # 次を引くまでは、止まった出目を見せておく
		_reels(a, a.timeline[n], n, Rect2(r.position + Vector2(130, 60), Vector2(340, 246)), true)
		OrnateDraw.text(self, sans, r.position + Vector2(20, 90), "%d 回転目" % (n + 1), 19, GameTheme.SUB)
		if _in_rush(a, done):
			OrnateDraw.text(self, GameTheme.serif(), r.position + Vector2(20, 124), "RUSH", 28, RUSH_COLOR)
		var y := r.position.y + 90.0   # ここまでの貢献
		for k in Contribution.KEYS:
			var v := party.contribution.value(i + 1, k)
			if v > 0:
				OrnateDraw.text(self, sans, Vector2(r.position.x + 482, y), Contribution.NAMES[k], 14, GameTheme.SUB)
				OrnateDraw.text(self, sans, Vector2(r.position.x + 482, y + 20), str(v), 18, GameTheme.HILITE if k == party.contribution.best(i + 1) else GameTheme.TEXT)
				y += 42.0
		if int(elapsed) >= int(a.timeline[n].done):
			_center(sans, str(a.timeline[n].title), 24, Vector2(r.get_center().x, r.position.y + 332), GameTheme.HILITE)
	var word := "全員の準備ができた" if all_ready() else "%s を待っている…" % "・".join(party.allies.filter(func(m: PartyAlly) -> bool: return elapsed < m.ready_ms()).map(func(m: PartyAlly) -> String: return m.data.display_name))
	_center(sans, word, OrnateDraw.fit(sans, word, 20, r.size.x - 30), Vector2(r.get_center().x, r.end.y - 34), GameTheme.TEXT)
	_center(sans, "A / D：見る仲間を替える　　E：敵の情報" + ("" if party.online else "　　Enter：待たずに進む"), 16, Vector2(r.get_center().x, r.end.y - 9), GameTheme.SUB)


func _center(font: Font, s: String, px: int, at: Vector2, color: Color) -> void:
	OrnateDraw.text(self, font, at - Vector2(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, 0), s, px, color)
