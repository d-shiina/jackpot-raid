#!/usr/bin/env python3
"""敵データ（data/enemies/*.tres）を表から生成する。数値の調整はこの表を直して再実行する。
使い方: python3 tools/data/gen_enemies.py
行動: (種類, 値, 回数, 名前)。種類 = attack / multi_attack / charge / guard / buff / poison / jam ほか（enemy_action_data.gd）
ROSTER = いま出てくる 17 体（固有能力つき、docs/ENEMIES.md）。ENEMIES = それ以前の敵（編成に入れていない。セーブの互換と検証のために残す）。
ENCOUNTERS = 編成。data/encounters.tres に書き出す。
"""
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")

# 幕・区分ごとの倍率（%）。下の表の HP と行動の値（攻撃・連撃。毒はブロックで防げないので掛けない）に掛ける。tools/sim/run_sim.gd の結果を見て合わせる。
SCALE = {  # (幕, 区分): (HP %, 攻撃 %)
    (1, "normal"): (115, 115), (1, "elite"): (115, 105), (1, "boss"): (180, 125),
    (2, "normal"): (200, 165), (2, "elite"): (150, 120), (2, "boss"): (160, 130),
    (3, "normal"): (320, 200), (3, "elite"): (260, 165), (3, "boss"): (300, 165),
}

# id, 名前, 区分, 幕, HP, 最初の行動をランダムに, ゴールド(min,max), 色(r,g,b), 大きさ, 発光(r,g,b,a), 説明, 行動
ENEMIES = [
    # 第 1 幕 雲海の回廊
    ("moss_guardian", "苔むした番人", "normal", [1], 64, True, (10, 16), (0.72, 0.86, 0.62), 0.8, (0, 0, 0, 0),
     "回廊を守る小さな石像。素直に殴ってくる。",
     [("attack", 7, 1, ""), ("attack", 9, 1, ""), ("guard", 8, 1, ""), ("attack", 11, 1, "体当たり")]),
    ("dice_imp", "賽振りの小鬼", "normal", [1], 52, True, (10, 16), (0.95, 0.6, 0.5), 0.7, (1.0, 0.5, 0.3, 0.5),
     "賽を投げつけてくる。強化されると痛い。",
     [("multi_attack", 3, 3, "賽つぶて"), ("attack", 8, 1, ""), ("buff", 20, 1, "出目操作"), ("multi_attack", 3, 3, "賽つぶて")]),
    ("rusty_counter", "錆びた計数機", "normal", [1], 72, True, (10, 16), (0.75, 0.62, 0.45), 0.85, (0, 0, 0, 0),
     "歯車の詰まった計数機。回転を狂わせてくる。",
     [("attack", 7, 1, ""), ("jam", 1, 1, "歯車噛み"), ("attack", 10, 1, ""), ("guard", 10, 1, "")]),
    # 第 2 幕 沈む賭場
    ("poison_steward", "毒杯の給仕", "normal", [2], 96, True, (14, 22), (0.6, 0.9, 0.6), 0.85, (0.4, 1.0, 0.4, 0.5),
     "毒入りの杯を振る舞う。毒はブロックで防げない。",
     [("poison", 3, 1, "毒杯"), ("attack", 10, 1, ""), ("attack", 12, 1, ""), ("poison", 2, 1, "毒杯")]),
    ("twin_dealers", "双子の札使い", "normal", [2], 104, True, (14, 22), (0.7, 0.7, 1.0), 0.9, (0.5, 0.6, 1.0, 0.5),
     "二人で札を投げる連撃。ブロックを 1 発ずつ削る。",
     [("multi_attack", 5, 2, "札投げ"), ("guard", 12, 1, ""), ("multi_attack", 6, 2, "札投げ"), ("attack", 13, 1, "")]),
    ("iron_collector", "黒鉄の取り立て人", "normal", [2], 118, True, (14, 22), (0.55, 0.55, 0.6), 1.0, (0, 0, 0, 0),
     "取り立ては容赦がない。回転権も奪う。",
     [("attack", 13, 1, ""), ("attack", 15, 1, ""), ("jam", 1, 1, "差し押さえ"), ("attack", 17, 1, "取り立て")]),
    ("silver_tongue", "千枚舌の胴元", "elite", [2], 200, False, (35, 50), (0.95, 0.8, 1.0), 1.15, (1.0, 0.6, 1.0, 0.6),
     "強化、毒、大技と手数が多い。",
     [("buff", 25, 1, "口上"), ("multi_attack", 5, 3, "札の雨"), ("poison", 3, 1, "甘い毒"), ("charge", 0, 1, ""),
      ("attack", 32, 1, "大勝負")]),
    # 第 3 幕 神域の階
    ("halo_sentinel", "光輪の衛士", "normal", [3], 140, True, (18, 28), (1.0, 1.0, 0.85), 1.0, (1.0, 1.0, 0.7, 0.6),
     "硬い守りと重い一撃。",
     [("attack", 16, 1, ""), ("guard", 18, 1, ""), ("attack", 20, 1, "光輪斬"), ("multi_attack", 7, 2, "")]),
    ("time_eater", "時喰い", "normal", [3], 130, True, (18, 28), (0.6, 0.85, 1.0), 0.95, (0.4, 0.8, 1.0, 0.6),
     "時間を喰らう獣。回転権と体力をじわじわ削る。",
     [("jam", 1, 1, "時喰らい"), ("attack", 17, 1, ""), ("poison", 3, 1, "腐食"), ("multi_attack", 6, 3, "")]),
    ("seven_eyed_beast", "七つ目の守護獣", "elite", [3], 270, False, (45, 60), (0.9, 0.5, 0.5), 1.25, (1.0, 0.3, 0.3, 0.7),
     "七つの目で狙いを定め、大技を放つ。",
     [("attack", 18, 1, ""), ("charge", 0, 1, ""), ("attack", 42, 1, "七眼の光"), ("guard", 20, 1, ""), ("buff", 20, 1, "凝視")]),
]


