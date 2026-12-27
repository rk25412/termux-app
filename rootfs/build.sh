#!/bin/bash
# Builds the slim Linux system (rootfs) inside an app from the official Docker image:
#   rootfs/build.sh <distro, such as debian13> <output folder>
# Needs an arm64 Linux computer with Docker and sudo.
set -euo pipefail
cd "$(dirname "$0")/.."

DISTRO="$1"
OUT="$(mkdir -p "$2" && cd "$2" && pwd)"
setting() { sed -n "s/^$1=//p" "distros/$DISTRO/distro.properties"; }
IMAGE="$(setting rootfsImage)"
DIR="$(setting distroName)" # DebianInstaller expects this directory in the tarball
WORK="$(mktemp -d)"
R="$WORK/$DIR"

echo "== Installing packages in $IMAGE"
# tzdata-legacy: phones can use old time zone names, such as Asia/Calcutta
docker rm -f rootfs >/dev/null 2>&1 || true
docker run --name rootfs -e DEBIAN_FRONTEND=noninteractive \
    -e UBUNTU_PREFERENCES="$(cat rootfs/ubuntu-preferences)" "$IMAGE" bash -euc '
    . /etc/os-release
    if [ "$ID" = ubuntu ]; then
        echo "$UBUNTU_PREFERENCES" > /etc/apt/preferences.d/proot
    fi
    apt-get update -q
    if [ -L /usr/bin/ls ] && dpkg -s coreutils-from-uutils >/dev/null 2>&1; then
        apt-get install -qy --allow-remove-essential coreutils-from-gnu coreutils-from-uutils-
        apt-get purge -qy rust-coreutils
    fi
    apt-get upgrade -qy
    apt-get install -qy --no-install-recommends \
        nano openssh-client openssh-server ca-certificates procps tzdata tzdata-legacy
    apt-get clean'
sudo mkdir "$R"
docker export rootfs | sudo tar -x -C "$R"
docker rm rootfs >/dev/null

echo "== Preparing it for the app"
sudo bash -euc '
    cd "$1"
    # The app makes new SSH keys on each phone. An empty machine-id would break D-Bus.
    rm -rf .dockerenv etc/ssh/ssh_host_* etc/machine-id var/lib/dbus/machine-id
    rm -rf dev proc sys run tmp
    mkdir -p dev proc sys run/lock tmp prod root/sdcard root/termux
    chmod 1777 tmp run/lock
    rm -rf var/lib/apt/lists/* var/cache/apt/*.bin var/cache/debconf/*-old var/log/*.log var/log/apt/*
    rm -f root/.bash_history etc/hostname etc/hosts etc/resolv.conf # May be links

    echo localhost > etc/hostname
    echo "127.0.0.1 localhost" > etc/hosts
    printf "nameserver 1.1.1.1\nnameserver 8.8.8.8\n" > etc/resolv.conf
    # apt cannot switch to its own user in proot
    echo "APT::Sandbox::User \"root\";" > etc/apt/apt.conf.d/99proot
    : > prod/version # start.sh puts it over /proc/version
' prepare "$R"

echo "== Packing"
# Android does not allow hard links, so they become copies
NAME="rootfs-$DISTRO.tar.xz"
sudo tar -C "$WORK" --sort=name --numeric-owner --owner=0 --group=0 --hard-dereference -c "$DIR" |
    xz -9e -T1 > "$OUT/$NAME"
sudo rm -rf "$WORK"
(cd "$OUT" && sha256sum "$NAME" > "$NAME.sha256" && cat "$NAME.sha256" && ls -l)
