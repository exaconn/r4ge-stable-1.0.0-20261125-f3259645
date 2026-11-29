// Body of the course polygon shaders (ps1_course.gdshader and its stencil variants _occ / _hid).
#include "ot_bias.gdshaderinc"
#ifdef NEAR_WALL_TEST
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest;
#endif

uniform sampler2D page : source_color, filter_nearest, repeat_disable;
uniform bool textured = true;
// texture window in 8-texel units: mask x, mask y, offset x, offset y
uniform ivec4 window = ivec4(0);
// `paged` (Race.add_chunks, the course's polygons merged by shader, a few surfaces a chunk): the texture pages of
// the course in one array, `pages` (Race._course_pages), each vertex carrying its material's in CUSTOM2: x the
// page's layer (-1 untextured), y the texture window (bits 0-4 mask x, 5-9 mask y, 10-14 offset x, 15-19 offset y),
// z the debug view's id; `page`, `textured`, `window` and `debug_id` then unused
uniform bool paged = false;
uniform sampler2DArray pages : source_color, filter_nearest, repeat_disable;
varying flat vec3 page_info;
// billboard 1, course sprites (types 12/19): VERTEX is the sprite origin, CUSTOM0.xyz its PS1 local offset (x right,
// y down, z forward, geometry units), turned with the camera yaw only like the game's RotZ * RotX billboard matrix.
// billboard 2, actor sprites (0x8001a524 / 0x8001afb0): VERTEX is the quad centre, CUSTOM0.xyz an offset already in
// view space (Godot axes, metres) added after the view transform, so the quad faces the screen.
uniform int billboard = 0;
// chase / blinking lights of the actors (0x8001a524, 0x8001a8d4, 0x8001afb0): the modulation colour is replaced by
// anim_tab[(anim_frame * anim_dir + anim_phase * phase + anim_add) & anim_mask], phase = CUSTOM0.w
// (polygon byte +0x18)
uniform bool animated = false;
uniform float anim_tab[64];
uniform int anim_frame = 0;
uniform int anim_dir = 1;
uniform int anim_phase = 1;
uniform int anim_add = 0;
uniform int anim_mask = 63;

// debug view (F2 in race / --matid): flat colour encoding the material id, 16 exact sRGB levels per channel
uniform int debug_id = 0;
global uniform bool r4_matid;
// each material's own textures shift (F9 in a race: TexShiftPanel), a texel per debug id (x = id & 63, y = id >> 6):
// rg the shift in texels, b 0.5 when it has one (else the course's, r4_tex_uv_course)
global uniform sampler2D r4_mat_shift;

varying vec3 lamp_p;   // this fragment's world position
varying vec3 colour;   // vertex colour after DPCT
// texel rectangle of the triangle (umin, vmin, umax, vmax + 512; R4Mesh uv_rects), w < 512 when the mesh has none:
// the PS1 samples a polygon from its min UV up to max - 1; clamping keeps the MSAA edge pixels (shaded outside the
// triangle) on the polygon's own texels. flat: interpolated, even a constant comes back as 63.9999 for 64 (and
// floor() then picks the neighbouring texel row)
varying flat vec4 uv_rect;

