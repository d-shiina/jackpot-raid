#!/usr/bin/env python3
"""装備（data/equipment/*.tres）とシリーズ（data/equipment/sets/*.tres）を表から生成する。数値の調整はこの表を直して再実行する。
使い方: python3 tools/data/gen_equipment.py
効果は既存のレリックの型をそのまま使う（B = BattleRelicData、T = TimeRelicData、R = RushRelicData）。
名前・数値はすべて暫定（docs/EQUIPMENT_SYSTEM.md、U-130 は推奨案で仮置き）。
"""
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
SCRIPTS = {
    "E": "res://src/data/equipment/equipment_data.gd",
    "S": "res://src/data/equipment/equipment_set_data.gd",
    "B": "res://src/data/run/battle_relic_data.gd",
    "T": "res://src/data/time_relic_data.gd",
    "R": "res://src/data/rush_relic_data.gd",
    "L": "res://src/data/lottery_relic_data.gd",
    "Q": "res://src/data/equipment/equipment_rules.gd",
    "A": "res://src/data/equipment/awaken_style_data.gd",
}
CLASS = {"E": "EquipmentData", "S": "EquipmentSetData", "Q": "EquipmentRules"}

# 素材: id → 名前（落とす敵は gen_enemies.py の CODEX）
MATERIALS = {
    "moss_core": "苔の核", "worn_gear": "摩耗した歯車", "watch_lens": "監視機関のレンズ", "ancient_shell": "古代の甲殻", "wisp_ember": "灯の残り火",
    "scrap_plate": "廃材の板金", "time_crystal": "時刻結晶", "mimic_fang": "擬態の牙", "fate_shield_shard": "運命の盾片", "odds_marrow": "運の結石",
    "thunder_core": "雷の核", "blood_crystal": "血の結晶", "gluttony_core": "暴食の核", "broken_fate_core": "破損した運命核", "moth_dust": "金の鱗粉",
}

# エンチャント覚醒（全 5 部位が最大強化、型に関係なく）
ENCHANT_AWAKEN = ("全部位が目覚める: 敵へのダメージ +10%、最大 HP +10", [("B", {"attack_bonus_percent": 10, "max_hp_add": 10})])

# シリーズの覚醒: id → (真覚醒, 融合の主, 融合の副)。各 (説明, [(型, {効果})])
# 倍率は控えめにし、戦い方の違いは STYLES（覚醒ゲージ・一撃・代償）で出す。
SET_AWAKEN = {
    "thunder_legacy": (
        ("雷神の最終形態: 雷と PERFECT で電光をため、満ちると敵全体へ「神鳴」。得るブロック -30%。雷 +40%",
         [("B", {"role_power_bonus": {"bolt": 40}})]),
        ("雷が主: 電光をためて「神鳴」（威力 6 割）。得るブロック -30%。雷 +30%", [("B", {"role_power_bonus": {"bolt": 30}})]),
        ("雷が副: 一撃のたびに電力 +3。PERFECT のリール +10%", [("B", {"perfect_effect_add": 10})]),
    ),
    "blood_pact": (
        ("血族の最終形態: 攻撃のたびに HP を 3% 払い、失った HP ほど強くなる（最大 +80%）。払った血が満ちると「血の饗宴」。最大 HP -10",
         [("B", {"max_hp_add": -10, "role_power_bonus": {"skull": 50}})]),
        ("血が主: HP を払って強くなり、「血の饗宴」（威力 6 割）。ドクロ +30%", [("B", {"role_power_bonus": {"skull": 30}})]),
        ("血が副: 一撃で与えたダメージの 25% を回復", [("B", {"max_hp_add": 8})]),
    ),
    "maw_feast": (
        ("モルの最終形態: ハズレ・ブレイク・撃破を喰らい、満腹で「大捕食」（最大 HP も増える）。空腹で始まるターンは攻撃 -20%。勝利後に 10 回復",
         [("B", {"heal_after_battle": 10, "attack_bonus_percent": 15})]),
        ("暴食が主: 喰らって「大捕食」（威力 6 割）。空腹のターンは攻撃 -20%", [("B", {"attack_bonus_percent": 10})]),
        ("暴食が副: 一撃のたびに HP を 5 回復。勝利後に 5 回復", [("B", {"heal_after_battle": 5})]),
    ),
    "orrery_core": (
        ("オルディアの最終形態: 違う役を成立させるたびに星が灯り、4 つで「惑星直列」（攻撃・ブロック・回復・次のターンの回転 +1）。前の回転と同じ役は攻撃 -25%",
         [("B", {"role_power_bonus": {"sword": 30, "bolt": 30, "skull": 30}, "gem_bonus_add": 3})]),
        ("天球が主: 違う役で「惑星直列」（威力 6 割）。同じ役の連続は攻撃 -25%", [("B", {"role_power_bonus": {"sword": 20, "bolt": 20, "skull": 20}})]),
        ("天球が副: 一撃のたびにブロック 10", [("B", {"start_block": 8})]),
    ),
    "kaisen_don": (
        ("海鮮丼の最終形態: 役と PERFECT で具がのり（ハートと盾は 2 つ）、山盛りで「特上・全部のせ」（回復と、次のターンの魔力 +2）。丼を持つので得るブロック -50%",
         [("B", {"max_hp_add": 10})]),
        ("海鮮丼が主: 具をのせて「特上・全部のせ」（威力 6 割）。得るブロック -50%", [("B", {"max_hp_add": 5})]),
        ("海鮮丼が副: 一撃のたびに次のターンの魔力 +1。最大 HP +8", [("B", {"max_hp_add": 8})]),
    ),
}

