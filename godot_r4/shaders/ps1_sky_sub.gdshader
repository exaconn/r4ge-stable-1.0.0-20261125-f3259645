// Sky cloud bands (tools/godot_course.py export_sky, material suffix _sub): page 0x5f has the PS1 ABR mode 2, the
// frame buffer minus texel * colour / 0x80. Drawn after the dome and the panorama (transparent pass).
shader_type spatial;
render_mode unshaded, blend_sub, depth_draw_never, cull_disabled, fog_disabled;

#include "game_texel.gdshaderinc"
uniform sampler2D page : source_color, filter_nearest, repeat_disable;

// FUN_80017cb8: colours toward black by this much in the tunnels (Race._sky_by_segment)
global uniform float r4_sky_fade;
// the VS BATTLE's second sky: its own fade (VsRace._sky2_by_segment), -1 = the global one
instance uniform float view_fade = -1.0;

varying flat vec4 uv_rect;   // see ps1_course.gdshader

void vertex() {
	uv_rect = CUSTOM1;
}

void fragment() {
	ivec2 t = game_texel(UV, uv_rect);
	vec4 c = texelFetch(page, t, 0);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb * pow(max(COLOR.rgb * 2.0 * (1.0 - (view_fade >= 0.0 ? view_fade : r4_sky_fade)), 0.0), vec3(2.2));
	ALPHA = 1.0;
}
