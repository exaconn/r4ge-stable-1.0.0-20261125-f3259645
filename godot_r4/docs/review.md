# Code review: lots 1 to 3

Review of 2026-11-23, at commit `29a1bc8c`. Nothing was changed during the review: each finding comes with a proposed
fix, to be applied after approval, lot by lot.

| Lot | Scope | Main files |
|---|---|---|
| 1 | The race: loop, states, pause, replay, records, HUD | `race.gd`, `course_actors.gd`, `race_hud.gd`, `race_replay.gd`, `race_audio.gd`, `press_guard.gd` |
| 2 | Inputs | `pad_input.gd`, `wheel_input.gd`, `menu_stick.gd`, `player_inputs.gd` |
| 3 | Cars and rendering | `car_view.gd`, `car_lights.gd`, `car_reflections.gd`, `rival_cubes.gd`, `r4_mesh.gd`, the `ps1_*` shaders |

The ported core (car physics, AI: `car_physics.gd`, `native/src`) is out of scope.

## Method

- Baseline: the whole suite (`tests/run_suite.sh`, 94 lines, 96 tests) before the review.
- Reading: the files above by their risky parts (race flow, restart, pause, replay, records, the wheel's helper
  process, static caches, the input heuristics, the reflection and shadow passes), plus checks across the files
  (`await`, signal connections, static state, random numbers in the simulation, shader globals).
- Each finding is marked **confirmed** (reproduced by a temporary test, since deleted) or **plausible** (from
  reading the code, not reproduced).

## Baseline: the suite

All 96 tests exit 0. Two kinds of noise in their logs:

- 24 `ERROR: Not supported by this display server` (`keyboard_get_keycode_from_physical`) in each headless test that
  touches the keys (`view_press_test`, `name_test`, `mode_music_test`, `custom_race_test`); the headless display
  server cannot convert physical keys. This is noise from the test environment, but it is counted as errors.
- Leaks at exit in 13 tests (`N ObjectDB instances were leaked`, `N resources still in use at exit`): `gp_test`
  (34 objects, 4 resources), `shadow_lod_test` (24), `contrail_test` (17), `link_test` (17), `best_lap_test` (13),
  `lounge_test`, `vs_test`, `grand_prix_test`, `car_beam_test`, and others. `wheel_ff_test` had none in the baseline
  but leaks 13 objects in every later run, also with the code as it was before the fixes: it varies from run to run.

## Findings

| # | Severity | Lot | Finding | Status |
|---|---|---|---|---|
| 1 | Bug | 1, 3 | The F2 view and F9 panel name a course material on pixels of a car | **fixed** |
| 2 | Memory | 3 | `CarView._mask_pages` never empties: about 3 MB more per car looked at | **fixed** |
| 3 | Bug | 2 | `WheelInput.shutdown()` can call `close()` on a null pipe and leave the helper running | **fixed** |
| 4 | Data loss | 1 | `records.cfg`: a parse error is ignored, and the next save drops what follows the faulty line | **fixed** |
| 5 | Performance | 3 | `ps1_car_env`: `surroundings()` does 54 texture reads per vertex for a value shared by the whole car | measured: 4 %, left as is |
| 6 | Input | 2 | A wheel whose name is not in `WHEEL_NAME` drives the menus like a stick | **fixed** |
| 7 | Question | 1 | F1, F2, F3 and F12 work outside debug mode | **fixed** (debug mode only) |
| 8 | Minor | 1 | The HUD toggle (Select / H) has no `PressGuard`: a bouncing button toggles it twice | **fixed** |
| 9 | Tests | — | Leak warnings and display-server errors in the suite's logs hide real errors | **fixed** (the counts); leaks left |

### 1. The F2 view and F9 panel name a course material on a car's pixels

`race.gd:1998` (`matid_at`). The material view (`r4_matid`) only recolours the course shader. The cars, lights and HUD
keep their colours, and `matid_at` decodes any colour into an id. Many of the cars' colours fall on a valid id.

- **Test:** race on course 15, F2 view on, 231 pixels sampled on the player's car. 75 of them were named as course
  materials (`tp002e_cl7c48`, `tp002c_cl7c91`, …).
- **Consequence:** F9 can give a texture shift to a material the player never clicked, and F2 writes wrong names
  into `materiaux_notes.txt`.
- **Fix:** accept only colours exactly on the 16-level grid (each channel within 0.01 of k / 15). Alternatively, draw
  everything that is not the course as id 0 in this view (a global read by the car and light shaders).
- **Fixed:** `matid_at` takes a colour only when each channel is within 1 of a multiple of 17 (`MATID_SLACK`).
  Measured: 10,937 of the course's pixels are exactly on the grid and all of them are still named; none of the 231
  pixels of the car. `capture_test` probed a point on the car (and got a wrong name): it now probes the road.

### 2. `CarView._mask_pages` never empties

`car_view.gd:1452` and `1478` (`_page_image`). For the projected shadows' mask (`_mask_copy`), every texture page of
every car built is kept in a static dictionary as an RGBA8 `Image` (256 × 256, 256 KB). `_mask_meshes` is capped at 64
entries; `_mask_pages` has no cap. Projected is the default shadow style (`video/car_shadows` 2).

- **Test:** 80 cars built one after the other and freed, as the car picker does.
  - `_mask_pages`: 868 images;
  - static memory: from 110 MB to 340 MB, about 2.9 MB per car;
  - at that rate the 635 cars would take about 1.8 GB.
- **Consequence:** in a long session in the menus (the car picker, the garage), the memory keeps growing.
- **Fix:** keep the results (`_opaque_rects`, `_alpha_of`) but not the images: drop `_mask_pages[path]` once the
  mask copy is built, or cap it as `_mask_meshes` is.
