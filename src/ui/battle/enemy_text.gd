class_name EnemyText
extends RefCounted
## 敵の予告と状態を、画面に出す短い言葉・説明にする。数字は Battle が計算したものを写すだけ。

const ATTACK := Color(0.86, 0.30, 0.24)
const GUARD := Color(0.30, 0.52, 0.86)
const CHARGE := Color(0.88, 0.62, 0.22)
const CURSE := Color(0.52, 0.36, 0.72)
const HEAL := Color(0.30, 0.66, 0.46)
const REST := Color(0.40, 0.46, 0.50)


## 敵 1 体の表示用の写し。見せている演出の途中では、HP などをここだけ書き換えて進める。
static func snapshot(b: Battle, u: EnemyUnit) -> Dictionary:
	return {"index": u.index, "data": u.data, "name": u.data.display_name, "hp": u.hp, "max_hp": u.max_hp, "block": u.block, "barrier": u.barrier, "flee": u.flee_left, "mutations": u.data.mutations, "rare": u.data.rare, "strength": u.strength_percent,
		"break": u.break_value, "break_max": u.break_max, "broken": u.broken > 0, "immune": u.break_immune > 0,
		"intent": intent(b, u), "gauge": EnemyTraits.gauge(b, u), "aims": aims(b, u), "stance": EnemyTraits.stance(b, u), "statuses": statuses(u.statuses)}


## 協力: 次の攻撃が誰を狙うか（「あなた」「全員」「盾守・治療師」）。1 人のときと、攻撃でないときは空。
static func aims(b: Battle, u: EnemyUnit) -> String:
	if b.mates.is_empty() or u.plan == null or not u.plan.is_attack() or not u.alive() or u.broken > 0:
		return ""
	var who := b.aimed_by(u)
	if who.size() > 1 and who.size() == b.everyone().filter(func(m: Battle) -> bool: return m.standing()).size():
		return "全員"
	var names := PackedStringArray()
	for m in who:
		names.append("あなた" if m.member == 0 else ally_name(b, m.member))
	return "・".join(names)


## 仲間の短い呼び名（「遺跡の盾守」→「盾守」）。
static func ally_name(b: Battle, member: int) -> String:
	var a := b.party_rules.allies[(member - 1) % b.party_rules.allies.size()]
	if a.human:
		return a.display_name
	var n := a.display_name
	return n.get_slice("の", n.get_slice_count("の") - 1)


static func statuses(set: StatusSet) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in StatusSet.IDS:
		if set.has(id):
			var d := StatusSet.def(id)
			out.append({"name": d.display_name, "stacks": set.stacks(id), "turns": int(set.active[id].turns), "text": d.description, "color": d.color})
	return out