void vertex() {
	vec3 c = COLOR.rgb;
	uv_rect = CUSTOM1;
	page_info = paged ? CUSTOM2.xyz : vec3(0.0);
	if (animated) {
		int i = (anim_frame * anim_dir + anim_phase * int(CUSTOM0.w) + anim_add) & anim_mask;
		c = vec3(anim_tab[i]);
	}
	if (billboard == 2) {
		vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		v.xyz += CUSTOM0.xyz;
		POSITION = ot_clip_step(v.xyz, mat4(1.0), PROJECTION_MATRIX, COLOR.a, OT_BIAS_COURSE);
		colour = mix(c, r4_far, depth_cue(v.xyz, mat4(1.0)));
	} else {
		bool too_big = false;
		if (billboard == 1) {
			// the PS1 GPU drops a primitive wider than 1023 or taller than 511 screen pixels (320 x 240, H = 290 x
			// r4_cue_scale): a sprite right before the camera, more so under a TV camera's zoom, is not drawn at all
			// (CUSTOM0.w: max(width / 1024, height / 512) of its quad, Race._billboards)
			float zv = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
			float px = CUSTOM0.w * length(MODEL_MATRIX[0].xyz) * 290.0 * max(r4_cue_scale, 0.01);
			too_big = CUSTOM0.w > 0.0 && px >= zv;
			vec3 r = INV_VIEW_MATRIX[0].xyz;
			vec3 f = -INV_VIEW_MATRIX[2].xyz;
			r = normalize(vec3(r.x, 0.0, r.z) + vec3(1e-6, 0.0, 0.0));
			f = normalize(vec3(f.x, 0.0, f.z) + vec3(0.0, 0.0, 1e-6));
			VERTEX += r * CUSTOM0.x - vec3(0.0, 1.0, 0.0) * CUSTOM0.y + f * CUSTOM0.z;
		}
		POSITION = ot_clip_flat(VERTEX, NORMAL, MODELVIEW_MATRIX, PROJECTION_MATRIX, COLOR.a, OT_BIAS_COURSE);
		if (too_big) {
			POSITION = vec4(2.0, 2.0, 2.0, 1.0);   // outside the view: the triangle is dropped
		}
		colour = mix(c, r4_far, depth_cue(VERTEX, MODELVIEW_MATRIX));
	}
	lamp_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
#ifdef AFTER_WALLS
	ALPHA = 1.0;
#endif
#ifdef NEAR_WALL_TEST
	// over a crossed wall: the wall stays on top only when it is close behind this fragment (the hillside's own
	// crossing); a wall far behind is hidden by the hillside as usual (ps1_course_hid_far.gdshader)
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(scene_depth, SCREEN_UV).r, 1.0);
	float d = -VERTEX.z;
	if (-sv.z / sv.w - d < max(NEAR_WALL_MIN, NEAR_WALL_REL * d)) {
		discard;
	}
#endif
	// textured: texel * colour / 0x80; untextured: the colour itself
	vec3 shade = pow(max(colour * 2.0, 0.0), vec3(2.2));
	vec3 beam = course_light(lamp_p) * LAMP_POWER;
	shade += beam;
	int did = paged ? int(page_info.z + 0.5) : debug_id;
	bool has_page = paged ? page_info.x >= 0.0 : textured;
	if (has_page) {
		ivec4 win = window;
		if (paged) {
			int w = int(page_info.y + 0.5);
			win = ivec4(w & 31, (w >> 5) & 31, (w >> 10) & 31, (w >> 15) & 31);
		}
		vec4 own = did > 0 ? texelFetch(r4_mat_shift, ivec2(did & 63, did >> 6), 0) : vec4(0.0);
		vec2 shift = abs(own.b - 0.5) < 0.01 ? own.rg : r4_tex_uv_course;
		ivec2 t = shifted_texel(UV, uv_rect, r4_tex_course ? shift : vec2(0.0));
		t.x = (t.x & ~(win.x * 8)) | ((win.z & win.x) * 8);
		t.y = (t.y & ~(win.y * 8)) | ((win.w & win.y) * 8);
		vec4 c = paged ? texelFetch(pages, ivec3(t, int(page_info.x + 0.5)), 0) : texelFetch(page, t, 0);
		if (c.a < 0.5) {
			discard;
		}
		ALBEDO = c.rgb * shade;
	} else {
		ALBEDO = pow(max(colour, 0.0), vec3(2.2)) + beam * 0.25;
	}
	// the helicopters' searchlight spots on the ground (ActorEffects._searchlight, the game's own spot, drawn here on
	// the surfaces facing up rather than as its polygons: they floated over the road and showed through the cars)
	float glow = spots_glow(lamp_p);
	// (the derivatives outside the branch: undefined where only some pixels of a 2 x 2 quad take it, the spot's rim)
	vec3 dx = dFdx(lamp_p);
	vec3 dy = dFdy(lamp_p);
	if (glow > 0.0) {
		vec3 up = normalize(cross(dx, dy));
		glow *= smoothstep(0.6, 0.85, abs(up.y));
		ALBEDO = pow(pow(max(ALBEDO, 0.0), vec3(1.0 / 2.2)) + SPOT_COLOUR * glow, vec3(2.2));
	}
	if (r4_matid && did > 0) {
		vec3 k = vec3(float(did & 15), float((did >> 4) & 15), float((did >> 8) & 15)) / 15.0;
		// sRGB -> linear, so the screen shows exactly k (decoded by Race.matid_at)
		ALBEDO = mix(k / 12.92, pow((k + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), k));
	}
#ifdef BACK_DEPTH
	// both sides drawn (Race._sided's twins): a face seen from behind a hair further (reversed Z: smaller), so the
	// face seen from the front wins where two faces back to back lie on each other: no flicker
	DEPTH = FRONT_FACING ? FRAGCOORD.z : FRAGCOORD.z * BACK_DEPTH;
#endif
}