# 1 行動 = (種類, 値, 回数, 名前[, 追加の項目])。値は home の幕での実際の値（SCALE は掛けない）。
ROSTER = {
    "mosslim": dict(
        name="モスリム", tier="normal", home=1, hp=78, gold=(10, 16), tint=(.62, .86, .55), scale=.72, glow=(.4, .9, .4, .3),
        desc="苔むした軟体。力を蓄えては、まとめてぶつけてくる。", weak=["bolt"], brk=22, start_random=False,
        trait=("stockpile", "蓄積", "2 回攻撃したあと、3 回目は倍の力でぶつかってくる。", "3 回目の前に盾を集めるか、ブレイクで攻撃を消す。", {}),
        actions=[("attack", 10, 1, "体当たり"), ("attack", 10, 1, "体当たり"), ("attack", 21, 1, "苔の大玉")]),
    "gear_rat": dict(
        name="ギアラット", tier="normal", home=1, hp=66, gold=(10, 16), tint=(.86, .62, .40), scale=.66, glow=(1, .6, .2, .4),
        desc="歯車を回す小さな獣。回るほど速くなる。", weak=["sword"], brk=20, start_random=False,
        trait=("accel", "加速", "行動するたびに攻撃の回数が 1 増える（最大 5 回）。", "早めに倒す。ブレイクで回数が元に戻る。", {"max_hits": 5}),
        actions=[("multi_attack", 5, 1, "歯車かじり")]),
    "float_eye": dict(
        name="フロートアイ", tier="normal", home=1, hp=72, gold=(10, 16), tint=(.60, .78, .95), scale=.74, glow=(.5, .8, 1, .5),
        desc="宙に浮く目。見つめたリールを速く回す。", weak=["bolt"], brk=20, start_random=False,
        trait=("gaze", "視覚干渉", "予告したリール 1 本を、次のターンだけ 15% 速くする。", "そのリールを GREAT 以上で止めると元に戻り、敵が傷つく。", {"backfire_percent": 12}),
        actions=[("attack", 10, 1, "光線"), ("gaze", 15, 1, ""), ("attack", 14, 1, "凝視の光")]),
    "moss_crab": dict(
        name="コケガニ", tier="normal", home=1, hp=74, gold=(10, 16), tint=(.66, .80, .60), scale=.78, glow=(0, 0, 0, 0),
        desc="石の殻を背負う蟹。攻撃した直後は殻が開く。", weak=["skull"], brk=22, start_random=False,
        trait=("shell", "石殻", "殻にこもる間は被ダメージ −80%。攻撃した直後は殻が開き、150% になる。", "殻のあるターンは守りを整え、開いたら攻める。ブレイクで殻がはがれる。", {"guard_percent": 80, "open_percent": 150}),
        actions=[("attack", 11, 1, "はさみ"), ("attack", 11, 1, "はさみ"), ("shell", 0, 1, "")]),
    "lamp_wisp": dict(
        name="ランプウィスプ", tier="normal", home=1, hp=52, gold=(8, 14), tint=(.72, .90, 1), scale=.6, glow=(.5, .9, 1, .8),
        desc="灯に宿る精霊。傷ついた仲間を癒やす。", weak=["sword"], brk=16, start_random=False,
        trait=("life", "生命循環", "HP の割合がいちばん低い仲間を回復する（2 ターン休む）。仲間がいなければ攻撃する。", "先に狙って倒す。ブレイクで回復を止める。", {"cooldown": 2}),
        actions=[("attack", 7, 1, "灯の火", {"status": "burn", "status_stacks": 1, "status_turns": 2}), ("heal_ally", 18, 1, ""), ("attack", 10, 1, "灯の火")]),
    "scrap_golem": dict(
        name="スクラップゴーレム", tier="normal", home=2, hp=245, gold=(16, 24), tint=(.72, .60, .50), scale=1.05, glow=(1, .5, .2, .5),
        desc="廃材の巨体。2 ターンかけて溜め、3 倍の一撃を放つ。", weak=["bolt"], brk=34, start_random=False,
        trait=("overcharge", "過充電", "2 ターン溜めたあと、ふつうの 3 倍の一撃。", "溜めている間に最大 HP の 30% を削ると中断し、1 ターン動けなくなる。", {"stop_percent": 30}),
        actions=[("attack", 17, 1, "鉄拳"), ("charge", 0, 1, "過充電 1/2"), ("charge", 0, 1, "過充電 2/2"), ("attack", 52, 1, "全放出")]),
    "clock_bird": dict(
        name="クロックバード", tier="normal", home=2, hp=190, gold=(16, 24), tint=(.55, .62, .90), scale=.82, glow=(.9, .8, .4, .5),
        desc="時を告げる鳥。次のターンの時間をついばむ。", weak=["sword"], brk=26, start_random=False,
        trait=("thief", "時間窃盗", "次のターンの通常スピンを 1 回減らす。続けては使わない。RUSH の間は効かない。", "予告しているターンにブレイクすると阻止でき、追加スピン +1。", {}),
        actions=[("attack", 17, 1, "ついばみ"), ("steal", 1, 1, ""), ("multi_attack", 10, 2, "針の羽"), ("attack", 22, 1, "時報")]),
    "mimic": dict(
        name="ミミック", tier="normal", home=2, hp=205, gold=(26, 38), tint=(.70, .50, .42), scale=.85, glow=(1, .8, .3, .5),
        desc="宝箱のふりをした獣。最後に見た役をまねる。", weak=["skull"], brk=28, start_random=False,
        trait=("mimic", "模倣", "最後に成立した役の性質をまねる。攻撃役→攻撃、盾→防御、ハート→回復、宝石→強化、ボーナス→大技（上限あり）。", "3 スピン目に何を成立させるかで、相手の行動を選べる。", {"max_boost": 30}),
        actions=[("mimic", 21, 1, ""), ("mimic", 21, 1, ""), ("attack", 25, 1, "かみつき")]),
    "fate_warden": dict(
        name="運命の番人", tier="elite", home=1, hp=195, gold=(25, 35), tint=(.80, .78, .70), scale=1.15, glow=(.3, .9, .8, .6),
        desc="盾を構える守護者。盾を失うと捨て身になる。", weak=["bar"], brk=36, start_random=False,
        trait=("warden", "運命の盾", "盾がある間は被ダメージ −40%。反撃の構えのターンは、与えたダメージの 40% が返ってくる。", "反撃の構えには攻撃を控えるか盾を用意する。盾を壊すと守りを失い、行動が変わる。", {"shield_percent": 40, "counter_cap_percent": 25}),
        parts=[("shield", "盾", 25, "bolt")],
        actions=[("attack", 12, 1, "槍"), ("guard", 12, 1, "構え"), ("counter", 40, 1, ""), ("attack", 16, 1, "盾打ち", {"status": "vulnerable", "status_stacks": 1, "status_turns": 1})],
        phase_actions=[("multi_attack", 7, 2, "乱れ槍"), ("charge", 0, 1, ""), ("attack", 31, 1, "捨て身の突き")]),
    "odds_eater": dict(
        name="確率喰らい", tier="elite", home=2, hp=460, gold=(35, 50), tint=(.45, .30, .40), scale=1.2, glow=(1, .4, .2, .7),
        desc="成立した役の運を喰らい、力に変える。", weak=["sword"], brk=42, start_random=False, pattern="weighted",
        trait=("odds", "確率吸収", "役が成立するたびに運を喰らい、1 につき攻撃力 +6%（最大 10）。", "ブレイクさせると、ためた運が逆流して本人が傷つく。", {"per_energy": 6, "max_energy": 10, "backflow_percent": 2}),
        actions=[("attack", 19, 1, "丸かじり", {"weight": 5}), ("multi_attack", 7, 3, "骰の牙", {"weight": 4}),
                 ("guard", 18, 1, "胃袋の壁", {"weight": 2, "cooldown": 2}), ("attack", 16, 1, "運の澱み", {"weight": 3, "cooldown": 2, "status": "attack_down", "status_stacks": 1, "status_turns": 1})]),
    "time_executor": dict(
        name="時の執行者", tier="elite", home=3, hp=1150, gold=(45, 60), tint=(.45, .48, .75), scale=1.25, glow=(.95, .8, .4, .7),
        desc="刻限を告げる執行者。0 になると裁きを下す。", weak=["bolt"], brk=50, start_random=False,
        trait=("countdown", "刻限", "カウントが 0 になると大技。それまでは軽く攻撃してくる。", "PERFECT 5 回で 1 ターン延び、15 回で止まって追加スピン +1。", {"count": 3, "delay_marks": 5, "cancel_marks": 15}),
        actions=[("count", 21, 1, "刻む"), ("attack", 89, 1, "刻限の裁き")]),
    "mol": dict(
        name="モル", tier="boss", home=2, hp=1200, gold=(80, 100), tint=(.40, .30, .45), scale=1.0, glow=(1, .55, .25, .8),
        desc="何でも喰らう大食らい。満腹になると暴れ、そのあと眠くなる。", weak=["sword", "bolt"], brk=58, start_random=False,
        trait=("gluttony", "暴食", "役が成立するほど満腹度が増え（強い役ほど多く、RUSH 中は 2 倍）、100% で次のターンに大技。大技のあとは消化で被ダメージ 200%。HP 50% 以下で、最後に成立した図柄を奪う。",
               "満腹の前に盾を用意し、消化のターンに攻める。奪われた図柄は弱点の役（剣・雷）かブレイクで取り返せ、効果 +50% になる。放っておいても 2 ターンで戻る。",
               {"eat_role": 6, "eat_boost": 9, "eat_bonus": 24, "digest_percent": 200, "return_percent": 50, "seal_turns": 2, "seal_rest": 4}),
        phase_hp=50, omen="腹の虫が、床を揺らしている。",
        actions=[("attack", 20, 1, "かぶりつき"), ("multi_attack", 9, 2, "舌打ち"), ("guard", 18, 1, "腹の守り"), ("devour", 52, 1, ""), ("rest", 0, 1, "消化")],
        phase_actions=[("attack", 25, 1, "かぶりつき"), ("multi_attack", 10, 3, "暴れ食い"), ("devour", 62, 1, ""), ("rest", 0, 1, "消化")]),
    "ordia": dict(
        name="オルディア", tier="boss", home=3, hp=3200, gold=(0, 0), tint=(.95, .92, .80), scale=1.6, glow=(1, .9, .6, .9),
        desc="運命機関の中枢。3 つの核が入れ替わりながら守る。", weak=[], brk=66, start_random=False,
        trait=("cores", "三相の核", "赤（攻撃 +30%）・青（被ダメージ −40%）・緑（自己修復）の核がターンごとに入れ替わる。HP 40% 以下で 2 つ同時に働く。",
               "働いている核にはダメージが通る。弱点の役（赤=剣、青=雷、緑=ドクロ）なら 2 倍。3 つとも壊すと中央の核が露出し、被ダメージ 200%。",
               {"red_percent": 30, "blue_percent": 40, "green_percent": 3, "bare_percent": 200, "bare_turns": 3, "fast_hp_percent": 40}),
        omen="三つの光が、順に瞬いている。",
        parts=[("red", "赤の核", 10, "sword"), ("blue", "青の核", 10, "bolt"), ("green", "緑の核", 10, "skull")],
        actions=[("attack", 32, 1, "天輪"), ("multi_attack", 13, 3, "星の雨"), ("guard", 40, 1, "軌道の守り"), ("charge", 0, 1, "天球が揃う"), ("attack", 80, 1, "運命の裁定")]),
    "dusk_warden": dict(
        name="宵の番人", tier="boss", home=1, hp=378, gold=(60, 75), tint=(1, 1, 1), scale=1.3, glow=(.9, .5, 1, .7),
        desc="第 1 幕の主。連撃と大技を織り交ぜる。", weak=["skull"], brk=52, start_random=False,
        trait=("", "宵の刻", "三連の杖のあとに構えて力を溜め、宵の鉄槌を落とす。戦いが長引くほど攻撃力が上がる。", "溜めを見たら、次のターンは盾を集めるか、ブレイクで鉄槌を消す。", {}),
        omen="杖の音が、三つ聞こえた。次に備えろ。",
        actions=[("attack", 12, 1, ""), ("multi_attack", 5, 3, "三連の杖"), ("guard", 14, 1, ""), ("charge", 0, 1, ""), ("attack", 35, 1, "宵の鉄槌"), ("buff", 15, 1, "宵闇")]),
    "vault_colossus": dict(
        name="金庫番の巨像", tier="boss", home=1, hp=420, gold=(60, 75), tint=(.85, .75, .45), scale=1.35, glow=(1, .85, .3, .7),
        desc="第 1 幕の主。三つの錠で身を守る、歩く金庫。", weak=["bolt"], brk=56, start_random=False,
        trait=("locks", "三つの錠", "錠が閉じている間は被ダメージ −30%。違う種類の役が成立するたびに 1 つ開き、全部開くと 2 ターンの間 150% になる。", "剣・盾・雷のように、違う役を散らしてそろえる。ブレイクさせると一度に全部開く。",
               {"locks": 3, "guard_percent": 30, "open_percent": 150, "open_turns": 2}),
        omen="同じ鍵では、開かない扉だ。",
        actions=[("attack", 14, 1, "錠前打ち"), ("multi_attack", 7, 2, "金貨の雨"), ("charge", 0, 1, ""), ("attack", 32, 1, "金庫落とし"), ("guard", 16, 1, "扉を閉ざす")]),
    "scale_inquisitor": dict(
        name="天秤の審問官", tier="boss", home=2, hp=1150, gold=(80, 100), tint=(1, .95, .75), scale=1.4, glow=(1, .9, .4, .8),
        desc="第 2 幕の主。攻めと守りの釣り合いを量る裁き手。", weak=["bolt"], brk=58, start_random=False,
        trait=("scales", "裁きの天秤", "攻撃の役で攻めへ、盾・ハート・宝石で守りへ、天秤が 1 つ傾く（最大 4）。傾き 1 つにつき攻撃力 +12%。", "ターンの終わりに天秤を水平へ戻すと、次のターンの被ダメージが 150% になる。ブレイクでも水平に戻る。",
               {"per_tilt": 12, "max_tilt": 4, "bare_percent": 150}),
        omen="攻めた数だけ、守ってみせろ。",
        actions=[("attack", 20, 1, "量りの刃"), ("multi_attack", 8, 3, "罰の鎖"), ("guard", 24, 1, "天秤の盾"), ("charge", 0, 1, ""), ("attack", 46, 1, "審判")]),
    "moth_masked_lord": dict(
        name="蛾の仮面の主", tier="boss", home=3, hp=2500, gold=(0, 0), tint=(.72, .60, .95), scale=1.6, glow=(.8, .6, 1, .9),
        desc="第 3 幕の主。痛みを覚え、仮面を替える賭場の主。", weak=["skull"], brk=64, start_random=False,
        trait=("masks", "移ろう仮面", "ターンの終わりに、いちばんダメージを受けた役の仮面をかぶる。その役から受けるダメージは −50%。", "仮面を見て、次は別の役で攻める。ブレイクすると仮面が外れる。", {"mask_percent": 50}),
        omen="同じ手は、二度と通らない。",
        actions=[("attack", 34, 1, "燐の爪"), ("multi_attack", 13, 3, "鱗粉の嵐"), ("poison", 4, 1, "夜の毒"), ("guard", 40, 1, "翅の帳"), ("charge", 0, 1, ""), ("attack", 82, 1, "終の大勝負")]),
}