- **Fixed:** capped at 64 pages (`MASK_PAGES`), emptied with the rectangles' answers past it. The same 80 cars:
  static memory from 109 MB to 130 MB, and flat (128 MB after 20 cars, 130 MB after 80).

### 3. `WheelInput.shutdown()` on a dead helper

`wheel_input.gd:588`.

```
if _pipe:
	_line("QUIT")    # on a write error, _line sets _pipe = null
	_pipe.close()    # then: a method called on null
```

- **When:** the helper (`r4_ffb`) has already stopped (the wheel unplugged, a crash), and the game turns the force off
  or quits.
- **Consequence:** a script error, and the function stops before `OS.kill(_pid)`, so a hung helper is left running.
- **Fix:** keep the pipe in a local variable (`var p := _pipe`), close that one, and always reach the `kill`.
- **Fixed** that way. Test: a helper already exited (`/bin/true`); the writes to it make `_line` let go of the pipe
  (the case is real), and `shutdown()` then ends without an error, `_pid` back to -1.

### 4. `records.cfg`: parse errors ignored

`race.gd:2215` to `2289` (`_load_records`, `_save_records`, `_save_best_lap`, `add_top`, `records`). Every function
does `cfg.load(RECORDS)` without looking at the result, then `cfg.save(RECORDS)`.

- **Test:** a `records.cfg` with valid records, then a broken line. Godot keeps what it read before the error (the
  records above the line were kept), and the next `add_top` rewrites the file without everything after the faulty
  line.
- **Consequence:** a file damaged in its middle (the game killed during a save, an edit by hand) silently loses the
  records and top-10 entries that follow the damage.
- **Fix:** on an error other than `ERR_FILE_NOT_FOUND`, copy the file to `records.cfg.bad` before the first save and
  say so in the log. A single helper (load, check, save) for the five functions would also remove the repeated code.
- **Fixed:** the six readings go through `Race._records_cfg()`. A file that cannot be read whole is copied, once a
  session, to `records.cfg.bad-<time>` (a warning gives its path) before anything is saved over it. Test: a file with
  a faulty line in its middle; one copy made, holding the lines the save then dropped.

### 5. `surroundings()` per vertex in `ps1_car_env`

`shaders/ps1_car_env.gdshaderinc:147` and `166`. `surroundings()` takes the mean brightness of the cube: 6 faces × 9
directions, 54 `cube()` reads, each with a choice among 6 samplers. It runs in `vertex()` for every vertex of every
car drawn with the modern reflection pass, and its result is the same for the whole car (the comment says so).