# 覚醒の戦い方（src/data/equipment/awaken_style_data.gd）
STYLES = {
    "thunder_legacy": dict(display_name="雷神", burst_name="神鳴", color=(1.0, .86, .30), cap=11,
        gain={"bolt": 3, "perfect": 1, "rush": 1}, burst={"power_all": 36, "shock": 1},
        passive={"block_percent": 70, "rush_burst_percent": 150}, affinity="mage", affinity_cap=2, sub_flavor={"volt": 3}),
    "blood_pact": dict(display_name="血族", burst_name="血の饗宴", color=(1.0, .22, .30), cap=14,
        gain={"paid": 1, "rush": 2}, burst={"power_one": 55, "lifesteal": 40, "lifesteal_cap": 16},
        passive={"wound_attack": 80, "pay_percent": 3, "rush_burst_percent": 120}, affinity="explorer", affinity_cap=3, sub_flavor={"lifesteal": 25, "lifesteal_cap": 8}),
    "maw_feast": dict(display_name="暴食", burst_name="大捕食", color=(.78, .36, 1.0), cap=6,
        gain={"miss": 2, "break": 4, "kill": 3, "heart": 1, "rush": 1}, burst={"power_one": 25, "hp_percent": 12, "hp_cap": 60, "heal": 6, "max_hp": 2},
        passive={"hungry": -20, "rush_burst_percent": 130}, affinity="explorer", affinity_cap=1, sub_flavor={"heal": 5}),
    "orrery_core": dict(display_name="天球", burst_name="惑星直列", color=(.45, .82, 1.0), cap=4,
        gain={"distinct": 1, "rush": 1}, burst={"power_all": 28, "block": 12, "heal": 6, "spins": 1},
        passive={"repeat": -25, "rush_burst_percent": 120}, affinity="mage", affinity_cap=1, sub_flavor={"block": 10}),
    "kaisen_don": dict(display_name="海鮮丼", burst_name="特上・全部のせ", color=(1.0, .50, .26), cap=10,
        gain={"heart": 2, "shield": 2, "sword": 1, "bolt": 1, "perfect": 1, "rush": 1}, burst={"power_one": 40, "heal": 6, "mana": 2},
        passive={"block_percent": 50, "rush_burst_percent": 130}, affinity="sakai", affinity_cap=1, sub_flavor={"mana": 1}),
}

