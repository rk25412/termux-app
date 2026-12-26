# Debian 12 app with built-in X11: plan

**Goal:** one arm64 APK, installed as `termux.debian12` alongside normal Termux. It unpacks Debian on first launch, runs the desktop script, and shows the desktop in its own X11 screen.

**How to use this file:** tick a box (`- [x]`) only when the step is finished and checked. A phase is complete when its "Done when" box is ticked. Each step is marked **(Ravi)**, **(Claude)** or **(both)**.

## Progress

- [x] Debian package
- [x] Phase 0: Setup
- [x] Phase 1: Rebuild the Termux packages
- [x] Phase 2: Rename the app
- [x] Phase 3: Bundle Debian
- [x] Phase 4: Build in Termux:X11
- [ ] Phase 5: Finish and release

## Debian package (done)

- [x] Build a slim Debian 12.15 rootfs with `nano`, `openssh` and `ca-certificates` (18.8 MB)
- [x] Include `start.sh` and `setup-desktop-debian12.sh`
- [x] Remove SSH host keys, shell history, caches and logs
- [x] Test `start.sh` and `apt` on the phone
- [x] Test the desktop script: XFCE runs in Termux:X11, and the VNC server accepts connections

Files: these were in `data/`. The system is now in the release `rootfs-debian12-v1`, and the scripts are made from `distros/shared` and `distros/debian12`.

SHA-256 of the tarball: `4f5bbe0fecb817aee9e45064d585717694890550badd63733f1d2c91eab4fc26`

## Phase 0: Setup

- [x] Confirm the final package name, `termux.debian12` (Ravi). Changing it later means rebuilding everything.
- [x] Fork [termux-packages](https://github.com/termux/termux-packages) and enable Actions on the fork (Ravi)
- [x] Install NDK `29.0.14206865` in Android Studio: SDK Manager > SDK Tools > Show Package Details (Ravi)
- [x] Commit the two files in `data/` (Ravi)

## Phase 1: Rebuild the Termux packages

Runs on GitHub Actions, in the `termux-packages` fork.

- [x] Set `TERMUX_APP__PACKAGE_NAME="termux.debian12"` in `scripts/properties.sh` (Claude)
- [x] Write an arm64 build workflow (Claude)
- [x] Trial build of `bash` and `proot` only (Claude)
- [x] Make `termux-tools` use the new package name (Claude)
- [x] Prepare the full build: package filter, bootstrap check and release step (Claude)
- [x] Build the full bootstrap, adding `proot`, `openssh`, `pulseaudio` and `xkeyboard-config` (Claude)
- [x] Publish `bootstrap-aarch64.zip` as a release on the fork, with its SHA-256 (Claude)
- [x] **Done when:** no file in the zip contains `/data/data/com.termux/`

## Phase 2: Rename the app

The Java code and namespace stay under `com.termux`.

- [x] Create a branch for the rename (Claude)
- [x] Set `applicationId`, `TERMUX_PACKAGE_NAME` and the app name in `app/build.gradle` (Claude)
- [x] Update `TermuxConstants.java` (Claude)
- [x] Keep Java class names under `com.termux.app` where `TermuxConstants` builds them from the package name (Claude)
- [x] Update `strings.xml` in `app` and `termux-shared` (Claude)
- [x] Update `shortcuts.xml` and the preferences XML files (Claude)
- [x] Use the new bootstrap and checksum instead of the official download (Claude)
- [x] Build for arm64 only (Claude)
- [x] **Done when:** the app installs next to ZeroTermux, and `bash`, `proot` and `ssh` run

## Phase 3: Bundle Debian

- [x] Put the Debian tarball in the APK (Claude)
- [x] Unpack it after the bootstrap step, with a progress message, in `DebianInstaller.java` (Claude)
- [x] Generate SSH host keys on first launch (Claude)
- [x] Never overwrite an existing Debian when the app updates (Claude)
- [x] Change the `com.termux` paths in `start.sh` and the desktop script (Claude)
- [x] Fix the false `sudo-group` failure in the desktop script's self-test (Claude)
- [x] Make `pkg install` explain that it isn't supported, since the official repos only have `com.termux` packages (Claude)
- [x] Repack the tarball and update its SHA-256 in this file (Claude)
- [x] **Done when:** a fresh install reaches a Debian shell without downloading anything

## Phase 4: Build in Termux:X11

- [x] Create a separate branch, `termux-debian12-x11` (Claude)
- [x] Add the `lorie` module from [termux-x11](https://github.com/termux/termux-x11) as an unmodified submodule, pinned to one commit (Claude)
- [x] Raise `minSdkVersion` from 21 to 24 (Claude)
- [x] Check that the module builds with our Android Gradle Plugin, 8.13.2 (Claude)
- [x] Merge the `LorieApp` startup code into `TermuxApplication` (Claude)
- [x] Add a `termux-x11` launcher script that the app installs and updates (Claude)
- [x] Make the desktop script open the built-in X11 screen (Claude)
- [x] Make Debian follow the time zone of the phone, in `start.sh` (Claude)
- [x] Repack the tarball with the new desktop script and update its SHA-256 in this file (Claude)
- [x] **Done when:** `./start-x11-<user>.sh` shows XFCE without the separate Termux:X11 app

## Phase 5: Finish and release

- [x] Ask for the user and interface (command line, X11 or VNC) when a session starts, with an entry to set up the desktop (Claude)
- [x] Choose the signing key (Ravi): the public key in `app/testkey_untrusted.jks`. Anyone can sign an update with it, so only install APKs from our own releases page.
- [x] Add `scripts/build-release.sh`, which builds the signed APK (Claude)

Test on the phone (both):

- [x] Fresh install
- [x] App update keeps the existing Debian
- [x] Desktop in the built-in X11 screen
- [x] Desktop over VNC
- [ ] Sound
- [x] SSH
- [ ] Low storage shows a clear error

Release:

- [x] Document the battery and "phantom process" settings in `docs/background-settings.md` (Claude)
- [x] Publish the APK and source on GitHub, as GPLv3 requires: [debian12-v0.118.0](https://github.com/rk25412/termux-app/releases/tag/debian12-v0.118.0)
- [ ] **Done when:** the released APK installs and starts a desktop on a clean phone

## Risks

| Risk | Response |
|---|---|
| A package fails to build under the new name | Start with `bash` and `proot` before the full build |
| The build exceeds GitHub's 6-hour job limit | Split it into jobs and reuse finished packages |
| Merging Termux:X11 breaks the build | Keep it on its own branch, and use VNC until it works |
| Android kills background processes | Document the battery and "phantom process" settings |

## Known limits

- `pkg install` won't work without our own package repo. `apt` inside Debian works normally.
- Google Play isn't an option: the app must target SDK 28 to run programs from its data folder.
- arm64 phones only.
- The X11 screen can't capture system shortcuts of physical keyboards, such as Alt+Tab. That needs an accessibility service, which makes Play Protect block the install in some countries.
- LXDE: starting `lxterminal` from the **Run** window does nothing. Use the menu instead.
- Google Play Protect may block the install with "Unsafe app blocked", because the app targets SDK 28. Tap **More details > Install anyway**; **Got it** cancels the install. Put this in the release notes.

## Next

Debian 13 and Ubuntu apps, with GPU support: [PLAN-DISTROS.md](PLAN-DISTROS.md)
