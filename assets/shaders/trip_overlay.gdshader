// Grilla de neon "debajo del asfalto" para los mapas con calles reales: suma luz arriba de la calle.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;
#include "trip_common.gdshaderinc"
#include "trip_floor.gdshaderinc"

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	ALBEDO = floor_light(wpos.xz) * u_glow;
	ALPHA = clamp(u_viaje * 1.5, 0.0, 0.85);
}