# 専用の 3D モデルがある敵。色は付けず、モデルの色のまま見せる
OWN_MODEL = {"mosslim", "gear_rat", "float_eye", "moss_crab", "lamp_wisp", "scrap_golem", "clock_bird", "mimic", "fate_warden", "odds_eater", "time_executor", "mol", "ordia"}
# ほかの敵のモデルを借りる敵 → (モデル, 体に重ねる色)
BORROWED = {"golden_rat": ("gear_rat", (1.0, .84, .40)), "vault_keeper": ("fate_warden", (1.0, .88, .58)), "luck_wisp": ("lamp_wisp", (.82, 1.0, .80)),
            "vault_colossus": ("scrap_golem", (1.0, .86, .50)), "scale_inquisitor": ("fate_warden", (1.0, .95, .80)), "moth_masked_lord": ("time_executor", (.86, .74, 1.0))}

# レア敵（乱入）。ROSTER と同じ書き方。home = 数値の基準の幕
RARES = {
    "golden_rat": dict(
        name="黄金のギアラット", tier="normal", home=1, hp=80, gold=(70, 95), tint=(1.0, .80, .30), scale=.72, glow=(1, .8, .25, .9),
        desc="歯車まで金でできた獣。すきを見て逃げ出す。", weak=["sword"], brk=22, start_random=False, rare=True, flee=3,
        trait=("runaway", "逃げ足", "3 ターン行動すると逃げ出す。逃げられると報酬は無い。", "攻撃を集めて一気に倒す。ブレイクしたターンは逃げる準備も止まる。", {}),
        actions=[("attack", 7, 1, "金の前歯"), ("guard", 12, 1, "丸まる"), ("attack", 9, 1, "金の前歯")]),
    "vault_keeper": dict(
        name="宝物庫の番人", tier="normal", home=1, hp=150, gold=(35, 50), tint=(.92, .76, .42), scale=1.15, glow=(1, .75, .3, .7),
        desc="宝物庫の扉を背負った石像。強いが、守っている物も良い。", weak=["bar", "skull"], brk=32, start_random=False, rare=True, spoils={"relic_choice": 1},
        trait=("", "守りの誓い", "2 回守りを固めたあと、重い一撃を放つ。", "重い一撃の前に盾を集めるか、ブレイクで止める。", {}),
        actions=[("attack", 11, 1, "錠前打ち"), ("guard", 16, 1, "扉を閉ざす"), ("charge", 0, 1, ""), ("attack", 26, 1, "大扉落とし")]),
    "luck_wisp": dict(
        name="幸運を運ぶ精霊", tier="normal", home=1, hp=95, gold=(20, 30), tint=(.75, 1, .82), scale=.68, glow=(.6, 1, .7, 1),
        desc="攻撃してこない小さな精霊。触れられた者に運を分ける。", weak=["heart", "gem"], brk=18, start_random=False, rare=True, flee=3, spoils={"relic": 1, "heal": 40},
        trait=("runaway", "気まぐれ", "攻撃はしてこないが、3 ターンで飛び去る。", "守りはいらない。すべてを攻撃に回す。", {}),
        actions=[("guard", 14, 1, "ひらひら"), ("guard", 10, 1, "ひらひら")]),
    "rogue_engine": dict(
        name="暴走した運命機関", tier="normal", home=2, hp=430, gold=(45, 60), tint=(.60, .52, .66), scale=1.2, glow=(1, .35, .75, .9),
        desc="止まり方を忘れた古代の機関。回るほど自分も壊れていく。", weak=["bolt"], brk=40, start_random=False, rare=True, spoils={"equipment": 3}, mutations=["rampage"],
        trait=("accel", "暴走回転", "行動するたびに攻撃の回数が 1 増える（最大 4 回）。攻撃するたびに自分も傷つく。", "ブレイクで回転が落ちる。守って自滅を待つこともできる。", {"max_hits": 4}),
        actions=[("multi_attack", 9, 1, "回転刃")]),
}
# 敵 → (出る幕, 重み, HP %, 攻撃 %)
RARE_ENTRIES = {"golden_rat": ([1, 2, 3], 40, 100, 100), "vault_keeper": ([1, 2, 3], 20, 100, 90), "luck_wisp": ([1, 2, 3], 25, 100, 100), "rogue_engine": ([2, 3], 15, 100, 90)}

