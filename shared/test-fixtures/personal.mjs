import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import {
  initial,
  apply,
  archive,
  loadLibrary,
  downloadPlan,
} from "../../web/personal.mts";
const meters = JSON.parse(
  readFileSync(new URL("meters.json", import.meta.url)),
);
let l = initial();
const send = (type, c, playing = false) => (l = apply(l, type, c, playing));
for (const meter of Object.keys(meters)) {
  send("meter", { meter, dotted: ["6/8", "9/8", "12/8"].includes(meter) });
  assert.equal(l.current.meter, meter);
}
send("bpm", { value: 137 });
send("sound", { value: 2 });
for (const name of ["Uno", "Dos", "Tres"])
  send("save", { id: "", name, song: { ...l.current, id: "" } });
const [a, b, c] = l.songs;
assert.equal(c.bpm, 137);
send("select", { id: a.id });
send("save", { id: b.id, song: { ...b, bpm: 110 }, name: "Segundo" }, true);
assert.deepEqual(l.current, a);
send("saveSet", { id: "", name: "Ensayo", ids: [c.id, a.id] });
send("reorder", { id: a.id, target: c.id }, true);
assert.deepEqual(l.sets[0].ids, [a.id, c.id]);
assert.equal(l.songs[1].name, "Segundo");
send("save", { id: "", name: "Cuatro", song: { ...l.current, id: "" } }, true);
assert.equal(l.current.id, a.id);
assert.equal(l.sets[0].ids[2], l.songs[3].id);
const saved = JSON.stringify(l);
assert.deepEqual(loadLibrary(JSON.parse(saved)), l);
assert.deepEqual(apply(l, "import", { archive: archive(l) }), l);
assert.throws(() => send("import", { archive: archive(l) }, true));
assert.throws(() =>
  send("saveSet", { id: "", name: "Invalido", ids: [a.id, a.id] }),
);
assert.throws(() => send("bpm", { value: 301 }));
assert.throws(() => send("import", { archive: { version: 1, songs: [a, a] } }));
assert.equal(JSON.stringify(l), saved);
send("delete", { id: c.id });
assert(!l.sets[0].ids.includes(c.id));
send("deleteSet", { id: l.active });
assert.equal(l.active, undefined);
send("move", { id: a.id, value: 1 });
assert.equal(l.songs[1].id, a.id);
send("import", { archive: { version: 1, songs: [b] } });
assert.equal(l.current.id, "");
assert.deepEqual(l.songs, [b]);
console.log("Biblioteca personal OK");

const personal = apply({ ...initial(), songs: [a, b], current: a }, "saveSet", {
  id: "",
  name: "Local",
  ids: [a.id, b.id],
});
const before = JSON.stringify(personal);
const incoming = {
  songs: [{ ...a, bpm: 211 }, b, c],
  sets: [{ ...personal.sets[0], name: "Oficial", ids: [c.id, b.id, a.id] }],
};
const plan = downloadPlan(personal, incoming);
assert.equal(JSON.stringify(personal), before);
assert.equal(plan.songCount, 2);
assert.equal(plan.setCount, 1);
assert.equal(plan.copies, 2);
const downloaded = loadLibrary(JSON.parse(JSON.stringify(plan.library)));
assert.deepEqual(downloaded.current, a);
assert.equal(downloaded.active, personal.active);
assert.equal(downloaded.volume, personal.volume);
assert.deepEqual(downloaded.sets[0], personal.sets[0]);
assert.deepEqual(downloaded.songs.slice(0, 2), [a, b]);
const copy = downloaded.songs[2];
assert.notEqual(copy.id, a.id);
assert.equal(copy.bpm, 211);
assert.deepEqual(downloaded.sets[1].ids, [c.id, b.id, copy.id]);
assert.deepEqual(downloadPlan(downloaded, incoming).library, downloaded);
assert.throws(() => downloadPlan(personal, { ...incoming, songs: [c] }));
const full = {
  ...personal,
  songs: Array.from({ length: 500 }, () => ({ ...a, id: crypto.randomUUID() })),
};
assert.throws(() => downloadPlan(full, { songs: [c], sets: [] }), /500/);
assert.equal(downloadPlan(personal, { songs: [a], sets: [] }).songCount, 0);
console.log("Descarga selectiva OK");

import { serverOrigin } from "../../web/connection.mts";
assert.equal(serverOrigin("192.168.1.8"), "https://192.168.1.8:8080");
for (const host of [
  "clicklive.local",
  "192.168.1.13",
  "172.31.6.3",
  "10.0.0.8",
])
  assert.equal(
    serverOrigin("https://" + host + ":8090/", true),
    "https://" + host + ":8090",
  );
for (const invalid of [
  "http://clicklive.local",
  "javascript:alert(1)",
  "https://192.168.1.8.example.com",
  "https://example.com",
  "https://10.1.1.2/?pin=1",
  "https://user@10.0.0.2",
  "https://10.1.1.3/ws",
  "https://172.32.1.1",
  "clicklive.local",
])
  assert.throws(() => serverOrigin(invalid, true));
console.log("Direcciones QR OK");
