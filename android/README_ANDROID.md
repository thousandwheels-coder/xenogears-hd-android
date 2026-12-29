![Xenogears HD - Android port, arm64](../docs/img/banner_android.png)

# Xenogears HD on Android (arm64)

A port of the xenogears-hd mod to Android phones. The engine (Weltall + the bridge) is built for ARM64 with the NDK, and the Godot project is exported as an APK. It has been played on a real phone, with the HD pack read in place from one zip, the on-screen touch controls, and the field's compass moved to the edge of a wide screen.

Based on xenogears-hd **2.0**: the redrawn characters, the controls of your choice, the camera, the one-archive HD pack and the movie subtitles all come from the PC mod.

What is new compared with the PC mod:

- **Touch controls**: a virtual PS1 pad on the screen (`port/game/touch_pad.gd`), plus a small menu for the shell's F keys.
- **Gamepad shortcuts**: Select + a button gives the F keys, for a phone with a pad and no keyboard.
- **The compass** of the field moved toward the window's right edge on a wide screen (`compass=`).
- **`XenogearsHD/args.txt`** on the phone plays the part of the words after `Play.cmd`.

## Requirements

- arm64 phone. Android 11 or newer is what the "All files access" flow below is written for; older versions are untested.
- 8 GB of RAM or more recommended (12 GB for comfortable use): the HD pack is read in place from an 18.6 GB zip and the game keeps many textures in memory. Close the other apps before starting.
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
├── XenogearsHD_pack.zip    <- the published 2.0 HD pack (18.6 GB), as downloaded: do not unpack it
├── movies/                 <- (optional) the HD videos, as in the PC mod
└── args.txt                <- (optional) options, see below
```

**The HD pack.** Download the 2.0 `XenogearsHD_pack.zip` (the 1.9 pack does not have the new drawings) (links in the [main README](../README.md)) and put it into `XenogearsHD/` as it is: the game reads it in place. Unpacked, it has no whole frames and no ground.

**Coming from an earlier version:** delete or rename your old `pack.zip` first, or the game keeps reading it instead of the new one. An old unpacked `pack/` folder is ignored once the new zip is there and can be deleted. The phone's storage must accept files over 4 GB (internal storage does; a FAT32 card does not).

The names of the files in `Games` do not matter: the game finds the discs by their content.

**French translation with Japanese voices.** Apply the patches to your original discs in this order: the French translation (Atelier Traduction) first, then the undub. The reverse order is not recognised. Other translations have not been tried with the undub.

**HD videos.** [xenogears-hd-fmv](https://github.com/Nicleox/xenogears-hd-fmv) by Nicleox makes them on a PC from your own discs. Copy them into `XenogearsHD/movies/`. The folder the game reads depends on your disc 1:

| Disc 1 | Folder for disc 1 |
|---|---|
| Original USA | `movies/usa.disc1` |
| Translated (patched) | `movies/usa.disc1.patched` |
| Undub | `movies/usa.undub.disc1` |
| Translated, then undub | `movies/usa.undub.disc1.patched` |

The tool does not make the undub folders: copy the content of `usa.disc1` into the one you need. Disc 2 uses the same naming with `disc2` in the folder name: for the translated undub, `movies/usa.undub.disc2.patched` (disc 2 still to be confirmed in game). With the undub, its movie subtitles are shown over the HD videos.

Install the APK. At the first start the game asks for **access to all files**. Allow it in the Android screen that opens, then come back to the game: it restarts by itself. If nothing happens, go to *Settings > Apps > Xenogears HD > Permissions*.

The game makes `saves/` (the game's own saves), `states/` (the quick saves) and `data/` by itself.

## 3. Controls

**Touch controls.** With no gamepad connected, a PS1 pad is drawn on the screen: a virtual stick on the left (a ring and a knob that follows the thumb), the four face buttons on the right, L1/R1 in the side margins, GEAR above R1 (L2 and R2 together, to board and leave the gears), Select/Start side by side at the top centre. The field's compass and the world map's small map are shown at the top left, clear of the buttons, while the touch controls are in use, and at the right edge with a gamepad (Select hides the small map, as in the original game). Every finger is tracked on its own (two thumbs and a finger on a shoulder button work together), and a thumb can slide from one direction or button to another. As soon as a real gamepad is connected the overlay hides (the virtual gamepad that Xiaomi phones always list, `uinput-xiaomi`, does not count). The ≡ menu (top right) has a "Touch controls" entry: Auto / On / Off, the choice is kept in `XenogearsHD/touch.txt`. Settings in `args.txt`: `touch=auto|1|0`, `touch_alpha=0.4` (opacity), `touch_size=1.0` (size), `touch_haptic=12` (vibration in ms, 0 = none), `touch_safe=1` (keep clear of the screen's cut-outs, equally on both sides).

**Your own controls** (from the PC mod): the F1 panel has a *Controls* tab to rebind each button, set analog movement and the stick's dead zone, and turn on the camera on the right stick. With the camera on, the touch pad shows a second, smaller stick beside the face buttons (left / right turns, up / down zooms, a double tap puts the view back). *Hide touch L1 / R1 while exploring*, in the same tab, then takes the two buttons away on the field and on the world map, where the camera stick does their work, and the small map gets larger; they come back by themselves in menus, battles and aboard the flying ship.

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

**By touch**: the half-transparent ≡ button at the top right opens a menu with the same functions, plus an "FPS counter" entry (off by default, kept in `XenogearsHD/fps.txt`; `fps=1` in `args.txt`). On a touch screen the F1 panel is drawn larger, and its Controls tab has an "Invert stick zoom" switch. Android's **Back** gesture or button opens and closes it too, and closes the F1 panel. It never quits the game.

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
- `async_world=2` (experimental, off by default): the scenery is built on a thread of its own. Higher frame rate standing still, deeper drops while running and when entering a map on the phone it was measured on. The FPS counter shows more lines while this word is in `args.txt`.
- `compass=0..1`: the field's compass is pushed toward the window's right edge on a wide screen (1, the default: as far from the window's edge as from the picture's; 0: where the game puts it). `compass_cluts=x:y:depth,...` says which 2D pieces are the compass's (the default is the dial, its shadow, the letters and the needle on map 35).

## 5. Good to know

- **Rendering**: on phones the project asks for `forward_plus` like the PC (`renderer/rendering_method.mobile` in `project.godot`). Godot's lighter *Mobile* renderer is the alternative (set that line to `"mobile"`): it is faster on some phones but loses SSAO. Build the APK again after changing it.
- **Select**: the press of Select reaches the game a fraction of a second before the shortcut fires. Xenogears hardly uses it, so it should not matter. After a shortcut the pad is ignored until every button is let go.
- **First start**: indexing the pack takes a while.
- **Logs**: with the phone plugged in by USB, run `adb logcat -s godot` (every line of the game starts with `xeno:`).

## Files changed compared with the original repository

- `port/bridge/CMakeLists.txt`: Clang/GCC compile options and the names of the Linux and Android libraries.
- `port/game/main.gd`: the Android part at the end of the file (`_android_args`, `_pad_chord`, `_build_touch_menu`, `_build_touch_pad`), the F keys gathered in `_hotkey`, `soundlead` and `hdwait`, the compass in the flat shader.
- `port/game/touch_pad.gd` (new): the on-screen pad.
- `port/game/project.godot`: Back button, landscape orientation, screen kept on, mobile texture compression.
- `port/game/xeno.gdextension`: entries for Android and Linux.
- `port/game/export_presets.cfg`, `port/game/icon.png`: the Android export preset (arm64, access to all files, full screen) and its icon.
- `android/` (new): the build scripts and this file. The build copies `port/data/sprite_alias_table.csv` into `port/game/data/`, so it ships inside the APK and is copied to the phone at the first start.

## The signing key

Android installs an update over an installed app only if both APKs are signed with the same key. The build script keeps its key in `%USERPROFILE%\.xenogears-hd\xenogears.keystore` (Linux: `~/.xenogears-hd/`), outside this repository, or in the file named by `-Keystore` / `$XENO_KEYSTORE` (password `$XENO_KEYSTORE_PASS`, alias `xeno`). It is made the first time and reused after. **Back it up and never publish it**: if it is lost, nobody can update the app without uninstalling it first. A phone that has an APK signed with another key must uninstall it once (the game files in `XenogearsHD/` are not touched).

## Credits
Android port by thousandwheels-coder, developed with the help of Claude (Anthropic).

The Android port was developed with the help of Claude (Anthropic).
