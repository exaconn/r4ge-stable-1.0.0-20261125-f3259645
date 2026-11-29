// PS1 semi-transparent gouraud triangles of the course actors (object type 7, POLY_G3 code 0x32): additive glows
// (lamp halos drawn by 0x8001ad98 at every point of a point list, glow fans of the objects). VERTEX is the anchor
// and CUSTOM0.xyz a view-space offset (Godot axes, metres) for the screen-facing shapes; plain meshes leave it 0.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
#include "ot_bias.gdshaderinc"

uniform bool billboard = false;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (billboard) {
		v.xyz += CUSTOM0.xyz;
	}
	POSITION = ot_clip(v.xyz, mat4(1.0), PROJECTION_MATRIX, COLOR.a);
}

void fragment() {
	// max: on the MSAA edge pixels the colour is extrapolated past the black rim of the fan, below 0, and pow() of a
	// negative base is NaN, drawn black: a dotted outline around the halos
	vec3 c = max(COLOR.rgb, 0.0);
	ALBEDO = pow(c, vec3(2.2));
	// in the transparent pass, where blend_add applies with every renderer (see ps1_light.gdshader)
	ALPHA = 1.0;
}
