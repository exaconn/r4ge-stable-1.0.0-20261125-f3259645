// PS1 semi-transparent LINE_G2 (code 0x52, ABR 1: added to the screen), drawn as a quad of constant screen width:
// VERTEX = this end, CUSTOM0.xyz = the other end (world space), UV.x = side (+-1). The fireworks fly beyond the sky
// dome, which the PS1 draws first (ordering table) and Godot depth-tests: points further than max_dist are pulled
// along their view ray to it, which keeps them on the same pixel.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, skip_vertex_transform;

uniform float width = 1.0;          // in 240-line PS1 pixels
uniform float max_dist = 1000.0;    // metres, inside the sky dome (60 x 1000 units x 0.02)
// between two 30 Hz frames (Fireworks.set_blend): CUSTOM1.xyz / CUSTOM2.xyz = this end / the other one a frame
// earlier; 1 = the last frame as it is
uniform float blend = 1.0;

vec4 clip_of(vec3 local, mat4 modelview, mat4 projection) {
	vec3 v = (modelview * vec4(local, 1.0)).xyz;
	float l = length(v);
	if (l > max_dist) {
		v *= max_dist / l;
	}
	return projection * vec4(v, 1.0);
}

void vertex() {
	vec3 pa = blend < 1.0 ? mix(CUSTOM1.xyz, VERTEX, blend) : VERTEX;
	vec3 pb = blend < 1.0 ? mix(CUSTOM2.xyz, CUSTOM0.xyz, blend) : CUSTOM0.xyz;
	vec4 a = clip_of(pa, MODELVIEW_MATRIX, PROJECTION_MATRIX);
	vec4 b = clip_of(pb, MODELVIEW_MATRIX, PROJECTION_MATRIX);
	vec2 sa = a.xy / max(a.w, 1e-4);
	vec2 sb = b.xy / max(b.w, 1e-4);
	vec2 d = (sb - sa) * VIEWPORT_SIZE;
	d = length(d) > 1e-4 ? normalize(d) : vec2(1.0, 0.0);
	vec2 n = vec2(-d.y, d.x) * UV.x * width * (VIEWPORT_SIZE.y / 240.0) / VIEWPORT_SIZE;
	POSITION = a + vec4(n * a.w, 0.0, 0.0);
}

void fragment() {
	ALBEDO = pow(clamp(COLOR.rgb, 0.0, 1.0), vec3(2.2));
	// added, its alpha left as it is (see ps1_light.gdshader)
	ALPHA = 0.0;
}
