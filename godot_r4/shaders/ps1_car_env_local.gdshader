// ps1_car_env.gdshader with its own cube map faces (material parameters r4_cube0..5): the VS BATTLE's second player's
// car, whose faces come from VsRace's second CarReflections around it.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, fog_disabled, unshaded;
// not over the wheels seen through the body's transparent texels (stencil 2: ps1_car_wheel.gdshader)
stencil_mode read, compare_not_equal, 2;
#define LOCAL_CUBE
#include "ps1_car_env.gdshaderinc"
