// Bloques del mundo digital: SIEMPRE una caja unitaria escalada por su transform (el tamaño sale de la matriz).
// u_mode: 0 neon liso, 1 chip, 2 codigo que cae, 3 cristal, 4 puesto de feria, 5 sirena
shader_type spatial;
render_mode specular_disabled;
#include "trip_common.gdshaderinc"
uniform int u_mode = 0;
uniform vec3 u_body : source_color = vec3(0.06, 0.06, 0.12);
uniform vec3 u_line : source_color = vec3(0.2, 0.9, 1.0);
varying vec3 lp;
varying flat vec3 sz;
varying flat vec3 axis_n;
varying flat float seed;
varying vec3 wp;

void vertex() {
	lp = VERTEX;
	sz = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	axis_n = abs(NORMAL);
	seed = h21(MODEL_MATRIX[3].xz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// recorte: lo que tapa al jugador desde la camara se vuelve una trama
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 seg = u_player + vec3(0.0, 1.2, 0.0) - cam;
	float t = clamp(dot(wp - cam, seg) / dot(seg, seg), 0.0, 1.0);
	if (t < 0.97 && distance(wp, cam + seg * t) < 2.6 && wp.y > 0.5) {
		vec2 c = mod(floor(FRAGCOORD.xy), 4.0);
		if (mod(c.x + c.y * 2.0, 4.0) > 0.5) discard;
	}
	vec3 m = lp * sz;                       // metros locales
	vec3 e = (0.5 - abs(lp)) * sz + axis_n * 100.0;
	float edge = min(e.x, min(e.y, e.z));
	float aa = fwidth(edge) + 0.001;
	float line = 1.0 - smoothstep(0.07, 0.07 + aa * 1.5, edge);
	vec2 uv = axis_n.y > 0.5 ? m.xz : (axis_n.x > 0.5 ? m.zy : m.xy);
	vec3 col = u_body * (0.6 + 0.4 * axis_n.y + 0.15 * axis_n.x);
	vec3 em = u_line * line * (0.7 + 1.3 * u_beat);
	if (u_mode == 1) {
		vec2 c = floor(uv / 1.25);
		vec2 f = fract(uv / 1.25);
		float on = step(0.72, h21(c + seed * 50.0 + floor(TIME * 1.5 * h21(c)) ));
		float tr = 1.0 - smoothstep(0.04, 0.1, abs(f.y - 0.5));
		em += u_a * tr * step(0.5, h21(c + 9.0)) * 0.22;
		em += mix(u_a, u_b, h21(c)) * on * step(0.3, f.x) * step(f.x, 0.7) * step(0.3, f.y) * step(f.y, 0.7) * (0.5 + u_beat);
	} else if (u_mode == 2) {
		vec2 q = uv / vec2(0.6, 0.8);
		vec2 c = floor(q);
		float sp = 0.25 + 0.35 * h21(vec2(c.x, seed));
		float fall = fract(h21(vec2(c.x, seed * 9.0)) + c.y * 0.07 + TIME * sp);
		float g = glyph(fract(q), h21(c + floor(TIME * 3.0 * h21(c))));
		em += mix(u_line, vec3(1.0), smoothstep(0.93, 1.0, fall)) * g * pow(fall, 3.0) * (0.8 + 0.7 * u_beat);
	} else if (u_mode == 3) {
		float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		float facet = 0.5 + 0.5 * sin(dot(m, vec3(1.3, 0.7, -1.1)) + seed * 20.0);
		col = mix(u_body, u_line, 0.25 + 0.3 * facet);
		em += mix(u_a, u_b, facet) * (fr * 0.8 + 0.16 + 0.25 * u_beat);
		em += vec3(1.0) * step(0.996, h21(floor(uv * 4.0) + floor(TIME * 3.0))) * 1.5;
	} else if (u_mode == 4) {
		float st = step(0.5, fract(uv.x / 1.2));
		col = mix(u_line, vec3(0.95), st) * 0.45;
		em += mix(u_line, vec3(1.0), st) * (0.18 + 0.3 * u_beat) + u_line * 0.2 * step(0.5, fract(uv.y * 3.0 - TIME));
	} else if (u_mode == 5) {
		float k = step(0.5, fract(TIME * 0.7 + seed));
		vec3 s = mix(vec3(1.0, 0.05, 0.1), vec3(0.1, 0.25, 1.0), k);
		em += s * smoothstep(0.3, 0.5, lp.y) * (1.2 + 1.6 * u_beat) + s * line;
	}
	ALBEDO = col;
	ROUGHNESS = 0.85;
	EMISSION = em * u_glow;
}
