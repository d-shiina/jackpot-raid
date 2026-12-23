# キャラクターの吹き出し（D-084）

主人公・協力の仲間・敵が、画面で起きたことに漫画の吹き出しで反応する。見せ方だけで、結果・抽選・通信には関わらない。

## 場面

**文字も記号も出さず、仮面の表情だけで伝える**（人間の指示、2026-12-24。「文字無しでアイコンだけで、何か言いたげな、みたいなのが面白い」）。
顔は古代の仮面で、リールの絵柄と同じ 1 色の判子風（`tools/art/build_reaction_icons.py` → `assets/art/reactions/`、出すのは `ReactionFace`）。吹き出しの紙はリールの帯と同じ。
場面・形・長さ・優先は `tools/data/gen_reactions.py` の表で直し、`data/reactions.tres` を作り直す。

| 場面 | いつ | 仮面 |
| --- | --- | --- |
| `aim` | 「狙え！」 | fight きりっ |
| `omen_weak` / `omen_strong` | 予告（弱・強） | glance 横目で気にする / gasp 息をのむ |
| `confirm` / `jackpot` | ボーナス確定の告知 / 大当たり | star 目が星 |
| `reach` | 大当たりの絵柄が 2 本並んだ | gasp |
| `blunder` | **プレイヤーのやらかし。** リーチか「狙え！」で 1 本でも MISS、または 2 本以上 MISS で何も揃わなかった | flat 黙ってじっと見る → 0.8 秒で aside 目をそらす |
| `near_miss` | 目押しは外していないのに、リーチが外れた | sad 涙 |
| `perfect` / `big` | 3 本とも PERFECT / 大きい当たり | smile にっこり / joy 大笑い |
| `miss` | 3 回続けてハズレ | aside |
| `danger` | HP 30% 以下で筐体の画面へ戻った | worry 冷や汗 |
| `power` | 筐体の力を受け取った（長い版だけ） | fight |
| `guard` / `hurt` | 防ぎきった / 大きく受けた | smile / pain 痛い |
| `ally_down` / `rescued` | 仲間が倒れた / 救われた | shock 驚く / joy |
| `victory` | 勝った | joy |
| `boss` / `rare` | ボスの登場 / レア敵の乱入 | worry / shock |
| `foe_shock` | 大当たりのときの敵 | shock |

## 決まり

- **画面に見せた出来事にだけ反応する。** 内部の成立やまだ見せていない結果では `say()` を呼ばない。
- 出たあとは動かさない（目押しの邪魔をしない）。顔が途中で変わるのは、全リールが止まったあとの `blunder` だけ。
- 1 人に 1 つ。出ているものより優先の低い場面は出さない。レバーを引くと、前の回転のものは 0.1 秒で消える。
- 早送りの間・倒れている人・構図に頭が映っていない人は出さない。
- 設定「キャラの吹き出し」（`FxSettings.reactions`）で切れる。

## 場所

- 戦場: 頭のそば。画面の端と、ほかの人の顔と吹き出しを避けて向きを選ぶ（`_pick_side`）。
- 筐体の画面: リールの左、「このターンの役」と必殺技の札の間（`slot_rect`）。1 人のときの RUSH では、左に出る RUSH の札も避ける。
- 敵が何体もいて主人公が映らない構図では、顔の丸を付けて左に出す。

## 部品

`ReactionBubbles`（いつ・だれが・どこに）、`ReactionBubble`（形と仮面を描く）、`ReactionTable`・`ReactionCue`（データ）。
呼ぶのは `main_3d.gd`（回転の合図）、`BattlePresenter`・`PartyStage`（戦場）。確認は `tests/reaction_look.tscn`。
