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
// Written by @SETUP_SCRIPT@
pref("security.sandbox.content.level", 0);
pref("general.config.filename", "no-sandbox.cfg");
pref("general.config.obscure_value", 0);
pref("general.config.sandbox_enabled", false);
JS
    # Firefox has no setting to hide the warning. The first line of this file is always ignored.
    cat > /usr/lib/firefox-esr/no-sandbox.cfg <<'JS'
// Written by @SETUP_SCRIPT@
try {
  const { SandboxUtils } = ChromeUtils.importESModule("resource://gre/modules/SandboxUtils.sys.mjs");
  SandboxUtils.maybeWarnAboutDisabledContentSandbox = () => {};
  SandboxUtils.maybeWarnAboutMissingUserNamespaces = () => {};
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
        echo ">>> To try again, run in Termux: ./@SETUP_SCRIPT@ --apps"
    fi
}
