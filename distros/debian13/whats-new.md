## What's new in 1.0.0

The first release of Debian 13 (trixie). It works like the Debian 12 app, with newer versions of the desktops and programs. Both apps can be installed on the same phone, and each has its own system and files.

- **Desktops:** 14 choices, including XFCE, KDE Plasma, Cinnamon and GNOME.
- **Graphics:** on phones with a supported Adreno (Snapdragon) GPU, the desktop can use the GPU. Other phones use software drawing.
- **X11 and VNC:** use the desktop on the phone, or from a computer on the same Wi-Fi with a VNC viewer on port 5902. The app asks for the screen size.
- **Optional apps:** Firefox, Chromium, VS Code, LibreOffice, VLC, GIMP and developer tools.

### First start
When the menu appears, choose **Set up desktop and users**, then pick a desktop and create a user. If you are unsure, take XFCE: it is light and works best. Afterwards, open a new session and choose your user.

### Moving from Debian 12
This is a separate app, not an update of Debian 12. Your files stay in the Debian 12 app, so copy what you need before you uninstall that one.

### Good to know
- In Budgie, password windows for administrator tasks don't appear. Use `sudo` in a terminal instead.
- If the picture is wrong or black, run `sudo desktop-gpu software` in Debian and restart the desktop.
- VNC always uses software drawing. So do KDE Plasma, Cinnamon, GNOME, Budgie and Enlightenment.
- Everyone on the same Wi-Fi can reach the VNC login, so use a strong password.
- Firefox, Chromium and VS Code run without their security sandbox, which can't work inside this app. A harmful website could reach your files in Debian, so be careful with sites you don't trust.
