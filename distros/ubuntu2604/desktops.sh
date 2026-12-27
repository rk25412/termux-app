# Not in this list, since they no longer run on X11: GNOME (since version 50) and Budgie (since 10.10)
echo
echo "=========== Choose a desktop environment ==========="
echo "  1) XFCE        (recommended - light, works best in proot)"
echo "  2) Ubuntu-style XFCE  (XFCE + Yaru theme + left dock)"
echo "  3) LXQt        (very light, Qt based)"
echo "  4) LXDE        (lightest)"
echo "  5) MATE        (classic GNOME 2 style)"
echo "  6) KDE Plasma  (heavy, slowest to install/run)"
echo "  7) Cinnamon    (Linux Mint style, heavy, software-rendered)"
echo "  8) Enlightenment (very light, unique look)"
echo "  -------- Lightweight window managers --------"
echo "  9) Openbox     (right-click menu + tint2 taskbar)"
echo " 10) IceWM       (classic Windows style, start menu)"
echo " 11) Fluxbox     (minimal, right-click menu)"
echo " 12) i3          (tiling, keyboard driven)"
echo " 13) Window Maker (retro NeXTSTEP style)"
echo "===================================================="
LOOK=/etc/xdg/xdg-ubuntu-xfce
while true; do
    read -rp "Enter choice [1-13]: " c
    case "$c" in
        1) NAME="XFCE";       PKGS="xfce4 xfce4-goodies xfce4-terminal"; SESSION="startxfce4" ;;
        2) NAME="Ubuntu-style XFCE"
           PKGS="xfce4 xfce4-goodies xfce4-terminal yaru-theme-gtk yaru-theme-icon yaru-theme-sound fonts-ubuntu ubuntu-wallpapers"
           SESSION="env XDG_CONFIG_DIRS=$LOOK:/etc/xdg startxfce4" ;;
        3) NAME="LXQt";       PKGS="lxqt-core qterminal openbox";        SESSION="startlxqt" ;;
        4) NAME="LXDE";       PKGS="lxde-core lxterminal";               SESSION="startlxde" ;;
        5) NAME="MATE";       PKGS="mate-desktop-environment-core mate-terminal"; SESSION="mate-session" ;;
        6) NAME="KDE Plasma"; PKGS="kde-plasma-desktop plasma-session-x11 kwin-x11 konsole"; SESSION="startplasma-x11" ;;
        7) NAME="Cinnamon";   PKGS="cinnamon-core gnome-terminal";       SESSION="cinnamon-session" ;;
        8) NAME="Enlightenment"; PKGS="enlightenment terminology";       SESSION="enlightenment_start" ;;
        9) NAME="Openbox";    PKGS="openbox obconf tint2 menu lxterminal pcmanfm"; SESSION="openbox-session" ;;
        10) NAME="IceWM";     PKGS="icewm lxterminal pcmanfm";           SESSION="icewm-session" ;;
        11) NAME="Fluxbox";   PKGS="fluxbox menu lxterminal pcmanfm";    SESSION="startfluxbox" ;;
        12) NAME="i3";        PKGS="i3 lxterminal";                      SESSION="i3" ;;
        13) NAME="Window Maker"; PKGS="wmaker menu lxterminal";          SESSION="wmaker" ;;
        *) echo "Invalid choice"; continue ;;
    esac
    break
done