# その主人公で遊ぶときだけ出るシリーズ（店・報酬・設計図・鍛冶屋）。隠しキャラのもの（D-131）。
SET_HERO = {"kaisen_don": "sakai"}

# ユニーク活用型の覚醒（2 部位 + 2 部位 + この単品）: id → (説明, [(型, {効果})])。無い単品は既定の効果。
UNIQUE_AWAKEN_DEFAULT = ("単品が軸になる: 敵へのダメージ +15%", [("B", {"attack_bonus_percent": 15})])
UNIQUE_AWAKEN = {
    "bastion_cabinet": ("城塞の覚醒: 戦闘開始時ブロック 20、防御回転のブロック +8", [("B", {"start_block": 20, "guard_block_add": 8})]),
    "stone_button": ("石の覚醒: 盾 +60%", [("B", {"role_power_bonus": {"shield": 60}})]),
    "sword_button": ("刃の覚醒: 剣 +60%", [("B", {"role_power_bonus": {"sword": 60}})]),
    "heart_button": ("癒しの覚醒: ハート +80%、勝利後に 8 回復", [("B", {"role_power_bonus": {"heart": 80}, "heal_after_battle": 8})]),
    "iron_lever": ("鉄の覚醒: 最大 HP +30", [("B", {"max_hp_add": 30})]),
    "golden_lever": ("黄金の覚醒: ゴールド +50%、ショップ 2 割引", [("B", {"gold_percent": 50, "shop_price_percent": -20})]),
    "hourglass_lever": ("砂時計の覚醒: ASSIST_SLOW +20%、遅くなる回転 +1", [("T", {"assist_bp": 2000, "assist_extra_spins": 1})]),
    "cursed_idol_button": ("呪いの覚醒: 敵へのダメージ +40%", [("B", {"attack_bonus_percent": 40})]),
}

# シリーズ: id, 名前, 説明, 素材, ボス, [(部位数, 説明, 型, {効果})]
SETS = [
    ("thunder_legacy", "雷神の遺産", "雷と目押しのシリーズ。", "thunder_core", ["scale_inquisitor"], [
        (2, "雷の効果 +50%", "B", {"role_power_bonus": {"bolt": 50}}),
        (3, "PERFECT のリールの効果 +20%", "B", {"perfect_effect_add": 20}),
        (5, "1 ターンの回転権 +1", "B", {"spins_per_turn_add": 1}),
    ]),
    ("blood_pact", "血族の契約", "自傷を火力に変えるシリーズ。", "blood_crystal", ["dusk_warden"], [
        (2, "ドクロの自傷 -1、ドクロの効果 +20%", "B", {"skull_self_damage_add": -1, "role_power_bonus": {"skull": 20}}),
        (3, "ドクロの効果 +60%", "B", {"role_power_bonus": {"skull": 60}}),
        (5, "最大 HP +20、戦闘に勝つと HP を 15 回復", "B", {"max_hp_add": 20, "heal_after_battle": 15}),
    ]),
    ("maw_feast", "暴食の顎", "モルの素材で作るシリーズ。喰らうほど強くなる。", "gluttony_core", ["mol"], [
        (2, "戦闘に勝つと HP を 6 回復", "B", {"heal_after_battle": 6}),
        (3, "敵へのダメージ +10%", "B", {"attack_bonus_percent": 10}),
        (5, "最大 HP +20、敵へのダメージ +15%", "B", {"max_hp_add": 20, "attack_bonus_percent": 15}),
    ]),
    ("orrery_core", "天球の機構", "オルディアの素材で作るシリーズ。三つの核が攻めと守りを支える。", "broken_fate_core", ["ordia"], [
        (2, "剣・雷・ドクロの効果 +15%", "B", {"role_power_bonus": {"sword": 15, "bolt": 15, "skull": 15}}),
        (3, "盾の効果 +40%", "B", {"role_power_bonus": {"shield": 40}}),
        (5, "宝石 1 段の増加 +5%、PERFECT のリールの効果 +15%", "B", {"gem_bonus_add": 5, "perfect_effect_add": 15}),
    ]),
    ("kaisen_don", "特上海鮮丼", "坂井孝信の好物。食べて弾を込め、食べて耐える。", "ancient_shell", [], [
        (2, "いくらで給弾: ハートが揃うと魔力 +2。ハートの回復は半分", "B", {"heart_mana": 2, "role_power_bonus": {"heart": -50}}),
        (3, "わんこ撃ち: 必殺技を撃っても、次に要る魔力が増えない。必殺技の威力 -25%", "B", {"ultimate_flat_cost": True, "ultimate_power_percent": -25}),
        (5, "食べて耐える: 盾がブロックではなく、同じ量の回復になる", "B", {"shield_eat_percent": 100}),
    ]),
]

