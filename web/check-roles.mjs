import { checkProposals } from "../shared/test-fixtures/proposals.mjs";
import { checkLive } from "../shared/test-fixtures/live.mjs";
import { checkHistory } from "../shared/test-fixtures/history.mjs";
import assert from "node:assert/strict";
import { createHash, randomBytes } from "node:crypto";
import { readFileSync } from "node:fs";
import { on, once } from "node:events";
import WebSocket from "ws";
import { X509Certificate } from "node:crypto";

const [, , port, file] = process.argv;
const origin = "https://127.0.0.1:" + port;
const ca = new X509Certificate(readFileSync(file)).toString();
const identity = (token) => createHash("sha256").update(token).digest("hex");
const owner = "a".repeat(64);
const token = randomBytes(32).toString("hex");
const id = identity(token);
setTimeout(() => process.exit(2), 12000).unref();

async function connect(secret) {
  const ws = new WebSocket(origin + "/ws", { origin, ca });
  const messages = on(ws, "message");
  await once(ws, "open");
  function send(type, data = {}) {
    ws.send(JSON.stringify({ v: 1, type, ...data }));
  }
  async function read(type) {
    const response = JSON.parse((await messages.next()).value[0]);
    assert.equal(response.type, type);
    assert(!JSON.stringify(response).includes(token));
    return response;
  }
  send("state", { token: secret, role: "admin", mobile: secret === token });
  return { ws, send, read };
}
const legacy = await connect(undefined);
await legacy.read("error");
legacy.ws.close();
const admin = await connect(owner);
assert.equal((await admin.read("access")).role, "admin");
const initial = await admin.read("state");
await admin.read("devices");
if (process.argv[4] === "exclusive") {
  assert(initial.live && initial.hostOnly);
  for (const [type, fields] of [
    ["stop", {}],
    ["bpm", { value: 111 }],
    ["live", { value: 0 }],
    ["save", { id: "", name: "Test" }],
  ]) {
    admin.send(type, fields);
    assert.equal(
      (await admin.read("error")).message,
      "Control protegido en vivo",
    );
  }
  admin.send("state");
  assert.deepEqual(await admin.read("state"), initial);
  admin.ws.close();
  await once(admin.ws, "close");
  process.exit(0);
}
const user = await connect(token);
assert.equal((await user.read("access")).role, "pending");
assert(
  (await admin.read("devices")).devices.some((d) => d.id === id && d.online),
);
user.send("state");
await user.read("error");
admin.send("assign", { id: identity(owner), role: "blocked" });
await admin.read("error");
admin.send("assign", { id, role: "invalid" });
await admin.read("error");
async function assign(role, edit = true, order = true, canLive = false) {
  admin.send("assign", { id, role, edit, order, canLive });
  const access = await user.read("access");
  assert.equal(access.role, role);
  assert.equal(access.edit, edit);
  assert.equal(access.order, order);
  assert.equal(access.canLive, canLive);
  if (role !== "blocked") await user.read("state");
  await admin.read("devices");
}
for (const role of ["viewer", "musician", "director"]) {
  await assign(role);
  for (const type of [
    "history",
    "undo",
    "assign",
    "delete",
    "import",
    ...(role === "director" ? [] : ["live", "bpm", "stop", "save", "reorder"]),
  ]) {
    user.send(type, { id, role: "admin", value: 155 });
    await user.read("error");
  }
}
user.send("bpm", { value: 138 });
assert.equal((await user.read("state")).current.bpm, 138);
await admin.read("state");
await assign("director", false, true);
user.send("save", { id: "", name: "Nueva" });
await user.read("error");
await assign("director", true, false);
for (const name of ["A", "B"]) {
  user.send("save", { id: "", name });
  await user.read("state");
  await admin.read("state");
}
user.send("state");
const [first, second] = (await user.read("state")).songs;
user.send("reorder", { id: first.id, target: second.id });
await user.read("error");
user.send("saveSet", { id: "", name: "Set", ids: [second.id, first.id] });
await user.read("error");
await assign("director", false, true);
user.send("reorder", { id: first.id, target: second.id });
assert.equal((await user.read("state")).songs[0].id, second.id);
await admin.read("state");
user.send("live", { value: 1 });
await user.read("error");
await assign("director", false, true, true);
await checkLive(admin, user, first, second, assign);
await assign("blocked");
user.send("state");
await user.read("error");
user.ws.close();
await admin.read("devices");
const again = await connect(token);
assert.equal((await again.read("access")).role, "blocked");
await admin.read("devices");
admin.send("bpm", { value: 140 });
await admin.read("state");
again.send("state");
await again.read("error");
await checkHistory(admin, first, second, id);
await checkProposals(admin, again, id);
again.ws.close();
admin.ws.close();
