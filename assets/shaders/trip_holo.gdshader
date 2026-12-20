// Holograma: ecos, siluetas del publico, objetos que flotan. Salta con el beat si u_jump > 0.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;
#include "trip_common.gdshaderinc"
uniform vec3 u_line : source_color = vec3(0.4, 0.9, 1.0);
uniform float u_jump = 0.0;
uniform float u_alpha = 0.6;
varying float vy;
varying flat float vs;

void vertex() {
	vs = h21(MODEL_MATRIX[3].xz + vec2(float(INSTANCE_ID) * 0.37, 1.0));
	VERTEX.y += u_jump * (u_beat * (0.5 + 0.8 * vs) + 0.1 * sin(TIME * 3.0 + vs * 20.0));
	vy = VERTEX.y;
}

void fragment() {
	float fr = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);
	float scan = 0.65 + 0.35 * step(0.5, fract(vy * 6.0 - TIME * 1.5));
	ALBEDO = mix(u_line, u_b, vs * 0.6) * (0.25 + fr * 1.1) * scan * u_glow;
	ALPHA = u_alpha;
}
