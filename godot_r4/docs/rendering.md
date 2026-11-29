# Rendering notes

Recent rendering and performance work, most of it not in the game. Back to the [README](../README.md).

## Shaders precompiled at startup

`scripts/shader_warmup.gd`, autoload `ShaderWarmup`: during the title screen, each of the 3D shaders of `shaders/` is
drawn once in a small invisible viewport (same MSAA as the game), then the viewport goes away. The driver then compiles
them, and Godot keeps the result in its cache (`user://shader_cache`). Measured here (Vulkan, empty cache): the first
race loads in 1.09 s instead of 1.52 s (1.00 s with the full cache). The warm-up costs ~0.5 s at the first launch and
~0.2 s afterwards. In a race, even with an empty cache, no stutter measured: since Godot 4.4, the "ubershaders" cover
the pipelines' compilation.

## The game's visibility lists: removed

5 November 2026. The game only draws the sections of a list chosen by the block (segment / 5) of the followed car (or
of the TV camera's place) and the camera's heading in eighths of a turn (`FUN_8006eb58`, `FUN_8006f584`:
((yaw & 0xfff) + 0x100) >> 9 & 7), the mirror the list of its own heading cut to its first n sections (child 009,
`FUN_80071704`). They were ported as an option ("Scenery sections drawn") with a scenery cut by section; only "All"
(everything drawn) gave a correct rendering (hills and distant buildings missing until approached), the option and its
code are removed: the scenery is again cut into cells everywhere, as in the VS BATTLE. The export keeps the lists in
`course.json` (`visibility`, `mirror_cap`, `runs`, the sprites' `s`: nothing is deleted); the old code and
`tests/vis_compare.gd` are in git's history (before the 2026-11-05 measures: there are no backup folders).

## Scenery cut into cells and draw distance

`Race._cells`, `CELL_M`, `_set_draw_distance`, `apply_draw_distance`: after the materials' merging, the scenery's
triangles are redistributed into 256 m cells on the ground (each triangle in the cell of its middle, one surface per
merged material), the sprites likewise (a sprite's vertices are all at its origin); Godot culls each cell out of view.
64 m and 128 m cells gave more draw calls than the export's pieces (up to 6 surfaces per cell), 256 m a few fewer
(`--cell=M`, debugging). OPTIONS > Fixes, "Scenery draw distance" (slider 500 to 1000 m in steps of 25,
`fixes/draw_distance_m`, 750 m by default; `Race.draw_scale` = metres / 287): the cells beyond (the game draws no
polygon beyond a depth of 448 << 5 = 14336 units of its ordering table, 287 m) are not drawn (Godot's visibility
range, per camera: mirror and reflections included), the cell's half-size added; the old choice Low / Medium / High /
No limit is converted on loading (575 / 850 / 1000 / 1000 m). "Fog distance" (slider from 100 to 1000 m,
`fixes/fog_distance_m`, 1000 m by default; the game's is 500 m): the distance where the fog (the far colour) is full, its start
pushed back as much (`r4_fog_scale` = metres / 500 in `depth_cue`: 100 m without fog and 500 m full at 500 m, 200 m
and 1000 m at 1000 m, 20 m and 100 m at 100 m); its first step, "Off" (75, `Settings.fog_distance_m` 0,
`r4_fog_scale` 0), removes the fog (no depth cueing). The F10 menu sticks to the right edge of the screen shown (the
PERFORMANCE boxes wrap: their uncut text widened the page and the menu overflowed).

**PERFORMANCE** (addition, ticked by default): "Lighter rival lights" (`fixes/lighter_rival_lights`,
`Race.lighter_rival_lights`): a rival outside the race camera's field (the middle of its body more than 4 m from the
view cone, `Race._in_view`) has neither its headlight halos placed nor its trails projected and rebuilt
(`CarLights.update` `offscreen`: drawn for this camera alone; their history starts again when it comes back); the
lights' levels and the lights of the mirror and the reflections as always; measured in a Grand Prix demonstration at
WONDERHILL: median physics step 4.24 → 3.8 ms. The former "One frame in flight" (OPTIONS > Video, taken out: the
render's frame queue, `rendering/rendering_device/vsync/frame_queue_size`, at 1 in `override.cfg`) is undone at the
start (`Settings.load_file`: the key taken out of `override.cfg`, the file deleted if nothing remains; the engine's 2
from the next launch; `video/frame_queue_1` erased).

**Vertical sync** (OPTIONS > Video, `video/vsync`, `Main.VSYNC_MODES`; the old ticked box is worth On): Off (recommended, by default), On
(classic, FIFO: a late frame waits for the next refresh; on a 240 Hz screen the game oscillated around 220 frames per
second, whereas it holds 300 without sync: at 240 Hz, in the tests' sandbox, about 1 frame in 12 arrives more than 1.5
refreshes after the previous one, the frame of a 30 Hz step being heavier) and Adaptive (On, turned off for a late
frame: a tear then). Mailbox is no longer offered: often not available (NVIDIA under Wayland / XWayland: Vulkan falls
back to On); a saved one is read as Off.

Cost of a frame (measured without frame limit, Grand Prix demonstration at WONDERHILL, editor executable): a frame
without physics step 1.0 ms (1.45 before: the light trails, `CarLights.TrailMesh`, are no longer put back in 3D each
frame from the interpolated camera but built once per step in the race camera's frame, `trails_in_view_space`,
`ps1_light.gdshader` `view_space`, on `Race.TRAIL_LAYER` which neither the mirror nor the reflections see; identical
image; the VS BATTLE and the menus' previews as before), a frame with a physics step (30 per second) about 5 ms: it is
this one that prevents a steady 240 frames per second (4.17 ms). In the step: the AI and physics of the 8 cars ~1.1 ms,
the rivals' lights (their trails), placing their parts ~0.5 ms; the trails' depths (the camera's inverse once per call,
`_near_depth`), the lights' levels (`_set_level`: only if they change) and the parts' lighting colours
(`CarView.set_lighting`: only if they change) lightened. Then (frame with a step 4.89 → 4.71 ms, identical images): a
car beyond level of detail 0 no longer has its wheels and hubs placed and lit at each step (`CarView._place_wheels`,
`_partial`: hidden at these levels; back at level 0, `set_lod` places and lights them at once, their interpolation
reset); the trails in camera frame compute their screen rays through the projection, its constants once per build,
instead of a `project_local_ray_normal` call per vertex.

**F10 in a race** (addition): the Fixes page alone, floating top right over the race, which goes on
(`OptionsMenu.open_overlay`, `OVERLAY_RECT` above the rev counter, half-transparent background; neither the tabs'
column, nor title, nor darkened screen; the page does not take the focus: the pad and the keyboard keep driving, the
mouse adjusts); F10 or Escape close it, as do the race's end or opening the options from the pause.

The scenery's draw calls alone, at the same frame on WONDERHILL (`tests/render_cost.gd --draw=N`): 55 with the export's
pieces, 53 in cells without limit, 41 at ×2, 17 at ×1; identical image at ×2 on WONDERHILL.

## VS BATTLE split screen

Measured with the "WONDERHILL, 4 players split screen (AI)" benchmark scene (`tests/benchmark_test.gd --scene=2
--refl`, the game's default settings, 1920 × 1080, no frame limit): 132.6 → 301 frames per second on average, 1 % low
61.1 → 93.5, median frame 6.10 → 2.67 ms.

- **The window's own viewport draws no 3D** (`VsRace._build_split`, `disable_3d`, back on in `_exit_tree`): the four
  views are SubViewports; the window's viewport, without a camera of its own, still drew the world under them
  (1.1 ms of GPU a frame). A black backdrop fills the 2-pixel gaps between the views (its grey clear colour showed).
- **Light trails built once a tick in each view's camera space** (`CarLights.trails_in_view_space(-1)`, as the
  single race's on `Race.TRAIL_LAYER`): each car has a set of lights per view (`CarView.split_lights`), 32 sets with 4
  players, and every set's trails were put back in 3D from its interpolated camera on every rendered frame (~2.9 ms a
  frame). Between two ticks the trails follow their car (`CarLights.TrailMesh._follow`: the node set on the tick's
  camera, carried by the car's interpolated move and turn since (moved only, they jumped at each tick in the bends); left in the view's space, they kept their place on the screen
  for a whole tick, off the car and the scenery at high frame rates; the single race's too). The sets keep their
  view's layer (`VsRace.LIGHT_LAYERS`, no layer is free); `ps1_light.gdshader` leaves the
  view-space trails out of the square 90° cameras of the reflection cubes that see that layer too.
- **Trails as the mesh's own arrays** (`CarLights.TrailMesh`: `sv` screen point and depth, `vc` colours, the indices
  cached): `_ribbons` writes them once, the shader puts each point back on its view ray (`view_space`, the
  `screen_size` instance uniform; `abs` of the projection's terms, which can carry a vertical flip); built through an
  ImmediateMesh a vertex at a time, a set took ~0.08 ms, now ~0.02.
- **Lighter rival lights in each view** (`VsRace._off`, each camera's frustum once a tick): a car out of a view's field
  has its lights for that view not worked out (`CarLights.update` `offscreen`), as in the single race.

- **Headlights and tail lights on the course in the VS BATTLE** (`Race._update_lamps`, now also from
  `VsRace._process`, which replaced `Race._process` without calling it: the split screen had no beam nor glow): every
  player's car first (`_lamp_players`), then the cars whose beams the cameras see best, each by its best camera
  (`_cameras`); the beams light the world, one set for every view.

What is left: the physics tick (30 a second) still costs ~4 ms of CPU, ~2.5 of it the 32 light sets.

## Scenery materials merged

`Race.add_chunks` / `_course_pages` / `_merged_chunk` / `_paged_material`: a course's texture pages
(`course_NNNN_tex`, 256 × 256) are gathered in a layered texture (`Texture2DArray`); each piece of the scenery only
keeps one surface per shader group (normal, crossed wall `_occ`, hillside `_hid`, each barrier or not) instead of one
per material (about 30), and each vertex carries in `CUSTOM2` its page's layer, its texture window and the debug view's
(F2) identifier (`ps1_course.gdshaderinc`, `paged`). The scenery's sprites are merged likewise (the additive halos
apart). Image identical to the pixel (WONDERHILL; SHOOTING HOOPS: only the HUD differs); the scenery's draw calls on
WONDERHILL from 344 to 55 at the same frame (`tests/render_cost.gd`); surfaces of the whole course: HELTER SKELTER
746 → 78, WONDERHILL 726 → 99, HEAVEN AND HELL 682 → 97, SHOOTING HOOPS 487 → 53. `--unmerged` (debugging) takes back
one material per surface to compare.

## Cars' levels of detail

`FUN_8002dc00`, thresholds `0x8009f228`; `CarView.build_lods` / `lod_for` / `set_lod`, `Race._car_lods`: the distance
is |x| + |z| of the car's reference point in the camera's frame (geometry units, 2 cm). Level 0: every part; 1: the
simplified body (section 1 of the mesh, its wheels inside, fixed: `car_X_lod1.bin`, placed like the body) and the
shadow; 2: a few blocks (section 2, `_lod2.bin`, on the chassis at the reference point), without shadow; 3: the lights
alone. Thresholds: in a race, the rivals at 672 / 3200 / 8704 (13 m / 64 m / 174 m), the player's car always whole; in
the replay and the demo, every car at 4096 / 8192 / 8704; in VS BATTLE, the rivals at 320 / 3200 / 8704 from the
nearest camera.

Differences: OPTIONS > Video, "Car detail distance" (`video/car_lod`, `CarView.set_lod_setting`, `LOD_PRESETS`) puts the
race's three levels at Low 75 / 150 / 300 m, Normal 100 / 200 / 400 m (by default) or High 125 / 250 / 500 m (key `150`
kept for High) (the game: 13 / 64 / 174 m, made for 320 × 240; the replay and the VS BATTLE by the same multiples of
their thresholds); the old values ("Always full detail", ×1 to ×8) brought back to Normal; during the race queens'
intro, every car in full detail (its far and zoomed cameras reduced the Extra Trial's rival to its lights); a level is
kept up to 4 % beyond its threshold (`LOD_HOLD`, no flicker); a car behind the camera is not reduced to its lights
(Godot's culling already discards it). Export: `tools/godot_export.py --lods` (`LOD_PARTS`). Measurement
(`tests/render_cost.gd`, WONDERHILL GP, same frame): 756 draw calls without LOD, 606 at ×4, 502 at ×1;
`tests/lod_view.gd` shows a rival close up at each level.

Mirror: the same levels as the main view (its eye is at the same place, a car behind at the same distance): whole close
up. Difference: the game never draws a whole car there (`FUN_8002e554(1)`: `FUN_8002dc00` mode 1, thresholds -1 / 2560
/ 4096). `tests/mirror_lod_view.gd`: GP in the inside view on autopilot, the mirror's levels and images.

## Car textures shift, bodies and lights, per model

Not in the game: each car model (the mesh, `CarView.model_of`, 46 models) has its own offsets, [body across, top to
bottom, lights across, top to bottom] in % of a texel, found by eye model by model: `CarView.TEX_SHIFTS` (0348 is the
painted or street CAVALIERE, `paint_entry` of 0028: a face with UVs offset by a texel, so a model of its own; a model
missing: `TEX_SHIFT_DEFAULT`, 100 / 50 / 100 / 50, the shaders' default). Applied by the instance uniform `tex_shift`
(`ps1_car`, `ps1_car_env`, `ps1_car_env_psx`: `car_texel_m`; `ps1_light`; `CarView.apply_tex_model`,
`CarLights.set_tex_shift`). Adjustable only in the DEBUG menu's thumbnail in full screen (`CarPicker._uv_panel`, bottom
left, outside `bare` mode), looking at the car close up: its four values, reference or set there; moving a slider keeps
them for this model (`tex_models/<model>`, erased if it comes back to the reference values), "Reference values" forgets
them. The "Car textures shift" and "Car lights textures shift" boxes of the TEXTURES section turn them off (unticked:
no offset).

## Texture fixes, one box each

OPTIONS > Fixes, TEXTURES section, on by default, shortcuts Ctrl+4 to Ctrl+7; `RenderFixes` tex_course / tex_body /
tex_lights / tex_rect, globals `r4_tex_course`, `r4_tex_body`, `r4_tex_lights`, `r4_tex_rect` of
`game_texel.gdshaderinc`. Unticked, the fix disappears and the texture is read like the game, `floor(uv × 256)`:

- "Course textures shift": scenery, sky, sprites (1 / 1 by default, the sliders below) and Godot materials of the trophies, the
  truck and the rules' scene (`R4Mesh.shift_uv`, materials created afterwards);
- "Car textures shift": bodies and the mask of their projected shadows (the sliders above);
- "Car lights textures shift": the cars' lights (`ps1_light`);
- "Each polygon on its own texels": the texel rectangle per triangle (`uv_rect`), which keeps the MSAA edges on the
  polygon's texels.

The rims' offset (`TEX_UV_WHEEL` 0.5 / 0.5) always stays on. Two sliders (-50 % to 150 % of a texel, across and top to
bottom) set the scenery (`fixes/course_uv_x` / `_y`, 100 / 100 % by default, global `r4_tex_uv_course`, `R4Mesh.shift`;
`Settings.tex_uv` / `apply_tex_uv`); bodies and lights: per model (above).

## Course textures shift per material

Not in the game: a course material (its texture and window, `tpXXXX_clXXXX[_wXXXXX]`, the F2 view's name without
its `_occ` / `_hid` / `_bar` variants) can have its own shift instead of the course's sliders. **F9 in a race**
(debug mode, `TexShiftPanel`): the race paused, a panel top left; a click on the course picks the material under the
mouse (a frame drawn in the F2 view, `Race.matid_at`); two sliders (across, top to bottom, -50 % to 150 % of a texel)
set its shift, seen at once; "Save" writes every course's values, "Revert" goes back to the saved ones, "Course
default" removes its own. F9 again closes it. Values: `config/tex_shifts.json` (by course id, then material:
`[across, top to bottom]` in %), written when the game runs from the editor; an exported game writes
`user://tex_shifts.json`, read over it. Drawn by `ps1_course.gdshaderinc` (scenery and course sprites; not the sky):
the global `r4_mat_shift`, a 64 × 64 float texture, a texel per F2 id (r, g the shift in texels, b 0.5 when the
material has one), filled by `TexShiftPanel.apply` after the course's chunks (`Race.add_chunks`). "Course textures
shift" unticked: no shift at all, own ones included.

## Sound memory leaks on exit

A stopped player gives its playback (`AudioStreamPlayback`) back to the audio server a frame later. Quitting through the
window (`Main._quit`) stops everything then waits two frames: nothing leaks (`tests/quit_test.gd` with `--verbose`).
The tests that end by returning `true` in the middle of a race quit in the same frame: the engine reported the
playbacks still held (Ogg, WAV); `tests/race_keys_test.gd` frees the race and waits two frames, without leak. `Main`
also stops the players when the scene leaves the tree (`_stop_players`), and `_launch` frees a race still present
instead of overwriting it (`quit_test` thus left a whole race orphaned).

The tests end through `tests/test_exit.gd` (`return TestExit.finish(self)`, `TestExit.end(self, condition)`): every
player stopped, every node under the root but the autoloads freed, then the test's script swapped for a loop that
waits 3 frames and 150 ms (the audio's thread gives the playbacks back later on a busy machine) before quitting with
the test's code. `run_suite.sh` shows what still leaks on its own (`leaks objects/resources`). One `RefCounted`
(reference count 0) for each race built leaked too: Godot's load token of the race's song, asked for ahead
(`SongLoader.prepare`, while the race loads) and taken only at the GO (`fetch`); a race left before it (every test,
and the player leaving from the pause) left the token, and the song itself (7 MB), for the whole session. Every song
asked for is now taken in once read, fetched or not (`SongLoader._settle`, into the cache of the last 4).

## Rivals' AI, the car ahead

`RivalAI.nearest_ahead`, `FUN_80046cb4`: the game uses each car's index as a rank in the standings; it compares the
car's progress with that rank and returns that rank, which `FUN_80046e2c` and the overtaking (`FUN_800470c8`) read
again: the gap and the car gone around are the same. The port compared the real car ahead but went around the one with
rank = its index: a rival took its overtaking lane around another car and hit the one in front. In the DEMONSTRATION,
the game counts no player (`_DAT_800ac81c` = 0, `FUN_80046260` mode 5): the standings table only holds the 7 rivals
(indices 0 to 6); the absent player is no longer in it. Contacts between cars over 3000 demo frames
(`tests/demo_contacts.gd`): HELTER SKELTER 89 → 41, BRIGHTEST NITE 104 → 14, HEAVEN AND HELL 130 → 2.

## Smooth TV cameras

`R4Camera.fine`, `RaceReplay._look`: the angles towards the car (yaw, pitch) stay the game's for the race's state, but
the display takes the same angles unrounded: as integers, through the game's arc tangent table, they advanced in steps
of up to 0.1°, a shake visible in a slow tracking shot and under the zoom. The type 2 camera takes its quarter distance
without rounding (as integers it jumped between 0.18 and 0.25).

## Other notes

- **Road lines in hood view** (`shaders/ot_bias.gdshaderinc`, `ot_clip_flat`): for the course's flat polygons
  (`R4Mesh.load_mesh`, `flat_normals`), the game's bias lowers the polygon's plane in the depth buffer only,
  `OT_BIAS_FLAT` (8 mm) per unit: the lines (5 units in front of the road) go in front of it without moving on screen
  or in the geometry, even seen grazing.
- **Rivals' headlights in the mirror and the reflections**: a set of halos per rival (`CarLights.build_rear`,
  `ps1_light` `face_view`), lit when the headlights are off for the race camera, on `Race.REAR_LAYER`, which only the
  mirror and the reflection cubes see.
- **Unfiltered reflections** (global `r4_cube_nearest` true, `CarReflections.set_bilinear(false)`): always, the nearest
  texel of each cube face (like the textures); the old "Filtered Reflections" box (`video/reflections_bilinear`)
  removed and erased.
- **Headlights on the road** (OPTIONS > Video, "Headlights (max)": slider 0 to 8, `video/headlights`, 6 by default, the
  number of cars whose headlights light, the player first, `Race.set_headlights`; the helicopters' searchlights always
  light; `Race._update_lamps`, `ps1_course.gdshaderinc` `lamp_beam`): a narrow beam per headlight, at its place on the
  car (`lights[0].points`), for 8 cars (`LAMPS`) when their headlights are on: the player (except in the demo, where
  their car is not drawn) and the cars drawn in full or simplified detail (levels 0 and 1: at level 1 the body is
  hidden, its simplified mesh shown) within 300 m of the camera (`LAMP_SHOWN`) whose beam is best seen from the camera
  (the nearest to the beam's middle, 10 m in front of the car; those behind the camera last; a car already lit keeps
  its place as long as another is not clearly closer, `LAMP_MID`); on the scenery it does not rise above the headlight;
  it also lights the other cars (`ps1_car.gdshaderinc`, `lamps_on_car`), more weakly (`LAMP_POWER_CAR` 0.16 against
  `LAMP_POWER` 0.32 on the road), only on the faces turned towards the headlight, capped at one beam even under
  several, without exceeding the game's maximum brightness and attenuated with the fog. Short reach: half the light at
  12 m, nothing beyond 30 m (`LAMP_RANGE`, `LAMP_END`); beam tilted down by 1.2 cm per metre (`LAMP_TILT`). The beam
  level is kept up to date for every car, not only the 8 lighting ones. Each car keeps its slot; a car leaving the
  selection goes out in 1/6 s, one entering it lights up in 1/6 s (`LAMP_FADE`), and after a camera change (replays,
  demos: the camera jumps more than 15 m) everything is set at once. **Tail lights** (addition): for these same 8 cars,
  a very light and diffuse red glow on the scenery, without beam (`tails_at`, `r4_tail0-7`): from a point 1 m behind
  the middle of their tail lights (list 5, `CarLights.tail_centre`, `TAIL_BACK`), backwards only, half the light at
  2.2 m, nothing beyond 9 m (`TAIL_RANGE`, `TAIL_END`), at `TAIL_POWER` 0.3 (against `LAMP_POWER`) times the tail
  lights' level (`tail_level` / 0xf0: 0x80 lit, 0xf0 when braking); it also lights the other cars like the headlights
  (`tail_face` in `lamps_on_car`: by the face's orientation towards the glow), never the car itself. Cost (measured on
  EDGE OF THE EARTH's night grid, render ×3: 4K): under the measurement noise on the GPU side (1.73 ms per frame,
  headlights and glows or not; the shader leaves early beyond `LAMP_END` and `TAIL_END`), about 26 µs per frame on the
  CPU side (`_update_lamps`: headlight points and tail lights' centre kept, `CarLights.head_points` / `tail_centre`,
  choice of the cars without sorting).
- **Beams' colour**: that of each car's headlight halos (`light_rgbc`, globals `r4_lamp0-3_col`, the strongest channel
  brought to 1): cream (192, 192, 128) on most, white (128, 128, 128) or bluish (128, 160, 192) on others; on the road
  it is turned linear (`course_light`) so that the tint on screen is the halo's. Searchlights: (1, 1, 0.75), that of
  their planes of light.
- **Helicopters' searchlights** (same option, `ActorEffects._publish_spots`, `spot_beam`, globals `r4_spot0-1`): in
  addition to the game's planes of light and spot, a cone from the searchlight to the spot's outer circle, which lights
  the road and the top of the cars (`SPOT_POWER` 0.3), at the planes' level (rise and fade included). With this
  option, the game's spot on the ground (its polygons set at the track's height and pulled towards the camera: they
  floated above the road and went in front of the cars) is drawn by the course's shader on the surfaces facing up
  (`spots_glow` of `ot_bias.gdshaderinc`: (f + 5) / 255 at the centre, half at mid-radius, nothing at the edge, added
  to the screen's colours like the PS1); without it, the game's polygons.
- **Menu thumbnails** (`CarPicker`): right stick (orbit: across around the car, up / down above, down → higher view; L3
  held + up / down: zoom; L3 clicked and released without zooming: the game's view); modern reflections in SHOOTING
  HOOPS' sky and lit scenery (`_shared_cube`, a common cube rendered once) except the PSX style.
- **The modes' music**: Time Attack, Extra Trial, VS and Link Battle keep the main menu's playlist (`Main._mode_music`),
  during their opening and their menus, paused during their races; the Grand Prix keeps its music.
- **The player's engine**: `RaceAudio.PLAYER_ENGINE_VOL` = 0x3a instead of the game's 0x4b (−2.2 dB).

## Texture offset

`shaders/game_texel.gdshaderinc`: the game's textures offset on their polygons, fixed values found by eye (no more
setting): bodies and lamps 1 / 0.5 texel (across / down, `TEX_UV_BODY`), wheels — rims, tyres, hubs — 0.5 / 0.5
(`TEX_UV_WHEEL`, `ps1_car_wheel.gdshader` `WHEEL_FACE`), course — scenery, sky, sprites, and the models on Godot
materials (trophies `TrophyLook`, truck `TruckScene`, the rules scene's box and chevrons, `R4Mesh.shift_uv`,
`uv1_offset`) — 1 / 1 by default (the OPTIONS > Fixes sliders; `TEX_UV_COURSE` and `R4Mesh.shift`, 1 / 0.5, are the fallback before the settings apply). The game carries no offset: UVs as whole texel numbers,
copied as they are into the GPU packets (car quads' routine `0x8005f524`; the only addition, `0x5000000` on the UV0 /
CLUT word, which only touches the palette); each model follows the habit of whoever made it (rims: +0.5 texel measured
over the 1,294 images; bodies: a texel across; scenery: variable). The texel stays bounded to the polygon's rectangle,
last texel included once offset. The half-texel fixes made separately before are removed: the lamps
(`CarLights._quads` added 0.5 texel to their UVs), the added tread (`CarView._tread_uvs`: rows 0..15 like a game
texture, plus 0.5 + 15 t), the rims (stretched by a texel at export until 3 November 2026).
