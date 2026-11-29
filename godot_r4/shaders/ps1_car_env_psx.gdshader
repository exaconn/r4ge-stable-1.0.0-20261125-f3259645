// "PSX" reflections (menu option; ps1_car_env.gdshader is the modern pass): the RRO car renderer's own pass
// (FUN_80014464, on while FUN_80014a84 holds a page: the intro and the replay): every paintwork quad (POLY_GT4 with
// flags +30 & 3) is drawn a second time as a semi-transparent additive GT4 (code 0x3e, tpage 0x2a) textured from the
// course's reflection image (course_NNNN_env.png, CLUT 0x1feb) at u = 0xc0 + (view normal x >> 6),
// v = 0xc0 + (view normal y >> 6) (MVMVA of the normal by the camera * car rotation, PS1 view axes: y down),
// modulated by the same lit colours as the body (BK + LCM (LLM n)^4). Over the whole quad (mask flag 1) or its
// opaque texels only (flag 3, `cut`), and not over the wheels (stencil 2, as the modern pass). The vertex placement repeats
// ps1_car.gdshader's (car ordering-table step) so the pass lies on the body.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
stencil_mode read, compare_not_equal, 2;
#include "ot_bias.gdshaderinc"

uniform sampler2D page : filter_nearest, repeat_disable;   // course_NNNN_env.png (page 0x2a, CLUT 0x1feb)
uniform vec3 light0;
uniform vec3 light1;
uniform vec3 light2;
uniform mat3 lcm;
uniform vec3 bk;
// The cars (CarView.set_lighting): the same lighting per instance (GeometryInstance3D.set_instance_shader_parameter),
// set once a part each tick instead of on each of its 35-odd materials; when car_c0.w is 1 they replace the uniforms
// above. car_l0-2: light0-2 and bk's r, g, b in w; car_c0-2: lcm's columns.
// the car model's own textures shift (OPTIONS > Fixes, this model only: CarView.apply_tex_model), x < -99 none
instance uniform vec2 tex_shift = vec2(-100.0);
instance uniform vec4 car_l0;
instance uniform vec4 car_l1;
instance uniform vec4 car_l2;
instance uniform vec4 car_c0;
instance uniform vec3 car_c1;
instance uniform vec3 car_c2;
// quads of mask flag 3 (surfaces envc_): the pass stays on the body quad's own opaque texels (body_page); flag 1
// (env_): over the whole quad (see tools/godot_export.py export_car_mesh)
uniform bool cut = false;
uniform sampler2D body_page : filter_nearest, repeat_disable;
// over a sticker (CarView._build_stickers, `cut`): a player's own picture instead of the page (ps1_car.gdshaderinc)
uniform sampler2D sticker : filter_nearest, repeat_disable;
uniform bool sticker_on = false;
// texel rectangle of the triangle (as in ps1_car.gdshader): the MSAA edge samples of a polygon seen edge on are
// shaded outside it, where the extrapolated UV would find an opaque texel and draw a thin dashed line
varying flat vec4 uv_rect;
// 1 while the game shows the pass (Race: intro, replay, or the menu option)
global uniform float r4_env;
const float CAR_BIAS0 = -18.0;
const float CAR_STEP_MAX = 0.03;

varying vec3 shade;
varying float cue;
varying vec2 env_uv;

void vertex() {
	uv_rect = CUSTOM1;
	bool inst = car_c0.w > 0.5;
	vec3 l0 = inst ? car_l0.xyz : light0;
	vec3 l1 = inst ? car_l1.xyz : light1;
	vec3 l2 = inst ? car_l2.xyz : light2;
	vec3 d = clamp(vec3(dot(l0, NORMAL), dot(l1, NORMAL), dot(l2, NORMAL)), 0.0, 7.9997);
	d = min(d * d, 7.9997);
	d = min(d * d, 7.9997);
	shade = inst ? min(vec3(car_l0.w, car_l1.w, car_l2.w) + mat3(car_c0.xyz, car_c1, car_c2) * d, vec3(7.9997))
			: min(bk + lcm * d, vec3(7.9997));
	vec3 vn = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	env_uv = vec2(192.0 + 64.0 * vn.x, 192.0 - 64.0 * vn.y);
	float b = floor(COLOR.a * 255.0 + 0.5);
	b -= b > 127.5 ? 256.0 : 0.0;
	float step = min(exp2(min(5.0, floor(max(-NODE_POSITION_VIEW.z, 0.0) / 0.005 / 128.0))) * 0.005, CAR_STEP_MAX);
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float l = max(length(v.xyz), 1e-4);
	// over the body quad it repeats: 2 mm nearer so the depth test keeps it on top
	POSITION = ot_depth_only(v, max(l + (b - CAR_BIAS0) * step - 0.002, 0.05) / l, PROJECTION_MATRIX);
	cue = depth_cue(VERTEX, MODELVIEW_MATRIX);
}

void fragment() {
	// NCLIP-culled like the body quad
	if (r4_env < 0.5 || !FRONT_FACING) {
		discard;
	}
	if (cut) {
		ivec2 k = car_texel_m(UV, uv_rect, tex_shift);
		if ((sticker_on ? texelFetch(sticker, sticker_texel(UV, textureSize(sticker, 0)), 0).a : texelFetch(body_page, k, 0).a) < 0.5) {
			discard;
		}
	}
	vec4 t = texelFetch(page, clamp(ivec2(floor(env_uv)), ivec2(128), ivec2(255)), 0);
	if (t.a < 0.5) {
		discard;
	}
	vec3 c = t.rgb * min(shade, vec3(255.0 / 128.0)) * (1.0 - cue);
	// the PS1 adds in display space (B + F on the 5-bit framebuffer), Godot in linear: over a mid-dark body (the
	// paintwork it covers) adding c^1.4 gives about the display-space sum (c^2.2 would leave the sheen invisible)
	ALBEDO = pow(clamp(c, 0.0, 1.0), vec3(1.4));
}
