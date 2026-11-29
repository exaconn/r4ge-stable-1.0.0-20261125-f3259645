// PS1 car polygon lit like the car renderer (0x8005fc44 / 0x8005fdc8, every draw-list entry but the shadow):
// per vertex IR = BK + LCM * (max(0, LLM * n))^4 (MVMVA, SQR, SQR, CC), colour = RGBC * IR, Gouraud-interpolated.
// The same handlers called with the flag +0x7c = 0 (course bank models, race queens: FUN_8005f3f4(.., 0, ..)) use
// NCDT / NCDS instead: IR = BK + LCM * max(0, LLM * n), linear (uniform specular = false).
// Textured quads use RGBC 0x808080 so the texel is modulated by IR (0x80 = x1, saturating at 255);
// untextured POLY_G4 output their own colour times IR directly.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// stencil 1: a car's own surface (also the dark housing seen through the headlight cut-outs), which the reflection
// pass covers (ps1_car_env.gdshader); the wheels write 2 (ps1_car_wheel.gdshader)
stencil_mode write, compare_always, 1;
#include "ps1_car.gdshaderinc"
