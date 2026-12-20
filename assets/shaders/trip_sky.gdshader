// Cielo del viaje: del cielo del barrio (0), a pixeles muertos (0.5), a espacio con fractales (1).
// u_eye = ojo de Cobani en el horizonte; u_siren = sirenas que asoman (1MG las sube en cada vuelta).
shader_type sky;
#include "trip_common.gdshaderinc"
uniform vec3 u_top : source_color = vec3(0.32, 0.42, 0.72);
uniform vec3 u_horizon : source_color = vec3(0.85, 0.72, 0.62);
uniform vec3 u_ground : source_color = vec3(0.2, 0.18, 0.2);
uniform float u_eye = 0.0;
uniform vec2 u_gaze = vec2(0.0);
uniform float u_siren = 0.0;

float fractal(vec2 p) {
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		p = abs(p) / clamp(dot(p, p), 0.12, 4.0) - vec2(0.72, 0.55 + 0.05 * sin(TIME * 0.15));
		s += exp(-6.0 * abs(p.x));
	}
	return s * 0.25;
}

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 col = y > 0.0 ? mix(u_horizon, u_top, pow(clamp(y, 0.0, 1.0), 0.55)) : mix(u_horizon, u_ground, pow(clamp(-y, 0.0, 1.0), 0.3));
	vec2 uv = vec2(atan(d.x, d.z) * 1.9, y * 3.0);
	float px = step(0.988, h21(floor(uv * 26.0) + floor(TIME * 0.8)));
	col = mix(col, vec3(h21(floor(uv * 26.0)), 0.1, 0.9) * px + col * (1.0 - px), smoothstep(0.1, 0.5, u_viaje));
	float k = smoothstep(0.45, 1.0, u_viaje);
	if (k > 0.0) {
		float f = fractal(uv * 0.7 + vec2(TIME * 0.02, 0.0));
		vec3 sp = mix(u_a, u_b, 0.5 + 0.5 * sin(uv.x + TIME * 0.2)) * f * (0.35 + 0.5 * u_energy + 0.5 * u_beat);
		sp += vec3(step(0.996, h21(floor(uv * 60.0)))) * 0.8;
		col = mix(col, col * 0.35 + sp, k);
	}
	float band = exp(-abs(y - 0.02) * 14.0);
	float rb = sin(atan(d.x, d.z) * 9.0 + floor(TIME * 2.0) * 3.14159);
	col += (rb > 0.0 ? vec3(1.0, 0.08, 0.12) : vec3(0.12, 0.25, 1.0)) * band * u_siren * (0.5 + 0.8 * u_beat);
	if (u_eye > 0.0 && d.z < 0.0) {
		vec2 q = vec2(d.x / -d.z, (y - 0.13) / -d.z) * 2.1;
		float lid = u_eye * (0.42 - 0.34 * q.x * q.x);
		float inside = smoothstep(0.0, 0.03, lid - abs(q.y));
		vec2 g = q - u_gaze * 0.28;
		float r = length(g);
		vec3 iris = mix(vec3(0.1, 0.25, 1.0), vec3(1.0, 0.08, 0.12), 0.5 + 0.5 * sin(atan(g.y, g.x) * 10.0 + TIME));
		vec3 eye = mix(vec3(0.92, 0.9, 0.95), iris, 1.0 - smoothstep(0.27, 0.29, r));
		eye *= smoothstep(0.1 + 0.04 * u_beat, 0.13 + 0.04 * u_beat, r);
		col = mix(col, eye, inside);
		col += vec3(1.0, 0.75, 0.2) * exp(-abs(lid - abs(q.y)) * 30.0) * step(abs(q.x), 1.2) * u_eye;
	}
	COLOR = col * mix(1.0, u_glow, k);
}
