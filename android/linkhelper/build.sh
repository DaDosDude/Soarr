#!/bin/sh
# Builds build/soarr-linkhelper.apk without Gradle or a local JDK: the Java steps run in a throwaway
# eclipse-temurin container. Downloads Google's Android command-line tools once into $SDK (accepting
# the Android SDK licence). The signing key is made once in $KEYS, outside the repo; keep it, or
# updates of the installed helper need an uninstall first.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
SDK=${SOARR_ANDROID_SDK:-$HOME/.cache/soarr-android-sdk}
KEYS=${SOARR_ANDROID_KEYS:-$HOME/.config/soarr-android}
TOOLS_ZIP=commandlinetools-linux-11076708_latest.zip
mkdir -p "$SDK" "$KEYS" "$HERE/build"
chmod 700 "$KEYS"

if [ ! -x "$SDK/cmdline-tools/latest/bin/sdkmanager" ]; then
    curl -fL -o "$SDK/$TOOLS_ZIP" "https://dl.google.com/android/repository/$TOOLS_ZIP"
    rm -rf "$SDK/cmdline-tools"
    mkdir -p "$SDK/cmdline-tools"
    unzip -q "$SDK/$TOOLS_ZIP" -d "$SDK/cmdline-tools"
    mv "$SDK/cmdline-tools/cmdline-tools" "$SDK/cmdline-tools/latest"
    rm "$SDK/$TOOLS_ZIP"
fi

docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \
    -e KS_PASS="${SOARR_ANDROID_KS_PASS:-soarr-linkhelper}" \
    -v "$SDK:/sdk" -v "$HERE:/src" -v "$KEYS:/keys" eclipse-temurin:17-jdk sh -ec '
BT=34.0.0; PLAT=android-34
B=/sdk/build-tools/$BT; J=/sdk/platforms/$PLAT/android.jar
if [ ! -x $B/aapt2 ] || [ ! -f $J ]; then
    yes | /sdk/cmdline-tools/latest/bin/sdkmanager --sdk_root=/sdk --licenses >/dev/null
    /sdk/cmdline-tools/latest/bin/sdkmanager --sdk_root=/sdk "build-tools;$BT" "platforms;$PLAT" >/dev/null
fi
O=/tmp/out; mkdir -p $O/classes
$B/aapt2 compile --dir /src/res -o $O/res.zip
$B/aapt2 link -I $J --manifest /src/AndroidManifest.xml -o $O/unsigned.apk $O/res.zip
javac -source 8 -target 8 -bootclasspath $J -classpath $J -Xlint:-options -d $O/classes $(find /src/src -name "*.java")
$B/d8 --min-api 24 --lib $J --output $O $(find $O/classes -name "*.class")
(cd $O && $B/aapt add unsigned.apk classes.dex >/dev/null)
$B/zipalign -f -p 4 $O/unsigned.apk $O/aligned.apk
if [ ! -f /keys/linkhelper.keystore ]; then
    keytool -genkeypair -keystore /keys/linkhelper.keystore -storepass "$KS_PASS" -keypass "$KS_PASS" \
        -alias linkhelper -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Soarr link helper" >/dev/null 2>&1
fi
$B/apksigner sign --ks /keys/linkhelper.keystore --ks-pass env:KS_PASS --out /src/build/soarr-linkhelper.apk $O/aligned.apk
$B/apksigner verify /src/build/soarr-linkhelper.apk
$B/aapt2 dump badging /src/build/soarr-linkhelper.apk | head -3
'
ls -l "$HERE/build/soarr-linkhelper.apk"
