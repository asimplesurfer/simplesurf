// Tests del servidor del online (sin Cloudflare): node --test server/test/
import { test } from "node:test";
import assert from "node:assert/strict";
import { Hub, cleanName, ROOM_MAX } from "../src/hub.js";

// Una compu de prueba: guarda lo que le manda el servidor.
function client(hub, name = "Ana", ver = 7) {
  const inbox = [];
  const conn = hub.connect((text) => inbox.push(JSON.parse(text)));
  const c = {
    conn,
    inbox,
    say: (obj) => hub.message(conn, JSON.stringify(obj)),
    last: (t) => [...inbox].reverse().find((m) => m.t === t),
    all: (t) => inbox.filter((m) => m.t === t),
    clear: () => inbox.splice(0),
  };
  c.say({ t: "hello", name, ver });
  return c;
}

function newHub() {
  let t = 0;
  let r = 0.1;
  const hub = new Hub(() => (t += 1), () => (r = (r + 0.137) % 1));
  return hub;
}

test("hello da un id", () => {
  const hub = newHub();
  const a = client(hub);
  const b = client(hub, "Beto");
  assert.equal(a.last("welcome").id, a.conn.id);
  assert.notEqual(a.conn.id, b.conn.id);
});

test("sin hello no se puede hacer nada", () => {
  const hub = newHub();
  const inbox = [];
  const conn = hub.connect((text) => inbox.push(JSON.parse(text)));
  hub.message(conn, JSON.stringify({ t: "list" }));
  assert.equal(inbox[0].t, "error");
});

test("armar una sala: código de 4 números y la sala con quien la armó", () => {
  const hub = newHub();
  const a = client(hub);
  a.say({ t: "host", open: true, max: 4, info: { map: "isla" }, data: { c: 1 } });
  const room = a.last("room").room;
  assert.match(room.code, /^[0-9]{4}$/);
  assert.equal(room.host, a.conn.id);
  assert.equal(room.max, 4);
  assert.deepEqual(room.info, { map: "isla" });
  assert.deepEqual(room.members, [{ id: a.conn.id, name: "Ana", data: { c: 1 } }]);
});

test("unirse con el código, y los dos ven la sala igual", () => {
  const hub = newHub();
  const a = client(hub);
  const b = client(hub, "Beto");
  a.say({ t: "host", open: false, max: 4, info: {} });
  const code = a.last("room").room.code;
  b.say({ t: "join", code, data: { c: 2 } });
  const ra = a.last("room").room;
  const rb = b.last("room").room;
  assert.deepEqual(ra, rb);
  assert.deepEqual(ra.members.map((m) => m.name), ["Ana", "Beto"]);
});

test("errores al unirse: no existe, llena, en carrera, otra versión", () => {
  const hub = newHub();
  const a = client(hub);
  const b = client(hub, "Beto");
  const c = client(hub, "Caro");
  const old = client(hub, "Viejo", 6);
  b.say({ t: "join", code: "0000" });
  assert.equal(b.last("error").what, "no_room");
  a.say({ t: "host", open: true, max: 2, info: {} });
  const code = a.last("room").room.code;
  old.say({ t: "join", code });
  assert.equal(old.last("error").what, "version");
  b.say({ t: "join", code });
  c.say({ t: "join", code });
  assert.equal(c.last("error").what, "full");
  a.say({ t: "room", max: 3, started: true });
  c.say({ t: "join", code });
  assert.equal(c.last("error").what, "started");
});

test("la lista muestra solo las abiertas, con lugar y sin carrera", () => {
  const hub = newHub();
  const a = client(hub);
  const b = client(hub, "Beto");
  const c = client(hub, "Caro");
  a.say({ t: "host", open: true, max: 4, info: { map: "isla" } });
  b.say({ t: "host", open: false, max: 4, info: {} });
  c.say({ t: "list" });
  let rooms = c.last("rooms").rooms;
  assert.equal(rooms.length, 1);
  assert.equal(rooms[0].host, "Ana");
  assert.equal(rooms[0].people, 1);
  assert.deepEqual(rooms[0].info, { map: "isla" });
  a.say({ t: "room", started: true });
  c.say({ t: "list" });
  assert.equal(c.last("rooms").rooms.length, 0);
  a.say({ t: "room", started: false, open: false });
  c.say({ t: "list" });
  assert.equal(c.last("rooms").rooms.length, 0);
});