# 敵 → (落とす素材, 確率 %, 図鑑の読み物)。素材の名前は gen_equipment.py の MATERIALS
CODEX = {
    "mosslim": ("moss_core", 32, "運命機関が止まってから、石畳の露に命が宿った。力を蓄える癖は、かつて水車を回していた頃の名残だという。"),
    "gear_rat": ("worn_gear", 32, "壊れた歯車を集めて巣を作る。背中の歯車が熱を持つほど、噛みつく速さが増していく。"),
    "float_eye": ("watch_lens", 32, "賭けの不正を見張っていた監視機関の目。見張る相手がいなくなっても、回るものから目を離せない。"),
    "moss_crab": ("ancient_shell", 32, "遺跡の壁をそのまま背負って歩く。殻の内側には、昔の壁画がまだ残っている。"),
    "lamp_wisp": ("wisp_ember", 32, "消し忘れられた灯に住みついた精霊。仲間の灯が弱ると、自分の火を分けに行く。"),
    "scrap_golem": ("scrap_plate", 42, "捨てられた機械が寄り集まって立ち上がったもの。溜めた力の逃がし方を、いまも知らない。"),
    "clock_bird": ("time_crystal", 42, "時計塔の針に止まり、時をついばんで生きる。腹の結晶には、誰かの失くした一刻が詰まっている。"),
    "mimic": ("mimic_fang", 42, "壊れた筐体のふりをして客を待つ。何千回も見てきた当たりの動きを、すっかり覚えてしまった。"),
    "fate_warden": ("fate_shield_shard", 100, "運命機関の門を守る騎士像。盾に刻まれた誓いが消えない限り、退くことを許されていない。"),
    "odds_eater": ("odds_marrow", 100, "当たりの匂いに集まる四足の獣。喰らった運は消化できず、結晶になって背から生えてくる。"),
    "time_executor": ("thunder_core", 100, "刻限を破った者を裁くために作られた。裁く相手がいなくなり、すべての者を遅刻とみなしている。"),
    "mol": ("gluttony_core", 100, "運命機関のひとつを丸ごと飲みこんだ捕食者。腹の中で機関はまだ回り、飢えだけを生み続けている。"),
    "ordia": ("broken_fate_core", 100, "三つの核で世界の偶然を量っていた守護者。核のひとつが欠けた日から、量りはずっと傾いたまま。"),
    "dusk_warden": ("blood_crystal", 100, "宵の刻だけ目を覚ます回廊の主。杖の音が三つ続いたら、次の一撃に備えよと言い伝えられている。"),
    "vault_colossus": ("blood_crystal", 100, "賭場の売り上げを守るために作られた金庫。守る金が無くなった今も、三つの錠だけは律儀に掛け直す。"),
    "scale_inquisitor": ("thunder_core", 100, "攻めた分だけ守れ、守った分だけ攻めよ。釣り合わない者を裁き続けて、自分の天秤だけが傾いた。"),
    "moth_masked_lord": ("broken_fate_core", 100, "仮面の下に顔は無い。負けた客の手口をひとつ覚えるたび、新しい仮面が一枚増えていく。"),
    "golden_rat": ("moth_dust", 100, "金庫の歯車をかじり続けたギアラットの成れの果て。捕まえた者は一晩で大金持ちになるという。"),
    "vault_keeper": ("moth_dust", 100, "鍵をなくした宝物庫が、自分で歩いて鍵を探している。中身はまだ、誰も見たことがない。"),
    "luck_wisp": ("moth_dust", 100, "大当たりの瞬間にだけ生まれる精霊。長くは留まれず、触れた者に残りの運を渡して消える。"),
    "rogue_engine": ("thunder_core", 100, "制御を失った小さな運命機関。止めてくれる者を探して、回り続けながら彷徨っている。"),
}

