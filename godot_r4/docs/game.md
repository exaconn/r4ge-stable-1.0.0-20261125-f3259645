# The game: screens, modes and menus

What each screen of R4GE does, how it maps to the original game (EXE addresses, `FUN_…` routines, data files) and
where it lives in the project (scripts, scenes, tests). Back to the [README](../README.md).

## Splash and debug mode

At launch, Godot's boot splash shows the R4GE logo on black (`splash_r4ge.png`, made from
`data/menu/title_logo_r4ge_white.png`: 55 % of the width of a black 1920 × 1080 image; `application/boot_splash`,
full screen, filtered). The DEBUG menu (Shift+F5), the OPTIONS > Fixes tab, its shortcuts and the F keys (F1, F2, F3, F9, F10, F11, F12) exist only
in debug mode (`Settings.debug`): the editor, a debug export, or `--r4-debug` on the command line (or `-- --debug`;
not `--debug` alone, which is Godot's debugger option); `-- --no-debug` turns it off even in the editor
(`tests/debug_mode_test.gd`). Outside debug mode, the Fixes settings (`Settings.LOCKED` and the boxes of
`RenderFixes.FIXES`) and the DEBUG preview's per-model texture offsets keep their defaults, whatever `settings.cfg`
holds: car and scenery faces one-sided, barriers two-sided, "front face wins" off, the four texture fixes, scenery
offset by 100 % × 100 % of a texel, shadows at 70 %, scenery visible at 750 m, fog at 1000 m, lighter rival lights,
reflections in the race. "One frame in flight" is gone (its `video/frame_queue_1` and the old `fixes/frame_queue_1`
erased, its `override.cfg` key taken out). Body reflections in the race are always on (no more box; the old
`race/reflections_in_race` erased).

## Title screen

F5 → the start screen (`TitleScreen`, scene **`scenes/title_screen.tscn`**, editable in the editor: caption
`%Welcome`, streaks `%Streaks` (drawn additively, filtered), title page `%TitlePage` with `%Logo`, `%Line0-1`,
`%Copyright`, `%Star`, `%Press`, voice `%Voice`; the sequence's timings and the streaks' settings as exports;
`--notitle` skips it), timed from a capture of the original (2 s longer here), without music until PRESS START:

- the text "WELCOME" is the menu background's caption (EXE `0x800a2180`), written with the game's font (0658 TIM 0,
  8 × 16 cells of table `0x8009ef14`, widths `0x8009efd4`, `FUN_8001f5ac`) in 8 offset copies like `FUN_8005c7f0`
  (2.1 s), its pixels 2.2 × 1.5 (the game's screen is interlaced, 480 lines: at 2 × 2 the text was stretched
  vertically);
- light streaks to the right from 3.1 s (red like tail lights for 80 % of them, more than on the capture, the others
  cream like headlights, drawn like the sparks of SHOOTING HOOPS' fireworks, `FUN_8006de30`);
- then the game's yellow title page (`captures/main-title.png`) fades in (7.0-8.1 s), its logo shown here as **R4GE**
  (change: `data/menu/title_logo_r4ge_hd.png`, one of the project's own files: a G and an E drawn after the game's R4
  in its style, from its own dimensions — letters of 885 px, stems of 523 and 356, bars of 176, the middle bar at the
  height of the R's and the 4's, a large 310 rounding like the 4's top left, counters rounded at 130, 106 px between
  letters —, the four letters alone, without TM or RIDGE RACER TYPE 4; also in outlined white,
  `title_logo_r4ge_white.png`, the main menu's logo; the project's icon, `icon.svg`, is the black R4GE on that yellow,
  on two lines, R4 above GE, vectorised by `tools/icon.py` from `title_logo_r4ge_hd.png`; the old one, the R4 alone,
  is kept: `icon_r4.svg`);
- then *PRESS START BUTTON (8.8 s, the blinking star: 0729/002 TIM 2 in the game), the copyright "©1998 NAMCO LTD.,
  ALL RIGHTS RESERVED" between two lines; each element in the box measured on the capture (4:3 image centred, the
  yellow over the whole screen), the texts in the menu font fitted to their box.

Port's choices: the sparks are drawn between the 30 Hz frames (interpolated age, at the screen's rate), like the menus'
streaks (change: `GlowLayer.draw_trail` / `draw_lamp`, the trail in bands and the game's lamp, without blur or HDR
viewport; the same for GRAND PRIX and the modes' openings, `TitleScreen.opening`); "WELCOME" and PRESS START BUTTON
are written with the menu font (Barlow Condensed). Sound: the voice "R FOUR!" from the title's own VAB bank
(0729/000-001, program 0: vag 1, note 60 on centre 72, an octave lower; `bank_0729` exported by
`tools/godot_sound.py`), once the yellow page is fully shown (8.1 s, or at once if Start skips the sequence).
Start / Enter / click, with the menus' "choice made" sound (`UiSound.DECIDE`), then the wait of the 3D R logo
(`MenuWait`, addition: its black covers the title's exit).

## Main menu

The main menu (scene **`scenes/home_menu.tscn`**, editable in the editor: logo, buttons, their texts and places, the
music's title, version, fade; script `scripts/home_menu.gd`, `HomeMenu.make`, which finds its nodes by their unique
names: `%GrandPrix` … `%Exit` in the order of `HomeMenu.ITEMS`, `%Glow`, `%LoungeView`, `%Vignette`, `%Music`,
`%Version`, `%Fade`), on black:

- top left the logo (the game's, R4, `title_logo`, 232 × 200 pixels, is replaced by
  `data/menu/title_logo_r4ge_white.png`: the R4GE letters alone (one of the project's own files), white outlined in
  black like the game's, shown with mipmaps);
- below, the buttons: the grey 0x4a boxes of the game's main menu (`FUN_8002ef74`), white condensed labels (size 24,
  boxes 40 high every 47), outlined like the title screen's light streaks (additive lines in an HDR viewport with a
  halo, a lamp at the head of a trail fading to black): cream like headlights, red like tail lights for the chosen
  button, a trail running around each outline (around the chosen button, a long red tail-light trail, longer and
  slower to fade, on a discreet red outline: `GlowLayer.CHOSEN_LINE`, `FADE`, `STREAK_GAIN`). Eight buttons:
  "Grand Prix", "Time Attack", "Extra Trial", "VS Battle", "Link Battle" and "Garage" (see below); the "Debug" menu
  (below) is no longer there: Shift+F5 opens it from the main menu (Shift+F5 or B goes back), "Options" (the OPTIONS
  panel) and "Exit" (addition: closes the game, through the same clean exit as the window, `Main._quit`;
  `--homeshot` takes a capture of it, `home.png`).

Behind, the **lounge** (addition, the main menu's only background: the black background, SHOOTING HOOPS' fireworks
and the race queens' models it replaced are removed): the demonstrations one after the other (`Race.lounge`: in their
own viewport at the window's size, no key read, the end chains the next), under a vignette that darkens (more on the
edges).

The demonstrations are stopped as soon as the main menu is left (not for the **Garage**, opened over it:
`HomeMenu.set_covered`, the demonstration and its music go on behind its darkened background), restarted on return.
No more full-screen demonstration after 40 s of inactivity: the lounge stands in for it. Going from one demonstration
to the next blocks the menu while the race is built (`Main._lounge_next`, measured by
`tests/lounge_switch_cost.gd -- --homeshot --shotframe=999999`, outside the suite: 1.1 to 1.4 s, of which the
scenery 350 to 730 ms, the 4 cars ~250 ms, the rivals' 300 frames of head start `DEMO_PREROLL` ~365 ms); the
player's car, never shown, is no longer built there (`CarView.build_bare`: its lighting alone, ~40 ms saved; the
rivals' tail lights seen from the camera). At each opening (after the title, on return from a mode or a race), the
menu comes out of black in 0.8 s (`HomeMenu.FADE_IN`) and the lounge's music rises in 1.2 s (`Race.music_fade_in` →
`RaceAudio.music_fade_in`, from −60 dB to its level; addition).

Bottom right, above the keys bar, as a discreet watermark, the version number (`application/config/version` of
`project.godot`, 1.0.0). `--shotframe=N` sets the frame of the `--homeshot` capture. The outlines are rendered at the
window's size in pixels. The Debug menu's car preview is no longer rendered while hidden. `tests/home_fps.gd`
measures the main menu's (and the lounge's) frame rate.

The light outlines are drawn by `GlowLayer` (`scripts/glow_layer.gd`, change: as the game draws the light trails of
its menus' background under WELCOME / GRAND PRIX, `FUN_8005456c` — without blur or HDR viewport, added over the menu:
lines and trails in stacked bands like the game's trail, full in the middle, half and quarter towards the edges,
`BANDS`; the lamp at the head is the game's image, `data/menu/streak_lamp.png` extracted from R4.BIN by
`tools/streak_lamp.py`: the 8-bit TIM loaded in VRAM at 352, 112 with its palette at 896, 506, page 0xa5 / clut
0x7eb8, four 16 × 48 lamps with a growing core, tinted with the trail's colour and laid across its course; outline
with corners rounded at 10 px — the grey boxes too — with its trail, line, trail, lamp, arrow), shared with the Time
Attack and Grand Prix menus. The trails go round in 3.3 s, cream as well as red (the chosen item): same length,
width, speed and intensity, only the colour changes; the lamps filtered (bilinear).

## Music options and player

**Music** (Options > Music, `scripts/music_tab.gd` / `scenes/music_tab.tscn`, `scripts/music_list.gd`, addition):
two sections. **Menu**: the main menu's **playlist** (`scripts/music_player.gd`, `MusicPlayer`, its `Playlist`
player), played from one demonstration to the next, whose own music stays muted. **Race**: the races' songs. Each
lists the game's 15 songs and the player's, ticked or not (`music/menu_off`, `music/race_off`), moved by ▲ ▼
(`music/menu_order`, `music/race_order`), with "Select all / none" and "Shuffle" (`music/menu_shuffle`,
`music/race_shuffle`). None ticked: no music. A race with Shuffle: each race starts on a random song, the end of a
song chains the next; without Shuffle: the course's or the team's song first, even unticked (`MusicList.race_start`,
`Race._music_file`), and it loops as in the game.

R1 (or M), in a race as in the main menu (`scripts/music_key.gd`): a short press the next one in the list, a long
press (0.4 s) a random one, the title shown at the left of the keys bar at the bottom of the screen, after a small
equaliser (`KeysBar.song_source`, `Main._menu_song`, while it plays; in every menu with a keys bar except the Grand
Prix, which has its own music); in a race, at the bottom left of the HUD (classic and modern), the same player:
equaliser and title of the music playing (`Race.song_title`, `Race._play_music`; during the replay too, its music,
not during the intro or the demonstration; in the VS BATTLE's split screen not in the views: nowhere with 2 or 4
players, with 3 in the quarter no view uses, bottom right, `RaceHud.song_on`, `song_in_quarter`, `update_song`), in
place of the team, the maker, the car and the stage; no more title in
the middle of the screen (the old `MusicPopup` removed); L1 (or Q) in the menu the previous one. In the pause outside
the main menu, fading.

The player's songs: the folders `Music/Menu` and `Music/Race` next to the executable (at the project's root in the
editor, ignored by Godot: `Music/.gdignore`; created at the first launch), as .mp3, .ogg or .wav; "Rescan the
folders" reads them again.

## Grand Prix

The **Grand Prix** menu (scene `scenes/grand_prix_menu.tscn`, editable in the editor: cards `%Card0-3`, texts `%Big` /
`%Line1-3` and buttons `%ButtonLeft` / `%ButtonRight` in `%Info` at their place outside the race page, the race page
at the heights `race_text_y` (exported property), the race page's car at the place of `%RaceCar` and its map in
`%MapBox`, `%Board`, `%TrophyView`, `%Movie`, `%Dialogue`; script `scripts/grand_prix_menu.gd`,
`GrandPrixMenu.make`, the whole season): the layout is ours (black background, grey boxes, light outlines), the texts
and images are the game's (`GpData`, `data/gp/`, exported by `tools/godot_gp.py`).

### Presentation of the rules

`scripts/gp_rules_scene.gd`, `GpRulesScene`, scene `scenes/gp_rules_scene.tscn`: 3D world `%Viewport` / `%Camera` /
`%World` shown by `%View`, flag `%Flag` and sprites `%Overlay` drawn, box `%Dialogue` (instance of
`dialogue_box.tscn`) lit by `%Glow`, narration `%Narration`; export `tools/godot_gp_rules.py` → `data/gp/rules/`; at
full brightness: the dialogue box's 50 % black veil, made for the background images, stayed shown over it.

Screens 1 / 2 of the game's table 0 (`FUN_8001c0f0`, `FUN_8001c144`) ported state by state: the narration (XA 0),
the rules (0728 message 0) typed in the box page after page, each page held for its duration at 60 Hz from the 1st
second of the narration (the timed mode of `FUN_80032e24`), and the scene set on the same clock (change: followed
smoothly — the narration's position only moves by blocks of the audio mix, 0, 1 or 2 frames at once — and shown
between its last two frames at the screen's rate: camera, cubes, trophy, flag; the row of arrows drawn as sharp
triangles, `GpRulesScene.ARROW`, instead of the sheet's 4 × 16 pixels enlarged) (page times `0x8009e6c8`, which fall
on the ends of pages):

