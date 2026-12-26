#!/data/data/@PACKAGE_NAME@/files/usr/bin/bash
# Start @APP_NAME@ (proot).
#   ./start.sh            -> interactive login shell
#   ./start.sh "command"  -> run a single command inside @DISTRO_NAME@

unset LD_PRELOAD

ROOTFS=/data/data/@PACKAGE_NAME@/files/home/@DISTRO_NAME@   # @DISTRO_NAME@ root filesystem
DEB_LANG=C.UTF-8                                 # Locale (e.g. en_US.UTF-8, C.UTF-8)
DEB_USER=0:0                                     # UID:GID (0:0 = root; see /etc/passwd)
DEB_SHELL=bash                                   # Login shell (bash, zsh, fish ...)
DEB_HOME=/root                                   # Home directory of the login user

# Follow the time zone of the phone
TIMEZONE=$(/system/bin/getprop persist.sys.timezone 2>/dev/null)
if [ -n "$TIMEZONE" ] && [ -f "$ROOTFS/usr/share/zoneinfo/$TIMEZONE" ] &&
        [ "$(readlink "$ROOTFS/etc/localtime")" != "/usr/share/zoneinfo/$TIMEZONE" ]; then
    ln -sfn "/usr/share/zoneinfo/$TIMEZONE" "$ROOTFS/etc/localtime"
    echo "$TIMEZONE" > "$ROOTFS/etc/timezone"
fi

# Extra bind mounts: phone storage -> ~/sdcard, Termux files -> ~/termux
EXTRA_BINDS=(
    -b /sdcard:$DEB_HOME/sdcard
    -b /data/data/@PACKAGE_NAME@/files:$DEB_HOME/termux
)

cmd=(
    proot
    --kill-on-exit
    --link2symlink
    -i "$DEB_USER"
    -r "$ROOTFS"
    -b /dev
    -b /proc
    -b /dev/null:/proc/bus/pci/devices
    -b /sys
    -b /data/data/@PACKAGE_NAME@/files/usr/tmp:/tmp
    -b /sys/class/power_supply/battery:/sys/class/power_supply/battery
    -b "$ROOTFS/prod/version:/proc/version"
    -b "$ROOTFS$DEB_HOME:/dev/shm"
    "${EXTRA_BINDS[@]}"
    -w "$DEB_HOME"
    /usr/bin/env -i
        HOME="$DEB_HOME"
        PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/games:/usr/local/games
        TERM="${TERM:-xterm-256color}"
        SHELL="/bin/$DEB_SHELL"
        LANG="$DEB_LANG"
        LC_ALL="$DEB_LANG"
    "/bin/$DEB_SHELL" --login
)

if [ -z "$*" ]; then
    echo "Welcome to @APP_NAME@"
    "${cmd[@]}"
else
    "${cmd[@]}" -c "$*"
fi