# 変異: id, 前に付く言葉, 名前, 説明, 対策, {数値}, 重み, 出始める幕, 必要な敵の数, いっしょに付かない変異, オーラの色, 印
MUTATIONS = [
    ("frenzy", "狂暴な", "狂暴", "HP が 50% 以下になると、攻撃力が 40% 上がる。", "半分まで削ったら、一気に倒しきる。", {"hp": 50, "attack": 40}, 14, 1, 1, ["rampage"], (1, .25, .18), "sword"),
    ("iron", "鉄壁の", "鉄壁", "最大 HP の 25% のバリアを張って現れる。バリアはターンをまたいで残る。", "ブレイクするとバリアがはがれる。", {"barrier": 25}, 14, 1, 1, ["regen"], (.55, .75, 1), "shield"),
    ("regen", "再生する", "再生", "ターンの終わりに、最大 HP の 6% を回復する。", "ブレイクしている間は回復しない。攻撃を集めて倒す。", {"heal": 6}, 12, 1, 1, ["iron"], (.40, 1, .45), "heart"),
    ("resonance", "共鳴する", "共鳴", "仲間が倒れるたびに、攻撃力が 35% 上がる。", "先に倒すか、最後に残さないようにまとめて削る。", {"attack": 35}, 14, 1, 2, [], (.75, .50, 1), "gem"),
    ("golden", "黄金の", "黄金", "ゴールドが 3 倍。ただし 4 ターン行動すると逃げる。", "ほかの敵より先に狙う。ブレイクしたターンは逃げる準備も止まる。", {"gold": 200, "turns": 4}, 8, 1, 1, [], (1, .82, .25), "seven"),
    ("rampage", "暴走した", "暴走", "攻撃力が 30% 高い。攻撃するたびに、最大 HP の 6% ぶん自分も傷つく。", "守りを固めれば、自分から弱っていく。", {"attack": 30, "recoil": 6}, 12, 2, 1, ["frenzy"], (1, .45, .75), "skull"),
    ("charged", "帯電した", "帯電", "3 ターンごとに、雷の追加攻撃を放つ（攻撃の 60%）。", "予告に「雷」が出たターンは、ブロックを多めに積む。", {"every": 3, "power": 60}, 12, 2, 1, [], (.45, .85, 1), "bolt"),
    ("giant", "巨大な", "巨大化", "HP が 40% 多く、体も大きい。", "長い戦いになる。弱点の役とブレイクを活かす。", {"hp": 40, "size": 28}, 14, 1, 1, [], (.90, .85, .70), "bar"),
]

