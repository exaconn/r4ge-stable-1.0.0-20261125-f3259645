# R4GE

R4GE is a fan-made recomp of *Ridge Racer Type 4*, rebuilt in
the Godot engine.

**This repository contains none of the original game.** No car, no track, no music, no picture from the game. You need your own copy of the game, as a disc image (an `R4.bin` file). The first time you start R4GE, it reads that file once and builds everything it needs from it. After that, you can put the disc image away.

---

### 1. Installation

1. Download the most recent stable release.
   - Windows: `R4GE-…-windows.zip`
   - Linux: `R4GE-…-linux.zip`
4. Unzip it into a folder, for example `Games/R4GE`.
   On Windows, avoid `C:\Program Files`: the game needs to write next to itself (see step 3).

| File | What it is |
|---|---|
| `R4GE.exe` (Windows) or `R4GE.x86_64` (Linux) | Executable |
| `R4GE.pck` | the game's code and menus |
| `libr4native…` | the game's physics engine |
| `r4_ffb` / `r4_ffb.exe`, `SDL3.dll` | steering wheel force feedback (untested) |

### 2. Get the disc image: `R4.bin`

R4GE needs the **US version** of Ridge Racer Type 4 (serial SLUS-00797), as a **raw disc image**: a `.bin` file (SHA-1 `75f0dab5c1f71ba80f3d1e2fefd043f3f2b9ee2e`).
`.iso`, `.chd`, `.pbp`, `.ecm` or compressed images are not supported.

Put the file **in the game's folder**, next to `R4GE.exe` / `R4GE.x86_64`, named `R4.bin`

```
Games/R4GE/
├── R4GE.exe / R4GE.x86_64
├── R4GE.pck
├── libr4native…
└── R4.bin              ← your disc image
```

### 3. First start: data builds

Start the game. The first time, R4GE reads the disc image and builds its data. It takes **about 1 to 2 minutes**, then the game starts by itself.

The result is a new file next to the game, **`R4.pck`** (about 520 MB). It holds everything R4GE need.

From now on:

- the game starts straight away, using `R4.pck`;
- **you can delete or move `R4.bin`**;
- if you delete `R4.pck`, R4GE will ask for the disc image again and rebuild it.

If the game's folder cannot be written (for example under `C:\Program Files`), `R4.pck` goes to the game's user folder instead (see below).

### 4. Updating to a new release

Download and unzip the new release over the old files.
If a new release changes the way the data is built, R4GE notices it at start-up and asks for the disc image once more,
to rebuild `R4.pck`. Just put `R4.bin` back.

---

**I want to keep the disc image somewhere else.**
Start the game with `--disc=` and the file's full path, for example:

```
R4GE.exe --disc="D:\Images\R4.bin"
./R4GE.x86_64 --disc="/home/me/images/R4.bin"
```

**settings and saves?**
In the game's user folder:

- Windows: `%APPDATA%\Godot\app_userdata\R4GE\`
- Linux: `~/.local/share/godot/app_userdata/R4GE/`

**`Music`** folder
It is for your own music: put `.mp3`, `.ogg` or `.wav` files in `Music/Menu` (menus) or `Music/Race` (races), then choose them in **OPTIONS > Music**. Likewise, a `Sticker` folder with your own pictures (`.png`, `.jpg`…) for the car decals.

**What do I need to run it?**
A Windows or Linux PC with a graphics card that supports Vulkan. A gamepad or a steering wheel.

**I want more!**
You can support my work and future project on my [![ko-fi](https://img.shields.io/badge/ko--fi-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/snake_p)

---

## For developers

This repository is a snapshot of the development repository, the next publish replaces everything.

- `devel`: every publish, built as a test (the archives are the job's artifacts, kept 30 days).
- `stable`: the releases. Each push builds Linux and Windows and makes a release, its archives in the project's
  package registry.

Documentation: `godot_r4/README.md` and `godot_r4/docs/` (the publishing procedure, the pipeline and its runner:
`godot_r4/docs/release.md`).

Building by hand (what `.gitlab-ci.yml` does):

1. Godot 4.7.2 as `godot` in the `PATH`, with its export templates.
2. `tools/build_native.sh release linux` and `tools/build_native.sh release windows` (CMake, Ninja, MinGW-w64).
3. `godot --headless --path godot_r4 --import`, then
   `godot --headless --path godot_r4 --export-release "Linux (data from the disc)" out/linux/R4GE.x86_64`
   (`"Windows Desktop (data from the disc)"`, `out/windows/R4GE.exe`).
