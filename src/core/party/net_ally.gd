class_name NetAlly
extends PartyAlly
## 通信の向こうの仲間 1 人。スピンの結果はその人の端末で決まり、届いたものを時刻表（timeline）へ足して見せる。
## 戦闘への反映は、ターンの終わりに全員ぶんの行動がそろってから（NetParty）。

const LATER := 1 << 40

var seat: int = 0
## このターンのスピンを終えたと知らせてきたか。
var finished: bool = false
## 残りの回転数（表示用）。
var left: int = 0
var profile: Dictionary = {}


func _init(p_data: AllyData, p_member: int, p_seat: int, p_profile: Dictionary, lead: SlotGame) -> void:
	super(p_data, p_member, lead)
	seat = p_seat
	profile = p_profile


func join_battle(lead: SlotGame, seed_value: int, _act: int) -> void:
	game.rng.reseed(seed_value)
	game.start_battle(lead.battle.enemy)
	NetProfile.apply(profile, game)
	game.battle.seat = seat
	lead.battle.join(game.battle, member)
	begin()


func begin() -> void:
	timeline.clear()
	finished = not standing()
	left = 0
	game.stock.clear()
	var b := game.battle   # ターンの始めに読む値は、その人の端末が使い終えている
	b.spin_penalty = 0
	b.bonus_spins = 0
	b.bonus_mana = 0
	b.time_stolen = false


## コンピューターの仲間と違い、ここでは何も決めない。
func play_turn(_threat: int) -> void:
	pass


## 途中経過（NetParty.on_play で届いたもの）を時刻表へ入れる。now: ターンの始めからの ms。
func on_play(m: Dictionary, now: int) -> void:
	match m.get("k", ""):
		"lever":
			timeline.append({"lever": now, "stops": [LATER, LATER, LATER], "done": LATER, "indices": PackedInt32Array([0, 0, 0]),
				"action": SpinAction.new(), "rush": bool(m.get("rush", false)), "title": "", "bonus": &"", "rush_after": bool(m.get("rush", false))})
			left = int(m.get("left", 0))
		"stop":
			var r := int(m.get("reel", -1))
			if not timeline.is_empty() and r >= 0 and r < 3 and int(timeline.back().done) == LATER:
				timeline.back().stops[r] = now + 90
				timeline.back().indices[r] = int(m.get("index", 0))
		"spin":
			if timeline.is_empty() or int(timeline.back().done) != LATER:
				return
			var t: Dictionary = timeline.back()
			var a := ActionCodec.decode(m.get("action", {}))
			for r in 3:
				t.stops[r] = mini(int(t.stops[r]), now)
			t.merge({"done": now, "indices": a.stop_indices if a.stop_indices.size() == 3 else t.indices, "action": a, "title": a.title(),
				"bonus": a.bonus, "rush_after": bool(m.get("rush_after", false))}, true)
			left = int(m.get("left", 0))
		"done":
			finished = true
			left = 0


func ready_ms() -> int:
	return super() if finished else LATER


func left_at(_ms: int) -> int:
	return left
