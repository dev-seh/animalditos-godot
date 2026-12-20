// Piezas comunes del "viaje" (docs/niveles.md §4). Los uniforms u_* los escribe WorldSkin una vez por frame.
uniform float u_beat = 0.0;    // 1 en el beat, decae
uniform float u_energy = 0.5;  // energia del compas (data/song_map.json)
uniform float u_viaje = 0.0;   // 0 barrio .. 1 Cobani-verso
uniform float u_glow = 1.0;    // cuanto brilla lo digital (el Velon lo baja)
uniform vec3 u_a : source_color = vec3(0.2, 0.9, 1.0);
uniform vec3 u_b : source_color = vec3(1.0, 0.25, 0.8);
uniform vec3 u_player = vec3(0.0);

float h21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 43.17);
}

// Linea de ancho w (metros) cada `cell`, con antialias por derivadas.
float grid_line(vec2 p, float cell, float w) {
	vec2 d = abs(fract(p / cell - 0.5) - 0.5) * cell;
	vec2 aa = fwidth(p) + 0.0001;
	vec2 l = 1.0 - smoothstep(vec2(w), vec2(w) + aa * 1.5, d);
	float fade = clamp(1.0 - max(aa.x, aa.y) / cell * 2.5, 0.0, 1.0);
	return max(l.x, l.y) * fade;
}

// Glifo de 4x5 pixeles al azar (codigo que cae).
float glyph(vec2 uv, float seed) {
	vec2 c = floor(uv * vec2(5.0, 6.0));
	if (c.x > 3.5 || c.y > 4.5) return 0.0;
	return step(0.45, h21(c + seed * 17.3));
}
