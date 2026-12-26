# キャラクター（剣士・魔法使い）

2026-12-23、人間の指示で「見た目だけの違い」をやめ、性能の違う正式なシステムにした（D-056）。
**数値は仮。** 試算は `docs/reports/CHARACTER_REPORT.md`、人間の試遊はこれから。

## 1. 2 人の違い

| | 剣士（少年・運命機関の探索者） | 魔法使い（少女・星読みの魔法使い） |
| --- | --- | --- |
| 初期 HP | 60 | 50 |
| 固有能力 | **連撃**: 同じターンに攻撃役が成立するたび、その回転の攻撃力が 0 → +10% → +20% → +25%。1〜3 回目の成立ごとに魔力 +1 | **魔力共鳴**: 雷か宝石が成立した回転で魔力 +2（1 ターン 4 まで） |
| ALL PERFECT の意味 | 攻撃役の ALL PERFECT で連撃が 2 段進む（倍率が早く上がる） | 雷・宝石の ALL PERFECT で共鳴の魔力がさらに +1（必殺技が早くなる） |
| 縦役・複合役（`RESONANCE.md` 11 章） | 剣の共鳴に 50% の追撃。攻撃役の複合役で連撃がもう 1 段。PERFECT 共鳴で魔力 +1 | 雷の共鳴で魔力共鳴 +1、宝石の共鳴で宝石をもう 1 段。複合役のたび次のメテオ +15%（45% まで） |
| 必殺技 | **天翔斬**（魔力 5）: 威力 10 × 3 回、連撃の段階ごとに 1 回増える。倒したら次の敵へ続く | **メテオ**（魔力 6）: 威力 60、ほかの敵にも 60%。宝石 1 段階ごとに +10%（+60% まで）。ブレイク値が大きい。放ったあと、自分だけに**星の障壁**（ブロック 45）が張られる（倒しきったら張らない） |
| 得意・苦手 | 盾 +10%、雷 −30% | 剣 −30% |
| 初期リール（3 本の合計） | 剣 12・盾 9・雷 6・ハート 6・宝石 3 | 雷 12・宝石 9・盾 9・ハート 6・剣 3 |
| 戦い方 | 攻撃を途切れさせない | 守りながら魔力をため、大技で崩す |

- 剣は共通の配列ですでに 1 リール 4 枚（D-043 の上限）なので、剣士の剣はこれ以上増えない。体験の差は、魔法使いの剣を減らして雷と宝石を増やすことで作っている。
- 全員が全部の装備・レリックを使える。同じ装備の評価が変わるのは、リールの中身・得意と苦手・連撃（剣の多段）・共鳴（雷と宝石）の側から。

## 2. 必殺技の決まり

- 魔力ゲージ（最大 10）を運命解放と分け合う。運命解放（6）か、必殺技かを選ぶ。
- 操作は V・ゲームパッドの L ボタン・画面右の札。レバーを引く前に**予約**し、もう 1 度押すと取り消せる（魔力も戻る）。1 ターンに 1 回。
- 放つのはその戦闘の最後の行動。だから、予約したあとの 3 回転で積んだ連撃と宝石が乗る。
- 同じ戦闘で使うたびに必要量が 3 増える（最大 10）。目押しが上手いだけで毎ターン撃てるのを防ぐため。
- RUSH の回転では固有能力は働かない。運命解放中の回転では共鳴の魔力は増えない。
- 内部抽選・運命解放・ボーナスの報酬・RUSH の昇格は変えていない。

## 3. 選ぶ画面

タイトルの「はじめる」「はじめから」→ `CharacterSelectScreen`（性能）と `CharacterStage3D`（3D と必殺技のプレビュー）→（あれば出発の準備）→ マップ。
← → で選ぶ、↑ ↓ で武器と心得の枠を選び Z / C で替える（7 章）、V で必殺技をもう 1 度見る、Enter で決める、Esc でもどる。選ぶと自動で必殺技を見せる。
オンラインは部屋の画面で選ぶ（職業・HP・能力を表示）。同じキャラクターが何人いてもよい。

## 4. 構成

| 役割 | 場所 |
| --- | --- |
| 性能のデータ | `CharacterKit`・`CharacterAbility`・`UltimateData`（`src/data/`）、値は `tools/data/gen_characters.py` の表 → `data/characters/kits/*.tres` |
| 見た目のデータ | `CharacterData`（`data/characters/*.tres`。武器・攻撃の見せ方・色） |
| 戦闘中の状態 | `CharacterState`（`src/core/character/`）、`SlotGame.set_character / use_ultimate / cancel_ultimate / character_snapshot` |
| 必殺技の計算 | `SpinAction.ultimate` → `BattleResolver` → `Battle.cast_ultimate` |
| 見せ方 | `UltimateStage`（段取り）、`UltimateFx`（魔法陣・隕石・斬撃）、`PartyStage._ultimate`（仲間の短い版）、`UltimateHud`（札） |
| セーブ | `RunState.character_id`。以前のセーブは剣士として読み、リールと HP はセーブの値のまま |
| 通信 | 必殺技は行動の 1 つとして送る。版は `NetSession.PROTOCOL` |

`CharacterKit` なし（`&""`）は以前の共通の性能。自動テストと 1 戦だけのモードで使う。

## 5. キャラクターを増やすには

1. `tools/data/gen_characters.py` の表に 1 人足して実行する（性能・リール・文章）。
2. GLB を `build_character.py` に通し、`data/characters/<id>.tres` を作り、`PlayerCharacter3D.ROSTER` に足す（選ぶ画面と札は自動で増える）。
3. オンラインで使うなら `NetSession._entry` と `LobbyScreen.CHARACTERS` にも足し、`PROTOCOL` を増やす。
4. 新しい種類の能力は `CharacterAbility` に項目を足して `CharacterState` で効かせ、新しい必殺技の見せ方は `UltimateStage.play` と `CharacterStage3D.show_ultimate` に足す。
5. `test_characters`・`test_net_party` を通し、`run_sim.gd` で打ち手ごとに比べる。

