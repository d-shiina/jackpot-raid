# 中継サーバー（Cloudflare Workers + Durable Objects）

離れた人どうしが、5 文字の合言葉だけで同じ部屋に入るための小さなサーバー。中身を読まず、保存もせず、届いたものを渡すだけ。
2026-12-23 に公開済み（Daiki さんの Cloudflare アカウント、無料プラン）。アドレスは `project.godot` の `network/relay_url`。空にすると、ゲームは「直接つなぐ」だけになる。
`worker.js` を直したら、下の手順 2 の `npx wrangler deploy` をもう一度行う（人間の了承を得てから）。

## 手元で動かす

```sh
cd server/relay && npx wrangler dev --local --port 8787
SLOT_RELAY=ws://127.0.0.1:8787 godot --path .        # この起動だけ、手元の中継を使う
```

## 公開する（Cloudflare の無料プラン）

1. https://dash.cloudflare.com/sign-up でアカウントを作る（無料プランのまま）。
2. このフォルダーで `npx wrangler login`（ブラウザーで許可する）、続けて `npx wrangler deploy`。
3. 表示された `https://slot-the-spire-relay.<名前>.workers.dev` の `https` を `wss` に替えて、`project.godot` の `[network] relay_url` に書く。

無料プランの上限（2026-12 に Cloudflare の資料で確認）は 1 日 10 万リクエストで、受け取る WebSocket の知らせは 20 件で 1 と数える。超えた日は使えなくなるだけで、請求はされない。