# Ubuntu look for XFCE: Yaru theme, Ubuntu fonts and wallpaper, dock on the left. These are
# only defaults in a folder of their own, so users can still change them.
setup_look() {
    [ "$NAME" = "Ubuntu-style XFCE" ] || return
    local X=$LOOK/xfce4/xfconf/xfce-perchannel-xml m
    mkdir -p "$X" "$LOOK/xfce4/panel"
    sed -e '/"ThemeName"/s/value="[^"]*"/value="Yaru"/' \
        -e '/"IconThemeName"/s/value="[^"]*"/value="Yaru"/' \
        -e '/"SoundThemeName"/s/value="[^"]*"/value="Yaru"/' \
        -e '/"CursorThemeName"/s/value="[^"]*"/value="Yaru"/' \
        -e '/"FontName"/s/value="[^"]*"/value="Ubuntu Sans 11"/' \
        -e '/"MonospaceFontName"/s/value="[^"]*"/value="Ubuntu Sans Mono 11"/' \
        /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml > "$X/xsettings.xml"
    cat > "$X/xfwm4.xml" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="Yaru"/>
    <property name="title_font" type="string" value="Ubuntu Sans Bold 11"/>
    <property name="button_layout" type="string" value="|HMC"/>
  </property>
</channel>
XML
    {   # The X11 screen of the app is called "screen", the one of VNC "VNC-0"
        echo '<?xml version="1.0" encoding="UTF-8"?>'
        echo '<channel name="xfce4-desktop" version="1.0">'
        echo '  <property name="backdrop" type="empty"><property name="screen0" type="empty">'
        for m in screen VNC-0; do
            echo "    <property name=\"monitor$m\" type=\"empty\"><property name=\"workspace0\" type=\"empty\">"
            echo '      <property name="image-style" type="int" value="5"/>'
            echo '      <property name="last-image" type="string" value="/usr/share/backgrounds/warty-final-ubuntu.png"/>'
            echo '    </property></property>'
        done
        echo '  </property></property>'
        echo '</channel>'
    } > "$X/xfce4-desktop.xml"
    cat > "$LOOK/xfce4/panel/default.xml" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-panel" version="1.0">
  <property name="configver" type="int" value="2"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <value type="int" value="2"/>
    <property name="dark-mode" type="bool" value="true"/>
    <property name="panel-1" type="empty">
      <property name="position" type="string" value="p=6;x=0;y=0"/>
      <property name="length" type="uint" value="100"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="icon-size" type="uint" value="16"/>
      <property name="size" type="uint" value="28"/>
      <property name="plugin-ids" type="array">
        <value type="int" value="1"/>
        <value type="int" value="2"/>
        <value type="int" value="3"/>
        <value type="int" value="4"/>
        <value type="int" value="5"/>
        <value type="int" value="6"/>
      </property>
    </property>
    <property name="panel-2" type="empty">
      <property name="mode" type="uint" value="1"/>
      <property name="position" type="string" value="p=7;x=0;y=0"/>
      <property name="length" type="uint" value="90"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="size" type="uint" value="52"/>
      <property name="plugin-ids" type="array">
        <value type="int" value="11"/>
        <value type="int" value="12"/>
        <value type="int" value="13"/>
        <value type="int" value="14"/>
        <value type="int" value="15"/>
        <value type="int" value="16"/>
      </property>
    </property>
  </property>
  <property name="plugins" type="empty">
    <property name="plugin-1" type="string" value="applicationsmenu"/>
    <property name="plugin-2" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-3" type="string" value="systray">
      <property name="square-icons" type="bool" value="true"/>
    </property>
    <property name="plugin-4" type="string" value="pulseaudio"/>
    <property name="plugin-5" type="string" value="clock"/>
    <property name="plugin-6" type="string" value="actions"/>
    <property name="plugin-11" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="xfce4-web-browser.desktop"/>
      </property>
    </property>
    <property name="plugin-12" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="xfce4-file-manager.desktop"/>
      </property>
    </property>
    <property name="plugin-13" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="xfce4-terminal-emulator.desktop"/>
      </property>
    </property>
    <property name="plugin-14" type="string" value="tasklist">
      <property name="show-labels" type="bool" value="false"/>
      <property name="grouping" type="uint" value="1"/>
    </property>
    <property name="plugin-15" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-16" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="xfce4-appfinder.desktop"/>
      </property>
    </property>
  </property>
</channel>
XML
}