- the title (three chevrons joining, `FUN_8001b8a8`, REAL RACING ROOTS '99; the chevrons drawn as shapes at the
  screen's resolution, `scripts/chevron_shapes.gd`, in place of sprites 0 and 1) over the 8 courses seen from above, 8 cubes
  in a line (model 0 of 0931/000, red chevron on white, `0x8001013c`);
- then each heat (1st-Heat R1 / R2, 2nd-Heat R3 / R4, Final GP R1-R4 with courses and dates) near its cubes, which turn
  over (`FUN_8001bd38`: 0x20 per frame, stopping on a quarter turn), the camera going from key to key (`0x8009e71c`,
  interpolated over 32 frames; projection H 290, centre 160, 176 of the 320 × 480 screen; here in 16:9 at the
  window's size, same vertical field, the 4:3 menu screen in the middle);
- the whole season with the row of arrows (`FUN_8001bc7c`) and the chances; each heat's qualifying place on its red
  chevrons (models 1 / 2); the winner;
- at the end the waving flag (`FUN_800420b8`, set by `FUN_80041f1c(0, 1, 3, 0xb4, 0x60)`: 6 × 6 squares, 3 points
  per square across, 180 × 96 units, each point pushed by 8 × (sin(0x40 t + 0x200 column) + sin(0x40 t + 0x100 row)),
  shaded by its depth, fading in from black at state 0x33, +0x9a; texture: the chevron of 0677 TIM 2, repeated 3
  times like the icon);
- the turning trophy (0931/001, `FUN_8001bef0`: Rz(0xaa) Rx(0x100) Ry(turn), drawn at scale 1 in view space, 2800 in
  front of it, in the window `0x800101e4` centred on 160, 200; `FUN_800921d0` is a rotation, not a scale).

The sprites' words (titles, heats, courses and dates, places) are rewritten in the menu font over the ink area of the
game's letters (`scripts/sprite_text.gd`, `SpriteText`), the ">>>" icon as smooth shapes; the text's frame lit like
the menus' boxes (`GlowLayer`). Menu-screen sprites (`FUN_8001baf0`, additive, levels 0..0x80 in steps), underlines
(`FUN_8001bbbc`), models lit from black (`FUN_8001b680`). A / Start skips it (the team choice follows), B goes back
to the main menu.

### Team, welcome and maker

- The team choice: the four team cards (0722) in the game's order (DRT, MMM, PRC, RTS; the name the cards print small
  at the bottom, lines 158-175, cut and rewritten below in the menu font, as for the makers), the chosen one outlined
  in red, its presentation below (0723, message 34 + team); left / right, A, B; the game's sounds (`FUN_80041cb4`:
  `FUN_8004f554(0)` at each step). Animated cards (`scripts/gp_card.gd`, `GpCard`, durations and name lines as
  exports, adjustable per card in the scenes; image panels `FUN_8003e508` / `FUN_8003e604`, table `0x8009fbac`: 3
  images, 60 Hz): the chosen one chains its 3 images (card, catalogue, brochure; maker: card, advert, presentation),
  each loaded for 21 frames, faded in 16, held 60; a newly chosen card starts again at once from its 1st image (the
  game goes through 20 frames of black and a 10-frame fade while the image loads, states 0xfa / −7 / −1: left out).
- The team's welcome: its table for the 1st race (R4.BIN 678 + 9 × team), message 0, in the dialogue scene
  (`DialogueBox`, see below); B skips the welcome.
- The maker choice: the four maker cards on the manager's scene, the question (message 1) then the presentation of the
  chosen maker (messages 34 + maker); left / right, A, B goes back to the team; A: the manager's word on that maker
  (message 24 + maker, state 2 of `FUN_800319ac`).

### The season

`GpSeason`, `scripts/gp_season.gd`, the game's rules: 8 races on the courses `0x8009f828[race]` in 3 heats (races 1-2,
3-4, final 5-8), qualifying in the first 3, the first 2, then 1st (`0x8009f908`), 4 chances per race (`0x800ad698`:
3 new tries).

**Heat card.** Before each race, its card (`scripts/gp_heat_card.gd`, `GpHeatCard`, scene `scenes/gp_heat_card.tscn`:
`%Page` with the title `%Title` (`%Icon` and the words, centred together), `%Heat`, `%Race`, `%Place`, `%Heat0-2`,
the marks `%Mark0-7`; the arrows and the light lines (exports `lines` / `under`) drawn; menu screen 15,
`FUN_8003057c` / `FUN_800306d0` > `FUN_80030bc4`, words from sprite page 0677): REAL RACING ROOTS '99 and its chevrons
(the game's icon, the 28 × 32 sprite 0677 TIM 1, remade at the best resolution the game has of it: three times the
76 × 128 chevron of 0677 TIM 2 in a black frame, `data/gp/chevrons_icon.png` 240 × 140, `GpHeatCard.chevron_icon`;
also for the icon of the rules presentation's title), then three lines appearing one after the other
(`FUN_800311ac`: from frame 60, 2 levels per frame, 50 apart) — the heat, "Race n / Circuit "…" in <city>"
(`0x8009f3c0`), "Qualifying Position – 3rd / 2nd Place" or "Winning Position – 1st Place" in the final — and the
Grand Prix's 8 races by heat, the current race in red (each race marked by the game's red and white chevron, 0677
TIM 2, `data/gp/chevron.png`: as it is for the races run, pulsing for this one like `FUN_80031374`, dark for the
next ones); a button skips it from frame 180 (3 s), A at once (port's choice), it goes by itself at 450; fade in and
out of 32 frames; on black, white words in the menu font, lines in `GlowLayer` (the waving chevron flag of the final
races, `FUN_800420b8`, is not used).

**Race page.** Top left the course, the laps, the place to reach, the chances and the car, its thumbnail below; on the
right the course's map enlarged, lines thickened (`CourseMap`, shared with the Time Attack); a single button (Start);
A starts the race (`race_requested`, `Main._start_grand_prix`: Grand Prix, the season's car, rivals and AI by its
number), its end gives back the place on the line and the time (`Race.finish_pos`, `finish_time`; leaving before the
finish counts as a failure); B twice abandons the GP (Game Over, shown in the keys bar). The pages' buttons only have
their words: the keys are in the bottom bar.

**Result** (without music, `scripts/gp_result_board.gd`, `GpResultBoard`, place, spacing, times and colours as
exports, like the game's "*Mode : Result" page): header, heat, race and course, then a dot-matrix display of 21 cells
per line, like the game's board (`captures/result.png`): each cell navy blue in a grey frame, its letter in 7 × 9 dots
whose every row is a line of light (the unlit lines barely visible; `scripts/led_font.gd`, `LedFont`, drawn from the
capture, the original not being in the exported data) — the line of chevrons, from pale to red, the red running to
the right (one pass in 1.6 s), RESULT, the place (RECORD!), CONGRATULATIONS!!! / YOU QUALIFIED! or SORRY... and the
reason, each lap (the best in red), dashes, TOTAL — each line arriving after the previous one, its cells scrolling
before stopping; the keys in the bottom bar, a click counts as A: place, time and each lap's time
(`Race.finish_laps`, the best marked BEST), qualified or not (`FUN_80036854` / `FUN_80036a5c`: 1st under the car's
target time for this race of the heat, field +0x1e8 / +0x1ec of its transmission, `gp_target_frames`, = place 0,
"RECORD", in the first two heats; the game never shows it. Addition: the race page shows it under the chances,
"Target time: 2'34"500 (1st under it: a better car)" (`GrandPrixMenu.target_ms`, races 1 to 4, nothing in the
final), and the result board, passed or not, under TOTAL: TARGET and the gap, "-00'00"500 UNDER!" in red or
"+00'04"000 OVER". It is what separates the cars: 1st everywhere in heat 1 (car 4), then in heat 2 1st everywhere and
at least once under the target time (car 11, otherwise 10), the final leading to 18; DRT's times with car 4:
3'32"000 / 3'35"500). The timers start at the line, not at GO (`FUN_8003c740`: the car's lap, +0x2aa, goes from 0 to
1 when its progress reaches 0, its frames only count with lap > 0, the race time is their sum): the way from the
grid, behind the line (8.4 s for the player 8th in race 1), is not timed; counted, it made the target almost
impossible (DRT's PROMESSA, HELTER SKELTER in 2 laps: 2'34"500 for ~2'31" flat out from end to end).

Not qualified, A starts again while chances remain (B twice abandons), otherwise the Game Over.

**Game Over** (`scripts/gp_game_over.gd`, `GpGameOver`, scene `scenes/gp_game_over.tscn`: coins `%Coins` (drawn from
the node's place), `%Text` with `%GameOver`, `%Sorry`, the letter `%Letter`, `%Again`; without the letter the text
moves down by `plain_drop` and `%Again` up by `letter_h`: screen 6 of table 0, `FUN_8001e388`, image 0933, XA 36):
the game's 5 × 3 turning coins (0933 TIM 0, `FUN_8001e1e8`: image (t + 5 n) / 4 out of 15, `data/gp/over_coins.png`)
from the start, the text ("Game Over", "Sorry... This is the end of this Game.") from frame 8, "Let's try again." from
frame 32 (`FUN_8001b74c`), the committee's letter ("Although you completed this race, you failed to earn a
qualifying position…") only when out of chances; a button from frame 64, a 64-frame fade out, then the main menu; a
saved season is kept if the GP is abandoned.

**Qualified:** the manager's message in the race's table (`GpSeason.reaction`, `FUN_800319ac` state 4: 4 + 5 × line +
variant; line = place in the first two heats, new tries used in the final; variant by the tries, the place in the
previous race, the points bracket, the previous race's tries). After races 2, 4 and 7, a new car (`GpSeason.award`,
`FUN_8003a4b8`): the heat's points by place (`0x8009f9f8`) give a bracket (`0x8009fa08`), the car goes from 0 to 1-4
(+ 4 − bracket), then 5-11 (+ 3 + 4 − bracket), then 12-18 (+ 7); the manager's message (37 − bracket, in the next
race's table) then the car in 3D (name, stage, speed). In a dialogue, B skips it.

### Between the pages

- **Wait between pages** (`scripts/menu_wait.gd`, `MenuWait`, scene `scenes/menu_wait.tscn`, instanced in the menus'
  scenes: 3D world `%Viewport` with the model `%Logo`, view `%View`, "Wait" `%Keys`; durations as exports): from one
  GP page to another (except from the Heat card to the race page and from the race's end to the result, direct), like
  the game's pages while the next one loads (keys bar ending with "Wait"), the round 3D R logo (0730 child 0, model
  no. 7 of the menus drawn by `FUN_8005c338`, `data/gp/r_logo/r_logo.obj`) turns on path 0 of the menus' scene
  (`FUN_8005bbec` / `FUN_8005bd08`, `0x800a1c58`: from (0, 0, 0) to (−4096, 2048, 0) then (−8192, 4096, 0), a
  backward turn in x and a half turn in y per step; 160 frames per step here, facing in the middle; rendered at the
  window's real size in MSAA 8×, turned at the display's rate): the page goes to black in 10 frames, the logo (cream
  lit on black; dark grey on the game's yellow page) 44 frames with "Wait" in orange in the bar, the next page in 10
  frames (from black on return from a race, not to or from the movie); the keys wait for the next page. Also between
  the Time Attack's course and car (and the VS / LINK BATTLE's), and on return to the menu after any race (from
  black, over the menu, `Main._wait`). "Wait" is on the right of the bar, as in the game.
- **End of a dialogue with the manager**: towards a page that is not one, the music fades out (1.5 s, `TALK_FADE`),
  unless that page has its own (truck, race page, Game Over).
- **Back to the main menu** (`GrandPrixMenu.close`): the rules presentation and its narration, the scenes, the movie
  and the wait in progress are stopped (before, the narration went on and starting the Grand Prix again stacked the
  pages).
- **Opening**: from the main menu, GRAND PRIX first plays the game's start sequence (`TitleScreen.grand_prix()`) with
  "GRAND PRIX" instead of "WELCOME" and its red / cream streaks, without image or voice, 4 s then a fade (A / Start
  skips it), without music.

### Delivery of the new car

`scripts/truck_scene.gd`, `TruckScene`, scene `scenes/truck_scene.tscn`: 3D world `%Viewport` / `%Camera` shown by
`%View` (truck and car added by `build`), captions drawn on `%Captions` from `sheet`; export `tools/godot_truck.py` →
`data/gp/truck/`. After the save, the game's cutscene with the team's truck in the team's and maker's colours (bank
0879/000: tractor and doors, animated object list 0879/001: sides, ramp, short or long deck depending on the car
`0x800a1168`, textures of map 863 + 4 × team + maker): the doors open, the ramp unfolds, the deck comes out and goes
down, the car backs off (curves `0x800a0f1c`..`0x800a0f4c`, `FUN_80056560`), under the cameras of sequence
`0x8009f9f4[race / 2]` of 0879/002 (`FUN_80056734`) and the truck's lighting (`FUN_80055a08`); the game's captions
(0863/001: chevrons and REAL RACING ROOTS '99, the heat and the team, "Here's your new car!", "Max speed + n mph up"
with n = `0x8009f24c[bracket]`, "It's all up to you…", `FUN_80057a58`); shown between its 60 Hz frames at the
screen's rate (change: `TruckScene._between`, the camera cuts sharp). A / Start skips it after 60 frames
(`FUN_80057be0`); then the manager's word and the car's page. At 60 Hz like the menu screens (961 frames, 16 s),
music XA 1 (heard on the original during the delivery), in 16:9 at the window's size (the captions on the 4:3 menu
screen in the middle, their words rewritten in the menu font, `SpriteText`); the car set by its road level on the
deck's floor (6 units under its origin), its middle (box of its parts) in the middle of the deck (the game's formula
places it by its reference point, body forward); the long deck (202 × 4, ramp folded at the end) stuck out of the
closed doors: it is held inside the trailer by that much at the start, less and less as it comes out; back faces
hidden (models and objects); the texels of the palettes' key colour (magenta 0xfc1f, STP bit) transparent. The
scenery behind the truck is not identified: black background. The trailer's inside (object 0) without its plate at
mid-height (y 317, both its faces: where the deck rests, it fought with it for depth, flickered, and stayed as a grey
plate once the deck was out: an anomaly noticed by the player, `TruckScene._without_plate`). The car's wheels turn
when it backs off the deck (`_spin`: the game's rotation around the axle, `R4.mul_rx`, by its travel `car_z` over
the front wheels' radius; the VULCANO's fan excluded). The black plates of the wheel arches (`flat_020202`, 1 cm
outside the wheels) pushed behind them (`_arches_behind`): at the model's 2 mm per bias unit they came in front of
the wheels seen at a slant. Changes to the captions: the title's chevrons drawn as shapes at the screen's resolution
(the zigzag of `ressources/RRR99.svg`; `scripts/chevron_shapes.gd` in place of sprites 0 and 1), and the team's
emblem (sprites 28..31) the logo of the team's card at its better resolution (`GpData.card`, `hd_NN.png`) in the
sprite's white frame.

