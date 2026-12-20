// Piso opaco de los mundos digitales. Afuera del mapa es espacio con estrellas.
shader_type spatial;
render_mode specular_disabled;
#include "trip_common.gdshaderinc"
#include "trip_floor.gdshaderinc"
uniform vec3 u_base : source_color = vec3(0.03, 0.03, 0.07);

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wpos.xz;
	vec2 over = abs(p) - u_extent;
	float out_d = u_round ? length(p) - u_extent.x : max(over.x, over.y);
	float inside = 1.0 - smoothstep(-0.1, 0.1, out_d);
	vec2 sc = floor(p * 1.6);
	float star = step(0.992, h21(sc)) * (0.4 + 0.6 * sin(TIME * 2.0 + h21(sc + 3.0) * 30.0)) * exp(-max(out_d, 0.0) * 0.012);
	float border = exp(-abs(out_d) * 1.6);
	ALBEDO = u_base * mix(0.15, 1.0, inside);
	ROUGHNESS = 0.9;
	EMISSION = (floor_light(p) * inside + vec3(star) * (1.0 - inside) + u_a * border * (0.6 + 0.8 * u_beat)) * u_glow;
}
