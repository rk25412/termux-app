# Linux desktops for Android, based on Termux

Android apps that each contain a complete Linux system with a desktop. No root needed. Each app has the [Termux](https://termux.dev) terminal, a Linux distribution and the [Termux:X11](https://github.com/termux/termux-x11) screen built in, so you only install one APK.

This is an unofficial fork of [termux/termux-app](https://github.com/termux/termux-app). The Termux project does not support it, so please do not report problems with these apps there.

| App | Status |
|---|---|
| **Debian 12** | [Download](https://github.com/rk25412/termux-app/releases?q=debian12-v&expanded=true) |
| **Debian 13** | [Download](https://github.com/rk25412/termux-app/releases?q=debian13-v&expanded=true) |
| **Ubuntu 26.04 LTS** | In development, paused for now |
| **Ubuntu 24.04 LTS** | Planned |

The apps have different package names, so they can be installed next to each other and next to Termux.

## Features

- **Choice of desktop:** 14 options, including XFCE, LXQt, MATE, KDE Plasma, Cinnamon, GNOME and light window managers such as Openbox and i3
- **Two ways to see it:** on the phone with the built-in X11 screen, or from a computer with a VNC viewer
- **Graphics on the GPU:** on phones with a supported Adreno (Snapdragon) GPU. All other phones use software drawing
- **Optional apps:** the setup offers Firefox, Chromium, VS Code, LibreOffice, VLC, GIMP and developer tools
- **Normal Linux:** `apt install` works, with several users, `sudo` and sound

## Requirements

- An arm64 phone or tablet with Android 7 or newer
- 300 MB of free storage for the basic system, and several GB for a desktop with apps
- An internet connection to install the desktop

## Install

1. Download the `.apk` file of the app you want, using the links above, and open it.
2. If Google Play Protect shows "Unsafe app blocked", tap **More details**, then **Install anyway**. The warning appears because the app targets an older Android version, which it needs to run Linux programs.
3. Open the app and wait until the Linux system is unpacked.
4. In the menu, choose **Set up desktop and users**. Pick a desktop and apps, then create a user. If you are unsure, take XFCE: it is light and works best.
5. Open a new session and choose your user, then **Desktop (X11)**, **Desktop (VNC)** or **Command line**.

To update, install the new APK over the old one. Your files and desktop stay. **Uninstalling the app deletes the Linux system and all files in it.**

If the app closes in the background or shows `signal 9`, see [Keep the app running in the background](docs/background-settings.md).

## Use

| To do this | Do this |
|---|---|
| Stop a desktop | Press Ctrl+C in the session that started it |
| Connect with VNC | Choose **Desktop (VNC)** and a screen size, then connect to the address it shows. The port is 5901 in Debian 12, and 5902 in Debian 13 |
| Add apps later | Choose **Termux shell (without Debian)** and run `./setup-desktop-debian12.sh --apps`, or `./setup-desktop-debian13.sh --apps` in Debian 13 |
| Turn off the GPU, for example if the picture is black | Run `sudo desktop-gpu software` in Debian, then restart the desktop. `auto` turns it on again |
| Open phone storage | Allow storage access for the app in Android's settings, then open the `sdcard` folder in your home folder |

## Security

- **Browsers and VS Code run without their security sandbox**, which can't work inside these apps. A harmful website could reach your files in the Linux system, so be careful with sites you don't trust.
- **VNC can be reached by everyone on the same Wi-Fi.** Use a strong password, or allow only this phone by starting it from the Termux shell: `./start-vnc-<user>.sh local`.
- **The APKs are signed with Termux's [public test key](app/testkey_untrusted.jks).** Anyone can sign an APK with it, so only install files from this repository's releases page. Each release has a `.sha256` file to check the download.

## Known limits

- arm64 only, and not available on Google Play
- `pkg install` in the Termux shell doesn't work, because Termux's packages are built for another package name. Use `apt` inside the Linux system instead
- Termux plugins, such as Termux:API, don't work with these apps
- KDE Plasma, Cinnamon, GNOME, Budgie and Enlightenment always use software drawing. So does every desktop over VNC
- Android 12 and newer allow only 32 background processes, counted across all apps. A desktop with a browser can reach that limit, unless you [change the setting](docs/background-settings.md)

## Build it yourself

You need JDK 17 and the Android SDK with the NDK.

```
git clone --recurse-submodules --branch termux-debian12-x11 https://github.com/rk25412/termux-app.git
cd termux-app
scripts/build-release.sh debian12
```

The APK appears in `release/`. The build downloads the Termux packages and the Linux system. Use `debian13` instead of `debian12` for the other app.

| Folder | Contents |
|---|---|
| `distros/` | One folder with settings for each app, and the desktop setup scripts in `shared/` |
| `rootfs/` | Builds and tests the slim Linux systems |
| `gpu-driver/` | Builds and tests the Adreno graphics driver |
| `app/`, `terminal-*`, `termux-shared/` | The Android app, based on Termux |
| `termux-x11/` | Termux:X11, as a submodule |

The Termux packages inside the apps are built in [rk25412/termux-packages](https://github.com/rk25412/termux-packages/tree/termux-debian12). The current plan and progress are in [PLAN-DISTROS.md](PLAN-DISTROS.md), and the first Debian 12 work is in [PLAN.md](PLAN.md).

## Credits and license

Built on the work of [Termux](https://github.com/termux/termux-app), [Termux:X11](https://github.com/termux/termux-x11), [PRoot](https://github.com/termux/proot) and [Mesa for Android containers](https://github.com/lfdevs/mesa-for-android-container). For the documentation of the terminal app itself, see the [Termux README](https://github.com/termux/termux-app#readme) and the [Termux Wiki](https://wiki.termux.dev).

The app is released under [GPLv3 only](https://www.gnu.org/licenses/gpl-3.0.html), with the exceptions in [LICENSE.md](LICENSE.md).
