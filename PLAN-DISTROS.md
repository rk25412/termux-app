# Plan: Debian 13, Ubuntu 26.04 and Ubuntu 24.04 apps

Goal: three more apps like Debian 12, built from the same code, that can be installed side by side. Each has its own desktop setup script, and uses the phone's GPU where possible.

Tick a box when the step is done. The name in brackets is who does it. The finished Debian 12 work is in [PLAN.md](PLAN.md).

## Status

- [x] Phase 0: Decisions
- [x] Phase 1: Prove that the GPU works, in the current Debian 12 app
- [x] Phase 2: Make the distro a build setting
- [ ] Phase 3: Debian 13
- [ ] Phase 4: Ubuntu 26.04
- [ ] Phase 5: Ubuntu 24.04
- [ ] Phase 6: GPU support for Debian 12, and side-by-side tests
- [ ] Phase 7: Target a newer Android version, to remove the Play Protect warning (last, after the Ubuntu apps)

## The apps

| | Debian 12 (released) | Debian 13 | Ubuntu 26.04 LTS | Ubuntu 24.04 LTS |
|---|---|---|---|---|
| Package | `termux.debian12` | `termux.debian13` | `termux.ubuntu2604` | `termux.ubuntu2404` |
| Setup script | `setup-desktop-debian12.sh` | `setup-desktop-debian13.sh` | `setup-desktop-ubuntu2604.sh` | `setup-desktop-ubuntu2404.sh` |
| X11 display | `:0` | `:10` | `:20` | `:30` |
| VNC | `:1`, port 5901 | `:2`, port 5902 | `:3`, port 5903 | `:4`, port 5904 |
| Sound port | 4713 | 4714 | 4715 | 4716 |
| Termux SSH port | 8022 | 8023 | 8024 | 8025 |
| Own graphics driver needed | Yes | Yes | Yes | Yes |

The ports differ because all apps on a phone share them.

## Hardware acceleration

The desktop picks the first option that works on the phone. A setting can force one, or turn the GPU off.

| Option | Phones | How it works |
|---|---|---|
| 1. Turnip + Zink | Snapdragon (Adreno) | Programs in Linux use the GPU directly: Vulkan through Turnip, OpenGL through Zink |
| 2. VirGL | Others, such as Mali | A small server in the app passes OpenGL to Android's own driver. Slower than option 1, and no Vulkan |
| 3. Software | All | The processor draws everything, as now. Always works |

What we know (checked 2026-12-26):