# 敵の並び, 幕, 区分, 重み, 難しさの目安, この幕で何回戦ってから, HP %, 攻撃 %
ENCOUNTERS = [
    (["mosslim"], [1], "normal", 10, 10, 0, 112, 100),
    (["gear_rat"], [1], "normal", 10, 10, 0, 112, 100),
    (["moss_crab"], [1], "normal", 10, 10, 0, 112, 100),
    (["float_eye"], [1], "normal", 10, 11, 1, 112, 100),
    (["gear_rat", "gear_rat"], [1, 2], "normal", 8, 14, 2, 69, 80),
    (["moss_crab", "lamp_wisp"], [1, 2], "normal", 8, 14, 2, 80, 85),
    (["scrap_golem"], [2, 3], "normal", 10, 12, 0, 112, 100),
    (["clock_bird"], [2, 3], "normal", 10, 12, 0, 112, 100),
    (["mimic"], [2, 3], "normal", 8, 12, 0, 112, 100),
    (["mosslim", "float_eye"], [2], "normal", 8, 14, 1, 69, 75),
    (["scrap_golem", "float_eye"], [2, 3], "normal", 8, 16, 2, 69, 75),
    (["gear_rat", "gear_rat", "lamp_wisp"], [3], "normal", 8, 17, 1, 53, 65),
    (["clock_bird", "moss_crab"], [3], "normal", 8, 16, 1, 67, 70),
    (["fate_warden"], [1], "elite", 10, 20, 0, 125, 112),
    (["fate_warden", "lamp_wisp"], [2], "elite", 8, 24, 0, 100, 95),
    (["odds_eater"], [2, 3], "elite", 10, 22, 0, 125, 112),
    (["time_executor"], [3], "elite", 10, 24, 0, 125, 112),
    (["dusk_warden"], [1], "boss", 10, 40, 0, 140, 110),
    (["vault_colossus"], [1], "boss", 10, 40, 0, 140, 110),
    (["mol"], [2], "boss", 10, 45, 0, 165, 125),
    (["scale_inquisitor"], [2], "boss", 10, 45, 0, 165, 125),
    (["ordia"], [3], "boss", 10, 50, 0, 195, 135),
    (["moth_masked_lord"], [3], "boss", 10, 50, 0, 195, 135),
]
# 幕ごとの強さ（%）。home の幕の値を 100 としたときの比に直して掛ける。
# 注意: 初出の幕で出る敵（モルやオルディアなど）には効かない。ボスと編成の強さは、上の編成の表の最後の 2 列（HP%・攻撃%）で変える。
ACT_HP = [112, 330, 830]
ACT_ATTACK = [105, 197, 340]


