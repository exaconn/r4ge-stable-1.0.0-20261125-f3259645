// Walls crossed by hillside polygons (material suffix _occ, tools/godot_course.py hills_through_walls): the course
// shader, marking its visible pixels (stencil 3) for ps1_course_hid.gdshader.
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
stencil_mode write, compare_always, 3;
#include "ps1_course.gdshaderinc"
