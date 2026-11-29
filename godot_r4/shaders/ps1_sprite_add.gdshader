// Course sprites (types 12/19) that are lamp halos / runway lights (tools/godot_course.py is_glow): the billboard of
// ps1_course.gdshader (billboard 1: VERTEX = sprite origin, CUSTOM0.xyz = PS1 local offset turned with the camera
// yaw), added to the screen instead of drawn opaque, so their dark edge no longer shows. Depth cueing fades the
// added light out (toward black) instead of toward the far colour.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
#include "ot_bias.gdshaderinc"

uniform sampler2D page : source_color, filter_nearest, repeat_disable;

varying vec3 colour;
varying flat vec4 uv_rect;   // see ps1_course.gdshader

void vertex() {
	uv_rect = CUSTOM1;
	vec3 r = INV_VIEW_MATRIX[0].xyz;
	vec3 f = -INV_VIEW_MATRIX[2].xyz;
	r = normalize(vec3(r.x, 0.0, r.z) + vec3(1e-6, 0.0, 0.0));
	f = normalize(vec3(f.x, 0.0, f.z) + vec3(0.0, 0.0, 1e-6));
	VERTEX += r * CUSTOM0.x - vec3(0.0, 1.0, 0.0) * CUSTOM0.y + f * CUSTOM0.z;
	POSITION = ot_clip(VERTEX, MODELVIEW_MATRIX, PROJECTION_MATRIX, COLOR.a);
	colour = COLOR.rgb * (1.0 - depth_cue(VERTEX, MODELVIEW_MATRIX));
}

void fragment() {
	ivec2 t = game_texel(UV, uv_rect);
	vec4 c = texelFetch(page, t, 0);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb * pow(max(colour * 2.0, 0.0), vec3(2.2));
	// in the transparent pass, where blend_add applies with every renderer (see ps1_light.gdshader)
	ALPHA = 1.0;
}
