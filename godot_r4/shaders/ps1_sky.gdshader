// Sky dome and horizon panorama (course child 001): same PS1 shading as the course, no fog. The sky is scaled beyond
// the course extent and follows the camera, so it stays behind the geometry with any renderer.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

#include "game_texel.gdshaderinc"
uniform sampler2D page : source_color, filter_nearest, repeat_disable;
uniform bool textured = true;
uniform ivec4 window = ivec4(0);

// texel rectangle of the triangle (see ps1_course.gdshader): keeps the MSAA edge pixels of the panorama on its own
// strip of the page
// FUN_80017cb8: colours toward black by this much in the tunnels (Race._sky_by_segment)
global uniform float r4_sky_fade;
// the VS BATTLE's second sky: its own fade (VsRace._sky2_by_segment), -1 = the global one
instance uniform float view_fade = -1.0;

varying flat vec4 uv_rect;

void vertex() {
	uv_rect = CUSTOM1;
}

void fragment() {
	// textured: texel * colour / 0x80; untextured: the colour itself
	vec3 shade = pow(max(COLOR.rgb * 2.0 * (1.0 - (view_fade >= 0.0 ? view_fade : r4_sky_fade)), 0.0), vec3(2.2));
	if (textured) {
		ivec2 t = game_texel(UV, uv_rect);
		vec4 c = texelFetch(page, t, 0);
		if (c.a < 0.5) {
			discard;
		}
		ALBEDO = c.rgb * shade;
	} else {
		ALBEDO = pow(max(COLOR.rgb * (1.0 - (view_fade >= 0.0 ? view_fade : r4_sky_fade)), 0.0), vec3(2.2));
	}
}
