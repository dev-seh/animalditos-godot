// Contorno de neon (aristas de una caja unitaria escalada): envuelve a las casas reales a medida que sube el viaje.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "trip_common.gdshaderinc"
uniform vec3 u_line : source_color = vec3(0.2, 0.9, 1.0);
uniform float u_fill = 0.04;
varying vec3 lp;
varying flat vec3 sz;
varying flat vec3 axis_n;

void vertex() {
	lp = VERTEX;
	sz = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	axis_n = abs(NORMAL);
}

void fragment() {
	vec3 e = (0.5 - abs(lp)) * sz + axis_n * 100.0;
	float edge = min(e.x, min(e.y, e.z));
	float line = 1.0 - smoothstep(0.06, 0.06 + fwidth(edge) * 1.5 + 0.001, edge);
	float scan = step(0.9, fract(lp.y * sz.y * 0.8 - TIME * 0.6));
	ALBEDO = u_line * (line * (0.7 + u_beat) + u_fill + scan * u_fill * 3.0) * u_glow;
	ALPHA = clamp(u_viaje * 1.8, 0.0, 1.0);
}
