# Validation

The test suite and what each test checks. Back to the [README](../README.md).

## Running the suite

The suite runs with `tests/run_suite.sh` (the list: `tests/suite.txt`, one line per job,
`[realtime] [headless] name[:-- arguments]`, two tests run together joined by ` & `: both sides of a LINK BATTLE,
`link_test` and `link_menu_test`), or `tests/run_suite.sh "name:-- arguments" …` for a few lines. The tests run
several at a time (`JOBS`, 4), each in a sandbox: an invisible compositor on the GPU (gamescope without a screen, at
1000 Hz so as to limit nothing), without pad or keyboard (`/dev/input` empty, `/dev/hidraw*` replaced by `/dev/null`,
through bubblewrap) and in its own process space: no window on the desktop, no focus taken, no real input. Each has
its own `user://` (`XDG_DATA_HOME` = `tests/logs/run/<log>/`, its captures stay there): it starts as from a first
launch (without settings), the tests do not see each other's files, and the player's data is never touched (checked:
a warning if it changed during the run).

Each test's line in the summary: its exit code, its errors (the `ERROR` and `SCRIPT ERROR` lines, and the lines it
prints beginning with `FAIL`: a check failed, whatever its exit code), its warnings, and apart its leaks at exit
(`leaks objects/resources`); left out, the sandbox's noise (the V-Sync fallback, the headless display's keyboard
layout) and the messages naming `expected_error` (a file a test damages on purpose: `review_checks_test`). A test
with a verdict exits 1 on a failure; the tests end through `tests/test_exit.gd` (`TestExit.finish` / `end`: the
scene freed and a few frames waited, no leak at exit).

