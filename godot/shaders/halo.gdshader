shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
// Resplandor de cada bombilla (siempre mira a la cámara); más fuerte de noche.
global uniform float daylight;
void vertex() {
	mat4 mv = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = mv;
	COLOR.a = 0.7 + 0.3 * sin(TIME * 2.6 + float(INSTANCE_ID) * 1.7);
}
void fragment() { float d = length(UV * 2.0 - 1.0); float a = pow(max(0.0, 1.0 - d), 2.4); ALBEDO = COLOR.rgb * a * COLOR.a * mix(0.75, 0.10, daylight); }
