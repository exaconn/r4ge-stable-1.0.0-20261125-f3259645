// Hillside polygons that cross a wall (material suffix _hid, tools/godot_course.py hills_through_walls): the PS1
// sorts whole polygons and draws the wall over them, where a depth buffer lets the hillside cut through it. They are
// drawn after the opaque pass (ALPHA = 1: the transparent list, still opaque and writing depth) and skip the pixels
// where a crossed wall is visible (stencil 3, ps1_course_occ.gdshader); everywhere else the depth test holds.
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, depth_draw_always;
stencil_mode read, compare_not_equal, 3;
#define AFTER_WALLS
#include "ps1_course.gdshaderinc"
