// Contorno por casco invertido (next_pass del material toon). El ancho va en unidades del modelo.
shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;

uniform vec4 outline_color : source_color = vec4(0.08, 0.06, 0.1, 1.0);
uniform float outline_width : hint_range(0.0, 0.3) = 0.05;
// Más lejos, más grueso (hasta max_scale): con la cámara de juego el contorno se sigue viendo
// y en primeros planos (más cerca que ref_distance) queda como estaba.
uniform float ref_distance = 6.0;
uniform float max_scale = 2.2;

void vertex() {
	float depth = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
	VERTEX += NORMAL * outline_width * clamp(depth / ref_distance, 1.0, max_scale);
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
