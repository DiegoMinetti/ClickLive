import WebSocket from "ws";
import assert from "node:assert/strict";
import { once } from "node:events";
const url = "http://127.0.0.1:" + (Number(process.argv[2]) || 18438);
setTimeout(() => process.exit(2), 15000).unref();
assert.match(await (await fetch(url)).text(), /ClickLive/);
async function connect(negative = false) {
  const ws = new WebSocket(url.replace("http", "ws") + "/ws", { origin: url });
  await once(ws, "open");
  const read = async () => JSON.parse((await once(ws, "message"))[0]);
  const send = (type, data = {}) =>
    ws.send(JSON.stringify({ type, v: 1, ...data }));
  send("state");
  assert.equal((await read()).type, "auth");
  if (negative) {
    send("auth", { pin: "0000" });
    assert.equal((await read()).type, "error");
  }
  send("auth", { pin: "1234" });
  const state = await read();
  assert.equal(state.type, "state");
  return { ws, send, read, state };
}
if (process.argv[3] === "live") {
  const ws = new WebSocket(url.replace("http", "ws") + "/ws", { origin: url });
  await once(ws, "open");
  for (const type of ["state", "auth", "stop", "live"]) {
    ws.send(JSON.stringify({ v: 1, type, value: 0, pin: "1234" }));
    assert.equal(JSON.parse((await once(ws, "message"))[0]).type, "liveLocked");
  }
  ws.close();
  await once(ws, "close");
  process.exit(0);
}
if (process.argv[3] === "viewer") {
  const { ws, send, read, state } = await connect();
  assert.equal(state.readOnly, true);
  for (const [type, data] of [
    ["bpm", { value: 137 }],
    ["start"],
    ["stop"],
    ["save", { id: "", name: "Test" }],
    ["chooseSet", { id: "" }],
    ["reorder"],
    ["delete"],
    ["import"],
  ]) {
    send(type, data);
    assert.equal((await read()).message, "Solo lectura");
  }
  send("state");
  assert.deepEqual(await read(), state);
  ws.close();
  await once(ws, "close");
  process.exit(0);
}
const all = await Promise.all(
  Array.from({ length: 10 }, (_, i) => connect(i === 0)),
);
const a = all[0];
a.send("bpm", { value: 301 });
assert.equal((await a.read()).type, "error");
const change = async (type, data) => {
  const updates = Promise.all(all.map((c) => c.read()));
  a.send(type, data);
  const states = await updates;
  for (const state of states) assert.deepEqual(state, states[0]);
  return states[0];
};
assert.equal((await change("bpm", { value: 153 })).current.bpm, 153);
const song = (await change("save", { id: "", name: "Ensayo" })).current;
await change("bpm", { value: 100 });
assert.equal((await change("select", { id: song.id })).current.bpm, 153);
all.pop().ws.close();
const next = await connect();
assert.deepEqual(next.state.current, song);
next.ws.close();
const edited = await change("save", { id: song.id, name: "Ensayo 2" });
assert.equal(edited.songs.find((s) => s.id === song.id).name, "Ensayo 2");
const other = (await change("save", { id: "", name: "Otra" })).current;
const moved = await change("move", { id: other.id, value: -1 });
assert.equal(moved.songs.at(-1).id, song.id);
const reordered = await change("reorder", { id: song.id, target: other.id });
assert.equal(reordered.songs.at(-1).id, other.id);
assert.equal(reordered.current.id, other.id);
a.send("import", { archive: { version: 1, songs: [song, song] } });
assert.equal((await a.read()).type, "error");
const large = Array.from({ length: 60 }, (_, i) => ({
  ...song,
  id: crypto.randomUUID(),
  name: "Canción " + i,
}));
assert.deepEqual(
  (await change("import", { archive: { version: 1, songs: large } })).songs,
  large,
);
await change("import", { archive: { version: 1, songs: reordered.songs } });
const event = await change("saveSet", {
  id: "",
  name: "Viernes",
  ids: [other.id, song.id],
});
const second = await change("saveSet", {
  id: "",
  name: "Sábado",
  ids: [song.id, other.id],
});
assert.notEqual(event.active, second.active);
const ordered = await change("move", { id: other.id, value: -1 });
assert.deepEqual(ordered.sets[1].ids, [other.id, song.id]);
assert.deepEqual(ordered.songs, reordered.songs);
await change("chooseSet", { id: event.active });
await change("deleteSet", { id: second.active });
const after = await change("deleteSet", { id: event.active });
assert.deepEqual(after.songs, reordered.songs);
await change("delete", { id: other.id });
await change("delete", { id: song.id });
const locked = new WebSocket(url.replace("http", "ws") + "/ws", {
  origin: url,
});
await once(locked, "open");
for (const pin of ["0000", "0000", "0000", "0000", "0000", "1234"]) {
  locked.send(JSON.stringify({ v: 1, type: "auth", pin }));
  assert.equal(JSON.parse((await once(locked, "message"))[0]).type, "error");
}
locked.close();

for (const c of all) c.ws.close();
console.log("10 clients OK");
