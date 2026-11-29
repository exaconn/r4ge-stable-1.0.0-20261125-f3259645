// Body of ps1_car.gdshader / ps1_car_wheel.gdshader (they differ only by their stencil reference).
#include "ot_bias.gdshaderinc"

uniform sampler2D page : filter_nearest, repeat_disable;
uniform bool textured = true;
// a player's own sticker (Sticker/ next to the game, StickerList) on a decal square, at its own resolution, its
// texels unfiltered and not shifted (« Textures shift »): the square's UVs 0..63 of the page over the whole picture
// (CarView.set_sticker, sticker_texel)
uniform sampler2D sticker : filter_nearest, repeat_disable;   // (as the page: its colours as they are, ALBEDO linearises)
uniform bool sticker_on = false;
uniform bool solid = false;   // the transparent texels drawn black, not seen through (CarView: the rims but the outer one)
// street car paint chosen in the menu (CarView.set_paint, 0x80012e8c): the texel's palette index (page_idx.png,
// grey = index * 17) looked up in the 16 colours of the paint atlas 0912 at pal_origin instead of `page`
uniform bool paletted = false;
uniform sampler2D page_idx : filter_nearest, repeat_disable;
uniform sampler2D paint_atlas : filter_nearest, repeat_disable;
uniform ivec2 pal_origin;
uniform vec3 base_colour = vec3(1.0);   // POLY_G4 r,g,b / 255
// light directions in the car's model space (rows of LLM / 4096), colours (LCM columns) and back colour, 4.12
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
uniform bool specular = true;
// The game draws each car into its own ordering table (FUN_800451d4: shift = min(5, car depth >> 7), car depth in
// SZ units of 0.005 m), linked into the world's at the car's depth: inside a car, one bias unit is 2^shift SZ units
// (8 cm at 3 m), which is what puts the wheels (bias -16 / -17) over the dark wheel-well plates (-13) a few cm in
// front of them. Here the bias moves the vertex along the view ray by (bias - CAR_BIAS0) steps, the step capped so
// that the car as a whole stays within a few decimetres of its true depth against the course and the other cars.
// Off for the shadow (it must stay on the road) and the course models.
uniform bool car_ot = false;
const float CAR_BIAS0 = -18.0;
const float CAR_STEP_MAX = 0.03;   // metres
// The car polygon routine (0x8005f524) projects each quad and skips it unless NCLIP faces the camera: through the
// transparent texels (headlight cut-outs, wheel arches) one sees past the car, not the inside of its far panels.
// On for the cars (CarView); off for the course models, race queens and intro props, drawn by other routines.
uniform bool one_sided = false;
// metres per OT bias unit near the camera, outside car_ot (ot_bias.gdshaderinc). The race queens take 1 mm: the game
// sorts them in their own ordering table (FUN_800451d4), their biases (down to -26) only order faces within the model,
// and at 12 mm a step the hands and bracelets (bias -16..-26) came out through the hips and the body from behind
uniform float ot_step = 0.012;

varying vec3 shade;
varying float cue;   // depth cue IR0 (the renderers' DPCT)
// texel rectangle of the triangle (see ps1_course.gdshader): the MSAA edge pixels of the small parts (wheel arches,
// decals) stay on the polygon's own texels instead of a neighbouring transparent or foreign one
varying flat vec4 uv_rect;
varying vec3 lamp_p;    // this fragment's world position (lamps_on_car)
varying vec3 lamp_n;    // and its world normal

void vertex() {
	uv_rect = CUSTOM1;
	bool inst = car_c0.w > 0.5;
	vec3 l0 = inst ? car_l0.xyz : light0;
	vec3 l1 = inst ? car_l1.xyz : light1;
	vec3 l2 = inst ? car_l2.xyz : light2;
	vec3 d = clamp(vec3(dot(l0, NORMAL), dot(l1, NORMAL), dot(l2, NORMAL)), 0.0, 7.9997);
	if (specular) {
		d = min(d * d, 7.9997);
		d = min(d * d, 7.9997);
	}
	shade = inst ? min(vec3(car_l0.w, car_l1.w, car_l2.w) + mat3(car_c0.xyz, car_c1, car_c2) * d, vec3(7.9997))
			: min(bk + lcm * d, vec3(7.9997));
	if (car_ot) {
		float b = floor(COLOR.a * 255.0 + 0.5);
		b -= b > 127.5 ? 256.0 : 0.0;
		float step = min(exp2(min(5.0, floor(max(-NODE_POSITION_VIEW.z, 0.0) / 0.005 / 128.0))) * 0.005, CAR_STEP_MAX);
		vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		float d = max(length(v.xyz), 1e-4);
		POSITION = ot_depth_only(v, max(d + (b - CAR_BIAS0) * step, 0.05) / d, PROJECTION_MATRIX);
	} else {
		POSITION = ot_clip_step(VERTEX, MODELVIEW_MATRIX, PROJECTION_MATRIX, COLOR.a, ot_step);
	}
	cue = depth_cue(VERTEX, MODELVIEW_MATRIX);
	lamp_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lamp_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	if (one_sided && !FRONT_FACING) {
		discard;
	}
	vec3 lit = (lamps_on_car(lamp_p, normalize(lamp_n)) * LAMP_POWER_CAR + spots_on_car(lamp_p, normalize(lamp_n))
			* SPOT_POWER_CAR) * (1.0 - cue);
	vec3 c;
	if (textured) {
		ivec2 k = car_texel_m(UV, uv_rect, tex_shift);
		vec4 t = texelFetch(page, k, 0);
		if (sticker_on) {
			t = texelFetch(sticker, sticker_texel(UV, textureSize(sticker, 0)), 0);
		}
		if (paletted) {
			t = texelFetch(paint_atlas, pal_origin + ivec2(int(texelFetch(page_idx, k, 0).r * 15.0 + 0.5), 0), 0);
		}
		if (t.a < 0.5) {
			if (!solid) {
				discard;
			}
			t.rgb = vec3(0.0);   // (solid: a wheel's rim seen through nowhere, its holes as their black)
		}
		c = t.rgb * min(mix(min(shade, vec3(255.0 / 128.0)), r4_far * (255.0 / 128.0), cue) + lit, vec3(255.0 / 128.0));
	} else {
		c = mix(base_colour * shade, r4_far, cue) + base_colour * lit;
	}
	ALBEDO = pow(clamp(c, 0.0, 1.0), vec3(2.2));
#ifdef BACK_DEPTH
	// both sides drawn (ps1_car_two.gdshader): a face seen from behind put a hair further (reversed Z: smaller), so
	// the face seen from the front wins where two faces back to back lie on each other (a wing's top and bottom, a
	// headlight's cover and its dark housing): no flicker, nor the hidden side showing
	DEPTH = FRONT_FACING ? FRAGCOORD.z : FRAGCOORD.z * BACK_DEPTH;
#endif
}
