# Assets

How the game's data is extracted, exported, rebuilt and loaded. Back to the [README](../README.md).

## Rebuilding everything from the game's image

`tools/rebuild_assets.sh [--clean] [image.bin]` (at the lab's root; by default `bin/R4 - Ridge Racer Type 4 (USA).bin`).
It redoes, in order and in a little under 5 minutes:

1. the CD's files in `extract/disc` (ISO 9660: `tools/bin2iso.py` + 7z);
2. `R4.STR` read as raw sectors (`tools/extract_str.py`: the XA music and the movies are in Form 2, which an ISO copy
   loses), cut in three: the 7 XA music channels (sectors 0 to 167,223, decoded by ffmpeg `psxstr`, then cut at the
   silences by `tools/split_xa_music.sh` into FLAC), the opening movie (167,224 to 186,981) and the end credits
   (186,982 to the end), as MP4;
3. the 934 entries of `R4.BIN` (`tools/split_r4bin.py`), their nested archives and their TIMs (`tools/r4_unpack.py`);
4. the lab's decoders (`assets/`): cars, courses, course data, objects, various models, tables, texts (the 36 message
   tables), the menus' two SEQs as MIDI, the catalogue;
5. the Godot exports below, with the `godot_export.py --lods` pass (the rivals' simplified bodies) and the menus'
   trail lamp (`godot_r4/tools/streak_lamp.py`, taken from `R4.BIN`);
6. the project's own files put back (with `--clean`, below);
7. `tools/dedup_assets.py`, then the custom cars (`tools/godot_custom_cars.py`, last: the `--lods` pass goes through
   every folder of `data/cars` and only expects the game's cars there);
8. the models as glTF for Blender: the courses (`tools/course2glb.py`, see below) and all the others
   (`tools/models2glb.py`: team cars and PAC-MAN assembled, the actors' models, race queens, truck, trophies, R logo,
   the rules' objects).

## Courses in Blender

`tools/course2glb.py`, addition: the lab's `.obj` files (`assets/models/courses`) are a raw export, in game units (1
unit = 2 cm: the course 50 times too big), without texture window (the road shows the whole page instead of its
repeated tile), without Gouraud colours or texel 0 transparency, sprites at their raw size. It is not Godot's
rendering that corrects too much: it is the PS1's rules. The `.glb` files apply them, from the Godot export:

- metres, Y up;
- the texture window applied to the page (the UVs stay the game's);
- the vertex colours in COLOR_0: (c / 128)^2.2, up to ×2;
- texel 0 transparent (alpha mask), the semi-transparent and additive polygons in alpha blending;
- unlit materials (KHR_materials_unlit), nearest filtering;
- the sprites as two crossed vertical quads, at their real size (the game turns them towards the camera);
- the sky around the course.

The actors (helicopters, planes, animated objects) are not in them: their models are separate
(`assets/models/courses/glb/actors/`, `tools/models2glb.py`). In Blender, tick "Backface Culling" to see only the
front faces, like the game.

## Raw assets, without import

`--raw-assets`, `AssetPath.raw`, `scripts/raw_assets.gd`, addition; step 1 of a game exported without the game's
assets, which would rebuild them from the disc image: every game asset goes through `AssetPath.res(path)`, which
returns the resource imported by Godot, or in raw mode reads it from its file:

- the textures (PNG, WEBP) as lossless `ImageTexture`, without mipmaps (except the HD cards and the white logo), the
  transparent texels fixed like the import ("fix alpha border", `Image.fix_alpha_edges`);
- the sounds (WAV) compressed as QOA, the music (OGG) without loop;
- the `.obj` files (trophies, R logo, truck) remade like Godot's OBJ import (`SurfaceTool`: one surface per `usemtl`,
  faces as fans, indexed vertices, smoothed normals, tangents; one `StandardMaterial3D` per material of the `.mtl`).

The 4 assets that scenes referenced (the Game Over's coins, the truck's captions, the title's voice, the wait's R
logo) are loaded by their script; in the editor, these scenes no longer show them in the preview.

## Music read from the disc

Step 2, addition: in raw mode, the game's 38 XA songs are no longer read from their `.ogg` but decoded from the disc
image itself:

- `GameDisc` finds the image: `--disc=PATH`, next to the executable, in the user folder, otherwise the lab's (`bin/` at its root);
- `R4Disc`, a native class of `r4native`, opens it, finds its files through the ISO 9660 directory (`read_file` will
  serve in the next step) and decodes an XA channel of `R4.STR` (`xa_music`). It is ffmpeg's computation (4-bit
  ADPCM, the XA filters, rounding `+32 >> 6`): identical to the bit, a whole channel in 0.9 s;
- `XaMusic.TRACKS` gives for each song its channel, its first sample and its length: the cuts at the silences of
  `tools/split_xa_music.sh`, found again sample for sample (38 out of 38). A song is decoded in 0.4 s at most, on
  `SongLoader`'s thread: 37.8 kHz stereo 16 bits, without Vorbis's loss, about 9 MB per minute.

A song's WAV is never copied (52 ms for its data, a hitch at GO): the race and the screens loop it by starting it
again (`MusicPlayer.looped`, `_wav_ended`). `tests/xa_music_test.gd` checks the 38 songs; the menus' SEQ sequences
(`seq_menu`, `seq_end`) stay `.ogg` until the next step. `tests/raw_assets_test.gd` compares each file both ways: the
75 `.obj`, the 77 WAV and the 40 OGG identical, the 6,055 PNG and the WEBP identical to the pixel. The full suite also
passes in raw mode (`GARGS=--raw-assets tests/run_suite.sh`, 74 tests). For now the raw files are read in `res://data`
(the project): an exported game will have to find them elsewhere (next step).

## Data rebuilt by the game

Step 3, addition; `scripts/rebuild/`, `R4Rebuild`, native classes `R4Archive`, `R4Vram`, `R4Seq`, `R4Course`,
`R4Car`: the whole `data/` redone by the game itself from the disc image, in a little over a minute, without Python or
ffmpeg. The lab's tools are ported there step by step:

- `tables`: the EXE's tables;
- `menu`: garage, cards, logos, font, trail lamps;
- `sound`: VAB banks, announcer, music tables, the two SEQs rendered (as WAV: the game does not encode Ogg);
- `courses`: geometry, sprites, sky, pages, reflections, full `course.json`;
- `actors`, `intro`, `gp`, `truck`, `rules`;
- `cars`: textures, parts with rounded tyres, rims, hubs, laid decals, LODs, lights, paint;
- `custom`: the Custom team's cars.

`tests/rebuild_test.gd` compares each file with Python's (`godot_r4/data`): 31,698 identical files (JSON same content,
PNG same pixels, sounds and meshes to the bit; only the cars' meshes within 1e-3, Python adding some floats in the
order of its sets). `tests/rebuild_unpack_test.gd` checks `R4.BIN`, the TIMs and the VRAM pages against the lab.

