// ps1_car.gdshader for the wheels and hubs (CarView): stencil 2, so the reflection pass of the paintwork, drawn
// over the whole quad, transparent texels included, as in the game, leaves out the wheels seen through the wheel
// arch cut-outs (with the modern pass they turned into a hazy mirror), while still covering the headlight housings,
// which belong to the body.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
stencil_mode write, compare_always, 2;
#define WHEEL_FACE
#include "ps1_car.gdshaderinc"
