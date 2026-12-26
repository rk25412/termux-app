#!/bin/bash
# Builds the VirGL server for Android (arm64): virgl/out/virgl_test_server_android
#
# It passes the OpenGL commands of programs in Debian to Android, for phones whose GPU
# our own driver (gpu-driver/) doesn't support. Runs on macOS and Linux.
# Needs the Android NDK and Python 3 with internet access.
#
# The patches 0000 to 0016 come from packages/virglrenderer in termux-packages.
set -euo pipefail
cd "$(dirname "$0")"

PREFIX=/data/data/termux.debian12/files/usr
API=24 # minSdkVersion of the app
NDK="${ANDROID_NDK_HOME:-$(ls -d "${ANDROID_HOME:-$HOME/Library/Android/sdk}"/ndk/29.* | tail -1)}"
BIN="$(ls -d "$NDK"/toolchains/llvm/prebuilt/*/bin)"
W="$PWD/work"

fetch() { # <file> <sha256> <url>
	[ -f "$W/dl/$1" ] || curl -sfL --retry 3 -o "$W/dl/$1" "$3"
	echo "$2  $W/dl/$1" | shasum -a 256 -c - >/dev/null || { echo "Wrong checksum: $1" >&2; rm -f "$W/dl/$1"; exit 1; }
}

mkdir -p "$W/dl" out
fetch virglrenderer.tar.gz 56170f8caa1bb642a2624b649e3bcca095ec2834814e5c308efc8a85a709e4ce \
	https://gitlab.freedesktop.org/virgl/virglrenderer/-/archive/virglrenderer-1.3.0/virglrenderer-virglrenderer-1.3.0.tar.gz
fetch libepoxy.tar.gz a7ced37f4102b745ac86d6a70a9da399cc139ff168ba6b8002b4d8d43c900c15 \
	https://github.com/anholt/libepoxy/archive/refs/tags/1.5.10.tar.gz
fetch libdrm.tar.xz ac5e74d157830eb8bee44c6a6bf3ad49774ef0dd2a72bdad74a8f20308b52a95 \
	https://dri.freedesktop.org/libdrm/libdrm-2.4.134.tar.xz
fetch gbm.h 95f3b4a6ee5175c7cc5d47368d4efb100063fe49e5a6f5b19030ac2ceed73b81 \
	https://gitlab.freedesktop.org/mesa/mesa/-/raw/mesa-25.2.0/src/gbm/main/gbm.h

[ -x "$W/venv/bin/meson" ] || {
	python3 -m venv "$W/venv"
	"$W/venv/bin/pip" -q --disable-pip-version-check install meson==1.11.2 ninja pyyaml packaging pkgconf
}
export PATH="$W/venv/bin:$PATH"

rm -rf "$W/src" "$W/deps" "$W/build-libdrm" "$W/build"
mkdir -p "$W/src/virgl" "$W/src/libdrm" "$W/deps/include" "$W/deps/lib/pkgconfig"
tar -xf "$W/dl/virglrenderer.tar.gz" -C "$W/src/virgl" --strip-components=1
tar -xf "$W/dl/libdrm.tar.xz" -C "$W/src/libdrm" --strip-components=1
mkdir "$W/src/virgl/subprojects/libepoxy"
tar -xf "$W/dl/libepoxy.tar.gz" -C "$W/src/virgl/subprojects/libepoxy" --strip-components=1
for p in patches/*.patch; do
	sed "s|@TERMUX_PREFIX@|$PREFIX|g" "$p" | patch -d "$W/src/virgl" -p1 -s -N || { echo "Failed: $p" >&2; exit 1; }
done

# Only the header is needed: gbm is looked up at runtime, and not used on Android
cp "$W/dl/gbm.h" "$W/deps/include/"
printf 'Name: gbm\nDescription: header only\nVersion: 25.2.0\nCflags: -I%s\nLibs:\n' "$W/deps/include" > "$W/deps/lib/pkgconfig/gbm.pc"

cat > "$W/cross.ini" <<INI
[binaries]
c = '$BIN/aarch64-linux-android$API-clang'
cpp = '$BIN/aarch64-linux-android$API-clang++'
ar = '$BIN/llvm-ar'
strip = '$BIN/llvm-strip'
pkg-config = '$W/venv/bin/pkgconf'
[properties]
pkg_config_libdir = '$W/deps/lib/pkgconfig'
[built-in options]
c_args = ['-D__TERMUX__', '-DTERMUX_PREFIX="$PREFIX"', '-Wno-error=gnu-offsetof-extensions', '-ffile-prefix-map=$W=.']
[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
INI

run() { "$@" > "$W/log" 2>&1 || { tail -40 "$W/log" >&2; exit 1; }; }
off=(); for d in intel radeon amdgpu nouveau vmwgfx omap exynos freedreno tegra vc4 etnaviv cairo-tests man-pages valgrind; do off+=("-D$d=disabled"); done
run meson setup "$W/build-libdrm" "$W/src/libdrm" --cross-file "$W/cross.ini" --prefix "$W/deps" --libdir lib \
	-Ddefault_library=static --buildtype release -Dtests=false "${off[@]}"
run ninja -C "$W/build-libdrm" install
run meson setup "$W/build" "$W/src/virgl" --cross-file "$W/cross.ini" --prefix "$PREFIX" --buildtype release \
	--wrap-mode=nodownload -Ddefault_library=static -Dplatforms=egl -Dvenus=false \
	-Dlibepoxy:tests=false -Dlibepoxy:x11=false -Dlibepoxy:glx=no -Dlibepoxy:egl=yes
run ninja -C "$W/build"

"$BIN/llvm-strip" -o out/virgl_test_server_android "$W/build/vtest/virgl_test_server"
needed="$("$BIN/llvm-readelf" -d out/virgl_test_server_android | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' | sort | tr '\n' ' ')"
[ "$needed" = "libc.so libdl.so libm.so " ] || { echo "Unexpected libraries: $needed" >&2; exit 1; }
cp "$W/src/virgl/COPYING" out/COPYING-virglrenderer
cp "$W/src/virgl/subprojects/libepoxy/COPYING" out/COPYING-libepoxy
cp COPYING-gl4es out/
ls -l out/virgl_test_server_android