def color(c):
    return "Color(%s)" % ", ".join("%g" % v for v in (list(c) + ([1] if len(c) == 3 else [])))


def names(v):
    return "Array[StringName]([%s])" % ", ".join('&"%s"' % x for x in v)


def action_block(sid, a):
    """行動 1 つの sub_resource。"""
    kind, value, hits, label = a[:4]
    lines = ['[sub_resource type="Resource" id="%s"]' % sid, 'script = ExtResource("2")', 'kind = &"%s"' % kind, "value = %d" % value, "hits = %d" % hits]
    if label:
        lines.append('label = "%s"' % label)
    for k, v in (a[4] if len(a) > 4 else {}).items():
        lines.append("%s = %s" % (k, '&"%s"' % v if isinstance(v, str) else v))
    return lines + [""]


def write_roster(out_dir):
    for eid, e in list(ROSTER.items()) + list(RARES.items()):
        lines = ['[gd_resource type="Resource" script_class="EnemyData" format=3]', "",
                 '[ext_resource type="Script" path="res://src/data/run/enemy_data.gd" id="1"]',
                 '[ext_resource type="Script" path="res://src/data/run/enemy_action_data.gd" id="2"]', ""]
        lists = {}
        for field, prefix in (("actions", "a"), ("phase_actions", "p")):
            acts = e.get(field, [])
            for i, a in enumerate(acts):
                lines += action_block(prefix + str(i), a)
            lists[field] = 'Array[ExtResource("2")]([%s])' % ", ".join('SubResource("%s%d")' % (prefix, i) for i in range(len(acts)))
        tid, tname, ttext, counter, params = e["trait"]
        lines += ["[resource]", 'script = ExtResource("1")', 'id = &"%s"' % eid, 'display_name = "%s"' % e["name"], 'tier = &"%s"' % e["tier"],
                  "acts = PackedInt32Array(%d)" % e["home"], "max_hp = %d" % e["hp"], "actions = " + lists["actions"],
                  "phase_actions = " + lists["phase_actions"], "phase_hp_percent = %d" % e.get("phase_hp", 0),
                  "start_random = %s" % str(e["start_random"]).lower(), "gold_min = %d" % e["gold"][0], "gold_max = %d" % e["gold"][1],
                  'pattern = &"%s"' % e.get("pattern", "rotation"), "weak_roles = " + names(e["weak"]), "break_max = %d" % e["brk"],
                  'trait_id = &"%s"' % tid, "trait_params = {%s}" % ", ".join('&"%s": %d' % kv for kv in params.items()),
                  'trait_name = "%s"' % tname, 'trait_text = "%s"' % ttext, 'counter_text = "%s"' % counter,
                  "parts = Array[Dictionary]([%s])" % ", ".join('{"id": &"%s", "name": "%s", "hp_percent": %d, "weak": &"%s"}' % p for p in e.get("parts", [])),
                  *(['model = &"%s"' % BORROWED.get(eid, (eid,))[0]] if eid in OWN_MODEL or eid in BORROWED else []),
                  "tint = %s" % color((1, 1, 1) if eid in OWN_MODEL else BORROWED[eid][1] if eid in BORROWED else e["tint"]), "scale = %g" % e["scale"], "glow = %s" % color(e["glow"]), 'description = "%s"' % e["desc"]] + codex_fields(eid) + [
                  "rare = %s" % str(e.get("rare", False)).lower(), "flee_turns = %d" % e.get("flee", 0), "mutations = " + names(e.get("mutations", [])),
                  *(['omen = "%s"' % e["omen"]] if "omen" in e else []),
                  "spoils = {%s}" % ", ".join('&"%s": %d' % kv for kv in e.get("spoils", {}).items()), ""]
        with open(os.path.join(out_dir, eid + ".tres"), "w", encoding="utf-8") as f:
            f.write("\n".join(lines))


def codex_fields(eid):
    if eid not in CODEX:
        return []
    mat, pct, lore = CODEX[eid]
    return ['material = &"%s"' % mat, "material_percent = %d" % pct, 'lore = "%s"' % lore]


