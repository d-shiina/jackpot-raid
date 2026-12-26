#!/usr/bin/env python3
"""出来事（data/events/*.tres）を表から生成する。文と数値はこの表で直す。
使い方: python3 tools/data/gen_events.py

選択肢 = opt(名前, 説明, 効果, cost=必要なゴールド, chance=成功率 %, fail=外れたときの効果)
効果のキーは src/data/run/event_data.gd の冒頭。next は続きの場面（page=True の出来事）へ進む。
"""
import json
import pathlib

OUT = pathlib.Path(__file__).resolve().parents[2] / "data" / "events"


def opt(label, description, effects, cost=0, chance=None, fail=None):
    o = {"label": label, "description": description}
    if chance is not None:
        o["chance"] = chance
    if cost:
        o["cost_gold"] = cost
        effects = {"gold": effects.get("gold", 0) - cost, **{k: v for k, v in effects.items() if k != "gold"}}
        if fail is not None:
            fail = {"gold": fail.get("gold", 0) - cost, **{k: v for k, v in fail.items() if k != "gold"}}
    o["effects"] = effects
    if fail is not None:
        o["fail"] = fail
    return o


# id: (題, 文, 幕（空はどの幕でも）, 選択肢)
EVENTS = {
    "cursed_chest": ("呪われた宝箱", "鎖の巻かれた宝箱。開ければ呪いを受けそうだ。", (2, 3), [
        opt("開ける", "珍しいレリックを得る。HP −15。", {"relic": "rare", "hp": -15, "text": "鎖が解け、黒い光が身体を貫いた。"}),
        opt("放っておく", "何もしない。", {"text": "宝箱は静かなままだった。"})]),
    "dealer_offer": ("胴元の誘い", "仮面の胴元が手招きする。「筐体の設定、少しいじってやろうか」", (2, 3), [
        opt("頼む", "90 ゴールドで設定 +1。", {"setting": 1, "text": "胴元が筐体の裏で何かを回した。"}, cost=90),
        opt("断る", "何もしない。", {"text": "胴元は笑って闇に消えた。"})]),
    "dice_altar": ("賽の祭壇", "苔むした祭壇に、黒い賽が一つ置かれている。振れば何かが起きそうだ。", (), [
        opt("賽を振る", "半々で 60 ゴールドか、HP −10。", {"gold": 60, "text": "6 の目。祭壇の下から金貨がこぼれた。"},
            chance=50, fail={"hp": -10, "text": "1 の目。賽が弾けて手を焼いた。"}),
        opt("立ち去る", "何もしない。", {"text": "賽には触れずに先へ進んだ。"})]),
    "enchanter": ("刻印師", "旅の刻印師が、リールに力を刻んでやると言う。", (), [
        opt("刻んでもらう", "60 ゴールドでエンチャントを 1 つ。", {"reel_op": "enchant", "text": "コマに淡い光の紋が浮かんだ。"}, cost=60),
        opt("断る", "何もしない。", {"text": "刻印師は次の旅人を待つことにした。"})]),
    "gear_spring": ("歯車の泉", "泉の底で無数の歯車が回っている。手を入れれば、リールの何かを変えられそうだ。", (), [
        opt("コマを捨てる", "コマを 1 つ削る。", {"reel_op": "remove", "text": "泉が不要なコマを飲み込んだ。"}),
        opt("特殊な絵柄を拾う", "特殊な絵柄を、3 本のリールに 1 つずつ足す。", {"reel_op": "add_special", "text": "歯車の間から、見慣れない絵柄が浮かんできた。"})]),
    "moth_whisper": ("蛾の囁き", "白い蛾が耳元で囁く。「命を少し、分けておくれ。代わりに良いものを」", (), [
        opt("差し出す", "最大 HP −6。レリックを 1 つ得る。", {"max_hp": -6, "relic": "random", "text": "蛾は満足そうに羽ばたき、何かを置いていった。"}),
        opt("追い払う", "何もしない。", {"text": "蛾は雲の向こうへ消えた。"})]),
    "ruined_shrine": ("崩れた祠", "崩れかけた小さな祠。供え物がまだ残っている。", (), [
        opt("祈る", "最大 HP の 25% を回復。", {"heal_percent": 25, "text": "温かい風が傷を撫でた。"}),
        opt("供え物を漁る", "45 ゴールド、HP −6。", {"gold": 45, "hp": -6, "text": "祠の石が崩れ、指を挟んだ。"})]),
    "wandering_smith": ("迷い込んだ鍛冶師", "雲海を渡ってきた鍛冶師が、炉を広げている。「40 で一つ鍛えてやろう」", (), [
        opt("鍛えてもらう", "40 ゴールドで、同じ絵柄を 3 本のリールで 1 つずつ強化する。", {"reel_op": "upgrade", "text": "鍛冶師は黙って槌を振るった。"}, cost=40),
        opt("断る", "何もしない。", {"text": "鍛冶師は肩をすくめた。"})]),

    # ---- 2026-12-24 に足した 12 種（D-086）
    "double_up": ("倍がけの台", "誰もいない遊技台が、ひとりでに灯った。「賭ければ倍。降りるのも自由」と盤面に浮かぶ。", (), [
        opt("30 ゴールドを賭ける", "60% で 60 ゴールドになり、さらに倍を狙える。外れると没収。", {"next": "double_up_2"},
            cost=30, chance=60, fail={"text": "灯が消えた。賭け金は台の奥へ落ちていった。"}),
        opt("賭けない", "何もしない。", {"text": "台は静かに灯を落とした。"})]),
    "double_up_2": ("倍がけの台　― 60 ゴールド", "当たりの音が響き、金貨が積み上がる。盤面がまた瞬いた。「降りるか、倍か」", None, [
        opt("受け取って降りる", "60 ゴールドを得る。", {"gold": 60, "text": "金貨を袋に詰めて、台を離れた。"}),
        opt("もう一度、倍", "半々で 120 ゴールドになるか、すべて失う。", {"next": "double_up_3"},
            chance=50, fail={"text": "外れ。積み上がった金貨が、音もなく消えた。"})]),
    "double_up_3": ("倍がけの台　― 120 ゴールド", "台が震えるほどの光。金貨の山に手が届く。盤面の文字が笑っている。「最後の一度は、どうする」", None, [
        opt("受け取って降りる", "120 ゴールドを得る。", {"gold": 120, "text": "重たい袋を担いで、台を離れた。"}),
        opt("最後の、倍", "半々で 240 ゴールドになるか、すべて失う。",
            {"gold": 240, "text": "大当たり。台は金貨を吐き尽くして、二度と灯らなかった。"},
            chance=50, fail={"text": "外れ。灯が消え、暗がりだけが残った。"})]),
    "iron_coffin": ("機械仕掛けの棺", "歯車で閉ざされた棺。隙間から、装備らしい輝きが見える。", (), [
        opt("こじ開ける", "レリックを 1 つ得る。HP −14。", {"relic": "random", "hp": -14, "text": "跳ねた歯車が腕をかすめたが、蓋は開いた。"}),
        opt("油を差して外す", "80 ゴールドで、レリックを 1 つ得る。", {"relic": "random", "text": "歯車がなめらかに回り、蓋がひとりでに開いた。"}, cost=80),
        opt("眠らせておく", "何もしない。", {"text": "棺の歯車は、また時を刻みはじめた。"})]),
    "moon_well": ("月影の井戸", "昼なのに、水面には月が映っている。底で金貨が光った。", (), [
        opt("水を飲む", "最大 HP +4。", {"max_hp": 4, "text": "冷たい光が、身体の芯まで染みていった。"}),
        opt("金貨をさらう", "50 ゴールドを得る。", {"gold": 50, "text": "すくい上げると、水面の月は消えていた。"})]),
    "broken_cabinet": ("壊れた筐体", "先に来た誰かの筐体が、蔦に埋もれて倒れている。使える部品がありそうだ。", (), [
        opt("部品を移す", "コマを 1 つ、強化ごと複製する。HP −5。", {"rare_op": "duplicate", "hp": -5, "text": "錆びた縁で手を切ったが、部品はぴたりとはまった。"}),
        opt("刻印を写し取る", "エンチャントを 1 つ刻む。HP −8。", {"reel_op": "enchant", "hp": -8, "text": "紋が指先を焼きながら、こちらのリールへ移ってきた。"}),
        opt("金貨の受け皿を開ける", "35 ゴールドを得る。", {"gold": 35, "text": "持ち主のいない金貨が、からからと鳴った。"})]),
    "blood_contract": ("血判の契約書", "宙に浮いた羊皮紙。末尾に、こちらの名がもう書かれている。", (2, 3), [
        opt("血で判を押す", "設定 +1。HP −14。", {"setting": 1, "hp": -14, "text": "筐体の奥で、錠の外れる音がした。"}),
        opt("名を売る", "130 ゴールドを得る。最大 HP −7。", {"gold": 130, "max_hp": -7, "text": "羊皮紙が燃え、灰の中に金貨が残った。"}),
        opt("破り捨てる", "何もしない。", {"text": "紙片は、文句を言いながら飛び去った。"})]),
    "three_cards": ("伏せられた三枚", "占い師が三枚の札を表にして見せる。「太陽、星、塔。好きなものをお取り」", (), [
        opt("太陽を取る", "最大 HP の 30% を回復。", {"heal_percent": 30, "text": "札が温かな光になって、胸に溶けた。"}),
        opt("星を取る", "コマを 1 つ、別の絵柄に替える。", {"reel_op": "exchange", "text": "札の星が、リールの上へ落ちてきた。"}),
        opt("塔を取る", "レリックを 1 つ得る。HP −14。", {"relic": "random", "hp": -14, "text": "雷が落ちた。焦げた床に、何かが残っている。"})]),
    "symbol_tree": ("図柄のなる樹", "枝に、見覚えのある絵柄が実っている。いくつかは、見たことのない形に熟していた。", (), [
        opt("熟した実をもぐ", "絵柄を 1 種、進化させる。HP −8。", {"reel_op": "evolve", "hp": -8, "text": "棘が手に刺さる。それでも、実は確かに脈打っていた。"}),
        opt("若い実をもぐ", "絵柄を、3 本のリールに 1 つずつ足す。", {"reel_op": "add_symbol", "text": "若い実は、手の中でコマの形になった。"}),
        opt("木陰で休む", "最大 HP の 15% を回復。", {"heal_percent": 15, "text": "葉擦れの音を聞きながら、少し眠った。"})]),
    "lost_traveler": ("倒れた旅人", "壁ぎわに旅人が座りこんでいる。荷物は重そうで、息は浅い。", (), [
        opt("手当てをする", "HP −7。お礼にレリックを 1 つ得る。", {"hp": -7, "relic": "random", "text": "「お守りです。あなたのほうが、似合う」"}),
        opt("食料を分ける", "25 ゴールドを渡す。最大 HP +3。", {"max_hp": 3, "text": "分け合って食べた。立ち上がる足が、軽くなった。"}, cost=25),
        opt("荷物を持ち去る", "70 ゴールドを得る。最大 HP −4。", {"gold": 70, "max_hp": -4, "text": "背中に視線が刺さる。それは、いつまでも消えなかった。"})]),
    "mirror_hall": ("鏡の回廊", "鏡の中のリールは、こちらより一コマ多い。", (), [
        opt("鏡に手を入れる", "コマを 1 つ複製する。HP −10。", {"rare_op": "duplicate", "hp": -10, "text": "鏡の向こうの手が、コマをひとつ握らせてきた。"}),
        opt("鏡を割る", "コマを 1 つ削る。", {"reel_op": "remove", "text": "破片と一緒に、コマがひとつ消えた。"}),
        opt("目を伏せて通る", "何もしない。", {"text": "鏡の中の自分だけが、まだこちらを見ていた。"})]),
    "stopped_clock": ("止まった大時計", "針の止まった大時計。文字盤の裏に、手を入れられる隙間がある。", (), [
        opt("針を戻す", "35 ゴールドで、最大 HP の 40% を回復。", {"heal_percent": 40, "text": "傷が、まだ無かったころへ戻っていく。"}, cost=35),
        opt("針を進める", "絵柄を 1 段強化する。最大 HP −3。", {"reel_op": "upgrade", "max_hp": -3, "text": "少しだけ歳を取った。リールの絵柄は、使い込まれて馴染んでいる。"}),
        opt("止めたままにする", "何もしない。", {"text": "針は、同じ時刻を指し続けている。"})]),
    "sleeping_guard": ("眠る番人", "石の番人が、宝を抱えたまま眠っている。指のあいだに、すき間がある。", (), [
        opt("宝を抜き取る", "55% でレリックを 1 つ得る。気づかれると HP −13。", {"relic": "random", "text": "番人は寝返りを打ち、宝は手の中に残った。"},
            chance=55, fail={"hp": -13, "text": "石の瞼が開いた。払いのけられ、壁まで転がった。"}),
        opt("こぼれた金貨を拾う", "25 ゴールドを得る。", {"gold": 25, "text": "足音を殺して、足元の金貨だけを拾った。"})]),
    "spirit_feast": ("精霊の宴", "灯の精霊たちが、車座になって杯を回している。ひとり分の席が空いていた。", (), [
        opt("席に着く", "最大 HP の 20% を回復、最大 HP +2。", {"max_hp": 2, "heal_percent": 20, "text": "何の味もしない酒なのに、身体が温まった。"}),
        opt("賭け比べに加わる", "20 ゴールドを賭け、半々で 60 ゴールド。", {"gold": 60, "text": "精霊たちが悔しそうに瞬いた。"},
            cost=20, chance=50, fail={"text": "精霊たちが楽しそうに瞬いた。"})]),
}


def main():
    pages = {k for k, v in EVENTS.items() if v[2] is None}
    for eid, (title, text, acts, options) in EVENTS.items():
        for o in options:
            for eff in [o["effects"]] + ([o["fail"]] if "fail" in o else []):
                assert ("text" in eff) != ("next" in eff), (eid, o["label"])
                assert "next" not in eff or eff["next"] in pages, (eid, eff)
        lines = ['[gd_resource type="Resource" script_class="EventData" format=3]', "",
                 '[ext_resource type="Script" path="res://src/data/run/event_data.gd" id="1"]', "",
                 "[resource]", 'script = ExtResource("1")', f'id = &"{eid}"',
                 f"title = {json.dumps(title, ensure_ascii=False)}", f"text = {json.dumps(text, ensure_ascii=False)}"]
        if eid in pages:
            lines.append("page = true")
        lines.append(f"acts = PackedInt32Array({', '.join(map(str, acts or ()))})")
        lines.append(f"options = Array[Dictionary]({json.dumps(options, ensure_ascii=False)})")
        (OUT / f"{eid}.tres").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{len(EVENTS) - len(pages)} 種 + 続きの場面 {len(pages)}")


if __name__ == "__main__":
    main()
