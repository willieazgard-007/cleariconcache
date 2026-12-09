# Clear Icon Cache

A small Windows 10 / 11 tool that makes Windows show **changed program icons** (desktop shortcuts, taskbar, Start menu) **without restarting the computer**.

Windows keeps copies of icons in a cache. When a program gets a new icon, shortcuts can keep showing the old one until that cache is refreshed. This tool does it in one click.

![Clear Icon Cache window after a Quick refresh](Screenshot.png)

## Download

Get **ClearIconCache_Setup_x.x.x.x.exe** from the [Releases](../../releases/latest) page and run it.
It installs in `Program Files (x86)\Clear Icon Cache` with a Start menu shortcut (and a desktop shortcut if you tick it).

## How to use it

| Button | What it does |
| --- | --- |
| **Quick refresh** | Asks Windows to refresh its icons (`ie4uinit.exe -show`) and tells Explorer that icons have changed. Nothing is closed. Usually enough. |
| **Full rebuild...** | Closes Windows Explorer for a few seconds (taskbar and desktop disappear and come back), deletes the icon cache files, clears the icons of the Start menu search (Windows Search's `AppIconCache`; Windows Search is closed for a moment and starts again by itself) and starts Explorer again. Use it when an icon still looks old after a Quick refresh. It asks before closing Explorer. |
| **Also delete the thumbnail cache** (checkbox) | Only for Full rebuild: also clears the picture / video / PDF previews in File Explorer. Tick it only when a picture shows the wrong preview. |

If another program keeps a cache file open, Full rebuild skips that file and names the program in the log. Close it and run Full rebuild again, or restart the computer.

The tool runs as the normal user: no administrator rights are needed, and only your own cache files are touched.

Based on the methods in [Refresh icon cache without rebooting](https://superuser.com/questions/499078/refresh-icon-cache-without-rebooting) (Super User).

## Building from source

Delphi XE3 (RAD Studio 10.0), VCL, Win32. No third-party components.

- `_BuildSetup.bat` builds `ClearIconCache.exe` and the installer (Inno Setup 6) into `Setup\Output`.
- Options: `nobuild` (setup only), `nosetup` (program only), `nowait`.

## Licence

MIT, see [LICENSE](LICENSE).
