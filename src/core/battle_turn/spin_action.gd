class_name SpinAction
extends RefCounted
## 1 スピンで確定した成立結果。ターンの終わり（または RUSH の回転ならその場）で BattleResolver が戦闘へ反映する。
## 抽選・目押し・乱数はここへ入る前にすべて確定している。ここから先は計算だけで、何度やり直しても同じ結果になる。

const ROLES: Array[StringName] = [&"sword", &"bolt", &"skull", &"wild", &"shield", &"heart", &"gem", &"bar", &"seven", &"rainbow_seven"]
const NAMES := {&"sword": "剣", &"bolt": "雷", &"skull": "ドクロ", &"wild": "ワイルド", &"shield": "盾", &"heart": "ハート",
	&"gem": "宝石", &"bar": "紺の三角", &"seven": "紅の環", &"rainbow_seven": "虹の環", &"basic": "基本攻撃"}

## ターンの中での番号（1 始まり）。
var number: int = 0
## 内部成立していたボーナス（&"" なら無し）と、発動したボーナス。
var flag: StringName = &""
var bonus: StringName = &""
## RUSH の回転か（仲間の RUSH はその場で反映せず、ターンの終わりにまとめる。組み合わせには数えない）。
var rush: bool = false
## 停止位置と、目押しの判定（リールごと 0 = PERFECT 〜 3 = MISS）。
var stop_indices: PackedInt32Array
var grades: Array = []
var grade_name: String = ""
## 成立ライン（LineJudge の結果）と、同じ並びのラインごとの威力・回数。
var wins: Array[Dictionary] = []
var line_mods: Array = []
var grade_percent: int = 100
var line_bonus: int = 1
var line_multipliers: PackedInt32Array
var bolt_count: int = 0
var attack_percent: int = 100
var release_effect: Dictionary = {}
## 防御回転の基礎ブロック（通常回転なら 0）。
var guard_spin: bool = false
var guard_block: int = 0
## 特殊絵柄の発動（コマごと）。[{ cell, effect, symbol, lines: そのコマを含む wins の番号 }]
var triggers: Array = []
## シナジーの追撃（抽選はスピンの時点で済み）と、回復をブロックに変える割合。
var follows: Array = []
var heal_to_block_percent: int = 0
var heal_to_block_id: StringName = &""
## 減速中のリールを狙いどおり止めた効果 [{ reel, damage, mana }]
var slow_hits: Array = []
## 連撃の段階（表示用。増加は attack_percent に入っている）。
var chain_stage: int = 0
## 縦役（共鳴）。リールごとに [{ reel, symbol, perfect, strength: 強さ %, formation: 複合役の倍率 % }]。FULL BOARD のときは空。
var resonances: Array = []
## 複合役 [{ id, label, symbol, percent, lines, mask }]（表示用。倍率は line_mods と resonances に入っている）。
var formations: Array = []
## FULL BOARD { symbol, percent: 繰り返しによる強さ }。空でなければ、その絵柄のラインの代わりに専用の報酬を出す。
var full_board: Dictionary = {}
## 狙い撃ち { symbol, percent: 効果 %, full: 3 本とも PERFECT か, mods: 狙ったコマの威力・回数 }。空なら無し。
var snipe: Dictionary = {}
## 逆さの星座（天球の機構）: ハズレた回転で中段に並んだ、たがいに違う 3 つの役 { roles, percent }。空なら無し。
var stars: Dictionary = {}
## 回し方の技（CharacterArt.on_spin）。[{ label, role, power, hits, others, pay, leech, heal, block, volt, pierce, big, fx, attack }]
var skills: Array = []
## 共鳴の回転か（協力 RUSH。rush も真）。
var joint: bool = false
## 必殺技（UltimateData.pack）。空でなければ、これは回転ではなく必殺技の行動。
var ultimate: Dictionary = {}
## 支援の部分（宝石・盾・回復）を先に反映したか（RUSH へ入るとき）。
var support_done: bool = false


## 役の種類。attack / guard / heal / boost / bonus。
static func category(role: StringName) -> StringName:
	match role:
		&"shield":
			return &"guard"
		&"heart":
			return &"heal"
		&"gem":
			return &"boost"
		&"bar", &"seven", &"rainbow_seven":
			return &"bonus"
	return &"attack"


static func is_support(role: StringName) -> bool:
	return role == &"shield" or role == &"heart" or role == &"gem"


## 成立した役と種類（重複なし）。防御回転は guard に数える。
func tags() -> Array[StringName]:
	var out: Array[StringName] = []
	for s in roles():
		for t: StringName in [s, category(s)]:
			if not out.has(t):
				out.append(t)
	if guard_spin and not out.has(&"guard"):
		out.append(&"guard")
	if out.is_empty() and is_miss():
		out.append(&"miss")
	return out


## 成立した役（重複なし、成立順）。3 本とも PERFECT の狙い撃ちも、成立した役に数える。
func roles() -> Array[StringName]:
	var out: Array[StringName] = []
	for w in wins:
		if not out.has(w.symbol):
			out.append(w.symbol)
	if snipe.get("full", false) and not out.has(snipe.symbol):
		out.append(snipe.symbol)
	return out


## 札に絵柄を出す役 { 役: 数 }（ライン・縦役・狙い撃ち。成立順）。
func shown() -> Dictionary:
	var out := {}
	for x: Dictionary in wins + resonances + ([snipe] if not snipe.is_empty() else []):
		out[x.symbol] = int(out.get(x.symbol, 0)) + 1
	for role: StringName in stars.get("roles", []):
		out[role] = int(out.get(role, 0)) + 1
	return out


## 予告の計算に使う写し。support_done の印だけを独立させる（中身は確定済みで変わらない）。
func copy_for_preview() -> SpinAction:
	var c := SpinAction.new()
	for p in get_script().get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			c.set(p.name, get(p.name))
	return c


## 色や光の出どころに使う役（横・斜めの役がなければ縦役の絵柄。何も無ければ &""）。
func lead_role() -> StringName:
	if not wins.is_empty():
		return wins[0].symbol
	if not resonances.is_empty():
		return resonances[0].symbol
	return snipe.get("symbol", stars.roles[1] if not stars.is_empty() else &"")


func is_miss() -> bool:
	return wins.is_empty() and resonances.is_empty() and ultimate.is_empty() and snipe.is_empty()


## 表示用の見出し（「剣・盾」「ハズレ」など）。
func title() -> String:
	if not ultimate.is_empty():
		return str(ultimate.name)
	var names := PackedStringArray()
	for w in wins:
		var text: String = NAMES.get(w.symbol, String(w.symbol))
		if not names.has(text):
			names.append(text)
	if not snipe.is_empty():
		names.append(NAMES.get(snipe.symbol, String(snipe.symbol)) + "の狙い撃ち")
	if not stars.is_empty():
		names.append("逆さの星座")
	for r: Dictionary in resonances:
		var text: String = NAMES.get(r.symbol, String(r.symbol)) + "の共鳴"
		if not names.has(text):
			names.append(text)
	if names.is_empty():
		return "防御" if guard_spin else "ハズレ"
	return "・".join(names)


## 中身をそのまま文字列にする（ログと、同じ結果かどうかの比較に使う）。
func _to_string() -> String:
	var out := {}
	for p in get_script().get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[p.name] = get(p.name)
	return JSON.stringify(out)