- The test phone has an Adreno 830, and Android lets apps open its GPU device (`/dev/kgsl-3d0`).
- The Turnip drivers of Debian 13 and Ubuntu 26.04 can't use that device: they are built without Android's GPU interface (KGSL). We must build our own. Ubuntu 24.04 (Mesa 25.2) hasn't been checked, but we expect the same.
- The Debian 13 version (Mesa 25.0) doesn't know the Adreno 830 at all. Mesa 26.1 and newer do, but people still report problems on this GPU.
- The OpenGL drivers of Debian 13 and Ubuntu 26.04 already include Zink and VirGL. Still to check for Ubuntu 24.04.
- The project [mesa-for-android-container](https://github.com/lfdevs/mesa-for-android-container) maintains Mesa with patches for proot and Termux:X11. It lists the Adreno 830 as working in proot, and has builds for Debian 13, Ubuntu 24.04 and Ubuntu 26.04, but not Debian 12. We build it ourselves from a fixed commit.
- It can also run OpenGL directly on the Adreno GPU, without Zink. Phase 1 compares both ways.
- The current scripts turn the GPU off with `LIBGL_ALWAYS_SOFTWARE=1`.

Not possible or not planned:

- Video decoding on the GPU. Videos still use the processor.
- The GPU over VNC, at first. VNC stays on software drawing, unless tests show that it works well.

## Phase 0: Decisions

- [x] Choose the Ubuntu versions (Ravi): the last two LTS releases, 26.04 and 24.04. Ubuntu gives each LTS five years of standard updates: until 2031 for 26.04, and 2029 for 24.04.
- [x] Confirm the package names in the table (Ravi). Changing one later means rebuilding all its packages.
- [x] Confirm the signing key (Ravi): the same public key as Debian 12, unless you choose another

## Phase 1: Prove that the GPU works

Uses the Debian 12 app that is already on the phone, so we know what is possible before building three apps.

- [x] Write a GitHub workflow that builds Turnip with KGSL support on arm64 (Claude): `gpu-driver/` and `gpu_driver.yml`
- [x] Test Vulkan inside Debian with `vulkaninfo` and `vkcube` (both)
- [x] Test OpenGL with `glmark2`, both through Zink and directly on the GPU, in the built-in X11 screen (both). Needs Termux:X11 `f5870064` or newer: older versions crash as soon as a program uses the GPU
- [x] Find the fastest way to show the picture on the X11 screen without errors (Claude): Zink, with the fixed Termux:X11
- [x] Compare the speed with software drawing, and check that the picture is correct (both). See the results below
- [x] Test Firefox and one 3D program for 15 minutes each (both). The 3D program was `glmark2`, with all its scenes in a loop
- [x] Decide how to make Firefox work: its tabs crash in proot, unless the sandbox for tabs is off (Ravi). It is turned off automatically, and the setup script explains the risk
- [x] Build VirGL for the app and test it on the same phone (Claude): `virgl/build.sh`
- [x] **Done when:** we have measured results for options 1, 2 and 3, and know which to ship: Zink on Adreno phones, then VirGL, then software

Results on the Adreno 830 with XFCE (2026-12-26), `glmark2` in frames per second:

| Scene | Software | Zink | Directly on the GPU | VirGL (2026-12-27) |
|---|---|---|---|---|
| Terrain, 800x600 | 8 | 906 | 177 | 105 |
| Refraction, 800x600 | 16 | 1092 | 275 | 177 |
| Terrain, 1080x1900 | 5 | 371 | 135 | 34 |
| Refraction, 1080x1900 | 8 | 327 | 133 | 31 |

Zink was the fastest in every scene we ran. All scenes that `glmark2` can check drew correctly with both GPU modes.

15 minutes each with Zink, without a crash:

- Firefox with a WebGL page: 53 to 60 frames per second, against 19 with software drawing. The battery went from 32.8 to 33.7 °C. WebGL only starts with `webgl.force-enabled`.
- `glmark2` at 1080x1500: the battery went from 33.7 to 40.1 °C. Most scenes were up to 17% slower at the end, one was 24% slower.

Firefox's tabs crash with software drawing too, so it isn't caused by the GPU. `MOZ_DISABLE_CONTENT_SANDBOX=1` stops it, but then a harmful website that breaks into a tab can reach the user's files in Debian.

VirGL, on the same phone:

- The server must use the ANGLE that is part of Android (`--angle-system`). With Android's normal OpenGL driver, the Adreno driver crashed during `glmark2`. With ANGLE, all scenes that `glmark2` can check drew correctly.
- 10 minutes of Firefox with a WebGL page and `glmark2` at the same time: no crash, Firefox stayed at 60 frames per second, and the battery went from 31.1 to 36.2 °C.
- Chromium: WebGL at 60 frames per second, but it needs `--disable-gpu-rasterization`, or its text is unreadable. It also needs our patch 0017.
- Debian 12's own Mesa is enough. The newer Mesa from Debian's backports was not faster.
- `glxinfo` stops with an error, so the automatic GPU choice must check VirGL in another way.
- Not tested: VS Code, phones with another GPU such as Mali, and phones without ANGLE.

We can't test other GPUs without another phone.

## Phase 2: Make the distro a build setting

- [x] Add one settings file per app: package name, app name, distro, display and ports (Claude). They are in `distros/<app>/distro.properties`, and `./gradlew -Pdistro=<app>` or `scripts/build-release.sh <app>` builds that app.
- [x] Use it everywhere the name is fixed now: `app/build.gradle`, `TermuxConstants.java`, `strings.xml`, `shortcuts.xml`, `DebianInstaller`, `SessionChooser`, `BundledFiles` and the bundled scripts (Claude)
- [x] Give each app its own icon colour, so they are easy to tell apart (Claude)
- [x] Split the setup script into a shared part and one part per distro. The build joins them into one complete script for each app (Claude)
- [x] Move the Linux systems out of Git and into GitHub releases with a checksum, like the Termux packages. Each change now adds about 19 MB to the Git history (Claude)
- [x] Let the `termux-packages` workflow build for any of the package names (Claude). Pushing a tag such as `debian13-bootstrap-v1` there starts the build.
- [x] Let the release workflow build any of the apps from its tag, such as `debian13-v1.0.0` (Claude)
- [x] **Done when:** Debian 12 builds from the new settings, and updates the released app without losing data

## Phase 3: Debian 13

- [x] Build the Termux packages for `termux.debian13` (Claude). The last full build took a little over an hour on GitHub.
- [x] Write a workflow that builds the slim Debian 13 system on GitHub, instead of from a phone backup (Claude)
- [x] Write `setup-desktop-debian13.sh` with all 14 desktop choices (Claude). Debian 12 and 13 share it: only Budgie, the GNOME tray icons and Firefox needed changes
- [x] Fix the error message when Enlightenment starts. The fix is in the shared setup script, so all apps get it (Claude)
- [x] Fix the "Oh no! Something has gone wrong" screen when Budgie starts, also in the shared setup script (Claude). Tested on Debian 12. Debian 13 has a newer Budgie, so check it there
- [x] Add our graphics driver and the automatic GPU choice (Claude)
- [x] Build the app and install it next to Debian 12. The first start, `apt`, the time zone and the X11 server work (Claude)
- [x] Run the [test list](#test-list) (both)
  - [x] Desktop setup with Cinnamon, X11, VNC from the Mac, SSH on port 8023, `sudo`, sound server (not listened to), GPU chosen automatically
  - [x] Desktops of Debian 12 and 13 at the same time. Stopping one doesn't affect the other
  - [x] Budgie and Enlightenment start without their error messages (Ravi)
  - [x] XFCE on the GPU, with Firefox (Ravi)
  - [x] Installing an app update keeps the system, users and files
- [ ] Publish the release (Ravi approves)

## Phase 4: Ubuntu 26.04 LTS

**Paused on 2026-12-27 (Ravi's decision). Nothing is built or pushed until Ravi says to go on.** State:

- Termux packages: the build was cancelled. To start it again, push the tag `ubuntu2604-bootstrap-v1` of termux-packages again (delete it on GitHub first). GitHub had paused builds in that repository once because of heavy use; Ravi turned them back on
- Graphics driver: built and tested on GitHub (run 52075923623), not published, not tried on the phone
- Linux system: built, but its tests failed (run 52075923720). To fix:
  - Ubuntu's snap version of Firefox is still chosen over Mozilla's: the version rule in `rootfs/ubuntu-preferences` has no effect. Idea: block by origin (Ubuntu) instead
  - The developer tools can't be installed: Ubuntu's `build-essential` needs `coreutils-from-uutils` (the Rust core commands), which we block. Check on the phone whether the Rust commands really fail in proot, then decide
- Desktop setup script: written (`distros/ubuntu2604/desktops.sh`, `distros/shared/ubuntu/browsers.sh`), never run on a phone. GNOME and Budgie are left out: neither runs on X11 any more
- The Debian scripts share changed parts since commit b43319f6. Check them before the next Debian release

- [ ] Build the Termux packages for `termux.ubuntu2604` (Claude)
- [ ] Build the slim system from Ubuntu's official arm64 base image (Claude)
- [ ] Replace `sudo-rs` with the classic `sudo`. `sudo-rs` refuses to work in proot (Claude)
- [ ] Check the new Rust core commands, and switch to the GNU ones if they fail. `ls` is reported to break in proot (Claude)
- [ ] Install Firefox from Mozilla's own repository. Ubuntu's Firefox and Chromium packages need snap, which can't run here (Claude)
- [ ] Write `setup-desktop-ubuntu2604.sh` (Claude), with these changes from Debian:
  - Remove GNOME: since version 50 it no longer runs on X11
  - Remove Budgie, unless a test shows that its new version still runs on X11
  - Add `plasma-session-x11` for KDE Plasma
  - Offer XFCE with the Ubuntu theme (Yaru) instead of the Ubuntu-style GNOME
- [ ] Add our graphics driver, built for this version (Claude)
- [ ] If Budgie stays in the menu, check that its fix works here too (Claude)
- [ ] Check that the Enlightenment fix works here too: no error message about the "Enlightenment System Service" at the start (Claude)
- [ ] Build the app and run the [test list](#test-list) (both)
- [ ] Publish the release (Ravi approves)

## Phase 5: Ubuntu 24.04 LTS

Easier than 26.04: it still has the classic `sudo`, the GNU core commands, and GNOME 46, which can run on X11.

- [ ] Build the Termux packages for `termux.ubuntu2404` (Claude)
- [ ] Build the slim system from Ubuntu's official arm64 base image (Claude)
- [ ] Install Firefox from Mozilla's own repository, as on 26.04 (Claude)
- [ ] Write `setup-desktop-ubuntu2404.sh`, starting from the 26.04 script (Claude), with these differences:
  - Keep GNOME, with the same proot fixes as on Debian 12
  - Keep Budgie: this version (10.9) still runs on X11
  - KDE Plasma (5.27) doesn't need `plasma-session-x11`
- [ ] Check whether its OpenGL drivers include Zink and VirGL (Claude)
- [ ] Add our graphics driver, built for this version (Claude)
- [ ] Check that the Budgie fix works here too: no "Oh no! Something has gone wrong" screen at the start (Claude)
- [ ] Check that the Enlightenment fix works here too: no error message about the "Enlightenment System Service" at the start (Claude)
- [ ] Build the app and run the [test list](#test-list) (both)
- [ ] Publish the release (Ravi approves)

## Phase 6: Debian 12 update and side-by-side tests

- [x] Add GPU support to the Debian 12 setup script (Claude). `--gpu` adds it to a desktop that is already installed. Tested with XFCE
- [x] Publish the GPU driver with the tag `gpu-driver-debian12-v1`, before a release with the new script (Claude, Ravi approves)
- [x] Give the new setup script to people who already have Debian installed (Claude): app updates replace it once, and the start menu offers "Add GPU support". Tested on the phone, with the download from GitHub
- [x] Let the setup script install common apps, with a yes/no question for each (Claude). `--apps` adds them to a desktop that is already installed. Firefox, Chromium and VS Code run without their sandbox, which can't work in proot. Every app was installed and opened on the phone
- [x] Bind an empty PCI device list in the start scripts (Claude). Android blocks the real one, and that stopped the GPU process of Chromium and VS Code. The other distros need this too
- [x] Run the full setup with XFCE and all apps on a clean copy of the bundled Debian (Claude). No errors, and all final checks passed. VLC needed its plugin folder set, because it looks for it under the Android path. The other distros need this too
- [x] Prepare 0.119.0 (Claude). The release page now takes its "What's new" part from `distros/<app>/whats-new.md`
- [x] Publish 0.119.0 with the tag `debian12-v0.119.0` (Ravi approves)
- [x] Ask for the screen size when starting VNC, with common sizes and a custom one (Claude). It is in the app itself, so all apps get it
- [x] Prepare 0.119.1: the Budgie and Enlightenment fixes, and the VNC screen size (Claude). The update kept all data on the phone
- [x] Publish 0.119.1 with the tag `debian12-v0.119.1` (Ravi approves)
- Only XFCE is tested on the GPU (Ravi's decision). KDE Plasma, Cinnamon, GNOME, Budgie and Enlightenment draw the whole desktop with OpenGL, which stayed black with XFCE's window manager, so they keep using software drawing. LXDE, LXQt and MATE use the GPU, untested
- [ ] Add VirGL to the app (Claude): build the server into the APK, start it with the X11 desktop on phones where Zink doesn't work, and add `virgl` to `desktop-gpu`. Use software drawing for VS Code there until it is tested
- [ ] Test VirGL on a phone with another GPU, such as Mali (Ravi, if you can get one)
- [ ] Install all four apps on one phone (both)
- [ ] Run two desktops at the same time, one with X11 and one with VNC, both with sound (both)
- [ ] Stop one desktop, and check that the other keeps running (both)
- [ ] Update the background settings guide and README for all apps (Claude)

## Phase 7: Target a newer Android version

Do this last, when the Ubuntu apps are done (Ravi's decision). Until then, the release notes explain the warning. The goal is to install the apps without the Play Protect warning "This app was built for an older version of Android".

The apps target SDK 28 (Android 9). Checked 2026-12-27:

| Rule | Lowest target on Android 17 (SDK 37) |
|---|---|
| Android refuses to install the app | Below 24, so SDK 28 is still accepted |
| [Play Protect warns](https://developers.google.com/android/play-protect/warning-dev-guidance) | Below 35: more than 2 versions older than the phone |

**We aim for SDK 36.** SDK 35 is enough on Android 17, but Android 18 will need 36. The target must go up about once a year to stay free of the warning.

The apps stayed on SDK 28 because Android stops apps with target 29 or newer from running programs directly from their data folder. Every Termux and Debian program is there. Two ways around it:

- Termux programs: start them through Android's own loader (`/system/bin/linker64`). `termux-exec` can do this.
- Debian programs: proot starts them through its own small loader, which can be packed into the app's library folder, where running programs is allowed.

Steps:

- [ ] Build a separate test app with its own package name and target 36, so the installed apps aren't affected (Claude)
- [ ] Start `bash` and other Termux programs (Claude)
- [ ] Start `proot` and Debian. This is the hardest part, and decides whether the rest makes sense (Claude)
- [ ] Adapt the app to what else changes: access to phone storage, notifications, background limits, reading the phone's IP address for VNC, and drawing behind the system bars (Claude)
- [ ] Test `apt`, the X11 desktop, the GPU, VNC, sound and speed on the phone (both)
- [ ] Check that the Play Protect warning about the old Android version is gone (both). Play Protect can still show other warnings, such as for an unknown developer
- [ ] Test updating the released Debian 12 app without losing data (both)
- [ ] **Done when:** all apps target SDK 36 and install without this warning, or we know why it can't work

## Test list

Repeat for each app:

- Clean install, then the full desktop setup with two users, one with passwordless `sudo`
- App update keeps the system, users and files
- `apt update` and `apt install`
- X11 desktop for both users: touch, typing, menu, stopping with Ctrl+C
- VNC, sound and SSH
- Enlightenment starts without an error message, and Budgie without the "Oh no!" screen
- XFCE and LXDE in full. Every other desktop in the menu at least opens
- GPU: the right option is chosen, the picture is correct, and software drawing still works when the GPU is turned off

## Risks

| Risk | Response |
|---|---|
| Turnip is unstable on the Adreno 830 | Test it first in Phase 1. Fall back to VirGL, then software |
| VirGL needs ANGLE, a very large package to build | Try it early in Phase 1. If GitHub can't build it, look for a smaller way to use Android's driver |
| Ubuntu 26.04 changed tools that proot depends on | Test `apt`, `sudo` and the core commands before any desktop on 26.04 |
| Four setup scripts drift apart | Keep the shared part in one file |
| Four apps are more work to keep updated | Build everything from the same workflows. Drop an app when its system's updates end |
| A future Android version refuses apps that target SDK 28 | Test a newer target in Phase 7 |
| Larger APKs | Download the graphics driver during the desktop setup instead of bundling it |

## Known limits

The [limits of Debian 12](PLAN.md#known-limits) apply here too: arm64 only, no Google Play, no `pkg install`, and a Play Protect warning during installation. All apps also share Android's limit of 32 background processes.
