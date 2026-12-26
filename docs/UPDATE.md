# ゲームの中からの更新（D-122）

書き出した Windows 版は、起動したときに新しい版を調べ、タイトルから更新できる。Mac とエディターからの起動では動かない（Mac は `git pull`）。

## 遊ぶ人から見た流れ

1. 新しい版があると、タイトルのいちばん上に「新しい版に更新」が増える。選んでいた項目は変わらない。
2. 押すと、変わったところと大きさが出る。「更新する」（Enter）でダウンロード。Esc でやめる・閉じる。
3. 終わるとゲームが閉じ、新しい版が開く。タイトルの下に「ver … に更新しました」と出る。

つながらない・リポジトリが非公開のときは、何も出ない。

## しくみ

| 部品 | 役目 |
| --- | --- |
| `UpdateInfo`（`src/core/update/`） | `latest.json` の読み取りと版の比較 |
| `Updater`（`src/update/updater.gd`、autoload の先頭） | 調べる・落とす・大きさと SHA-256 の照合・再起動 |
| `UpdateSwap`（`src/update/`） | 実行ファイルの入れ替えと後戻り |
| `UpdatePanel`（`src/ui/run/`） | 窓。項目は `TitleScreen` が足す |

- 見に行く先は `https://github.com/d-shiina/jackpot-raid/releases/latest/download/latest.json`。鍵は要らない（リポジトリが公開のため）。**非公開にすると更新は届かなくなる。** そのときは `Updater.SITE` を別の置き場所に替える。
- 動いている exe は書き換えられない。落とした exe を `--headless -- --update-apply=<元の exe>` で起動し、元のゲームが終わるのを待ってから、`.new` に写して照合 → 名前を付け替える。失敗したら元に戻す。
- 作業の場所は `user://update/`。記録は `apply.log`、ゲームの記録は `logs/godot.log` の「更新:」の行。
- 送るのは GitHub への取りに行く要求だけ。遊んだ人の情報は送らない。

## 新しい版の出し方

1. `dist/windows/更新内容.txt`（ゲームの更新の窓に出る短い文）と、`dist/release_notes.md`（Release のページのいちばん上に出るリリースノート。1 行目は `## v<版> リリースノート（日付）`。違う版のままだと Actions が止まる）を書き換える。隠し要素（隠しキャラ・パスワード・脱出ゲームなど）は、あることも書かない（人間の指示「ネタバレすぎる」）。
2. `project.godot` の `config/version` を上げて（数字と点だけ）、develop へ push する。
3. Actions が作成 → Windows で起動 → 古い版からの更新を通しで確認 → Release → 公開した Release からの更新を確認、まで行う。`claude/**` への push では確認まで。

確認: `tests/test_update.gd`（ロジックと入れ替え）、`tests/update_look.tscn`（窓の操作と静止画）、Actions の `update` と `verify`（本物の Windows）。
