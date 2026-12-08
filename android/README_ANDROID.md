![Xenogears HD - Android port, arm64](../docs/img/banner_android.png)

# Xenogears HD on Android (arm64)

A port of the xenogears-hd mod to Android phones. The engine (Weltall + the bridge) is built for ARM64 with the NDK, and the Godot project is exported as an APK. It has been played on a real phone, with the HD pack read in place from one zip, the on-screen touch controls, and the field's compass moved to the edge of a wide screen.

What is new compared with the PC mod:

- **Touch controls**: a virtual PS1 pad on the screen (`port/game/touch_pad.gd`), plus a small menu for the shell's F keys.
- **Gamepad shortcuts**: Select + a button gives the F keys, for a phone with a pad and no keyboard.
- **The HD pack read from one zip**, no 385,000 files to copy to the phone (this is the zip reader of the PC mod since 1.8; a `pack/` folder with files in it comes before a zip beside it).
- **The compass** of the field moved toward the window's right edge on a wide screen (`compass=`).
- **`XenogearsHD/args.txt`** on the phone plays the part of the words after `Play.cmd`.

## Requirements

- arm64 phone. Android 11 or newer is what the "All files access" flow below is written for; older versions are untested.
- 8 GB of RAM or more recommended (12 GB for comfortable use): the HD pack is read in place from a multi-gigabyte zip and the game keeps many textures in memory. Close the other apps before starting.
- "All files access" granted to the app (*Settings > Apps > Special access > All files access*), otherwise the discs in `XenogearsHD/Games` cannot be read.

**Low-end devices.** An entry-level 2020 phone (Adreno 610, little RAM) does start the game, plays the intro cinematic smoothly and answers the touch controls with no latency; menus and loading are very slow there (after the intro, the first screens ran at a very low frame rate). Treat it as a floor reference, not a supported configuration.

## 1. Building the APK (on Windows)

Install once:

1. **Android Studio** > *SDK Manager* > *SDK Tools* tab > tick *Show Package Details*, then install:
   - *NDK (Side by side)*: the newest version;
   - *CMake*: the newest version (3.25 at least).
2. **Git** and **Python 3** in the PATH (check with `git --version` and `python --version`).

Then, in the `android` folder:

```
powershell -ExecutionPolicy Bypass -File build_android.ps1
```

The script does everything, in this order:

1. clones Weltall v1.0.3 and applies the port's patches;
2. clones godot-cpp;
3. builds `libxeno_bridge.android.arm64.so` (15 to 30 min the first time);
4. downloads Godot 4.7.2 and its export templates (~1.2 GB, once);
5. uses the signing key (made the first time, then always the same: see "The signing key" below);
6. writes `android\XenogearsHD.apk`.

If your SDK or Java are not in the default places: `build_android.ps1 -Sdk D:\Android\Sdk -Jdk "D:\Android Studio\jbr"`.

On Linux use `build_android.sh`: the same steps, the tools it needs are listed at the top of the file.

## 2. Preparing the phone

Make this folder in the internal storage (where `DCIM` and `Download` are):

```
XenogearsHD/
├── Games/                  <- your Xenogears USA images (disc 1, and disc 2 to finish the game): BIN+CUE or CHD
├── XenogearsHD_pack.zip    <- the published HD pack, as downloaded, read in place (or pack.zip), OR:
├── pack/                   <- the pack's content unpacked (9.8 GB of pictures)
├── movies/                 <- (optional) the HD videos, as in the PC mod
└── args.txt                <- (optional) options, see below
```

**The pack in one zip.** Copying 385,000 small files takes very long; one big file copies at full speed. Put the published `XenogearsHD_pack.zip` (or a `pack.zip`) into `XenogearsHD/`: the game reads it in place, nothing is unpacked, and it is preferred to a `pack/` folder if there is one. The zip must be *stored* (not compressed), as the published one is: a stored picture is read with one seek. A compressed entry is left out and the log says how many. If the zip is refused, the game falls back to the `pack/` folder and says so in the log. To make such a zip from a folder: `py port\tools\make_pack_zip.py <pack folder> pack.zip` (a zip made with WinRAR works too if you choose the "Store" method, ZIP format).

The names of the files in `Games` do not matter: the game finds the discs by their content.

**French translation with Japanese voices.** Apply the patches to your original discs in this order: the French translation (Atelier Traduction) first, then the undub. The reverse order is not recognised. Other translations have not been tried with the undub.

