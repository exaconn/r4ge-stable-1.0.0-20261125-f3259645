# R4GE – a Godot 4.7 recreation of Ridge Racer Type 4

Godot project name: **R4GE** (`project.godot`, `config/name`;
The saves (`user://`: settings, Grand Prix progress and season, records, network link) are in the folder of that name
(Linux: `~/.local/share/godot/app_userdata/R4GE/`, Windows: `%APPDATA%\Godot\app_userdata\R4GE\`);

A recreation of Ridge Racer Type 4 from the decompiled code (`../decomp`) and the extracted
assets (`../assets`). The priority is the **driving physics**: they are ported line by line from the
MIPS routines, in integer arithmetic, at the original rate (30 Hz), with the same trigonometric tables as the EXE. The
display is smoothed by Godot's physics interpolation: the simulation stays at 30 Hz (all its constants are "per PS1
frame", moving it to 60 or 120 Hz would mean rewriting them and would lose the integer exactness), but each frame shown
places the camera, the cars and the scenery between the last two ticks, whatever the display rate. The light trails,
rebuilt from the screen, are reprojected each frame from the interpolated camera.

## Running

1. Open the `godot_r4/` folder with Godot **4.7** (the first import converts ~3,000 textures, allow ~2 min).
2. Title screen, then the main menu (`--notitle` skips the title).

The DEBUG menu (Shift+F5), the OPTIONS > Fixes tab, the F keys (F1, F2, F3, F9, F10, F11, F12) only exist
in debug mode: the editor, a debug
export, or `--r4-debug` on the command line (`-- --no-debug` turns it off). The game needs the native module
`r4native` (`tools/build_native.sh` at the lab's root, see [docs/port.md](docs/port.md#physics-and-native-module)) and, for the wheel,
the `bin/r4_ffb` program ([docs/wheel.md](docs/wheel.md)).

## Command-line arguments

After `--` (`godot --path godot_r4 -- --race --course=5`, or the exported executable followed by `-- …`); those read
by `Main` (from `--res` to `--shotframe` and `--rebuild-quit`, `--music-check`) also without it (`R4GE.x86_64 --notitle`).

| Argument | Effect |
|---|---|
| `--res=WxH`, `--fullscreen` | resolution / full screen for this launch (`Main`) |
| `--notitle` | no title: the main menu at once |
| `--race` | the race at once, without loading screen (`--noloading`: without it outside this case) |
| `--course=N`, `--car=NNNN`, `--team=MMM\|PRC\|RTS\|DRT` | course, car (entry), team chosen in the menu |
| `--gp`, `--extra`, `--extra=N` | Grand Prix / Extra Trial / Extra Trial no. N mode (1-17, order of `DebugMenu.extra_trials`) |
| `--autopilot` | the demonstration pilot drives (then cruising, see [docs/game.md](docs/game.md#courses-and-hud)) |
| `--incar` | inside view |
| `--hud=STYLE` | HUD style (`RaceHud.style`: modern, classic, digital, template…) |
| `--shots=F1,F2,…` | PNG captures of the race in `user://` at the given 30 Hz frames, then quits |
| `--titleshot=T1,T2,…` | captures of the title at the given times (s, `title_T.png`), then quits |
| `--homeshot`, `--menushot`, `--shotframe=N` | capture of the main menu / the menu (`home.png` / `menu.png`) at frame N (40), then quits |
| `--debug`, `--r4-debug`, `--no-debug` | debug mode forced / off (`Settings.debug`, see [docs/game.md](docs/game.md#splash-and-debug-mode)) |
| `--raw-assets` | assets read from their raw files (`RawAssets`), without Godot's imports |
| `--data-from-disc`, `--disc=PATH`, `--rebuild-quit` | data rebuilt from the disc (`R4Assets`), the disc image to read, quit once rebuilt |
| `--music-check` | checks that the screens' music and the GP narration are found and play |
| `--printsetup` | prints the race's setup (course, laps, rivals…) |
| `--frontcam` | the car seen from 5 m in front (its headlights) |
| `--lookactor=N[,m]` | camera pointed at the course's actor N, at m metres |
| `--lookat=tx,ty,tz,ex,ey,ez` | fixed camera at ex,ey,ez aiming at tx,ty,tz (course geometry units); the actors follow this camera's segment, `--shots` shows it each frame |
| `--noactors`, `--actordebug` | without the course's actors / trace of the active actors (`CourseActors`) |
| `--nosky`, `--matid`, `--unmerged`, `--cell=M` | without sky / starts in materials view (F2) / one surface per material, without merging the pages / course cells of M m (256) |

## Exporting

`export_presets.cfg` provides the Linux and Windows Desktop presets. Their "non-resource files" filter
(`*.bin, *.txt`) is essential: the courses' and cars' meshes (`*.bin` from `tools/r4mesh.py`, read by `R4Mesh` with
`FileAccess`) are not Godot resources. Without this filter, Godot does not put them in the `.pck` and the exported game
only shows the HUD, the menus and a few sprites (the scenery and the cars stay black). `tests/`, `tools/` and `addons/`
are excluded. The editor plugin `addons/r4_export` (enabled in `project.godot`) copies `bin/r4_ffb` (Linux) or
`bin/r4_ffb.exe` and `bin/SDL3.dll` (Windows) next to the exported executable, where `WheelInput.helper_path` looks for
it. If it is missing for the platform, the export goes on with a warning. Godot's copy loses the execute permission:
`WheelInput` puts it back before starting the program.

Two other presets, "Linux (no game assets)" and "Windows Desktop (no game assets)", also leave out of the `.pck` the
original game's data (`data/cars`, `courses`, `gp`, `intro`, `sound`, `tables.json`, the `data/menu` images taken from
the game, `icon_r4.svg`): a 1.1 MB pack. What remains is the code, the shaders, the scenes, the fonts (OFL licence), the
themes, the R4GE logo and `icon.svg`, whose R and 4 come from the game's logo. That data goes into a second pack,
`R4.pck` (502 MB), written next to the game by the `addons/r4_export` plugin at the end of the export, by starting a
second Godot on the "R4 assets (R4.pck)" preset, usable alone ("Export PCK/ZIP"); the same file serves under Linux and
Windows. The two packs together contain everything the full export contains. The game reads it at startup
(`scripts/r4_assets.gd`, the first autoload, without dependencies, because `GlowLayer`, `CarPicker` and `TrophyLook`
preload these files at compile time); without `R4.pck`, it says so and closes. The console's "invalid UID" warnings
have no effect: the files of `R4.pck` are not in the game's UID cache, Godot takes them by their path.

Builds and releases: `tools/publish_clean.sh` at the lab's root publishes the project without the original game's data
to a private gitlab.com repository, whose pipeline builds Linux and Windows and makes the releases (`stable`); there,
the `addons/r4_export` plugin writes no `R4.pck`. The procedure: [docs/release.md](docs/release.md).

## Documentation

The detailed documentation is in `docs/`:

| File | Content |
|---|---|
| [docs/game.md](docs/game.md) | The screens, modes and menus: title, main menu, Grand Prix, music, options, DEBUG and Custom Race, Extra Trial, VS / LINK BATTLE, garage, Time Attack, controls, HUD |
| [docs/wheel.md](docs/wheel.md) | Steering wheel and force feedback |
| [docs/port.md](docs/port.md) | What is ported from the game and from where (routines, tables), native module, units and axes |
| [docs/validation.md](docs/validation.md) | The test suite (`tests/run_suite.sh`) and what each test checks |
| [docs/assets.md](docs/assets.md) | Extracting, exporting and rebuilding the game's data |
| [docs/limitations.md](docs/limitations.md) | Known limitations, differences from the game |
| [docs/rendering.md](docs/rendering.md) | Rendering and performance notes |
| [docs/release.md](docs/release.md) | Publishing and releases: the asset-free repository on gitlab.com, its pipeline and runner |
