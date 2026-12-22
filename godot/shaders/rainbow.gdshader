shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float amount = 0.0;
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float r = length(p); float b = (r - 0.70) / 0.26;
	float a = atan(p.y, p.x) / 3.14159;
	vec3 c = 0.55 + 0.45 * cos(6.28 * (vec3(0.0, 0.33, 0.67) + (1.0 - b) * 0.78));
	float m = smoothstep(0.0, 0.10, b) * smoothstep(1.0, 0.90, b) * step(a, amount * 1.05) * smoothstep(0.0, 0.10, p.y);
	ALBEDO = c; ALPHA = m * 0.72 * min(1.0, amount * 3.0);
}
