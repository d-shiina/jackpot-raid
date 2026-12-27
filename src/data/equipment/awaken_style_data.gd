class_name AwakenStyleData
extends Resource
## 真覚醒・融合覚醒で手に入る「戦い方」（docs/EQUIPMENT_SYSTEM.md 15 章）。シリーズごとに 1 つ。
## 覚醒ゲージの溜まり方・満ちたときの一撃・ふだんの代償を、値の組み合わせで表す（tools/data/gen_equipment.py の表から生成）。
## 真覚醒は main をそのまま、融合覚醒は main を弱めたものに、副のシリーズの sub_flavor を足して使う。

@export var id: StringName
@export var display_name: String = ""
## 満ちたときの一撃の名前。
@export var burst_name: String = ""
@export var color: Color = Color.WHITE
@export var cap: int = 6
## 溜まり方 { きっかけ: 量 }。きっかけは 役の名前 / perfect（PERFECT のリール 1 本）/ rush（RUSH の回転）/ miss（ハズレ）
## / paid（払った HP 1）/ break（ブレイク）/ kill（撃破）/ distinct（まだ灯っていない役の種類）。
@export var gain: Dictionary = {}
## 満ちたときの一撃 { power_all, power_one, hp_percent（狙った敵の最大 HP の %）, hp_cap, heal, block, lifesteal（与えたダメージの %）,
##   lifesteal_cap, shock, volt, spins（次のターンの追加回転）, max_hp }
@export var burst: Dictionary = {}
## ふだんの効果と代償 { block_percent, wound_attack, pay_percent, hungry, repeat, rush_burst_percent }
@export var passive: Dictionary = {}
## 相性の良いキャラクターと、必要な量の軽減。
@export var affinity: StringName = &""
@export var affinity_cap: int = 0
@export_group("融合覚醒")
@export var fusion_cap_percent: int = 150
@export var fusion_power_percent: int = 60
## 副のシリーズになったとき、相手の一撃へ足すもの（burst と同じキー）。
@export var sub_flavor: Dictionary = {}

@export_group("キャラクターごとの真覚醒（docs/CHARACTER_AWAKENING.md）")
## { キャラクター: { name, text, art: 回し方の値の差し替え, passive } }。持っている人の真覚醒は、共通のゲージの一撃の代わりに回し方そのものが変わる。
## 融合覚醒と、ここに無いキャラクターは共通のまま。
@export var heroes: Dictionary = {}

const NO_GAUGE := 1 << 20
const POWER_KEYS: Array[String] = ["power_all", "power_one", "hp_percent", "heal", "block", "max_hp"]


## Battle へ渡す値。sub があれば融合覚醒。中身は数値と文字だけ（通信でそのまま送る）。
static func pack(main: AwakenStyleData, sub: AwakenStyleData, hero: StringName) -> Dictionary:
	if main == null:
		return {}
	if sub == null and main.heroes.has(hero):
		var h: Dictionary = main.heroes[hero]
		return {"id": String(main.id), "name": str(h.name), "cap": NO_GAUGE, "sub": "", "gain": {}, "burst": {}, "passive": _plain(h.get("passive", {})),
			"hero": String(hero), "art": (h.art as Dictionary).duplicate(true)}
	var out := {"id": String(main.id), "name": main.burst_name, "cap": main.cap, "sub": ""}
	var hit := {}
	for k in main.burst:
		var n := int(main.burst[k])
		if sub != null and POWER_KEYS.has(String(k)):
			n = maxi(n * main.fusion_power_percent / 100, 1)
		hit[String(k)] = n
	if sub != null:
		out.sub = String(sub.id)
		out.cap = main.cap * main.fusion_cap_percent / 100
		for k in sub.sub_flavor:
			hit[String(k)] = int(hit.get(String(k), 0)) + int(sub.sub_flavor[k])
	if hero != &"" and hero == main.affinity:
		out.cap = int(out.cap) - main.affinity_cap
	out.cap = maxi(int(out.cap), 1)
	out["gain"] = _plain(main.gain)
	out["burst"] = hit
	out["passive"] = _plain(main.passive)
	return out


static func _plain(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[String(k)] = int(d[k])
	return out
