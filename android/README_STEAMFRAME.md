# Xenogears HD on Steam Frame

A build of the [Android port](README_ANDROID.md) for Valve's Steam Frame, running standalone on the headset. The game is shown on a virtual screen in front of you, with the 3D scenery in stereoscopic relief, and the headset's controllers play the PS1 pad.

This is a **pre-release**, tested on one headset. It is a fan project, not affiliated with Valve or Square Enix.

**No game files are included.** You need images of your own Xenogears USA discs.

## Features

- Stereoscopic "window" view: the 3D scene has depth, dialogue and menus stay sharp on the screen itself.
- Lens blur (depth of field) and the field's screen wave.
- Controller support, with a pointer for the menus.
- The HD pack, HD videos and subtitles work as on phones.
- 90 Hz by default. Interiors hold 90 fps; towns do not always.

## What you need

- A Steam Frame with Developer Mode enabled.
- A PC with Steam, **SteamOS Devkit Client** (in your Steam library, under *Tools*) and `adb` ([Android platform-tools](https://developer.android.com/tools/releases/platform-tools)).
- The headset and the PC on the same network.
- `XenogearsHD-frame.apk` from the Steam Frame pre-release.

## 1. Install the game

1. Put `XenogearsHD-frame.apk` alone in an empty folder on your PC.
2. In the headset: *Settings > Developer > Pair new host*.
3. In SteamOS Devkit Client, *Devkits* tab: **Register** your Frame and accept the request in the headset.
4. In the **Title Upload** tab, fill in:

| Field | Value |
|---|---|
| Name | `XenogearsHD` |
| Local Folder | the folder holding the APK |
| Start Command | `XenogearsHD-frame.apk` |
| Runtime | `Lepton` |

5. Click **Upload**.

## 2. Set the launch option (required)

In your Steam library, open the properties of **Devkit Game: XenogearsHD** and set the launch options to exactly:

```
VK_INSTANCE_LAYERS="" %command%
```

Without it the game may crash on start. Also select the **Gamepad** controller layout for this title.

At startup the screen shows "Loading..." until the headset is ready; the controllers respond a couple of seconds after the game appears. A rare crash can still happen at startup: just start the game again.

Do not install the APK through *Lepton Development*: what is installed there is erased when you leave it.

## 3. Copy your game files

Prepare a `XenogearsHD` folder on your PC:

```
XenogearsHD/
├── Games/                  <- your disc images (BIN+CUE or CHD)
├── XenogearsHD_pack.zip    <- (optional) the 2.0 HD pack, as downloaded: do not unpack it
├── movies/                 <- (optional) HD videos
└── saves/                  <- (optional) your saves
```

Start the game on the headset (**adb only answers while it is running**), then, in a terminal on the PC, with your headset's IP address:

```
adb connect <headset-ip>
adb -s <headset-ip>:5555 push XenogearsHD /sdcard/
```

Quit the game and start it again. Keep the headset awake during the copy: the HD pack is 18.6 GB and takes a long time. Keep your originals on the PC.

If the game asks for file access or does not find disc 1, run this while it is running, then restart it:

```
adb -s <headset-ip>:5555 shell appops set org.xenogearshd.port MANAGE_EXTERNAL_STORAGE allow
```

The HD pack, the French translation / undub order and the HD video folder names are the same as on phones: see [README_ANDROID.md](README_ANDROID.md#2-preparing-the-phone).

## 4. Controls

| Steam Frame | PS1 / action |
|---|---|
| A / B / X / Y | Cross / Circle / Square / Triangle |
| D-pad | Directions |
| Left stick | Move |
| Right stick | Camera (on by default, F1 > Controls turns it off) |
| Right stick click | Reset the camera |
| Bumpers / triggers | L1, R1 / L2, R2 |
| Menu / View | Start / Select |
| Left stick click | Port menu |
| Both grips, held | Bring the screen back in front of you |

In the port menu and the F1 panel, point with the right controller, click with the trigger, scroll with the right stick, close with B.

## 5. Settings

The port menu has **3D relief** (off / light / medium / strong), **Light**, **3D resolution**, the miniature (lens) blur and the FPS counter. Your choices are kept.

Defaults of the Steam Frame build: 3D relief strong, lens blur strong, dust on, light without SSAO, 3D resolution at 50% FSR, dark places not brightened, 900p virtual screen, lighter sun shadows.

To change the rest, create `XenogearsHD/args.txt` on the headset (one or several options, `#` starts a comment):

| Option | Default | Effect |
|---|---|---|
| `screen_width=` | `2.4` | width of the virtual screen, in metres |
| `screen_distance=` | `2.2` | distance to the screen, in metres |
| `screen_res=` | `900` | height of the game's picture, in pixels (480 to 1440) |
| `eye_res=` | `1.3` | resolution of the headset's picture (0.8 to 1.6) |
| `hz=` | `90` | headset refresh rate |
| `stereo=` | menu | relief, 0 to 3 |
| `async_world=` | `2` | heavy scenes (towns): the scenery is built beside the headset's frames and shown one or two of them later; `1`, `0`: all at once, as before |
| `shadow_splits=` `shadow_size=` `shadow_distance=` | `1` `2048` `12` | sun shadow quality |

The options of the phone and PC versions (`lang=`, `boot=`, `turbo=`...) work too.

## 6. Library artwork (optional)

Title Upload sets no artwork. Download `XenogearsHD_artwork.zip` from the same pre-release and follow the `README.md` inside: it uses the free tool [Frame Control](https://github.com/saphid/frame-control).

## Updating

Replace the APK in your folder and **Upload** again with the same name. Do not use *Delete Title(s)*.

## Building it yourself

From the `android-frame` branch, set up as in [README_ANDROID.md](README_ANDROID.md#1-building-the-apk-on-windows), then:

```
powershell -ExecutionPolicy Bypass -File build_android.ps1 -Frame
```

The result is `android\XenogearsHD-frame.apk`. It is built with Gradle; the script fetches a JDK 21 if needed.

## Credits

[xenogears-hd](https://github.com/Vermili0n/xenogears-hd) by Vermili0n, [Weltall](https://github.com/Roman215/Weltall) by Roman215. Android and Steam Frame port by thousandwheels-coder, developed with the help of Claude (Anthropic).
