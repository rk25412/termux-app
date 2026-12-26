## What's new in 0.119.0

- **GPU support:** programs on the X11 desktop can use the phone's GPU. It is tested on one phone, with an Adreno 830 and the XFCE desktop. On phones where it doesn't work, the desktop keeps using software drawing, as before.
- **Choose your apps:** the desktop setup now asks whether to install Firefox, Chromium, VS Code, LibreOffice, VLC, GIMP, developer tools and a few handy tools.
- **VNC from your laptop:** in new desktop setups, devices on the same Wi-Fi can connect to VNC without adding `lan`. They need your VNC password, so choose a strong one. To allow only the phone itself, run `./start-vnc-<user>.sh local`.
- **Fixed:** the X11 screen crashed when a program used the GPU.

### If you already have a desktop
Install this version over the old one. Your files and desktop stay.
- To add the GPU driver, open a new session and choose **Add GPU support**.
- To add apps, open a new session, choose **Termux shell (without Debian)** and run `./setup-desktop-debian12.sh --apps`.

Then restart the desktop.

### Good to know
- If the picture is wrong or black, run `sudo desktop-gpu software` in Debian and restart the desktop.
- VNC always uses software drawing. So do KDE Plasma, Cinnamon, GNOME, Budgie and Enlightenment.
- Firefox, Chromium and VS Code run without their security sandbox, which can't work inside this app. A harmful website could reach your files in Debian, so be careful with sites you don't trust.
