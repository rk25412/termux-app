## What's new in 0.119.1

- **Budgie:** fixed the "Oh no! Something has gone wrong" screen at every start.
- **Enlightenment:** fixed the "Error in Enlightenment System Service" message at every start.
- **VNC:** the start menu now asks for the screen size. Pick a common one or enter your own, like 1280x720.
- **GNOME:** tray icons are now turned on.
- **Firefox:** newer versions no longer show a second warning about the missing security sandbox.

### If you already have a desktop
Install this version over the old one. Your files and desktop stay.

To get a fix, open a new session, choose **Set up desktop and users** and pick your desktop again. When it asks for a user, enter your existing user name: the user keeps their files and password. If you only need the Firefox fix, choose **Termux shell (without Debian)** instead, run `./setup-desktop-debian12.sh --apps` and pick Firefox.

Then restart the desktop.

### Good to know
- In Budgie, password windows for administrator tasks don't appear. Use `sudo` in a terminal instead.
- If the picture is wrong or black, run `sudo desktop-gpu software` in Debian and restart the desktop.
- VNC always uses software drawing. So do KDE Plasma, Cinnamon, GNOME, Budgie and Enlightenment.
- Firefox, Chromium and VS Code run without their security sandbox, which can't work inside this app. A harmful website could reach your files in Debian, so be careful with sites you don't trust.