# 装備: id, 名前, 説明, 部位, レアリティ, シリーズ, 基本効果 [(型, {…})], 強化 [(段階, 型, {…})], 制作 {素材: 個数}
ITEMS = [
    # 筐体（ジョブ相当、U-130 推奨: 初期 + 自傷型・ブロック型・目押し型）
    ("shrine_cabinet", "石の祠", "誰でも使える初期の筐体。防御回転のブロック +2。", "cabinet", "common", "",
     [("B", {"guard_block_add": 2})],
     [(1, "B", {"max_hp_add": 6}), (2, "B", {"attack_bonus_percent": 5}), (3, "B", {"start_block": 6})], {}),
    ("blood_altar_cabinet", "血の祭壇", "自傷型。ドクロの効果 +60%、自傷 +1。", "cabinet", "rare", "blood_pact",
     [("B", {"role_power_bonus": {"skull": 60}, "skull_self_damage_add": 1})],
     [(1, "B", {"max_hp_add": 8}), (2, "B", {"role_power_bonus": {"skull": 30}}), (3, "B", {"attack_bonus_percent": 10})],
     {"blood_crystal": 2}),
    ("bastion_cabinet", "城塞の祠", "ブロック型。盾の効果 +40%、戦闘開始時ブロック 8、防御回転のブロック +4。", "cabinet", "rare", "",
     [("B", {"role_power_bonus": {"shield": 40}, "start_block": 8, "guard_block_add": 4})],
     [(1, "B", {"max_hp_add": 8}), (2, "B", {"guard_block_add": 4}), (3, "B", {"role_power_bonus": {"shield": 40}})],
     {"fate_shield_shard": 1, "ancient_shell": 2}),
    ("thunder_eye_cabinet", "雷眼の祠", "目押し型。PERFECT のリールの効果 +25%。", "cabinet", "rare", "thunder_legacy",
     [("B", {"perfect_effect_add": 25})],
     [(1, "B", {"perfect_effect_add": 10}), (2, "B", {"role_power_bonus": {"bolt": 25}}), (3, "B", {"perfect_effect_add": 15})],
     {"thunder_core": 2}),
    # 雷神の遺産
    ("thunder_lever", "雷鳴の起動核", "雷の効果 +30%。", "lever", "uncommon", "thunder_legacy",
     [("B", {"role_power_bonus": {"bolt": 30}})],
     [(1, "B", {"role_power_bonus": {"bolt": 15}}), (2, "B", {"attack_bonus_percent": 5}), (3, "B", {"role_power_bonus": {"bolt": 25}})],
     {"thunder_core": 1}),
    ("thunder_button", "雷光のボタン", "PERFECT のリールの効果 +8%。", "button", "uncommon", "thunder_legacy",
     [("B", {"perfect_effect_add": 8})],
     [(1, "B", {"perfect_effect_add": 4}), (2, "B", {"role_power_bonus": {"bolt": 10}}), (3, "B", {"perfect_effect_add": 6})],
     {"thunder_core": 1}),
    # 血族の契約
    ("blood_lever", "血杯の起動核", "ドクロの効果 +30%、最大 HP +6。", "lever", "uncommon", "blood_pact",
     [("B", {"role_power_bonus": {"skull": 30}, "max_hp_add": 6})],
     [(1, "B", {"max_hp_add": 6}), (2, "B", {"role_power_bonus": {"skull": 20}}), (3, "B", {"heal_after_battle": 6})],
     {"blood_crystal": 1}),
    ("fang_button", "牙のボタン", "ドクロの効果 +15%。", "button", "uncommon", "blood_pact",
     [("B", {"role_power_bonus": {"skull": 15}})],
     [(1, "B", {"max_hp_add": 4}), (2, "B", {"role_power_bonus": {"skull": 10}}), (3, "B", {"attack_bonus_percent": 4})],
     {"blood_crystal": 1}),
    # 暴食の顎（モル）
    ("maw_cabinet", "暴食の祭壇", "敵へのダメージ +12%、戦闘に勝つと HP を 4 回復。", "cabinet", "epic", "maw_feast",
     [("B", {"attack_bonus_percent": 12, "heal_after_battle": 4})],
     [(1, "B", {"max_hp_add": 8}), (2, "B", {"attack_bonus_percent": 6}), (3, "B", {"heal_after_battle": 6})],
     {"gluttony_core": 2, "mimic_fang": 2}),
    ("maw_lever", "喰らう起動核", "敵へのダメージ +6%、最大 HP +6。", "lever", "rare", "maw_feast",
     [("B", {"attack_bonus_percent": 6, "max_hp_add": 6})],
     [(1, "B", {"max_hp_add": 6}), (2, "B", {"attack_bonus_percent": 4}), (3, "B", {"heal_after_battle": 5})],
     {"gluttony_core": 1, "odds_marrow": 1}),
    ("maw_button", "顎のボタン", "敵へのダメージ +4%、戦闘に勝つと HP を 2 回復。", "button", "rare", "maw_feast",
     [("B", {"attack_bonus_percent": 4, "heal_after_battle": 2})],
     [(1, "B", {"max_hp_add": 4}), (2, "B", {"attack_bonus_percent": 3}), (3, "B", {"heal_after_battle": 2})],
     {"gluttony_core": 1, "mimic_fang": 1}),
    # 天球の機構（オルディア）
    ("orrery_cabinet", "天球の祭壇", "剣・雷・ドクロの効果 +20%、戦闘開始時ブロック 6。", "cabinet", "legendary", "orrery_core",
     [("B", {"role_power_bonus": {"sword": 20, "bolt": 20, "skull": 20}, "start_block": 6})],
     [(1, "B", {"max_hp_add": 8}), (2, "B", {"start_block": 6}), (3, "B", {"role_power_bonus": {"sword": 15, "bolt": 15, "skull": 15}})],
     {"broken_fate_core": 2, "fate_shield_shard": 2, "time_crystal": 2}),
    ("orrery_lever", "天球の起動核", "宝石 1 段の増加 +3%。", "lever", "epic", "orrery_core",
     [("B", {"gem_bonus_add": 3})],
     [(1, "B", {"max_hp_add": 6}), (2, "B", {"role_power_bonus": {"shield": 15}}), (3, "B", {"gem_bonus_add": 2})],
     {"broken_fate_core": 1, "time_crystal": 2}),
    ("orrery_button", "三色核のボタン", "剣・雷・ドクロの効果 +7%。", "button", "epic", "orrery_core",
     [("B", {"role_power_bonus": {"sword": 7, "bolt": 7, "skull": 7}})],
     [(1, "B", {"max_hp_add": 4}), (2, "B", {"role_power_bonus": {"shield": 10}}), (3, "B", {"role_power_bonus": {"sword": 5, "bolt": 5, "skull": 5}})],
     {"broken_fate_core": 1, "watch_lens": 1}),
    # 特上海鮮丼（坂井孝信だけ）
    ("kaisen_cabinet", "海鮮丼の祭壇", "剣・雷の効果 +20%、戦闘に勝つと HP を 4 回復。", "cabinet", "rare", "kaisen_don",
     [("B", {"role_power_bonus": {"sword": 20, "bolt": 20}, "heal_after_battle": 4})],
     [(1, "B", {"max_hp_add": 8}), (2, "B", {"role_power_bonus": {"sword": 15, "bolt": 15}}), (3, "B", {"heal_after_battle": 6})],
     {"ancient_shell": 3, "wisp_ember": 1}),
    ("kaisen_lever", "大トロの起動核", "剣・雷の効果 +12%、最大 HP +6。", "lever", "uncommon", "kaisen_don",
     [("B", {"role_power_bonus": {"sword": 12, "bolt": 12}, "max_hp_add": 6})],
     [(1, "B", {"max_hp_add": 6}), (2, "B", {"role_power_bonus": {"sword": 8, "bolt": 8}}), (3, "B", {"heal_after_battle": 5})],
     {"ancient_shell": 2}),
    ("kaisen_button", "いくらのボタン", "剣・雷の効果 +5%。", "button", "uncommon", "kaisen_don",
     [("B", {"role_power_bonus": {"sword": 5, "bolt": 5}})],
     [(1, "B", {"max_hp_add": 4}), (2, "B", {"perfect_effect_add": 4}), (3, "B", {"role_power_bonus": {"sword": 5, "bolt": 5}})],
     {"ancient_shell": 2}),
    # 単品
    ("stone_button", "石のボタン", "盾の効果 +12%。", "button", "common", "",
     [("B", {"role_power_bonus": {"shield": 12}})],
     [(1, "B", {"max_hp_add": 3}), (2, "B", {"guard_block_add": 2}), (3, "B", {"role_power_bonus": {"shield": 12}})], {"ancient_shell": 3}),
    ("sword_button", "刃のボタン", "剣の効果 +12%。", "button", "common", "",
     [("B", {"role_power_bonus": {"sword": 12}})],
     [(1, "B", {"role_power_bonus": {"sword": 6}}), (2, "B", {"attack_bonus_percent": 3}), (3, "B", {"role_power_bonus": {"sword": 12}})], {"worn_gear": 3}),
    ("heart_button", "癒しのボタン", "ハートの効果 +20%。", "button", "common", "",
     [("B", {"role_power_bonus": {"heart": 20}})],
     [(1, "B", {"max_hp_add": 3}), (2, "B", {"role_power_bonus": {"heart": 10}}), (3, "B", {"heal_after_battle": 3})], {"wisp_ember": 2, "moss_core": 1}),
    ("iron_lever", "鉄の起動核", "最大 HP +8。", "lever", "common", "",
     [("B", {"max_hp_add": 8})],
     [(1, "B", {"max_hp_add": 4}), (2, "B", {"start_block": 4}), (3, "B", {"attack_bonus_percent": 5})], {"scrap_plate": 3}),
    ("golden_lever", "黄金の起動核", "戦闘で得るゴールド +25%。", "lever", "uncommon", "",
     [("B", {"gold_percent": 25})],
     [(1, "B", {"gold_percent": 10}), (2, "B", {"shop_price_percent": -10}), (3, "B", {"gold_percent": 15})], {"mimic_fang": 2, "worn_gear": 2}),
    ("hourglass_lever", "砂時計の起動核", "リーチのとき、最後のリールが遅くなる確率 +15%（ASSIST_SLOW）。", "lever", "rare", "",
     [("T", {"assist_bp": 1500})],
     [(1, "T", {"assist_bp": 500}), (2, "T", {"assist_extra_spins": 1}), (3, "T", {"assist_bp": 1000})], {"time_crystal": 3}),
    ("cursed_idol_button", "呪いの偶像ボタン", "敵へのダメージ +20%、最大 HP -10。", "button", "cursed", "",
     [("B", {"attack_bonus_percent": 20, "max_hp_add": -10})],
     [(1, "B", {"attack_bonus_percent": 5}), (2, "B", {"attack_bonus_percent": 5}), (3, "B", {"attack_bonus_percent": 10})], {"odds_marrow": 1, "mimic_fang": 2}),
    # 魔導基板（強化なし、U-119）。抽選を変える基板は後回し（U-001・U-114 待ち）。今の仕組みで作れるものだけ。
    ("fever_board", "熱狂基板", "RUSH 突入時にストック +1。最大 HP -10%。", "core_board", "epic", "",
     [("R", {"entry_stock": 1, "max_hp_percent": -10})], [], {}),
    ("afterglow_board", "残光基板", "SECOND WIND の回転 +2。", "core_board", "rare", "",
     [("R", {"second_wind_extra_spins": 2})], [], {}),
    # 抽選を変える基板（7A.1）。抽選表の値と、抽選のあとの扱いだけを変える（LotteryRelicData）。
    ("reverse_board", "裏基板", "ボーナスの成立確率 3 倍。ボーナスが出なかった回転の与ダメージ半減。", "core_board", "epic", "",
     [("L", {"bonus_percent": 300, "normal_power_percent": 50})], [], {"odds_marrow": 2, "moth_dust": 1}),
    ("ceiling_board", "天井基板", "通常時にフラグなしが 12 回転続くと、次の回転で紺の三角が確定する。", "core_board", "rare", "",
     [("L", {"pity_spins": 12, "pity_role": "bar"})], [], {"watch_lens": 3, "moss_core": 2}),
    ("chain_board", "連鎖基板", "ボーナスが出るたび 50% で追加回転 +1。", "core_board", "rare", "",
     [("L", {"after_bonus_free_spin_bp": 5000})], [], {"worn_gear": 4, "moth_dust": 1}),
    ("kakuhen_board", "確変基板", "ボーナスのあと 15 回転、ボーナスの成立確率 2 倍。", "core_board", "epic", "",
     [("L", {"after_bonus_spins": 15, "after_bonus_percent": 200})], [], {"odds_marrow": 1, "time_crystal": 2, "moth_dust": 1}),
]


