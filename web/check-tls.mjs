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
  for (const path of [
    "/?personal",
    "/sw.js",
    "/actualizar.html",
    "/manifest.webmanifest",
    "/192.png",
    "/512.png",
    "/logo.svg",
    "/personal-click.js",
    "/icon.svg",
  ]) {
    const [asset] = await once(get(origin + path, options), "response");
    assert.equal(asset.statusCode, 200, path);
    const data = [];
    for await (const chunk of asset) data.push(chunk);
    const content = Buffer.concat(data);
    assert(content.length > 0);
    if (path === "/manifest.webmanifest") {
      assert.match(
        asset.headers["content-type"],
        /^application\/manifest\+json/,
      );
      assert.equal(JSON.parse(content).start_url, "/?app");
    }
    if(path==="/actualizar.html"){
      assert(!content.includes("__BUILD__"));
      assert(content.includes("Actualizar ahora"));
    }
    if (path === "/sw.js") {
      assert.match(asset.headers["content-type"], /javascript/);
      assert(!content.includes("__BUILD__"));
    }
  }
  const connect = (from) =>
    new WebSocket(origin + "/ws", { ...options, origin: from });
  const ws = connect(origin);
  await once(ws, "open");
  ws.send(JSON.stringify({ v: 1, type: "state" }));
  assert.equal(JSON.parse((await once(ws, "message"))[0]).type, "state");
  ws.close();
  const bad = connect("https://other.local:" + port);
  bad.on("error", () => {});
  bad.on("open", () => bad.send(JSON.stringify({ v: 1, type: "state" })));
  bad.on("message", () => assert.fail("Origen no autorizado"));
  await new Promise((resolve) => bad.on("close", resolve));
}
