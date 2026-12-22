#!/bin/bash
# Build the SEWAC Card Check APK with the portable SDK used by ~/webapp-builder.
# Needs config.sh (not committed) defining START_URL, the page link with ?api=&pin=.
# Signs with the webapp-builder key so rebuilds install over the old app.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
source "$HERE/config.sh"
SDK="${ANDROID_HOME:-$HOME/android-sdk}"
export JAVA_HOME="${JAVA_HOME:-$SDK/jdk17/Contents/Home}"
BT="$SDK/build-tools/34.0.0"
PLATFORM="$SDK/platforms/android-34/android.jar"
KEYS="${KEYS:-$HOME/webapp-builder/keys}"
ICON="${ICON:-$HOME/webapp-builder/icons/sewac.png}"

VERSION_CODE=$(( $(date +%s) / 60 - 29000000 ))
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK"/res/{values,mipmap-xxxhdpi,mipmap-anydpi-v26} "$WORK"/{gen,classes,dex} "$HERE/out"

esc() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }
cat > "$WORK/res/values/strings.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">Card Check</string>
    <string name="start_url" translatable="false">$(printf '%s' "$START_URL" | esc)</string>
    <color name="icon_bg">#FFFFFF</color>
</resources>
XML

sips -s format png -Z 265 "$ICON" --out "$WORK/fg.png" >/dev/null
sips -p 432 432 --padColor FFFFFF "$WORK/fg.png" --out "$WORK/res/mipmap-xxxhdpi/ic_launcher_fg.png" >/dev/null 2>&1
sips -s format png -Z 168 "$ICON" --out "$WORK/legacy.png" >/dev/null
sips -p 192 192 --padColor FFFFFF "$WORK/legacy.png" --out "$WORK/res/mipmap-xxxhdpi/ic_launcher.png" >/dev/null 2>&1
cat > "$WORK/res/mipmap-anydpi-v26/ic_launcher.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/icon_bg" />
    <foreground android:drawable="@mipmap/ic_launcher_fg" />
</adaptive-icon>
XML

sed "s|@VERSION_CODE@|$VERSION_CODE|" "$HERE/AndroidManifest.xml" > "$WORK/AndroidManifest.xml"

"$BT/aapt2" compile --dir "$WORK/res" -o "$WORK/res.zip"
"$BT/aapt2" link -o "$WORK/base.apk" -I "$PLATFORM" --manifest "$WORK/AndroidManifest.xml" \
    --java "$WORK/gen" "$WORK/res.zip"
"$JAVA_HOME/bin/javac" -nowarn -Xlint:-options -source 11 -target 11 -encoding UTF-8 \
    -classpath "$PLATFORM" -d "$WORK/classes" $(find "$HERE/src" "$WORK/gen" -name '*.java')
"$BT/d8" --release --min-api 21 --lib "$PLATFORM" --output "$WORK/dex" $(find "$WORK/classes" -name '*.class')

cp "$WORK/base.apk" "$WORK/unaligned.apk"
(cd "$WORK/dex" && zip -q -j "$WORK/unaligned.apk" classes.dex)
"$BT/zipalign" -f -p 4 "$WORK/unaligned.apk" "$WORK/aligned.apk"

OUT="$HERE/out/CardCheck.apk"
"$BT/apksigner" sign --ks "$KEYS/webapp.keystore" --ks-key-alias webapp \
    --ks-pass "file:$KEYS/password.txt" --out "$OUT" "$WORK/aligned.apk"
rm -f "$OUT.idsig"
echo "built $OUT (versionCode $VERSION_CODE, $(du -h "$OUT" | cut -f1))"
