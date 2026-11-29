// The PS1 draws without a depth buffer: primitives are sorted in an ordering table by depth + a per-polygon signed
// bias (course flags word, car record byte), which is how road markings sit on the road and decals on the cars.
// Here the bias (vertex colour alpha, two's complement byte) becomes a small depth offset: the view-space position
// is scaled along the view ray for its depth alone (ot_depth_only: the projection on screen and the perspective of the
// UVs unchanged), larger bias = farther, like a larger OT index:
// 1e-4 of the distance per unit, at least OT_BIAS_MIN metres near the camera (the road lines of the courses lie up
// to 3 cm under the road plates, 5 to 20 bias units in front of them: a relative step alone let them through).
// The course scenery takes 3 cm (OT_BIAS_COURSE): on WONDERHILL / HEAVEN AND HELL the hillsides (bias 40-70) go up to
// 1 m through the walls (bias 2-10) seen at a grazing angle, which the game's whole-polygon sort draws behind.
const float OT_BIAS = 1.0e-4;
const float OT_BIAS_MIN = 0.012;
const float OT_BIAS_COURSE = 0.03;

// The vertex at view position `v`, its depth that of the point `k` times along its ray: the clip position of `v`
// itself (its x, y and w: the perspective the UVs and colours are interpolated with) and the biased point's depth
// (z / w). Moving the vertex itself along the ray changed each vertex's w by its own factor: the UVs slid and bent
// across a polygon seen close (the road under the hood view).
vec4 ot_depth_only(vec4 v, float k, mat4 projection) {
	vec4 p = projection * v;
	vec4 q = projection * vec4(v.xyz * k, 1.0);
	p.z = q.z / q.w * p.w;
	return p;
}

vec4 ot_clip_step(vec3 vertex, mat4 modelview, mat4 projection, float alpha, float min_step) {
	float b = floor(alpha * 255.0 + 0.5);
	if (b > 127.5) {
		b -= 256.0;
	}
	vec4 v = modelview * vec4(vertex, 1.0);
	float d = max(length(v.xyz), 1e-4);
	return ot_depth_only(v, max(d + b * max(OT_BIAS * d, min_step), 0.05) / d, projection);
}

// The course's flat polygons (the road, its lines): seen at a grazing angle (the hood view, 1 m over the road) a step
// along the ray lowers them by almost nothing, and the lines 3 cm under the road plates flicker through them. There the
// bias lowers the polygon's plane instead, OT_BIAS_FLAT metres per unit (5 units: 4 cm), for the depth only: the ray's
// step grows as the view grazes. `normal`: the triangle's (model space; meshes without normals, or walls, are not flat).
const float OT_BIAS_FLAT = 0.008;

vec4 ot_clip_flat(vec3 vertex, vec3 normal, mat4 modelview, mat4 projection, float alpha, float min_step) {
	float b = floor(alpha * 255.0 + 0.5);
	if (b > 127.5) {
		b -= 256.0;
	}
	vec4 v = modelview * vec4(vertex, 1.0);
	float d = max(length(v.xyz), 1e-4);
	float s = b * max(OT_BIAS * d, min_step);
	if (abs(normal.y) > 0.9) {
		float h = abs(dot(normalize(mat3(modelview) * normal), v.xyz));
		float flat_step = d * clamp(b * OT_BIAS_FLAT / max(h, 0.3), -0.5, 0.5);
		s = abs(flat_step) > abs(s) ? flat_step : s;
	}
	return ot_depth_only(v, max(d + s, 0.05) / d, projection);
}

vec4 ot_clip(vec3 vertex, mat4 modelview, mat4 projection, float alpha) {
	return ot_clip_step(vertex, modelview, projection, alpha, OT_BIAS_MIN);
}

// Depth cueing of every course and car renderer (DPCT after RTPT): colours move toward the course's far colour
// (SetFarColor, global r4_far = rgb / 255) by IR0 = clamp(5120 - 102395520 / SZ, 0, 4096) / 4096, the DQA / DQB
// of FUN_80090770(20000, 0x122); SZ is the view depth in render units (0.005 m), so 100 m clear, 500 m full.
// The GTE computes IR0 = DQB + DQA * H / SZ with the current projection H: the zoomed cameras of the intro and the
// replay (H up to 1340) push the fog back by H / 290 (global r4_cue_scale).
// OPTIONS > Fixes "Fog distance" (Settings fixes/fog_distance_m, not in the game): the fog pushed back by
// r4_fog_scale = metres / 500 (1: the game's, whole at 500 m); 0: off (no depth cueing).
global uniform vec3 r4_far;
global uniform float r4_cue_scale;
global uniform float r4_fog_scale;

