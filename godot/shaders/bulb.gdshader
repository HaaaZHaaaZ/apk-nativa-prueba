shader_type spatial;
render_mode unshaded, shadows_disabled;
// Bombillas de colores que parpadean. mode: 0 suave, 1 persecución, 2 todas a la vez.
uniform float mode = 0.0;
varying float tw;
void vertex() {
	float i = float(INSTANCE_ID);
	float a = 0.72 + 0.28 * sin(TIME * 2.6 + i * 1.7);
	float b = mod(floor(TIME * 5.0) + i, 3.0) < 1.0 ? 1.0 : 0.35;
	float c = 0.45 + 0.55 * step(0.0, sin(TIME * 5.0));
	tw = mode < 0.5 ? a : (mode < 1.5 ? b : c);
	VERTEX *= 0.85 + 0.25 * tw;
}
void fragment() { float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0); ALBEDO = mix(COLOR.rgb * 0.75, vec3(1.0), smoothstep(0.75, 1.0, f) * 0.6) * (0.45 + 0.75 * tw); }
