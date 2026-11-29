// PS1 course polygon: texture page sampled texel by texel through the GP0(E2h) texture window,
// modulated by the vertex (gouraud) colour where 0x80 = x1, colour 0 texels transparent.
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
#include "ps1_course.gdshaderinc"