### Save and end of the season

- Save (`GpProgress`, `scripts/gp_progress.gd`, in place of the memory card): automatic (change: the game asks after
  the last race of a heat, message 38 "Do you want to save your current Grand Prix results?") after each passed race
  except the last; the season is kept (`user://gp_season.cfg`) from the next race, with its new car at the end of a
  heat. On the new car's page, B ("Quit") leaves the Grand Prix without waiting for the next race's card (addition).
  A GP opened with a kept season starts with it: team, maker, next race, car; left / right choose "New season" or
  "Resume" (A confirms, X also starts a new season), B goes back. It is erased when the season is won or lost (no
  chance left), kept if abandoned.
- End: after the 8th race, the manager's last message (race 8's table, messages 4 / 5), then "GRAND PRIX WINNER" with
  the turning trophy (`GpSeason.trophy`, `FUN_80039dbc`: the team's and maker's, `0x8009f9ec[team × 2 + maker / 2]`,
  if the season ends in car 18, otherwise no. 1; models 922 + n with their textures 913 + n, rendered like the PS1:
  faces two-sided (their winding varies), texels unsmoothed (the texture is the whole VRAM page), texel 0
  transparent; the untextured faces, the neutral grey 0x7f the GTE lights, in shining gold instead of the import's
  saturated white — the game's golden reflection map (0931/003) read by each face's normal, with a bright highlight:
  `shaders/gold_env.gdshader`, `TrophyLook`, also in the garage and for the cup of the GP presentation —; the model
  scaled to fit its frame while turning; the view rendered at the window's size in pixels), the number of times this
  trophy was won, the cars added to the garage (the season's driven cars, one bit per number per team and maker like
  `0x800f3ae0`), the team's Extra Trial unlocked (car 18 and no new try in the final, `0x800f3b28`), all kept in
  `user://gp_progress.cfg` (`GpProgress.record_win`, `FUN_8002fd68`). This port has no garage mode, and the Time
  Attack and the Extra Trial (Debug menu) stay open: the progress is recorded without locking anything.
  `tests/gp_season_test.gd` checks over 2,000 random seasons that each chosen message exists in the team's tables.

The texts stay the game's (English). Data (`tools/godot_gp.py`): the message tables (team × race, 0723, 0728: pages
and list of images), per team the 5 backgrounds of the image bank (686 + 9 × team: 18 strips of 48 × 96 assembled in
6 × 3 = 288 × 288, read by `FUN_8003baa8` at 46 sectors × n) and its 50 portraits (80 × 196, 8 sectors × n from
sector 230), and the 24 team and maker cards (0722). The images are written twice as wide (each pixel doubled): the
game shows them on its interlaced 320 × 480 menu screen, whose pixels are twice as wide as high in 4:3 (backgrounds
576 × 288 i.e. 2:1, portraits 160 × 196, cards 160 × 176; the 1st image of each card also as
`data/gp/cards/hd_NN.png`, 640 × 704, with the better-resolution logos of `captures/` over the whole image, without
its white strips at the top and bottom, except Age Solo, `tools/gp_cards_hd.gd`, `GpData.card`); they are shown at
that ratio (black bars if needed).

## Music and sounds

**Music**: a single node of `main.tscn`, `MusicPlayer` (`scripts/music_player.gd`), on the Music bus, with its four
players: `ScreenA` / `ScreenB` (the screens' music, cross-faded from one to the other), `Playlist` (the main menu's
playlist) and `Race` (the race music, lent to `RaceAudio` for the race and given back stopped; the main menu's
background, muted, keeps its own).

**Menu music** (`MusicPlayer.play_mood`, `data/sound/music/game_music.json`) like the game's screens: title and main
menu the XA track 37 (`FUN_8005d634`); Time Attack, Debug and the GP until the first race the SEQ 0 (menus: team
choice `FUN_800418fc`, Time Attack / garage / records overlays), then for the dialogues after the races, the save and
the new car (on return from a race the menus start the SEQ 0 again, `rec_8007ada4`, which the dialogue loader
`FUN_8003baa8` keeps); the GP presentation its narration XA 0 (`FUN_8001c144`); the race pages XA 2 (overlay 0659,
screen 0x11); nothing on the results; the delivery XA 1 (18 s: heard so on the original; the code starts it on the
loading screen 0x10 `FUN_800306d0` before it); the manager's last word after race 8 the SEQ 1 (`FUN_8003baa8`); the
elimination XA 36 (the Game Over screen, screen 6 of table 0 `FUN_8001e388`, image 0933); nothing during the races,
the movie and the trophy. The main menu's music can be turned off (Options > Audio). A 0.6 s fade from one music to
the next.

### Loading screen

`scripts/race_loading.gd`, `RaceLoading`, `FUN_8005a148`; scene `scenes/race_loading.tscn`: in `%Page`, `%GrandPrix`
(`%Date`, `%Time`, the line, `%Heat`, `%Attempt`) or `%Mode`, `%Chevron`, `%In`, `%Course`, `%Music`, the letters'
spacing by a FontVariation each; the music's arrows drawn. Between the menu and the race's intro, for every mode: in
the GP the race's date and time (the game's calendar, `0x800a1aa8` / `0x800a1ac8`: from "Saturday, 01 May 1999 –
11:30 AM" to "Friday, 31 December 1999 – 11:45 PM"), "Heat n : Race m" or "Final GP : Race m", the attempt ("1st
Attempt"…), otherwise the mode's line ("* Time Attack", "* Assoluto Trial"… `0x800a1b5c`), the chevrons,
"IN 'COURSE'" and the music: left / right go through the game's list ("T.nn / TITLE", T.00 RANDOM PLAY,
`_DAT_800f780c`) from the one the race would play; A / Start starts the race, otherwise it goes by itself after 5 s or
90 frames after the last change (texts decoded from the sprites of 0658 TIM 1 / 2); without the menus' sounds.

It is a real loading: once the page is shown, the race is built behind it, held (`Race.held`, the screen in a
CanvasLayer 9 above its layers), and its first frames compile their shaders there; A / Start is only taken once the
race is ready, which starts (`Race.release`) when the screen goes. Absent from quick starts (`--race`, `--shots`,
`--noloading`).

### Race music

In a GP race, at the first try of each race, the intro plays the course's speech (XA 3 + course, `FUN_80059470`); the
race music starts at GO, at the end of the countdown (GP, time attack, Extra Trial; after a restart, at GO too, where
it was).

**Race music** ("Auto") like the game (`FUN_8005961c`, `FUN_80059470`): in the Grand Prix (mode 1) the team's list
(`0x800a1bf8` DRT, `0x800a1bb8` MMM, `0x800a1b98` PRC, `0x800a1bd8` RTS: one index per course in the song list
`0x800a0e54` = XA 23, 14, 11, 20, 18, 12, 22, 16, 21, 19, 17, 13, 15, 24, 25); outside the GP (time attack, Extra
Trial) with the PAC-MAN (team PRC, maker 0, car 0x27) its song EAT 'EM UP! (no. 15, XA 25), otherwise RANDOM PLAY
(XA 11 + rand % 14); song titles `0x800a0b14` (YOUR VIBE… EAT 'EM UP!, `MusicPlayer.TITLES`); R1 goes to the next song
of the Options > Music list, held to a random one; at the finish the music fades out (times board without music); the
replay takes its own (`FUN_800593e4`): in the Grand Prix on SHOOTING HOOPS (course 7, the last race) the team's (XA
32 + team), otherwise (other GP races, time attack, Extra Trial) XA 26 to 31 at random. With Shuffle (Options >
Music, not in the game), the music goes on after the finish and during the replay, without replay music (the next in
the list if none plays; `tests/shuffle_replay_test.gd [--noshuffle]`). The race and the replay always play the game's
music (only the loading screen lets you choose another before the start).

### Interface sounds, menu stick, volumes

**Interface sounds** (`scripts/ui_sound.gd`, node `UiSound` of `main.tscn`: a single polyphonic player,
`AudioStreamPolyphonic`, 4 sounds at once, `play_sound`): the game's (`FUN_8004f554(k)` → `FUN_8004f20c`: program k
of the system bank, VAB 0746, note 60): 0 cursor, 1 confirm, 2 back, 3 text box; played by `Main` for the menus' pad /
keyboard actions; the Grand Prix, which takes its keys before `Main`, plays its own (`UiSound.cue`).

**Stick in the menus** (`scripts/menu_stick.gd`, autoload `MenuStick`, kept as the root's last child, behind any
scene added later — the main scene again after the data's rebuild: its `_input` comes first): the left stick's and
the triggers' motions arrive at every change of the axis and each counted as a press (a held stick made a step and a
sound almost every frame); they are absorbed and given back as a key: a press of ui_left / right / up / down (L2 / R2:
r4_maker_prev / next) at once, another after 0.4 s, then every 0.12 s (let go under 60 % of the dead zone); each pad
on its own (connected or heard), its presses carrying its number: the VS BATTLE's car page gives them to their player
(`PlayerInputs.menu_action`, `STICK_ACTIONS`; before, only the first pad was read and without number, hence L2 / R2
and the stick without effect for the VS players); the race reads the axes itself and is not affected.

**Volumes** (`scripts/audio_buses.gd`, `AudioBuses`): three buses to Master, each player put on its own at its
creation — Race (engines, skids, announcer, course sounds), Music (menu and race music, movies, the rules'
narration), UI (menu sounds, the title's voice) — set in Options > Audio (0-100 %, saved).

## Demonstration

The game's mode 5 (`FUN_8005dc98` / `FUN_8005e118`, played here in the lounge): the next course of a shuffled list of
the 8 (`0x8010e374`, reshuffled after 8), 4 models drawn like the game (teams shuffled, maker `0x800a22dc`, car =
base + rand % 4 − 2), no player car: 7 AI cars (`FUN_80046260(7)`, setup `845 + course`, `ai.demo_setup`, default
template, without rubber band) already racing (no intro or start: `Race._demo_start`), filmed by the TV cameras, the
followed car changing every 0x1c2 frames (−2); only the music plays; no HUD or record; 2 min 30 (4500 frames; the
game: 0xe10, 2 min).

## Options

A scene, **`scenes/options_menu.tscn`**, editable in the editor (layout, texts, lists and their choices), its script
`scripts/options_menu.gd` (`OptionsMenu`) and its theme `data/menu/options_theme.tres` (loaded by the scene, editable
in the theme editor). Each control carries a setting of `Settings`: its nodes have a unique name (`%View`,
`%Resolution`, `%TailGain`…), the lists' choices carry their value as id (resolutions: width × 10000 + height; FPS
limits, trail lengths, reflection rates: the value; the others: their rank), the volume sliders their bus as `bus`
metadata, the announcer's boxes their type as `announcer` metadata. Choices can therefore be added, removed or
reordered in the editor without touching the script. The Input and Wheel tabs are their own scenes
(`scenes/input_tab.tscn`, `InputTab.make`; `scenes/wheel_tab.tscn`, `WheelTab.make`, its detect and test buttons
found by their `detect` / `push` metadata), added in `%InputPage` / `%WheelPage`. Main instances it
(`OptionsMenu.make`), opens it (`open`) and listens to `close_requested`, `video_changed` (window, FPS, MSAA:
`Main._apply_video`), `changed` and `name_requested`.

Full-screen black, title top left, the tabs on the left like the main menu's buttons (grey boxes outlined by
`GlowLayer` with their trail: the open tab in red, the others cream; Back below), the page on the right in a lit
frame, its sections separated by a cream rule with their name; lists in grey 0x4a boxes, the active item bordered in
red, sliders filled in red, keys bar at the bottom. Up / down on the column opens the tab, A (or right) enters the
page, B goes back to the tab, B on the tabs closes; L1 / R1 change tab.

Tabs:

- **Game** (Race: view, mirror, vibration, smoothed chase camera roll, front wheels following the car's path; HUD;
  Tail lights: intensity and length of the red tail-light trails in a race; Players: the names).
- **Video** (Display: resolution, fullscreen and vertical sync Off / On / Adaptive on one row; Frame
  rate: limit, limit in the menus, FPS counter; Rendering: HUD bloom precomputed or live, MSAA, reflections, shadows,
  levels of detail, headlights).
- **Fixes** (addition, `scripts/render_fixes.gd`, `RenderFixes.FIXES`: every rendering fix, one line each with its box
  and its shortcut key, adjustable: the key's button then the new key, Escape keeps the old one, Delete / Backspace
  none; a key already taken is removed from the other fix. By default Ctrl + 1 to 8 (physical keys: the same in
  AZERTY), kept in `fixes_keys/<id>`. The shortcut works everywhere, races included (`Main.fix_key`): the fix is
  toggled, saved, applied at once to the cars and course shown (`CarView.apply_sides` / `apply_fixes`,
  `Race.apply_fixes`, `Race.car_views`) and its name shows for 2 s at the top of the screen. The fixes: car and
  course faces visible from both sides, `video/car_double_sided` / `video/course_double_sided` (off by default; the
  game draws only one); "the front face wins", `fixes/back_depth` (faces seen from behind a touch further away,
  `shaders/ps1_car_two.gdshader` and the course copies of `Race._sided` with `BACK_DEPTH`: no more flicker where two
  back-to-back faces overlap). No more option for the production cars' decal square ("No decal square"): it now
  carries the stickers (Time Attack, X), transparent without sticker as in the game. No more option to get back the
  PS1's affine textures and vertices on whole pixels ("Perspective-correct textures", "Steady vertices", removed) nor
  for "Texels kept inside their polygon": the rendering is always Godot's, perspective-correct and without jitter, the
  texels bounded by their polygon and offset (see [Texture offset](rendering.md))).
