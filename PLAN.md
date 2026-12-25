# Debian 12 app with built-in X11: plan

**Goal:** one arm64 APK, installed as `termux.debian12` alongside normal Termux. It unpacks Debian on first launch, runs the desktop script, and shows the desktop in its own X11 screen.

**How to use this file:** tick a box (`- [x]`) only when the step is finished and checked. A phase is complete when its "Done when" box is ticked. Each step is marked **(Ravi)**, **(Claude)** or **(both)**.

## Progress

- [x] Debian package
- [x] Phase 0: Setup
- [ ] Phase 1: Rebuild the Termux packages
- [ ] Phase 2: Rename the app
- [ ] Phase 3: Bundle Debian
- [ ] Phase 4: Build in Termux:X11
- [ ] Phase 5: Finish and release

## Debian package (done)

- [x] Build a slim Debian 12.15 rootfs with `nano`, `openssh` and `ca-certificates` (18.8 MB)
- [x] Include `start.sh` and `setup-desktop-debian12.sh`
- [x] Remove SSH host keys, shell history, caches and logs
- [x] Test `start.sh` and `apt` on the phone
- [x] Test the desktop script: XFCE runs in Termux:X11, and the VNC server accepts connections

Files: `data/debian12-rootfs.tar.xz`, `data/setup-desktop-debian12.sh`

SHA-256 of the tarball: `1c90667607003d8df7d6b3651cf02ea6bd0bcc63f0f71f991c6b6baefc509d99`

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
- [ ] Build the full bootstrap, adding `proot`, `openssh`, `pulseaudio` and `xkeyboard-config` (Claude)
- [ ] Publish `bootstrap-aarch64.zip` as a release on the fork, with its SHA-256 (Claude)
- [ ] **Done when:** no file in the zip contains `/data/data/com.termux/`

## Phase 2: Rename the app

The Java code and namespace stay under `com.termux`.

- [x] Create a branch for the rename (Claude)
- [x] Set `applicationId`, `TERMUX_PACKAGE_NAME` and the app name in `app/build.gradle` (Claude)
- [x] Update `TermuxConstants.java` (Claude)
- [x] Keep Java class names under `com.termux.app` where `TermuxConstants` builds them from the package name (Claude)
- [x] Update `strings.xml` in `app` and `termux-shared` (Claude)
- [x] Update `shortcuts.xml` and the preferences XML files (Claude)
- [ ] Use the new bootstrap and checksum instead of the official download (Claude)
- [x] Build for arm64 only (Claude)
- [ ] **Done when:** the app installs next to ZeroTermux, and `bash`, `proot` and `ssh` run

## Phase 3: Bundle Debian

- [ ] Put the Debian tarball in the APK (Claude)
- [ ] Unpack it after the bootstrap step in `TermuxInstaller.java`, with a progress message (Claude)
- [ ] Generate SSH host keys on first launch (Claude)
- [ ] Never overwrite an existing Debian when the app updates (Claude)
- [ ] Change the `com.termux` paths in `start.sh` and the desktop script (Claude)
- [ ] Fix the false `sudo-group` failure in the desktop script's self-test (Claude)
- [ ] Make `pkg install` explain that it isn't supported, since the official repos only have `com.termux` packages (Claude)
- [ ] Repack the tarball and update its SHA-256 in this file (Claude)
- [ ] **Done when:** a fresh install reaches a Debian shell without downloading anything

## Phase 4: Build in Termux:X11

- [ ] Create a separate branch (Claude)
- [ ] Add the `lorie` and `shell-loader` modules from [termux-x11](https://github.com/termux/termux-x11), pinned to one commit (Claude)
- [ ] Raise `minSdkVersion` from 21 to 24 (Claude)
- [ ] Align the Android Gradle Plugin versions: 8.13.2 here, 9.3.1 upstream (Claude)
- [ ] Merge the `LorieApp` startup code into `TermuxApplication` (Claude)
- [ ] Build the `termux-x11` launcher for the new package name (Claude)
- [ ] Make the desktop script open the built-in X11 screen instead of installing packages with `pkg` (Claude)
- [ ] **Done when:** `./start-x11-<user>.sh` shows XFCE without the separate Termux:X11 app

## Phase 5: Finish and release

- [ ] Add "Install desktop" and "Start desktop" buttons (Claude)
- [ ] Create a private signing key and back it up (Ravi). The project's current key is public, so don't use it for releases.

Test on the phone (both):

- [ ] Fresh install
- [ ] App update keeps the existing Debian
- [ ] Desktop in the built-in X11 screen
- [ ] Desktop over VNC
- [ ] Sound
- [ ] SSH
- [ ] Low storage shows a clear error

Release:

- [ ] Document the battery and "phantom process" settings (Claude)
- [ ] Publish the APK and source on GitHub, as GPLv3 requires (Ravi)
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
