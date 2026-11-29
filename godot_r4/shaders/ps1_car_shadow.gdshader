// Car shadow (draw-list part 3, drawn first by FUN_8002d104): the PS1 sorts it after the road in the ordering table,
// so it always lies on the road under the car; here it darkens what is behind it (multiply) and is pulled 30 cm
// towards the camera so the road never cuts through it on slopes and banks, while walls and cars in front still
// hide it.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, fog_disabled;
// Never over a car (stencil 1: bodies, ps1_car*.gdshader; 2: wheels, ps1_car_wheel.gdshader), drawn before it: the
// game sorts the shadow with the road, so every car covers it; the pull towards the camera alone let it through the
// lowest panels (bumpers, sills) within those 30 cm. Only where the stencil is still 0 (the course).
stencil_mode read, compare_equal, 0;

uniform float pull = 0.3;        // metres towards the camera
uniform float darkness = 0.55;   // fraction of the light let through

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(v.xyz);
	// pulled toward the camera for the depth alone (its x, y, w kept: the mask's perspective right up close)
	vec4 p = PROJECTION_MATRIX * v;
	vec4 q = PROJECTION_MATRIX * vec4(v.xyz * (max(d - pull, 0.05) / max(d, 1e-4)), 1.0);
	p.z = q.z / q.w * p.w;
	POSITION = p;
}

void fragment() {
	ALBEDO = vec3(darkness);
	ALPHA = 1.0;
}
