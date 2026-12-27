install_firefox() {
    apt-get install -y firefox-esr && setup_firefox /etc/firefox-esr /usr/lib/firefox-esr
}

CHROMIUM="Chromium"
install_chromium() {
    apt-get install -y chromium || return
    echo 'export CHROMIUM_FLAGS="$CHROMIUM_FLAGS --no-sandbox"' > /etc/chromium.d/no-sandbox
    mkdir -p /etc/chromium/policies/managed
    echo '{ "CommandLineFlagSecurityWarningsEnabled": false }' > /etc/chromium/policies/managed/no-sandbox.json
}
