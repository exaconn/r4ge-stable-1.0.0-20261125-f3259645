# What is ported, and from where

The game's systems carried over from the decompiled code (`../decomp`), with the routines and tables they come from.
Back to the [README](../README.md).

## Course actors

`scripts/course_actors.gd`, export `tools/godot_actors.py` → `course_NNNN_actors.json` and `course_NNNN_model_K.bin`:
the scripted objects of child 007 (planes, fighter, helicopter and its rotor, animated seagulls, START / GOAL banners,
lap boards, blinking track lights, street lamps' halos). Activation `FUN_800720f0` (game mode, lap — the counter
`_DAT_800ac35a` is 0 on the grid and 1 once the line is passed, the records' laps count from 1 —, window of segments
around the camera, triggering when passing), clock and key frames `FUN_800738c4` / `FUN_80072644` (acceleration,
deceleration, linear, smoothed turns, frame-by-frame animations), rendering `FUN_80074ad8`: objects of child 003
(`0x8005fff0`), lit models of bank 002 (lights of preset 0 and EXE colours `0x800a4180` — 8-bit colours like the
presets', shifted << 4 as for the cars: read as 4.12 they were only worth ~0.1 and left the models in the ambient
colour alone, dark and bluish —, linear NCDT / NCDS lighting: `FUN_8005f3f4` called with flag 0, whereas the cars have
the power-4 term that makes their highlights; likewise for the race queens), camera-facing sprites (`0x8001a524`,
`0x8001afb0`), ground quads with chaser-light colours (`0x8001a8d4`, tables `0x8009e448/548/648`), additive halos at
the points of a list (`0x8001ad98`). The objects' vertices in geometry units, the actors' positions in render units.

Actor sounds, in the same `FUN_80074ad8`: the helicopter's rotor (behaviour 1: voice 6, bank 0748 program 5, volume
by distance up to 176 m, pitch raised as the camera gets closer), plane engines (6 / 9: program 6, started on approach
then cut for good far away), the fighter's pass (8: effect 0x26 once, under 134 m), zone ambiences (11 / 12: voices
8 / 9, bank 0746 program 5, full between the x of two key frames and faded over 54 m; 15 cuts); `RaceAudio` plays
them. An actor that reappears or jumps at once (a loop starting again, sliding to the hiding key) is not interpolated
from its old place (`reset_physics_interpolation`): otherwise it crossed the scenery and the camera for a frame.

Intended difference: the fixed scenery (kind 10 without key frames: SHOOTING HOOPS' two towers, a PHANTOMILE building)
stays shown; the game only lights it outside its window of segments (without depth buffer, for the display order),
and the towers appeared at once 22 segments from the line. SHOOTING HOOPS' Galaga screen: the image's background quad
(192 × 128, CLUT 0x16e9) also covers lines 90-119 of the page, where the other sprites' CLUTs and the overlaid words
are; seen through this CLUT, it was noise at the bottom left: these lines are erased from its texture
(`CourseActors.TEX_MASKS`), the remaining ships (lines 120-127) stay.

## Fireworks

Rendering 5, SHOOTING HOOPS, `scripts/fireworks.gd`: in the Grand Prix, from 92 % of the 5th lap (lap filter −3). The
actors' update (`FUN_800738c4`) places each burst at random in the box of its two key frames and draws it a colour
script among 6; bursts 1-4 restart at random, 0 at once. `FUN_80070ec8` / `FUN_8006de30`: 255 sparks per burst (10
created per frame, random direction), explosion 32 frames later, heads slowed by 3/64 per frame, tails leaving 15
frames after, a fall of 12 units per frame, end at 181 frames; each spark is an additive LINE_G2 line from the head
(the script's colour, 15 sparks per colour, each offset by a frame in the 16-colour history) to the tail (black).
Colour scripts in child 010 (`fireworks` of `course_0015_actors.json`). Units: origin in half geometry units, spark at
2 (o + 2p) (camera matrix with its translation halved, `FUN_80070df0`). The detonation (effect 0x27) goes off with a
delay growing with the distance (anim = √d − 70, computed at frame 60). Shader `ps1_line_add`: a quad of constant
screen width, brought back to 1,000 m from the camera along its ray to stay in front of the sky dome.

## Actor effects

`scripts/actor_effects.gd`, field [3] of the records, end of `FUN_80074ad8`: additive gouraud triangles and quads
(`FUN_80071c64` / `FUN_80071e80`) redone each frame while the intensity (anim % 100, +10 up to 50 on the "fade" keys,
then −5) is not zero, plus a rand() % 10 flicker.

- Style 1: the helicopters' searchlight (four planes of light from the lamp to an octagonal spot on the ground, in
  front of the aircraft, which turns; the game computes the spot at the height of the course's line under the
  helicopter, up to 0.4 m under the road where it falls, and, without z-buffer, still draws it over it; here the spot
  on the ground is drawn by the course's shader, `ps1_course.gdshaderinc` `spots_glow`).
- 2 / 5: the fighters' white, red or blue smoke (two crossed ribbons over their last 20 positions, taken every 2 frames
  by `FUN_800738c4`, darker with age).
- 3: the airliners' contrail (a vertical ribbon over 40 positions, every 12 frames, widening; EXE colour
  `0x800a4240`); change (`ActorEffects.trail_improved`): the game's effect improved (`_glow_trail`,
  `shaders/trail_glow.gdshader`): the same additive colours and widths, 5 times brighter (`TRAIL_GAIN`), a single
  ribbon turned towards the camera (in the vertex shader: right in each view of the split screen) instead of fixed
  ribbons (seen side-on, a line), along a smooth curve through the positions (Catmull-Rom, `TRAIL_SUB` pieces per
  segment) starting from the plane as drawn, appearing just behind it and fading out smoothly at the end (two attempts
  at alpha-blended "volumetric" trails were abandoned: rendering judged bad). `tests/contrail_test.gd` makes two images
  of it, as it is and as the game, from a camera placed beside the trail (WONDERHILL, and the fighters with
  `--course=1 --actor=4` / `--course=13 --actor=3`).
