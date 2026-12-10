// El servidor del online de SimpleSurf: un Worker de Cloudflare con un solo
// Durable Object ("Hub") que tiene a todas las compus conectadas y sus salas
// (la lógica está en hub.js). Lo publica el CI (ver ONLINE.md).
//
//   GET /      responde "SimpleSurf online" (para ver que está andando)
//   GET /ws    la conexión del juego (WebSocket)
//   GET /version  qué versión de server/ está publicada (la pone el CI al
//                 publicar; así solo lo vuelve a publicar si cambió: cada
//                 publicación reinicia el servidor y corta las partidas)

import { Hub } from "./hub.js";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/ws") {
      if (request.headers.get("Upgrade") !== "websocket") {
        return new Response("Hace falta un WebSocket", { status: 426 });
      }
      // Todas las salas viven en el mismo Durable Object (así la lista de
      // salas abiertas es una sola).
      const hub = env.HUB.get(env.HUB.idFromName("hub"));
      return hub.fetch(request);
    }
    if (url.pathname === "/version") {
      return new Response(env.SERVER_TREE || "", { headers: { "content-type": "text/plain" } });
    }
    if (url.pathname === "/") {
      return new Response("SimpleSurf online", { headers: { "content-type": "text/plain; charset=utf-8" } });
    }
    return new Response("No existe", { status: 404 });
  },
};

export class HubObject {
  constructor(state, env) {
    this.state = state;
    this.env = env;
    this.hub = new Hub();
  }

  async fetch(request) {
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    server.accept();
    const conn = this.hub.connect(
      (text) => server.send(text),
      () => server.close(1000, "chau"),
    );
    server.addEventListener("message", (ev) => {
      const text = typeof ev.data === "string" ? ev.data : new TextDecoder().decode(ev.data);
      this.hub.message(conn, text);
    });
    const gone = () => this.hub.disconnect(conn);
    server.addEventListener("close", gone);
    server.addEventListener("error", gone);
    return new Response(null, { status: 101, webSocket: client });
  }
}
