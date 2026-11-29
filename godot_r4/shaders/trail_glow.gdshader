// The planes' trails of ActorEffects (styles 2, 5 and 3) improved (not in the game; ActorEffects.trail_improved): the
// game's additive gouraud ribbons (ps1_glow's colours), each now a single ribbon facing the camera along the trail
// (the game's were fixed in the world: seen edge on, a line). Each point two vertices (UV.y -1 / +1, the sides);
// CUSTOM0.xyz the trail's direction there, CUSTOM0.w the half width (metres); COLOR the colour at the middle line,
// to black at the edges as the game's contrail (UV.x: the share of the width kept at full colour, the smoke's flat
// middle).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, world_vertex_coords;

void vertex() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 side = cross(CUSTOM0.xyz, VERTEX - cam);
	float l = length(side);
	side = l > 1e-5 ? side / l : vec3(0.0, 1.0, 0.0);
	VERTEX += side * CUSTOM0.w * UV.y;
}

void fragment() {
	// the game's gouraud from the middle line to the black edge (linear), past the flat middle UV.x
	float k = clamp((1.0 - abs(UV.y)) / max(1.0 - UV.x, 1e-3), 0.0, 1.0);
	vec3 c = max(COLOR.rgb, 0.0) * k;
	ALBEDO = pow(c, vec3(2.2));
	ALPHA = 1.0;
}
