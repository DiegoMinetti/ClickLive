// Package the existing frontend as local resources, without a server or module fetches.
import { readFileSync, writeFileSync, mkdirSync, copyFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
process.chdir(fileURLToPath(new URL(".", import.meta.url)));
const src = "../web/dist",
  out = "dist/web";
mkdirSync(out, { recursive: true });
const html = readFileSync(src + "/index.html", "utf8");
for (const ext of ["js", "css"]) {
  const asset = html
    .match(new RegExp('/assets/[^"]+\\.' + ext + '"'))?.[0]
    .slice(0, -1);
  if (!asset) throw Error("Compilá la web antes de empaquetar");
  copyFileSync(src + asset, out + "/app." + ext);
}
copyFileSync(src + "/logo.svg", out + "/logo.svg");
writeFileSync(
  out + "/index.html",
  `<!doctype html><html lang="es"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self' file:; style-src 'self' file: 'unsafe-inline'; img-src 'self' file:; base-uri 'none'; form-action 'none'">
<link rel="stylesheet" href="app.css"><title>ClickLive</title></head>
<body><div id="root"></div><script src="app.js"></script></body></html>`,
);
const icons = "dist/Assets.xcassets/AppIcon.appiconset";
mkdirSync(icons, { recursive: true });
copyFileSync("../shared/brand/icon.png", icons + "/icon.png");
const info = { author: "xcode", version: 1 };
writeFileSync("dist/Assets.xcassets/Contents.json", JSON.stringify({ info }));
writeFileSync(
  icons + "/Contents.json",
  JSON.stringify({
    info,
    images: [
      {
        filename: "icon.png",
        idiom: "universal",
        platform: "ios",
        size: "1024x1024",
      },
    ],
  }),
);