float depth_cue(vec3 vertex, mat4 modelview) {
	if (r4_fog_scale <= 0.0) {
		return 0.0;
	}
	float sz = max(-(modelview * vec4(vertex, 1.0)).z / 0.005, 1.0);
	return clamp(5120.0 - 102395520.0 * max(r4_cue_scale, 0.01) * max(r4_fog_scale, 0.1) / sz, 0.0, 4096.0) / 4096.0;
}

#include "game_texel.gdshaderinc"

// the car bodies, the wheels (ps1_car_wheel.gdshader: WHEEL_FACE) and the course: game_texel, each its own shift;
// the bodies' the setting's (OPTIONS > Fixes, Settings "fixes/body_uv_x" / "_y")
ivec2 car_texel(vec2 uv, vec4 rect) {
#ifdef WHEEL_FACE
	return shifted_texel(uv, rect, TEX_UV_WHEEL);
#else
	return shifted_texel(uv, rect, body_shift());
#endif
}

// the same with the car model's own shift (`model`: the instance uniform tex_shift, CarView.apply_tex_model; x < -99
// none: r4_tex_uv_body)
ivec2 car_texel_m(vec2 uv, vec4 rect, vec2 model) {
#ifdef WHEEL_FACE
	return shifted_texel(uv, rect, TEX_UV_WHEEL);
#else
	return shifted_texel(uv, rect, r4_tex_body ? (model.x > -99.0 ? model : r4_tex_uv_body) : vec2(0.0));
#endif
}

ivec2 psx_texel(vec2 uv, vec4 rect) {
	return game_texel(uv, rect);
}

// The headlights lighting the course and the cars (Race._update_lamps, not in the game): a beam from each headlight, 2 per car for 8
// cars: xyz where the lamp is (world), w its level, the car's heading in r4_lampN_dir. Low on the course: it does not rise
// above its lamp's height (the cars: `up_max`, their bodies stand above it); falling off with the distance.
global uniform vec4 r4_lamp0;
global uniform vec4 r4_lamp1;
global uniform vec4 r4_lamp2;
global uniform vec4 r4_lamp3;
global uniform vec4 r4_lamp4;
global uniform vec4 r4_lamp5;
global uniform vec4 r4_lamp6;
global uniform vec4 r4_lamp7;
global uniform vec4 r4_lamp8;
global uniform vec4 r4_lamp9;
global uniform vec4 r4_lamp10;
global uniform vec4 r4_lamp11;
global uniform vec4 r4_lamp12;
global uniform vec4 r4_lamp13;
global uniform vec4 r4_lamp14;
global uniform vec4 r4_lamp15;
global uniform vec3 r4_lamp0_dir;
global uniform vec3 r4_lamp1_dir;
global uniform vec3 r4_lamp2_dir;
global uniform vec3 r4_lamp3_dir;
global uniform vec3 r4_lamp4_dir;
global uniform vec3 r4_lamp5_dir;
global uniform vec3 r4_lamp6_dir;
global uniform vec3 r4_lamp7_dir;
// each car's headlight colour: its flares' (light_rgbc, Race._update_lamps), brightest channel 1, in screen terms
// (192 192 128 on most cars: cream; 128 128 128 white; 128 160 192 bluish)
global uniform vec3 r4_lamp0_col;
global uniform vec3 r4_lamp1_col;
global uniform vec3 r4_lamp2_col;
global uniform vec3 r4_lamp3_col;
global uniform vec3 r4_lamp4_col;
global uniform vec3 r4_lamp5_col;
global uniform vec3 r4_lamp6_col;
global uniform vec3 r4_lamp7_col;
const float LAMP_POWER = 0.32;      // on the course
const float LAMP_POWER_CAR = 0.16;  // on the cars: lower, on the faces turned to the lamp only, at most one beam's worth
const float LAMP_RANGE = 12.0;     // metres: half the light there
const float LAMP_END = 32.0;       // metres: no light at all beyond (LAMP_END - 10 m: fading out)
const float LAMP_TILT = 0.012;     // the beam aimed this much (rise per metre) below the car's heading
const float LAMP_UP_COURSE = 0.03;
const float LAMP_UP_CAR = 0.22;