## 次の行動。{ icon, color, title（上の札）, short（頭の上）, detail（説明） }
static func intent(b: Battle, u: EnemyUnit) -> Dictionary:
	var i := b.enemy_intent(u.index)
	var name: String = i.label
	var hits: int = i.hits
	var hurt := "%d" % i.damage if hits <= 1 else "%d × %d" % [i.damage, hits]
	var out := {"icon": &"shield", "color": GUARD, "title": name, "short": name, "detail": name}
	match i.kind:
		&"attack", &"multi_attack", &"devour":
			out = {"icon": &"sword", "color": ATTACK, "title": "%s　%s%s" % [name, hurt, " 回" if hits > 1 else ""], "short": hurt,
				"detail": "%d ダメージの攻撃%s。ブロックで防げる。" % [i.damage, "を %d 回" % hits if hits > 1 else ""]}
		&"charge":
			var next: String = i.next_label if i.next_label != "" else "大技"
			out = {"icon": &"bolt", "color": CHARGE, "title": "力をためている　次は%s" % next, "short": "溜め", "detail": "このターンは攻撃してこない。次の番に「%s」を使う。" % next}
		&"guard":
			out = {"icon": &"shield", "color": GUARD, "title": "%s　+%d" % [name, i.value], "short": "+%d" % i.value, "detail": "ブロックを %d 得る。" % i.value}
		&"buff":
			out = {"icon": &"gem", "color": CHARGE, "title": "%s　攻撃 +%d%%" % [name, i.value], "short": "+%d%%" % i.value, "detail": "以後の攻撃力が %d%% 上がる。" % i.value}
		&"poison":
			out = {"icon": &"skull", "color": CURSE, "title": "%s　毒 %d" % [name, i.value], "short": "毒 %d" % i.value, "detail": "毒を %d 与える。毎ターンの終わりに毒の量だけダメージを受け、1 ずつ減る。" % i.value}
		&"jam", &"steal":
			out = {"icon": &"skull", "color": CURSE, "title": "%s　回転 −%d" % [name, i.value], "short": "回転 −%d" % i.value, "detail": "次のターンの回転を %d 回減らす。" % i.value}
		&"gaze":
			out = {"icon": &"skull", "color": CURSE, "title": "%s　%s +%d%%" % [name, i.note, i.value], "short": str(i.note), "detail": "次のターン、%sが %d%% 速くなる。" % [i.note, i.value]}
		&"shell":
			out = {"icon": &"shield", "color": GUARD, "title": name, "short": "殻", "detail": "殻にこもり、次のターンに受けるダメージを大きく減らす。"}
		&"heal_ally":
			out = {"icon": &"heart", "color": HEAL, "title": "%s　仲間を回復 %d%%" % [name, i.value], "short": "回復", "detail": "いちばん傷ついた仲間を、最大 HP の %d%% 回復する。" % i.value}
		&"mimic":
			out = {"icon": &"wild", "color": CHARGE, "title": "%s　いまは%s" % [name, i.note], "short": str(i.note), "detail": "最後に成立した役をまねる。いまは「%s」。3 スピン目の役で変えられる。" % i.note}
		&"counter":
			out = {"icon": &"shield", "color": CHARGE, "title": "%s　%d%%" % [name, i.value], "short": "反撃", "detail": "次のターンに与えたダメージの %d%% を返してくる。" % i.value}
		&"count":
			out = {"icon": &"bolt", "color": CHARGE, "title": "%s　%d" % [name, i.damage] if int(i.damage) > 0 else name, "short": "刻限", "detail": "大技までの時を刻みながら攻撃してくる。" if int(i.damage) > 0 else "大技までの時を刻んでいる。"}
		&"rest", &"broken":
			out = stopped(name)
	if int(i.extra) > 0:   # 変異「帯電」の追加攻撃
		out.title += "　＋雷 %d" % i.extra
		out.short += "＋%d" % i.extra
		out.detail += "　そのあと、雷の追加攻撃 %d。" % i.extra
	return out


## 変異の一覧（画面用）。
static func mutations(d: EnemyData) -> Array[MutationData]:
	var out: Array[MutationData] = []
	for id in d.mutations:
		out.append(EnemyMutations.TABLE.get_entry(id))
	return out


static func flee(turns: int) -> String:
	return "あと %d ターンで逃げる" % turns if turns > 1 else "このターンの終わりに逃げる"


## 図鑑に載せる行動 1 つ（基本の値。強化や変異は含まない）。
static func action(a: EnemyActionData) -> String:
	var name := a.default_label()
	var text := ""
	match a.kind:
		&"attack", &"devour": text = "%d ダメージ" % a.value
		&"multi_attack": text = "%d ダメージ × %d 回" % [a.value, a.hits]
		&"guard": text = "ブロック %d" % a.value
		&"buff": text = "以後の攻撃 +%d%%" % a.value
		&"poison": text = "毒 %d" % a.value
		&"jam", &"steal": text = "次のターンの回転 −%d" % a.value
		&"gaze": text = "リール 1 本が %d%% 速くなる" % a.value
		&"heal_ally": text = "傷ついた仲間を %d%% 回復" % a.value
		&"counter": text = "受けたダメージの %d%% を返す" % a.value
		&"charge": text = "次の番に大技"
		&"shell": text = "受けるダメージを大きく減らす"
		&"mimic": text = "最後に成立した役をまねる"
		&"count": text = "大技までの時を刻む"
		&"rest": text = "何もしない"
	if a.status != &"":
		text += "、%s %d" % [StatusSet.def(a.status).display_name, a.status_stacks]
	return "%s　%s" % [name, text] if text != "" else name


static func stopped(name: String) -> Dictionary:
	return {"icon": &"blank", "color": REST, "title": name, "short": "行動不能", "detail": "このターンは何もしてこない。攻めどき。"}


static func roles(list: Array[StringName]) -> String:
	var names := PackedStringArray()
	for r in list:
		names.append(str(SpinAction.NAMES.get(r, r)))
	return "・".join(names)
