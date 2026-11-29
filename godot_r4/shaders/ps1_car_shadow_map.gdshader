// The soft and projected car shadows on the road (CarView, OPTIONS > Video "Car shadows"; not in the game): a quad
// on the plane of the game's shadow polygon, darkening where the car's mask (ps1_car_shadow_mask.gdshader, its
// viewport's alpha) covers it, read with bilinear filtering over 3 x 3 taps `blur` texels apart (a soft edge);
// darker under the four tyres (their contact patches), fainter as the car rises off the road (`strength`).
// Multiplies what is behind it; pulled towards the camera to stay on the road as the game's flat shadow.
// Everything in the shadow part's own space (model units): the mask's camera centre `map_c.xyz`, its view's size
// `map_c.w`, its right and up axes `map_u` / `map_v`.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, fog_disabled;
// Never over a car (stencil 1: bodies, ps1_car*.gdshader; 2: wheels, ps1_car_wheel.gdshader), drawn before it: the
// game sorts the shadow with the road, so every car covers it; the pull towards the camera alone let it through the
// lowest panels (bumpers, sills) within those 30 cm. Only where the stencil is still 0 (the course).
stencil_mode read, compare_equal, 0;

uniform sampler2D mask : filter_linear, repeat_disable;
uniform float pull = 0.3;            // metres towards the camera
global uniform float r4_shadow_opacity;   // the light taken away under the mask (OPTIONS > Fixes, Shadow opacity)
uniform float blur = 1.5;            // texels between the taps
uniform float contact = 0.6;         // light let through under a tyre, on top of it
uniform float contact_radius = 34.0; // model units (the tyre's patch, feathered)
instance uniform float strength = 1.0;
// the tyres' contact points: the right front's (x, z) in xy, the right rear's in zw (the left ones mirrored across
// x = 0); all 0: none
instance uniform vec4 tyres = vec4(0.0);
instance uniform vec4 map_c = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec3 map_u = vec3(1.0, 0.0, 0.0);
instance uniform vec3 map_v = vec3(0.0, 0.0, -1.0);

varying vec3 local;

void vertex() {
	local = VERTEX;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(v.xyz);
	// pulled toward the camera for the depth alone (its x, y, w kept: the mask's perspective right up close)
	vec4 p = PROJECTION_MATRIX * v;
	vec4 q = PROJECTION_MATRIX * vec4(v.xyz * (max(d - pull, 0.05) / max(d, 1e-4)), 1.0);
	p.z = q.z / q.w * p.w;
	POSITION = p;
}

float patch(vec2 p) {
	return 1.0 - smoothstep(contact_radius * 0.35, contact_radius, distance(local.xz, p));
}

void fragment() {
	vec3 r = local - map_c.xyz;
	vec2 uv = vec2(dot(r, map_u), -dot(r, map_v)) / map_c.w + 0.5;
	float m = 0.0;
	if (all(greaterThan(uv, vec2(-0.05))) && all(lessThan(uv, vec2(1.05)))) {
		vec2 px = blur / vec2(textureSize(mask, 0));
		float w = 0.0;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				float k = (x == 0 ? 2.0 : 1.0) * (y == 0 ? 2.0 : 1.0);
				m += texture(mask, uv + vec2(float(x), float(y)) * px).a * k;
				w += k;
			}
		}
		m /= w;
	}
	float t = 0.0;
	if (tyres != vec4(0.0)) {
		t = max(max(patch(tyres.xy), patch(vec2(-tyres.x, tyres.y))), max(patch(tyres.zw), patch(vec2(-tyres.z, tyres.w))));
	}
	float keep = (1.0 - m * r4_shadow_opacity * strength) * (1.0 - t * (1.0 - contact) * strength);
	if (keep > 0.999) {
		discard;
	}
	ALBEDO = vec3(keep);
	ALPHA = 1.0;
}