- **When:** the modern pass is on (the intro, the replay, "Reflections in race", the main menu's demonstration).
  For 8 cars of a few thousand vertices each, that is several hundred thousand texture reads per frame, again in each
  cube face that sees the cars.
- **Measured** (the lab's AMD Radeon iGPU, RADV RENOIR; Grand Prix on WONDERHILL, 7 rivals, the body reflections on
  as always while racing, `Main._race_settings`; the GPU time of all 61 viewports, 300 frames, two runs each):
  4.10 ms a frame as it is, 3.95 ms with `surroundings()` replaced by a constant (the main view: 1.72 against
  1.68 ms). About 0.15 ms, 4 % of the GPU's frame: much less than the count of reads suggested. Left as is: the
  fix (a pass or a read-back per cube) costs more in code than it would save.
- **Fix:** work it out once per cube, for example one pixel per cube averaged on the GPU (a 1 × 1 `SubViewport`, or
  the faces' last mip level), or on the CPU from the faces read back at a low rate. Pass it as a uniform per car or as
  a global per cube.

### 6. A wheel not named in `WHEEL_NAME` drives the menus

`wheel_input.gd:106`, `menu_stick.gd:57` (`_pad`). A device is a wheel only if it is enabled and chosen in OPTIONS > Wheel, or
if its name matches `WHEEL_NAME`. Any other wheel is read as a pad. A pedal on axis 1 resting at ±1 is a stick held
down: the menus scroll without end. This was the Formula Force EX on Windows, fixed by its name (`8fbd5b34`). The next
unknown wheel will do the same.

- **Fix that does not depend on names:** in `MenuStick`, take an axis into account only once it has been seen near 0
  (|v| < 0.2) since its device connected. A pad's stick rests at 0 and is taken at once; a pedal resting at an end is
  ignored until it is pressed and released. `WheelInput.heard` already keeps a similar per-axis state.
- **Fixed** a little more strictly: an axis of a connected device counts only once it has *rested* under 0.2 for
  0.25 s (`MenuStick.ARM_NEAR`, `ARM_REST`); a separate pedal pressed passes through 0 without resting there, and on
  its release rests at its end again. Its state is dropped when the device goes (counted again when it comes back).
  The tests' simulated devices, never connected, count at once.
- **Tested** on the logic (`MenuStick._axis`, a device marked connected): a pedal resting at +1, pressed through 0,
  to -1 and released gives 0 all along; a stick resting at 0 for 0.3 s then pushed gives its value at once.
- **Still not covered:** a device whose axis Godot has not heard yet reads 0 (Linux, before the first motion), so
  such a pedal counts as resting; and pedals combined on axis 1 (resting at 0) still scroll when pressed. Not seen on
  real hardware, which the sandbox has none of.

### 7. Debug keys outside debug mode

`race.gd:1361` to `1377`. F1 (debug panel), F2 (material view; a click writes `user://materiaux_notes.txt`), F3
(HEAVEN AND HELL's secret) and F12 (capture) are read in every build, while F9 and F10 check `Settings.debug`.

- **To decide:** if F12 should stay available to every player (it is how captures are made), gate only F1 and F2,
  or document them as player keys.
- **Decided: debug mode only.** The race's F keys in `Race._debug_keys`, which returns outside debug mode; F12 in the
  menus (`Main._input`) and F11 (`PerfOverlay`) the same. README and `docs/game.md` say so.

### 8. The HUD toggle without `PressGuard`

`race.gd:1427`, `pad_input.gd:316`. The view's button counts a press only after 150 ms released (`PressGuard`), because
a bouncing button changed the view twice. The HUD's button (`hud`, Select / H) has no such guard, so a worn Select
button can hide and show the HUD in one press.

- **Fix:** a second `PressGuard` for `hud`, as for `view`.
- **Fixed** that way (`PadInput._hud_guard`). `race_keys_test` waits 200 ms between its two presses.

### 9. Noise in the suite's logs

- **The leaks** (see the baseline): each test that leaks should free what it made (a race, its viewports)
  before quitting, as `race_keys_test` does. Otherwise a new leak in the game itself goes unseen among them.
- **The display-server errors:** let `run_suite.sh` leave out `keyboard_get_keycode_from_physical` from the error
  count in headless runs, or let those tests skip the physical keys when `DisplayServer.get_name() == "headless"`.
- **Fixed:**
  - the display-server errors at their source: `RenderFixes.key_name` (the shortcuts' names in OPTIONS > Fixes) no
    longer asks for the keyboard layout without a display;
  - `run_suite.sh` counts the exit leaks on their own (`leaks objects/resources` after `warnings`), out of `errors`
    and `warnings`;
  - `gp_test`'s leak (34 objects): the rivals' reference cycle (`RivalCar.ai` and `RivalAI.rivals`) is now broken at
    its end, as `Race._drop_ai` does.
- **Result:** the whole suite again (2026-11-23), 96 tests: 0 errors and 0 warnings in every test. 30 tests still
  leak at exit, from 1 object (`time_attack_test`, `quit_test`) to 60 (`benchmark_test_2`). With `--verbose`, they are
  mostly the audio's playbacks (`AudioStreamPlaybackWAV`, Ogg) of a race freed in the frame the test quits in
  (`docs/rendering.md`, "Sound memory leaks on exit"), and they vary from run to run (`race_keys_test`, `wheel_ff_test`
  leaked in some runs, not in others). Freeing them means ending each of these tests as `race_keys_test` does: the race
  freed, two frames waited, then the quit.
- **Then fixed:** the tests end through `tests/test_exit.gd` (38 tests converted, then `view_press_test` and `preview_test`: their `return true`, `quit()` and
  end conditions), which stops the players, frees the scene and waits 3 frames and 150 ms before quitting.
  `wheel_order_test` also freed its holder node, never in the tree. The whole suite again: 96 tests, 0 errors, 0
  warnings; leaks in 14 tests, most of them 1 object.
- **Was open, then found:** one `RefCounted` with a reference count of 0 for each race built (8 in
  `grand_prix_test`, a season). Narrowed down by taking a race's parts away one by one (a `Race` without `Main`, then
  without its actors, shadows, reflections, music): only without the music did it go. It is Godot's load token
  (`ResourceLoader`'s, a plain `RefCounted`) of the race's song, asked for ahead (`SongLoader.prepare`, while the race
  loads: `ResourceLoader.load_threaded_request`) and taken only at the GO (`fetch`, `load_threaded_get`): a race left
  before the GO left the token, and the song in it (7 MB), for the whole session, a new one each race (a song
  `prepare`d alone, without a race, leaks the same). **Fixed:** every song asked for is taken in once read, fetched or
  not (`SongLoader._settle`, a coroutine while some are pending; into the cache of the last 4 songs). Every test that
  leaked one (`grand_prix_test`, `quit_test`, `lounge_test`, `time_attack_test`...) no longer leaks, with the imported
  assets and with `--raw-assets`.

## Checked without finding anything

- **Replay determinism:** random numbers in lot 1 are only in the fireworks, the music choice and the announcer's
  calls (`course_actors.gd:448`, `race.gd:1204`, `announcer.gd:136`), none in the simulation. The fireworks' boxes
  are never 0 (`course_0015`, the only course with them), so `_rand() % box` never divides by 0.
- **Restart:** `restart()` makes a new car, AI, intro, sound and replay. `music.finished` is connected again on the
  lent player, but the old connection goes with the freed `RaceAudio`.
- **`await` on `frame_post_draw`** (`capture`, the F2 click, `HudBloom`, `TexShiftPanel`): the race is paused or
  stays alive meanwhile; only an exit in that frame would print an error.
- **The headlight slots** (`_update_lamps`): a free or fading slot is always found for a wanted car.
- **The rivals' cubes** (`RivalCubes._pick`): a car moved from one cube to another keeps a consistent layer.
- **`PressGuard`**, the brake ramp and the pad bytes (`pad_input.gd`).

## Not covered in this pass

- `car_lights.gd` (trails, afterimages) and the wheel, sticker and tyre code of `car_view.gd` (lines 478 to 1230):
  read only by their structure.
- `course_actors.gd` beyond the fireworks, the reset and the random numbers.
- The HUD's styles (`hud_modern.gd`, `hud_classic.gd`, `hud_digital.gd`) and `hud_bloom.gd` beyond its bake.
- The shaders other than `ps1_course` and `ps1_car_env`.

## Priorities

1. ~~#2 (memory in the menus) and #1 (wrong material picked by F9)~~: fixed.
2. ~~#4 (records) and #3 (wheel helper)~~: fixed.
3. ~~#6 (wheels in the menus)~~: fixed.
4. ~~#5 (performance)~~: measured, 4 %, left as is.
5. ~~#8, #7, #9~~: fixed (the 30 tests' exit leaks left).

# Lot 6: settings, files, export

Review of 2026-11-23, at commit `f2f89216`. Nothing changed during the review.

| Scope | Files |
|---|---|
| The player's files | `settings.gd`, `gp_progress.gd` (the season, the garage, the trophies), `race.gd` (records: #4) |
| The data | `asset_path.gd`, `raw_assets.gd`, `r4_assets.gd`, `song_loader.gd` |
| The rebuild from the disc | `rebuild_screen.gd`, `scripts/rebuild/` (16 files, 2,000 lines: read by their frame, not step by step) |
| The export and the publication | `export_presets.cfg`, `tools/publish_clean.sh` |

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| 10 | Data loss | `settings.cfg`, `gp_progress.cfg` and `gp_season.cfg` have #4's flaw: a parse error ignored, the next save drops what follows the faulty line | **fixed** |
| 11 | Data loss | The saves write the file in place: a game killed or a power cut during a save leaves a cut file, and then #10 | **fixed** |
| 12 | Crash | `RawAssets._cache` is written by a worker thread (a song read ahead) while the main thread reads textures through it | **fixed** |
| 13 | Hang | The rebuild from the disc stays on "Rebuilding..." for good when a step meets a script error (a file that cannot be written) | **fixed** |
| 14 | Minor | `publish_clean.sh`'s guard checks only the files added, in a list of folders | **fixed** |

### 10. The other saves have #4's flaw

`settings.gd:92` (`load_file`), `settings.gd:287` (`save`), `gp_progress.gd` (`record_win`, `record_extra_trial`,
`unlock_all_cars`, `save_season`, and the readings). Each does `cfg.load(path)` without looking at the result, then
`cfg.save(path)`. #4 showed what Godot does with a file that has a faulty line: it keeps what comes before it, and the
next save writes the file without the rest.

- **What is at stake:** `gp_progress.cfg` holds the garage, the trophies and the Extra Trials won, the game's only real
  save; `settings.cfg` the inputs, the wheel's calibration, the players' names.
- **Fix:** the copy aside of #4 (`Race._records_cfg`) made a shared helper (load, copy to `<file>.bad-<time>` on an
  error other than "not found", once a session), used by `Race`, `Settings` and `GpProgress`.

### 11. The saves are not atomic

`ConfigFile.save` opens the file for writing and writes it in place. A save cut short (the game killed, a crash, a
power cut, a full disk) leaves a cut file: at the next start, #10 then drops what was lost and what follows.

- **Fix:** in the same helper, write `<file>.tmp` and rename it over the file (`DirAccess.rename_absolute`), as
  `RebuildScreen` already does for the pack.
- **#10 and #11 fixed** in one helper, `scripts/safe_config.gd` (`load_into`, `read`, `save`), used by `Race` (the
  records, #4's own copy aside moved into it), `Settings` and `GpProgress`. Test: a `gp_progress.cfg` with a faulty line
  between the garage and the trophies; an Extra Trial won then: the file copied aside (the copy holds the trophies the
  save drops), the save written, no `.tmp` left.

### 12. `RawAssets._cache` used by two threads

`raw_assets.gd:21`, `load_file` (lines 26 and 57). In a game whose data comes from the disc (`AssetPath.raw`: the
"data from the disc" presets, the gitlab.com releases), `SongLoader.prepare` reads the race's song ahead on a worker
thread (`_read_raw` → `RawAssets.load_file`), while the main thread loads the race's textures through the same
function. Both read and write the static `_cache` dictionary at the same time; Godot's dictionaries are not safe for
that.

- **When:** a race's loading (`Race._build_sound` asks for the song), the menus' songs (`MusicPlayer`).
- **Consequence:** rare, and hard to tell apart: a crash, or a cache entry lost (a texture read twice).
- **Fix:** a `Mutex` around `_cache` (the reading of the file itself stays outside it).
- **Fixed** that way (`RawAssets._lock`). Not reproduced (a race between threads); `raw_assets_test` and
  `rebuild_test` pass.

### 13. The rebuild can hang

`rebuild/r4_rebuild.gd:42` and `rebuild_screen.gd:117`. `R4Rebuild.run` does `var ok: bool = script.call("run", self)`.
A step that meets a script error returns `null`, and assigning it to a `bool` stops `_work` on its worker thread
before it sets `_finished`. `RebuildScreen` then shows "Rebuilding..." for good, without any message. The writing
functions (`write_json`, `write_bytes`, `rebuild_obj.gd:181`) do not check that the file opened: a folder that cannot
be written, or a full disk, gives exactly such an error.

- **Fix:** `var ok: bool = script.call("run", self) == true`, `write_*` reporting a file that does not open
  (`say`, and the step failing), and `_work` setting `_finished` whatever happens.
- **Fixed:** `run` takes a step returning anything but `true` as failed; every file the steps write goes through
  `R4Rebuild.write_*` (`write_text` added, for `rebuild_obj` and `rebuild_courses`' .mtl), which count a file that
  cannot be written (`write_errors`, the step failing) and say why; `RebuildScreen` shows that line with "step N
  failed".

### 14. `publish_clean.sh`'s guard

`tools/publish_clean.sh:57`. The check against the game's data only looks at the files *added* since the last
publish (`--diff-filter=A`) and at some folders. An original picture put under a new name in `data/menu/` (whose
original files are left out one by one, `EXCLUDE`) would go through. The published tree is clean today (597 files:
no game picture, sound or model).

- **Fix:** check the whole tree, with the list of `data/menu/` and `data/fonts/` files allowed (today: the themes and
  the R4GE logos).
- **Fixed** that way (`DATA_OK`). Checked: a dry run on today's tree goes through; a list with an unknown picture in
  `data/menu/` is refused.

## Checked without finding anything

- **The rebuilt pack** is written to `R4.pck.tmp`, then renamed (`rebuild_screen.gd:144`), and its version is checked
  before use (`R4Assets.use_rebuilt`).
- **The pack's location:** next to the executable when that folder can be written, else `user://` (`rebuilt_pack`).
- **`AssetPath.of`** goes through the custom cars' aliases for each path: 2 of them, negligible.
- **The export presets:** the "no game assets" and "data from the disc" presets leave out the same files as
  `publish_clean.sh`.
- **`settings.gd`'s `loaded`** is set but read nowhere (dead, harmless).

## Priorities

1. ~~#10 and #11~~: fixed (`SafeConfig`).
2. ~~#12 and #13~~: fixed.
3. ~~#14~~: fixed.

# Lot 5: VS BATTLE and LINK BATTLE

Review of 2026-11-23, at commit `64aebdcf`. Nothing changed during the review.

| Scope | Files |
|---|---|
| The split screen (2 to 4 players) | `vs_race.gd`, `vs_menu.gd`, `vs_car_panel.gd`, `player_inputs.gd` |
| The network (two machines) | `net_link.gd` (ENet, the pads, the LAN beacon, UPnP), `net_race.gd` (lockstep, checksums), `net_menu.gd` (the lobby) |

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| 15 | Desync | The two machines of a LINK BATTLE compare only the protocol's version, not the game's: two different releases connect, and their races drift apart | **fixed** |
| 16 | Input | VS BATTLE: each player's pad is found once, at the start; a pad that drops out and comes back may get another device number, and its player can no longer drive | **fixed** |
| 17 | Minor | LINK BATTLE: the name sent by default is the computer's login name; the router's port mapping is named after the original game; a host name resolved on the main thread | **fixed** |
| 18 | Minor | LINK BATTLE: once out of sync, the checksums are no longer erased; a car entry from the other side is not checked for its form | **fixed** |

### 15. No check of the game's version between the two machines

`net_link.gd:22` and `:245`. The `hello` carries `VERSION` (2), the protocol's version, changed by hand when the
messages change. The game's own version (`application/config/version`, "1.0.0", shown on the main menu) is the same for
every release; the releases differ only by their commit (`stable-<version>-<date>-<sha>`), which the game does not know.

- **Consequence:** a player with last week's release and one with today's connect without a word. Each machine runs
  the whole race from both pads (lockstep), so any change between the two in the physics, the AI or the courses' data
  sends the races apart. The checksum (`NetRace.checksum`, every second) then shows "OUT OF SYNC" after the fact, and
  the race goes on, each screen showing a different race.
- **Fix:** the build's identity in the `hello`, the game refused when it differs ("a different version of the game", as
  for the protocol). The CI writes the commit into the build (`application/config/version` = `1.0.0+<sha>`, or a small
  file), which the main menu can show too.
- **Fixed:** the CI writes the commit into `godot_r4/build_id.txt` before the export (`tools/clean_repo/.gitlab-ci.yml`;
  the presets pack `*.txt`); `NetLink.build_id` reads it ("dev" without it); the guest's `hello` carries it and the host
  refuses another one: "a different version of the game (dev here, abc1234 there)". The protocol's `VERSION` went to 3
  (the hello's new field). The main menu shows the build after the version number. Tested with two instances, one
  given another build: refused with that message; the same build: connected.

### 16. VS BATTLE: the pads found only at the start

`vs_race.gd:117` (`_assign_pads`). Each player's device number is resolved once (`PlayerInputs.resolve`). The one-player
races look it up every tick (`PadInput.solo_pads`), the VS BATTLE does not, and nothing in the race listens to
`Input.joy_connection_changed`.

- **When:** a wireless pad whose battery runs out, or a cable pulled, then put back during the race. Godot may give the
  pad another number (with several pads, it takes the first free one).
- **Fix:** `_assign_pads` again on `Input.joy_connection_changed` while the race runs (the choices are by name, so the
  pad is found again whatever its number).
- **Fixed** that way (`VsRace._on_joy_changed`). Not tested: the sandbox has no pad to unplug.

### 17. LINK BATTLE: names and blocking

- **The login name:** `NetLink._init` (`net_link.gd:59`) takes `USER` / `USERNAME` as the default name. It is replaced
  by player 1's name at the start (`Main._names_changed`), but when that name is empty the login name is what the host
  broadcasts on the LAN every second and what the other player sees. Fix: "PLAYER" as the default.
- **The router:** the UPnP mapping is named "Ridge Racer Type 4 link" (`net_link.gd:362`), which the player sees in their
  router's page: the original game's name in a text shown to the player. Fix: "R4GE link".
- **Blocking:** `join_game` resolves a host name with `IP.resolve_hostname` (`net_link.gd:108`) on the main thread: a
  slow or absent DNS freezes the lobby for seconds. Fix: `IP.resolve_hostname_queue_item` and its status polled.
- **Fixed** all three: "PLAYER" by default; the mapping named "R4GE link"; the host name resolved on IP's own thread,
  the connection made by `poll` once it is (a name not found: "the host's address could not be found"). Tested: a
  guest joining `localhost` connects.

### 18. LINK BATTLE: small robustness points

- **The checksums:** once out of sync, `NetRace._compare` (`net_race.gd:246`) returns at once and no longer erases the
  frames' checksums, which then pile up for the rest of the race (two a second). Fix: erase them before the early
  return.
- **The other side's car:** the lobby's `car` message (`net_menu.gd:412`) puts the entry received into a path
  (`res://data/cars/car_%s/car.json`) and only checks that the file exists. Fix: accept only four digits.
- **Fixed** both: the pair of checksums dropped after the desync too; the entry taken only as four digits.

## Checked without finding anything

- **The messages received** (`net_menu._on_message`, `net_race._on_message`, `net_link._receive`): their sizes checked,
  the values clamped (course, laps, cars, level, stage, delay); `bytes_to_var` never decodes objects.
- **The pads' exchange** (`net_link.send_pads`, `_receive_pads`): every frame not acknowledged sent again, at most 64;
  the lockstep keeps the two sides within the delay (2 to 10 frames), far under that.
- **The lockstep** (`NetRace._physics_process`): a frame runs only with both pads; the side ahead waits, the side behind
  runs two frames a tick to catch up; the pause stops both.
- **The simulation's random numbers:** only in what is drawn or heard (fireworks, the announcer, the music), as lot 1
  found; the checksum covers the cars, `link_test` runs a race on two instances without a desync.
- **The VS BATTLE's laps and end:** the first player past the last lap wins; two players in the same frame: player 1
  (players counted in order).

## Priorities

1. ~~#15~~: fixed (the build in the hello).
2. ~~#16~~: fixed.
3. ~~#17 and #18~~: fixed.

# Lot 4: menus and navigation

Review of 2026-11-23, at commit `11193dba`. Nothing changed during the review.

| Scope | Files |
|---|---|
| The flow between the screens and the races | `main.gd` (`_launch`, `_back`, `_after_race`, `_quit`, the options' opening and closing) |
| The options | `options_menu.gd`, `input_tab.gd`, `wheel_tab.gd`, `music_tab.gd`, `cheat_tab.gd`, `settings.gd` (its saving) |
| The player's own files | `music_list.gd` (Music/), `sticker_list.gd` (Sticker/) |
| The modes' menus | `grand_prix_menu.gd` and `gp_season.gd` (the season's save and resume), `time_attack_menu.gd`, `extra_trial_menu.gd`, `garage_menu.gd`, `car_chooser.gd` |

`car_picker.gd` (the car's 3D preview, 1,075 lines), `debug_menu.gd` and `title_screen.gd` were read by their structure
only: the first's memory was #2, the others are the debug mode's or have no file nor thread.

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| 19 | Minor | Each step of an option's slider writes the whole settings file: dragging a slider writes it dozens of times a second | **fixed** |
| 20 | Memory | The player's stickers are read whole, whatever their size, and all of them as soon as the list is opened | **fixed** |
| 21 | Crash | A season file with values out of range (damaged, or edited by hand) is used as it is: the Grand Prix's menu then indexes its tables out of their bounds | **fixed** |
| 22 | Minor | `Main._back` assumes the race is still there | **fixed** |

### 19. The settings written at each step of a slider

`options_menu.gd:639` (`_store`), `settings.gd:288` (`save`). A slider's `value_changed` calls `_store`, which calls
`Settings.save()` each time: every value gathered again (names, volumes, inputs, the wheel's calibration) and the
whole file written (since #11: a `.tmp` written and renamed). Dragging a slider with the mouse gives a step per pixel.

- **Consequence:** dozens of file writes a second while a slider is dragged; on a slow disk or a network folder, the
  options stutter.
- **Fix:** the save put off to the end of the frame, once (a `_save_pending` flag and `call_deferred`), or to the
  slider's release (`drag_ended`) for the sliders.
- **Fixed:** `Settings.save_soon` writes once at the end of the frame however many times it is asked for in it; the
  options' `_store` and the Input and Wheel tabs use it; `Main._quit` writes what is pending. `options_test` and
  `wheel_tab_test`, which read the file just after a change, write it first (`Settings._flush_save`).

### 20. The stickers read whole

`sticker_list.gd:49` (`texture`) and `scan`. A picture in `Sticker/` is read at its full size, made RGBA8 and sent to
the GPU as it is ("any size"), kept for the whole session; `scan` reads every one of them as soon as the list is made.
The decal square it is drawn in is at most 256 texels across.

- **Consequence:** a few phone photos (4,000 × 3,000: 48 MB each in RGBA8) in the folder take hundreds of MB of memory
  and video memory as soon as the colour and decals panel is opened.
- **Fix:** each picture brought down to 256 × 256 at most (`Image.resize`, keeping its ratio) when it is read; `scan`
  checking only the files' extensions, the pictures read when shown.
- **Fixed:** brought down to 256 on the longer side (`StickerList.MAX_SIDE`, Lanczos) when read. `scan` still reads
  each picture once (to leave out the unreadable ones), now kept small. Tested: a 2,000 × 1,000 picture is read as
  256 × 128.

### 21. The season's values not checked

`gp_season.gd:176` (`from_dict`). The team, the maker, the race, the car and the bracket are taken as they are from
`gp_season.cfg`; the Grand Prix's menu and race then read their tables with them (`HEATS[season.heat()]` in the menu,
the team's rivals in `Race`, the courses by race).

- **When:** a file damaged (#10 now copies it aside, but the values read before the faulty line are still used) or
  edited by hand: a team 7 or a race 12 stops the menu with an index out of bounds.
- **Fix:** each value clamped to its range (team and maker 0 to 3, race 0 to 7, car 0 to 18, places and tries their
  lengths), or the season dropped when one is out of it.
- **Fixed:** every value clamped (`GpSeason.from_dict`, `_ints`: places and tries back to 8 values). Tested: team 9,
  maker -2, race 12, car 40, bracket 7, two places and tries not an array read as team 3, maker 0, race 7, car 18,
  bracket 3, the places filled in with -1, the tries the defaults; a season saved and read back unchanged.

### 22. `Main._back` without a race

`main.gd:1101`. `_back` (the race's `exit_requested`) reads `_race.finish_pos` and the like, then frees the race and
sets `_race` to null. A race freed with `queue_free` still runs until the end of the frame: a second `exit_requested`
in that frame (two physics ticks in one slow frame) would call `_back` again with `_race` null. Every place that emits
it emits once (the fades, the pause's EXIT, the VS BATTLE's end, the LINK BATTLE's leave), except the replay's end of
recording, which the replay's fade-out always comes before.

- **Fix:** `if _race == null: return` at the start of `_back`.
- **Fixed** that way.

## Checked without finding anything

- **The races' launch** (`Main._launch`): a race still there is freed, not orphaned; the loading screen's callbacks
  hold the race's id, not the race (a race left during its loading).
- **The player's songs** (`MusicList`): read on worker threads, not through `RawAssets` (not #12's case); a folder that
  cannot be made or read gives an empty list.
- **The lobby and the VS BATTLE's pages:** lot 5.
- **The Cheat tab:** its password is in the source, which is published; it guards a cheat, not a secret.
- **The texts shown:** no mention of the original game outside the disc image's own file name (`GameDisc.NAME`, which
  the player must find).

## Priorities

1. ~~#21 and #22~~: fixed.
2. ~~#20~~: fixed.
3. ~~#19~~: fixed.

# Lot 7: the native module, for crashes

Review of 2026-11-23, at commit `2ff47ae1`. Nothing changed during the review. `native/src`, 6,800 lines of C++ (the
generated bindings included). The ported core (`r4_car_core.cpp`, `r4_ai_core.cpp`, `r4_rival.cpp`, `r4_path.cpp`)
was read only for crashes, as agreed: its arrays are reached by indices wrapped into their range (`R4Path.idx`,
`% n`), and the replay's `restore` only ever reads back its own `snapshot`.

The rest reads data that comes from outside the game: the player's disc image (`r4_disc.cpp`), R4.BIN and the VRAM
(`r4_archive.cpp`), and what the rebuild makes of them (`r4_course.cpp`, `r4_car.cpp`, `r4_seq.cpp`).

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| 23 | Crash | The rebuild's native parsers trust their data; a truncated or damaged disc image that still holds the right files is read past its buffers | **fixed** (the disc checked) |
| 24 | Minor | The XA decoder's shift can go negative on damaged sectors (an undefined shift in C++) | **fixed** |

### 23. The native parsers trust their data

- **`R4Course.geometry`** (`r4_course.cpp:233`): the 20 offsets of the course's database read without checking its
  size (80 bytes read from a 16-byte buffer, tested: no error, no crash that time, an undefined behaviour);
  `desc_end - desc` can wrap round below zero; every record (`w[k] + r * rec_size(k)`) read without checking it is
  inside the buffer.
- **`R4Seq.render`** (`r4_seq.cpp:140`): the VAB's header, its tones and the SEQ's first bytes read without their sizes;
  the MIDI events' loop reads `tr[i]` past the end when the data has no end marker where it should.
- **`R4Disc.read_file`** (`r4_disc.cpp:76`) returns a shorter buffer when a sector cannot be read (a truncated image),
  without saying so: that buffer goes to these parsers.

The disc is checked only for its files' presence (`SYSTEM.CNF`, `R4.STR`, `R4.BIN`, `SLUS_007.97`): a download cut
short, or a bad rip, passes, and the rebuild then reads past its buffers on a worker thread. The other parsers
(`R4Disc.open`, `R4Archive.parse_arc` and `parse_tim`, `R4Vram`, `xa_decode`) check their bounds.

- **Consequence:** with the expected disc, nothing (`rebuild_test` compares every file with the Python tools'). With a
  damaged one: at best wrong data, at worst the whole game crashes during the rebuild, without the message #13 now
  gives.
- **Fix:** check the disc image before rebuilding: the sizes of `R4.BIN`, `R4.STR` and `SLUS_007.97` and the MD5 of
  `R4.BIN` against the known disc's (`R4Rebuild.open`), and say "this disc image is damaged or is not the expected
  one" otherwise. One check covers every parser; hardening each of them can come later.
- **Fixed:** `R4Rebuild.open` checks the three files' sizes (`DISC_SIZES`) and R4.BIN's MD5 (`R4BIN_MD5`, 0.1 s), and
  says why it refuses (`R4Rebuild.error`, shown by `RebuildScreen`). Tested: the lab's disc passes; a copy with one
  byte of R4.BIN changed is refused ("this disc image is damaged or is not the expected one (R4.BIN)").
  `rebuild_test` and `rebuild_screen_test` pass.

### 24. The XA decoder's shift

`r4_disc.cpp:139` and `:172` (`xa_music`, `decode_groups`). `shift = 12 - (byte & 15)` is negative for 13 to 15, which
only damaged sectors hold; `1 << shift` with a negative shift is undefined in C++ (in practice a huge factor, the
sound saturated). FFmpeg's decoder, which this one follows, takes such a shift as 0.

- **Fix:** `shift = std::max(0, 12 - (byte & 15))`, in both places (the same in `spu_decode`, `r4_archive.cpp:238`,
  whose `shift` is `byte & 15` and so never negative: nothing to do there).
- **Fixed** in both places; the native module rebuilt for Linux and Windows (the Windows DLL needing the same system
  DLLs as before). The whole suite with it: 96 tests, 0 errors, `determinism_test` 10 checksums of 10 equal.

## Checked without finding anything

- **`R4Disc.open`:** the ISO 9660 directory's records checked against the sector and their name against the record.
- **`R4Archive`:** the archive's table and the TIMs' headers checked against the data's size before use;
  `R4Vram.word` masks its coordinates; `page_image` keeps the CLUT index inside the VRAM line.
- **`R4Disc.xa_decode`:** its blob's header and sector count checked against its size.
- **Threads:** each thread opens its own `R4Disc` (`GameDisc.open`, `XaMusic`); the native classes hold no shared
  state.

## Priorities

1. ~~#23~~: fixed (the disc image checked before the rebuild).
2. ~~#24~~: fixed.

# Lot 8: tests and docs

Review of 2026-11-23, at commit `650e23f7`. Nothing changed during the review.

| Scope | What was checked |
|---|---|
| The tests | `tests/*.gd` (95 scripts, 94 lines of `suite.txt`): which can fail, which are in the suite, what guards this review's fixes |
| The docs | `README.md`, `docs/*.md` (this file aside): the paths named, the `Class.member` named, the command line's options |

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| 25 | Tests | 61 of the suite's 94 lines fail only on a crash or a script error: what they measure is printed, their exit code 0 whatever it is | **fixed** |
| 26 | Tests | This review's fixes were checked by temporary tests, since deleted: nothing in the suite guards them | **fixed** |
| 27 | Docs | Two references to what no longer exists | **fixed** |

### 25. Tests without a verdict

`run_suite.sh` takes a test's exit code, the script errors (a "Debugger Break": 70) and the `ERROR` lines. 61 lines
of `suite.txt` (out of 94) never exit with anything but 0: no `quit(1)`, no exit code passed to `TestExit`, no
`push_error`. They catch a crash or a script error, not a wrong result. Among them:

- `determinism_test` prints "DIVERGED" when the two runs differ (`determinism_test.gd:55`), and exits 0;
- `course_switch_test` prints "FAIL" (`:78`, `:81`), and exits 0; `vs_test` the same (`:57`);
- `wheel_order_test` prints the count of wheels and plates in the wrong order; `gp_season_test` the messages missing
  and the cars out of their stage; neither fails on them.

The others print values, pictures or orders (`grand_prix_test`, `hud_test`, `shadow_view`...) whose reading needs an
eye: they stay smoke tests, and that is their part. The last suite run (2026-11-23) has no "FAIL" nor "DIVERGED" line in
its logs.

- **Fix:** an exit code 1 (`TestExit.finish(self, 1)`) in the tests that already work out a verdict:
  `determinism_test`, `course_switch_test`, `vs_test`, `wheel_order_test` (wrong > 0), `gp_season_test` (messages
  missing, cars out of stage); and `run_suite.sh` counting the lines that begin with `FAIL` as errors, for the tests
  that print one without failing.
- **Fixed:** `determinism_test`, `course_switch_test`, `vs_test` (its music player's check, or a race that never ends),
  `wheel_order_test` and `gp_season_test` exit 1 on a failure, and `capture_test` on its new check (#26). `run_suite.sh`
  counts a test's lines beginning with `FAIL` among its errors and lists them in the summary (checked: two such
  lines, two errors; "FAILURE" not counted). The messages naming `expected_error` are left out of the counts (a file
  `review_checks_test` damages on purpose). `docs/validation.md` says so.

### 26. This review's fixes without a test in the suite

Each fix was checked by a temporary test (`tests/_*_tmp.gd`), deleted afterwards as the project's rule asks. Not
guarded by the suite today:

- `SafeConfig` (#10, #11): a damaged file copied aside, no `.tmp` left;
- `MenuStick`'s resting axes (#6): a pedal resting at an end ignored, a stick counted at once;
- the disc image's check (#23): a changed byte refused;
- the LINK BATTLE's build refused (#15), the host name resolved off the main thread (#17);
- the stickers brought down (#20), the season's values clamped (#21; `gp_season_test` checks only a normal round trip);
- `matid_at` on a car (#1; `capture_test` now probes the road, not the car).

- **Fix:** these temporary tests made permanent (headless, a second each, with their verdict), in `suite.txt`; the
  disc's needs a damaged copy of 600 MB, made and removed by the test in its own `user://`.
- **Fixed:** `tests/review_checks_test.gd` (headless, a second): `SafeConfig`, `MenuStick`'s resting axes, a sticker
  brought down (`StickerList.read`, split from `texture` so that the test reads a picture of its own, not the player's
  folder), the season clamped, the disc image accepted and a copy refused (only its first 64 MB, enough for R4.BIN: 1
  s). `tests/link_build_test.gd`, two lines of two processes: the same build connects (by `localhost`), another is
  refused. `capture_test` checks that none of 231 pixels of the car is named as a material. All in `suite.txt`.

### 27. Stale references in the docs

- `docs/rendering.md:23`: "the old code and `tests/vis_compare.gd` are in `backups/bench_2026-11-05/`": that folder is
  gone (the backups were removed: git keeps the history). Fix: name the commit instead.
- `docs/port.md:162`: `CarReflections.spread` no longer exists (the faces are spread by `_pending` and `in_turn`).
  Fix: name those.
- **Fixed** both.

## Checked without finding anything

- **The paths named in the docs** (`scripts/`, `tests/`, `shaders/`, `scenes/`, `tools/`, `config/`): all there, but the
  folder above, `config/tex_shifts.json` (written at the first Save of F9) and `data/rebuild.json` (inside a rebuilt
  pack).
- **The `Class.member` named in the docs:** all there, in GDScript or in the native classes the scripts extend
  (`CarPhysics.collide`, `RivalAI.step_cars`...), but #27's.
- **The README's command line options:** each one read by the code; the code's options not in the README are Godot's own
  (`--editor`, `--project-manager`, `--remote-debug`).
- **The 13 scripts of `tests/` not in the suite:** 12 debug tools run by hand (`render_cost`, `polycount`,
  `barrier_shots`, `lod_view`...: pictures, counts, timings), as their headers say. The 13th, `music_options_test`, is a
  test never put in the suite: it writes a song into `Music/Race`, which in the editor is the project's own folder
  (the player's songs), and removes it. Left out on purpose, it seems; in the suite it would need its own folder.

## Priorities

1. ~~#25~~: fixed.
2. ~~#26~~: fixed.
3. ~~#27~~: fixed.
