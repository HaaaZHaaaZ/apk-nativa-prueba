shader_type canvas_item;
// Botón de gelatina: borde blanco grueso, volumen, brillo, canto inferior y hundimiento al pulsar.
uniform vec4 col : source_color = vec4(1.0, 0.5, 0.6, 1.0);
uniform float press = 0.0;
uniform float progress = -1.0;  // >= 0: anillo de progreso
uniform float round_k = 0.62;
float sq(vec2 p, float r) { vec2 d = abs(p) - r + r * round_k; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r * round_k; }
void fragment() {
	vec2 p = UV * 2.0 - 1.0; float aa = 0.018;
	float lip = 0.13 * (1.0 - press);
	float sh = 1.0 - smoothstep(-0.16, 0.10, sq(p - vec2(0.0, 0.14), 0.80));
	vec4 o = vec4(0.25, 0.10, 0.25, sh * 0.26);
	vec2 q = p + vec2(0.0, 0.10 - 0.10 * press);
	float under = 1.0 - smoothstep(-aa, aa, sq(q - vec2(0.0, lip), 0.80));
	o = mix(o, vec4(mix(col.rgb * 0.62, vec3(0.45, 0.3, 0.45), 0.15), 1.0), under);
	float outer = sq(q, 0.80);
	vec3 rimc = vec3(1.0, 0.985, 0.96);
	if (progress >= 0.0) { float a = fract(atan(q.x, -q.y) / 6.28318 + 1.0); rimc = mix(vec3(0.93, 0.88, 0.86), vec3(1.0, 0.76, 0.12), 1.0 - smoothstep(progress - 0.006, progress + 0.006, a)); }
	o = mix(o, vec4(rimc, 1.0), 1.0 - smoothstep(-aa, aa, outer));
	float w = progress >= 0.0 ? 0.665 : 0.69; float d = sq(q, w);
	vec3 b = mix(col.rgb * 1.10 + 0.07, col.rgb * 0.90, smoothstep(-0.7, 0.7, q.y));
	b = mix(b, col.rgb * 0.80, smoothstep(-0.13, 0.0, d) * 0.55);
	float gl = 1.0 - smoothstep(-0.05, 0.05, length((q - vec2(0.0, -0.40)) / vec2(0.50, 0.17)) - 1.0);
	b = mix(b, vec3(1.0), gl * 0.36);
	o = mix(o, vec4(b, 1.0), 1.0 - smoothstep(-aa, aa, d));
	COLOR = vec4(o.rgb, o.a * COLOR.a);
}
