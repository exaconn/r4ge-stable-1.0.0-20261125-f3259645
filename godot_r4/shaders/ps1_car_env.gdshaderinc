// Body of ps1_car_env.gdshader and ps1_car_env_local.gdshader (see the first).
#include "ot_bias.gdshaderinc"

uniform float f0 = 0.25;          // reflectance facing the camera
// quads of mask flag 3 (surfaces envc_): the pass stays on the body quad's own opaque texels (body_page); flag 1
// (env_): over the whole quad (see tools/godot_export.py export_car_mesh)
uniform bool cut = false;
uniform sampler2D body_page : filter_nearest, repeat_disable;
// over a sticker (CarView._build_stickers, `cut`): a player's own picture instead of the page (ps1_car.gdshaderinc)
uniform sampler2D sticker : filter_nearest, repeat_disable;
uniform bool sticker_on = false;
// texel rectangle of the triangle (as in ps1_car.gdshader): the MSAA edge samples of a polygon seen edge on are
// shaded outside it, where the extrapolated UV would find an opaque texel and draw a thin dashed line
// the car model's own textures shift (OPTIONS > Fixes, this model only: CarView.apply_tex_model), x < -99 none
instance uniform vec2 tex_shift = vec2(-100.0);
varying flat vec4 uv_rect;
uniform float strength = 1.6;
uniform float key_lo = 0.30;      // brightness / saturation from which a reflected colour starts to show
uniform float key_hi = 0.75;      // ... and is shown in full
uniform float adapt = 1.0;        // key raised by this x the mean brightness around the car
uniform float day_dim = 2.0;      // pass divided by 1 + this x the mean brightness
uniform float f_max = 0.6;        // Fresnel at grazing angles (the flanks)
// radius of the cube map cone (radians; cube_blurred: the centre and 4 directions round it): 0, the default, one
// sample (the faces' bilinear filter softens enough); above about a texel of a face (90 degrees /
// CarReflections.size: 0.0123 at 128) a small bright object comes out 5 times (0.1: 8 texels apart at 128)
uniform float blur = 0.0;
// 1 while the game shows the pass (Race: intro, replay, or the menu option)
global uniform float r4_env;
// the cube map's faces: CarReflections' (the global samplers), or this material's own (LOCAL_CUBE: the VS BATTLE's
// second player, VsRace's second CarReflections)
#ifdef LOCAL_CUBE
uniform sampler2D r4_cube0 : source_color, filter_linear, repeat_disable;
uniform sampler2D r4_cube1 : source_color, filter_linear, repeat_disable;
uniform sampler2D r4_cube2 : source_color, filter_linear, repeat_disable;
uniform sampler2D r4_cube3 : source_color, filter_linear, repeat_disable;
uniform sampler2D r4_cube4 : source_color, filter_linear, repeat_disable;
uniform sampler2D r4_cube5 : source_color, filter_linear, repeat_disable;
uniform vec3 r4_cube_centre;
#else
global uniform sampler2D r4_cube0 : source_color, filter_linear, repeat_disable;
global uniform sampler2D r4_cube1 : source_color, filter_linear, repeat_disable;
global uniform sampler2D r4_cube2 : source_color, filter_linear, repeat_disable;
global uniform sampler2D r4_cube3 : source_color, filter_linear, repeat_disable;
global uniform sampler2D r4_cube4 : source_color, filter_linear, repeat_disable;
global uniform sampler2D r4_cube5 : source_color, filter_linear, repeat_disable;
global uniform vec3 r4_cube_centre;   // where the faces were rendered from (world)
#endif
// OPTIONS > Video, bilinear filtering of the reflections off: each face's nearest texel (the samplers stay linear: a
// texel's centre gives that texel alone)
global uniform bool r4_cube_nearest;
// the faces' alpha: 1 - d / (d + CUBE_DEPTH_K), d the distance (m) of what each texel shows (cube_depth.gdshader)
const float CUBE_DEPTH_K = 8.0;
const int PARALLAX_STEPS = 3;
const float CAR_BIAS0 = -18.0;
const float CAR_STEP_MAX = 0.03;

varying vec3 view_normal;
varying float cue;
varying float amb;   // surroundings()
varying vec3 vpos;   // view-space position as drawn (with the ordering-table step)

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// how much of a reflected colour shows: bright or strongly coloured only, above `lift` (the surroundings)
float keyed(vec3 c, float lift) {
	float hi = max(c.r, max(c.g, c.b));
	float sat = hi - min(c.r, min(c.g, c.b));
	return smoothstep(key_lo + lift, key_hi + lift, max(luma(c), sat * smoothstep(0.1, 0.4, hi)));
}

vec3 key(vec3 c, float lift) {
	return c * keyed(c, lift);
}

// CarReflections.FACES: look direction f, up u, right = f x u; uv from the direction d (world)
vec4 cube_face(vec3 d, vec3 f, vec3 u, int k) {
	vec3 r = cross(f, u);
	float z = dot(d, f);
	vec2 uv = vec2(dot(d, r) / z, -dot(d, u) / z) * 0.5 + 0.5;
	uv = clamp(uv, vec2(0.002), vec2(0.998));
	if (r4_cube_nearest) {
		vec2 s = vec2(textureSize(r4_cube0, 0));
		uv = (floor(uv * s) + 0.5) / s;
	}
	if (k == 0) return textureLod(r4_cube0, uv, 0.0);
	if (k == 1) return textureLod(r4_cube1, uv, 0.0);
	if (k == 2) return textureLod(r4_cube2, uv, 0.0);
	if (k == 3) return textureLod(r4_cube3, uv, 0.0);
	if (k == 4) return textureLod(r4_cube4, uv, 0.0);
	return textureLod(r4_cube5, uv, 0.0);
}

