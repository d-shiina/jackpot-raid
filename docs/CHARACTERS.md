# キャラクター（剣士・魔法使い）

2026-12-23、人間の指示で「見た目だけの違い」をやめ、性能の違う正式なシステムにした（D-056）。
**数値は仮。** 試算は `docs/reports/CHARACTER_REPORT.md`、人間の試遊はこれから。

## 1. 2 人の違い

| | 剣士（少年・運命機関の探索者） | 魔法使い（少女・星読みの魔法使い） |
| --- | --- | --- |
| 初期 HP | 60 | 45 |
| 固有能力 | **連撃**: 同じターンに攻撃役が成立するたび、その回転の攻撃力が 0 → +10% → +20% → +25%。1〜3 回目の成立ごとに魔力 +1 | **魔力共鳴**: 雷か宝石が成立した回転で魔力 +2（1 ターン 4 まで） |
| ALL PERFECT の意味 | 攻撃役の ALL PERFECT で連撃が 2 段進む（倍率が早く上がる） | 雷・宝石の ALL PERFECT で共鳴の魔力がさらに +1（必殺技が早くなる） |
| 縦役・複合役（`RESONANCE.md` 11 章） | 剣の共鳴に 50% の追撃。攻撃役の複合役で連撃がもう 1 段。PERFECT 共鳴で魔力 +1 | 雷の共鳴で魔力共鳴 +1、宝石の共鳴で宝石をもう 1 段。複合役のたび次のメテオ +15%（45% まで） |
| 必殺技 | **天翔斬**（魔力 5）: 威力 10 × 3 回、連撃の段階ごとに 1 回増える。倒したら次の敵へ続く | **メテオ**（魔力 6）: 威力 40、ほかの敵にも 60%。宝石 1 段階ごとに +10%（+60% まで）。ブレイク値が大きい |
| 得意・苦手 | 盾 +20%、雷 −30% | 剣・盾 −30% |
| 初期リール（3 本の合計） | 剣 12・盾 9・雷 6・ハート 6・宝石 3 | 雷 12・宝石 9・盾 9・ハート 6・剣 3 |
| 戦い方 | 攻撃を途切れさせない | 守りながら魔力をため、大技で崩す |

- 剣は共通の配列ですでに 1 リール 4 枚（D-043 の上限）なので、剣士の剣はこれ以上増えない。体験の差は、魔法使いの剣を減らして雷と宝石を増やすことで作っている。
- 全員が全部の装備・レリックを使える。同じ装備の評価が変わるのは、リールの中身・得意と苦手・連撃（剣の多段）・共鳴（雷と宝石）の側から。

## 2. 必殺技の決まり

- 魔力ゲージ（最大 10）を運命解放と分け合う。運命解放（10 全部）か、必殺技かを選ぶ。
- 操作は V・ゲームパッドの L ボタン・画面右の札。レバーを引く前に**予約**し、もう 1 度押すと取り消せる（魔力も戻る）。1 ターンに 1 回。
- 放つのはその戦闘の最後の行動。だから、予約したあとの 3 回転で積んだ連撃と宝石が乗る。
- 同じ戦闘で使うたびに必要量が 3 増える（最大 10）。目押しが上手いだけで毎ターン撃てるのを防ぐため。
- RUSH の回転では固有能力は働かない。運命解放中の回転では共鳴の魔力は増えない。
- 内部抽選・運命解放・ボーナスの報酬・RUSH の昇格は変えていない。

## 3. 選ぶ画面

タイトルの「はじめる」「はじめから」→ `CharacterSelectScreen`（性能）と `CharacterStage3D`（3D と必殺技のプレビュー）→（あれば出発の準備）→ マップ。
← → で選ぶ、V で必殺技をもう 1 度見る、Enter で決める、Backspace でもどる。選ぶと自動で必殺技を見せる。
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
| 通信 | 必殺技は行動の 1 つとして送る。`NetSession.PROTOCOL` は 2 |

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