float lamp_beam(vec3 p, vec4 lamp, vec3 f, float up_max) {
	if (lamp.w <= 0.0) {
		return 0.0;
	}
	vec3 to = p - lamp.xyz;
	float z = dot(to, f);
	if (z < 0.3 || z >= LAMP_END) {   // (none beyond LAMP_END: the fall-off's smoothstep is 0 there)
		return 0.0;
	}
	vec3 r = normalize(cross(f, vec3(0.0, 1.0, 0.0)));
	vec3 u = cross(r, f);
	float side = abs(dot(to, r)) / z;
	float up = dot(to, u) / z + LAMP_TILT;
	float cone = smoothstep(0.5, 0.16, side) * smoothstep(up_max, up_max - 0.04, up) * smoothstep(-0.4, -0.12, up);
	return lamp.w * cone * smoothstep(0.3, 3.0, z) * smoothstep(LAMP_END, LAMP_END - 10.0, z)
			/ (1.0 + z * z / (LAMP_RANGE * LAMP_RANGE));
}

// The helicopters' searchlights (ActorEffects._searchlight, not in the game, which only adds its light planes and
// spot): xyz the lamp, w its level; dir: xyz where it points, w the tangent of its half angle (to the spot's rim).
global uniform vec4 r4_spot0;
global uniform vec4 r4_spot1;
global uniform vec4 r4_spot0_dir;
global uniform vec4 r4_spot1_dir;
const float SPOT_POWER = 0.3;
// on the cars (spots_on_car): its own power, not under the headlights' cap (LAMP_POWER_CAR, one beam's worth: the
// searchlight gave the bodies half the road's light), and a part on every face (SPOT_WRAP), the sides too, not only
// the faces turned up to it
const float SPOT_POWER_CAR = 0.32;
const float SPOT_WRAP = 0.35;
const vec3 SPOT_COLOUR = vec3(1.0, 1.0, 0.75);   // its light planes' (f, f, f * 3 / 4)

float spot_beam(vec3 p, vec4 s, vec4 d) {
	if (s.w <= 0.0) {
		return 0.0;
	}
	vec3 to = p - s.xyz;
	float z = dot(to, d.xyz);
	if (z < 0.5) {
		return 0.0;
	}
	float side = length(to - d.xyz * z) / z;
	return s.w * smoothstep(d.w, d.w * 0.55, side);
}

// the game's spot on the ground (added on the screen's colours, as the PS1): its centre (f + 5) / 255, half that
// half way out, nothing at the rim (the cone's edge): level x 50 / 255 x (1 - out / rim)
float spot_glow(vec3 p, vec4 s, vec4 d) {
	if (s.w <= 0.0) {
		return 0.0;
	}
	vec3 to = p - s.xyz;
	float z = dot(to, d.xyz);
	if (z < 0.5) {
		return 0.0;
	}
	float side = length(to - d.xyz * z) / z;
	return s.w * (50.0 / 255.0) * clamp(1.0 - side / max(d.w, 1e-4), 0.0, 1.0);
}

float spots_glow(vec3 p) {
	return spot_glow(p, r4_spot0, r4_spot0_dir) + spot_glow(p, r4_spot1, r4_spot1_dir);
}

vec3 spots_at(vec3 p) {
	return SPOT_COLOUR * (spot_beam(p, r4_spot0, r4_spot0_dir) + spot_beam(p, r4_spot1, r4_spot1_dir));
}

