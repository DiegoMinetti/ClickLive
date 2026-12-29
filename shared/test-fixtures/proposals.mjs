import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";

export async function checkProposals(admin, user, id) {
  async function grant(role) {
    admin.send("assign", { id, role });
    assert.equal((await user.read("access")).role, role);
    const s = await user.read("state");
    await admin.read("devices");
    return s;
  }
  const original = await grant("viewer");
  const official = original.sets[0].id;
  const invitation = { id: official, ids: [id] };
  admin.send("invite", invitation);
  await admin.read("error");
  const a = { ...original.songs[0], id: randomUUID(), name: "Celular" };
  const b = { ...original.songs[1], bpm: 199 };
  const list = { id: randomUUID(), name: "En orden", ids: [b.id, a.id] };
  const archive = { version: 2, songs: [a, b], sets: [list] };
  user.send("propose", { archive });
  await user.read("error");
  await grant("musician");
  user.send("invite", invitation);
  await user.read("error");
  admin.send("invite", { id: randomUUID(), ids: [id] });
  await admin.read("error");
  admin.send("invite", { id: official, ids: [id, "unknown"] });
  await admin.read("error");
  admin.send("invite", invitation);
  await admin.read("invited");
  assert.deepEqual(await user.read("invitation"), {
    v: 1,
    type: "invitation",
    id: official,
  });
  user.send("state");
  assert.deepEqual((await user.read("state")).sets, original.sets);
  user.send("propose", { archive: { ...archive, songs: [a] } });
  await user.read("error");
  async function submit() {
    user.send("propose", { archive });
    assert.equal((await user.read("proposalResult")).status, "pending");
    const [p] = (await admin.read("inbox")).proposals;
    assert.equal(p.author, id.slice(0, 10));
    assert.equal(p.lines.length, 3);
    return p.id;
  }
  admin.send("live", { value: 1 });
  await admin.read("state");
  await user.read("state");
  user.send("propose", { archive });
  await user.read("error");
  admin.send("invite", invitation);
  await admin.read("error");
  admin.send("live", { value: 0 });
  await admin.read("state");
  await user.read("state");
  admin.send("propose", { archive });
  await admin.read("proposalResult");
  const own = (await admin.read("inbox")).proposals[0].id;
  admin.send("review", { id: own, value: 1 });
  await admin.read("error");
  admin.send("review", { id: own, value: 0 });
  await admin.read("proposalResult");
  await admin.read("inbox");
  const rejected = await submit();
  user.send("review", { id: rejected, value: 1 });
  await user.read("error");
  user.send("propose", { archive });
  await user.read("error");
  admin.send("review", { id: rejected, value: 0 });
  assert.equal((await user.read("proposalResult")).status, "rejected");
  assert.deepEqual((await admin.read("inbox")).proposals, []);
  user.send("state");
  assert.deepEqual((await user.read("state")).songs, original.songs);
  const approved = await submit();
  admin.send("review", {
    id: approved,
    value: 1,
    archive: { version: 2, songs: [] },
  });
  const changed = await admin.read("state");
  await user.read("state");
  assert.equal((await user.read("proposalResult")).status, "approved");
  await admin.read("inbox");
  assert.deepEqual(changed.songs.at(-1), a);
  assert.deepEqual(changed.songs[1], b);
  assert.deepEqual(changed.sets.at(-1), list);
  assert.equal(changed.active, original.active);
  assert.deepEqual(changed.current, original.current);
  user.send("propose", { archive });
  await user.read("error");
  admin.send("history");
  admin.send("undo", { id: (await admin.read("history")).entries[0].id });
  assert.deepEqual((await admin.read("state")).songs, original.songs);
  await user.read("state");
  const stale = await submit();
  admin.send("save", { id: "", name: "Otro cambio" });
  await admin.read("state");
  await user.read("state");
  admin.send("review", { id: stale, value: 1 });
  await admin.read("error");
  admin.send("review", { id: stale, value: 0 });
  await user.read("proposalResult");
  await admin.read("inbox");
  const revoked = await submit();
  admin.send("assign", { id, role: "blocked" });
  assert.equal((await user.read("access")).role, "blocked");
  await admin.read("inbox");
  await admin.read("devices");
  admin.send("invite", invitation);
  await admin.read("error");
  admin.send("review", { id: revoked, value: 1 });
  await admin.read("error");
  admin.send("review", { id: revoked, value: 0 });
  await admin.read("inbox");
}
