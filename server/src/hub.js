// La lógica del servidor del online, sin nada de Cloudflare (así se prueba
// con node: ver test/hub.test.mjs). La usa el Durable Object de index.js.
//
// Cada compu que abre el online es una conexión (con un id y un nombre). Una
// conexión puede armar una sala (le toca un código de 4 números) o unirse a
// una con su código. Las salas abiertas aparecen en la lista; las privadas,
// solo con el código. Adentro de la sala el servidor solo reenvía lo que se
// mandan entre ellos (la carrera la juegan las compus: ver
// core/net/net_race.gd).
//
// Mensajes (JSON, un objeto por mensaje, con su tipo en "t"):
//   de la compu al servidor:
//     hello {name, ver}          presentarse (ver: el número de build)
//     name  {name}               cambiar el nombre
//     list  {}                   pedir la lista de salas abiertas
//     host  {open, max, info, data}  armar una sala
//     join  {code, data}         unirse a una sala
//     leave {}                   salir de la sala
//     me    {data}               cambiar lo suyo (el surfista)
//     room  {open?, max?, info?, started?}  cambiar la sala (solo quien la armó)
//     send  {to, d}              mandarle `d` a uno de la sala (to = 0: a todos los demás)
//     ping  {}
//   del servidor a la compu:
//     welcome {id}
//     rooms   {rooms: [{code, host, people, max, info, ver}]}
//     room    {room: {code, host, open, max, started, info, ver, members: [{id, name, data}]}}
//     left    {id}               alguien se fue de la sala
//     closed  {why}              la sala ya no existe ("host_left")
//     error   {what}             no_room, full, started, version, not_host, busy, bad
//     msg     {from, d}
//     pong    {}

export const NAME_MAX = 16;
export const MAX_ROOMS = 2000;
// Lo más que puede medir cada parte (en caracteres de JSON).
export const DATA_MAX = 4096;
export const INFO_MAX = 2048;
export const SEND_MAX = 8192;
export const MESSAGE_MAX = 16384;
// Lo más que se puede mandar: MSG_RATE por segundo, con ráfagas de hasta MSG_BURST.
export const MSG_RATE = 80;
export const MSG_BURST = 160;
// Lo más que entra en una sala (el mapa más grande: 1 persona + 7 bots).
export const ROOM_MAX = 8;

export class Hub {
  constructor(now = () => Date.now(), random = Math.random) {
    this.now = now;
    this.random = random;
    this.conns = new Map();
    this.rooms = new Map();
    this.nextId = 1;
  }

  // Una compu nueva. `send` le manda un texto; `close` corta la conexión.
  connect(send, close = () => {}) {
    const conn = {
      id: this.nextId++,
      name: "Surfista",
      ver: 0,
      room: null,
      data: {},
      send,
      close,
      hello: false,
      tokens: MSG_BURST,
      last: this.now(),
    };
    this.conns.set(conn.id, conn);
    return conn;
  }

  disconnect(conn) {
    if (!this.conns.has(conn.id)) return;
    this._leave(conn);
    this.conns.delete(conn.id);
  }

  // Un mensaje de la compu (el texto tal como llegó).
  message(conn, text) {
    if (!this.conns.has(conn.id)) return;
    if (!this._allow(conn)) return;
    if (typeof text !== "string" || text.length > MESSAGE_MAX) return this._error(conn, "bad");
    let m;
    try {
      m = JSON.parse(text);
    } catch {
      return this._error(conn, "bad");
    }
    if (!m || typeof m !== "object" || typeof m.t !== "string") return this._error(conn, "bad");
    if (m.t !== "hello" && !conn.hello) return this._error(conn, "bad");
    switch (m.t) {
      case "hello":
        conn.hello = true;
        conn.name = cleanName(m.name);
        conn.ver = toInt(m.ver, 0);
        return this._send(conn, { t: "welcome", id: conn.id });
      case "name":
        conn.name = cleanName(m.name);
        return this._roomChanged(conn.room);
      case "list":
        return this._send(conn, { t: "rooms", rooms: this.openRooms() });
      case "host":
        return this._host(conn, m);
      case "join":
        return this._join(conn, m);
      case "leave":
        return this._leave(conn);
      case "me":
        if (!fits(m.data, DATA_MAX)) return this._error(conn, "bad");
        conn.data = m.data ?? {};
        return this._roomChanged(conn.room);
      case "room":
        return this._setRoom(conn, m);
      case "send":
        return this._relay(conn, m);
      case "ping":
        return this._send(conn, { t: "pong" });
      default:
        return this._error(conn, "bad");
    }
  }

  // Las salas que se ven en la lista: abiertas, sin carrera en curso y con lugar.
  openRooms() {
    const out = [];
    for (const room of this.rooms.values()) {
      if (!room.open || room.started || room.members.length >= room.max) continue;
      const host = this.conns.get(room.host);
      out.push({
        code: room.code,
        host: host ? host.name : "",
        people: room.members.length,
        max: room.max,
        info: room.info,
        ver: room.ver,
      });
    }
    return out;
  }

  _host(conn, m) {
    if (!fits(m.info, INFO_MAX) || !fits(m.data, DATA_MAX)) return this._error(conn, "bad");
    this._leave(conn);
    if (this.rooms.size >= MAX_ROOMS) return this._error(conn, "busy");
    const code = this._newCode();
    if (!code) return this._error(conn, "busy");
    conn.data = m.data ?? {};
    const room = {
      code,
      host: conn.id,
      open: !!m.open,
      max: clamp(toInt(m.max, 4), 1, ROOM_MAX),
      started: false,
      info: m.info ?? {},
      ver: conn.ver,
      members: [conn.id],
    };
    this.rooms.set(code, room);
    conn.room = code;
    this._roomChanged(code);
  }