// in screen terms (the course shader brings them to linear: course_light)
vec3 lamps_at(vec3 p, float up_max) {
	return r4_lamp0_col * (lamp_beam(p, r4_lamp0, r4_lamp0_dir, up_max) + lamp_beam(p, r4_lamp1, r4_lamp0_dir, up_max))
			+ r4_lamp1_col * (lamp_beam(p, r4_lamp2, r4_lamp1_dir, up_max) + lamp_beam(p, r4_lamp3, r4_lamp1_dir, up_max))
			+ r4_lamp2_col * (lamp_beam(p, r4_lamp4, r4_lamp2_dir, up_max) + lamp_beam(p, r4_lamp5, r4_lamp2_dir, up_max))
			+ r4_lamp3_col * (lamp_beam(p, r4_lamp6, r4_lamp3_dir, up_max) + lamp_beam(p, r4_lamp7, r4_lamp3_dir, up_max))
			+ r4_lamp4_col * (lamp_beam(p, r4_lamp8, r4_lamp4_dir, up_max) + lamp_beam(p, r4_lamp9, r4_lamp4_dir, up_max))
			+ r4_lamp5_col * (lamp_beam(p, r4_lamp10, r4_lamp5_dir, up_max) + lamp_beam(p, r4_lamp11, r4_lamp5_dir, up_max))
			+ r4_lamp6_col * (lamp_beam(p, r4_lamp12, r4_lamp6_dir, up_max) + lamp_beam(p, r4_lamp13, r4_lamp6_dir, up_max))
			+ r4_lamp7_col * (lamp_beam(p, r4_lamp14, r4_lamp7_dir, up_max) + lamp_beam(p, r4_lamp15, r4_lamp7_dir, up_max));
}

// The tail lights' glow on the course (Race._update_lamps, not in the game): a faint red, diffuse, no beam: from the
// middle of each lit car's tail lights (xyz, w its level: the tail lights' intensity, brighter braking), behind the
// car only (its heading r4_lampN_dir), falling off within a few metres.
global uniform vec4 r4_tail0;
global uniform vec4 r4_tail1;
global uniform vec4 r4_tail2;
global uniform vec4 r4_tail3;
global uniform vec4 r4_tail4;
global uniform vec4 r4_tail5;
global uniform vec4 r4_tail6;
global uniform vec4 r4_tail7;
const vec3 TAIL_COLOUR = vec3(1.0, 0.1, 0.06);
const float TAIL_POWER = 0.3;     // against LAMP_POWER
const float TAIL_RANGE = 2.2;      // metres: half the light there
const float TAIL_END = 9.0;        // metres: none beyond
const float TAIL_BACK = 1.0;       // metres: the glow's middle that far behind the tail lights

// the glow at p; `from`: how far behind the glow's middle p must be to get it (the cars: well behind, so that a car's
// own tail never lights its own body)
float tail_glow(vec3 p, vec4 t, vec3 f, float from) {
	if (t.w <= 0.0) {
		return 0.0;
	}
	vec3 to = p - (t.xyz - f * TAIL_BACK);
	float d = length(to);
	if (d >= TAIL_END) {   // (the fall-off's smoothstep is 0 there)
		return 0.0;
	}
	float back = dot(to, -f) / max(d, 1e-3);
	return t.w * smoothstep(from, from + 0.75, back) * smoothstep(0.6, -0.2, to.y) * smoothstep(TAIL_END, TAIL_END * 0.5, d)
			/ (1.0 + d * d / (TAIL_RANGE * TAIL_RANGE));
}

vec3 tails_at(vec3 p) {
	return TAIL_COLOUR * (tail_glow(p, r4_tail0, r4_lamp0_dir, -0.35) + tail_glow(p, r4_tail1, r4_lamp1_dir, -0.35)
			+ tail_glow(p, r4_tail2, r4_lamp2_dir, -0.35) + tail_glow(p, r4_tail3, r4_lamp3_dir, -0.35)
			+ tail_glow(p, r4_tail4, r4_lamp4_dir, -0.35) + tail_glow(p, r4_tail5, r4_lamp5_dir, -0.35)
			+ tail_glow(p, r4_tail6, r4_lamp6_dir, -0.35) + tail_glow(p, r4_tail7, r4_lamp7_dir, -0.35));
}

// a car's face: the glow by how much the face (world normal n) turns to the glow's middle
float tail_face(vec3 p, vec3 n, vec4 t, vec3 f) {
	float g = tail_glow(p, t, f, 0.1);
	return g > 0.0 ? g * max(dot(n, normalize(t.xyz - f * TAIL_BACK - p)), 0.0) : 0.0;
}

