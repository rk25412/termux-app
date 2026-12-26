#!/bin/bash
# Checks a built driver in a clean arm64 container of its Debian version, without a GPU:
#   gpu-driver/test.sh <driver .tar.xz>
set -euo pipefail
P=/opt/gpu-driver

export DEBIAN_FRONTEND=noninteractive
apt-get update -q
# Only what a Debian desktop has anyway, plus tools for the test
apt-get install -qy --no-install-recommends xz-utils xvfb xauth mesa-utils vulkan-tools \
    libgl1-mesa-dri libglx-mesa0 libegl-mesa0 python3
tar -C / -xf "$1"

failed=0
check() { # <description> <command...>: reports a problem, and goes on with the next check
    local out
    if out=$("${@:2}" 2>&1); then
        echo "OK      $1"
    else
        echo "FAILED  $1"
        tail -n 12 <<< "$out"
        failed=1
    fi
}

loads() {
    LD_LIBRARY_PATH=$P/lib python3 -c 'import ctypes,os,sys; ctypes.CDLL(sys.argv[1], os.RTLD_NOW)' "$1"
}
gl_version() { # <Mesa version> <command...>
    local out
    out=$(xvfb-run -a "${@:2}" 2>&1) || true
    echo "$out"
    grep -q "OpenGL version string.*Mesa $1" <<< "$out"
}

ls "$P/lib" "$P/share/vulkan/icd.d" "$P/share/glvnd/egl_vendor.d"
for lib in libvulkan_freedreno.so libGLX_mesa.so.0 libEGL_mesa.so.0; do
    check "$lib loads" loads "$P/lib/$lib"
done
for lib in "$P"/lib/libvulkan_freedreno.so "$P"/lib/libgallium*.so; do
    check "$(basename "$lib") supports Android's GPU interface" grep -q kgsl-3d0 "$lib"
done
check "Vulkan finds the driver" \
    grep -q "$P/lib/libvulkan_freedreno.so" "$P/share/vulkan/icd.d/freedreno_icd.aarch64.json"

# No GPU here, so check with software drawing that gpu-run selects this driver.
# Debian's own Mesa is older than this driver.
own="$(dpkg-query -W -f '${Version}' libgl1-mesa-dri | cut -d. -f1)"
check "gpu-run uses this driver" gl_version '27\.' "$P/bin/gpu-run" zink \
    env -u MESA_LOADER_DRIVER_OVERRIDE LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=softpipe glxinfo -B
check "gpu-run software uses Debian's driver" gl_version "$own\." "$P/bin/gpu-run" software glxinfo -B
exit $failed