## 6. 確認

- `tests/test_characters.gd`: データ・連撃・共鳴・予約と取り消し・威力・セーブの互換・送受信。
- `tests/character_select_look.tscn`: 選ぶ画面の操作と静止画。`tests/ultimate_check.tscn`: 予約 → 取り消し → 発動、画面と計算の一致。
- `tests/attack_look.tscn -- <出力先> ult [mage] [brief]`: 必殺技の連続写真。`tests/online_play.sh`: 必殺技を混ぜた通信の通し。
- 比較: `run_sim.gd -- <ラン数> <出力.json> <打ち手> <シード> party<人数> <explorer|mage>` → `tools/sim/character_report.py`。

## 7. 武器と心得（永続の成長、D-069、2026-12-23）

人間の選択「武器と心得の 2 枠、強さは横並び」。ランをまたいで増えるのは**選べる戦い方**で、数値は増えない。初期の武器と心得だけで全部の内容を遊べる。

| 枠 | 名前 | 得るもの | 失うもの | 解放の条件（1 度満たせばよい） |
| --- | --- | --- | --- | --- |
| 武器（剣士） | 遺跡の剣 | いつもの連撃と天翔斬 | なし | 最初から |
| 武器（剣士） | 双牙の剣 | 連撃が 1 段、次のターンへ残る | 連撃 1 段ごとの増加が小さい | 剣士でボスを倒す |
| 武器（剣士） | 断崖の大剣 | 天翔斬が重い 1 発になり、ブレイク値が大きい | 連撃で天翔斬の回数が増えない | 剣士で 1 戦に天翔斬を 2 回放って勝つ |
| 武器（魔法使い） | 星見の杖 | いつもの魔力共鳴とメテオ | なし | 最初から |
| 武器（魔法使い） | 避雷の杖 | 雷で得る魔力が 3 になり、揃えるたびメテオがほかの敵へ届く割合 +10%。狙った敵への威力も上がる | 宝石では魔力を得られない | 魔法使いでボスを倒す |
| 武器（魔法使い） | 祈りの杖 | メテオと一緒に、味方全員を 3 回復しブロック 3 | メテオの威力が下がる | 魔法使いで 1 戦に 40 以上のダメージをブロックで防いで勝つ |
| 心得 | 平常心 | 外した次の回転の攻撃 +25% | 続けて成立させると働かない | 最初から |
| 心得 | 締めの構え | ターンの 3 回転目の攻撃 +15% | 1・2 回転目には働かない | 1 戦に PERFECT を 6 回決めて勝つ |
| 心得 | 背水 | HP が 40% 以下のとき攻撃 +10% | HP が多いと働かない | HP 25% 以下で勝つ |
| 心得 | 守りの呼吸 | 防御回転の次の回転の攻撃 +25% | 防御回転をしないと働かない | 強敵に無傷で勝つ |
| 心得 | 一点集中 | 直前と同じ役を続けた攻撃 +15% | 役が変わると働かない | 1 撃で 150 以上のダメージを出して勝つ |
| 心得 | 千変万化 | このターンでまだ出ていない役の攻撃 +15% | 1 回転目と、同じ役では働かない | 強敵に勝つ |

- 選ぶのは出発前だけ。ランの途中では替わらない（続きからでも同じ）。確率では手に入らない。
- `CharacterKit.with_gear()` が性能の写しに差分を重ねる。もとの性能は変えない。所持と選択は `Collection`（`gear`・`gear_choice`）。以前のセーブは初期の装備として読む。
- 表は `tools/data/gen_characters.py` の `GEAR`。採用の条件は「初期装備とのクリア率の差が 5 ポイント以内」。計測は `docs/reports/DEPTH_REPORT.md`。
- オンラインは各自の装備がそのまま効く（必殺技の中身と攻撃の強化は行動と一緒に送る）。

## 8. 隠しキャラ「坂井孝信」（職業名も同じ、D-120）

- 出し方: タイトルの「パスワード」に「キボウ」（D-124）。`PlayerCharacter3D.secret_open` が真の間だけ、選択画面とロビーに 3 人目として並ぶ。ROSTER では必ず末尾に置く。
- 性能は `gen_characters.py` の `sakai`。三点射は連撃と同じ仕組み（`chain_percent`）、フルオートは `style = &"gun"`。
- 構えは `GunRig3D`（`src/view3d/`）が両腕を銃に合わせる。姿勢は low・aim・up・block、反動は `kick()`。銃口は模型の `tip` から取る。
- 演出は `GunFx`（`src/fx/battle/`）、撃つ場面は `BattlePresenter._play_gun`、必殺技は `UltimateStage._gun`、カメラは `GUN`。音は `tools/audio/gun_sfx.py`。
- モデルの作り直し: `python3 tools/blender/build_character.py <Tripo の GLB> assets/models/sakai.glb sakai 200000`（わきの下は `split_pit.py`）。銃は `python3 tools/blender/build_rifle.py`。その後 `--import`。
- 専用のセット装備は「特上海鮮丼」（D-131、`docs/EQUIPMENT_SYSTEM.md` 14.2）。祭壇の形は `build_altar.py` の `kaisen`、覚醒の一撃で落ちてくる丼は `kaisen_bowl`（`FinisherStage.bowl`）。
- 確認: `tests/character_select_look.tscn -- <出力先> "" sakai`、`tests/attack_look.tscn -- <出力先> sword,bolt,ult sakai`。