// the headlights and searchlights on the course, in LAMP_POWER units, linear (a channel's hue as the screen shows it)
vec3 course_light(vec3 p) {
	vec3 l = lamps_at(p, LAMP_UP_COURSE) + spots_at(p) * (SPOT_POWER / LAMP_POWER) + tails_at(p) * (TAIL_POWER / LAMP_POWER);
	float m = max(l.r, max(l.g, l.b));
	return m > 0.0 ? m * pow(l / m, vec3(2.2)) : vec3(0.0);
}

// a car's face: each beam by how much the face (world normal n) turns to its lamp, the sum capped at 1
float lamp_face(vec3 p, vec3 n, vec4 lamp, vec3 f, float up_max) {
	float b = lamp_beam(p, lamp, f, up_max);
	return b > 0.0 ? b * max(dot(n, normalize(lamp.xyz - p)), 0.0) : 0.0;
}

// the headlights and tail lights on a car's face (in LAMP_POWER_CAR units), at most one beam's worth (the searchlights:
// spots_on_car)
vec3 lamps_on_car(vec3 p, vec3 n) {
	float up = LAMP_UP_CAR;
	vec3 l = r4_lamp0_col * (lamp_face(p, n, r4_lamp0, r4_lamp0_dir, up) + lamp_face(p, n, r4_lamp1, r4_lamp0_dir, up))
			+ r4_lamp1_col * (lamp_face(p, n, r4_lamp2, r4_lamp1_dir, up) + lamp_face(p, n, r4_lamp3, r4_lamp1_dir, up))
			+ r4_lamp2_col * (lamp_face(p, n, r4_lamp4, r4_lamp2_dir, up) + lamp_face(p, n, r4_lamp5, r4_lamp2_dir, up))
			+ r4_lamp3_col * (lamp_face(p, n, r4_lamp6, r4_lamp3_dir, up) + lamp_face(p, n, r4_lamp7, r4_lamp3_dir, up))
			+ r4_lamp4_col * (lamp_face(p, n, r4_lamp8, r4_lamp4_dir, up) + lamp_face(p, n, r4_lamp9, r4_lamp4_dir, up))
			+ r4_lamp5_col * (lamp_face(p, n, r4_lamp10, r4_lamp5_dir, up) + lamp_face(p, n, r4_lamp11, r4_lamp5_dir, up))
			+ r4_lamp6_col * (lamp_face(p, n, r4_lamp12, r4_lamp6_dir, up) + lamp_face(p, n, r4_lamp13, r4_lamp6_dir, up))
			+ r4_lamp7_col * (lamp_face(p, n, r4_lamp14, r4_lamp7_dir, up) + lamp_face(p, n, r4_lamp15, r4_lamp7_dir, up))
			+ TAIL_COLOUR * (TAIL_POWER / LAMP_POWER)
			* (tail_face(p, n, r4_tail0, r4_lamp0_dir) + tail_face(p, n, r4_tail1, r4_lamp1_dir)
			+ tail_face(p, n, r4_tail2, r4_lamp2_dir) + tail_face(p, n, r4_tail3, r4_lamp3_dir)
			+ tail_face(p, n, r4_tail4, r4_lamp4_dir) + tail_face(p, n, r4_tail5, r4_lamp5_dir)
			+ tail_face(p, n, r4_tail6, r4_lamp6_dir) + tail_face(p, n, r4_tail7, r4_lamp7_dir));
	return l / max(1.0, max(l.r, max(l.g, l.b)));
}

// the helicopters' searchlights on a car's face (in SPOT_POWER_CAR units): SPOT_WRAP of it on every face, the rest by
// how much the face turns up to the lamp
vec3 spots_on_car(vec3 p, vec3 n) {
	return SPOT_COLOUR * (spot_beam(p, r4_spot0, r4_spot0_dir) * mix(SPOT_WRAP, 1.0, max(dot(n, -r4_spot0_dir.xyz), 0.0))
			+ spot_beam(p, r4_spot1, r4_spot1_dir) * mix(SPOT_WRAP, 1.0, max(dot(n, -r4_spot1_dir.xyz), 0.0)));
}