- 4: searchlights sweeping SHOOTING HOOPS' sky (an oscillating beam, three shapes by distance).

## Announcer

`scripts/announcer.gd`, banks 0749 in the GP / 0750 otherwise, `FUN_8004e72c`: a queue of words (`FUN_8004f5e0`, 7 at
most; a priority phrase cuts the queue) played word after word on voices 4 / 5 (`FUN_8004f720`: program = word, tone 0
on the left, tone 1 on the right, note 60, volume 0x50). Phrases (EXE table `0x800a052c` / `0x800a0530`,
`data/sound/announcer.json`): "3, 2, 1, GO" at frames 121 / 151 / 181 / 211 and two calls at 271 / 331
(`FUN_80034b50`); when crossing the line (`FUN_8003c740`) best lap (phrase 9) then laps left (6-8, 0xf on the last
lap), finish (0x13, or 0x14 in the GP beyond 3rd place); last lap at the segment of table 6 of the race setup
(`FUN_80039c04`); in the GP, a rival coming back (0xd / 0xe) and the leader within reach (0xb / 0xc), at most every 3 s
(`FUN_80049870`, gaps taken here on the progress). The game tests each rival's gap whatever its sign: those ahead are
marked at once, so an overtake triggers nothing; only a rival passed more than 6000 behind then back within 2000 is
announced. At the race's first frame, the state is taken on the grid without saying anything (otherwise, starting
last, one heard "a rival is coming" at the start). Addition: each kind of call can be turned off in Options > Audio
(`Announcer.KINDS` / `Announcer.off`, saved): countdown and start, laps left and last lap, best lap, split times,
rivals, finish.

## Grand Prix intro

`scripts/race_intro.gd`, export `tools/godot_intro.py` → `data/intro/`: `FUN_80045b84` (first try) plays the team's 16
camera key frames (race setup 0751+, child 003, 0x280 bytes per team: target, angles, distance, projection H, time;
linear interpolation, equal times = cut) through `FUN_800455dc` / `FUN_800454f4`, then the race clock starts again at
frame 90 (countdown). The team's race queen (`FUN_8004dcac`: model 0853 + 2·team, plus 0861 on races 4, 6, 7 and 8) is
set on the grid with her own lighting and a round subtractive shadow (`FUN_800451d4`, `FUN_80044c30`: scale 409/4096,
`FUN_80044eb0`). The time attack keeps the 90-frame tracking shot.

## Time attack, the mode's own settings

The game's mode 0 (`FUN_8003cfbc` and the functions that test `_DAT_800f4ef4`): alone on the grid (slot 0,
`FUN_80038060`), without AI or car-to-car collision, without mirror (`FUN_80070764` not called), laps
`0x8009fadc[course]` (3, 6 on SHOOTING HOOPS); those were already used. Added: the **split times** (`FUN_8003c740`,
shown by `FUN_8003c4b4`): the lap is cut into thirds (`0x8010c270`: length / 3, 2 / 3, 1); at the top, the sector, the
record lap's time at the end of this third and the current lap's time; at each third and on the line, for 60 frames,
these two times and the gap (blue faster, red slower), with the announcer's call 0x15 / 0x16 at two thirds; a lap
beating the record shows "NEW RECORD" in yellow on the line instead of a gap (which was 0'00"000: the reference times
were already the new lap's; `Race.split_record`). And the **records** per course (`Race._load_records` /
`_save_records`, `user://records.cfg` in place of the memory card), in the game's milliseconds (`FUN_8002b9d0`,
without its random 0-31 ms): lap record (the "best lap" call beats it, instead of the race's best lap; also in the
Grand Prix, with its own table), best race time and split times of the record lap (time attack), saved at the finish.
Starting values: EXE `0x8009ebe0` (time attack HELTER SKELTER 1'24"765 …); as in the game, the three starting split
times are worth the whole lap record. The mode's remaining branches (result and record screens, pause, HUD layout)
touch screens this port does not use.

## Special cars

`CarLights`, byte 10 of the chassis; the game only draws them in the time attack, `FUN_80015f60` tests mode 0, here
in every mode, rivals included: PAC-MAN (type 3, `FUN_800155d0`): a yellow halo of 16 camera-facing triangles around
the ball, intensity = tail-light level (+ flicker with headlights on), in place of the lights; UTOPIA (type 2,
`FUN_800153f4`): jet engine, 6 colours (EXE `0x8009e28c`) going towards 6 others (`0x8009e2a4`) with speed, a flame
animated over 4 images (lists 8-11 of child 003, gouraud quads, `FUN_80015108`), a textured glow of the nozzle (list
7, `FUN_80014f2c`) and 16 sparks (`FUN_80014c34`).

The camera-facing halos (headlights, PAC-MAN) are pulled 2 m towards the camera: the game ranks them in front of the
whole car in its ordering table, no piece of the body must cut them.

## Turning parts

`FUN_8002d104`, tables `0x8009f208` / `0x8009f218` / `0x8009f220`: sections 6 / 5 / 4 (rear wheels, front left, front
right) turn with the wheels; sections 9 / 8 / 7 (brake discs and calipers) only follow the chassis and the steering
(`rear_hubs`, `front_left_hub`, `front_right_hub`). Part 6 turns around the car's vertical axis when byte 10 of the
chassis is 1, around the axle otherwise. It is the VULCANO's roof fan, its only part there: here it follows the body
(its attitude on the suspension) rather than the chassis like a wheel, and it sits 5 units under the roof plate whose
black texels make the opening, which the game draws below it thanks to its bias (-20 against -18); it is raised by 3
units, 2 under the plate, which the car's bias step makes it pass in front of (higher, its edge stuck out of the roof
line in a grazing view). The PAC-MAN keeps its original palettes (the game skips the paint for team 2, maker 0, car
19, `FUN_80012e8c`): the pink gradient of its engine and rear suspension is its file's (entries 4-7 of the palette of
line 228).

