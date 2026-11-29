// Subtractive gouraud shadow (draw mode tpage 0x45: ABR 2, B - F): the round shadow of the race queens
// (FUN_80044eb0), grey 0x50 at the centre fading to 0 at the rim.
shader_type spatial;
render_mode unshaded, blend_sub, depth_draw_never, cull_disabled, fog_disabled;

void fragment() {
	ALBEDO = pow(clamp(COLOR.rgb, 0.0, 1.0), vec3(2.2));
	ALPHA = 1.0;
}
