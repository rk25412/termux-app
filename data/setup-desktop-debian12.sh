#!/data/data/termux.debian12/files/usr/bin/bash
# ------------------------------------------------------------------
# setup-desktop-debian12.sh  -  run from Termux, in the same folder as start.sh
#   1. Runs ./start.sh to install a desktop environment inside Debian
#   2. Creates one or more sudo users
#   3. Generates start-cli-<user>.sh, start-x11-<user>.sh and
#      start-vnc-<user>.sh for every user created
#   4. Runs check-desktop.sh to test VNC and X11
#
# For a desktop that is already installed:
#   setup-desktop-debian12.sh --apps  only asks which apps to install
#   setup-desktop-debian12.sh --gpu   only adds the GPU driver
# ------------------------------------------------------------------

cd "$(dirname "$(readlink -f "$0")")" || exit 1

[ -f ./start.sh ] || { echo "start.sh not found in $(pwd)"; exit 1; }
chmod +x ./start.sh

RFSML=$(grep -m1 -E '^(export RFSML|ROOTFS)=' start.sh | cut -d= -f2- | sed 's/[[:space:]]*#.*//; s/^"//; s/"$//')
[ -d "$RFSML" ] || { echo "Debian rootfs not found at: $RFSML"; exit 1; }

# Android hides the list of PCI devices. Without the list, the GPU process of Chromium, VS Code
# and other Electron apps stops, so they get an empty list. Done here for older start scripts.
for f in start.sh start-cli-*.sh; do
    if [ -f "$f" ] && ! grep -q '/proc/bus/pci/devices' "$f"; then
        # Not "sed -i", which shows an SELinux warning on Android
        sed 's|^\( *\)-b /proc$|&\n\1-b /dev/null:/proc/bus/pci/devices|' "$f" > "$f.new" &&
            chmod +x "$f.new" && mv "$f.new" "$f"
    fi
done

# ==================================================================
# Shared helpers (Termux side). Needs: RFSML (Debian rootfs path)
# ==================================================================