- **Audio** (Volume: the three volumes; Announcer in race: the calls one by one).
- **Music** (the main menu's and the races' music, see above).
- **Input** (`scripts/input_tab.gd`, `InputTab`), per player: **Player 1** to **Player 4**, each one's input in VS
  BATTLE (`scripts/player_inputs.gd`, `PlayerInputs`: None by default, but on the first launch player 1 gets the first pad connected, then or as soon as one is, `PlayerInputs.pick_first_pad`; keyboard W A S D, keyboard
  arrows, or a device by its name: a pad, the wheel; kept by name whatever order they connect in), their keys, and each one's own steering dead zone (0.15 by default; P1 drives the one-player
  races, `PadInput.steer_deadzones`) and triggers' throttle and brake curves (0 to 2, 1 linear, higher quicker: the exponent `2^(1 - slider)` of the trigger's 0..1,
  `PadInput.trigger_curve`) and max ranges (50 to 100 %, `PadInput.trigger_range`, made by `InputTab` under the
  curves: the share of the trigger's travel that gives the full byte 255, for a pad whose trigger stops short of its
  end, as one read 0.84 at its stop on Windows, throttle 224 / 255; the physics gives full power at 255 alone); shown only with the modern layout, the classic one having no analog throttle / brake),
  the left stick as a neGcon (addition, off by default, `PadInput.stick_negcon`: the stick sends the neGcon's pad
  type, 0x40, instead of the analog pad's, 0x80; `FUN_80022d0c` gives it a full lock of 0x1800 instead of 0x1400 times
  the car's lock factor, about 20 % more) and pad layout in the race (`PadInput.layouts`: classic cross / square the throttle /
  brake, L2 / R2 the gears down / up; modern R2 / L2 the throttle / brake in proportion, cross / square the gears up
  / down; the d-pad's up / down the gears in both; the menus' buttons unchanged), those shown only while the player plays with a pad (not the keyboard alone, nor a
  steering wheel: its own tab; P1: the one-player races' pads; P3 and P4 only in a VS BATTLE of that many); then
  **Menus**: the stick's dead
  zone in the menus (0.5 by default, `PadInput.set_menu_deadzone`; MenuStick's repeat and let-go threshold keep a
  stick that trembles around it to one step); everything is saved. Last, **Pads connected** (`InputTab._update_live`, ten times a
  second): each pad's name, whether Godot knows it as a pad (`Input.is_joy_known`), what the system says of it
  (`Input.get_joy_info`: XInput, Steam Input, vendor and product), its six axes as read, and for player 1's the throttle
  and brake bytes its triggers give: a capture of it tells what a pad that misbehaves on another machine sends.
- **Wheel** (`scripts/wheel_tab.gd`, `WheelTab`, see [Wheel and force feedback](wheel.md)): the first box turns the
  wheel and its force feedback fully on or off (the helper program stopped, the rest of the tab hidden).
- **Benchmark** (not in the game; `BenchmarkRace`, `scripts/benchmark_race.gd`, `Main._start_benchmark`): see below.
- **Cheats** (not in the game; `scripts/cheat_tab.gd`, `CheatTab`): locked by a password (`CheatTab.PASSWORD`,
  "lalilulelo", asked once a game), then "Unlock All Cars" (`GpProgress.unlock_all_cars`: every car in the garage, the
  Extra Trials' cars and the PAC-MAN with them), done once confirmed (Yes / No).

### Benchmark

A choice of scene and Run (only from the main menu, not from a race's pause); the race starts in place of the menus
with the current settings, frame limiter, V-Sync and pad vibrations off; at the finish back to the main menu, the
options open on Benchmark with the result; each run is kept (`BenchmarkRace.add_history`,
`user://benchmark_history.json`, 200 at most) and the tab shows the history, the most recent at the top (date, scene,
average fps, 1 % and 0.1 % lows, 3D renderer; the full result, settings and GPU included, as a tooltip); Start then
Exit stops it without result.

Three scenes, 12 cars, 2 laps each, 12 different models (no duplicate): the player in MMM's TERRAZI DECISION (0474,
the decal version of 0154), green; the rivals, the 11 heaviest models except CAVALIERE and INFINITO (Assoluto) and
BONFIRE (Lizard), triangles of the body, wheels, hubs and decal squares (`tests/polycount.gd --models`): STARLIGHT
2264, RECKLESS 2252, AVERSE 2202, WISDOM 2190, MEGERE 2156, DETECTOR 2110, RUMOR 2090, AMBITIOUS 2074, SUPERNOVA 2050,
TROOP 2016, ESTASI 1998 (the DECISION 1888). They are the decal versions (entries 338-657, exported in colour 1, dark
grey): each is painted a colour of its own (`PAINT_TARGETS`, the closest hue among the car's 16, one already taken
avoided). Courses (triangles of scenery, sprites and models, `tests/coursecount.gd`): WONDERHILL 23940 (the
heaviest; at sunset), OUT OF BLUE 23304, HEAVEN AND HELL 23100, EDGE OF THE EARTH 22572, BRIGHTEST NITE 21996, HELTER
SKELTER 20948, PHANTOMILE 13686, SHOOTING HOOPS 13250; at night (car lighting presets with headlights on from the
start): EDGE OF THE EARTH, BRIGHTEST NITE, SHOOTING HOOPS.

Scenes: "EDGE OF THE EARTH (heaviest night course)", "WONDERHILL (heaviest course)" and "WONDERHILL, 4 players split
screen (AI)" (`BenchmarkVsRace`, `scripts/benchmark_vs_race.gd`, `BenchmarkRace.make`): a four-player VS BATTLE, the
screen in four, each player driven by its own `BenchPilot` (DECISION, STARLIGHT, RECKLESS, AVERSE; the pads ignored)
and 4 AI rivals (WISDOM, MEGERE, DETECTOR, RUMOR) on the course's first Grand Prix setups (`VsRace._ai_setup`; top
speeds 1022 to 920, the pilots' pace; the VS setups only have two rivals that drive, at 1606 at level 3, the others
stayed in place), without momentum at the start; 8 cars, 2 laps (in a pack: less than 5 % gap at the finish, 2 walls
hit in all), measured from GO to the first car home (`BenchmarkRace.Frames`, `figures`, the same figures).

The starting grid is extended backwards in rows of two (`player_slot`), the course's 7 AI setups reused
(`RivalAI.add_rivals`, `RivalCar.setup_rival` accept more than 8 cars); the player last, chase view, driven by its own
pilot (`BenchPilot`, `Race._pilot`; the demo pilot, `PadInput.autopilot`, stays as it is for the tests that replay
it: it hit the walls 25 times in 2 laps of BRIGHTEST NITE): speed limited by grip in the bends (`grip`) and by
steering in the tight bends (`steer_k`), early braking, a little inside the bends, overtaking on the free side, never
faster than a car lined up ahead, a gap in front of a faster one coming from behind, 95 units from the walls; tuned
with `tests/benchmark_test.gd --events` (each wall and contact): no wall hit on the three scenes (the hardest:
WONDERHILL's hairpin, segments 452-459, and its long curve 260-275). Contacts between cars remain possible (the rivals'
AI sometimes comes and touches the car); the result counts them ("Driving: walls, end-to-end pushes, side contacts";
a car contact also sets `wall_hit |= 8`, only `& 7` is a wall, `CarPhysics.touched`). The player, more careful than
the AI, rather finishes at the back; no GP intro but the time trial's momentum and countdown (standing start); no
start boost for the rivals (the GP's put them 100 m from the player in a few seconds, the pack out of sight); about
3 min. Measured from GO to the line: frames, duration, average fps, 1 % and 0.1 % lows (average of the slowest
frames), slowest frame, median and 99th percentile frame time, draw calls and primitives (average, maximum), video
memory, GPU, CPU, 3D renderer and settings. `tests/benchmark_test.gd [--scene=N] [--refl] [--fast] [--shot=T]` (the
settings' defaults applied, as Main does; `--refl` the reflections while racing, as in the game),
`tests/benchmark_menu_test.gd [--abort]`.

## DEBUG menu

The tests (`scripts/tests_tab.gd`, scene `scenes/tests_tab.tscn`, each button's animation in its `what` metadata: GP
presentation, truck delivery for a team / a maker / a heat, title sequence; A / Start skips, B goes back) and "Reset
the save…" (a second press within 4 s erases the save, `GpProgress.reset_all`: season, garage, trophies, Extra
Trials, records) are in the DEBUG menu (Shift+F5), under the car preview, with "Unlock all cars" beside it
(`GpProgress.unlock_all_cars`, not in the game: the 19 cars of every team and maker in the garage, the STAGE 4 EXTRA
cars and the PAC-MAN with them through the flag `debug/all_cars` of `user://gp_progress.cfg`, the Extra Trials
themselves not marked won; "Reset the save…" takes it away too). It shows over the main menu, whose
demonstration and music go on behind its translucent background (`Main._show_debug`, `HomeMenu.set_covered`); R1
stays the team there, and a Tests animation cuts the music while it plays its own.

The DEBUG menu is the scene **`scenes/debug_menu.tscn`** (`DebugMenu`, `DebugMenu.make`: layout, texts, Mode /
Gearbox / Maker / Stage lists editable in the editor; `%Mode`, `%Course`, `%Gearbox`, `%Team`, `%Maker`, `%Stage`,
`%Cars`, `%Picker`, `%Tests`, `%Start`). Its logic is in `DebugMenu` too (the lists of courses, teams and Extra
Trials, the car list's filters, L1 / R1 / L2 / R2 on the preview, "Reset the save…" added in the last row of
`TestsTab`, the command line's choices: `choose_course_id`, `choose_extra_trial`, `choose_team`, `choose_entry`);
Main starts Start's race (`DebugMenu.race_params`), plays `TestsTab`'s animations and takes its gearbox as the other
modes' first choice (`DebugMenu.manual`). The menus' common theme (`MenuFont.theme`) is the resource
`data/menu/menu_theme.tres`.

### Custom Race

Mode **Custom Race** (addition, `DebugMenu.CUSTOM`): a Grand Prix race on any course with any car (the Time Attack's
list), and three more settings, shown in this mode only (`%Laps`, `%AiLevel`, `%CarCount`): the number of laps (1 to
20), the AI level (Easy / Normal / Hard / Expert: the profiles of the Grand Prix's MMM, PRC, RTS and DRT teams,
`Race.custom_level`) and the total number of cars (1 to 8: the player, behind its 0 to 7 rivals on the grid,
`Race.custom_cars`); no record is kept (`Race.custom`, `tests/custom_race_test.gd`).

A course's AI setups are made for the cars of its stage and for the course itself (first rival at 82 % of the stage's
cars' top speed on HELTER SKELTER, the Grand Prix's first and easy race; ~60 % on BRIGHTEST NITE, where they never
reach it): the whole setup (the rivals' top speed and gear-change speeds, words 0 and 10-15; the profiles the rubber
band pulls them towards shifted by as much as the first rival, to keep the Grand Prix's rubber-band amplitude; the
start speed, word 20, ~2,800 on every course, left as it is) is multiplied by the player's car's top speed over the
average of the course's stage's (`Race.STAGE_TOP_KMH`: 169, 192, 215, 305 km/h), times a level bonus (`CUSTOM_BOOST`:
Easy ×1, the Grand Prix's pace for this car; Normal ×1.07, Hard ×1.12, Expert ×1.14, the first rival capped at the
car's top speed: OUT OF BLUE, the fastest of the stage 3 courses, put it beyond; in Expert, the rubber band at half
its reach, `CUSTOM_RUBBER`: its profiles brought halfway to the first rival's setup, in speed, accelerations, gears
and bends) (`Race.custom_speed`, `_scaled_setup`; with the top speed, the speeds of the record that set the gear
changes and turn_fall, the speed from which a rival can hardly turn: left as it was, a rival made faster reached it
sooner and slowed down far more in the bends). Quicker without a higher top speed (`CUSTOM_GRIP`: Easy ×1, Normal ×1.1,
Hard ×1.2, Expert ×1.3): the gears' acceleration and the turn rate in the bends (words 4-9 and 16). Measured (60 s,
Expert, 7 rivals, a REGALO): the rivals' mean distance +2.3 % on HELTER SKELTER, +2.6 % on WONDERHILL. No cheating but at the start (`Race._cap_rival`): each rival never
above its own car's top speed, at every level, once its start boost is over: its record's top speed and its rubber-band
template's (the blend stays between the two) capped at its car's `max_speed_kmh`; the Grand Prix's start boost (word
20, ~2,800, about 385 km/h, over its ramp frames) left as it is. Measured (60 s, demonstration pilot): a REGALO (stage 3, 207 km/h)
in Expert on HELTER SKELTER, its first rival aims at 205 km/h, the rivals drive at 207 km/h on average (185 with only
the top speeds scaled).

## Menu look

**Pad icons** (`scripts/pad_icons.gd`, `PadIcons`): the menus' texts write Ⓐ Ⓑ Ⓧ Ⓨ, shown as white PlayStation
symbols alone, without a disc around, like the game's menus (cross, circle, square, triangle) on the buttons and in
the help lines (`fill`, RichTextLabel), drawn as SVG at 128 × 128 with mipmaps and shown smoothed
(`LINEAR_WITH_MIPMAPS`).

