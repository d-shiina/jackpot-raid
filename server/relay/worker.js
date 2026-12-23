// Slot the Spire の中継サーバー（Cloudflare Workers + Durable Objects）。
// 部屋の主と参加者をつなぎ、バイト列をそのまま渡すだけ。中身は読まず、保存もしない。
//
//   GET /host         部屋を作る        → {"t":"room","code":"ABCDE"}
//   GET /join/ABCDE   部屋に入る        → {"t":"ok"} または {"t":"error","error":"no_room"|"full"}
//   主 → 中継         [宛先 1 バイト（255 = 全員）][中身]、文字の {"t":"drop","id":n} でその人を切る
//   中継 → 主         [送り主 1 バイト][中身]、文字の {"t":"join"|"leave","id":n}
//   参加者 ⇄ 中継     中身だけ
import { DurableObject } from "cloudflare:workers";

const LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // 見間違えやすい I O 0 1 は使わない
const CODE_LENGTH = 5;
const MAX_GUESTS = 6;
const MAX_BYTES = 512 * 1024;
const EVERYONE = 255;

function newCode() {
  const r = crypto.getRandomValues(new Uint8Array(CODE_LENGTH));
  return Array.from(r, (x) => LETTERS[x % LETTERS.length]).join("");
}

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
      return new Response("Slot the Spire relay\n", { status: path === "/" ? 200 : 426 });
    }
    if (path === "/host") {
      for (let i = 0; i < 5; i++) {
        const code = newCode();
        const res = await env.ROOMS.get(env.ROOMS.idFromName(code)).fetch(new Request(`https://room/host/${code}`, request));
        if (res.status !== 409) return res;
      }
      return new Response("busy", { status: 503 });
    }
    const m = path.match(/^\/join\/([A-Z0-9]{5})$/);
    if (m) return env.ROOMS.get(env.ROOMS.idFromName(m[1])).fetch(new Request("https://room/join", request));
    // 形の違う合言葉も「部屋がない」と伝える（断るだけだと、ゲーム側で理由が分からない）
    if (path.startsWith("/join/")) return refuse("no_room");
    return new Response("not found", { status: 404 });
  },
};

function refuse(error) {
  const [client, server] = Object.values(new WebSocketPair());
  server.accept();
  server.send(JSON.stringify({ t: "error", error }));
  server.close(1000, error);
  return new Response(null, { status: 101, webSocket: client });
}

// 部屋 1 つ。休眠（hibernation）しても続くよう、役割は WebSocket の付箋（attachment）に持つ。
export class Room extends DurableObject {
  host() {
    return this.ctx.getWebSockets("host").find((w) => w.readyState === WebSocket.OPEN);
  }

  guests() {
    return this.ctx.getWebSockets("guest").filter((w) => w.readyState === WebSocket.OPEN);
  }

  async fetch(request) {
    const path = new URL(request.url).pathname;
    const host = this.host();
    if (path.startsWith("/host/")) {
      if (host || this.guests().length) return new Response("taken", { status: 409 });
      const [client, server] = Object.values(new WebSocketPair());
      this.ctx.acceptWebSocket(server, ["host"]);
      server.serializeAttachment({ id: 0 });
      server.send(JSON.stringify({ t: "room", code: path.slice(6) }));
      return new Response(null, { status: 101, webSocket: client });
    }
    if (!host) return refuse("no_room");
    const used = new Set(this.guests().map((w) => w.deserializeAttachment().id));
    if (used.size >= MAX_GUESTS) return refuse("full");
    // 抜けた人の番号をすぐ使い回すと取り違えるので、次の番号は進め続ける
    const seat = host.deserializeAttachment();
    let id = (seat.last ?? 0) + 1;
    while (used.has(id) || id >= EVERYONE) id = id >= EVERYONE ? 1 : id + 1;
    host.serializeAttachment({ ...seat, last: id });
    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server, ["guest"]);
    server.serializeAttachment({ id });
    server.send(JSON.stringify({ t: "ok" }));
    host.send(JSON.stringify({ t: "join", id }));
    return new Response(null, { status: 101, webSocket: client });
  }

  webSocketMessage(ws, data) {
    const { id } = ws.deserializeAttachment();
    if (typeof data === "string") {
      if (id !== 0 || data.length > 200) return;
      let m;
      try { m = JSON.parse(data); } catch { return; }
      if (m?.t === "drop") this.guests().filter((w) => w.deserializeAttachment().id === m.id).forEach((w) => w.close(1000, "dropped"));
      return;
    }
    if (data.byteLength > MAX_BYTES || data.byteLength < 1) return;
    if (id !== 0) {
      const framed = new Uint8Array(data.byteLength + 1);
      framed[0] = id;
      framed.set(new Uint8Array(data), 1);
      this.host()?.send(framed);
      return;
    }
    const to = new Uint8Array(data)[0];
    const body = data.slice(1);
    for (const w of this.guests()) {
      if (to === EVERYONE || w.deserializeAttachment().id === to) w.send(body);
    }
  }

  webSocketClose(ws) {
    this.gone(ws);
  }

  webSocketError(ws) {
    this.gone(ws);
  }

  gone(ws) {
    const { id } = ws.deserializeAttachment();
    try { ws.close(1000, "bye"); } catch { /* もう閉じている */ }
    if (id === 0) {
      for (const w of this.guests()) {
        w.send(JSON.stringify({ t: "error", error: "closed" }));
        w.close(1000, "closed");
      }
    } else {
      this.host()?.send(JSON.stringify({ t: "leave", id }));
    }
  }
}