def write_mutations():
    lines = ['[gd_resource type="Resource" script_class="MutationTable" format=3]', "",
             '[ext_resource type="Script" path="res://src/data/run/mutation_table.gd" id="1"]',
             '[ext_resource type="Script" path="res://src/data/run/mutation_data.gd" id="2"]', ""]
    for i, (mid, prefix, name, text, counter, params, weight, act, enemies, exc, aura, icon) in enumerate(MUTATIONS):
        lines += ['[sub_resource type="Resource" id="m%d"]' % i, 'script = ExtResource("2")', 'id = &"%s"' % mid, 'prefix = "%s"' % prefix,
                  'display_name = "%s"' % name, 'text = "%s"' % text, 'counter_text = "%s"' % counter,
                  "params = {%s}" % ", ".join('&"%s": %d' % kv for kv in params.items()), "weight = %d" % weight, "min_act = %d" % act,
                  "min_enemies = %d" % enemies, "excludes = " + names(exc), "aura = " + color(aura), 'icon = &"%s"' % icon, ""]
    lines += ["[resource]", 'script = ExtResource("1")',
              'entries = Array[ExtResource("2")]([%s])' % ", ".join('SubResource("m%d")' % i for i in range(len(MUTATIONS))), ""]
    with open(os.path.join(ROOT, "data", "mutations.tres"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


def write_rares():
    rows = ['&"%s": {"acts": %s, "weight": %d, "hp": %d, "attack": %d, "home": %d}' % (k, a, w, h, t, RARES[k]["home"]) for k, (a, w, h, t) in RARE_ENTRIES.items()]
    with open(os.path.join(ROOT, "data", "rare_encounters.tres"), "w", encoding="utf-8") as f:
        f.write("\n".join(['[gd_resource type="Resource" script_class="RareTable" format=3]', "",
                           '[ext_resource type="Script" path="res://src/data/run/rare_table.gd" id="1"]', "", "[resource]", 'script = ExtResource("1")',
                           "entries = {%s}" % ", ".join(rows), ""]))


def write_encounters():
    lines = ['[gd_resource type="Resource" script_class="EncounterTable" format=3]', "",
             '[ext_resource type="Script" path="res://src/data/run/encounter_table.gd" id="1"]',
             '[ext_resource type="Script" path="res://src/data/run/encounter_data.gd" id="2"]', ""]
    for i, (ids, acts, tier, weight, cost, after, hp, atk) in enumerate(ENCOUNTERS):
        lines += ['[sub_resource type="Resource" id="e%d"]' % i, 'script = ExtResource("2")', "enemy_ids = " + names(ids),
                  "acts = PackedInt32Array(%s)" % ", ".join(map(str, acts)), 'tier = &"%s"' % tier, "weight = %d" % weight, "cost = %d" % cost,
                  "min_battles = %d" % after, "hp_percent = %d" % hp, "attack_percent = %d" % atk, ""]
    lines += ["[resource]", 'script = ExtResource("1")',
              'entries = Array[ExtResource("2")]([%s])' % ", ".join('SubResource("e%d")' % i for i in range(len(ENCOUNTERS))),
              "hp_by_act = PackedInt32Array(%s)" % ", ".join(map(str, ACT_HP)), "attack_by_act = PackedInt32Array(%s)" % ", ".join(map(str, ACT_ATTACK)),
              "home_act = {%s}" % ", ".join('&"%s": %d' % (k, v["home"]) for k, v in list(ROSTER.items()) + list(RARES.items())), ""]
    with open(os.path.join(ROOT, "data", "encounters.tres"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


def main():
    out_dir = os.path.join(ROOT, "data", "enemies")
    os.makedirs(out_dir, exist_ok=True)
    for (eid, name, tier, acts, hp, rnd, gold, tint, scale, glow, desc, actions) in ENEMIES:
        lines = ['[gd_resource type="Resource" script_class="EnemyData" load_steps=%d format=3]' % (len(actions) + 3), "",
                 '[ext_resource type="Script" path="res://src/data/run/enemy_data.gd" id="1"]',
                 '[ext_resource type="Script" path="res://src/data/run/enemy_action_data.gd" id="2"]', ""]
        hp_pct, dmg_pct = SCALE[(acts[0], tier)]
        hp = hp * hp_pct // 100
        for i, (kind, value, hits, label) in enumerate(actions):
            if kind in ("attack", "multi_attack"):
                value = max(1, value * dmg_pct // 100)
            lines += ['[sub_resource type="Resource" id="a%d"]' % i, 'script = ExtResource("2")',
                      'kind = &"%s"' % kind, "value = %d" % value, "hits = %d" % hits]
            if label:
                lines.append('label = "%s"' % label)
            lines.append("")
        lines += ["[resource]", 'script = ExtResource("1")', 'id = &"%s"' % eid, 'display_name = "%s"' % name,
                  'tier = &"%s"' % tier, "acts = PackedInt32Array(%s)" % ", ".join(map(str, acts)),
                  "max_hp = %d" % hp,
                  'actions = Array[ExtResource("2")]([%s])' % ", ".join('SubResource("a%d")' % i for i in range(len(actions))),
                  "start_random = %s" % ("true" if rnd else "false"),
                  "gold_min = %d" % gold[0], "gold_max = %d" % gold[1],
                  "tint = %s" % color(tint), "scale = %g" % scale, "glow = %s" % color(glow),
                  'description = "%s"' % desc] + codex_fields(eid) + [""]
        with open(os.path.join(out_dir, eid + ".tres"), "w", encoding="utf-8") as f:
            f.write("\n".join(lines))
    write_roster(out_dir)
    write_encounters()
    write_mutations()
    write_rares()
    print("%d 体と編成 %d 組を書き出した" % (len(ENEMIES) + len(ROSTER) + len(RARES), len(ENCOUNTERS)))


if __name__ == "__main__":
    main()
