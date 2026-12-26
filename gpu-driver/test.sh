#!/bin/bash
# Checks a built driver in a clean debian:bookworm arm64 container, without a GPU:
#   gpu-driver/test.sh <driver .tar.xz>
set -euo pipefail
P=/opt/gpu-driver

export DEBIAN_FRONTEND=noninteractive
apt-get update -q
# Only what a Debian desktop has anyway, plus tools for the test
apt-get install -qy --no-install-recommends xz-utils xvfb xauth mesa-utils vulkan-tools \
    libgl1-mesa-dri libglx-mesa0 libegl-mesa0 python3
tar -C / -xf "$1"

echo "== All libraries load"
for lib in "$P"/lib/libvulkan_freedreno.so "$P"/lib/libGLX_mesa.so.0 "$P"/lib/libEGL_mesa.so.0; do
    LD_LIBRARY_PATH=$P/lib python3 -c 'import ctypes,os,sys; ctypes.CDLL(sys.argv[1], os.RTLD_NOW); print("OK", sys.argv[1])' "$lib"
done

echo "== Android's GPU interface is built in"
for lib in "$P"/lib/libvulkan_freedreno.so "$P"/lib/libgallium*.so; do
    grep -q kgsl-3d0 "$lib"
    echo "OK $lib"
done

echo "== gpu-run makes programs use this driver"
grep -q "$P/lib/libvulkan_freedreno.so" "$P/share/vulkan/icd.d/freedreno_icd.aarch64.json"
# No GPU here, so check it with software drawing. Debian's own Mesa is version 22.3.
ours=$(xvfb-run -a "$P/bin/gpu-run" zink env -u MESA_LOADER_DRIVER_OVERRIDE \
    LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=softpipe glxinfo -B)
echo "$ours"
grep -q 'OpenGL version string.*Mesa 27\.' <<< "$ours"
debian=$(xvfb-run -a "$P/bin/gpu-run" software glxinfo -B)
grep 'OpenGL version string.*Mesa 22\.' <<< "$debian"
echo "All checks passed"