  _join(conn, m) {
    if (!fits(m.data, DATA_MAX)) return this._error(conn, "bad");
    const code = String(m.code ?? "").trim();
    const room = this.rooms.get(code);
    if (!room) return this._error(conn, "no_room");
    if (conn.room === code) return this._roomChanged(code);
    if (room.ver !== conn.ver) return this._error(conn, "version");
    if (room.started) return this._error(conn, "started");
    if (room.members.length >= room.max) return this._error(conn, "full");
    this._leave(conn);
    conn.data = m.data ?? {};
    room.members.push(conn.id);
    conn.room = code;
    this._roomChanged(code);
  }

  _leave(conn) {
    const code = conn.room;
    if (!code) return;
    conn.room = null;
    const room = this.rooms.get(code);
    if (!room) return;
    room.members = room.members.filter((id) => id !== conn.id);
    if (room.host === conn.id) {
      // Se fue quien la armó: la sala se cierra para todos.
      this.rooms.delete(code);
      for (const id of room.members) {
        const other = this.conns.get(id);
        if (!other) continue;
        other.room = null;
        this._send(other, { t: "closed", why: "host_left" });
      }
      return;
    }
    for (const id of room.members) {
      const other = this.conns.get(id);
      if (other) this._send(other, { t: "left", id: conn.id });
    }
    this._roomChanged(code);
  }

  _setRoom(conn, m) {
    const room = conn.room ? this.rooms.get(conn.room) : null;
    if (!room) return this._error(conn, "no_room");
    if (room.host !== conn.id) return this._error(conn, "not_host");
    if ("info" in m) {
      if (!fits(m.info, INFO_MAX)) return this._error(conn, "bad");
      room.info = m.info ?? {};
    }
    if ("open" in m) room.open = !!m.open;
    if ("max" in m) room.max = clamp(toInt(m.max, room.max), Math.max(1, room.members.length), ROOM_MAX);
    if ("started" in m) room.started = !!m.started;
    this._roomChanged(room.code);
  }

  _relay(conn, m) {
    const room = conn.room ? this.rooms.get(conn.room) : null;
    if (!room) return this._error(conn, "no_room");
    if (!fits(m.d, SEND_MAX)) return this._error(conn, "bad");
    const out = { t: "msg", from: conn.id, d: m.d ?? {} };
    const to = toInt(m.to, 0);
    if (to === 0) {
      for (const id of room.members) {
        if (id === conn.id) continue;
        const other = this.conns.get(id);
        if (other) this._send(other, out);
      }
      return;
    }
    if (!room.members.includes(to)) return;
    const other = this.conns.get(to);
    if (other) this._send(other, out);
  }

  // Le manda a todos los de la sala cómo está.
  _roomChanged(code) {
    const room = code ? this.rooms.get(code) : null;
    if (!room) return;
    const view = this.roomView(room);
    for (const id of room.members) {
      const c = this.conns.get(id);
      if (c) this._send(c, { t: "room", room: view });
    }
  }

  roomView(room) {
    return {
      code: room.code,
      host: room.host,
      open: room.open,
      max: room.max,
      started: room.started,
      info: room.info,
      ver: room.ver,
      members: room.members.map((id) => {
        const c = this.conns.get(id);
        return { id, name: c ? c.name : "", data: c ? c.data : {} };
      }),
    };
  }

  // Un código de 4 números que no esté usando otra sala.
  _newCode() {
    for (let i = 0; i < 50; i++) {
      const code = String(1000 + Math.floor(this.random() * 9000));
      if (!this.rooms.has(code)) return code;
    }
    for (let n = 1000; n <= 9999; n++) {
      if (!this.rooms.has(String(n))) return String(n);
    }
    return null;
  }

  // Cuántos mensajes puede mandar cada compu (los de más se ignoran).
  _allow(conn) {
    const now = this.now();
    conn.tokens = Math.min(MSG_BURST, conn.tokens + ((now - conn.last) / 1000) * MSG_RATE);
    conn.last = now;
    if (conn.tokens < 1) return false;
    conn.tokens -= 1;
    return true;
  }

  _error(conn, what) {
    this._send(conn, { t: "error", what });
  }

  _send(conn, obj) {
    try {
      conn.send(JSON.stringify(obj));
    } catch {
      // La conexión ya se cerró: se va sola con disconnect.
    }
  }
}

// El nombre que se ve: sin espacios de más ni caracteres raros, y no muy largo.
export function cleanName(name) {
  let s = typeof name === "string" ? name : "";
  s = s.replace(/\s+/g, " ").replace(/[\u0000-\u001f\u007f]/g, "").trim();
  s = Array.from(s).slice(0, NAME_MAX).join("");
  return s || "Surfista";
}

function fits(value, max) {
  if (value === undefined || value === null) return true;
  if (typeof value !== "object") return false;
  try {
    return JSON.stringify(value).length <= max;
  } catch {
    return false;
  }
}

function toInt(v, fallback) {
  const n = Number(v);
  return Number.isFinite(n) ? Math.trunc(n) : fallback;
}

function clamp(v, lo, hi) {
  return Math.max(lo, Math.min(hi, v));
}
