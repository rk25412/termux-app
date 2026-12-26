#!/bin/bash
# Checks a built Linux system on an arm64 Linux computer:
#   rootfs/test.sh <distro> <rootfs .tar.xz>
set -euo pipefail
cd "$(dirname "$0")/.."
setting() { sed -n "s/^$1=//p" "distros/$DISTRO/distro.properties"; }
DISTRO="$1"; DIR="$(setting distroName)"
WORK="$(mktemp -d)"
failed=0
check() { # <description> <command...>
    local out
    if out=$("${@:2}" 2>&1); then echo "OK      $1"; else
        echo "FAILED  $1"; tail -n 12 <<< "$out"; failed=1; fi
}
not() { ! "$@"; }

tar -tvJf "$2" > "$WORK/list"
check "everything is in $DIR/" not grep -qvE "^[^ ]+ +[^ ]+ +[0-9]+ [^ ]+ [^ ]+ $DIR/" "$WORK/list"
check "only files, folders and symbolic links" not grep -q '^[^dl-]' "$WORK/list"
check "no SSH keys" not grep -q 'etc/ssh/ssh_host_' "$WORK/list"

sudo tar -C "$WORK" -xpJf "$2"
R="$WORK/$DIR"
in_rootfs() { sudo chroot "$R" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C.UTF-8 "$@"; }
sudo mount -t proc proc "$R/proc"; sudo mount --bind /dev "$R/dev"
trap 'sudo umount "$R/proc" "$R/dev"' EXIT
for program in nano ssh sshd ps apt-get sha256sum su passwd; do
    check "$program is there" in_rootfs sh -c "command -v $program"
done
check "old time zone names are there" in_rootfs test -f /usr/share/zoneinfo/Asia/Calcutta
check "packages are complete" in_rootfs sh -c 'dpkg --configure -a && test -z "$(dpkg --audit)"'
check "apt update" in_rootfs apt-get update

# All packages of the desktop setup can be installed, one desktop or app at a time
sed -n '/^GPU_URL/,$d; s/.*PKGS="\([^"$]*\)".*/\1/p' distros/shared/desktops.sh > "$WORK/sets"
sed -n 's/.*apt-get install -y \([a-z0-9][a-z0-9 .+-]*\).*/\1/p' distros/shared/apps.sh >> "$WORK/sets"
echo "sudo dbus-x11 tigervnc-standalone-server tigervnc-common locales xfonts-base mesa-utils libvulkan1 libgles2 alacarte" >> "$WORK/sets"
while read -r set; do
    # shellcheck disable=SC2086
    check "can install: $set" in_rootfs apt-get install -s $set < /dev/null
done < "$WORK/sets"
grep PRETTY_NAME "$R/etc/os-release"; sudo du -sm "$R" --exclude=proc --exclude=dev
exit $failed