## First launch without the data

At startup, `R4Assets` takes the project's data, otherwise `R4.pck` next to the executable (next to `R4GE.pck`),
otherwise `user://R4.pck`. This `R4.pck` is either the data exported separately ("(no game assets)" presets, imported
resources), or the data the game rebuilt ("(data from the disc)" presets: `data/rebuild.json` inside, read in raw
mode, `AssetPath.raw`; its files replace the game's own, its `data/dedup.json` first: the lab's copy map, once
shipped in `R4GE.pck`, sent textures to copies the rebuilt package does not have, drawn untextured; the asset-free
repository and the "(no game assets)" presets leave `data/dedup.json` out). If there is nothing (or a package rebuilt with another `R4Rebuild.VERSION`), `Main` shows
`RebuildScreen`: the steps run on a thread with a progress bar, the files are written to `user://rebuild_data`, packed
into `R4.pck` next to the game (in the user folder if the game's cannot be written; `PCKPacker`, 524 MB), then the
scene starts again. Identical files are packed only once (`R4Rebuild.dedup`, like `tools/dedup_assets.py`: PNG, `.bin`
meshes, WAV and `.xa`, which the game reads through `AssetPath`; neither the JSON, read by their path, nor the `.obj` /
`.mtl`; `data/dedup.json` gives each copy's kept instance): 843 MB without it.

Without a disc image: where to put it (next to the game, under its name or `R4.bin`, in the user folder, or
`--disc=PATH`), Enter to search again, Escape to quit. **The image is no longer needed afterwards**: the 38 XA songs are
in the package, as the disc has them (`sound/music/chC_trackNN.xa`: the song's ADPCM sectors, the filters' state at its
start and the offset of its first sample, `R4Disc.xa_extract`; decoded by `R4Disc.xa_decode`, the same samples as
reading the disc, `tests/xa_music_test.gd`), about 270 MB. Export presets "Linux / Windows Desktop (data from the
disc)": no game data (1.4 MB: code, fonts, themes, R4GE logos; `config/barriers.json`, the barriers' choice, was moved
out of `data/` to be part of it). Checked on 13/11/2026: the exported game, started on the image, rebuilt everything
(1 min 23 s) into `R4.pck` next to `R4GE.pck`, then, without the image, showed a race (BRIGHTEST NITE) and its music.
`--data-from-disc` does the same in the editor (the project's `data/` ignored; the package in the user folder);
`--rebuild-quit` quits once the rebuild is done.

## What Godot loads

Neither the `.obj` nor the `.glb`, but its own meshes (`.bin`, `tools/r4mesh.py`) which carry what its shaders need
(drawing-order bias, normals, texel rectangles per triangle); only the trophies, the R logo and the truck go through
`.obj` files. The `.glb` files are drawn from these same data, for viewing. Godot's meshes keep one vertex per triangle
corner: each triangle carries its texel rectangle and its flat normal, merging would only remove 21 % (course) or 11 %
(car) of them, without measurable gain.

Without `--clean`, the files are rewritten on top (nothing is removed); with it, `extract/`, `assets/` and
`godot_r4/data` are emptied first. The project's own files, which do not come from the CD, are kept and put back:

- the fonts (OFL);
- the two `.tres` themes;
- the R4GE title logos (`menu/title_logo_r4ge_hd.png`, `menu/title_logo_r4ge_white.png`);
- the Grand Prix's 8 HD cards (`godot_r4/tools/gp_cards_hd.gd`, from `captures/`);
- `config/barriers.json`, chosen by hand (outside `data/`, in the main export).

The `.import` files are redone when the project opens (or `godot --headless --path godot_r4 --import`, twice: the first
pass compiles scripts before their textures). The end movie that `godot_gp.py` writes (`gp/movies/ending.ogv`) is not
kept: the game does not play it.

Checked on 12/11/2026 in a copy containing only the image, the tools and the code:

- the CD's files, `R4.BIN`'s entries and the XA music identical to the bit;
- `godot_r4/data`: the same 14,452 files. Only the JSON keys' order, the Ogg streams' serial number (same sound once
  decoded) and the `.import` files' uid differ;
- the 74 tests pass.

The steps one by one, from the lab:

```
python3 tools/godot_export.py . godot_r4        # trig tables, paths, grids, jumps, the 4 teams' cars (parts + lights), sounds
python3 tools/godot_export.py . godot_r4 --lods # simplified bodies (rivals far from the camera)
python3 tools/godot_course.py . godot_r4/data/courses   # course geometry (Gouraud + texture window) + car lighting
python3 tools/godot_sound.py . godot_r4                 # VAB banks (ADPCM loops), engine templates, announcer, XA music -> Ogg,
                                                        # the game's XA table and the menus' SEQs rendered (tools/seq_render.py)
python3 tools/godot_actors.py . godot_r4                # course actors, fireworks scripts
python3 tools/godot_intro.py . godot_r4                 # GP intro: cameras per team, race queens' poses and models
python3 tools/godot_gp.py . godot_r4                    # Grand Prix: texts, teams' backgrounds and portraits, cards, trophies, end movie
python3 tools/godot_truck.py . godot_r4                 # Grand Prix: delivery truck (16 liveries), curves, cameras, captions
python3 tools/godot_gp_rules.py . godot_r4              # Grand Prix: the rules presentation (cubes, chevrons, trophy, sprites, keys)
(cd godot_r4 && python3 tools/streak_lamp.py ..)        # menus: the light trails' lamps (R4.BIN)
python3 tools/dedup_assets.py                           # after the exports: identical files kept once (below)
python3 tools/godot_custom_cars.py godot_r4             # last: the Custom team's cars
```

## Shared assets

`tools/dedup_assets.py`, `AssetPath`. The exports write one copy per car, team and colour: a body, wheels, hubs or a
texture are the same bytes for every variant of a model (`data/cars`: 28,287 files, 4,980 distinct contents, 84 %
copies), like the truck's geometry for its 16 liveries, GP portraits, course textures under two palettes or samples
shared by several sound banks. The script keeps one instance of each group in its place (the first path, or a path
written as is in a scene, a resource or a script, or read by an imported asset: the `.mtl` of an `.obj`, the textures
of an `.mtl`: never removed), removes the others with their `.import`, and `data/dedup.json` gives for each removed
path the kept instance (23,559 files, 279 MB less; 3,364 car textures imported instead of 10,294). The `.obj` and
`.mtl` files are never shared: an `.obj` reads "its" `.mtl` next to it, two identical `.obj` of two truck liveries are
not the same model (shared, they all took the first one's doors and deck). The game reads any asset whose path is
computed through `AssetPath.of(path)` (`AssetPath.exists` for existence tests; `R4Mesh.load_mesh` does it for every
geometry): the names and folders stay the export's, each car keeps its folder and its `car.json`. To be run again
after a new export (it only adds the new copies to the table); `--dry-run` for the counts alone. Backup from before:
`backups/dedup_2026-11-07/`.

## Course polygons

`godot_course.py` reads the courses' polygons again with what the lab's OBJ export ignored: the 3/4 Gouraud colours per
vertex and the GP0(E2h) *texture window* word of types 5/7/9/11/14/16/18 (the road tiles repeat inside the texture
page). `shaders/ps1_course.gdshader` applies the texture window, colour 0 transparent and colour×texture modulation
/0x80.

## Display order

The PS1 has no depth buffer: it sorts the primitives in an ordering table (depth + a signed offset per polygon: high
byte of the course polygons' flags word, +36 for types 4-12/19, +18 for triangles 13/14, +60 for 15/16, +44 for 17/18;
byte +21 / +29 of the car polygons; +7 / +9 / +25 of the lights). It is that offset that puts the road markings on the
road, the decals on the body and settles the two faces of the spoilers. Courses and cars are therefore exported as
binary meshes (`tools/r4mesh.py`, `scripts/r4_mesh.gd`) that carry this offset in the vertex colours' alpha, and the
shaders convert it to a slight depth offset (`shaders/ot_bias.gdshaderinc`): no more flicker between coplanar faces.
The lights are depth-tested (hidden by the walls and the other cars) with a 15 cm pull towards the camera that keeps
them in front of the panels; their trails are rebuilt in 3D at the car's depth.

## Car faces

The car quads' routine (`0x8005f524`) projects the quad and only draws it if NCLIP shows it front-facing (the sign
depends on flag +0x64 of the render block): `ps1_car.gdshader` therefore discards the back faces (`one_sided`, set by
`CarView` on the body; the wheels and hubs stay drawn on both sides: with the rounded tyre (`round_tyres`), the
wheel's opposite side showed through in places; not for the scenery's models, the race queens or the intro, drawn by
other routines). The quads are split as the GPU draws them, triangles 0-1-2 and 1-2-3 (diagonal 1-2,
`export_car_mesh`): on folded quads (headlight housings), the other diagonal moved the surface and its texels. The
race queens (`RaceIntro.queen_mesh`) carry drawing-order biases down to −26: the game sorts them in their own table
(`FUN_800451d4`), the biases only order the model's faces there. At the common step of 12 mm per unit, the hands and
bracelets resting on the hips went in front of the dress seen from behind and the hair in front of the raised arm:
their step is 1 mm (`ot_step` of `ps1_car.gdshaderinc`), enough for overlaid decorations, the real depth settling the
rest. The background of the BISONTE's headlights (palette 37db) is almost black (0x0842) around the glass strip; in
the game, the reflection pass goes over it (see [Body reflections](port.md#body-reflections)), hence grey headlights
streaked with light. The car polygons are opaque (GT4 code 0x3c): the STP bit of the window palettes does nothing
there.

## Lit polygons and back faces

Types 15-18 ("lit quads", markings and light strips of course 0015) store no colour: the renderers `0x8006a900` /
`0x8006c000` get it through NCS / NCT from the polygon's normals, with the course lighting of `FUN_8006e960` /
`FUN_8006f1fc` (directions from the EXE angles `0x800a3cd8`, colours `0x800a3cb8`, background (0x13, 0x1d, 0x1c));
`godot_course.py` does this computation at export. The renderers discard the back faces (two NCLIPs per quad): the
course's shader is `cull_back`.

## The scenery's drawing-order bias

`ot_bias.gdshaderinc`: 1e-4 of the distance per bias unit, at least 3 cm near the camera for the scenery
(`OT_BIAS_COURSE`), 12 mm for the lights and sprites. The game sorts whole polygons in an ordering table, where the
bias weighs heavily: the white lines go in places up to 3 cm under the road plates (5 to 20 units in front of them),
and on WONDERHILL and HEAVEN AND HELL the hillsides (bias 40-70, materials `tp0036_cl7c50`, `tp0037_cl7e40`) cross up
to 1 m through the walls (bias 2-10) that the game draws over them; seen grazing, the gap along the view is greater
still. A purely relative step let them pass in front close up, 12 mm per unit was not enough at the foot of
WONDERHILL's wall. And where the foot of the hill really sticks out in front of the wall (up to 1 m), no offset is
enough in a grazing view. The geometry is not touched (moving the vertices opened slits in the mountain, its
neighbours not following): at export (`hills_through_walls` of `tools/godot_course.py`), a polygon with bias ≥ 30 one
of whose vertices or edge points lies less than 1.2 m in front of a steep polygon with a bias lower by at least 25,
inside its outline, while its centre is behind that wall, takes the material suffix `_hid`, and the crossed wall `_occ`
(47 to 416 hill polygons per course). Like the cars' wheel-arch mask, it is a per-pixel marking (stencil):
`ps1_course_occ.gdshader` marks the pixels where these walls are visible (3), `ps1_course_hid.gdshader` draws these
sides after the opaque pass (ALPHA = 1, transparent list, always opaque and writing depth) and skips the marked
pixels: the wall stays on top, like the game's sorting, and everywhere else the depth test applies. But the stencil
does not know the distance: a marked wall far behind the mountain appeared through the side. A second pass
(`next_pass`, `ps1_course_hid_far.gdshader`, stencil = 3) therefore redraws the side on these pixels when the wall is
far behind it (the scene's depth: more than 6 m, or 30 % of the distance for the crossing seen grazing); the wall only
stays in front just behind the side. Common body: `ps1_course.gdshaderinc`.

## Barriers

Options > Fixes, "Barriers beside the road visible from both sides", addition. Like "Course faces visible from both
sides", but for the roadside barriers alone (Ctrl + 8, on by default). Nothing in the data says what a polygon is:
`road_barriers` of `tools/godot_course.py` recognises them at export by their shape (steep, less than 3.2 m from a road
edge of the track's segments, foot at most 1.4 m from the road's height, top at most 3.4 m above) and gives them the
material suffix `_bar` (400 to 1,700 polygons per course, checked in red on HELTER SKELTER). This sorting by shape takes
far too many (245 materials over the 8 courses: walls, rocks, signs, `tests/barrier_shots.gd`): only the materials of
`config/barriers.json` now count (per course, the names the F2 view shows, without `_occ` / `_hid`;
`Race.load_barriers` / `is_barrier`, read before the course's pieces, the materials' cache separated by this state).
The player chose those of HELTER SKELTER (2), EDGE OF THE EARTH (3: `tp0035_cl7eca_bar`, `tp0035_cl7eca_wa2398_bar`,
`tp0035_cl7f0c_bar`), BRIGHTEST NITE (3), HEAVEN AND HELL (4) and PHANTOMILE (1, `tp002f_cl7f08`, without `_bar`: any
material name will do); none on the other courses (7 and 8 November 2026). To add some: in a race, F2, hover and click
the materials, note them (`materiaux_notes.txt`), then add them to the file.

## Polygon edges

The PS1 never samples a polygon outside its UVs; with MSAA, Godot shades the edge pixels at the pixel's centre,
outside the triangle, and the extrapolated UV read the neighbouring image of the texture page or a transparent texel
(light cracks in the tunnels' ceilings, at the track's edge, stray fringes on polygons with narrow UV strips). Each
triangle therefore carries its texel rectangle in CUSTOM1 (`R4Mesh.uv_rects_of`, course, sprites, actors, sky and
cars) and the shaders bound the texel to it, through a `flat` varying (an interpolated constant comes back as 63.9999
for 64). For the record: near the camera, the renderers (e.g. type 10, `0x80065740`) also draw edge lines in the
colour of word +40 (bit 31 = no line), and far away the polygons with bit 0 of the flags take halved UVs (a reduced
copy of the texture stored in the page); neither is reproduced.

## Depth cueing

No Godot fog: every course and car render applies DPCT, which pulls the vertex colours towards the course's far colour
(`FUN_8006e960`, EXE table `0x800a3cf0` by course index, exported in `course.json` → `far_colour`, global uniform
`r4_far`). With `FUN_80090770(20000, 0x122)`, IR0 = clamp(5120 − 102395520 / SZ, 0, 4096): sharp up to 100 m, fully at
the far colour at 500 m. These colours are dark (40,20,15 on course 7, 30,30,30 on 9): far away, the textures darken
instead of melting into a light blue haze.

## Sprites

The sprites (types 12/19: trees, signs) are exported separately (`course_NNNN_billboards.json`): the game draws them
with the matrix `0x800ff868` (roll × pitch, without yaw), so vertical facing the camera, and adds the local quad in view
space (render units = 4 × geometry): the quad is a quarter of its raw size. The shader turns them with the camera. A
sprite that would be more than 1023 pixels wide or 511 high on screen (320 × 240 screen, projection H = 290 ×
`r4_cue_scale`) is not drawn: the PS1's GPU refuses these primitives. That is probably what makes the trees right in
front of the replays' and demos' TV cameras disappear in the game, above all under their zoom (projection 422 of
HEAVEN AND HELL's camera 14, a tree at 2.5 m); here they covered the screen. Each quad's size is computed at loading
(`Race._billboards`, `CUSTOM0.w`). Intended difference: the street lamps' halos and the landing strip's lights
(courses 5 and 7, 32 × 32 textures with a white centre and a black edge, found by `is_glow` at export, materials
`_glow`) are added to the screen (`ps1_sprite_add`) while their records are opaque (code 0x2c): drawn opaque, their
dark edge made a black outline. Every shader clamps the colour to 0 before `pow()`: with MSAA, the edge pixels
extrapolate the vertex colour outside the triangle, below 0 beyond a halo's black edge, and `pow()` of a negative base
gives NaN, shown as black (dotted lines around the street lamps' halos).

## Sky

Child 001 contains the dome (objects 0 and 1, opaque G3 triangles) and the horizon's panorama (object 2: a ring of 32
GT3 type 11 triangles, rendering `0x80017a88`, cities, mountains or night lights), textured by page 0x0b of the
course's VRAM (eight strips of 128 × 32, a CLUT each); exported as `course_NNNN_sky.bin`. The semi-transparent cloud
strips of courses 3 / 7 (FT4 type 1) and 9 (GT3 type 11) use page 0x5f, in ABR mode 2 (background − texel): materials
`_sub`, drawn by `ps1_sky_sub` subtractively (drawn opaque, they made a big black rectangle). Their 4-bit texture (VRAM
960, 332) and their CLUTs `0x78bc-e` are loaded with the course.

## Cars' drawing order

The game draws each car in its own ordering table (`FUN_800451d4`: shift = min(5, depth >> 7)), inserted into the
world's at the car's depth: a bias step there is worth 2^shift SZ units (8 cm at 3 m). That is what puts the wheels
(bias −16 / −17) in front of the wheel arches' dark plates (−13), a few centimetres in front of them. `ps1_car`
therefore moves each vertex along the view ray by (bias + 18) steps, the step capped at 3 cm (the car stays within a
few decimetres of its real depth against the scenery and the other cars); the shadow and the course's models keep the
small general offset.

`godot_export.py` also exports the AI data (`export_ai`: ideal line, GP setups, the EXE's tables).
