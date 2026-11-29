// Polished gold: the game's gold reflection picture (data/gp/rules/gold.png, 0931/003: a 128 x 128 map in the top
// left quarter of its page) looked up by the view-space normal (a sphere map, as the game's reflection passes read
// theirs from the normal), with a bright highlight on top. The rules' cup (GpRulesScene) and the trophies' metal
// parts (TrophyLook). Both sides drawn (the models' faces are wound either way). The models have no normals (the
// PS1's faces are flat, lit per face): each face's own, from the screen derivatives of its position, turned to
// the camera.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D env : source_color, filter_linear, repeat_disable;
uniform float bright = 1.0;            // fades the whole (GpRulesScene: the model's fade in / out)
uniform float gain = 2.0;
uniform vec3 tint = vec3(1.0, 0.86, 0.5);
uniform vec3 light_dir = vec3(0.35, 0.6, 0.72);   // the highlight's light, in view space

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, VERTEX) > 0.0) {
		n = -n;
	}
	vec2 uv = (n.xy * vec2(0.48, -0.48) + 0.5) * 0.5;
	vec3 c = texture(env, uv).rgb * gain;
	// a sharp white-gold highlight and a softer one
	float d = max(dot(n, normalize(light_dir)), 0.0);
	c += tint * (pow(d, 40.0) * 1.4 + pow(d, 6.0) * 0.35);
	ALBEDO = c * bright;
}
