shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;
varying vec3 n;
void vertex() { n = NORMAL; VERTEX += NORMAL * 0.05 * sin(TIME * 3.0 + VERTEX.y * 6.0 + MODEL_MATRIX[3].x * 9.0); }
void fragment() {
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 rb = 0.5 + 0.5 * cos(6.28 * (f * 1.1 + n.y * 0.35 + TIME * 0.12 + vec3(0.0, 0.33, 0.67)));
	float hi = smoothstep(0.93, 0.97, dot(NORMAL, normalize(vec3(-0.45, 0.6, 0.65)))) + 0.5 * smoothstep(0.965, 0.985, dot(NORMAL, normalize(vec3(0.5, -0.5, 0.7))));
	ALBEDO = mix(vec3(0.10, 0.14, 0.18), rb, 0.75) * (0.06 + pow(f, 2.2) * 1.0) + hi;
	ALPHA = 1.0;
}