def val(v):
    if isinstance(v, str) and not v.startswith('"'):
        return '&"%s"' % v if v.replace("_", "").isalnum() and v.isascii() else '"%s"' % v
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, tuple):
        return "Color(%s, 1)" % ", ".join("%g" % x for x in v)
    if isinstance(v, list):
        return "Array[StringName]([%s])" % ", ".join('&"%s"' % s for s in v)
    if isinstance(v, dict):
        return "{\n%s\n}" % ",\n".join('&"%s": %s' % (k, n if isinstance(n, int) else '&"%s"' % n) for k, n in v.items())
    return '"%s"' % v


class Writer:
    def __init__(self, kind):
        self.kind = kind
        self.used = []
        self.subs = []

    def sub(self, rid, t, fields):
        if t not in self.used:
            self.used.append(t)
        sid = "e%d" % (len(self.subs) + 1)
        lines = ['[sub_resource type="Resource" id="%s"]' % sid, 'script = ExtResource("%s")' % t, 'id = &"%s"' % rid]
        for k, v in fields.items():
            lines.append("%s = %s" % (k, '"%s"' % v if k.endswith("_name") else val(v)))
        self.subs.append("\n".join(lines))
        return 'SubResource("%s")' % sid

    def write(self, path, fields):
        head = ['[gd_resource type="Resource" script_class="%s" load_steps=%d format=3]' % (CLASS[self.kind], 2 + len(self.used) + len(self.subs)), "",
                '[ext_resource type="Script" path="%s" id="%s"]' % (SCRIPTS[self.kind], self.kind)]
        for t in self.used:
            head.append('[ext_resource type="Script" path="%s" id="%s"]' % (SCRIPTS[t], t))
        body = ["[resource]", 'script = ExtResource("%s")' % self.kind] + fields
        with open(path, "w", encoding="utf-8") as f:
            f.write("\n".join(head) + "\n\n" + "\n\n".join(self.subs) + ("\n\n" if self.subs else "") + "\n".join(body) + "\n")