test("solo quien la armó cambia la sala", () => {
  const hub = newHub();
  const a = client(hub);
  const b = client(hub, "Beto");
  a.say({ t: "host", open: true, max: 4, info: {} });
  b.say({ t: "join", code: a.last("room").room.code });
  b.say({ t: "room", open: false });
  assert.equal(b.last("error").what, "not_host");
  a.say({ t: "room", info: { laps: 3 } });
  assert.deepEqual(b.last("room").room.info, { laps: 3 });
});

test("los mensajes se reenvían: a uno o a todos los demás", () => {
  const hub = newHub();
  const a = client(hub);
  const b = client(hub, "Beto");
  const c = client(hub, "Caro");
  const out = client(hub, "Afuera");
  a.say({ t: "host", open: true, max: 4, info: {} });
  const code = a.last("room").room.code;
  b.say({ t: "join", code });
  c.say({ t: "join", code });
  a.say({ t: "send", to: 0, d: { k: "go" } });
  assert.deepEqual(b.last("msg"), { t: "msg", from: a.conn.id, d: { k: "go" } });
  assert.deepEqual(c.last("msg"), { t: "msg", from: a.conn.id, d: { k: "go" } });
  assert.equal(a.last("msg"), undefined);
  c.say({ t: "send", to: a.conn.id, d: { k: "ready" } });
  assert.deepEqual(a.last("msg").d, { k: "ready" });
  assert.equal(b.all("msg").length, 1);
  // A uno que no está en la sala, no.
  a.say({ t: "send", to: out.conn.id, d: { k: "x" } });
  assert.equal(out.last("msg"), undefined);
});

test("si se va uno, los demás se enteran; si se va quien la armó, se cierra", () => {
  const hub = newHub();
  const a = client(hub);
  const b = client(hub, "Beto");
  const c = client(hub, "Caro");
  a.say({ t: "host", open: true, max: 4, info: {} });
  const code = a.last("room").room.code;
  b.say({ t: "join", code });
  c.say({ t: "join", code });
  hub.disconnect(c.conn);
  assert.equal(a.last("left").id, c.conn.id);
  assert.deepEqual(a.last("room").room.members.map((m) => m.name), ["Ana", "Beto"]);
  a.say({ t: "leave" });
  assert.equal(b.last("closed").why, "host_left");
  b.say({ t: "join", code });
  assert.equal(b.last("error").what, "no_room");
  assert.equal(hub.rooms.size, 0);
});

test("armar otra sala saca de la anterior", () => {
  const hub = newHub();
  const a = client(hub);
  a.say({ t: "host", open: true, max: 4, info: {} });
  a.say({ t: "host", open: true, max: 4, info: {} });
  assert.equal(hub.rooms.size, 1);
});

test("los nombres se limpian", () => {
  assert.equal(cleanName("  Ana   la\nsurfista  "), "Ana la surfista");
  assert.equal(cleanName(""), "Surfista");
  assert.equal(cleanName(undefined), "Surfista");
  assert.equal(cleanName("x".repeat(40)).length, 16);
});

test("lo que no se entiende da error y no rompe nada", () => {
  const hub = newHub();
  const a = client(hub);
  hub.message(a.conn, "esto no es json");
  hub.message(a.conn, JSON.stringify({ t: "volar" }));
  hub.message(a.conn, JSON.stringify({ t: "me", data: "texto" }));
  hub.message(a.conn, JSON.stringify({ t: "me", data: { big: "x".repeat(10000) } }));
  assert.equal(a.all("error").length, 4);
  a.say({ t: "host", open: true, max: 99, info: {} });
  assert.equal(a.last("room").room.max, ROOM_MAX);
});

test("una compu que manda demasiado queda frenada", () => {
  let t = 0;
  const hub = new Hub(() => t, Math.random);
  const a = client(hub);
  a.clear();
  for (let i = 0; i < 1000; i++) a.say({ t: "ping" });
  const pongs = a.all("pong").length;
  assert.ok(pongs < 200, `contestó ${pongs}`);
  t += 1000;
  a.clear();
  a.say({ t: "ping" });
  assert.equal(a.all("pong").length, 1);
});
