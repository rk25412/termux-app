# Ubuntu's own Firefox and Chromium packages need snap, which can't run in proot. So Firefox
# comes from Mozilla, and Google Chrome replaces Chromium.
add_firefox_repo() {
    # The key is 35BAA0B33E9EB396F59CA838C0BA5CE6DC6315A3, from packages.mozilla.org
    cat > /etc/apt/sources.list.d/mozilla.sources <<'SOURCES'
Types: deb
URIs: https://packages.mozilla.org/apt
Suites: mozilla
Components: main
Architectures: arm64
Signed-By:
 -----BEGIN PGP PUBLIC KEY BLOCK-----
 .
 xsBNBGCRt7MBCADkYJHHQQoL6tKrW/LbmfR9ljz7ib2aWno4JO3VKQvLwjyUMPpq
 /SXXMOnx8jXwgWizpPxQYDRJ0SQXS9ULJ1hXRL/OgMnZAYvYDeV2jBnKsAIEdiG/
 e1qm8P4W9qpWJc+hNq7FOT13RzGWRx57SdLWSXo0KeY38r9lvjjOmT/cuOcmjwlD
 T9XYf/RSO+yJ/AsyMdAr+ZbDeQUd9HYJiPdI04lGaGM02MjDMnx+monc+y54t+Z+
 ry1WtQdzoQt9dHlIPlV1tR+xV5DHHsejCZxu9TWzzSlL5wfBBeEz7R/OIzivGJpW
 QdJzd+2QDXSRg9q2XYWP5ZVtSgjVVJjNlb6ZABEBAAHNVEFydGlmYWN0IFJlZ2lz
 dHJ5IFJlcG9zaXRvcnkgU2lnbmVyIDxhcnRpZmFjdC1yZWdpc3RyeS1yZXBvc2l0
 b3J5LXNpZ25lckBnb29nbGUuY29tPsLAjgQTAQoAOBYhBDW6oLM+nrOW9ZyoOMC6
 XObcYxWjBQJgkbezAhsDBQsJCAcCBhUKCQgLAgQWAgMBAh4BAheAAAoJEMC6XObc
 YxWj+igIAMFh6DrAYMeq9sbZ1ZG6oAMrinUheGQbEqe76nIDQNsZnhDwZ2wWqgVC
 7DgOMqlhQmOmzm7M6Nzmq2dvPwq3xC2OeI9fQyzjT72deBTzLP7PJok9PJFOMdLf
 ILSsUnmMsheQt4DUO0jYAX2KUuWOIXXJaZ319QyoRNBPYa5qz7qXS7wHLOY89IDq
 fHt6Aud8ER5zhyOyhytcYMeaGC1g1IKWmgewnhEq02FantMJGlmmFi2eA0EPD02G
 C3742QGqRxLwjWsm5/TpyuU24EYKRGCRm7QdVIo3ugFSetKrn0byOxWGBvtu4fH8
 XWvZkRT+u+yzH1s5yFYBqc2JTrrJvRU=
 =QnvN
 -----END PGP PUBLIC KEY BLOCK-----
SOURCES
}
install_firefox() {
    apt-get install -y ca-certificates && add_firefox_repo && apt-get update &&
        apt-get install -y firefox && setup_firefox /usr/lib/firefox/defaults/pref /usr/lib/firefox
}

CHROMIUM="Google Chrome"
get_chrome() {
    /usr/lib/apt/apt-helper download-file \
        https://dl.google.com/linux/direct/google-chrome-stable_current_arm64.deb "$1"
}
install_chromium() {
    if ! dpkg -s google-chrome-stable >/dev/null 2>&1; then
        # The package adds Google's repository, so "apt upgrade" updates it
        apt-get install -y ca-certificates && get_chrome "$STATE/chrome.deb" &&
            apt-get install -y "$STATE/chrome.deb"
        local r=$?
        rm -f "$STATE/chrome.deb"
        [ $r = 0 ] || return $r
    fi
    # Chrome has no settings file for options. This keeps its start command when Chrome is updated.
    dpkg-divert --local --rename --add /usr/bin/google-chrome-stable >/dev/null || return
    printf '#!/bin/sh\nexec /opt/google/chrome/google-chrome --no-sandbox "$@"\n' > /usr/bin/google-chrome-stable
    chmod 755 /usr/bin/google-chrome-stable
    mkdir -p /etc/opt/chrome/policies/managed
    echo '{ "CommandLineFlagSecurityWarningsEnabled": false }' > /etc/opt/chrome/policies/managed/no-sandbox.json
}
