#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p Builds/assets
node <<'JS'
const fs=require('fs'),read=name=>fs.readFileSync('prototype/'+name,'utf8')
let html=read('index.html')
for(const [tag,path] of Object.entries({ENGINE:'vendor/three.cjs',SIM:'sim.js',GAME:'game.js'}))
 html=html.replace('/*'+tag+'*/',()=>read(path).replace(/<\/script/gi,'<\\/script'))
fs.writeFileSync('Builds/assets/index.html',html.replace('</html>','<!--\n'+read('vendor/LICENSE')+'-->\n</html>'))
JS
if [ "${1:-}" = web ]; then exit; fi
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
tools="$sdk/build-tools/36.0.0"
jar="$sdk/platforms/android-35/android.jar"
tmp=$(mktemp -d)
mkdir -p "$tmp/classes"
javac --release 8 -classpath "$jar" -d "$tmp/classes" android/Boarding.java
"$tools/d8" --lib "$jar" --min-api 29 --output "$tmp" "$tmp"/classes/org/periapsis/boarding/*.class
"$tools/aapt" package -f -M android/AndroidManifest.xml -I "$jar" -A Builds/assets -F "$tmp/base.apk"
(cd "$tmp" && "$tools/aapt" add base.apk classes.dex)
"$tools/zipalign" -f 4 "$tmp/base.apk" "$tmp/aligned.apk"
"$tools/apksigner" sign --ks "$HOME/.android/debug.keystore" --ks-pass pass:android --out Builds/Periapsis.apk "$tmp/aligned.apk"
"$tools/apksigner" verify Builds/Periapsis.apk