**Keys bar** (`scripts/keys_bar.gd`, `KeysBar`): in the Grand Prix, the Time Attack and the Debug menu (where the
Extra Trial is), the page's keys are at the bottom right of the screen, under a line, as "| key action | … |" like
the game's bar, in BarlowCondensed-Regular (every menu, the main menu included; on its left, except in the Grand
Prix, the music playing, "title |" after a small three-band equaliser, bass, mid, treble, driven by the Music bus,
`scripts/music_eq.gd`, `MusicEq`, an `AudioEffectSpectrumAnalyzer` added to the bus while an equaliser is shown). No
more lit Back / Select / Start / Gearbox / Color buttons on the pages (Time Attack, Extra Trial, the Grand Prix's
one-action pages): the bar's keys are enough; only the Grand Prix's two-button choices (resume / new season) keep
them. The gearbox (AUTOMATIC / MANUAL) is written with the car's specifications, the colour (X) below with its swatch.
Frame corners rounded at 4 (10 before).

**Openings**: TIME ATTACK, VS BATTLE and LINK BATTLE start, like GRAND PRIX and EXTRA TRIAL, with the title's cream /
red light streaks and their name (`TitleScreen.opening`, `Main._opening`). The same banner at the top of the screen at
the GP's team choice: the page, the team and its tuning (DRT Expert, MMM Easy, PRC Normal, RTS Hard: the teams' known
ranking, not found in the game's data).

**Dialogue scene** (`scripts/dialogue_box.gd`, scene `scenes/dialogue_box.tscn`: backgrounds `%Background` /
`%OldBackground`, their edge `%PictureEdge`, veil `%Shade`, frame `%Frame` (its rectangle is the box, frame and tab
drawn), `%Portrait`, `%Caption`, `%Text`, `%Prompt`; the Grand Prix's rules have the same frame, translucent
(`fill`)), at the game's pace (`FUN_80032e24`, `FUN_8001fa40`). Layout measured on the game's "*Mode : Comment" page
(1260 x 945 capture, × 0.794 between the top and bottom bars, centred in 4:3 on the 16:9 screen), with that mention
in the top information bar (`KeysBar`, like the other menus; on the team choice the tuning on the right, on the
maker's its Grip / Drift type): the message's background (1st image of its list, 896 x 448) in a white edge, its bottom
hidden by the message frame, darkened, a new background fading over the old one; the manager's portrait in the middle
of the background (250 x 302), changed when the typing reaches a `{face:n}` (image n of the list) — without the bottom
strip where its name is printed (lines 180-195; lines 178-179, the portrait's black edge, kept), the name rewritten
below in the menu font (`GpData.caption`: the team's manager, or the caption of images 47-49 of MMM / PRC, nothing if
the strip is empty); the typed text (Barlow Condensed Regular font, `data/fonts`) in the game's message frame (its
"*Message" tab top left, in Regular, the "g" raised onto the line like the game's font, white edge; kept black with
white text, outline lit by `GlowLayer.outline_shape` via `shape()`), one glyph every n frames at 30 Hz (`{speed:n}`,
0x6005, kept by `tools/r4_text.py`: 2 for the text, 20 to 40 before punctuation, hence the pauses), then a blinking ▼
prompt (the game draws its button there and waits). A shows the rest of the page, otherwise the next page, otherwise
the next message (`play_messages`, for the GP's sequences), otherwise `finished`; `skip` (B) ends the sequence.
Messages without images (questions, presentations) keep the scene (`keep_scene`) or the box alone.

## Extra Trial

The **Extra Trial** menu (scene `scenes/extra_trial_menu.tscn`, editable in the editor: cards `%Card0-3` and their
`%Count0-3`, the frame `%TrialsBox` and its lines `%Trial0-3` / `%Locked`, the car page; script
`scripts/extra_trial_menu.gd`, `ExtraTrialMenu.make`): first the game's start opening with "EXTRA TRIAL"
(`TitleScreen.opening`), then:

- the team: the four team cards as at the GP's team choice, without the messages' frame; a team whose Extra Trial is
  not open (`GpProgress.extra_trial_open`: its GP won in car 18 with no new try in the final, `0x800f3b28`) stays
  greyed and cannot be chosen; under each card its trial cars; below, the chosen team's four trials (one per maker:
  its course, `Race.EXTRA_TRIAL_COURSES`, and its STAGE 4 EXTRA car, the team's and maker's car 0x13: VULCANO,
  NIGHTMARE, UTOPIA, ECUREUIL), the won trials marked (duel finished first, recorded by `Main` in
  `GpProgress.record_extra_trial`; addition: the 16 won open the PAC-MAN in the Time Attack); left / right, A chooses
  (through the R logo's wait, `MenuWait`), B goes back to the main menu;
- the maker: the same four cards with the makers' images, like the GP's maker choice; under each its trial course
  (WON if won); a maker of which the player has no car of the team stays greyed ("no car of yours"); left / right, A
  chooses, B goes back to the team;
- the car: the Time Attack's car page (`TimeAttackMenu.open_extra_trial`, instance `Main._et_cars`), titled EXTRA
  TRIAL, without the team and maker frames (set by the two pages) or the BONUS class: the player's cars (the garage,
  below) of this team and maker; up / down the stage, left / right the model, X the paint, Y the gearbox; at the top
  the trial (team, maker, course, laps, rival, WON): the duel against the team's and maker's STAGE 4 EXTRA car
  (`et_trial`); A starts (`Main._start_extra_trial`, the player's car against `extra_rival`), B goes back to the maker;
  back to this page after the race. Winning the duel gives the STAGE 4 EXTRA car (`GpProgress.garage_entries`).

**Time Attack and Extra Trial result** (scene `scenes/race_result_screen.tscn`: `%Board`, `%Keys`;
`scripts/race_result_screen.gd`, `RaceResultScreen.make`): after a finished race, before going back to the menu, the
flap board of the GP's result page (`GpResultBoard.setup_lines`), without music: TIME ATTACK and the new records
(race, lap: `Race.new_total_record`, `new_lap_record`) or the duel's place (YOU WIN! / YOU LOSE...), each lap and the
total; A / B / Start / click.

**Interface in English**: every text of the menus, options, keys bars and HUD; the game's texts (the managers'
dialogues, `data/gp/text`) stay as exported.

**AI per event** (checked against the code): in the Grand Prix, the course's setup `0x800a0454[course] + n + 30`
(`FUN_8004d940` mode 1; n = c − 1 for car c 1-4, (c − 5) % 7 from 5, 0 for car 0: 1, 4, 4, 7, 1, 7, 7, 7 setups
depending on the course, each race of the season has one) and the difficulty template of the player's team
(`FUN_80046260` case mode 1: `_DAT_800ad6d8`); the rivals in car c of their team (`GP_RIVAL_TEAMS`); in the Extra
Trial (mode 6, set by overlay 0666) the setup `829 + 2 × course` and the chosen maker's template (`_DAT_800f39d6`),
the rival in the team's and maker's STAGE 4 EXTRA car; no AI in the time attack.

## VS BATTLE

The **VS BATTLE** (scene `scenes/vs_menu.tscn`: `%Settings` with `%Box`, `%MapBox`, `%Row0-5`, `%Player0-3`,
`%CarPage` with the panels `%Panel0-3`, instances of `scenes/vs_car_panel.tscn` (`VsCarPanel`, exported property
`player`); `scripts/vs_menu.gd`, `VsMenu.make`; `scripts/vs_race.gd`, `VsRace`): two players on a screen split in two,
like the game's modes 2 and 3 (overlay 0661, `FUN_801151fc`).

**Menu, first page**: the course (its map beside it, `CourseMap`), laps 2-9 (3 at the start, `_DAT_800f3be0`), the
cars' **stage** (addition: the Time Attack's classes, `TimeAttackMenu.STAGES`, BONUS the PAC-MAN; chosen here and no
longer on the car page; seven lines, `%Row6` a copy of `%Row5`, `ROW_STEP`), players 2-4 (addition: the game has two),
cars players included (`_DAT_800ac754`: 2-4, 0 to 2 AI rivals, mode 3 from 3 cars; here up to 8), the rivals' level
0-3 (`_DAT_800ac080`), and the two-player screen: top / bottom like the game or left / right (addition: each view the
full height, the full screen's vertical field, the HUD at 0.57); below, only each player's input
(`PlayerInputs.describe`).

**Car page.** A: the R logo's wait, then the car page split in two (`scripts/vs_car_panel.gd`, `VsCarPanel`): each
player chooses at the same time on their own keys (`PlayerInputs.menu_action`: their pad, or their key set — W A S D,
Space ready, Escape back, Z / C (L2 / R2) team, Q / E (L1 / R1) music, X decals, F gearbox; arrows, Enter, Backspace,
Home / End, Page Up / Down, Insert, Delete), in their half **the Time Attack's car page** (`CarChooser`, at that size:
`VsCarPanel.LAYOUTS` "half" / "quarter"); with two players from top to bottom: the name, the pad, the team in a lit
frame with its logo (`team_box_rect`), the stage's car list, then the car, its name, its figures and its palette; with
three or four, the list on the left and the team's frame top right above the car (no more team / stage line under the
pad) (up / down the car, left / right the colour, L2 / R2 the team, R1 the next music, X the decals line, cross keeps,
circle or square cancel), the chosen line circled in red (the menu's `GlowLayer`); A "READY" locks, B takes it back;
both ready, the race; B on a car not ready goes back to the settings.

**With 3 or 4 players** (addition; `VsRace.more`: one `VsRace.Seat` per player 3 and 4, what `VsRace` keeps for P2 in
its own fields): the car page in four quarters (`VsCarPanel.compact`), the race in 2 × 2 (P1 top left, P2 top right,
P3 bottom left, P4 bottom right; with three the last quarter black), each view at the full screen's field and its HUD
at half size, the grid rivals in front then P1 to P4, the rivals' rubber band averaged over all the players, a set of
lights per view for each car (layers `LIGHT_LAYERS`, skies `SKY_LAYERS`, cars `MORE_LAYERS`), each player's engine and
squeal (`RaceAudio.add_second_player`), the vibration on 4 ports (`PadRumble.PORTS`); P3's and P4's cars each have
their reflection cube (like P2; they reflected P1's, another player's surroundings and cars), which does not see its
own car; in split screen (2 to 4 players), the players' cubes at 128 pixels at most (`VsRace.SPLIT_CUBE`), the AI's
at 64 and 30 frames/s at most (`SPLIT_RIVAL_CUBE`, `SPLIT_RIVAL_RATE`, `RivalCubes.max_size` / `max_rate`), whatever
the OPTIONS > Video settings; the FPS counter only once, in the middle of the screen (`RaceHud.fps_centred`), no
longer in P1's view. Each player drives with the input chosen in OPTIONS > Input (`PlayerInputs.count`, `resolve`); the VS BATTLE
does not start while one has none, or its device is not connected (`PlayerInputs.missing`: that player's line in
red, a message in the keys bar).

**Race**: a single 30 Hz loop like `FUN_800382ac` case 2 / 3 (both pads, both driving models, the AI, the phases and
the contacts of all the cars), then two views (`FUN_8006f2b0` views 2 and 3: 320 × 120, centres 160,60 and 160,180,
H 290), player 1 at the top, each with its camera (intro tracking shot `FUN_80033974`, chase / inside, orbit, rear
view; each view rendered at the window's real size in pixels, `VsRace._fit_views`), its HUD (at two thirds) and its
sky; grid of `FUN_80038060` (mode 2: P1 slot 0, P2 slot 1; mode 3: rivals in front, then P1, P2). Rivals: setup
`797 + 4 × course + level` (`vs_setups`, template 0) and the two-player rubber band of `FUN_80049d78` (computed for
each player then averaged, `FUN_80049748`: `RivalAI.rubber_blend`); the boost kick at the start only exists in the
Grand Prix (`_DAT_800f4ef4 == 1`), as in the game (none in the Extra Trial either). The first to complete their laps wins and ends the
race (`FUN_80114a54`: state 4, 0x5a frames), WIN / LOSE, back to the menu.

Controls (Options > Input, None by default: each player chooses a pad, the wheel, W A S D (E / Q gears, C view, B
rear view) or the arrows (End / Delete gears, Page Down view, Insert rear view)); the vibration goes to each player's pad (the car's port, field 0x218).

Each view has its own lights: each car has a second set of lights (`CarView.split_lights`) turned towards P2's camera
— halos, trails projected on its screen, lamps lit by the angle —, each set on its view's layer (`LIGHT_LAYERS`), and
its own sky: the tunnels' fade to black and the panorama by its camera's segment (`Race.sky_state`; the second sky by
the sky shaders' `view_fade` instance parameter). Separate body reflections: a second cube around P2's car
(`CarReflections` with `global = false`), read by its own reflection pass alone (`shaders/ps1_car_env_local.gdshader`,
the common body in `ps1_car_env.gdshaderinc`, `CarView.use_cube`); each cube sees its player's sky and lights, not its
own car. The course's actors follow P1's camera. Port's choice: the rivals' cars (the game's choice is not traced: the
Grand Prix's rule on P1's car).

## LINK BATTLE

The **LINK BATTLE** (scene `scenes/net_menu.tscn`: `%Box` (in the lobby in place of `%LobbyBox`), `%Info`,
`%LobbyMap`, the players' cards `%Card0-1` and their labels, `%Row0-5`, `%InfoText`, `%Address`, the Time Attack's
car pages `%CarChoice`; `scripts/net_menu.gd`, `NetMenu.make`; `scripts/net_race.gd`, `NetRace`;
`scripts/net_link.gd`, `NetLink`): two machines, one player each, on a local network or over the Internet, on the
principle of the game's mode 4 (the link cable: each console runs the whole race and the pads are exchanged frame by
frame, buffers `0x800ad6c8`, counter `_DAT_800ac760`).

The cable is UDP here (ENet, port 24540): a reliable channel for the lobby, the pause, the exit and the checks; an
unreliable channel for the pads (5 bytes per frame: steering, throttle, brake, flags, view button), each packet
repeating every frame not yet acknowledged. A frame only runs when both pads are there (lockstep); each pad is read
`delay` frames ahead (half the ping in frames + 1, 2 at least, chosen by the host at the start). The pads leave as soon
as made (`flush`): waiting for the next tick's `service` cost a frame of that delay, and left a machine without reserve
freezing its race at the slightest jitter, the frame rate staying high. The machine behind catches up by playing two
frames per tick; each also tells its reserve in its packets, and the one keeping two frames more for 15 ticks plays
one more to even out. The race is the VS BATTLE's (the host P1, the guest P2, AI rivals, end), each screen showing its
player full screen. A checksum of the cars every 30 frames checks that both races stay identical (OUT OF SYNC
otherwise). Pause: on one machine, the other waits ("… PAUSED" / "WAITING FOR …"); EXIT takes both back to the lobby.
Both machines must run the same build: the guest's hello carries it (`NetLink.build_id`: the commit the release was made
from, `build_id.txt` written by the CI before the export; "dev" without it), and the host refuses another one ("a
different version of the game (… here, … there)"; the protocol's own `VERSION` checked first). The main menu shows it
after the version number. A host name to join is resolved on IP's own thread (the lobby no longer freezes on a slow
DNS); the name sent is player 1's ("PLAYER" when none is given); the router's port mapping is named "R4GE link".

