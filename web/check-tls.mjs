import assert from "node:assert/strict";
import { X509Certificate } from "node:crypto";
import { readFileSync } from "node:fs";
import { get } from "node:https";
import { once } from "node:events";
import WebSocket from "ws";

const [, , port, file] = process.argv;
const root = new X509Certificate(readFileSync(file));
assert(root.ca);
setTimeout(() => process.exit(2), 10000).unref();
for (const name of ["127.0.0.1", "clicklive.local"]) {
  const origin = "https://" + name + ":" + port;
  const options = {
    ca: root.toString(),
    family: 4,
    lookup: (_, options, cb) => cb(null, "127.0.0.1", 4),
  };
  const [response] = await once(get(origin, options), "response");
  assert.equal(response.statusCode, 200);
  let body = "";
  for await (const chunk of response) body += chunk;
  assert.match(body, /ClickLive/);
  const connect = (from) => new WebSocket(origin + "/ws", { ...options, origin: from });
  const ws = connect(origin);
  await once(ws, "open");
  ws.send(JSON.stringify({ v: 1, type: "state" }));
  assert.equal(JSON.parse((await once(ws, "message"))[0]).type, "state");
  ws.close();
  const bad = connect("https://other.local:" + port);
  bad.on("error", () => {});
  bad.on("open", () => bad.send(JSON.stringify({ v: 1, type: "state" })));
  bad.on("message", () => assert.fail("Origen no autorizado"));
  await new Promise(resolve => bad.on("close", resolve));
}
