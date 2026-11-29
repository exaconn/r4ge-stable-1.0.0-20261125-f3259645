// Bodywork reflections, a modern take on the RRO pass of FUN_80014464 (which the game draws in the intro and the
// replay: every paintwork quad, POLY_GT4 with flags +30 & 3, a second time, additive, textured from a fixed
// horizon picture at u, v = 0xc0 + view normal / 64). Here the same quads (surface 'env') add what surrounds the
// car, from the mesh normals (they point out of the body):
// - the cube map of CarReflections around the player's car (the car itself left out), read from the panel's own place
//   (the faces keep their distances: the parallax) — no screen-space mirror: its sharp copy of what is on screen
//   and the cube's of the same things never lay quite on each other (two reflections of one object);
// - like a lacquer that only shows strong lights: each sample is kept by how bright or saturated it is (`key_lo` ..
//   `key_hi`), the greys of the road and the walls give nothing (no white veil);
// - relative to the surroundings: the mean brightness of the cube map (the daylight sky, about 0.5; the night, near
//   0) raises the key by `adapt` x itself and lowers the whole pass by 1 / (1 + `day_dim` x itself), so in daylight
//   only what is brighter than the sky shows (the blue sky no longer whitens the flanks), at night every light does;
// - Fresnel (Schlick, F0 = `f0`, at most `f_max`): faint on the panels facing the camera, stronger at grazing angles.
// Only the faces turned to the camera are drawn (the PS1 pass is NCLIP-culled). The game's pass quad (code 0x3e,
// textured by the horizon image alone) is linked in the body quad's ordering slot after an E6 mask command: with
// mask flag 1 it covers the whole quad, its transparent texels included (through the headlight cut-outs the
// reflection lies over the dark housing: the grey, streaked headlights of the BISONTE); with flag 3 it stops at
// them (wheel arches): `cut`. The vertex placement repeats ps1_car.gdshader's (car ordering
// table step).
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, fog_disabled, unshaded;
// not over the wheels seen through the body's transparent texels (stencil 2: ps1_car_wheel.gdshader)
stencil_mode read, compare_not_equal, 2;
#include "ps1_car_env.gdshaderinc"
