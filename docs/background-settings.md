# Keep the app running in the background

This guide is for all apps of this project. It uses Debian 12 as the example, so look for the name of your app instead.

Android closes background apps to save battery. That can stop your desktop, an SSH connection or a long `apt` install while the screen is off or another app is open.

Do steps 1 and 2 first. Do step 3 on Android 12 or newer, and step 4 if the app still gets closed.

| What you see | Likely cause | Steps |
|---|---|---|
| Work pauses or SSH drops when the screen is off | The phone is sleeping | 1 |
| The whole app is gone when you come back | Battery saving closed the app | 2 and 4 |
| `[Process completed (signal 9) - press Enter]`, or the desktop suddenly closes | Android stopped some of the app's processes | 3 |

Signal 9 can also mean that the phone ran out of memory. If it still happens after step 3, close other large apps and try again.

## 1. Keep the phone awake

1. Open Debian 12, then pull down the notification shade.
2. Expand the Debian 12 notification and tap **Acquire wakelock**.
3. If Android asks whether the app may ignore battery optimization or always run in the background, allow it.

The processor and Wi-Fi now stay on while the screen is off. This uses more battery, so tap **Release wakelock** in the same notification when you finish.

The wake lock ends when you exit the app. Turn it on again the next time you need it.

## 2. Turn off battery limits for the app

1. Open **Settings > Apps > Debian 12 > Battery**.
2. Choose **Unrestricted**. Some phones call it **Don't optimize** or **No restrictions**.

If you allowed the request in step 1, this may already be set.

## 3. Stop Android from ending processes (Android 12 and newer)

Android 12 and newer allow only 32 of these background processes, counted across all your apps, and also stop ones that use a lot of processor time. A desktop with a browser can reach that limit.

Changing this setting affects every app on the phone, not only Debian 12.

### Android 14 and newer

1. Open **Settings > About phone** and tap **Build number** seven times. This turns on Developer options.
2. Open **Developer options**, usually under **Settings > System**.
3. Turn on **Disable child process restrictions**.

Keep Developer options on. Turning them off also turns this setting off. If you can't find the setting, use the command in the next section.

### Android 12L and 13

You need a computer with [adb](https://developer.android.com/tools/adb) and USB debugging turned on in Developer options. Connect the phone and run:

```
adb shell settings put global settings_enable_monitor_phantom_procs false
```

To check it, run the command below. It should print `false`.

```
adb shell settings get global settings_enable_monitor_phantom_procs
```

To undo it:

```
adb shell settings delete global settings_enable_monitor_phantom_procs
```

### Android 12

Android 12 has no switch for this, but you can raise the limit until the next restart:

```
adb shell "/system/bin/device_config set_sync_disabled_for_tests until_reboot; /system/bin/device_config put activity_manager max_phantom_processes 2147483647"
```

Run it again after each restart. It doesn't stop Android from ending processes that use a lot of processor time.

To undo it:

```
adb shell "/system/bin/device_config set_sync_disabled_for_tests none; /system/bin/device_config delete activity_manager max_phantom_processes"
```

## 4. Check your phone brand's own settings

Many brands add their own battery limits. Menu names change between versions, so search in Settings if yours looks different.

| Brand | Settings to change for Debian 12 |
|---|---|
| vivo, iQOO | **Settings > Battery > Background power consumption management** (or **High background power consumption**): allow the app. Also turn on **Autostart** in the app settings. |
| Samsung | **Settings > Battery > Background usage limits > Never auto sleeping apps**: add the app. |
| Xiaomi, Redmi, POCO | **Settings > Apps > Debian 12**: turn on **Autostart** and set **Battery saver** to **No restrictions**. |
| OnePlus | **Settings > Battery > Battery optimization > Debian 12 > Don't optimize**. |

On most of these phones you can also lock the app: open the recent apps screen, open the app's menu or press and hold its icon, then tap **Lock**.

A system update can reset these settings. Check them again if the app starts closing after an update. [Don't kill my app](https://dontkillmyapp.com) has steps for more brands.

## More information

- [How Android limits these processes](https://github.com/agnostic-apollo/Android-Docs/blob/master/en/docs/apps/processes/phantom-cached-and-empty-processes.md), the technical details behind step 3
- [Termux issue 2366](https://github.com/termux/termux-app/issues/2366), the original report