// the cube's texel in the direction d (world): its colour, its alpha the distance (cube_depth.gdshader)
vec4 cube4(vec3 d) {
	vec3 a = abs(d);
	if (a.x >= a.y && a.x >= a.z) {
		return d.x > 0.0 ? cube_face(d, vec3(1, 0, 0), vec3(0, 1, 0), 0) : cube_face(d, vec3(-1, 0, 0), vec3(0, 1, 0), 1);
	}
	if (a.y >= a.z) {
		return d.y > 0.0 ? cube_face(d, vec3(0, 1, 0), vec3(0, 0, -1), 2) : cube_face(d, vec3(0, -1, 0), vec3(0, 0, 1), 3);
	}
	return d.z > 0.0 ? cube_face(d, vec3(0, 0, 1), vec3(0, 1, 0), 4) : cube_face(d, vec3(0, 0, -1), vec3(0, 1, 0), 5);
}

vec3 cube(vec3 d) {
	return cube4(d).rgb;
}

// Parallax: the faces are seen from r4_cube_centre, the panel at `p` is not (on the hood, 2 m ahead of it, a tunnel's
// wall 4 m away came out a good way off its place). The
// direction from the centre to where the ray from `p` along `r` (world) meets what the cube shows, by turns: the
// cube's distance that way, the point there taken back onto the ray, its direction from the centre.
vec3 parallax(vec3 p, vec3 r) {
	vec3 rel = p - r4_cube_centre;
	vec3 d = r;
	for (int i = 0; i < PARALLAX_STEPS; i++) {
		float a = cube4(d).a;
		float e = a > 0.995 ? 0.995 : clamp(1.0 - a, 0.0, 0.995);   // (alpha 1: no distance, an opaque face)
		float dist = CUBE_DEPTH_K * e / (1.0 - e);
		float t = max(dot(d * dist - rel, r), 0.0);
		d = normalize(rel + r * t);
	}
	return d;
}

// the cube map over a cone around d: the centre and 4 directions around it, each keyed
vec3 cube_blurred(vec3 d, float lift) {
	if (blur <= 0.0) {
		return key(cube(d), lift);
	}
	vec3 t = normalize(cross(abs(d.y) < 0.9 ? vec3(0, 1, 0) : vec3(1, 0, 0), d));
	vec3 bt = cross(d, t);
	vec3 sum = key(cube(d), lift) * 2.0;
	sum += key(cube(normalize(d + t * blur)), lift);
	sum += key(cube(normalize(d - t * blur)), lift);
	sum += key(cube(normalize(d + bt * blur)), lift);
	sum += key(cube(normalize(d - bt * blur)), lift);
	return sum / 6.0;
}

// mean brightness around the car (the daylight sky about 0.5, a tunnel near 0): 3 x 3 directions on each face. With
// the centres alone a single texel going from a tunnel's roof to the sky at its end moved the key of the whole pass,
// a panel's reflection of the sky coming and going from one frame to the next. The same for the whole car, so taken
// per vertex (vertex()).
float surroundings() {
	float s = 0.0;
	for (int i = 0; i < 6; i++) {
		int k = i / 2;
		for (int u = -1; u <= 1; u++) {
			for (int v = -1; v <= 1; v++) {
				vec3 d = vec3(0.0);
				d[k] = (i % 2 == 0) ? 1.0 : -1.0;
				d[(k + 1) % 3] = float(u) * 0.66;
				d[(k + 2) % 3] = float(v) * 0.66;
				s += luma(cube(normalize(d)));
			}
		}
	}
	return s / 54.0;
}

void vertex() {
	uv_rect = CUSTOM1;
	amb = r4_env < 0.5 ? 0.0 : surroundings();
	view_normal = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float b = floor(COLOR.a * 255.0 + 0.5);
	b -= b > 127.5 ? 256.0 : 0.0;
	float step = min(exp2(min(5.0, floor(max(-NODE_POSITION_VIEW.z, 0.0) / 0.005 / 128.0))) * 0.005, CAR_STEP_MAX);
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float l = max(length(v.xyz), 1e-4);
	// over the body quad it repeats: 2 mm nearer so the depth test keeps it on top
	// (the depth alone: ot_depth_only; the reflections read the moved position, as before)
	float k = max(l + (b - CAR_BIAS0) * step - 0.002, 0.05) / l;
	vpos = v.xyz * k;
	POSITION = ot_depth_only(v, k, PROJECTION_MATRIX);
	cue = depth_cue(VERTEX, MODELVIEW_MATRIX);
}

void fragment() {
	if (r4_env < 0.5 || dot(view_normal, VIEW) <= 0.0) {
		discard;
	}
	if (cut) {
		ivec2 k = car_texel_m(UV, uv_rect, tex_shift);
		if ((sticker_on ? texelFetch(sticker, sticker_texel(UV, textureSize(sticker, 0)), 0).a : texelFetch(body_page, k, 0).a) < 0.5) {
			discard;
		}
	}
	vec3 n = normalize(view_normal);
	vec3 r = reflect(normalize(vpos), n);
	float lift = amb * adapt;
	vec3 rw = normalize((INV_VIEW_MATRIX * vec4(r, 0.0)).xyz);
	vec3 env = cube_blurred(parallax((INV_VIEW_MATRIX * vec4(vpos, 1.0)).xyz, rw), lift);
	float fr = f0 + (f_max - f0) * pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 5.0);
	ALBEDO = env * fr * strength / (1.0 + amb * day_dim) * (1.0 - cue);
}
