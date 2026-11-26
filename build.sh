#!/usr/bin/env bash
# Builds the eMule-Qt remote APK without Gradle. Output: build/emuleqt-remote.apk
set -euo pipefail
cd "$(dirname "$0")"
SDK="${ANDROID_HOME:-$HOME/Android/Sdk}"
BT="$SDK/build-tools/36.0.0"
JAR="$SDK/platforms/android-36/android.jar"
KS="$HOME/.android/emuleqt-remote.keystore"
# Password del keystore: da $EMULEQT_KS_PASS oppure dal file $KS.pass (fuori dalla repo).
KS_PASS_FILE="$KS.pass"

rm -rf build && mkdir -p build/res build/gen build/classes build/dex
"$BT/aapt2" compile --dir res -o build/res/
"$BT/aapt2" link -o build/unsigned.apk -I "$JAR" --manifest AndroidManifest.xml \
    --java build/gen build/res/*.flat
javac -source 17 -target 17 -nowarn -Xlint:-options -encoding UTF-8 -cp "$JAR" -d build/classes \
    $(find src build/gen -name '*.java')
"$BT/d8" --release --min-api 24 --lib "$JAR" --output build/dex $(find build/classes -name '*.class')
(cd build/dex && zip -qj ../unsigned.apk classes.dex)
"$BT/zipalign" -f -p 4 build/unsigned.apk build/aligned.apk
if [ ! -f "$KS" ]; then
    mkdir -p "$(dirname "$KS")"
    if [ -z "${EMULEQT_KS_PASS:-}" ] && [ ! -f "$KS_PASS_FILE" ]; then
        (umask 077; head -c 24 /dev/urandom | base64 | tr -d '/+=' > "$KS_PASS_FILE")
    fi
fi
KS_PASS="${EMULEQT_KS_PASS:-$(cat "$KS_PASS_FILE" 2>/dev/null || true)}"
if [ -z "$KS_PASS" ]; then
    echo "Password del keystore mancante: imposta EMULEQT_KS_PASS o crea $KS_PASS_FILE" >&2
    exit 1
fi
export KS_PASS
if [ ! -f "$KS" ]; then
    keytool -genkeypair -keystore "$KS" -storepass:env KS_PASS -keypass:env KS_PASS -alias emuleqt \
        -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=eMule-Qt Remote" >/dev/null
fi
"$BT/apksigner" sign --ks "$KS" --ks-pass env:KS_PASS --key-pass env:KS_PASS \
    --out build/emuleqt-remote.apk build/aligned.apk
"$BT/apksigner" verify build/emuleqt-remote.apk
ls -la build/emuleqt-remote.apk
