// CarReflections: each face's distances in its alpha, for the parallax of the bodywork reflections
// (ps1_car_env.gdshaderinc cube_dist). A full-screen quad drawn by the cube's cameras alone (their 90-degree square
// projection; any other camera gets it outside the screen), last (render_priority), its colour black and
// subtracted (none), its alpha too (ALPHA squared: so sqrt e): 1 - e, e = d / (d + CUBE_DEPTH_K), d the opaque surface's distance in metres
// (the face cleared to alpha 0 where nothing is drawn: e = 1, far away).
shader_type spatial;
render_mode unshaded, blend_sub, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
const float CUBE_DEPTH_K = 8.0;

void vertex() {
	bool cube = abs(abs(PROJECTION_MATRIX[0][0]) - 1.0) < 0.01 && abs(abs(PROJECTION_MATRIX[1][1]) - 1.0) < 0.01;
	POSITION = cube ? vec4(VERTEX.xy, 0.5, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float d = length(v.xyz / v.w);
	ALBEDO = vec3(0.0);
	ALPHA = sqrt(d / (d + CUBE_DEPTH_K));   // (blend_sub takes ALPHA x ALPHA off the alpha)
}