**Lobby**: HOST A GAME (local network addresses shown; for the Internet, the port is requested from the router by UPnP
and the public address shown, otherwise UDP port 24540 must be forwarded by hand or a VPN like Tailscale / ZeroTier
used), the local network's games heard (the host's beacon in broadcast, port 24541), JOIN BY ADDRESS (IPv4, name,
`[IPv6]`, `:port`; the last kept in `user://link.cfg`). The lobby, in this order: **COURSE, LAPS, STAGE, CAR, CARS
(the AI cars), RIVALS' LEVEL, then START (the host) or READY (the guest)** (seven lines, the seventh a copy of
`%Row5`): the host sets everything (left / right; the course is chosen here, apart from the car), the guest sees its
settings greyed as they arrive ("settings" carries the stage); CAR opens the Time Attack's car page (`CarChooser`, the
stage's cars; B goes back to the lobby); a new stage takes back both cars ("nocar"); the guest says READY once its car
is chosen ("ready", taken back if it chooses another); the host starts when both are. The lobby is laid out like the
VS BATTLE's page: the settings on the left, the course's map on the right, and a card per player (name, host / guest,
car, maker and gearbox, READY (the guest: after its READY), CAR CHOSEN or CHOOSING A CAR…, wins, ping; player 2's card
waits with scrolling dots and the addresses to give: local network, Internet, port).

Not from the game: the network, the delay, the check, the full screen; one player per machine (the game allows two).

**Players' names** (addition; `PlayerInputs.names`, saved in the settings): at the first launch, after PRESS START,
player 1's name is asked over the main menu (`scripts/name_entry.gd`, `NameEntry`, arcade entry in a small panel, the
name on one line (10 letters at most, a line under each place, the cursor's letter underlined and blinking), up /
down the letter, left / right the place, A the next, Start OK, B erases; on the keyboard one types, Backspace,
Enter); Options > Game, a button per player to change it. The name shows on the garage's card (top strip and PROGRESS
panel), in VS BATTLE (settings, car pages) and it is the one sent to the other machine in LINK BATTLE.

## Garage

The **Garage** (scene `scenes/garage_menu.tscn`: the four panels `%ProgressBox`, `%TrophyBox`, `%RecordsBox`,
`%CarsBox` are placed and resized in the editor, their content (labels, bars: a `ColorRect` and its fill `%…Fill`,
trophy and car cells) is laid out there and edited too, the script only filling in the values; the trophy's 3D view,
`%TrophyViewport` with its lights and camera, shown by `%TrophyView`; script `scripts/garage_menu.gd`,
`GarageMenu.make`): the progress as a dashboard of four panels (`GpProgress`, `Race.records`): PROGRESS (Grand Prix
won, cars in the garage out of 321: 16 × 20 and the PAC-MAN, trophies, Extra Trial events won out of 16 and the PAC-MAN they open, teams
with the Extra Trial open), TROPHIES (the nine trophies in cells, the chosen one turning in 3D — dark while not won —,
how many times and what gives it: `GpSeason.TROPHIES`, the team and the makers whose season ends in car 18, written by
its name ("GP finished in the ASSOLUTO SQUALO or LIZARD RECKLESS (DRT)"), trophy 2 for any other win; left / right or
click), RECORDS (lap and race of each course, time attack and Grand Prix), CARS (the garage by team and maker, n / 20:
the seasons' 19 and the Extra Trial's STAGE 4 EXTRA, and a bar; the total of 321 with the PAC-MAN, the custom cars
not counted); B goes back to the main menu.

## Time Attack

The **Time Attack** menu (scene `scenes/time_attack_menu.tscn`, editable in the editor: pages `%CoursePage` /
`%CarPage`, frames `%MapBox`, `%TeamBox` that the outlines follow; the course menu made by the script, `MENU_RECT`;
the car page is `CarChooser`, `scripts/car_chooser.gd`: the list (a click chooses, the mouse wheel scrolls it by
`WHEEL_ROWS`, the car chosen kept), the car, its texts, the palette and the decals line, at the size of its layout (`CarChooser.FULL` here, `VsCarPanel.LAYOUTS` in the VS BATTLE's halves and quarters);
script `scripts/time_attack_menu.gd`, `TimeAttackMenu.make`, also the car page of the Extra Trial and the LINK
BATTLE), full screen on black, same grey boxes and light outlines.

### Course page

On the left the menu, like the VS BATTLE's settings: COURSE, MODE and STAGE, one line each (its name, its value
between ◀ ▶; the chosen line in red, preceded by ▶) in a single lit frame, in Barlow Condensed SemiBold, without grey
background; below, the course's **top 10** in the chosen mode (`Race.top_records`: rank, time, car, player; "race"
the mode's race times at the game's laps, kept at the finish; "lap" the best lap of each BEST LAP run, replaced as it
improves; `user://records.cfg`, section `top`); on the right the course's map seen from above in a lit frame without
grey background, without arrows, a red trail going round from the start line (marked by a lamp).

**MODE**: the game's laps ("3 LAPS", 6 on SHOOTING HOOPS) or **BEST LAP** (addition: endless laps,
`Race.best_lap_mode`, `laps()` 999: only the lap record is kept, beaten at once, `Race._save_best_lap`, never the race
time; the player leaves through the pause whenever they want; the modern HUD shows "LAP n" without total, the classic
the last three laps and the lap record in place of the race's). **STAGE**: STAGE 1 to 4, STAGE 4 EXTRA (the makers'
extras — VULCANO, NIGHTMARE, UTOPIA, ECUREUIL —), BONUS (the PAC-MAN alone once the 16 Extra Trial events are won,
`GpProgress.pacman_open`); a stage without a car of the player's writes "(no car)" in grey. Up / down the line, left /
right (or a click) changes it, A ("Choose") goes to the car, B ("Back") goes back to the main menu; the keys in the
bottom bar (`KeysBar`; R1 next music is not shown); the LINK BATTLE has no MODE (its laps are the duel's, the line
greyed).

### Car page

On the left the stage's and team's **car list** (addition; `_fill_list`: the maker's logo, model and top speed in
Orbitron, maker and GRIP / DRIFT in Barlow Condensed Regular; by stage, maker and speed; scrolling, without a frame
around, the chosen line lit and circled in red; up / down or a click change car), on the right the car alone (a
`CarPicker` in bare mode, `set_bare`: without the garage image, the buttons, the texts or the maker's frame; the mouse
still turns around it), its name (without arrows) and its specifications below, then its **palette** ("TEAM": the
team's livery, then the colours of its paintable version, the colour worn circled in white; **left / right** or a
click change it; none for the extras and the PAC-MAN); **L2 / R2 the team** (the time attack's tunings, MMM, PRC,
DRT, RTS; frame with its logo top right), **R1 the next music** (L1 the previous: the menus' list, `music_next` /
`music_prev`, `Main._music_step`), **X the decals**: a line in place of the palette, in its style (a cell like "TEAM"
with the dressed slot, `CarView.sticker_slots`, up / down to change it; then the decals, left / right or a click for
the one worn, put on at once and kept: none, the Garage's 24, R4.BIN 0676, the player's; 19 at a time around the one
worn, in 36-pixel cells, `DECAL_BOX`); cross keeps the choice (saved), circle or square cancel it (the previous decals
put back), and the palette comes back; with the team livery (no slot), square does nothing. Y the gearbox, A starts,
B goes back to the course. The car a little closer (`PICKER_ZOOM`).

**Only the player's cars**, like the game: those of the garage (`GpProgress.garage_entries`: the cars of the Grand
Prix won, and the STAGE 4 EXTRA of a won Extra Trial duel); the page opens on a team that has a car in the stage;
none: "No car of this team yet". The Extra Trial keeps its team and maker there and lists every stage, like the LINK
BATTLE's guest. The VS BATTLE and the LINK BATTLE have every car, PAC-MAN included (`vs_player`),
`TimeAttackMenu.all_cars` too (tests).

### Custom team

**"Custom" team** (addition, not in the game; `TimeAttackMenu.CUSTOM`): after RTS with L2 / R2, in the Time Attack
only (not in the Extra Trial, the VS BATTLE or the LINK BATTLE); the recreation's own cars, put in the game's stages,
all open (the team frame "CUSTOM" without logo). For now two of the game's grip cars changed into drift cars by
`tools/godot_custom_cars.py`: in STAGE 3 the Terrazi STARLIGHT (PRC tuning, entry 0869), in STAGE 4 the Terrazi
DECISION (MMM tuning, entry 0794). Body, textures, lights, sound and colours: those of its paintable version (0549,
0474); chassis and gearbox (dimensions, power curves, ratios): those of the base car; handling (the `engine` block:
steering, grip / drift, drift threshold…): that of the drift car of the same rank, stage and team, the Assoluto
INFINITO (PRC, stage 3) for the STARLIGHT and the Assoluto AQUILA (MMM, stage 4) for the DECISION (the Lizard IGNITION
and TAMER have the same block). The entry is the paintable version's + 320: the game's computations on the entry
(`(entry - 18) % 320`: maker, model, engine sound bank) give those of the base car. Only `car.json` exists in
`data/cars/car_0869/` and `car_0794/`; `AssetPath.of` reads the other files in the base car's folder
(`data/cars/custom_cars.json`). `index.json` gets their items (`"custom": true`, `"base"`: the paintable version),
absent from the game's teams; to be run again after `tools/godot_export.py`, which rewrites `index.json`. Test:
`tests/custom_cars_test.gd` (menu, race started). Measured with `tests/drift_test.gd 1 <entry> lift`: lifting off in a
bend, the custom STARLIGHT goes into a drift like the INFINITO, the game's does not.

### Colour and stickers

Left / right the model ("◀ NAME ▶", speed, GRIP / DRIFT, n / m; the chosen model is kept per team, maker and stage),
X (square on the pad; "Color and decals") opens the `%Custom` panel bottom right (nothing for the extras and the
PAC-MAN): the colour (the team livery then the paintable version's 16 colours), the sticker slots of the car shown
(`CarView.sticker_slots`: the paintable version's decal squares, named by their orientation, RIGHT, LEFT, HOOD,
ROOF…, none for a team livery) and the game Garage's 24 stickers ("sample Decals", R4.BIN 0676, exported by
`export_decals` of `tools/godot_export.py` to `data/cars/decals/`) or NONE, transparent like the game's blank sticker
(`FUN_8006f914`), by default, then the player's stickers: the images of the `Sticker` folder next to the game (like
`Music`; the project's in the editor, ignored by it, `.gdignore`; `scripts/sticker_list.gd`, `StickerList`: .png,
.webp, .jpg, .bmp, .tga, of any size — 64 × 64, 128 × 128, 256 × 256…, a larger one brought down to 256 on its longer side when read, preferably square, the whole image covering
the square —, transparency by their alpha, under 50 % not drawn), read at their resolution, without filtering or
"Textures shift" (`game_texel.gdshaderinc` `sticker_texel`, `ps1_car.gdshaderinc`, `sticker` / `sticker_on`, kept as
"file:<name>"); the grid scrolls if there are many.

The body's reflections go over the stickers' opaque areas (addition: in the game the sticker, drawn after the panel's
reflection pass, covers it): on the paint (slots `…:env`, found at export from the body triangles taken up by the
pass), an `env_` copy of the slot with the body's normals (`conform_decal`), cut at the sticker's opaque texels (`cut`,
`sticker` in `ps1_car_env*`), the sticker 3 mm above the body to hide the body's pass under it: a single reflection,
continuous with the panel's; through its transparent texels, the body's; ◀ ▶ ▲ ▼ to move, A to choose, B or X to
close, the mouse too.

