#!/bin/bash
# Builds the signed release APK and puts it in release/.
#
# Asks for the keystore password. It is only passed to this build, and never saved.
# To use another key, set DEBIAN12_KEYSTORE and DEBIAN12_KEY_ALIAS.
set -euo pipefail
cd "$(dirname "$0")/.."

export DEBIAN12_KEYSTORE="${DEBIAN12_KEYSTORE:-$HOME/keys/debian12-release.jks}"
export DEBIAN12_KEY_ALIAS="${DEBIAN12_KEY_ALIAS:-debian12}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
studio_jdk="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
[ -n "${JAVA_HOME:-}" ] || { [ -d "$studio_jdk" ] && export JAVA_HOME="$studio_jdk"; }
APK="app/build/outputs/apk/release/termux-debian12_release_arm64-v8a.apk"

[ -f "$DEBIAN12_KEYSTORE" ] || { echo "Keystore not found: $DEBIAN12_KEYSTORE" >&2; exit 1; }
[ -f termux-x11/lorie/build.gradle ] || { echo "Run first: git submodule update --init --recursive" >&2; exit 1; }
if [ -n "$(git status --porcelain --untracked-files=no --ignore-submodules=dirty)" ]; then
	echo "Note: there are uncommitted changes. The published source must match the APK."
fi

if [ -z "${DEBIAN12_KEYSTORE_PASSWORD:-}" ]; then
	read -rsp "Password of $DEBIAN12_KEYSTORE: " DEBIAN12_KEYSTORE_PASSWORD
	echo
fi
export DEBIAN12_KEYSTORE_PASSWORD
"$JAVA_HOME/bin/keytool" -list -keystore "$DEBIAN12_KEYSTORE" -alias "$DEBIAN12_KEY_ALIAS" \
	-storepass:env DEBIAN12_KEYSTORE_PASSWORD >/dev/null 2>&1 || {
	echo "Wrong password, or no key named \"$DEBIAN12_KEY_ALIAS\" in the keystore." >&2; exit 1; }

# No daemon, since it would keep the password in memory after the build
rm -f "$APK"
./gradlew --no-daemon --console=plain --quiet --warning-mode none :app:assembleRelease
unset DEBIAN12_KEYSTORE_PASSWORD

apksigner="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)/apksigner"
certificate="$("$apksigner" verify --print-certs "$APK" 2>/dev/null | sed -n 's/.*certificate SHA-256 digest: //p' | head -1)"
[ -n "$certificate" ] || { echo "The APK is not signed correctly." >&2; exit 1; }

mkdir -p release
version="$(sed -n 's/^ *versionName "\(.*\)"$/\1/p' app/build.gradle | head -1)"
name="debian12-${version}-arm64.apk"
cp "$APK" "release/$name"
(cd release && shasum -a 256 "$name" | tee "$name.sha256")
echo "Signed by:  $certificate"
echo "Created:    release/$name"
