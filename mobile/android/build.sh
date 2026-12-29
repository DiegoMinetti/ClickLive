#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
: "${ANDROID_HOME:?Definí ANDROID_HOME con la ruta al SDK de Android}"
tools="$ANDROID_HOME/build-tools/${BUILD_TOOLS:-35.0.0}"
platform="$ANDROID_HOME/platforms/android-35/android.jar"
out="$PWD/mobile/dist/android"
mkdir -p "$out/res/drawable-nodpi" "$out/classes" "$out/dex"
mkdir -p "$out/res/xml"
cp mobile/android/network.xml "$out/res/xml/network.xml"
jar="$out/nv-websocket-client-2.14.jar"
if [ ! -f "$jar" ]; then
  curl -fsSL "https://repo.maven.apache.org/maven2/com/neovisionaries/nv-websocket-client/2.14/nv-websocket-client-2.14.jar" -o "$jar.tmp"
  mv "$jar.tmp" "$jar"
fi
echo "eed0fb6f5ef5db17d087039f1e829cfe827363b2863265258a96f0ed323313b7  $jar" | shasum -a 256 -c -
qr="$out/zxing-core-3.5.3.jar"
if [ ! -f "$qr" ]; then
  curl -fsSL https://repo.maven.apache.org/maven2/com/google/zxing/core/3.5.3/core-3.5.3.jar -o "$qr.tmp"
  mv "$qr.tmp" "$qr"
fi
echo "8d8064c1636fdaef7189dd9055c7d59950a8940a12f2293956446ec3c109fd82  $qr" | shasum -a 256 -c -
cp web/public/512.png "$out/res/drawable-nodpi/icon.png"
"$tools/aapt2" compile --dir "$out/res" -o "$out/resources.zip"
"$tools/aapt2" link -I "$platform" --manifest mobile/android/AndroidManifest.xml -A mobile/dist/web -o "$out/base.apk" "$out/resources.zip"
javac -classpath "$jar:$qr" -encoding UTF-8 -source 8 -target 8 -bootclasspath "$platform:$tools/core-lambda-stubs.jar" -d "$out/classes" mobile/android/*.java
"$tools/d8" --min-api 28 --lib "$platform" --output "$out/dex" "$jar" "$qr" "$out"/classes/com/clicklive/personal/*.class
(cd "$out/dex" && zip -q -j ../base.apk classes.dex)
"$tools/zipalign" -f 4 "$out/base.apk" "$out/aligned.apk"
# A local testing certificate only. Release signing is separate.
key="${CLICKLIVE_TEST_KEY:-$HOME/.android/clicklive-test.p12}"
if [ ! -f "$key" ]; then
  mkdir -p "$(dirname "$key")"
  (umask 077; keytool -genkeypair -keystore "$key" -alias clicklive -keyalg RSA -keysize 2048 -validity 3650 -dname "CN=ClickLive Test" -storepass android)
fi
"$tools/apksigner" sign --ks "$key" --ks-pass pass:android --out "$out/ClickLive-test.apk" "$out/aligned.apk"
"$tools/apksigner" verify "$out/ClickLive-test.apk"
