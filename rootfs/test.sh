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

# The part of the setup script for this distro. The same order as in gradle/distro.gradle
part() {
    local d
    for d in "distros/$DISTRO" "distros/shared/${DIR,,}" distros/shared; do
        [ -f "$d/$1" ] && echo "$d/$1" && return
    done
}
if [ "$DIR" = Ubuntu ]; then
    check "core commands are the GNU ones" in_rootfs sh -c 'ls --version | grep -q "GNU coreutils"'
    check "no Rust core commands" in_rootfs sh -c '! dpkg -s rust-coreutils 2>/dev/null | grep -q "^Status:.* installed"'
    sudo cp "$(part browsers.sh)" "$R/tmp/browsers.sh"
    check "Mozilla's repository" in_rootfs bash -c '. /tmp/browsers.sh; add_firefox_repo && apt-get update && apt-cache policy firefox && apt-cache policy firefox | grep -q "Candidate:.*build"'
    check "can install: Google Chrome" in_rootfs bash -c '. /tmp/browsers.sh; get_chrome /tmp/chrome.deb && apt-get install -s /tmp/chrome.deb; r=$?; rm -f /tmp/chrome.deb; exit $r'
fi

# All packages of the desktop setup can be installed, one desktop or app at a time
sed -n 's/.*PKGS="\([^"$]*\)".*/\1/p' "$(part desktops.sh)" > "$WORK/sets"
sed -n 's/.*apt-get install -y \([a-z0-9][a-z0-9 .+-]*\).*/\1/p' "$(part apps.sh)" "$(part browsers.sh)" >> "$WORK/sets"
echo "sudo dbus-x11 tigervnc-standalone-server tigervnc-common locales xfonts-base mesa-utils libvulkan1 libgles2 alacarte" >> "$WORK/sets"
can_install() {
    local out
    out=$(in_rootfs apt-get install -s "$@" 2>&1) || { echo "$out"; return 1; }
    # Packages that can't work in proot
    ! grep -E '^Inst (snapd|sudo-rs|coreutils-from-uutils|[^ ]+ .*1snap1)' <<< "$out"
}
while read -r set; do
    # shellcheck disable=SC2086
    check "can install: $set" can_install $set < /dev/null
done < "$WORK/sets"

# The first steps of the desktop setup, for real
check "sudo is the classic one" in_rootfs sh -c \
    'DEBIAN_FRONTEND=noninteractive apt-get install -qy sudo locales && sudo -V | grep "^Sudo version 1\." && command -v visudo'
check "en_US.UTF-8 can be made" in_rootfs sh -c \
    'sed -i "s/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/" /etc/locale.gen && locale-gen && locale -a | grep -i "^en_US.utf"'
grep PRETTY_NAME "$R/etc/os-release"; sudo du -sm "$R" --exclude=proc --exclude=dev
exit $failed
