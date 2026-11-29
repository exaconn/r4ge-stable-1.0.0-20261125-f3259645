// The texel of a game texture at `uv` (0..1 of the 256 x 256 page), the picture moved along U and V by TEX_UV_COURSE
// texels (the course; TEX_UV_BODY the car bodies and lights, TEX_UV_WHEEL the wheels; found by eye; 0 would be the
// game's own sampling), kept inside `rect` (umin, vmin, umax,
// vmax + 512: w < 512 none, the triangle's texel rectangle: the MSAA edge pixels stay on the polygon's own texels).
// Not in the game, whose GPU, at 320 pixels across, showed a polygon from its first texel up to the one before its
// last (u0 .. u1 - 1): at high resolution, sampling floor(uv * 256), the picture sits about half a texel off the
// polygon; moved, the polygon shows it up to its last texel (u1). Measured: on the symmetrical car panels the
// polygon's middle falls half a texel before the picture's axis (41 of 54 over 14 cars), on the 1294 rim images
// exactly half a texel in U and V. The game's data hold no shift (raw texel indices, copied as they are into the
// GPU packets: car quad renderer 0x8005f524): each model's UVs follow their maker's habit, so the shifts found by
// eye differ: rims 0.5 / 0.5, bodies 1 / 0.5, the course 1 / 0.5 (some of its textures not). The bodies' and
// the car lights' are each car model's (CarView.TEX_SHIFTS, set in the DEBUG preview: the instance uniform tex_shift,
// ot_bias car_texel_m, ps1_light); the globals r4_tex_uv_body / _lights (TEX_UV_BODY) only for a part without it. Each correction but the wheels' can be turned off in
// OPTIONS > Fixes (RenderFixes, the globals below): the course's shift, the bodies', the lights', and the texel
// rectangle (off: the game's own sampling, floor(uv * 256)).
const vec2 TEX_UV_COURSE = vec2(1.0, 0.5);   // (the default of r4_tex_uv_course, OPTIONS > Fixes)
const vec2 TEX_UV_BODY = vec2(1.0, 0.5);
const vec2 TEX_UV_WHEEL = vec2(0.5, 0.5);

global uniform vec2 r4_tex_uv_body;   // the bodies' shift without a model's own (project.godot, TEX_UV_BODY)
global uniform vec2 r4_tex_uv_course; // the course's (Settings.tex_uv, OPTIONS > Fixes sliders; TEX_UV_COURSE its default)
global uniform vec2 r4_tex_uv_lights; // the car lights' without a model's own (ps1_light)
global uniform bool r4_tex_course;    // OPTIONS > Fixes: "Course textures shift" (RenderFixes tex_course)
global uniform bool r4_tex_body;      // "Car textures shift" (tex_body): the bodies and the shadows' mask
global uniform bool r4_tex_lights;    // "Car lights textures shift" (tex_lights)
global uniform bool r4_tex_rect;      // "Polygons on their own texels" (tex_rect)

// the bodies' shift, or none with their fix off
vec2 body_shift() {
	return r4_tex_body ? r4_tex_uv_body : vec2(0.0);
}

ivec2 shifted_texel(vec2 uv, vec4 rect, vec2 shift) {
	ivec2 k = clamp(ivec2(floor(uv * 256.0 + shift)), ivec2(0), ivec2(255));
	if (r4_tex_rect && rect.w >= 512.0) {
		ivec2 lo = ivec2(floor(rect.xy));
		ivec2 hi = ivec2(ceil(rect.zw - vec2(0.0, 512.0))) - ivec2(shift.x > 0.0 ? 0 : 1, shift.y > 0.0 ? 0 : 1);
		k = clamp(k, lo, max(lo, hi));
	}
	return k;
}

// a player's own sticker's texel (ps1_car.gdshaderinc sticker): the decal square's UVs 0..63 of the page over the
// picture's `size`, no shift
ivec2 sticker_texel(vec2 uv, ivec2 size) {
	return clamp(ivec2(floor(clamp(uv * (256.0 / 63.0), 0.0, 1.0) * vec2(size))), ivec2(0), size - 1);
}

ivec2 game_texel(vec2 uv, vec4 rect) {
	return shifted_texel(uv, rect, r4_tex_course ? r4_tex_uv_course : vec2(0.0));
}
