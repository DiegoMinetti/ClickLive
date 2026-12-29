import assert from "node:assert/strict";

export async function checkLive(admin, director, first, second, assign) {
  async function synced(sender, type, fields) {
    sender.send(type, fields);
    const state = await admin.read("state");
    assert.deepEqual(await director.read("state"), state);
    return state;
  }
  const before = await synced(director, "live", { value: 1 });
  assert.equal(before.live, true);
  assert.equal(before.hostOnly, false);
  assert.equal(before.songs.length, 2);
  admin.send("history");
  const entries = (await admin.read("history")).entries;
  for (const [type, fields] of [
    ["save", { id: first.id, name: "Cambio" }],
    ["delete", { id: second.id }],
    ["saveSet", { id: "", name: "Nuevo", ids: [first.id] }],
    ["deleteSet", { id: second.id }],
    ["reorder", { id: first.id, target: second.id }],
    ["move", { id: second.id, value: 1 }],
    ["import", { archive: { version: 1, songs: [] } }],
    ["undo", { id: entries[0].id }],
  ]) {
    admin.send(type, fields);
    assert.equal(
      (await admin.read("error")).message,
      "Control protegido en vivo",
    );
  }
  director.send("reorder", { id: first.id, target: second.id });
  await director.read("error");
  admin.send("history");
  assert.deepEqual((await admin.read("history")).entries, entries);
  await assign("director", false, true, false);
  director.send("live", { value: 0 });
  await director.read("error");
  const tempo = await synced(director, "bpm", { value: 141 });
  assert.equal(tempo.current.bpm, 141);
  const selected = await synced(admin, "select", { id: first.id });
  assert.equal(selected.current.id, first.id);
  assert.deepEqual(selected.songs, before.songs);
  const after = await synced(admin, "live", { value: 0 });
  assert.equal(after.live, false);
  assert.deepEqual(after.current, selected.current);
  assert.deepEqual(after.songs, before.songs);
}
