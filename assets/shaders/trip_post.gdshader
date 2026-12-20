// Glitch de pantalla: aberracion, franjas corridas, pixelado, saturacion y tinte. WorldSkin lo prende sólo cuando hace falta.
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float glitch = 0.0;
uniform float pixel = 0.0;
uniform float saturation = 1.0;
uniform vec4 tint : source_color = vec4(0.0);

float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }

void fragment() {
	vec2 uv = SCREEN_UV;
	if (pixel > 0.001) {
		vec2 n = vec2(320.0, 180.0) / (1.0 + pixel * 7.0);
		uv = (floor(uv * n) + 0.5) / n;
	}
	float row = floor(uv.y * 24.0);
	float tick = floor(TIME * 24.0);
	float on = step(1.0 - glitch * 0.45, h(vec2(row, tick)));
	uv.x += on * (h(vec2(row, tick + 3.0)) - 0.5) * 0.14 * glitch;
	float ab = glitch * 0.012;
	vec3 c = vec3(texture(screen, uv + vec2(ab, 0.0)).r, texture(screen, uv).g, texture(screen, uv - vec2(ab, 0.0)).b);
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	COLOR = vec4(mix(c, tint.rgb, tint.a), 1.0);
}