# Helper programs installed INSIDE Debian
write_helpers() {
    mkdir -p "$RFSML/usr/local/sbin" "$RFSML/usr/local/bin"

    # Runs as root on every login, before switching to the user
    cat > "$RFSML/usr/local/sbin/desktop-prep" <<'EOF'
#!/bin/bash
# Prepare proot for desktop sessions (runs as root)
mkdir -p /tmp/.X11-unix /tmp/.ICE-unix
chmod 1777 /tmp/.X11-unix /tmp/.ICE-unix 2>/dev/null
# If this folder exists GNOME thinks logind is running (it can't in proot)
rm -rf /run/systemd/seats
# System D-Bus (GNOME, Cinnamon and others need it)
if ! dbus-send --system --dest=org.freedesktop.DBus --type=method_call \
     --print-reply / org.freedesktop.DBus.ListNames >/dev/null 2>&1; then
    mkdir -p /run/dbus
    rm -f /run/dbus/pid /run/dbus/system_bus_socket
    dbus-daemon --system --fork >/dev/null 2>&1
fi
# GNOME: a session without parts that crash in proot (they need logind/rfkill
# and make GNOME show "Oh no! Something has gone wrong")
S=/usr/share/gnome-session/sessions
for f in $S/*.session; do
    [ -f "$f" ] || continue
    case "$f" in *-proot.session) continue ;; esac
    sed -e 's/org\.gnome\.SettingsDaemon\.\(Rfkill\|Power\|Wwan\|Smartcard\);//g' \
        -e '0,/^Name=/s/^\(Name=.*\)/\1 (proot)/' "$f" > "${f%.session}-proot.session"
done
exit 0
EOF

    # Starts the chosen desktop on a display:  desktop-session :0
    cat > "$RFSML/usr/local/bin/desktop-session" <<'EOF'
#!/bin/bash
export DISPLAY="${1:-:0}"
export PULSE_SERVER=127.0.0.1
export XDG_RUNTIME_DIR="/tmp/runtime-$(id -u)"
mkdir -p -m 700 "$XDG_RUNTIME_DIR"
export XDG_SESSION_TYPE=x11
export NO_AT_BRIDGE=1
# Firefox: the sandbox for its tabs can't work in proot, and makes every tab crash
export MOZ_DISABLE_CONTENT_SANDBOX=1
# The same as --no-sandbox for VS Code and other Electron apps, which don't start without it
export ELECTRON_DISABLE_SANDBOX=1
# VLC looks for its plugins with the Android path of Debian, finds none and quits
export VLC_PLUGIN_PATH=/usr/lib/aarch64-linux-gnu/vlc/plugins
xdg-user-dirs-update >/dev/null 2>&1
SESSION=$(cat /etc/desktop-session 2>/dev/null)
[ -n "$SESSION" ] || { echo "/etc/desktop-session is empty"; exit 1; }
# Use the GPU if it works. VNC (:1) always uses software drawing.
RUN=(env LIBGL_ALWAYS_SOFTWARE=1)
if [ "$DISPLAY" = :0 ]; then
    GPU=$(desktop-gpu detect)
    case "$SESSION" in *plasma*|*cinnamon*|*gnome*|*budgie*|*enlightenment*)
        # These draw the whole desktop with OpenGL, which can stay black on the GPU
        if [ "$GPU" != software ]; then
            echo "This desktop uses software drawing. To start a program on the GPU:"
            echo "    /opt/gpu-driver/bin/gpu-run $GPU <program>"
            GPU=software
        fi ;;
    esac
    [ "$GPU" = software ] || RUN=(/opt/gpu-driver/bin/gpu-run "$GPU")
    echo "Graphics: $GPU"
fi
case "$SESSION" in *gnome-session*)
    # Use the proot-safe GNOME session and hide the same parts from autostart
    SD=/usr/share/gnome-session/sessions
    if [[ "$SESSION" =~ --session=([^ ]+) ]]; then
        N=${BASH_REMATCH[1]}
        [[ "$N" != *-proot ]] && [ -f "$SD/$N-proot.session" ] && \
            SESSION=${SESSION/--session=$N/--session=$N-proot}
    elif [ -f "$SD/gnome-proot.session" ]; then
        SESSION="$SESSION --session=gnome-proot"
    fi
    mkdir -p ~/.config/autostart
    for c in Rfkill Power Wwan Smartcard; do
        printf '[Desktop Entry]\nType=Application\nName=disabled\nHidden=true\n' \
            > ~/.config/autostart/org.gnome.SettingsDaemon.$c.desktop
    done ;;
esac
exec "${RUN[@]}" dbus-launch --exit-with-session $SESSION
EOF

    # XFCE's window manager draws the whole desktop with OpenGL. On the GPU it stays
    # black, so only the window manager keeps using software drawing.
    cat > "$RFSML/usr/local/bin/xfwm4" <<'EOF'
#!/bin/sh
unset LD_LIBRARY_PATH MESA_LOADER_DRIVER_OVERRIDE __GLX_VENDOR_LIBRARY_NAME __EGL_VENDOR_LIBRARY_FILENAMES
export LIBGL_ALWAYS_SOFTWARE=1
exec /usr/bin/xfwm4 "$@"
EOF

    # Chooses how the X11 desktop draws:  desktop-gpu auto|zink|kgsl|software
    cat > "$RFSML/usr/local/bin/desktop-gpu" <<'EOF'
#!/bin/bash
CONF=/etc/desktop-gpu
RUN=/opt/gpu-driver/bin/gpu-run
MODE=$(cat $CONF 2>/dev/null)
case "$MODE" in zink|kgsl|software) ;; *) MODE=auto ;; esac

case "$1" in
    auto|zink|kgsl|software)
        echo "$1" 2>/dev/null > $CONF || { echo "Run it with sudo: sudo desktop-gpu $1"; exit 1; }
        echo "Set to $1. Restart the desktop to use it." ;;
    detect)  # Prints the mode to use on $DISPLAY
        { [ -x $RUN ] && [ -w /dev/kgsl-3d0 ]; } || MODE=software
        if [ "$MODE" = auto ]; then
            MODE=software
            for m in zink kgsl; do
                if timeout 15 $RUN $m glxinfo -B 2>/dev/null | grep -q 'Accelerated: yes'; then
                    MODE=$m; break
                fi
            done
        fi
        echo "$MODE" ;;
    *)
        echo "Now: $MODE"
        echo "Usage: sudo desktop-gpu auto|zink|kgsl|software"
        echo "  auto      the first one that works (default)"
        echo "  zink      GPU, OpenGL through Vulkan (fastest)"
        echo "  kgsl      GPU, OpenGL directly"
        echo "  software  no GPU" ;;
esac
EOF

    # VNC server + desktop:  vnc-session 1280x720
    cat > "$RFSML/usr/local/bin/vnc-session" <<'EOF'
#!/bin/bash
GEOMETRY="${1:-1280x720}"
MODE="${2:-local}"          # local = this phone only, lan = other devices too
mkdir -p ~/.vnc
if [ ! -f ~/.vnc/passwd ]; then
    echo "Set a VNC password (6-8 chars):"
    vncpasswd ~/.vnc/passwd || exit 1
fi
rm -f /tmp/.X1-lock /tmp/.X11-unix/X1
LISTEN="-localhost"
# No IPv6, since on mobile data that address can be reachable from the internet
[ "$MODE" = lan ] && LISTEN="-UseIPv6=0"
Xvnc :1 -geometry "$GEOMETRY" -depth 24 -rfbauth ~/.vnc/passwd $LISTEN >/tmp/xvnc-$(id -u).log 2>&1 &
VNCPID=$!
trap 'kill $VNCPID 2>/dev/null; rm -f /tmp/.X1-lock /tmp/.X11-unix/X1' EXIT INT TERM
for i in $(seq 20); do xdpyinfo -display :1 >/dev/null 2>&1 && break; sleep 0.5; done
if ! xdpyinfo -display :1 >/dev/null 2>&1; then
    echo "Xvnc failed to start. Log:"; cat /tmp/xvnc-$(id -u).log; exit 1
fi
if [ "$MODE" = lan ]; then
    echo "VNC ready on port 5901 - reachable from other devices on your network."
else
    echo "VNC ready on 127.0.0.1:5901 - connect your VNC viewer now."
fi
desktop-session :1
EOF
    chmod 755 "$RFSML/usr/local/sbin/desktop-prep" \
              "$RFSML/usr/local/bin/desktop-session" \
              "$RFSML/usr/local/bin/desktop-gpu" \
              "$RFSML/usr/local/bin/xfwm4" \
              "$RFSML/usr/local/bin/vnc-session"
}

# Generates start-cli/x11/vnc-<user>.sh next to start.sh
gen_user_scripts() {
    local U=$1 CLI="start-cli-$1.sh" X11="start-x11-$1.sh" VNC="start-vnc-$1.sh"

    # ---------- start-cli-<user>.sh ----------
    # Proot starts as root (so sudo works), runs desktop-prep, then su to the user
    if grep -q '^ROOTFS=' start.sh; then          # Debian 12 style start.sh
        sed -e "s|^DEB_HOME=[^[:space:]]*|DEB_HOME=/home/$U|" \
            -e '/^if \[ -z "\$\*" \]; then/,$d' start.sh > "$CLI"
        cat >> "$CLI" <<EOF
# Prepare as root, then log in as $U (or run a command as $U)
if [ -z "\$*" ]; then
    echo "Welcome to Debian ($U)"
    "\${cmd[@]}" -c '/usr/local/sbin/desktop-prep; exec su - $U'
else
    "\${cmd[@]}" -c '/usr/local/sbin/desktop-prep; exec su - $U -c "\$0"' "\$*"
fi
EOF
    else                                          # Debian 13 style start.sh
        grep -v '^test -z "\$\*"' start.sh \
          | sed -e "s|^export THOME=.*|export THOME=/home/$U|" \
                -e "s|^export MayB=.*|export MayB='-b /sdcard:/home/$U/sdcard -b /data/data/termux.debian12/files:/home/$U/termux'|" \
                -e "s|Hi Debian13|Hi Debian13 ($U)|" > "$CLI"
        cat >> "$CLI" <<EOF
# Prepare as root, then log in as $U (or run a command as $U)
if [ -z "\$*" ]; then
    info
    exec \$command -c '/usr/local/sbin/desktop-prep; exec su - $U'
else
    exec \$command -c '/usr/local/sbin/desktop-prep; exec su - $U -c "\$0"' "\$*"
fi
EOF
    fi

    # ---------- start-x11-<user>.sh ----------
    cat > "$X11" <<'EOF'
#!/data/data/termux.debian12/files/usr/bin/bash
cd "$(dirname "$(readlink -f "$0")")" || exit 1

command -v termux-x11 >/dev/null || {
    echo "The termux-x11 command is missing. Update the app, or use ./start-vnc-__USER__.sh instead."; exit 1; }

# Sound
# Not left to --start, since the app clears $TMPDIR, where it would look for a running server
pgrep -x pulseaudio >/dev/null || pulseaudio --start --exit-idle-time=-1 \
  --load="module-native-protocol-tcp auth-ip-acl=127.0.0.1 auth-anonymous=1" 2>/dev/null

# Restart the X11 server of the app on display :0
pkill -f "com.termux.x11" 2>/dev/null; sleep 1
mkdir -p "$TMPDIR/.X11-unix"; chmod 1777 "$TMPDIR/.X11-unix"
rm -f "$TMPDIR/.X11-unix/X0" "$TMPDIR/.X0-lock"
export XDG_RUNTIME_DIR="$TMPDIR"
termux-x11 :0 >"$TMPDIR/termux-x11.log" 2>&1 &
for i in $(seq 20); do [ -S "$TMPDIR/.X11-unix/X0" ] && break; sleep 0.5; done
if [ ! -S "$TMPDIR/.X11-unix/X0" ]; then
    echo "The X11 server did not start. Log:"; cat "$TMPDIR/termux-x11.log"; exit 1
fi
am start --user 0 -n termux.debian12/com.termux.x11.MainActivity >/dev/null 2>&1
echo "The desktop opens in its own screen. Press Ctrl+C here to stop it."

# Stop the X11 server when the desktop ends (also on Ctrl+C or closing Termux)
stop_x11() {
    pkill termux-x11 2>/dev/null; pkill -f "com.termux.x11" 2>/dev/null
    am broadcast --user 0 -a com.termux.x11.ACTION_STOP -p termux.debian12 >/dev/null 2>&1   # Close the screen
}
trap stop_x11 EXIT
trap 'exit 130' INT TERM HUP

./start-cli-__USER__.sh 'desktop-session :0'
EOF

    # ---------- start-vnc-<user>.sh ----------
    cat > "$VNC" <<'EOF'
#!/data/data/termux.debian12/files/usr/bin/bash
cd "$(dirname "$(readlink -f "$0")")" || exit 1
# Usage: ./start-vnc-__USER__.sh [WIDTHxHEIGHT] [local]
#   ./start-vnc-__USER__.sh           -> 1280x720, reachable from your laptop on the same Wi-Fi
#   ./start-vnc-__USER__.sh 1920x1080 -> the same, with another size
#   ./start-vnc-__USER__.sh local     -> this phone only
GEOM=1280x720; MODE=lan
for a in "$@"; do
    case "$a" in
        local|--local) MODE=local ;;
        lan|--lan)     MODE=lan ;;
        *x*)           GEOM="$a" ;;
    esac
done
# Not left to --start, since the app clears $TMPDIR, where it would look for a running server
pgrep -x pulseaudio >/dev/null || pulseaudio --start --exit-idle-time=-1 \
  --load="module-native-protocol-tcp auth-ip-acl=127.0.0.1 auth-anonymous=1" 2>/dev/null
echo "Starting VNC (display :1, port 5901). Press Ctrl+C here to stop."
if [ "$MODE" = lan ]; then
    IPS=$( (ifconfig 2>/dev/null || ip -4 addr 2>/dev/null) \
           | grep -oE 'inet (addr:)?[0-9.]+' | grep -oE '[0-9.]+$' | grep -v '^127\.')
    if [ -n "$IPS" ]; then
        echo "On this phone, connect a VNC viewer to 127.0.0.1:5901, and on your laptop to:"
        for ip in $IPS; do echo "    $ip:5901"; done
    else
        echo "Couldn't read the phone's IP. Find it in Settings > About phone > Status (Wi-Fi IP),"
        echo "then connect your laptop's VNC viewer to <that IP>:5901"
    fi
    echo "Anyone on this network can reach the VNC login - use a strong VNC password."
    echo "To allow only this phone: ./start-vnc-__USER__.sh local"
fi
./start-cli-__USER__.sh "vnc-session $GEOM $MODE"
EOF

    for f in "$X11" "$VNC"; do
        sed "s|__USER__|$U|g" "$f" > "$f.new" && mv "$f.new" "$f"
    done
    chmod +x "$CLI" "$X11" "$VNC"
    GENERATED+=("$CLI" "$X11" "$VNC")
}

# Writes check-desktop.sh (VNC + X11 self-test)
write_check_script() {
    cat > check-desktop.sh <<'CHECK'
#!/data/data/termux.debian12/files/usr/bin/bash
# check-desktop.sh [user] - tests the VNC and X11 setup
cd "$(dirname "$(readlink -f "$0")")" || exit 1
U=${1:-$(ls start-cli-*.sh 2>/dev/null | head -1 | sed 's/^start-cli-//; s/\.sh$//')}
[ -n "$U" ] && [ -f "start-cli-$U.sh" ] || { echo "No start-cli-<user>.sh found"; exit 1; }
FAILS=0
pass() { echo "  [PASS] $*"; }
fail() { echo "  [FAIL] $*"; FAILS=$((FAILS+1)); }
warn() { echo "  [WARN] $*"; }

echo "========== Desktop check for user: $U =========="
echo "-- Debian --"
CHK=$(cat <<'EOF'
for b in Xvnc vncpasswd xdpyinfo dbus-launch desktop-session vnc-session; do
    command -v $b >/dev/null && echo "OK $b" || echo "MISSING $b"; done
set -- $(cat /etc/desktop-session 2>/dev/null)
while [ "$1" = env ] || [[ "$1" == *=* ]]; do shift; done
[ -n "$1" ] && command -v "$1" >/dev/null && echo "OK desktop:$1" || echo "MISSING desktop:${1:-/etc/desktop-session}"
dbus-send --system --dest=org.freedesktop.DBus --type=method_call --print-reply / \
    org.freedesktop.DBus.ListNames >/dev/null 2>&1 && echo "OK system-dbus" || echo "MISSING system-dbus"
[ -d /run/systemd/seats ] && echo "MISSING logind-marker-removed" || echo "OK logind-marker-removed"
id -nG "$(id -un)" | grep -qw sudo && echo "OK sudo-group" || echo "MISSING sudo-group"
EOF
)
while read -r st name; do
    [ "$st" = OK ] && pass "$name" || { [ "$st" = MISSING ] && fail "$name"; }
done < <(./start-cli-$U.sh "$CHK" 2>/dev/null)

echo "-- VNC --"
VT=$(cat <<'EOF'
rm -f /tmp/.X9-lock /tmp/.X11-unix/X9
Xvnc :9 -geometry 640x480 -depth 24 -SecurityTypes None -localhost >/dev/null 2>&1 &
P=$!; r=1
for i in $(seq 20); do xdpyinfo -display :9 >/dev/null 2>&1 && { r=0; break; }; sleep 0.5; done
kill $P 2>/dev/null; wait $P 2>/dev/null; rm -f /tmp/.X9-lock /tmp/.X11-unix/X9
exit $r
EOF
)
./start-cli-$U.sh "$VT" >/dev/null 2>&1 && pass "Xvnc starts and accepts connections" \
    || fail "Xvnc test server did not start"

echo "-- X11 --"
command -v pulseaudio >/dev/null && pass "pulseaudio installed" || warn "pulseaudio missing (no sound)"
if command -v termux-x11 >/dev/null; then
    pass "termux-x11 installed"
    # Only one X11 server can run at a time, so test the running one if there is a desktop
    N=9; pgrep -f "com.termux.x11 :0" >/dev/null && N=0
    if [ $N = 9 ]; then
        mkdir -p "$TMPDIR/.X11-unix"; chmod 1777 "$TMPDIR/.X11-unix"
        rm -f "$TMPDIR/.X11-unix/X9" "$TMPDIR/.X9-lock"
        termux-x11 :9 >/dev/null 2>&1 &
        XP=$!
    fi
    ./start-cli-$U.sh 'for i in $(seq 20); do xdpyinfo -display :'$N' >/dev/null 2>&1 && exit 0; sleep 0.5; done; exit 1' >/dev/null 2>&1 \
        && pass "X11 server runs and Debian can connect" \
        || fail "X11 server did not respond on :$N"
    if [ $N = 9 ]; then
        kill $XP 2>/dev/null; pkill -f "com.termux.x11.* :9" 2>/dev/null
        rm -f "$TMPDIR/.X11-unix/X9" "$TMPDIR/.X9-lock"
    fi
else
    warn "termux-x11 is missing (update the app, or use VNC)"
fi

echo "================================================"
[ $FAILS -eq 0 ] && echo "All checks passed." || echo "$FAILS check(s) failed."
exit $FAILS
CHECK
    chmod +x check-desktop.sh
}

STATE_DIR="$RFSML/root/.de-setup"
rm -rf "$STATE_DIR"
mkdir -p "$STATE_DIR"

# ------------------------------------------------------------------
# Inner script: runs INSIDE Debian (as root) via ./start.sh
# ------------------------------------------------------------------
cat > "$STATE_DIR/inner.sh" <<'INNER'
#!/bin/bash
STATE=/root/.de-setup
umask 022          # The app's own umask hides new files from the other users
export DEBIAN_FRONTEND=noninteractive

ask_yn() {  # ask_yn "question" default(y/n)
    local a def=$2 hint="[y/N]"
    [ "$def" = y ] && hint="[Y/n]"
    while true; do
        read -rp "$1 $hint " a
        a=${a:-$def}
        case "$a" in [Yy]*) return 0 ;; [Nn]*) return 1 ;; esac
    done
}

# Our driver for Adreno GPUs, which Debian's own driver can't use in an app.
# Built by .github/workflows/gpu_driver.yml
GPU_URL=https://github.com/rk25412/termux-app/releases/download/gpu-driver-debian12-v1/gpu-driver-debian12-arm64.tar.xz
GPU_SHA256=e5bb87aa4ae6c7ac3e65711264e46f7628eeaeb90598ee49c2276adb72a00a39

install_gpu_driver() {  # The desktop works without it, so problems here don't stop the setup
    echo
    if [ ! -w /dev/kgsl-3d0 ]; then
        echo ">>> No Adreno GPU that apps can use. The desktop will use software drawing."
        return 1
    fi
    echo ">>> Installing the GPU driver ..."
    # mesa-utils: glxinfo, used by desktop-gpu to test the GPU
    if apt-get install -y ca-certificates xz-utils mesa-utils libgl1-mesa-dri libglx-mesa0 \
            libegl-mesa0 libgles2 libvulkan1 &&
        /usr/lib/apt/apt-helper download-file "$GPU_URL" "$STATE/gpu.tar.xz" "SHA256:$GPU_SHA256" &&
        rm -rf /opt/gpu-driver && tar -C / --no-same-owner -xf "$STATE/gpu.tar.xz"
    then
        rm -f "$STATE/gpu.tar.xz"
    else
        rm -rf "$STATE/gpu.tar.xz" /opt/gpu-driver
        echo ">>> The GPU driver could not be installed. The desktop will use software drawing."
        echo ">>> To try again later, run in Termux: ./setup-desktop-debian12.sh --gpu"
        return 1
    fi
    # Firefox doesn't use this driver for WebGL unless told to
    if [ ! -e /etc/firefox/policies/policies.json ]; then
        mkdir -p /etc/firefox/policies
        cat > /etc/firefox/policies/policies.json <<'JSON'
{
  "policies": {
    "Preferences": {
      "webgl.force-enabled": { "Value": true, "Status": "default" }
    }
  }
}
JSON
    fi
    echo ">>> GPU driver installed. To change or turn off GPU use: sudo desktop-gpu"
}

APPS=()
choose_apps() {
    echo
    echo "================= Choose your apps ================="
    ask_yn "Firefox (web browser)?" y && APPS+=(firefox)
    ask_yn "Chromium (web browser)?" n && APPS+=(chromium)
    ask_yn "VS Code (code editor, from Microsoft, 240 MB download)?" n && APPS+=(vscode)
    ask_yn "LibreOffice (documents, spreadsheets, presentations)?" n && APPS+=(libreoffice)
    ask_yn "VLC (video and music player)?" n && APPS+=(vlc)
    ask_yn "GIMP (image editor)?" n && APPS+=(gimp)
    ask_yn "Developer tools (git, C/C++ compiler, Python pip and venv, curl, wget)?" n && APPS+=(devtools)
    ask_yn "Handy tools (zip files, PDF and image viewer, text editor, htop, emoji)?" y && APPS+=(handy)
    echo "===================================================="
}

# The security sandboxes of browsers and VS Code can't work in proot. They would crash or
# not start, so turn them off, and hide the warnings that would show at every start.
setup_firefox() {
    cat > /etc/firefox-esr/no-sandbox.js <<'JS'
// Written by setup-desktop-debian12.sh
pref("security.sandbox.content.level", 0);
pref("general.config.filename", "no-sandbox.cfg");
pref("general.config.obscure_value", 0);
pref("general.config.sandbox_enabled", false);
JS
    # Firefox has no setting to hide the warning. The first line of this file is always ignored.
    cat > /usr/lib/firefox-esr/no-sandbox.cfg <<'JS'
// Written by setup-desktop-debian12.sh
try {
  const { SandboxUtils } = ChromeUtils.importESModule("resource://gre/modules/SandboxUtils.sys.mjs");
  SandboxUtils.maybeWarnAboutDisabledContentSandbox = () => {};
} catch (e) {
  // Another version of Firefox: only the warning comes back
}
JS
}

setup_chromium() {
    echo 'export CHROMIUM_FLAGS="$CHROMIUM_FLAGS --no-sandbox"' > /etc/chromium.d/no-sandbox
    mkdir -p /etc/chromium/policies/managed
    echo '{ "CommandLineFlagSecurityWarningsEnabled": false }' > /etc/chromium/policies/managed/no-sandbox.json
}

install_vscode() {
    dpkg -s code >/dev/null 2>&1 && return
    # The package adds Microsoft's repository, so "apt upgrade" updates it. That needs gpg.
    apt-get install -y ca-certificates gpg &&
        /usr/lib/apt/apt-helper download-file \
            https://update.code.visualstudio.com/latest/linux-deb-arm64/stable "$STATE/code.deb" &&
        apt-get install -y "$STATE/code.deb"
    local r=$?
    rm -f "$STATE/code.deb"
    return $r
}

install_apps() {  # Problems with one app don't stop the others
    local app failed=()
    for app in "${APPS[@]}"; do
        echo
        echo ">>> Installing $app ..."
        case "$app" in
            firefox)     apt-get install -y firefox-esr && setup_firefox ;;
            chromium)    apt-get install -y chromium && setup_chromium ;;
            vscode)      install_vscode ;;
            libreoffice) apt-get install -y libreoffice-writer libreoffice-calc libreoffice-impress libreoffice-gtk3 ;;
            vlc)         apt-get install -y vlc ;;
            gimp)        apt-get install -y gimp ;;
            devtools)    apt-get install -y git build-essential python3-pip python3-venv curl wget ;;
            handy)       apt-get install -y xarchiver zip unzip p7zip-full atril ristretto mousepad htop fonts-noto-color-emoji ;;
        esac || failed+=("$app")
    done
    if [ ${#failed[@]} -gt 0 ]; then
        echo
        echo ">>> Could not install: ${failed[*]}"
        echo ">>> To try again, run in Termux: ./setup-desktop-debian12.sh --apps"
    fi
}

if [ "$1" = gpu ] || [ "$1" = apps ]; then
    [ "$1" = apps ] && choose_apps
    apt-get update || { echo "apt update failed"; exit 1; }
    if [ "$1" = apps ]; then install_apps; else install_gpu_driver; fi && touch "$STATE/ok"
    exit
fi

echo
echo "=========== Choose a desktop environment ==========="
echo "  1) XFCE        (recommended - light, works best in proot)"
echo "  2) LXQt        (very light, Qt based)"
echo "  3) LXDE        (lightest)"
echo "  4) MATE        (classic GNOME 2 style)"
echo "  5) KDE Plasma  (heavy, slowest to install/run)"
echo "  6) Cinnamon    (Linux Mint style, heavy, software-rendered)"
echo "  7) Ubuntu-style GNOME  (GNOME + Yaru theme + left dock,"
echo "                          heaviest, experimental in proot)"
echo "  8) Budgie      (modern and simple, GNOME based, heavy)"
echo "  9) Enlightenment (very light, unique look)"
echo "  -------- Lightweight window managers --------"
echo " 10) Openbox     (right-click menu + tint2 taskbar)"
echo " 11) IceWM       (classic Windows style, start menu)"
echo " 12) Fluxbox     (minimal, right-click menu)"
echo " 13) i3          (tiling, keyboard driven)"
echo " 14) Window Maker (retro NeXTSTEP style)"
echo "===================================================="
while true; do
    read -rp "Enter choice [1-14]: " c
    case "$c" in
        1) NAME="XFCE";       PKGS="xfce4 xfce4-goodies xfce4-terminal"; SESSION="startxfce4" ;;
        2) NAME="LXQt";       PKGS="lxqt-core qterminal";                SESSION="startlxqt" ;;
        3) NAME="LXDE";       PKGS="lxde-core lxterminal";               SESSION="startlxde" ;;
        4) NAME="MATE";       PKGS="mate-desktop-environment-core mate-terminal"; SESSION="mate-session" ;;
        5) NAME="KDE Plasma"; PKGS="kde-plasma-desktop konsole";         SESSION="startplasma-x11" ;;
        6) NAME="Cinnamon";   PKGS="cinnamon-core gnome-terminal";       SESSION="cinnamon-session" ;;
        7) NAME="Ubuntu-style GNOME"
           PKGS="gnome-core gnome-tweaks gnome-shell-extension-dashtodock gnome-shell-extension-appindicator yaru-theme-gtk yaru-theme-icon yaru-theme-gnome-shell yaru-theme-sound"
           SESSION="env XDG_SESSION_TYPE=x11 XDG_CURRENT_DESKTOP=GNOME gnome-session --builtin" ;;
        8) NAME="Budgie";     PKGS="budgie-desktop gnome-terminal";      SESSION="budgie-desktop" ;;
        9) NAME="Enlightenment"; PKGS="enlightenment terminology";       SESSION="enlightenment_start" ;;
        10) NAME="Openbox";   PKGS="openbox obconf tint2 menu lxterminal pcmanfm"; SESSION="openbox-session" ;;
        11) NAME="IceWM";     PKGS="icewm lxterminal pcmanfm";           SESSION="icewm-session" ;;
        12) NAME="Fluxbox";   PKGS="fluxbox menu lxterminal pcmanfm";    SESSION="startfluxbox" ;;
        13) NAME="i3";        PKGS="i3 lxterminal";                      SESSION="i3" ;;
        14) NAME="Window Maker"; PKGS="wmaker menu lxterminal";          SESSION="wmaker" ;;
        *) echo "Invalid choice"; continue ;;
    esac
    break
done

# Alacarte (menu editor) for the full desktops, whose menus read standard
# app shortcuts. Window managers (10-14) use their own menu files, so skip.
[ "$c" -le 9 ] && PKGS="$PKGS alacarte"

choose_apps

echo
echo ">>> Installing $NAME ..."
apt-get update || { echo "apt update failed"; exit 1; }
# start.sh uses en_US.UTF-8, so generate that locale first (avoids locale warnings)
apt-get install -y locales
sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
locale-gen
apt-get install -y sudo dbus-x11 tigervnc-standalone-server tigervnc-common \
    xfonts-base fonts-dejavu-core libgl1-mesa-dri dbus x11-utils xdg-user-dirs $PKGS || { echo "Install failed"; exit 1; }

install_gpu_driver
install_apps

# Budgie runs through gnome-session: use its session file if present, so the
# proot-safe copy (made by desktop-prep) can be used
if [ "$c" = 8 ]; then
    BS=$(ls /usr/share/gnome-session/sessions/ 2>/dev/null | grep -i '^budgie.*\.session$' | head -1)
    [ -n "$BS" ] && SESSION="env XDG_SESSION_TYPE=x11 XDG_CURRENT_DESKTOP=Budgie:GNOME gnome-session --builtin --session=${BS%.session}"
fi
# Openbox: start the tint2 taskbar with it
if [ "$c" = 10 ]; then
    grep -qs '^tint2' /etc/xdg/openbox/autostart || echo 'tint2 &' >> /etc/xdg/openbox/autostart
fi

# LXDE: its password helper needs a login service (logind) that can't run here, and
# shows "No session for pid" at every start. Replace it with a command that does nothing.
if [ "$c" = 3 ]; then
    dpkg-divert --local --rename --add /usr/bin/lxpolkit >/dev/null && ln -sf /bin/true /usr/bin/lxpolkit
fi

echo "$SESSION" > "$STATE/session"
echo "$NAME"    > "$STATE/de_name"

# Ubuntu look: system-wide GNOME defaults (Yaru theme, dock on the left,
# app indicators, minimize/maximize buttons). Users can still change them.
if [ "$c" = 7 ]; then
    mkdir -p /etc/dconf/profile /etc/dconf/db/local.d
    printf 'user-db:user\nsystem-db:local\n' > /etc/dconf/profile/user
    cat > /etc/dconf/db/local.d/00-ubuntu-look <<'DCONF'
[org/gnome/shell]
enabled-extensions=['dash-to-dock@micxgx.gmail.com', 'appindicatorsupport@rgcjonas.gmail.com']
favorite-apps=['org.gnome.Nautilus.desktop', 'org.gnome.Terminal.desktop', 'org.gnome.Settings.desktop']

[org/gnome/shell/extensions/dash-to-dock]
dock-position='LEFT'
disable-overview-on-startup=true
extend-height=true
dock-fixed=true
dash-max-icon-size=40
show-trash=true
click-action='minimize'

[org/gnome/desktop/interface]
gtk-theme='Yaru'
icon-theme='Yaru'
cursor-theme='Yaru'
color-scheme='prefer-light'
enable-animations=false

[org/gnome/desktop/wm/preferences]
button-layout=':minimize,maximize,close'

[org/gnome/desktop/sound]
theme-name='Yaru'
DCONF
    dconf update
fi

# Make sudo usable inside proot
chown root:root /usr/bin/sudo && chmod 4755 /usr/bin/sudo
grep -q "$(hostname)" /etc/hosts 2>/dev/null || echo "127.0.0.1 $(hostname)" >> /etc/hosts

create_user() {
    local u
    while true; do
        read -rp "Username (lowercase): " u
        if [[ ! "$u" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
            echo "Invalid username. Use lowercase letters, digits, _ or -."; continue
        fi
        if grep -qx "$u" "$STATE/users" 2>/dev/null; then
            echo "Already added in this session."; continue
        fi
        break
    done

    if id "$u" &>/dev/null; then
        echo "User '$u' already exists - adding to sudo group and reusing."
    else
        useradd -m -s /bin/bash "$u" || { echo "useradd failed"; return 1; }
        echo "Set a password for $u:"
        until passwd "$u"; do echo "Try again."; done
    fi

    usermod -aG sudo,audio,video "$u" 2>/dev/null || usermod -aG sudo "$u"

    if ask_yn "Allow '$u' to use sudo WITHOUT a password?" n; then
        echo "$u ALL=(ALL:ALL) NOPASSWD:ALL" > "/etc/sudoers.d/$u"
    else
        echo "$u ALL=(ALL:ALL) ALL" > "/etc/sudoers.d/$u"
    fi
    chmod 440 "/etc/sudoers.d/$u"
    visudo -cf "/etc/sudoers.d/$u" >/dev/null || { echo "sudoers error, removing"; rm -f "/etc/sudoers.d/$u"; }

    # Mount points used by the generated start scripts
    mkdir -p "/home/$u/sdcard" "/home/$u/termux"
    chown "$u:$u" "/home/$u/sdcard" "/home/$u/termux"

    echo "$u" >> "$STATE/users"
    echo ">>> User '$u' created with sudo access."
}

echo
if ask_yn "Do you want to create a user?" y; then
    create_user
    while ask_yn "Do you want to add another user?" n; do
        create_user
    done
fi
echo ">>> Debian side done."
INNER

# ------------------------------------------------------------------
# Only add apps or the GPU driver:  setup-desktop-debian12.sh --apps | --gpu
# ------------------------------------------------------------------
if [ "$1" = --gpu ] || [ "$1" = --apps ]; then
    [ -s "$RFSML/etc/desktop-session" ] || { echo "Install a desktop first: ./setup-desktop-debian12.sh"; exit 1; }
    ./start.sh "bash /root/.de-setup/inner.sh ${1#--}"
    [ -f "$STATE_DIR/ok" ]; r=$?
    rm -rf "$STATE_DIR"
    [ $r = 0 ] && write_helpers && echo "Done. If a desktop is running, restart it."
    exit $r
fi

# ------------------------------------------------------------------
# 1. Run ./start.sh with the inner script
# ------------------------------------------------------------------
echo ">>> Starting Debian via ./start.sh ..."
./start.sh "bash /root/.de-setup/inner.sh"

if [ ! -f "$STATE_DIR/session" ]; then
    echo "Desktop installation did not finish. Nothing generated."
    exit 1
fi
SESSION=$(cat "$STATE_DIR/session")
DE_NAME=$(cat "$STATE_DIR/de_name")

if [ ! -s "$STATE_DIR/users" ]; then
    echo "$DE_NAME installed. No users created, so no start scripts generated."
    rm -rf "$STATE_DIR"
    exit 0
fi

# ------------------------------------------------------------------
# 2. Helpers inside Debian + per-user scripts
# ------------------------------------------------------------------
write_helpers
echo "$SESSION" > "$RFSML/etc/desktop-session"

GENERATED=()
while read -r U; do
    [ -n "$U" ] && gen_user_scripts "$U"
done < "$STATE_DIR/users"
FIRST_USER=$(head -1 "$STATE_DIR/users")
rm -rf "$STATE_DIR"

write_check_script

echo
echo "================ Done ================"
echo "Desktop: $DE_NAME"
echo "Generated scripts:"
for f in "${GENERATED[@]}" check-desktop.sh; do echo "  ./$f"; done
echo "======================================"
echo
echo ">>> Checking VNC and X11 ..."
./check-desktop.sh "$FIRST_USER"
echo
echo "X11 : ./start-x11-<user>.sh"
echo "VNC : ./start-vnc-<user>.sh [1280x720] [local], then connect to the address it shows"
echo "      (devices on the same Wi-Fi can connect too, unless you add 'local')"
echo "GPU : used by X11 if it works. Change it inside Debian with: sudo desktop-gpu"
echo
echo "Security: Firefox, Chromium and VS Code run without their security sandbox, which"
echo "can't work here. A harmful website could reach your files in Debian, so be careful"
echo "with sites you don't trust."
echo
echo "More apps: ./setup-desktop-debian12.sh --apps"
