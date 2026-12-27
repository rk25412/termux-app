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
        5) NAME="KDE Plasma"; PKGS="kde-plasma-desktop kwin-x11 konsole"; SESSION="startplasma-x11" ;;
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

# Ubuntu look: system-wide GNOME defaults (Yaru theme, dock on the left,
# app indicators, minimize/maximize buttons). Users can still change them.
setup_look() {
    [ "$NAME" = "Ubuntu-style GNOME" ] || return
    mkdir -p /etc/dconf/profile /etc/dconf/db/local.d
    printf 'user-db:user\nsystem-db:local\n' > /etc/dconf/profile/user
    cat > /etc/dconf/db/local.d/00-ubuntu-look <<'DCONF'
[org/gnome/shell]
enabled-extensions=['dash-to-dock@micxgx.gmail.com', 'ubuntu-appindicators@ubuntu.com']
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
}
