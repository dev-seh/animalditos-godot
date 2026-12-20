// Sombreado toon para personajes: bandas de luz duras, sombra teñida y borde de luz (rim).
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform bool use_texture = true;
uniform vec4 shadow_tint : source_color = vec4(0.32, 0.3, 0.45, 1.0);
uniform float bands : hint_range(1.0, 5.0, 1.0) = 2.0;
uniform float band_softness : hint_range(0.0, 0.2) = 0.03;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.3;
uniform float rim_width : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	vec4 tex = use_texture ? texture(albedo_texture, UV) : vec4(1.0);
	ALBEDO = tex.rgb * albedo_color.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	// cuantizar en bandas con un borde apenas suave (evita el serrucho)
	float q = ndl * bands;
	float step_v = floor(q) + smoothstep(0.5 - band_softness * bands, 0.5 + band_softness * bands, fract(q));
	float lit = clamp(step_v / bands, 0.0, 1.0);
	vec3 shade = mix(shadow_tint.rgb, vec3(1.0), lit);
	DIFFUSE_LIGHT += shade * LIGHT_COLOR / PI;
	// rim: sólo del lado iluminado, para que no parezca un halo
	float rim = smoothstep(1.0 - rim_width, 1.0, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * rim * rim_strength * lit;
}
