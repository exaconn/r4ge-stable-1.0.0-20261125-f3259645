// ps1_car.gdshader with both sides of the faces kept (OPTIONS > Video "Car faces visible from both sides", CarView):
// the back faces a hair behind the front ones (BACK_DEPTH, of the fragment's depth), where they lie on each other.
// Its own shader: writing the depth costs the early depth test, the one-sided cars keep it.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
stencil_mode write, compare_always, 1;
#define BACK_DEPTH 0.9995
#include "ps1_car.gdshaderinc"
