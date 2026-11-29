// PS1 car light polygon, additive (blend mode B+F): textured quads modulated by a grey level (0x80 = x1, the
// colour word FUN_80015f60 writes), or gouraud flares (vertex colour x flare colour). Colour-0 texels are not drawn.
// The game sorts these primitives with an ordering-table bias (records +7 / +9 / +25, lower than the body's) and
// draws them after the body: here they are pulled 15 cm towards the camera (plus their bias) so they win over the
// body they sit on while walls and other cars in front still hide them. Back faces culled like the NCLIP test.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, fog_disabled;
#include "ot_bias.gdshaderinc"

uniform float pull = 0.15;   // metres towards the camera
// (the lamps' textured quads, CarLights._quads; not in the game) at the body's own depth: the step of its biases
// (ps1_car car_ot: (bias - CAR_BIAS0) steps of up to 3 cm along the view ray, by the car's depth) and only `pull`
// (1 cm) in front. Pulled 15 cm over a body pushed back by its biases, a headlight glass set back behind its cover
// showed through the wing and the bonnet; here the depth hides it pixel by pixel as it hides the body's own panels
uniform bool car_ot = false;
const float CAR_BIAS0 = -18.0;
const float CAR_STEP_MAX = 0.03;

uniform sampler2D page : filter_nearest, repeat_disable;
uniform bool textured = true;
uniform vec3 colour = vec3(1.0);
uniform bool flare = false;     // UV in [-1, 1]: octagon falloff of the headlight flare fan
uniform float bias = 0.0;       // ordering-table bias of the light records
uniform bool face_view = false; // the quad turned to whichever camera draws it (CarLights.build_rear: mirror, cube faces)
// display to linear. The PS1 adds in display space (B + F on the 5-bit framebuffer), Godot in linear: the trails take
// less (CarLights: 1.4, as ps1_car_env_psx.gdshader) or over a light body they all but vanish
uniform float gamma = 2.2;
// the trails of a race (CarLights.trails_in_view_space): their vertices in the view space of their camera at the tick
// (their screen positions at their depth), the node that camera moved with the car since, seen by that camera alone
uniform bool view_space = false;
// (view_space) the trails' vertices are their screen point and depth (x, y, d): put back on the view ray here
// (CarLights.TrailMesh), in the pixels of the viewport they were taken in
instance uniform vec2 screen_size = vec2(1.0);
// the car model's own lights shift (CarView.TEX_SHIFTS, the DEBUG preview: CarLights.set_tex_shift), x < -99 none
instance uniform vec2 tex_shift = vec2(-100.0);

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (view_space) {
		// Camera3D.project_position in view space: the ray through the screen point, at depth d
		vec2 ndc = vec2(VERTEX.x / screen_size.x * 2.0 - 1.0, 1.0 - VERTEX.y / screen_size.y * 2.0);
		// (abs: the renderer's projection can carry a vertical flip, the view space has none)
		// (the node: the tick's camera, moved with the car since: CarLights.TrailMesh._follow)
		v = MODELVIEW_MATRIX * vec4(ndc.x / abs(PROJECTION_MATRIX[0][0]) * VERTEX.z,
				ndc.y / abs(PROJECTION_MATRIX[1][1]) * VERTEX.z, -VERTEX.z, 1.0);
	}
	if (face_view) {
		v = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
		v.xyz += VERTEX * length(MODEL_MATRIX[0].xyz);
	}
	float d = length(v.xyz);
	if (view_space && abs(PROJECTION_MATRIX[0][0] - PROJECTION_MATRIX[1][1]) < 1e-4) {
		// built for one view's camera: not for a reflection cube's (square, 90 degrees) that sees the same layer
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else if (car_ot) {
		float step = min(exp2(min(5.0, floor(max(-NODE_POSITION_VIEW.z, 0.0) / 0.005 / 128.0))) * 0.005, CAR_STEP_MAX);
		POSITION = ot_depth_only(v, max(d + (bias - CAR_BIAS0) * step - pull, 0.05) / max(d, 1e-4), PROJECTION_MATRIX);
	} else {
		POSITION = ot_depth_only(v, max(d - pull, 0.05) / max(d, 1e-4) * (1.0 + bias * OT_BIAS), PROJECTION_MATRIX);
	}
}

void fragment() {
	vec3 c;
	if (textured) {
		// moved by the model's own shift (tex_shift; without one the global r4_tex_uv_lights: as the bodies', or the lit
		// lenses sit half a texel off the ones painted on the body); none with OPTIONS > Fixes "Car lights textures
		// shift" off
		vec4 t = texture(page, UV + (r4_tex_lights ? (tex_shift.x > -99.0 ? tex_shift : r4_tex_uv_lights) : vec2(0.0)) / 256.0);
		if (t.a < 0.5) {
			discard;
		}
		c = t.rgb * colour;
	} else if (flare) {
		// gouraud fan of FUN_80015cf8: 1 at the centre, 0 on the octagon (±1,0), (±0.703,±0.706), (0,±1)
		// (0x8009e300 / (128, 102)); r = gauge function of that octagon (max over its edges)
		vec2 p = abs(UV);
		float r = max(p.x + 0.4207 * p.y, 0.4182 * p.x + p.y);
		c = colour * max(0.0, 1.0 - r);
	} else {
		c = COLOR.rgb * colour;
	}
	ALBEDO = pow(clamp(c, 0.0, 1.0), vec3(gamma));
	// added to what is behind, its alpha left as it is (premultiplied, alpha 0): over a transparent viewport (the
	// car previews) a plain blend_add made the picture opaque there, black where the light fades out. Writing ALPHA
	// also puts the material in the transparent pass (without it the Compatibility renderer drew the quads opaque)
	ALPHA = 0.0;
}