In the game, a single sticker, the player's (created or loaded in the Garage, overlay 0662, copied from VRAM 640, 0),
goes on every square, and the sample stickers unlock with the progress; here one sticker per slot, all offered. Kept
per car version in the settings (`cars/stickers`, `CarView.stickers`), they follow the car in the race, in the replay
and in the previews. The car page's texts in Orbitron; team and maker names alone in their frames (on two lines if
needed, without "TEAM" / "MAKER"). The stickers' squares are laid onto the body at export (`conform_decal` of
`tools/godot_export.py`, `--decal-squares`: each square cut into 8 × 8, its points brought back onto the body's
surface along its normal, 0.6 unit above (about 3 mm: in front of the body's reflection pass, moved forward by 2 mm);
one slot per surface, `clut_1018@slotN`): flat, the FATALITA's hood one went under the domed hood (up to 3.2 units),
which the game still draws over it (ordering table, bias −23 against −18). Y or G ("Gearbox") automatic / manual (at
the start the Debug menu's), A ("Start") starts the race, B goes back to the course. The view is the OPTIONS'; on
leaving the race, back to this page.

The preview follows the OPTIONS like the Debug menu's (`Main._pickers`). Launch common to both menus: `Main._launch`.

## Debug menu modes

The Debug menu, in the game's order: mode, course, gearbox, then the list's filters: Team (the team in the Grand Prix,
set by the event in the Extra Trial, the tuning in the time attack; also L1 / R1 on the pad, Q / E), Make (All,
ASSOLUTO, LIZARD, TERRAZI, AGE SOLO; also L2 / R2, Page Up / Page Down) and Stage (All, or 1 to 4: the course's by
default in the Grand Prix, All otherwise), and below the list of the cars they leave (small maker logo, "MODEL · STAGE
n - speed", with the mouse or the cross):

- time attack (alone): the game's 320 team cars, on every course, by team (L1 / R1 as in the Grand Prix; MMM, PRC,
  DRT, RTS, in increasing order of average top speed, 80 cars each). The extras (slot 19) are their team's "Stage 4
  EXTRA" (an item of the Stage filter, in the time attack only), with the PAC-MAN bonus car at PRC (car 0x27 of team 2
  in the game). As in the game, a car is taken in its team's livery or painted (the preview's "Color" button): painted,
  it is its version from the decal set (`0x80012208`: entry + 320 as soon as a colour is chosen; same files 000 / 001,
  mesh with the logo's square, removed: palette 0x1018), the index's `paint_entry` field (`export_cars`; 8 of these
  versions are identical to the "presets" 357-497 and go through them). The extras and the PAC-MAN have no paintable
  version (their slots in the decal set hold the presets, or a texture in livery: `r4_car2obj.unpaintable`). In the
  race, the car's team stays the chosen one (`Race.car_team`);
- Grand Prix against 7 AI rivals: the chosen team's cars, Stage filter on the course's stage in the game's GP (HELTER
  SKELTER, WONDERHILL: stage 1; EDGE OF THE EARTH, OUT OF BLUE: 2; PHANTOMILE, BRIGHTEST NITE: 3; HEAVEN AND HELL,
  SHOOTING HOOPS: 4), extras excluded;
- Extra Trial (`--extra`, `--extra=N`, N = 1-17): the game's mode 6 (overlay 0666). "Course" lists its 16 events, one
  per team × maker: a duel against this team's and maker's extra (car 0x13: VULCANO, NIGHTMARE, UTOPIA, ECUREUIL), on
  the course of table `0x80117098` (menu indices passed through `0x8009f828`):

  | | ASSOLUTO | LIZARD | TERRAZI | AGE SOLO |
  |---|---|---|---|---|
  | MMM | HELTER SKELTER | HELTER SKELTER | HELTER SKELTER | OUT OF BLUE |
  | PRC | PHANTOMILE | PHANTOMILE | SHOOTING HOOPS | PHANTOMILE |
  | RTS | BRIGHTEST NITE | EDGE OF THE EARTH | EDGE OF THE EARTH | EDGE OF THE EARTH |
  | DRT | HEAVEN AND HELL | WONDERHILL | HEAVEN AND HELL | HEAVEN AND HELL |

  The car is imposed: the rival's (the game: a car from the chosen maker's garage, `FUN_80114c44`, designates the
  event, then the player's car becomes car 0x13 of its team and maker, `_DAT_800f4f4c = CONCAT12(0x13, …)`); the list
  only has it, the filters show its team, its make and "Stage 4 EXTRA", locked. Addition: a 17th event, PAC-MAN against
  PAC-MAN on PHANTOMILE (the PRC events' course). The game does not have this duel: its garage simply gives the PAC-MAN
  when the 320 cars are there (overlay 0662 `FUN_80114ccc`: car 0x167 = team 2, maker 0, car 0x27), and the Extra
  Trial's list leaves out car 0x27. The player starts 2nd of 2 (`FUN_80038060` case 6: place 1, one rival), on the
  time attack's laps (`0x8009fadc`: 3, 6 on SHOOTING HOOPS). The rival's AI: the course's Extra Trial record
  (`FUN_8004d940` mode 6: archive 2, file 100 + 2 × course = R4.BIN 829 + 2k, `et_setup` of `course.json`), its rival
  0 record and the event maker's template (`FUN_80046260` case 5: 0x150 + maker × 0x30; only the templates of the
  makers racing on that course are filled); without the Grand Prix's own settings (rubber-band weight at 800, no
  blocking gap or stretched start momentum). These rivals go much faster than the Grand Prix's (HELTER SKELTER: top
  speed 1533 against 1015-1299). The game's difficulty: the event maker's template (`templates[extra_maker]`), towards
  which the rubber band only brings the rival's record closer if the player is far ahead (gain 0 in these records); no
  start momentum.

  (A former maximum difficulty, not in the game, the fastest template all the time, +60 %, start momentum, has
  been taken out.) Intro: the time attack's, without race queens, like the game. L1 /
  R1: the same maker's event in the neighbouring team (except the PAC-MAN event).

### Car preview

The car is chosen on its model (`CarPicker`, like the car view of the game's garage, overlay 0662 `FUN_801155f8`): in
front of the game's garage image (0673, TIMs 0-17: 18 strips of 48 × 96 of a 288 × 288 image, without its white
frame), stretched whole in a fixed-size 16:9 window (the texts around do not move it), the car's maker's logo in the
corner (logo block of its 0722 card: 12 ASSOLUTO, 15 LIZARD, 18 TERRAZI, 21 AGE SOLO) with the handling below it
(GRIP / DRIFT), the 3D rendered at that window's real size in pixels, the car turns on the lit area of the floor
(+8 / 4096 of a turn per frame) under a fixed camera; meshes, livery and lights from `CarView`, first set on a
starting grid (30 physics frames: wheels and suspension at rest), fixed studio lighting (GTE model of
`ps1_car.gdshader`), a reflection pass whose cube map sees the game's reflection image as a panorama
(`course_0001_env.png`, u, v 128..255); below, only the model (the make is the corner's logo), the stage and the top
speed.

With the mouse on the image: dragging (left) turns around the car, dragging (right or middle) moves the view, the
wheel zooms, a double click goes back to the game's view (the car no longer turns while the view is moved); a "Full
screen" button (then "Back" or Escape); in full screen in the DEBUG menu only (`CarPicker.lod_tools`), a level of
detail button going from one to the next: "LOD 0 (full)", "LOD 1", "LOD 2" (the simplified bodies, `car_X_lod1.bin` /
`_lod2.bin`, built on first request: `CarPicker.set_lod_level`, `CarView.build_lods`), "LOD 3 (lights only)" (the
lights alone), with the number of triangles shown ("none for this car" without simplified bodies); back to LOD 0 on
leaving full screen; `tests/lod_preview_test.gd -- --notitle` (`lod_preview_<k>.png`); a "Layers" button: boxes to
show / hide each element of the model (body, reflections, shadow, tread, bevel, sidewalls, other wheel faces, discs
and calipers, lights; `CarView.show_layer`, the wheels' surfaces carry their role after "@", `round_tyres`); a "Color"
button (team cars except extras): "Team livery" or the game's 16 colours (0x80012e8c: the 16 × 20 block of atlas 0912
copied onto the palettes of lines 216-235, columns 48-63 of the car's page), swatch = the palette entry that changes
with the paint and that the car shows most; applied without re-export by the shader (`page_idx.png` = 4-bit index of
each texel, `data/cars/paint_atlas.png`, `CarView.set_paint`), kept from one car to the next and in the race; a
"Start" button. Pad: the d-pad moves the focus (which goes back to Start at each return to the Debug menu, to "Debug"
in the main menu), A confirms, B closes OPTIONS (and the lists) and brings back from the Debug menu to the main menu;
Godot 4.7 has no pad button in `ui_accept` / `ui_cancel`, `PadInput.setup_actions` adds them. Menu images exported by
`tools/godot_export.py` (`export_menu`: `data/menu/garage.png`, `team_XXX.png` = 0722 cards, `title.png`).

### Settings

In the OPTIONS panel (the main menu's "Options" button, or the pause's OPTIONS): start view (the game's chase at 0x2d0
behind, chase 2 at 0x348 and chase 3 at 0x3c0, further back at the same height and angle, hood, inside), music (auto
by course, none or an XA track), resolution, frames per second limit (slider from 0 = none to 480 in steps of 30, 480 by default;
the same steps on the pad), limit in the menus ("FPS limit in menu", addition, same slider, 240 by default: the lower of
the two while no race runs, menus and lounge included, `Main._limit_fps`) and FPS counter in the HUD, wheel detail
("Wheels detail", addition: High, the tyres rounded in 32 facets per turn, Medium, in 16, or Low, in exactly 12:
`car_X_<part>_med.bin` and `_low.bin`, exported by `tools/godot_export.py --wheels-medium` and `--wheels-low`,
`CarView.wheels_detail`, taken when the car is built), anti-aliasing (MSAA off by default / 2x / 4x, the former 8x read as 4x, FXAA alone
or FXAA + MSAA 2x — a screen-space pass on the 3D render, `Viewport.screen_space_aa`, almost free, blurrier —, also
for the menu's preview; off, the race's render costs the GPU about half as much in 1080p), mirror (yes / no; never
during the rear view from the inside view), body reflections in the race too, "Car reflections" (slider 0 to 8,
`video/car_reflections`, 4 by default: 0 no reflection, menus included, `Race.reflections_off`,
`CarPicker.reflections_off`; n the player's car and n − 1 rivals with their own reflection, `RivalCubes.count`; it
replaces "Reflection style" and "Rival reflections", converted on loading) and the reflections' rate ("Reflection
rate": 15, 30 or 60 frames/s, the rivals by it).

The player's files (`settings.cfg`, `records.cfg`, `gp_progress.cfg`, `gp_season.cfg`) go through
`scripts/safe_config.gd`: written to `<file>.tmp` then renamed over the file (a save cut short leaves the old file
whole), and a file that cannot be read whole copied aside first to `<file>.bad-<time>` (Godot keeps what comes before
a faulty line; the next save would drop the rest).

These settings are kept in `user://settings.cfg`, held by the **`Settings`** autoload (`scripts/settings.gd`,
declared in `project.godot`): each value by its "section/key" key (`Settings.get_value` / `set_value`, its default
value in `Settings.DEFAULTS`), `Settings.save` writes it (with what the Input and Wheel tabs change directly: names,
inputs, volumes, wheel), `Settings.apply` puts it where the game reads it (`HudBloom`, `CarLights`, `PadRumble`,
`RaceHud`, `Announcer`, `AudioBuses`, `PadInput`, `PlayerInputs`, `WheelInput`). Main reads the file again at its
start (`Settings.load_file`, then `Settings.apply`, also without file) and sets its OPTIONS widgets from it. At the
first launch (values of `Settings.DEFAULTS`): 1280 × 720 windowed, VSync off, classic HUD, HUD bloom 40 %, limit 480
fps (240 in the menus), tail-light trails at 100 % and 4 frames, no anti-aliasing, projected car shadows (6 at most,
512 × 512, the rivals' 256 × 256), reflections at 60 fps and 256 × 256 (the rivals' 128 × 128), 6 cars' headlights. The tests start in `_initialize` (not `_init`):
Godot has only created the autoloads by then.

Menu font (main menu, OPTIONS, pause): Barlow Condensed (SemiBold, Bold for the titles; `data/fonts/`, SIL OFL licence
`data/fonts/OFL.txt`), the closest bold condensed grotesque to the game's menu font (`data/menu/font.png`);
`scripts/menu_font.gd`. The race HUD keeps its own.

The project uses Godot's default renderer (Forward+, Vulkan); the Compatibility mode works too.

## In the race

### Grand Prix race

7 rivals driven by the original AI (`FUN_8004a488`), the player starts from the last slot
(`FUN_8002293c(player, 0, 7)`), ranking `POS n/8` in the HUD; 2 laps on HELTER SKELTER and WONDERHILL, 3 on the
others, 6 on SHOOTING HOOPS (`Race.LAPS_GP`); in the time attack and the Extra Trial 3, 6 on SHOOTING HOOPS
(`Race.LAPS_TA`, `0x8009fadc`). Before the start, the GP's intro: the team's scripted camera over the course then the
grid, with the team's race queen (see below); throttle shortens it.

The game's GP chains the courses `0x8009f828[race]` (HELTER SKELTER, WONDERHILL, EDGE OF THE EARTH, OUT OF BLUE,
PHANTOMILE, BRIGHTEST NITE, HEAVEN AND HELL, SHOOTING HOOPS) in heats of two, and gives a new car after each heat by
the points (`FUN_8003a4b8`): car no. 0 of the team and maker, then 1-4 (stage 2), 5-11 (stage 3) and 12-18 (stage 4),
the R4.BIN entry being 18 + (team × 4 + maker) × 20 + no. Used here (`Race._pick_rival_models`, `Race.gp_race`):
rival n (grid slot n) has the car of the same number from team `0x8009f600[team × 8 + n − 1]`, of the player's maker
if it is the player's team, otherwise of `0x8009f5fc[its team]` (`0x8009f5fc[player's team]` if it is the player's
maker) (`FUN_8003224c`); e.g. DRT ASSOLUTO no. 1: RTS LIZARD, PRC TERRAZI, MMM AGE SOLO, DRT ASSOLUTO, then the first
three again. The rivals' records: the course's GP setup, file `0x800a0454[course] + race + 30` (R4.BIN 759-796,
`0x8004d940`), race = no. − 1 for 1-4, (no. − 5) mod 7 from 5 (0 for no. 0); the record's difficulty template 0-3 =
the player's team in the game's order DRT, MMM, PRC, RTS (`FUN_80046260` case 0: `_DAT_800ad6d8`). As in the game,
they start very fast (the GP's start boost towards the speed +0x28 of their record) then adapt to the gap with the
player.

### Resolution

1280×720, 1600×900, 1920×1080, 2400×1350, 2560×1440 or 3840×2160, windowed or full screen, remembered in
`user://settings.cfg` (the size itself). The interface is designed at 1280×720 and scaled (stretch mode
`canvas_items`); the 3D is rendered at the chosen resolution (`scaling_3d_scale` if the window is limited by the
screen or in full screen). The vertical field stays the game's (45°), the image widens to 16:9.

