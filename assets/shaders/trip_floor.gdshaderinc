// Dibujo del piso digital. u_pattern: 0 grilla, 1 circuito, 2 mandala, 3 pixeles, 4 placa, 5 agua, 6 flechas, 7 cristal, 8 codigo
uniform int u_pattern = 0;
uniform vec2 u_extent = vec2(100.0);
uniform bool u_round = false;
uniform vec4 u_wave[3];        // x, z, radio, fuerza
uniform vec3 u_wave_col[3] : source_color;
varying vec3 wpos;

float pat(vec2 p) {
	float t = TIME;
	if (u_pattern == 1) {
		float cell = 3.75;
		vec2 c = floor(p / cell);
		vec2 f = fract(p / cell) - 0.5;
		float h = h21(c);
		vec2 q = h < 0.5 ? f : f.yx;
		float bend = q.x < 0.0 ? 0.0 : (h21(c + 7.0) < 0.5 ? q.x : 0.0);
		float tr = 1.0 - smoothstep(0.035, 0.07, abs(q.y - bend));
		float pad = 1.0 - smoothstep(0.10, 0.13, length(f));
		float flow = smoothstep(0.8, 1.0, sin((c.x + c.y + q.x) * 1.3 - t * 4.0));
		return tr * (0.35 + flow * 1.3) + pad * 0.6;
	}
	if (u_pattern == 2) {
		float r = length(p);
		float a = atan(p.y, p.x);
		float petals = abs(sin(a * 8.0 + sin(r * 0.18 - t * 0.5) * 1.5));
		float rings = smoothstep(0.86, 0.98, sin(r * 0.9 - t * 1.2 + petals * 2.4));
		float rays = smoothstep(0.985, 1.0, abs(cos(a * 8.0)));
		return rings * 0.8 + rays * 0.35;
	}
	if (u_pattern == 3) {
		vec2 c = floor(p / 2.5);
		float k = h21(c + floor(t * 0.7 + h21(c) * 7.0));
		return smoothstep(0.82, 1.0, k) * 0.7 + grid_line(p, 2.5, 0.02) * 0.45;
	}
	if (u_pattern == 4) {
		float r = length(p);
		float a = atan(p.y, p.x) + t * 0.05;
		float star = cos(floor(0.5 + a / 1.0472) * 1.0472 - a) * r;
		float s = 1.0 - smoothstep(0.15, 0.4, abs(star - 22.0));
		s += 1.0 - smoothstep(0.15, 0.4, abs(star - 38.0));
		s += 1.0 - smoothstep(0.2, 0.45, abs(r - 12.0));
		return s + smoothstep(0.97, 1.0, sin(r * 1.1 - t * 2.0)) * 0.35;
	}
	if (u_pattern == 5) {
		float w = sin(p.x * 0.5 + sin(p.y * 0.35 + t * 0.6) * 1.4) + sin(p.y * 0.6 - t * 0.5 + sin(p.x * 0.3) * 1.2);
		return smoothstep(0.06, 0.0, abs(w) * 0.35) * 0.55;
	}
	if (u_pattern == 6) {
		vec2 q = vec2(abs(fract(p.x / 7.5) - 0.5), p.y / 6.0);
		float ch = fract(q.y - q.x * 0.9 + t * 0.9);
		return smoothstep(0.80, 0.84, ch) * (1.0 - smoothstep(0.36, 0.4, q.x)) * 0.8 + grid_line(p, 45.0, 0.12);
	}
	if (u_pattern == 7) {
		vec2 q = vec2(p.x + p.y * 0.577, p.y * 1.155) / 5.0;
		vec2 c = floor(q);
		vec2 f = fract(q);
		float tri = step(f.x, f.y);
		float l = min(min(f.x, f.y), abs(f.x - f.y));
		return (1.0 - smoothstep(0.008, 0.03, l)) * 0.7 + pow(h21(c + tri * 31.0), 5.0) * 0.5;
	}
	if (u_pattern == 8) {
		vec2 q = p / vec2(1.1, 1.5);
		vec2 c = floor(q);
		float fall = fract(h21(vec2(c.x, 3.0)) * 9.0 + c.y * 0.06 - t * 0.35);
		return glyph(fract(q), h21(c + floor(t * 2.0 * h21(c)))) * smoothstep(0.55, 1.0, fall) * 0.6;
	}
	return grid_line(p, 3.75, 0.035) * 0.7 + grid_line(p, 45.0, 0.12);
}

vec3 floor_light(vec2 p) {
	float m = pat(p);
	float mixk = 0.5 + 0.5 * sin(length(p) * 0.06 - TIME * 0.8);
	vec3 col = mix(u_a, u_b, mixk) * m * (0.45 + 0.5 * u_energy + 0.9 * u_beat);
	// cerca tuyo el piso responde: se ve donde estas parado
	float near = exp(-distance(p, u_player.xz) * 0.28);
	col += mix(u_b, u_a, u_beat) * near * (0.10 + 0.22 * u_beat);
	for (int i = 0; i < 3; i++) {
		float d = distance(p, u_wave[i].xy) - u_wave[i].z;
		float ring = exp(-d * d * 0.35) + 0.35 * smoothstep(-9.0, 0.0, d) * step(d, 0.0);
		col += u_wave_col[i] * ring * u_wave[i].w;
	}
	return col;
}
