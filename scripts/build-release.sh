#!/bin/bash
# Builds the signed release APK of an app and puts it in release/.
#   scripts/build-release.sh [distro]   The default is debian12, see distros/
# Signs it with the public key in app/testkey_untrusted.jks.
set -euo pipefail
cd "$(dirname "$0")/.."

export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
studio_jdk="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
[ -n "${JAVA_HOME:-}" ] || { [ -d "$studio_jdk" ] && export JAVA_HOME="$studio_jdk"; }
distro="${1:-debian12}"
settings="distros/$distro/distro.properties"
[ -f "$settings" ] || { echo "No such file: $settings" >&2; exit 1; }
APK="app/build/outputs/apk/release/termux-${distro}_release_arm64-v8a.apk"

[ -f termux-x11/lorie/build.gradle ] || { echo "Run first: git submodule update --init --recursive" >&2; exit 1; }
if [ -n "$(git status --porcelain --untracked-files=no --ignore-submodules=dirty)" ]; then
	echo "Note: there are uncommitted changes. The published source must match the APK."
fi

rm -f "$APK"
./gradlew --console=plain --quiet --warning-mode none -Pdistro="$distro" :app:assembleRelease

apksigner="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)/apksigner"
certificate="$("$apksigner" verify --print-certs "$APK" 2>/dev/null | sed -n 's/.*certificate SHA-256 digest: //p' | head -1)"
[ -n "$certificate" ] || { echo "The APK is not signed correctly." >&2; exit 1; }

# The packages only work with the package name they were built for
prefix="$(python3 - "$APK" <<'PY'
import io, re, sys, zipfile
lib = zipfile.ZipFile(sys.argv[1]).read("lib/arm64-v8a/libtermux-bootstrap.so")
start, end = lib.find(b"PK\x03\x04"), lib.rfind(b"PK\x05\x06") + 22
bash = zipfile.ZipFile(io.BytesIO(lib[start:end])).read("bin/bash")
print(re.search(rb"/data/data/([\w.]+)/files/usr", bash)[1].decode())
PY
)"
package="$(sed -n 's/^packageName=//p' "$settings")"
[ "$prefix" = "$package" ] || { echo "The APK is for $package, but has the packages of $prefix." >&2; exit 1; }

mkdir -p release
version="$(sed -n 's/^versionName=//p' "$settings")"
name="${distro}-${version}-arm64.apk"
cp "$APK" "release/$name"
(cd release && shasum -a 256 "$name" | tee "$name.sha256")
echo "Signed by:  $certificate"
echo "Created:    release/$name"
