import assert from "node:assert/strict";

// The two hosts run the same scenario with a managed HTTPS session.
export async function checkHistory(admin, first, second, director) {
  async function command(type, fields = {}, expected = "state") {
    admin.send(type, fields);
    return admin.read(expected);
  }
  const entries = async () => (await command("history", {}, "history")).entries;
  const top = async () => (await entries())[0];
  const undo = (row, expected) => command("undo", { id: row.id }, expected);
  const ordered = await top();
  assert.equal(ordered.author, director.slice(0, 10));
  assert(!("oldSong" in ordered));
  await command("save", { id: first.id, name: "A1" });
  const edited = await top();
  await command("save", { id: second.id, name: "B1" });
  const current = await undo(edited);
  assert.equal(current.songs[0].name, "B1");
  assert.equal(current.songs[1].name, first.name);
  await undo(edited, "error");
  assert.equal((await undo(ordered)).songs[1].name, "B1");
  await command("save", { id: first.id, name: "A2" });
  const stale = await top();
  await command("save", { id: first.id, name: "A3" });
  await undo(stale, "error");
  const ids = [second.id, first.id];
  const set = await command("saveSet", { id: "", name: "Evento", ids });
  await command("delete", { id: second.id });
  const deleted = await top();
  assert.equal(deleted.trash, true);
  const restored = await undo(deleted);
  assert.deepEqual(restored.sets[0].ids, ids);
  assert.equal(restored.songs[1].name, "B1");
  assert.equal((await entries()).find((x) => x.id === deleted.id).done, true);
  await command("deleteSet", { id: set.active });
  const deletedSet = await top();
  assert.equal(deletedSet.trash, true);
  const back = await undo(deletedSet);
  assert.deepEqual(back.sets[0].ids, ids);
  await command("import", { archive: { version: 1, songs: [] } });
  const imported = await top();
  const original = await undo(imported);
  assert.deepEqual(original.songs, back.songs);
  assert.deepEqual(original.sets, back.sets);
  await command("save", { id: "", name: "Temporal" });
  const created = await top();
  await undo(created);
  const removed = await top();
  assert.equal(removed.trash, true);
  assert.equal((await undo(removed)).songs.at(-1).name, "Temporal");
  await command("saveSet", { id: "", name: "Nuevo", ids });
  await undo(await top());
  assert.equal((await top()).trash, true);
  assert.equal((await undo(await top())).sets.at(-1).name, "Nuevo");
}
