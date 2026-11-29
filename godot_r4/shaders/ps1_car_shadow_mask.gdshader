// The soft and projected car shadows' mask (CarView._build_shadow_map, OPTIONS > Video "Car shadows"; not in the
// game): what casts the shadow, white on the clear (transparent) background of the car's own little viewport, seen
// along the light by its orthographic camera. The transparent texels of the body's and wheels' pictures (`page`) cast
// nothing; the reflection pass's surfaces (`hidden`) neither.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "game_texel.gdshaderinc"

uniform sampler2D page : filter_nearest, repeat_disable;
uniform bool textured = false;
uniform bool hidden = false;

varying flat vec4 uv_rect;   // (flat: interpolated, 64 came back as 63.9999, see ps1_course.gdshaderinc)

void vertex() {
	uv_rect = CUSTOM1;
}

void fragment() {
	if (hidden || textured && texelFetch(page, shifted_texel(UV, uv_rect, body_shift()), 0).a < 0.5) {
		discard;
	}
	ALBEDO = vec3(1.0);
}
