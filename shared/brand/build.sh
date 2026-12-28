#!/bin/bash
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mark='<g fill="none" stroke-linecap="round"><path d="M72 22A35 35 0 1 0 78 71" stroke="#61F4BC" stroke-width="14"/><path d="M35 55H45L55 33L64 60L71 46H86" stroke="#F6FCFF" stroke-linejoin="round" stroke-width="8"/></g>'
echo "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100' width='1024' height='1024'><rect width='100' height='100' rx='23' fill='#10191C'/>$mark</svg>" > icon.svg
echo "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 400 100' width='1200' height='300'>$mark<text x='104' y='73' style='font-family:Helvetica Neue;font-weight:bold;font-size:70px;letter-spacing:-3px;fill:#f6fcff'>Click<tspan fill='#61F4BC'>Live</tspan></text></svg>" > "$tmp/logo.svg"
cp "$tmp/logo.svg" logo.svg
node - <<'NODE'
const {Resvg}=require('@resvg/resvg-js'),fs=require('fs')
for(const id of ['icon','logo']){
 const graphic=new Resvg(fs.readFileSync(id+'.svg'))
 fs.writeFileSync(id+'.png',graphic.render().asPng())
 if(id==='logo')fs.writeFileSync('logo.svg',graphic.toString())
}
NODE
cp logo.svg ../../web/public/logo.svg
cp icon.svg ../../web/public/icon.svg
for n in 192 512; do magick icon.png -resize "${n}x${n}" "../../web/public/$n.png"; done
magick icon.png -define icon:auto-resize=256,128,64,48,32,16 ClickLive.ico
mkdir "$tmp/ClickLive.iconset"
for n in 16 32 128 256 512; do
 magick icon.png -resize "${n}x${n}" "$tmp/ClickLive.iconset/icon_${n}x${n}.png"
 magick icon.png -resize "$((2*n))x$((2*n))" "$tmp/ClickLive.iconset/icon_${n}x${n}@2x.png"
done
iconutil -c icns -o ClickLive.icns "$tmp/ClickLive.iconset"
