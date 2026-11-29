# Known limitations

Differences from the game, partial ports and the port's own choices. Back to the [README](../README.md).

- Rivals: the choice of the rival cars and of the GP setup is an approximation (the game takes them from the Grand
  Prix's progress).
- Tail-light afterglow (state `0x17` of `FUN_80015f60`): the code is ported but never armed, as in the game: it only
  runs if word `0x1c` of the light block is set, which only `FUN_800443b0` does (screen filter codes 5-7), and that
  function is called nowhere (neither `jal`, nor jump, nor pointer in the EXE or the overlays).
- **Lights and car shadows.** The 2D trails pass in front of the scenery (the game sorts them with the ordering table).
  Car shadow: a semi-transparent darkening (×0.55) pulled 30 cm towards the camera to stay on the road, but never on a
  car: the three styles only draw where the stencil is still 0 (the body writes 1 there, the wheels 2); pulled by 30
  cm, the shadow otherwise went over the lowest bumpers and sills (`tests/shadow_view.gd -- --front`, a low view of
  the front left; a body's transparent texels write nothing: the shadow always shows there); the game draws it first,
  opaque (part 3, POLY_G4 code 0x38, colour (2, 2, 2)) and the ordering table keeps it above the road. Through a body's
  transparent texels (the text "Hipping Mappy" on the rear deck of the MMM TERRAZI DECISION is drawn in colour 0), the
  game therefore shows black, here the darkened road.

  OPTIONS > Video, "Car shadows" (`video/car_shadows`, `CarView.shadow_style`, read when the cars are built, not in the
  game): "Flat" this shadow; "Soft" and "Projected" (by default) drawn from a mask (`_mask_viewport`: a
  `SubViewport` with its own world, transparent background, orthogonal camera, `ps1_car_shadow_mask.gdshader`) laid on
  a quad in the shadow's plane (`ps1_car_shadow_map.gdshader`: bilinear filtering over 3 × 3 samples, hence a soft edge
  whatever the shape), opacity 0.70 by default (the light removed; OPTIONS > Fixes, "Shadow opacity", 0 to 100 %,
  `fixes/shadow_opacity`, shader global `r4_shadow_opacity`, applied live), darker under the four tyres (contact points
  taken from the wheels' boxes), paler when the car leaves the road (the body's height above the shadow's plane, minus
  that with the wheels on the ground: zero at 2.5 m, minimum 0.2).

  "Soft": the game's polygon seen from above, rendered once at 128 × 128 (its real shape, not a convex hull: the
  STARLIGHT's spoilers and wheels), a single mask for all the cars with the same polygon (`_shared_soft`, key: MD5 of
  the shadow's file, the race's `r4_soft_masks` meta; 4 masks for 8 cars in a GP). "Projected" (a mask of each car's
  own, `_build_shadow_map`: it follows its attitude, its wheels and the light, it cannot be shared): the body and the
  three wheel parts as shown (round wheels, the transparent texels of their images excluded, the reflection pass's
  surfaces too), seen along the strongest light of the car lighting (`CarLighting`, smoothed, at most 45° from the
  vertical), rendered each frame the shadow is shown (level of detail 0 or 1); ~36 more draw calls per close car. By
  level of detail, like the rivals' reflections (`CarView.pick_shadows`, every 10 frames, called after the levels of
  detail by `Race._car_lods` and `VsRace`): the projected shadow for the players' cars and the rivals drawn in full
  detail (level 0), the closest to a camera first, at most "Projected shadows (max)" cars in all, players included
  (OPTIONS > Video, slider from 1 to 8, 6 by default: `video/projected_max`, `CarView.projected_count`; the old choice
  by distance, `video/projected_shadows`, forgotten), the shared "Soft" shadow for the others (their projected mask is
  no longer rendered); the projected mask always at its full resolution (no more lowering with the distance: it goes
  to "Soft" with the level of detail).

  Resolution: OPTIONS > Video, "Shadow resolution" (`video/shadow_resolution`, `CarView.shadow_res`, read when the cars
  are built): 128 × 128, 256 × 256 or 512 × 512 (by default), for the "Soft" mask and the player's car's
  projected one; the rivals': "Shadow resolution (rivals)" (`video/shadow_resolution_rivals`,
  `CarView.shadow_res_rivals`, 128 / 256 / 512, 256 by default; `CarView.rival`, set by `Race` / `VsRace` before the
  build); the blur stays at 1.5 texels, so the edge is sharper at high resolution, rank kept within 2 m
  (`SHADOW_KEEP`) so as not to keep switching between two cars. `tests/shadow_lod_test.gd [--count=N]`. All in the
  `shadow` part's own space (interpolated), hence no offset between the physics frame and the display.
  `tests/shadow_view.gd --style=S [--top] [--car=E]`: the car seen from the side or from above, the race frozen, and
  its mask (`shadow_mask_<course>_<style>.png`); `tests/render_cost.gd --shadows=S`.

  Cost of the projected mask reduced (`CarView._mask_copy`, `_mark_mask`): each copied piece (body, three wheels) now
  only has two surfaces, so two draw calls (the 0474's body: 21 surfaces, 36 calls for the whole mask before, 8 after)
  — the triangles that cut nothing (untextured, tread, solid rims, or no transparent texel in their texel rectangle)
  in one surface, the others in one surface per alpha channel (a car's pages are the same image under several
  palettes, and the mask only reads the alpha); the reflection surfaces are no longer copied. This mesh is made once
  per car and per piece (read back from the GPU, ~50 ms; kept for 64 pieces at most). The mask is no longer redrawn
  each frame but at most once per tick, only if the mask's camera or a piece moved (car stopped: never; at a quarter
  of the resolution, beyond 30 m: one tick in two at most); at 60 frames/s and more, at least half as many renders, for
  the same result (images identical to the pixel in `tests/shadow_view.gd`). No shadow atlas in these viewports. The
  "Soft" mask keeps the simple copy (drawn only once). On leaving a race, the projected shadows' viewports are freed
  before the rest (`Race._exit_tree`, `CarView.free_shadow_map`): left to the race's freeing, a race freed a frame
  after its build (the menu's demo left for GRAND PRIX) made the renderer read freed materials ("Parameter "material"
  is null", about one time in ten).
- Rims: the wheels' faces (sections 4-6) have UVs stopping on the image's last texel (144..191 for a 48-texel rim),
  which the PS1 never samples: the image is half a texel off the axis and, turning, makes a wobble visible at high
  resolution. The export keeps them as they are (it stretched them by a texel until 3 November 2026; old files in
  `backups/wheels_stretched_uv_2026-11-03.tar`, outside the project): it is the wheels' texture offset, 0.5 texel,
  that centres them (see [Texture offset](rendering.md#texture-offset)).
- Order of a car around its wheels (`CarView._order_wheels`, addition): from nearest to furthest, reflections, body
  (its transparent texels show what is behind), whole wheel, brake disc, the wheel arch's dark plate (plain black
  `flat_020202` / `flat_0c0c0c` or sprite `clut_371b`). The game's biases only serve its ordering table: turned into
  depths, a plate set on the side went in front of the wheel it was meant to close behind, and the wheel in front of
  the arch's edge. Each wheel therefore takes a single bias, 2 steps behind the body panels around it (or its tyre's if
  further; a wheel without a panel around, its tyre's), the disc 1 step behind it, the plate 12 steps (the wheel's
  whole width). The plates can be slightly tilted (FATALITA, front: 16 units in x), hence `PLATE_FLAT`. It is a bounded
  depth gap, not an absolute priority: a wheel really in front of the body (STARLIGHT) stays in front.
- Completed wheels (`CarView._wheel_part`, addition): the CATARACT's rear wheels only have 240° of tread and rim in the
  data, and the PAC-MAN's also have a missing sector, the rest being hidden by the body in the game; the neighbouring
  piece is copied around the hole (`_close_tyre_gaps`, the rims keeping their plane's mapping). The DESTROYER's wheels
  (all) and the CATARACT's (rear) are open on the inside: they get the inner rims of the same team's STARLIGHT, at the
  tyre's size, with its sprite (`_starlight_inner_rims`, `INNER_RIMS`).
- Rims in front of their tyre: the data's biases often put the inner rim behind the tyre, 4 steps at the STARLIGHT's
  rear (-15 against -19), i.e. 12 cm once the bias is turned into depth: the inside of the tread went in front of the
  rim, as a crescent, as if it were transparent. The whole wheel having a single bias (above), the depth buffer orders
  it alone.
- **Tyres**: the tread is a prism of 7 to 12 faces (plain or textured) and the sides squares carrying the rim's round
  image; at high resolution the prism's corners and flats do not follow the image's circle (STARLIGHT: octagon of 46
  units at the corners, 42.5 at the flats, the image's circle 48). `round_tyres` of `tools/godot_export.py` cuts each
  face of the tread into pieces of 1/32 of a turn set on the image's circle (its opaque disc, measured in the texture:
  it fills the square on every car), keeping material, colour, bias, face winding and UVs (interpolated), radial
  normals; and each side's square (transparent corners) becomes a closed disc at the end of the tread, as a fan on the
  same points of the circle, UVs taken from the square (the image's transparent texels stay open: calipers seen
  between the spokes). Between the tread and the disc, a slight bevel covers the texels at the image's edge, where the
  circle in pixels leaves transparent ones: the disc stays in place, smaller by `TYRE_BEVEL` = 1.5 texels of the
  image, and the tread narrows by 0.6 times that width on each side. The bevel takes the side's material and its UV
  plane (projection on the rim's plane): the image's outer ring, the tyre's sidewall, carries on over it (in the
  tread's material, it stayed untextured); it is drawn solid (`solid`, like the inner rims), the transparent texels at
  the circle's edge in black rather than as holes in the tyre.

  The squares of the brake discs and calipers (sections 7-9, outside the wheel's mesh, they do not turn) are set in a
  side's plane and as large as it: their edge stuck out of the wheel. Those centred on a rim disc are moved in just
  behind the end of the tread and reduced to the disc (`fit_hubs`), also those set a little inside the wheel (attached
  to the tyre's width): they are only seen through the rim's transparent texels. Their corners still stuck out of the
  tyre (a square as wide as the disc: up to 1.33 times the tyre's radius, on every car): each is cut into an inscribed
  disc (`HUB_SEGMENTS` = 24 points, `HUB_CROP` = 96 % of its half-width), the image in place (at most 0.90 times the
  tyre's radius).

  Treads (addition): a worn road tyre texture, 16 texels across like the game's textures, generated by `CarView`
  (`TREAD_TILE`: a tile of 8 × 16 characters, a row per texel from one edge of the tread to the other, repeated around
  — worn shoulders and their notches, two grooves going round, slanted sipes in the centre; `TREAD_INK` its colours,
  contrasts softened by the wear; `TREAD_WEAR` a wear grain of ±6 % per texel; `TREAD_TURN` = 128 columns a turn, 16
  tiles) and laid on each tread (`_tread_uvs`: its UVs recomputed at loading, the width and the angle around the axis;
  a triangle straddling the turn's start kept in one piece; the two rear wheels of one piece separated by the gap of
  their x), in place of the plain grey or the game page's strip. Each wheel is a single piece (`CarView._wheel_part`):
  outer rim, bevels, tread and inner rim; only the brake discs and calipers (`clut_371b`, `BRAKE_DISC`) stay in the
  hubs, fixed — the rest of the hubs (rim copies, black plates, tyre pieces) is removed (`_keep`). Only the outer rim
  (front left +x, front right −x, at the rear the furthest from the middle) keeps its transparent texels, and only if a
  brake disc is on that side: it is seen between the spokes; every other rim is solid (`_split_rims`, surfaces
  `@rim_solid`, uniform `solid` of `ps1_car.gdshaderinc`: the holes in black) — the STARLIGHT, TERRAZI WILDBOARD and
  PAC-MAN therefore have transparency nowhere. On the three-wheelers (TERRAZI WILDBOARD at the rear, PAC-MAN at the
  front), the tread and its bevels, alone in the hub section, are moved into the turning section, except for the
  VULCANO's roof fan. The wheels' and hubs' lighting is computed in their own frame (`CarView.set_lighting`: the light
  directions turned with them): with the body's, the highlight stayed stuck to the rubber and turned with the wheel.
  Re-export of the wheels alone (High and Medium): `tools/godot_export.py <lab> <godot> --wheels`. Each wheel section
  is processed with its hub section: on the three-wheelers, a wheel's tread is in the hub (TERRAZI WILDBOARD rear wheel
  6 / 9, PAC-MAN front wheels 4, 5 / 7, 8), the sides in the turning section. Rendering choice: the game keeps the
  prism and the squares. These wheels and the lighting in their frame are always on, without option;
  `export_fix_variants` still writes the wheels and hubs as they are as `car_X_<part>_orig.bin`, kept but no longer
  read, and the decal square alone as `car_X_decal.bin` (the stickers' slots, `CarView._build_stickers`;
  `tools/godot_export.py <lab> <godot> --fix-variants`).
- Sky: the clouds' subtraction is done in linear space (the PS1 subtracts the displayed 5-bit values).
- Rivals' voices (`RaceAudio.EngineVoices.out_of_reach`, addition): beyond the reach of their 3D players
  (`max_distance`, 120 m, + 10 m; back at + 5 m) for every camera (`Race._cameras`, each player in VS), a rival's 4
  voices are stopped and no longer updated: they were already silent, the sound does not change.
- Volumes: `AudioBuses.TRIM_DB` lowers each bus whatever its slider (Race −12 dB, Music and UI −4 dB).
- Lamp quads (headlight glasses, tail and brake lights; `CarLights._quads`, not in the game) at the body's own depth:
  the step of their ordering-table bias as the body's (`car_ot` of `ps1_light.gdshader`, as `ps1_car`) and only 1 cm in
  front (`LAMP_PULL`), instead of 15 cm over a body pushed back by its biases, which let a headlight glass set back
  behind its cover show through the wing and the bonnet (TROOP, ANTILOPE, 0140). The depth now hides them pixel by
  pixel like the body's panels. The UTOPIA's jet glow keeps the 15 cm.
- Light trails (`CarLights`, differences from the game): put back in 3D in front of their lights (`_near_depth`, their
  nearest point minus `TRAIL_PULL` = 0.5 m; at the depth of the car's centre, the body hid them seen from behind) and
  added with a gamma of 1.4 (uniform `gamma` of `ps1_light.gdshader`: the PS1 adds in display space, Godot in linear,
  which erased them on a light-coloured body). The UTOPIA's sparks are one PS1 pixel wide whatever the resolution
  (`ps1_line_add.gdshader`). Added lights and lines leave the alpha intact (`blend_premul_alpha`, alpha 0) and the car
  preview is composited premultiplied (`CarPicker`): the flame no longer makes a black background on the transparent
  viewport.
- Loading the music (`scripts/song_loader.gd`, `SongLoader`, addition): the 7 MB OGGs are read on a worker thread
  (`ResourceLoader.load_threaded_request`), the current music going on until then; a `load` on the main thread blocked
  the game 25 to 50 ms at each new song (GO, slow motion, R1, menus). A race's music is requested during its loading
  (`Race`, there at GO), the last 4 read stay in memory (`SongLoader.KEEP`); the main menu's player files go through
  `WorkerThreadPool` (`MusicPlayer._read_file`). A player's file in a race (`RaceAudio.play_music`, read on a thread)
  is played as read: its copy (`duplicate`, made for the game's tracks kept by `SongLoader`) copied the whole MP3 on
  the main thread, a 12 to 13 ms frame just after GO (measured: 7.8 ms of copying).
- **Smoothed chase camera roll** (OPTIONS > Game, "Smooth chase camera roll", `fixes/cam_roll_smooth`, ticked by
  default; `R4Camera.smooth_roll`): the camera follows the car's roll (`roll`, averaged over 10 frames) minus its
  suspension's (`vis_1aa`), which goes from 0 to about 1° (11 units) and back in a single 30 Hz frame: at 300 frames
  per second, the camera's interpolation only spreading it over 33 ms, the swing gave a jolt entering and leaving a
  bend. That part is brought to its value by 20 % of the gap per frame (`ROLL_EASE`, about 0.3 s), for the display
  alone (`roll_shown`, `R4Camera.apply_to`): the camera's position and the game's `roll` unchanged; not for the inside
  view, the intro or the TV cameras.
- **Front wheels by the path** (OPTIONS > Game, "Front wheels follow the car's path", `fixes/wheels_follow_path`,
  ticked by default; `CarView.wheels_follow_path`, `_update_steer`): the game turns the front wheels by the command's
  angle (`wheel_steer / 12`, the stick as it is, up to 30°); here by the angle the path the car follows asks for: its
  curvature (the change of the movement direction 0x1d4 since the previous frame over the distance travelled) times the
  wheelbase (the front axle in front of the pivot: byte 2 of the chassis), like a car driving on that line; measured on
  autopilot on HELTER SKELTER: about 2.4° in a hairpin at 73 km/h, 1.5° at 120 km/h. Under 5 km/h the command's angle
  (manoeuvres, grid), up to 20 km/h a mix; brought to its value by half per frame, within the game's stop. In a drift
  (mode 2), the wheels go where the front axle goes (speed, slip between the movement direction and the heading 0x54,
  yaw rate): the counter-steer (a try: 25° opposite to the bend for 26° of slip). Times 10 (`CarView.STEER_GAIN`: the
  real angles are small, invisible as they are). The players' cars only (the rivals like the game).
- **Stutter log** (`scripts/stutter_log.gd`, `StutterLog`, diagnosis, not in the game): in debug mode only
  (`Settings.debug`), during each race (not the main menu's background), a frame whose interval exceeds 8 ms and 2.5
  times the median of the last 120 is noted with its context: moment of the race (frame, state, lap, segment, speed),
  physics steps done, scripts' and drawing time, vibration commands sent to the pad (`PadRumble.sent`), wheel lines
  (`WheelInput.lines`), song started, objects and texture memory added; written at the race's end to
  `user://stutters.txt` with the race's summary (frames, average, 99 % / 99.9 %, worst), the last 10 races kept, the
  most recent first. Measured in the sandbox with the player's settings (Time Attack on autopilot, 1280 × 720, 300
  frames per second): on the 8 courses (60 s) and two whole races (3 laps, finish, replay), no frame beyond 7.3 ms (99.9
  % under 5.1 ms): the player's stutters come from what the sandbox does not have (pad and its vibrations, desktop,
  other programs), to be read in this log.
- Start of a race (measured in the Extra Trial and the Grand Prix, 2400 × 1350, settings at maximum): the first frames
  (GPU pipelines, textures, first reflection cubes and shadow masks: 15 to 65 ms each) are made under the opening
  black: after its first step (camera and cars placed), the race waits at least 6 steps, and as long as a frame exceeds
  25 ms (30 steps at most), before starting its clock and its fade (`Race._warm_hold`, `WARM_MIN`, `WARM_SLOW_MS`,
  `WARM_MAX`; not the menu's background or the replay). The replay's save at the countdown (`RaceReplay.save`) took 10
  ms in the Extra Trial, 27 ms in the Grand Prix: a car's native state copied in one block (`R4CarCore.snapshot` /
  `restore`, generated by `tools/gen_car_core.py`), the properties set at the start not copied (`NATIVE_SKIP`), the
  list of properties kept per class: the countdown's step back to ordinary.
- Sounds: engine, squeals, impacts, landings, announcer and music ported; not yet the kerbs, the effects' left/right
  panning, or the rivals' engine by the game's doppler table (Godot's doppler and attenuation instead). The "auto"
  music chooses an XA track per course (the game lets the player choose); the menu allows taking another.
- Course actors, built at loading (`CourseActors.prepare`, after `build`: each actor drawn once then hidden, the
  flip-books' and lap boards' images included): built at their first appearance, they took up to 41 ms of a frame (the
  helicopter's lit models and their own materials; 8 ms an object of WONDERHILL's dam): a hitch when a plane or a
  helicopter came into play (measured on a WONDERHILL demonstration: longest frame 61.7 ms before, 25 ms after).
- Course actors: HEAVEN AND HELL's secret is armed with F3 instead of the game's key sequence (whose detail is not
  reproduced); the fireworks do not light the scene (`_DAT_800ad720`). Their ambiences are played in mono (the game pans
  behaviour 11's zone by its orientation). The type 2 polygons of the actor objects (`rec_80060bb0`, 145 on the
  courses) are drawn with a texture window: the word at +0x1c of their record is a GP0(E2h) command, sent before the
  polygon (and `0xe2000000` after); their UVs are masked / offset in a cell of the page, like the course's (material
  `<page>_w<window>`, applied by the same shader). Without it, the valves of WONDERHILL's / HEAVEN AND HELL's dam read
  the START / FINISH texts of page 0x1a. Their face winding is type 1's (same vertex order, same NCLIP > 0 test; a try
  that flipped them holed the roof of PHANTOMILE's building). Rendering 3's sprites (`0x8001a524`) have their centre
  multiplied by 4 (the GTE projects it through a 0x4000 rotation on the diagonal): taken as they are, the landing
  strip's lights of EDGE OF THE EARTH / BRIGHTEST NITE (object 2, chaser `tp0016_cl7e03`) were near the course's
  origin, out of sight (checked on the GPU primitive buffer of a DuckStation save state).
- Replay: the type 2 TV camera follows `FUN_8004448c` (placed a quarter of the way between the car and its fixed point,
  turned towards the car; before, it stayed at the fixed point and zoomed, and the trees near that point covered the
  screen), but the value returned by `FUN_80043f20` (its smoothing, `_DAT_800ac840`-`84c`) is not decoded: the
  distance is taken, which only changes the projection, almost always at its minimum 0x118; no result screen or
  "replay / continue" choice: the replay starts by itself, then back to the menu.
- Rendering (audit of the functions called from `FUN_8002e554`, `FUN_8006f00c`, `FUN_80074ad8`, `FUN_800374f8`,
  `FUN_80070a58`): the cars' levels of detail are ported (see [Rendering](rendering.md); the mirror takes the main
  view's); the visibility lists and the mirror's section ceiling (child 009, `FUN_80071704`) are not ported (tried then
  removed, see [Rendering](rendering.md)); no half-resolution textures far away (child 008, `FUN_8007166c`); the
  subdivision of large close polygons (`FUN_8006031c`) is useless on a GPU; the mirror shows every actor (the game only
  keeps those marked for it, rendering / 10 = 1) and has its projection centred; the 2D elements (HUD, `FUN_8002258c`,
  fades `FUN_8001fc20`) are not in this audit.
- GP intro: always the long version (the game goes to an 88-frame tracking shot after a failure); the ambience's sound
  fade is not ported (the opening image fade is: out of black in 30 frames).
- Perspective-correct rendering (the PS1 is affine) and without vertex jitter.