## Camera segment

`CoursePath.locate`, `FUN_80026954`: searched each frame from the starting segment of its 2048-unit cell (32 × 32 grid
of child 004, `grid32` of `course.json`); the zig-zag search starting from far away stopped on a wrong segment (the
test's 16-bit gaps wrap around), which for example darkened PHANTOMILE's sky at the start (the tunnels' fade) and
activated the wrong actors.

## Car previews' reflections

Menus, `CarPicker`: like the game's garage (overlay 0662 `FUN_80114ccc`: `FUN_80014a84(0x19)`, its own image, VRAM
page 576,256, CLUT 624,383, 0673 TIM 32), the game's pass (`shaders/ps1_car_env_psx.gdshader`) with
`data/menu/garage_env.png` (`export_garage_env` of `tools/godot_export.py`): its ceiling's spots, read by the view
normal; they do not follow the reflection style option and no longer have a cube map to render.

## Body reflections

"RRO" engine `FUN_80014a90` / `FUN_80014464`, `shaders/ps1_car_env.gdshader`: while `FUN_80014a84` holds a page (10:
from the race's loading `FUN_8003cfbc` to the countdown, then in the replay `FUN_8002a390`; −1 in the race), the game
redraws each textured quad of the paint (POLY_GT4, flag +30 & 3) as an additive GT4 textured by a fixed horizon image
(page 0x2a, CLUT 0x1feb) at u, v = 0xc0 + view normal / 64. Former "PSX" option (no longer offered, the code remains):
this pass as it is (`shaders/ps1_car_env_psx.gdshader`, image `course_NNNN_env.png` exported by `export_env` of
`tools/godot_course.py`, lit like the body), without a cube map to render. By default, a modern version, on the same
quads (surfaces `env_<clut>` of the meshes), from the meshes' normals (they come out of the body):

- a race step's faces spread over the frames until the next step (`CarReflections._pending` and `_released`, its
  `_process`, `in_turn` for the rivals' cubes, from
  `Engine.get_physics_interpolation_fraction()`: at 60 frames/s, 2 frames; at 30 or less, all on the same one, as
  before), instead of one frame in N carrying them all;
- a cube map of its own, the only source (the main menu's demonstration takes the set resolution and rate for all its
  cars, whatever "Rival reflections" and its box; the threshold follows the average brightness around the car over 54
  directions, `surroundings`, and no longer 6, which made the sky flicker at the tunnels' exits; `CarReflections`: 6
  views at 90°, from 128 × 128 px to 512 × 512 by Options > Video > "Reflection quality", 128 / 256 (by default) /
  512, `video/reflection_size` → `CarReflections.size`, applied live, from the body's centre, without the
  player's car, rendered each frame while the pass is shown; globals `r4_cube0..5`), read in a single sample,
  parallax-corrected: each face keeps in its alpha the distance of what it shows (`shaders/cube_depth.gdshader`, a
  full-screen quad only the cube's cameras draw — their square 90° projection —, last, subtracted colour zero, alpha
  1 − d / (d + 8 m); faces transparent in the race, opaque in the car preview, whose background is the sky: alpha 1,
  read "far", without correction), and the shader's `parallax` searches in 3 rounds, from the body's point and no
  longer from the cube's centre (`r4_cube_centre`), where the reflected ray meets what the cube shows: in hood view,
  2 m from the centre and 4 m from a tunnel's walls, the cube showed the objects beside their place; no more
  screen-space mirror (SSR): its sharp copy of what is on screen and the cube's never quite fell on each other (two
  reflections of one object), and the pass no longer needs to copy the screen or its depth.

  The rivals (`scripts/rival_cubes.gd`, `RivalCubes`): up to 7 cubes of their own (Options > Video, "Car reflections"
  minus the player's car: 1, no modern reflection on the rivals, up to 8: their own cubes for the 7 cars closest to the
  camera, `RivalCubes.count`), given to the rivals drawn in full detail (level 0) within 75 m of the camera
  (`RivalCubes.OFF_AT`), chosen again every 10 steps, the closest to the first cube, 2 m of gap per rank so it does not
  keep changing; all the rivals' cubes have the same resolution, and the same rate up to 50 m, halved beyond
  (`HALF_AT`; 2 m of margin so as not to keep switching, `DIST_KEEP`): "Reflection quality (rivals)" (64 × 64,
  128 × 128 by default, 256 × 256, 512 × 512; `video/rival_reflection_size` → `RivalCubes.size`,
  `CarReflections.own_size`) and "Reflection rate (rivals)" (15, 30 by default, 60 fps; `video/rival_reflection_rate`
  → `RivalCubes.rate`), in Options > Video; at 60 fps their faces are spread over the frames
  (`CarReflections._step_frame_in_turn`, as many per frame as the rate asks, never a whole cube in one frame: the seven
  cubes redone together made 9 ms frames after the start; measured at the start of a GP in 2400 × 1350, settings at
  maximum: 4.6 → 3.3 ms per frame on average, 95th percentile 8.9 → 5.6 ms); each of these cars is rendered on its
  cube's layer (14, 15, 16, 18, 19, 20, 13; 17 is the rivals' headlights', `Race.REAR_LAYER`), which that cube leaves
  out: no car reflects itself (the player's cube only leaves out its own: the rivals saw themselves in it). These cubes
  (`CarReflections.in_turn`: their faces always in turn), no longer rendered while their car does not move (grid,
  countdown), and a cube given to another car redoes its faces in turn (at once, the 18 faces of three cubes took
  11 ms of CPU); the other rivals read the player's cube with its parallax. In the demonstration (no player car), the
  shared cube is taken from the camera (`Race._cube_centre`) (`blur` = 0 by default: the faces' bilinear filtering
  softens enough; a blur over a cone of 5 directions remains possible, but beyond about a texel, 0.012 rad, a small
  bright object appears 5 times); the whole cube redone each game frame (30 Hz), at 15 Hz, or at 60 / 120 / 240 Hz
  (Options menu, "Reflection rate", 60 by default; from 60: from `_process` on the body's interpolated position, at most once per
  1/rate s, `CarReflections.step_frame` — so no more than the frames shown: 240 asks for 240 frames/s on screen),
  except the bottom face (the road, which only the sills look at) one time in three, and nothing while the centre does
  not move (the menu's preview renders it only once). A 128 px face costs ~0.3-0.5 ms GPU whatever its size (64 px:
  the same), the cost is that of a scene render. Godot's `ReflectionProbe` is no longer used: its radiance went
  through the material's specular, impossible to filter, hence the "white veil" effect;
- like a varnish that only shows the strong lights: each sample is kept by its brightness or saturation (0.30 to
  0.75), and the greys of the road and walls give nothing;
- relative to the surroundings: the cube map's average brightness (the faces' 6 centres, per vertex; day sky ~0.5,
  night ~0) raises that threshold by as much (`adapt`) and divides the pass by 1 + 2 × it (`day_dim`): by day only
  what is brighter than the sky is reflected (the blue sky no longer whitens the sides), at night and in a tunnel
  every light;
- Schlick's Fresnel (F0 = 0.25, at most 0.6 at grazing incidence, intensity 1.6): discreet face-on, stronger on the
  sides.

Only the faces turned towards the camera are drawn (the game tests NCLIP). The game's reflection quad (GT4 0x3e
textured by the horizon image alone) is chained in the body quad's ordering slot, preceded by an E6 command (mask bit)
from the bits `+30 & 3`: at 1 (headlights) it sets the mask and covers the whole quad, transparent texels included,
and the reflection lies on the dark background of the headlight housing (PlayStation capture of the BISONTE); at 3
(wheel arches) it also tests the mask, and everything seen through the transparent texels was drawn masked (the
wheels' STP texels, or everything following a pass left in mask mode): the reflection stops sharply at the cut-out's
edge. The export therefore separates the surfaces `env_<clut>` (1) and `envc_<clut>` (3, cut by the body's texture:
`cut`). In addition, the wheels and hubs (`ps1_car_wheel.gdshader`) write 2 in the stencil, the body and the rest
(`ps1_car.gdshader`, common body `ps1_car.gdshaderinc`) 1, and the pass skips the wheel pixels. The sharp cut in the
middle of the bodies came from the normals: `R4Mesh.load_mesh` read the file's without putting them in the mesh, and
the whole body therefore had a single normal (the pass disappeared where it stopped facing the camera). They are now
loaded, which also fixes the GTE lighting of the cars, race queens and models (`ps1_car.gdshader`, BK + LCM ×
(LLM · n)⁴), until then computed with that single normal.

This lighting, recomputed for each car at each physics step, goes through instance parameters (`CarView.set_lighting`
→ `car_l0-2` / `car_c0-2` of `ps1_car.gdshaderinc` and `ps1_car_env_psx.gdshader`): six calls per piece of the car
instead of five on each of its ~35 materials, and no more materials to update at render time. Measured on the test
machine (8 cars): ~0.16 ms per step instead of ~0.6 ms of calls and 0.2-0.4 ms of rendering; images identical to the
pixel (modern and PSX reflections). The other models (race queens, scenery, truck) keep the material parameters, which
the shader takes when `car_c0.w` is 0.

The cars' placement (`CarView.place`, each step, 8 cars) keeps the PS1's integer computations but written in one
block: `R4.rot_yxz` (yaw × (pitch × roll)), `R4.mul_rx` / `R4.mul_ry` (a matrix × a rotation), `R4.basis_scaled` (PS1
matrix → Godot `Basis` at the parts' scale), same `>> 12` truncations and same floats as the products `R4.mul` /
`basis_from` they replace (checked equal over 100,000 draws). `CarLighting` reads its presets from integer arrays
prepared at loading (and no longer from the JSON's dictionaries), and `light_rows` does its product directly (equal to
the old one at each step, 4 courses). Measured on the test machine: `place` for 8 cars 1.04 ms → 0.55 ms.

The simulation also keeps its exact computations, reading less: `RivalCar._line_dir` (direction of a segment's line or
track, with an atan) is computed once per race for each segment (`RivalAI.line_dirs`), whereas `_curvature` read tens
of them for each rival several times per step; `CoursePath.inside` (the segment search's test) writes `R4.s16` and the
NCLIP test inline; phase 9 (`p9_heights`) reads `path.h` directly instead of calling `path.f`; phase 3 composes its
rotations with `R4.mul_rx` / `R4.mul_rz`; the engine voices (`RaceAudio.EngineVoices`) prepare their curves as
integers when the state changes. Checked by a fingerprint of the whole state of the cars and the AI at each step
(2,400 steps, courses 1, 5, 9 and 13, GP race on autopilot): identical to the one before the changes (and the check
does detect a one-unit difference). A GP race's step on the test machine: ~5.2 ms → ~4.5 ms. The physics step weighs
~5 ms on average, not 8-11: Godot's monitor `TIME_PHYSICS_PROCESS` gives the maximum of the last second, not a step's
duration.

Both HUDs' minimap draws the course's track on its own layer, behind the gauges (`HudGauges.map_path`), redone only if
the frame, the course or the colours change; at each HUD redraw (30 times per second, on the step's frame) only the
cars' dots remain. Modern HUD redraw in the GP: 0.54 ms → 0.40 ms (the track, 300 to 670 points in two smoothed lines,
took 0.2 of it). Likewise, the fixed parts of both HUDs (bars, graduations and figures of the rev counter, the dial's
glass, frames and titles of the timers and the position) are drawn by `draw_static` on a layer behind the gauges,
redone only when its key changes (`refresh_static`: size, headlights for the classic's bars, the timers' layout); the
original drawing order is kept where two elements could touch (the classic's gear frame stays dynamic, under the
speed). Text widths are measured once (`HudGauges.str_w`), and `tab_text` draws its digits with `draw_char` (without
shaping a one-character string). Fixed-step captures (`--fixed-fps 60`, both HUDs, GP at night and time attack, 4
moments) identical to the pixel. HUD redraw: classic 1.15-1.22 ms → 0.36-0.47 ms; modern 0.37-0.42 ms → 0.31-0.43 ms.
Global parameter `r4_env`; reflections in the race too, always.

## Mirror

`FUN_80070a58`, `FUN_80070788`, `FUN_8006e4d0`, `FUN_800709dc`, `FUN_8006f2b0`: in the Grand Prix, in the race, from
frame 0x168. `FUN_800709dc` lays a black 128 × 32 PS1-pixel TILE at the top centre (x 96, going down from y −38 to 16,
one pixel per frame), and view 1 of `FUN_8006f2b0`'s tables draws the world in it 2 pixels inside (x 98–222, 28 lines,
projection H 320), hence the black frame (here 1 PS1 pixel, `RaceHud.MIRROR_EDGE`). In hood view, the same mirror,
taken from the inside view's eye (`R4Camera.in_car`, `Race._mirror_eye`). The view matrix is the race camera's,
V' = RotX(2 × car+0x1ac) · RotY(0x800) · V, with the x row negated: the same eye turned around its own vertical axis,
the suspension pitch counted twice more (the inside view has it once, turned round it would lean the wrong way), and
the image mirrored (here flipped by the HUD: a Godot camera cannot mirror). Here, so that it shows more: projection H
290 (the race view's) and a frame 160 pixels wide instead of 128; only in the inside view, a bit higher on the screen,
and can be turned off in the menu; without the player's car (`FUN_8002e554(1)` only draws the rivals): a `SubViewport`
and a second camera, render layer 2 for the player's car.

## Fog and projection

The GTE computes the attenuation with the current projection H (IR0 = DQB + DQA·H/SZ); the intro's and replay's zoomed
cameras (H up to 1340) therefore push the fog back as much (global parameter `r4_cue_scale` = H / 290). Without it the
cars filmed from afar lost their lighting (highlights) in the distance colour.

## HEAVEN AND HELL's secret

Behaviour 13, Grand Prix: F3 before GO (the game asks for a key sequence during the countdown) lets out actor 9, a
bird of prey, which then speeds along the course in front of the cars (`FUN_800738c4`: three segments of the path,
250 units above the road, speed 0x20 to 0x2c / 128 of a segment per frame by the bends, its keys' animation on top).

## Fades between scenes

`Race._step_fade`: like the game, a full-screen grey rectangle subtracted (tpage 0x45: towards black) or added (0x25:
towards white), level bounded to 0-255 (`FUN_800207d4`). `rec_8011729c`: the race comes out of black in 30 frames
((30 − frame) × 10), the time attack's opening fly-over rises to white at frames 61-89 before the countdown; at the
finish (state 4, counter `_DAT_800ac788`) the last 30 frames before the replay rise to white; the replay
(`FUN_8002a464`) comes out of white in 30 frames; 90 frames before the end of the recording, or on Start, it leaves
for the menu in 45 frames, the last 30 going down to black (`FUN_8002a268`).

## Replay

`scripts/race_replay.gd`: 5 s after the finish, the race plays again once under the TV cameras, as in the game
(`FUN_8002a390` / `FUN_8002a464`): the cars' state saved at the start is restored (`FUN_8002938c`) and the race is
**re-simulated** with the pad bytes recorded at each frame, the physics being integer and deterministic. The save,
taken at the start of the countdown, copies every variable of the player's car, the rivals and the AI (arrays restored
in place; the `Packed*Array`s are copied, Godot 4 sharing them by reference); a check compares the player's position
with the race's at each frame (checked: 5,857 identical frames in the GP on HELTER SKELTER, 5,940 in the time attack on
SHOOTING HOOPS). Cameras (`FUN_8004448c`): the one of the race setup (child 003 +0xc20, 15 to 35 per course) whose
segment is closest to the car (`FUN_80043a3c`); type 1 fixed point turned towards the car, 2 the same with zoom, 3
fixed angles, 4 fixed point aiming between its line of sight and the car (`tracking`/1024), 5 and 6 placed along the
track at a lateral offset and a distance behind the car (`FUN_800440f0`), ramped roll (`FUN_800442cc`), its own
projection H. The player's car's sound goes through 3D players set on its body (engine, squeals, impacts), heard from
the TV camera like the rivals'. At each camera change (TV, intro key), the light trails' histories start again from
zero (`FUN_800172d4`, `CarLights.cut`): without it a trail linked the headlights' screen positions in the two shots;
and the whole scene (camera, cars, camera-facing halos) is shown without interpolation on the cut's frame, so that
nothing slides from one shot to the other. The player's car's sound carries further (`unit_size` 15 instead of 6):
the TV cameras are tens of metres away. R restarts the race.

## Pause

Overlay 0659 `FUN_80114a38`, `FUN_80034f14`, `rec_80034d64`, `FUN_80034e08`; the box is the scene
`scenes/pause_box.tscn`, `PauseBox`: chevrons `%Box` drawn at its size, `%Title`, `%Item0-3`, cursor `%Cursor`. Start
(Escape) toggles `_DAT_800f4e18`. The race, its clock and the sounds stop (`FUN_8004fd0c` / `FUN_8004fd58`), and a
96 × 48 PS1-pixel frame (112, 86) on a background of semi-transparent red and white chevrons (3 × 3 cells of 32 × 16,
each two half-transparent triangles, red 0xff 0x20 0x20 and white, the diagonal reversed on the middle row,
`0x8009f8f8`) and a grey 0x40 rule (texts outlined in black to stay readable) shows the title and the choices at x
0x90, one every 10 lines from y 0x6a, with the 8 × 8 cursor at x 0x88. Up / down moves the cursor (`_DAT_800f318c`,
reset to 0 at each pause); Start (or Enter / A) closes the pause and makes the choice: CONTINUE, RETRY (the race from
the start), OPTIONS (addition: the menu's OPTIONS panel over the pause, which comes back when it closes; HUD FPS,
mirror, reflections, resolution, MSAA apply at once, the view and the music at the next race; the frame grows by 10
lines), EXIT (back to the menu). The game's labels are images from its HUD texture; they are written as text here.

## Sky by the camera's segment

`FUN_80017cb8`, EXE tables `0x8009e3b0` / `0x8009e400`, `course.json` `sky`: on OUT OF BLUE, EDGE OF THE EARTH and
BRIGHTEST NITE, only the sky's first 2 objects (the dome) are drawn over part of the lap, the horizon's panorama (the
city) only appearing between certain segments; on HELTER SKELTER, OUT OF BLUE and PHANTOMILE, the sky's colours go to
black in the tunnels (IR0 interpolated between the keys, DPCS towards a zero far colour; global parameter
`r4_sky_fade`).

## Physics and native module

The player car's state block `0x800ac0b0` (800 bytes) → `scripts/car_physics.gd`, each field named with its offset.
`step()` reproduces the order of a frame of `FUN_800382ac` + phase table `0x8009f97c`.

**Native module** (GDExtension `r4native`, `native/src` at the lab's root, like the paths below, built by `tools/build_native.sh release [linux|windows]`
against a pinned godot-cpp; Windows cross-compiled with MinGW-w64, `native/mingw-w64.cmake`): the physics and AI below
are in C++, line for line from the GDScript they replace, with its integer semantics (wrapping int64, `-fwrapv`,
C++20; the values of `PackedInt32Array` / `Vector3i` in 32 bits, type `r4::i32`). `CarPhysics` inherits from
`R4CarCore` (`r4_car_core.cpp`, `r4_rival.cpp`: every field of the car and the rival, listed in
`native/car_fields.txt` and generated by `tools/gen_car_core.py`, and every phase), `RivalAI` from `R4AiCore`
(`r4_ai_core.cpp`: the rubber band, the overtaking, `step_cars`), `CoursePath.native()` gives the path (`R4Path`).
Loading the cars, the vibration and the force feedback stay in GDScript (`_rumble`, `_force`, called by the physics).
The game needs the module (`bin/libr4native.linux.release.x86_64.so`,
`bin/libr4native.windows.release.x86_64.dll`, declared in `r4native.gdextension`, exported by Godot with the
game). Validation: `tests/physics_golden.gd`, the full state of every car at each step over three races (two Grand
Prix demonstrations, a VS BATTLE on autopilot) against the reference recorded with the GDScript: identical. A cell of
a native array cannot be written from GDScript (`gear_accel[k] = v` changes a copy): build the array then assign it
whole.

| PS1 routine | Role | GDScript |
|---|---|---|
| `FUN_8002293c`, `FUN_80037b3c` | gearbox init (ratios, top speed), chassis, grid placement | `_init_drivetrain`, `_init_chassis` |
| `FUN_8002961c` | pad → 4 bytes (progressive digital brake, analogue stick) | `pad_input.gd` |
| `FUN_800267bc` | automatic/manual gearbox | `gearbox` |
| `FUN_80022d0c` | steering (ramp 0x500/frame, stop = engine[4]), target heading `0x290`, post-finish pilot | `steer_input` |
| `FUN_80023638` | engine: torque /500 rpm, engine braking, steering gain `0x22a`, drag 6 %/frame | `engine` |
| `FUN_80024c94`, `FUN_800247b8` | grip, slip, drift trigger (energy `0x24c`) | `grip`, `steer_follow` |
| `FUN_800252a8` | drift (yaw rate `0x254`, counter-steer, exit) | `drift` |
| `FUN_80025910`, `FUN_80022c90` | wheelspin at the start if over-revving at GO | `start_spin`, `start_launch` |
| `FUN_8002cab4`, `FUN_8002c7a4` | suspension (accelerations `0x1dc/0x1de`), shakes | `p1_suspension`, `p8_shake` |
| `rec_8002c5b4`, `FUN_8002c3b0`, `FUN_8002c650`, middle of `FUN_800382ac` | wall bounce, loss of speed/revs, throttle cut | `p2_bounce`, `_bounce`, `_wall_response` |
| `FUN_8002446c` (player branch) | position integration, speed-dependent pivot | `p3_integrate` |
| `FUN_80026448`, `FUN_80026178`, `FUN_80027954`, `FUN_80026a30` | path segment tracking (zig-zag NCLIP test) | `p4_track`, `CoursePath.find_segment` |
| `FUN_80022844`, `FUN_80026f18` | the car's corners, position in the segment, walls | `p5_corners`, `p6_walls` |
| `FUN_80027c10` | height under each wheel (camber, kerbs, verges) | `p9_heights` |
| `FUN_80028aec`, `FUN_8002d03c` | jumps, attitude (10-frame moving average), setting the body | `p10_attitude`, `_jump_check` |
| `FUN_800340ec` | chase camera (yaw /6, pitch /8, offset (0,-250,720)) and inside view | `r4_camera.gd` `follow` |
| `FUN_80033974` | intro tracking shot (90 frames, from front to back) | `intro` |
| `FUN_8006e4d0`, `FUN_800914b0(290)` | view matrix Rz·Rx·Ry, projection H=290 on 320×240 (vertical FOV 45°) | `view_matrix`, `FOV_DEG` |
| `FUN_8002d104` | the car's display list (body, shadow, rear wheels, steered front wheels `0x178/12`, rotation `0x17c`) | `race.gd` `_update_visuals` |
| `FUN_800138fc`, `0x800553a8`, `0x8005fc44`/`0x8005fdc8` | car lighting per segment: pair of the course's presets (race setup, table 3), weight A→B by the lane and the position in the segment (child 006, EXE table `0x8009e208`), then per vertex BK + LCM·(LLM·n)⁴ | `car_lighting.gd`, `shaders/ps1_car.gdshader` |
| `FUN_80015f60`, `FUN_80015774`, `FUN_80015910`, `FUN_80015cf8` | the car's lights (child 003): headlight halos and glasses (flag bit 0 of the presets, car turned towards the camera), tail / brake lights (rising when braking, by day too), light trails over the last 4 frames in screen space (for the tail lights, adjustable in Options > Game > Tail lights, addition: length from 3 to 6 frames, 4 by default (the game's), `CarLights.tail_len`, and red intensity from 0 to 100 % (100 by default), `CarLights.tail_gain`) | `car_lights.gd`, `shaders/ps1_light.gdshader` |
| `FUN_8004a488` (including the throttle blip on the grid before the start: `RivalCar.grid_rev`), `FUN_80049f80`, `FUN_80049d78`/`FUN_80049870`/`FUN_80049540` (rubber band), `FUN_8004669c`, `FUN_800470c8` (overtaking, blocking), `FUN_80046cb4`/`FUN_80046e2c`, `FUN_80047d60`/`FUN_80047540` (aim point), `FUN_800489dc` (steering, acceleration), `FUN_800482cc`/`FUN_800490c8` (slide), `FUN_80048d84` (speed, gears), `FUN_8004a78c`, `FUN_80046260` | Grand Prix AI rivals | `rival_car.gd`, `rival_ai.gd` |
| `FUN_8004baf8`, `FUN_8004bbc0`, tables `0x800a0158` / `0x800a0138`; calls in `FUN_8002c650`, `FUN_8002c7a4`, `FUN_80025910` | pad vibration (DualShock): pattern A held (kerbs) and one-off pattern B (wall / car impacts by their force, landings, wheelspin at the start), step by step in (small motor on / off, big motor 0-255); the Jog Con's force feedback (`FUN_8004bdec`) is not used. "Vibration" box in Options > Game (not in the game in this form) | `PadRumble` (`scripts/pad_rumble.gd`), `CarPhysics.shake` / `p8_shake` / `start_spin` |
| end of `FUN_80022d0c`, `FUN_8004bdec`, `FUN_8004bf74`; `FUN_8002961c` (type 0x40) | Jog Con: motor force (direction, 0-15) for the player's car, reading the dial as steering | `WheelInput.game_force`, `WheelInput.bytes`, `bin/r4_ffb` |
| `FUN_80038b74`, `FUN_80038a70`, `FUN_800389d4`, `FUN_8002c598` | phase 7: car-to-car collision (9 contact points against the other's quad, push by the depth under the edge hit — front edge `cz[0]`, rear `cz[2]` —, speed exchange; the line towards the other car in the 2nd pass as the game computes it, `0x80038f4c`) | `CarPhysics.collide` |
| `FUN_800382ac` (GP modes) | order of a frame: the player's driving, AI, phases 0-6 of every car, walls, phases 7-10, recovery after impact | `RivalAI.step_cars` |
| `FUN_8004e6c8` | a car's engine bank: the maker, + 4 for an extra (car 0x13); car 0x27 (decal set, slot 19): bank 0 (presets), 8 for the PAC-MAN. Difference: the PRC / RTS street extras (537-657, which the game never offers) take their model's bank, like the team extras | `RaceAudio.engine_bank` |
| `FUN_800504c4`, `FUN_80050a4c`, `FUN_80050ed4`, end of `FUN_80023638` | engine sound: 4 voices per state (throttle / lift-off), pitch and volume following two 9-point curves of the revs; note = 60 − pbmin + curve × (pbmin + pbmax) / 128; sound revs smoothed by the acceleration | `race_audio.gd` (`EngineVoices`), `CarPhysics.snd_rpm` |
| `FUN_800486e8` | the rivals' sound revs (rising in each gear, a blip at the changes) | `RivalCar.engine_note` |
| `FUN_8005119c`/`FUN_80051410`, `FUN_8004f520`/`FUN_8004f20c` | squeal (bank 0748 prog 0, pitch 0x1418 with grip, 0x1800-0x1e00 in a drift, 0x1a80 in wheelspin); wall / car impacts (0x21), landings (0x28) | `race_audio.gd`, `CarPhysics.sfx` |
| `FUN_8004f110`/`FUN_8004f168`, `FUN_800399d8`, `0x800551fc` table 2 | SPU reverb: type 2 (studio A, small room) in the race, depth 0-127 by the zone of the player's segment (`reverb_depth` of 0751-0758, nothing outside a zone), in the time attack, GP and Extra Trial; only the tones with the reverb bit (VAB mode 4: engines, most effects; not the announcer) go through it | `AudioBuses.RACE_REVERB` (AudioEffectReverb), `RaceAudio.voice_bus`, `bank.json` `reverb` |
| `FUN_80039a04`/`FUN_800515cc`/`FUN_80051680`, table 4 | side echo: along the walls marked by `side_echo` (bit 0 left, bit 1 right, 0 both), a loop of bank 0748 prog 7 (note 60) on two left / right voices, beyond ±0x100 of the lateral position, × speed / 0x1df1 (0x3f at most), shared between the sides by the cosine of the car / road angle; played at 0.4 of the game's level (choice: too much hiss otherwise); each bus is created after the one it mixes into (`AudioBuses.bus`: the audio server only mixes a bus into a bus placed before it; `RaceLeft`, created before `RaceReverb`, went straight into Master, at full volume whatever the Race volume and without limiter: the hiss of the left walls) | `RaceAudio._update_echo`, buses `RaceLeft` / `RaceRight` |
| `rec_8011729c` (overlay 0660) | the time attack's sequence: intro → countdown → GO frame 210 | `race.gd` |

Utilities (`scripts/r4.gd`): `rsin/rcos` (quarter-wave table `0x800a6a78`), atan2 (`FUN_8006e68c`, table
`0x800a249c`), angle difference (`FUN_80025f78`), matrices `RotY/RotX/RotZ` and `MulMatrix` like the GTE (>> 12,
16-bit saturation).

## Units and axes

- Angles on 12 bits (4096 = 360°), trigonometry at 4096 = 1.
- Speed `0x1d8`: km/h = speed × 0xA0 / 0x490 (the speedometer's formula). Position `0x00` = path << 8, advance per
  frame = speed·sin/65536; render space `0x10` = 4 × path units.
- 1 geometry unit = 0.02 m (the jumps' gravity, 0x800/900 per frame² at 30 Hz, then gives 10.2 m/s²).
- PS1 (x right, y down, z forward) → Godot through P = diag(1,-1,-1); a PS1 rotation M becomes P·M·P.