By default a test runs accelerated (`--fixed-fps 60`: each frame advances 1/60 s of game time, whatever time it took;
the same race frame for frame, the 30 Hz ticks two frames apart as on a 60 Hz screen); `realtime` runs it at the real
pace (at most 60 frames per second) for what follows the clock: the sound (read at its position), delays measured in
ms, and `determinism_test` and `link_test`: accelerated and without display, Godot's audio thread (Dummy driver)
sometimes crashed in the middle of the race (SIGSEGV in `AudioServer::_driver_process`, preceded by "The caller thread
can't call propagate_notification() on /root"); the race there starts its sounds tens of times faster per real second
than in the game, while the mixing thread goes through the playbacks: an engine crash (2 `link_test` pairs out of 12,
1 `determinism_test` out of ~10; none at the real pace over 12 pairs and 10 runs); `headless` without drawing
anything (`--headless`: neither window nor GPU) for the tests that capture nothing.

On the lab server (AMD Renoir iGPU, RADV, memory shared with the system) 4 tests at once take up to ~6 GB of
video memory and ~3 GB of RAM. On an NVIDIA GPU, a drawn test takes ~85 MB of the GPU's BAR1 (256 MB on a GTX 1080 Ti, shared with the desktop and the player's game,
which asks for more in a race; when it runs short, gamescope crashes at startup in the NVIDIA driver and the player's
editor can freeze): it waits while the player's game runs (a Godot that is neither a suite test nor an editor) and is
only started with `BAR_FREE` (185) MB free, itself and 100 MB of margin, i.e. one drawn test at a time; the others
wait. The logs and the summary go to `tests/logs/` (ignored by git and by Godot); `tests/logs/times.txt` keeps each
one's duration, the longest start first the next time. `VIS=1` shows them on the desktop instead; `FAST=0` everything
at the real pace; `RES`, `TO` (seconds per test), `TAG` (logs' suffix), `GARGS` (Godot's arguments). A script error
(Godot's debugger opened) counts as a failure. Only one run at a time (lock). The full suite (92 lines, 94 tests) takes ~13 min on the
lab server.

## Tests

- `tests/sim_test.gd`: the top speed reached equals **exactly** the `max_speed_kmh` of each tested car's record
  (PROMESSA/AMBITIOUS 166, INFINITO 248, NIGHTMARE 369, ECUREUIL 303 for 301): the torque/ratio/drag model is
  therefore consistent with the original data.
- Full laps on the 8 courses with the demo pilot (`… sim_test.gd -- <course> <car> 4000 demo`), ~0.14 ms per physics
  frame.
- `tests/lighting_test.gd`: on course 1, the pair goes from 0x01 (outside) to 0x31 → 0x33 → 0x23 (tunnel) in one
  segment, the ambient BK going from (944, 1536, 1840) to (560, 560, 640), then back on exit.
- `tests/lights_test.gd`: at night (course 8), tail lights at 0x80 rising to 0xf0 with the brake light when braking;
  by day (course 1), lights off that go to 0x80 when braking then go out (afterglow never armed, as in the game). With
  a display, `-- 15 shots` saves captures.
- Top speed per team (`sim_test.gd`, course 1): PROMESSA MMM 162, PRC 171, RTS 180, DRT 166 km/h, equal to the
  records.
- `tests/gp_test.gd`: Grand Prix without display (player as demo pilot + 7 rivals): the rivals follow the line, change
  lanes, block / overtake each other; with a NIGHTMARE (369 km/h) the player catches the pack and car-to-car contacts
  happen (12 over 3000 frames); ~1.7 ms per frame for 8 cars.
- `tests/quit_test.gd`: menu → Grand Prix → back to menu → Grand Prix → close, without leak.
- `tests/pause_test.gd` (with display): Grand Prix in the inside view, Start at frame 700 → pause, the clock stays at
  701, the cursor goes down to RETRY, Start on CONTINUE → the race goes on; `pause_menu.png` and `mirror.png` (the
  mirror and its frame) in the user folder.
- `tests/preview_test.gd` (with display): the car preview, drag + wheel (orbit, zoom, the car stops), full screen
  (1280 × 720) then Escape (576 × 324), double click (the game's view); `preview_*.png`.
- `tests/wheel_view.gd` (with display): a car alone, its wheels turned by 1/16 of a turn per frame, a rear wheel seen
  from the side (or from behind: `back`); `wheel_K.png`.
- `tests/title_test.gd` (with display): the start screen first (menu hidden), Enter skips WELCOME, Enter opens the main
  menu (focus on Time Attack), A on Debug opens it, B goes back; E / Q (R1 / L1) change the team (0 → 1 → 3); Make
  filter (AGE SOLO: 20 cars, logo in the list and not in the filter, the model alone under the preview); Extra Trial:
  the rival's only car (events 1 and 17); B to the main menu, A on Options (focus on the Game tab), B closes them.
- `tests/car_beam_test.gd` (with display, `-- --notitle`): a beam lit then off behind a stopped rival
  (`car_beam_on.png`, `car_beam_off.png`).
- `tests/mode_music_test.gd` (with display, `-- --notitle`): the main menu's playlist during the opening and the menu
  of the four modes, cut in the race, back after.
- `tests/menu_car_test.gd` (with display): the menus' car, modern reflections in SHOOTING HOOPS' sky
  (`menu_car.png`), view moved (`menu_car2.png`), without reflection (`CarPicker.reflections_off`,
  `menu_car_off.png`).
- `tests/rear_lights_test.gd` (with display, `-- --notitle`): a rival's headlights seen from the front, as from the
  mirror (`CarLights.build_rear`, layer `Race.REAR_LAYER`, absent from the race camera): `rear_on.png`, `rear_off.png`.
- `tests/gp_dialog_layout_test.gd` (with display): the manager's page as "*Mode : Comment" (PRC's welcome, 0696; the
  frames' rectangles), the maker choice and the team choice, the rules' frame at the same size. The race page: the
  course's name above the map (`%MapTitle`), the board under the car (`%StatsBox`, `%Stats`), X / square changes the
  transmission (`_toggle_gearbox`, kept for the season).
- `tests/dialogue_test.gd` (with display): the dialogue scene alone, table 0679 (DRT, 2nd race) message 4: the 1st
  page typed in the number of frames its `{speed:n}` give (268), its portrait (`{face:3}` → image 17), the "*Message"
  frame lit, A next page (`{face:4}` → 23), A during the typing shows everything; `play_messages` of two messages to
  the end (`finished` once), B (`skip`) ends at once. Captures `dialogue_typing.png`, `dialogue_page.png`.
- `tests/grand_prix_test.gd` (with display, `-- --notitle`): the "GRAND PRIX" opening awaited (capture
  `gp_opening.png` at 2 s), the waits between the pages too (the 1st captured, `gp_wait.png`), each race's loading
  screen (the 1st captured, `gp_loading.png`, then A; the race already built behind it and held), the results
  captured once the board has stopped (`gp_result_fail.png`, `gp_result.png`); a kept season first (PRC AGE SOLO, race
  5): the GP opens on it (capture `gp_resume.png`), left then A starts a new one; then a whole season through the
  menu: rules, team MMM, welcome, maker LIZARD, the manager's word; before each race its card (captures
  `gp_heat_N.png`, skipped by A after 3 s); each race really started by `Main`, then its end imposed (place, time,
  laps): 1st race 6th (not qualified, 3 chances), A starts again, then 1st everywhere; the manager's reactions
  (skipped by B), new cars 0122, 0128, 0135 after races 2, 4 and 7; the save after race 2 accepted (resumes at race 3,
  car 0122), refused afterwards; the win (trophy 1, 4 cars in the garage, kept season erased), back to the main menu.
  After each save, the truck delivery (the 1st captured at its frame 420, skipped by A; the others skipped from frame
  64); the music moods (`MusicPlayer.mood`) logged: menu (also after the races), lobby (race pages), none (results),
  delivery, final, then none (movie, trophy). Captures `gp_team.png`, `gp_intro.png`, `gp_maker.png`, `gp_race.png`,
  `gp_result_fail.png`, `gp_new_car.png`, `gp_save.png`, `gp_truck.png`, `gp_won.png`.
- `tests/cam_rear_test.gd` (without display): L1 held then released in a race: distance to the body's centre, height
  and tilt identical in front / behind, heading turned by 180°, nothing moves on return.
- `tests/vs_test.gd` (with or without display, `-- --short`: 2 laps; `--players=3` / `4`: P3 and P4 too, screen in
  four; `--cars=N`): VS BATTLE with 4 cars (2 rivals, level 1; with more players, 2 rivals more than them), every
  player on autopilot: grid, order and laps every 15 s, winner; the music player in no view, with 3 players in the
  unused quarter only; `vs_race.png`.
- `tests/hud_test.gd` (with display, `-- --race --autopilot --course=9 --noloading`): time attack at night
  (WONDERHILL) with a record impossible to miss: yellow "NEW RECORD" on the line of lap 2 (`hud_record.png`), class
  "Stage n", the rev counter's halo with the headlights, the "best lap" call turned off (`Announcer.off`) absent from
  the queue.
- `tests/name_test.gd` (with display): first launch without settings, the title, Start: the name asked over the main
  menu, A C E then Enter; saved, on the garage's strip; Options > Game, player 2's name on the pad (up, up, right, up,
  Start: BA); the VS BATTLE's button and settings show it.
- `tests/lounge_test.gd` (with display, `-- --notitle`): the demonstration behind the main menu (`lounge.png`), its
  music and not the menu's, R1 the next one (title shown), 45 s without a full-screen demonstration, its end chains
  the next one, TIME ATTACK stops it (the menu's music), back: started again; Options > Music, Menu section, no song
  ticked: no more music, all ticked again: the 15 again.
- `tests/vs_menu_test.gd` (with display, `-- --notitle`, without pad: P1 W A S D, P2 arrows): main menu > VS Battle,
  settings with the course and the left / right screen (`vs_menu.png`), the car page (`vs_cars.png`): D and E for P1,
  → for P2, Space (ready), Escape (no longer ready), Space, Enter: the side-by-side race (`VsRace`, `vs_split.png`),
  pause, EXIT: back to the settings.
- `tests/gp_back_test.gd` (with display, `-- --notitle`): GRAND PRIX then B at once, three times: after each return no
  more presentation or narration; the fourth time, a single presentation and a single narration.
- `tests/music_options_test.gd` (with display, `-- --notitle`): the Options > Music lists (a file of `Music/Race`
  written for the test and removed), Select all / none, a song moved, Shuffle and none ticked
  (`MusicList.race_start`), R1 short then long in a race, a player's song played, its end under Shuffle; captures
  `music_tab.png`, `music_tab_none.png`.
- `tests/link_build_test.gd` (without display, two processes, real time: `-- --host` and `-- --guest [--other]`): the
  LINK BATTLE's build check. The guest joins `localhost` (the host name resolved off the main thread) and must connect;
  with `--other` (another build set for the test) it must be refused, the two builds named. Exit 1 otherwise.
- `tests/review_checks_test.gd` (without display): the code review's fixes (`docs/review.md`): a damaged file copied
  aside and the saves through a temporary file (`SafeConfig`), a pedal resting at an end ignored by the menus and a
  stick counted at once (`MenuStick`), a large sticker brought down to 256 (`StickerList.read`), a saved season's values
  clamped (`GpSeason.from_dict`), the disc image accepted and a copy with a byte of R4.BIN changed refused
  (`R4Rebuild.open`; skipped without the disc). Exit 1 on a failure.
- `tests/link_test.gd` (without display, two processes: `-- --host` and `-- --guest [--lag]`): LINK BATTLE on
  127.0.0.1 without the menus, both on autopilot, 2 laps, 3 cars: same winner and same last frame on both sides, every
  checksum identical (`--lag`: the guest pauses for 150 ms every ~3 s).
- `tests/link_menu_test.gd` (with display, `-- --notitle --host` and `-- --notitle --guest`): main menu > Link Battle
  on both machines: the host waits (`link_host_wait.png`), the guest finds the game on the local network
  (`link_join.png`) and joins it, each chooses their car (`link_lobby_host.png`, `link_lobby_guest.png`), the race
  (`link_race_host.png`, `link_race_guest.png`), the host's pause seen by the guest (`link_wait_guest.png`), EXIT: both
  in the lobby, still connected.
- `tests/wheel_ff_test.gd` (without display): Grand Prix, car pushed onto the others, `r4_ffb --dry`: the Jog Con's
  force frame by frame (grid: wheel held; race: return and shakes, forces 0-15), the lines played by the program, the
  pause (force 0), the program stopped.
- `tests/wheel_tab_test.gd` (with display, `-- --notitle`): the options' Wheel tab (`wheel_tab.png`), the box ticked /
  unticked saved, the program started (its state shown) then stopped, the rest of the tab hidden.
- `tests/rumble_test.gd` (without display): Grand Prix, car pushed onto the others: running time of both motors,
  patterns started; option off → no motor at all.
- `tests/collision_test.gd` (without display): Grand Prix, the player's car pushed onto the cars ahead: number and
  size of the pushes (`FUN_8002c598`).
- `tests/race_sound_test.gd` (without display): HELTER SKELTER on autopilot: the reverb depths met zone by zone, the
  time the side echo plays, the engine voices and the squeal on the reverb bus.
- `tests/menu_stick_test.gd` (with display, `-- --notitle`): the left stick held down for 1 s on the main menu, one
  event per frame: about 6 steps (not one per frame); Shift+F5 opens the Debug menu, Shift+F5 closes it; then a node
  added to the root: `MenuStick` moved behind it (the main scene after the data's rebuild).
- `tests/debug_overlay_test.gd` (with display, `-- --notitle`): the Debug menu over the main menu, the demonstration
  and the song going on (`debug_overlay.png`), R1 without effect on the song, B back to the main menu; Start stops the
  demonstration and the song; R1 in a race, the song's pop-up (`race_music_popup.png`) that fades; the race over, the
  Debug menu and the song come back.
- `tests/wheel_rim_test.gd`: on every car, no rim sorted behind its tyre; the STARLIGHT's rear wheels (`--
  --supernova`: the SUPERNOVA's) seen at 45° from the inside, the rim in green and the tyre in magenta: the rim's whole
  ellipse (`wheel_rim.png`), without a crescent of tyre over it.
- `tests/view_press_test.gd` (with display, `-- --race --noloading --autopilot`): a bouncing press on the view button
  changes it once, a press 300 ms later changes it again.
- `tests/wheel_order_test.gd`: on every car, never a plate in front of its wheel, a wheel a single bias, a disc behind
  it; the build time.
- `tests/wheel_gap_test.gd`: at each "Wheels detail", no wheel sector missing on any car, 32 / 16 / 12 faces, the
  DESTROYER's and CATARACT's inner rims taken from the STARLIGHT.
- `tests/refl_rates_test.gd` (with display, `-- --notitle`): the player's and the rivals' reflection rates separate
  (15, 30, 60), the same resolution for every cube, the menu's demonstration at the player's rate for every car,
  including when it changes.
- `tests/extra_trial_test.gd` (with display, `-- --notitle`): a progress written first (the player's put aside then
  put back): MMM's and RTS's Extra Trials open, cars in the garage, trophies; main menu > Extra Trial: opening (capture
  `et_opening.png`), teams (`et_team.png`: DRT and PRC greyed), right × 2 to RTS, A, the makers (`et_maker.png`),
  right to Lizard, A, the Time Attack's car page (`et_car.png`: the player's RTS Lizard cars, without team or maker
  choice), A: the loading screen, the race (Extra Trial: the player's RTS Lizard car against the NIGHTMARE, on EDGE OF
  THE EARTH), won (WON; the 16th event: the PAC-MAN opens, alone in the Time Attack's BONUS class; the Time Attack only
  offers the garage's cars), back to the car page; B, B; Garage (`garage.png`, then `garage_trophy.png` after
  right × 2), B.
- `tests/gp_card_test.gd` (with display): two PRC cards (0722: 6, 7, 8), the left one chosen: its 1st image at once,
  then the 3 images cross-faded (capture `gp_card_cross.png`); the right one stays on its 1st image.
- `tests/gp_over_test.gd` (with display): a race page, B twice: the wait and its R logo (captures
  `gp_wait_logo.png`, `gp_wait_logo_2.png`), the Game Over (capture `gp_over.png`, mood "over"), A: back (`back`);
  then out of chances, the Game Over with the committee's letter (`gp_over_letter.png`).
- `tests/music_go_test.gd` (without display): a time attack race, a GP race at the first try (the course's speech from
  the intro), a restart before the start: the race music starts at GO (frame 211).
- `tests/rules_test.gd` (with display): the GP presentation alone, on the narration's clock: states and pages at
  frames 150..5450 (captures `rules_NNNN.png`), ending at frame 5472 like the game (5470).
- `tests/options_test.gd` (with display, `-- --notitle`): the 4 tabs captured, the track player, the per-course music
  read back from the settings, each test animation started then left.
- `tests/truck_detail_test.gd` (with display): the delivery frozen at frames 300 and 700, fixed views of the car on the
  deck (`truck_detail_F_K.png`).
- `tests/truck_test.gd` (with display): the delivery alone (MMM LIZARD, heat 1, car 0122), captures `truck_NNN.png` at
  frames 40 to 820, ends at frame 961 like the game. `-- --projected`: "Projected" shadows; at frame 420 the car must
  be on the deck, near the camera and in its field (otherwise exit 1). With this shadow, the mask's viewport (its own
  world, under the car) has copies of its parts placed for the mask's camera; `TruckScene._add_car` counted them in the
  car's box, which went ~200 m away: the GP's delivery showed the truck without the car. It now only counts the parts
  of the truck's viewport; a `delivery …` line in the game's log (frame 300) gives the parts, the car's and the
  camera's places.
- `tests/barrier_shots.gd` (with display, outside the suite, `-- --course=N`; `RES=1120x630`): each `_bar` material of
  the course (the barriers of "Barriers beside the road visible from both sides", chosen by their shape in
  `tools/godot_course.py road_barriers`): a view at its largest polygon, its nearby triangles tinted magenta, the piece
  of its texture and a line of `barriers.json` (triangles, position, same texture outside a barrier or not), in
  `user://barriers/course_NNNN/`; to spot what is not a barrier.
- `tests/truck_rear_test.gd` (with display): the back of the truck and the car seen from fixed views (from the side,
  from above) at truck frames 0..1100 (`truck_rear_T_K.png`): doors, ramp, deck and the car centred.
- `tests/gp_season_test.gd` (without display): the perfect season step by step (cars 0 → 4 → 10 → 17, messages), then
  2,000 random seasons (every team and maker, places, new tries, records): no message missing from the tables, cars in
  their stage; the save round trip, the trophy (MMM LIZARD's car 18: no. 0; otherwise 1) and the Extra Trial unlocked.
- `tests/time_attack_test.gd` (with display, `-- --notitle`): main menu > Time Attack (A), next course, A to the car,
  R1 / R2 / down / right (team, maker, stage, model), X the colour and stickers panel (colour 1, a sticker on the first
  slot, X closes it; capture `ta_custom.png`, then the car turned, `ta_decal.png`), Y (gearbox), A starts the race
  (course, painted entry, manual gearbox, time attack, the sticker on the race car), its exit brings back the car page,
  B / B to the main menu; then R2 / L2 on the Debug menu's Make filter. Captures `ta_course.png`, `ta_car.png`,
  `ta_car2.png`.
- `tests/home_fps.gd` (with display): the main menu's frame rate, the lounge viewport's size, CPU / GPU time.
- `tests/refl_test.gd` (with display): time attack by day, reflections in the race, camera turned by the right stick;
  `refl_CC_FFF.png`.
- `tests/race_keys_test.gd` (with display): 4 view changes and L1 → the camera shown is already at its new place on
  the next frame (no sliding from the old one); L1 held → camera turned round (`rear_view.png`), released → 0; R1 →
  next track; Start during the replay → no pause, back to the menu 45 frames later; `fade_white.png` (start of the
  replay, white) and `fade_black.png` (exit to black).
- `tests/orbit_test.gd`: simulated right stick (right → camera in front of the car, orbit 0x800; down → plunging view,
  0x300, the vertical axis being inverted; released → back behind in a few frames).
- `tests/stick_view_test.gd [gp]`: right stick per view: orbit 0 in the inside view; hood view without mirror (time
  attack) turned around its eye (orbit 2035, ~175° from the body); with `gp`, mirror shown: orbit 0.
- `tests/drift_test.gd`: lifting off while steering at 150 km/h → `drift_e` = 19,172 > threshold 10,000 → drift mode.

```
godot --headless --path godot_r4 --quit-after 5 -s res://tests/sim_test.gd -- 1 0018 3000 demo
godot --headless --path godot_r4 --quit-after 5 -s res://tests/drift_test.gd -- 1 0018 lift
```