def main():
    out = os.path.join(ROOT, "data", "equipment")
    sets_out = os.path.join(out, "sets")
    os.makedirs(sets_out, exist_ok=True)
    for f in os.listdir(out):
        if f.endswith(".tres"):
            os.remove(os.path.join(out, f))
    for f in os.listdir(sets_out):
        if f.endswith(".tres"):
            os.remove(os.path.join(sets_out, f))
    for sid, name, desc, mat, bosses, bonus in SETS:
        w = Writer("S")
        effs = [w.sub("eq_%s_%d" % (sid, n), t, fl) for n, _, t, fl in bonus]
        w.write(os.path.join(sets_out, sid + ".tres"), [
            'id = &"%s"' % sid, 'display_name = "%s"' % name, 'description = "%s"' % desc,
            "bonus_counts = PackedInt32Array(%s)" % ", ".join(str(n) for n, *_ in bonus),
            "bonus_effects = Array[Resource]([%s])" % ", ".join(effs),
            "bonus_texts = PackedStringArray(%s)" % ", ".join('"%s"' % t for _, t, *_ in bonus),
            'material_id = &"%s"' % mat, "boss_ids = %s" % val(bosses)] + hero_field(sid) + awaken_fields(w, sid))
    for iid, name, desc, kind, rarity, set_id, base, ups, recipe in ITEMS:
        w = Writer("E")
        b = [w.sub("eq_%s" % iid, t, fl) for t, fl in base]
        u = [w.sub("eq_%s_up%d" % (iid, lv), t, fl) for lv, t, fl in ups]
        fields = ['id = &"%s"' % iid, 'display_name = "%s"' % name, 'description = "%s"' % desc, 'slot_kind = &"%s"' % kind,
                  'rarity = &"%s"' % rarity, 'set_id = &"%s"' % set_id, "base_effects = Array[Resource]([%s])" % ", ".join(b),
                  "upgrade_effects = Array[Resource]([%s])" % ", ".join(u),
                  "upgrade_levels = PackedInt32Array(%s)" % ", ".join(str(lv) for lv, *_ in ups)]
        fields += hero_field(set_id)
        if recipe:
            fields.append("recipe = %s" % val(recipe))
        if not set_id and kind != "core_board":
            text, effs = UNIQUE_AWAKEN.get(iid, UNIQUE_AWAKEN_DEFAULT)
            ue = [w.sub("eq_%s_unique" % iid, t, fl) for t, fl in effs]
            fields += ["unique_awaken_effects = Array[Resource]([%s])" % ", ".join(ue), 'unique_awaken_text = "%s"' % text]
        w.write(os.path.join(out, iid + ".tres"), fields)
    w = Writer("Q")
    text, effs = ENCHANT_AWAKEN
    ee = [w.sub("eq_enchant_awaken", t, fl) for t, fl in effs]
    w.write(os.path.join(ROOT, "data", "equipment_rules.tres"),
            ["enchant_awaken_effects = Array[Resource]([%s])" % ", ".join(ee), 'enchant_awaken_text = "%s"' % text,
             "material_names = {%s}" % ", ".join('&"%s": "%s"' % kv for kv in MATERIALS.items())])
    print("装備 %d 個、シリーズ %d 個を書き出した" % (len(ITEMS), len(SETS)))


def hero_field(sid):
    return ['hero = &"%s"' % SET_HERO[sid]] if sid in SET_HERO else []


def awaken_fields(w, sid):
    out = []
    for key, (text, effs) in zip(("true_awaken", "fusion_main", "fusion_sub"), SET_AWAKEN[sid]):
        e = [w.sub("eq_%s_%s" % (sid, key), t, fl) for t, fl in effs]
        out += ["%s_effects = Array[Resource]([%s])" % (key, ", ".join(e)), '%s_text = "%s"' % (key, text)]
    out.append("style = %s" % w.sub(sid, "A", STYLES[sid]))
    return out


if __name__ == "__main__":
    main()
