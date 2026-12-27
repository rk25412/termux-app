#!/bin/bash
# Builds Mesa with support for Android's Adreno GPU interface (KGSL), for use inside
# the Linux system of an app. Run it as root in an arm64 container of that system, such as
# debian:trixie or ubuntu:26.04:
#   gpu-driver/build.sh <distro, such as debian12> <output folder>
#
# Everything goes into /opt/gpu-driver, so the system's own Mesa stays untouched and
# software drawing keeps working. Programs only use this driver through gpu-run.
set -euo pipefail

# Mesa with patches for proot and Termux:X11 (MIT licence).
# https://github.com/lfdevs/mesa-for-android-container, tag mesa-27.0.0-devel-20261129-r2
MESA_REPO=https://github.com/lfdevs/mesa-for-android-container.git
MESA_COMMIT=cfd685a26dce3646087e224a211accc6f9fc7268

# Mesa needs glslang 12.2 or newer, Debian 12 has 12.0. Only used during the build.
GLSLANG_REPO=https://github.com/KhronosGroup/glslang.git
GLSLANG_COMMIT=8a85691a0740d390761a1008b4696f57facd02c4 # 15.4.0

PREFIX=/opt/gpu-driver
DISTRO="$1"
CODENAME="$(. /etc/os-release && echo "$VERSION_CODENAME")"
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$(mkdir -p "$2" && cd "$2" && pwd)"
WORK="$(mktemp -d)"

fetch() { # <repository> <commit> <folder>
    git init -q "$3"
    git -C "$3" fetch -q --depth 1 "$1" "$2"
    git -C "$3" checkout -q FETCH_HEAD
}

echo "== Installing build tools"
export DEBIAN_FRONTEND=noninteractive
TOOLS=(meson glslang-tools)
if [ "$CODENAME" = bookworm ]; then # Its own versions are too old
    echo 'deb http://deb.debian.org/debian bookworm-backports main' > /etc/apt/sources.list.d/backports.list
    TOOLS=(-t bookworm-backports meson)
fi
apt-get update -q
apt-get install -qy --no-install-recommends \
    git ca-certificates g++ cmake ninja-build pkg-config bison flex xz-utils \
    python3 python3-mako python3-yaml python3-packaging \
    libdrm-dev libglvnd-dev libexpat1-dev libzstd-dev zlib1g-dev \
    libx11-dev libx11-xcb-dev libxext-dev libxfixes-dev libxrandr-dev libxxf86vm-dev \
    libxshmfence-dev libxcb1-dev libxcb-dri3-dev libxcb-glx0-dev \
    libxcb-present-dev libxcb-randr0-dev libxcb-shm0-dev libxcb-sync-dev libxcb-xfixes0-dev
apt-get install -qy --no-install-recommends "${TOOLS[@]}"

if [ "$CODENAME" = bookworm ]; then
    echo "== Building glslang"
    fetch "$GLSLANG_REPO" "$GLSLANG_COMMIT" "$WORK/glslang"
    cmake -S "$WORK/glslang" -B "$WORK/glslang/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DENABLE_OPT=OFF -DGLSLANG_TESTS=OFF -DCMAKE_INSTALL_PREFIX="$WORK/tools"
    ninja -C "$WORK/glslang/build" install
    export PATH="$WORK/tools/bin:$PATH"
fi
command -v glslangValidator

echo "== Building Mesa"
fetch "$MESA_REPO" "$MESA_COMMIT" "$WORK/mesa"
# freedreno: OpenGL directly on the Adreno GPU, and Turnip for Vulkan
# zink:      OpenGL through Turnip
# virgl:     OpenGL through a server in the app, for other GPUs
# softpipe:  only so the build can be tested without a GPU
# nofallback: don't download and add libraries that only Mesa's debugging tools use
# libxcb-keysyms is left out on purpose: it's optional, and not every desktop has it
meson setup "$WORK/build" "$WORK/mesa" \
    --prefix="$PREFIX" --libdir=lib --wrap-mode=nofallback \
    -Dbuildtype=release -Db_ndebug=true -Dstrip=true \
    -Dplatforms=x11 -Dglx=dri -Degl=enabled -Dgbm=enabled -Dglvnd=enabled \
    -Dgles1=disabled -Dgles2=enabled \
    -Dgallium-drivers=freedreno,zink,virgl,softpipe \
    -Dvulkan-drivers=freedreno -Dvulkan-layers= \
    -Dfreedreno-kmds=kgsl \
    -Dgallium-va=disabled -Dllvm=disabled \
    -Dlibunwind=disabled -Dvalgrind=disabled -Dlmsensors=disabled
ninja -C "$WORK/build"
DESTDIR="$WORK/root" meson install -C "$WORK/build" --no-rebuild

echo "== Packing"
R="$WORK/root$PREFIX"
rm -rf "$R/include" "$R/lib/pkgconfig"
install -D -m 755 "$HERE/gpu-run" "$R/bin/gpu-run"
install -D -m 644 "$WORK/mesa/docs/license.rst" "$R/share/doc/LICENSE-mesa.rst"
printf 'Source: %s\nCommit: %s\n' "$MESA_REPO" "$MESA_COMMIT" > "$R/share/doc/SOURCE"
NAME="gpu-driver-$DISTRO-arm64.tar.xz"
tar -C "$WORK/root" --owner=0 --group=0 -cJf "$OUT/$NAME" opt
(cd "$OUT" && sha256sum "$NAME" > "$NAME.sha256" && cat "$NAME.sha256" && ls -l)