**HD videos.** [xenogears-hd-fmv](https://github.com/Nicleox/xenogears-hd-fmv) by Nicleox makes them on a PC from your own discs. Copy them into `XenogearsHD/movies/`. The folder the game reads depends on your disc 1:

| Disc 1 | Folder for disc 1 |
|---|---|
| Original USA | `movies/usa.disc1` |
| Translated (patched) | `movies/usa.disc1.patched` |
| Undub | `movies/usa.undub.disc1` |
| Translated, then undub | `movies/usa.undub.disc1.patched` |

The tool does not make the undub folders: copy the content of `usa.disc1` into the one you need. Disc 2 is read from `movies/usa.disc2`. With the undub, its movie subtitles are shown over the HD videos.

Install the APK. At the first start the game asks for **access to all files**. Allow it in the Android screen that opens, then come back to the game: it restarts by itself. If nothing happens, go to *Settings > Apps > Xenogears HD > Permissions*.

The game makes `saves/` (the game's own saves), `states/` (the quick saves) and `data/` by itself.

## 3. Controls

**Touch controls.** With no gamepad connected, a PS1 pad is drawn on the screen: a virtual stick on the left (a ring and a knob that follows the thumb), the four face buttons on the right, L1/L2/R1/R2 in the side margins, Select/Start side by side at the top centre. Every finger is tracked on its own (two thumbs and a finger on a shoulder button work together), and a thumb can slide from one direction or button to another. As soon as a real gamepad is connected the overlay hides (the virtual gamepad that Xiaomi phones always list, `uinput-xiaomi`, does not count). The ≡ menu (top right) has a "Touch controls" entry: Auto / On / Off, the choice is kept in `XenogearsHD/touch.txt`. Settings in `args.txt`: `touch=auto|1|0`, `touch_alpha=0.4` (opacity), `touch_size=1.0` (size), `touch_haptic=12` (vibration in ms, 0 = none), `touch_safe=1` (keep clear of the screen's cut-outs, equally on both sides).

A gamepad stays usable too:

| Gamepad | PS1 |
|---|---|
| A / B / X / Y | Cross / Circle / Square / Triangle |
| D-pad or left stick | Directions |
| LB / RB, LT / RT | L1 / R1, L2 / R2 |
| Start / Select | Start / Select |

**Shortcuts: hold Select, then press...**

| Combination | Effect (PC key) |
|---|---|
| Select + Start | Cheat and settings panel (F1), which works with the pad or by touch |
| Select + LB | Quick save (F5) |
| Select + RB | Load the newest quick save (F9) |
| Select + Y | HD pack: all / scenery only / off (F3) |
| Select + A | Light on/off (F2) |
| Select + X | Brighten dark places (F7) |
| Select + B | Battle flashes (F8) |
| Select + Up | Turbo x1 / x2 / x4 |
| Select + Down | Win the battle (F4) |
| Guide / Home button | Panel (F1), if Android does not keep it for itself |

**By touch**: the half-transparent ≡ button at the top right opens a menu with the same functions. Android's **Back** gesture or button opens and closes it too, and closes the F1 panel. It never quits the game.

## 4. Options (`XenogearsHD/args.txt`)

They are the options that follow `Play.cmd` on the PC (listed at the top of `port/game/main.gd`). Put them on one or several lines, `#` starts a comment. Example:

```
lang=en        # English text (default: auto, the Russian translation if it is in Games)
boot=0         # skip the intro (logo, opening movie, title)
turbo=2        # always x2
encounters=0   # no random battles
flash=1        # softened battle flashes
```

Defaults of the phone (a line in `args.txt` overrides them): `shadowcasters=2` (the scenery's whole undrawn models cast their sun shadows too), `soundlead=3` (the sound is made 3 times further ahead than on a PC, a phone's frames stall longer).

Options that matter on a phone:

- `hdwait=1`: the frame always waits for the pack's pictures it draws. Without it, a scene visited for the first time may show the PS1's original sprites for a moment while the HD ones load from the zip. With it the HD pictures are there at once, at the cost of a longer frame when they load slowly.
- `compass=0..1`: the field's compass is pushed toward the window's right edge on a wide screen (1, the default: as far from the window's edge as from the picture's; 0: where the game puts it). `compass_cluts=x:y:depth,...` says which 2D pieces are the compass's (the default is the dial, its shadow, the letters and the needle on map 35).

## 5. Good to know

- **Rendering**: on phones the project asks for `forward_plus` like the PC (`renderer/rendering_method.mobile` in `project.godot`). Godot's lighter *Mobile* renderer is the alternative (set that line to `"mobile"`): it is faster on some phones but loses SSAO. Build the APK again after changing it.
- **Select**: the press of Select reaches the game a fraction of a second before the shortcut fires. Xenogears hardly uses it, so it should not matter. After a shortcut the pad is ignored until every button is let go.
- **First start**: indexing the 9.8 GB pack takes a while.
- **Logs**: with the phone plugged in by USB, run `adb logcat -s godot` (every line of the game starts with `xeno:`).

## Files changed compared with the original repository

- `port/bridge/CMakeLists.txt`: Clang/GCC compile options and the names of the Linux and Android libraries.
- `port/bridge/src/xeno_pack_zip.h` (new), `xeno_core.cpp`, `xeno_session.cpp`: the pack read from one zip.
- `port/bridge/src/xeno_check.cpp`: no "no pack folder" warning when the zip is there.
- `port/game/main.gd`: the Android part at the end of the file (`_android_args`, `_pad_chord`, `_build_touch_menu`, `_build_touch_pad`), the F keys gathered in `_hotkey`, the pack zip in `_read_pack`, the compass in the flat shader.
- `port/game/touch_pad.gd` (new): the on-screen pad.
- `port/game/project.godot`: Back button, landscape orientation, screen kept on, mobile texture compression.
- `port/game/xeno.gdextension`: entries for Android and Linux.
- `port/game/export_presets.cfg`, `port/game/icon.png`: the Android export preset (arm64, access to all files, full screen) and its icon.
- `port/tools/make_pack_zip.py` (new): makes the pack zip from a folder.
- `android/` (new): the build scripts and this file. The build copies `port/data/sprite_alias_table.csv` into `port/game/data/`, so it ships inside the APK and is copied to the phone at the first start.

## The signing key

Android installs an update over an installed app only if both APKs are signed with the same key. The build script keeps its key in `%USERPROFILE%\.xenogears-hd\xenogears.keystore` (Linux: `~/.xenogears-hd/`), outside this repository, or in the file named by `-Keystore` / `$XENO_KEYSTORE` (password `$XENO_KEYSTORE_PASS`, alias `xeno`). It is made the first time and reused after. **Back it up and never publish it**: if it is lost, nobody can update the app without uninstalling it first. A phone that has an APK signed with another key must uninstall it once (the game files in `XenogearsHD/` are not touched).

## Credits
Android port by thousandwheels-coder, developed with the help of Claude (Anthropic).
