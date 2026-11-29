// Second pass of the hillside polygons that cross a wall (next_pass of ps1_course_hid.gdshader): over the pixels of
// the crossed walls (stencil 3), which the first pass leaves to the wall, the hillside is still drawn when that wall
// is far behind it (scene depth): a crossed wall seen through the mountain from the other side of it stays hidden.
// Close behind (less than NEAR_WALL_MIN metres, or NEAR_WALL_REL of the distance: the crossing seen at a grazing
// angle) the wall keeps the pixel, as the game's sort.
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, depth_draw_always;
stencil_mode read, compare_equal, 3;
#define AFTER_WALLS
#define NEAR_WALL_TEST
const float NEAR_WALL_MIN = 6.0;
const float NEAR_WALL_REL = 0.3;
#include "ps1_course.gdshaderinc"
