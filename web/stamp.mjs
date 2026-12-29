import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
const hash = createHash("sha256");
for (const file of [
  "index.html",
  "manifest.webmanifest",
  "logo.svg",
  "personal-click.js",
  "icon.svg",
  "192.png",
  "512.png",
  "sw.js",
  "actualizar.html",
])
  hash.update(readFileSync("dist/" + file));
const version=hash.digest("hex").slice(0,16);
for(const path of ["dist/sw.js","dist/actualizar.html"]){
  writeFileSync(path,readFileSync(path,"utf8").replace("__BUILD__",version));
}