### Hood view

**Hood view** (addition; `R4Camera.HOOD`, between chase 3 and the inside view, also as start view in Options > Game):
the camera fixed on the body (its pitch and roll, the suspension included, without the chase's lag), placed on each
car by its profile (`CarView.hood_transform` / `_hood_spot`): the body's height along its middle in 20 slices from
front to back, the windscreen's foot (on a single-seater like the Terrazi STARLIGHT, the cockpit's front) where it
starts rising (two slices in a row each 5 % higher), the camera three slices behind (`HOOD_BACK`), 34 % of the height
above the hood (`HOOD_CLEAR`), turned 3° down. The numeric keypad moves it (8 / 2 in height, 6 / 4 forward / back, by
0.5 % of the car's height and length while the key is held; 5 resets it), the offset kept in the settings
(`race/hood_up`, `race/hood_fwd`) and the same for every car; 7 keeps the position for this car model, 9 takes it back
(one per model — the mesh, common to its teams, colours and street version: `CarView.model_of`, the entry whose body is
kept by `data/dedup.json`, 46 models —, `hood_models/<model>`; also taken back at the start of each race, without it
the common offset; `tests/hood_slot_test.gd`). The rear view there stays the chase's; the Grand Prix's mirror shows
there as in the inside view.

### Teams

Grand Prix teams, by difficulty: **MMM** Racing Club Micro Mouse Mappy (easy), **PRC** Pac Racing Club
(intermediate), **RTS** Racing Team Solvalou (hard), **DRT** Dig Racing Team (expert). The four have the same models
(mesh, chassis, lights) but each has its own engine/gearbox settings (child 000: torque curves, ratios, top speed,
e.g. PROMESSA 162 / 171 / 180 / 166 km/h) and its livery (child 004). R4.BIN entry = 18 + (team·4 + maker)·20 + car,
team 0 DRT, 1 MMM, 2 PRC, 3 RTS (`0x80012208`).

### Controls

| Action | Keyboard | Pad |
|---|---|---|
| Throttle | Up / W | Classic layout: A (Cross); modern: right trigger (analogue) (OPTIONS > Input, per player; race only) |
| Brake | Down / S | Classic: X (Square); modern: left trigger (analogue) |
| Steer | Left/Right, A/D | d-pad (digital) or left stick (analogue) |
| Gear +/- (manual gearbox) | E / Q | d-pad up / down; classic also R2 / L2, modern also A (Cross) / X (Square) |
| Rear view (while the key is held; not in the game: the current chase view, its lag included, turned half a turn around the car's vertical axis through the body's centre — same distance, height and angles; inside view: the eye turned round) | B | L1, B (Circle) |
| Next music (race and replay; kept on restarts) | M | R1 |
| Chase view → chase 2 → chase 3 → hood → inside (sharp cut, like the rear view) | C | Y (Triangle); Select in the VS BATTLE |
| HUD hidden / shown (addition, one-player races: the gauges, the split gap and the song; the countdown, messages and pause stay; `RaceHud.hidden`, `r4_hud`) | H | Select |
| Hood view (addition): camera higher / lower, forward / back, default (kept in the settings) | keypad 8 / 2, 6 / 4, 5 | — |
| Hood view (addition): keep the position for this car model / take it back | keypad 7 / 9 | — |
| Camera orbit around the car (chase views; free look in hood view when the mirror is not shown; nothing in the inside view) | — | right stick, vertical axis inverted: down → plunging view (back behind the car on release) |
| Restart / pause / debug (F1: debug mode only) | R / Escape / F1 | — / Start / — |
| During the end-of-race replay: straight back to the menu (no pause) | Escape, Enter | Start, A (addition) |
| Back in the menus | Escape; mouse right click (addition: `MenuStick`, `ui_cancel`) | B (Circle) |

The F1 debug panel (`RaceHud.debug`) shows the car's raw fields and, on its last line, the control mode the physics
reads this frame (`RaceHud.control_line`: the pad type of the flags byte, digital 0x20, neGcon 0x40 — the stick with
OPTIONS > Input's neGcon box, or the wheel —, analog 0x80; the stick inside its dead zone reads as digital), its full
lock and the steering, throttle and brake bytes (a throttle held short of 255 with the pedal or trigger pressed down
shows there; a release build gets the panel with `--r4-debug`).

The view button (Y, Select in the VS BATTLE, C) only counts a press after 150 ms released (`scripts/press_guard.gd`, in single
races, VS and Link): a bouncing button changed the view twice.

Drifting, as in the game: in a bend above 131 km/h, **lift off the throttle while steering then accelerate again** (or
a short brake with the throttle released). "GRIP" cars do not drift but are pulled towards the racing line.

### Courses and HUD

Courses, in the game's order (table `s_HELTER_SKELTER_800a19e8`): 1 HELTER SKELTER, 2 OUT OF BLUE, 3 EDGE OF THE
EARTH, 4 BRIGHTEST NITE, 5 WONDERHILL, 6 HEAVEN AND HELL, 7 PHANTOMILE, 8 SHOOTING HOOPS (menu course N = R4.BIN entry
2N − 1). The HUD shows the car at the bottom left on two lines, in Orbitron (`data/fonts/Orbitron.ttf`, OFL): the team
and the maker, then the model and the class ("PRC • Age Solo" / "Prophetie • Stage 1").

**HUD bloom.** Headlights on, what lights up in the gauges (ring, bars and needle, and the dial's figures; in modern
the speed too) gets a soft light blur around it, added over it (`scripts/hud_bloom.gd`, `HudBloom`, addition; its
intensity adjustable in Options > Game, "HUD bloom", 0 to 100 %, 40 by default, `HudBloom.strength`). This blur is
**precomputed**: each light piece (`HudGauges.bloom_sprites`: in classic the dial's texts, its bars and the needle; in
modern the yellow ring, the red ring, the dial's figures and km/h, and each digit 0-9 of the speed) is rendered only
once, all together, in an HDR viewport with the glow, at the window's size in pixels, then kept as an image (redone if
the window's scale changes). It is all baked while the race loads and drawn a few frames at zero strength
(`HudBloom._warm`): at the first light, that baking blocked a frame or two. The texts only keep their blur
(`add_sprite(..., halo_only)`: the same pieces rendered without glow in a second viewport and subtracted from the
first in a third): the baked copy of the glyphs (font rendered at its size then enlarged, on other pixels) fell a
pixel off the HUD's digits and drew a grey fringe on some. Each frame, `HudGauges.draw_bloom` only lays these images,
additively (`HudBloom.put`: moved, turned for the needle; `put_arc`: the ring shown from its start to the revs, its
end faded by the shader). Measured in 1080p on the test machine: the viewport that redid the blur each frame cost
~0.5 ms of GPU, the laid images ~0.1 ms (in the measurement noise). Same light as before: the amount of light of a
precomputed image and that of the original viewport differ by less than 2 %. Options > Video > Rendering, "HUD
bloom": "Low" (baked, by default, above) or "High" (live), the first version (`HudBloom.baked` false, `video/hud_bloom_baked`):
each frame, `HudGauges.draw_bloom_live` redraws the light pieces in an HDR viewport limited to the dial
(`HudGauges.bloom_rect`, its edges faded), blurred then added; one can switch from one to the other mid-race. The
classic HUD's needle is drawn above that light (`HudGauges.draw_top`, a RaceHud layer after `HudBloom`). The
countdown, GO! and FINISH are in Orbitron. Both HUDs' timers have fixed-width digits (`HudGauges.tab_text`: Orbitron's
digits are not all the same width, a running timer no longer moves).

**Three HUDs** (Options > Game > HUD, `RaceHud.style`, saved; `--hud=modern|classic|digital`; the "Basic" HUD, plain
texts and a revs bar, is removed; `HudTemplate`, a new style's skeleton, is not offered): each draws the gauges (speed, gear, revs, laps, timers, place), the rest of the HUD (countdown,
split-time gap, messages, pause, mirror, car) staying common (`scripts/hud_gauges.gd`, `HudGauges`).

- "Modern (PRC)" (`HudModern`, addition) in the game's colours (its "Positive Yellow", the red, the menus' cream, on dark
  glass), its texts in Orbitron: a compact round dial at the bottom right (the revs on a 270° ring, red from 8000,
  graduations, the speed in the centre, the gear in a yellow tab, M in manual), laps and timers top left (in the time
  attack with the sectors: the lap time at each third and the gap to the record lap's, blue if better; the gap also
  stays shown large in the middle when passing, the best lap in yellow), the place top right, and at the bottom left,
  above the car's lines, the course map without a frame (the track yellow, the rivals white, the player red).
- "Classic" (`HudClassic`): the game's (`captures/hud-classic.png`, `captures/hud-classic-race.png`) rebuilt sharp,
  with the Orbitron font (wide and square like the game's HUD digits, white outlined in grey) and shapes in place of
  its images (R4.BIN 0658: the HUD sheet, TIM 4, and the rev counter, TIM 26): top left, in a race, RANK and the place
  | the number of cars; in the time attack SECTOR, the lap time at each third (blue if it beats the record lap; nothing
  more in the middle of the screen: RaceHud's split times are removed); top right RECORD: F (the race record) and each
  lap of the race (the best in yellow), the times in a left-aligned column; at the bottom left, above the car's lines,
  the course map, the player as a red dot, the rivals in white; at the bottom right the rev counter (the speed's
  baseline on the car's second line's, on the left), 40 thin bars from 0 to 10 × 1000 rpm (grey, red from 8; one in
  four, the thousands, longer towards the inside; headlights on, a light fringe around each, `HudClassic._bar_light`)
  with a red needle entering the bars, its figures, x1000rpm near the 10, and below the speed on three digits and
  km/h, the gear small in its box (yellow; M in manual), centred under the "rpm".

- "Modern (DRT)" (`HudDigital`, addition, `scripts/hud_digital.gd`): for now the modern one in the DRT team's colours
  (Dig Racing Team): its cyan (the team's logo, 74 214 231) in place of the yellow, a yellow in place of the red (the
  ring from 8000, the 8 to 10, the player on the map), the same places and light.

In all three, at idle the needle oscillates between 500 and 650 rpm (the engine note's oscillation, `snd_rpm`, brought back
into that range; the revs 0x27c fall to 0 without throttle, `HudGauges.feed`); speed, laps and timers only appear
from the countdown, as in the game, and not during the replay (which shows no title).

Command-line options: see "Command-line arguments" in the [README](../README.md#command-line-arguments). With `--autopilot`, after
the finish line, the player's car drives by itself "cruising" (`PadInput.autopilot(c, true)`, at most 195 km/h, down
to 130 before the bends to come, keeping a trickle of throttle around (throttle cut, the physics' engine braking is
harsh) and a touch of brake only well above — the demonstration pilot flat out hit the walls).

### Debug tools in the race

These keys, as F1 and F3, work in debug mode only (`Settings.debug`; `Race._debug_keys`).

F2 toggles the "materials" view (a plain colour per course material; the name of the material under the mouse at the
top of the screen, read again at most 10 times per second when it moves, "BARRIER" if it is in
`config/barriers.json`; a left click shows it and adds it to `user://materiaux_notes.txt`, a line "course N (NAME) :
material"), F12 saves the image, the same image in materials view and `infos.txt` (course, car, frame, segment,
camera, visible materials) in `user://captures/<date>/`; the full path shows on the screen and in the output. Outside
a race (menus, truck delivery, loading screen), F12 saves the image alone and, in `infos.txt`, the screens shown
(`Main._menu_capture`). `tests/capture_test.gd` checks the capture, the name under the mouse and the click's note.

**Performance overlay** (F11 at any time in debug mode, menus as well as race; `scripts/perf_overlay.gd`, autoload `PerfOverlay`,
addition): the processor and the graphics card, the FPS and the frame time with its curve (0 to 50 ms, marks at 16.7
and 33.3), the worst frame time of the last second (orange beyond a physics tick, 33.3 ms), the CPU render time, the
GPU time and its share of the frame time, draw calls, objects, memory and video memory. "process+draw" and "physics"
are Godot's monitors: the maximum of the last second, the first also counting the drawing and the wait for the GPU
(measured at 44-60 ms under Xvfb for 0.1 to 1 ms of scripts); they are therefore neither added up nor related to the
average frame time (at 467 FPS, a single 28 ms tick showed "1552 %"). In LINK BATTLE, a `LINK` line: the delay, this
machine's frame reserve and the share of ticks spent waiting for the other's controls (the race then freezes on
screen, the frame rate staying high). Then each measured viewport (`RenderingServer.viewport_set_measure_render_time`:
window, lounge, reflections, mirror, halos...) with its GPU / CPU times, from the most to the least costly; then the
machine's Godot processes (this game, the editor, a game started from the editor) with their CPU, GPU and memory, read
every 2 s in a thread: under Linux `/proc` (the GPU through `fdinfo`, `drm-engine-*`, when the driver gives it), under
Windows PowerShell (Process and GPU Engine counters), under macOS `ps` (without GPU). `tests/perf_overlay_test.gd`
opens it, captures it and closes it (`PERF_AT=N` in the environment: at frame N, to measure a race:
`-- --race --autopilot --course=9 --noloading`).

**Cost of a race** (measurements on the test machine, 1080p, at night): the scripts weigh almost nothing (less than
2 ms per frame without display, 30 Hz physics included); the GPU does most of it: the race view, whose MSAA 2x roughly
doubles the cost (Options > Video > Antialiasing), the HUD bloom (~0.1 ms since it is precomputed) and, if enabled,
the body reflections in the race (+3 ms GPU, +1 ms CPU of rendering, and a copy of the screen with its mipmaps for
the screen-space reflection). Without limit (VSync off, "FPS limit" at None), the game runs as fast as it can and
takes the whole GPU. Under Xvfb, the "process" time is dominated by copying the image to the virtual screen
(`xcb_put_image`) and does not reflect a real machine.
