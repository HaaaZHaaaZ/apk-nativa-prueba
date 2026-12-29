shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;
// Estanque de dibujos: destellos en red, espuma en la orilla y ondas donde cae algo.
global uniform float daylight;
uniform float radius = 2.0;
uniform vec4 rip[6];   // x, z locales, instante, fuerza
uniform float now;
uniform float ice = 0.0;
varying vec3 o;
vec2 h22(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz) * q.zy); }
float vor(vec2 p) { vec2 i = floor(p), f = fract(p); float a = 8.0, b = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 g = vec2(float(x), float(y)); vec2 r = g + 0.5 + 0.42 * sin(TIME * 0.9 + 6.28 * h22(i + g)) - f; float d = dot(r, r); if (d < a) { b = a; a = d; } else if (d < b) { b = d; } }
	return sqrt(b) - sqrt(a); }
void vertex() { o = VERTEX; }
void fragment() {
	float r = length(o.xz);
	float ang = atan(o.z, o.x);
	float edge = radius - r + 0.05 * sin(ang * 7.0 + TIME * 1.1) + 0.03 * sin(ang * 13.0 - TIME * 1.7);
	vec3 c = mix(vec3(0.045, 0.40, 0.66), vec3(0.20, 0.72, 0.86), smoothstep(1.4, 0.1, edge));
	float net = 1.0 - smoothstep(0.02, 0.10, vor(o.xz * 1.7));
	c = mix(c, vec3(0.62, 0.93, 1.0), net * 0.38);
	c = mix(c, vec3(0.93, 0.99, 1.0), 1.0 - smoothstep(0.07, 0.10, edge));
	c = mix(c, vec3(0.80, 0.97, 1.0), 0.6 * (1.0 - smoothstep(0.0, 0.03, abs(edge - 0.24 - 0.04 * sin(TIME * 1.3)))));
	for (int i = 0; i < 6; i++) {
		float a = now - rip[i].z;
		if (a > 0.0 && a < 1.8) { float dd = abs(length(o.xz - rip[i].xy) - a * 1.25);
			c = mix(c, vec3(0.95, 1.0, 1.0), (1.0 - smoothstep(0.03, 0.075, dd)) * (1.0 - a / 1.8) * rip[i].w); }
	}
	if (ice > 0.01) {      // pista de hielo: grietas finas, brillo en diagonal y nieve en la orilla
		vec2 q = o.xz * 0.95; vec2 iq = floor(q), fq = fract(q); float a = 8.0, b = 8.0;
		for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 g = vec2(float(x), float(y)); vec2 r2 = g + h22(iq + g) - fq; float d = dot(r2, r2); if (d < a) { b = a; a = d; } else if (d < b) { b = d; } }
		vec3 k = mix(vec3(0.42, 0.72, 0.90), vec3(0.66, 0.88, 0.98), smoothstep(0.0, 0.9, sqrt(a)));
		k = mix(k, vec3(0.93, 0.98, 1.0), (1.0 - smoothstep(0.015, 0.045, sqrt(b) - sqrt(a))) * 0.75);
		k += 0.16 * smoothstep(0.55, 0.60, sin((o.x + o.z) * 1.6)) * smoothstep(0.95, 0.80, sin((o.x + o.z) * 1.6));
		k = mix(k, vec3(0.90, 0.96, 1.0), 1.0 - smoothstep(0.14, 0.26, edge));
		for (int i = 0; i < 6; i++) { float a2 = now - rip[i].z; if (a2 > 0.0 && a2 < 1.8) k = mix(k, vec3(1.0), (1.0 - smoothstep(0.02, 0.05, abs(length(o.xz - rip[i].xy) - 0.28))) * (1.0 - a2 / 1.8) * 0.8); }
		c = mix(c, k, ice);
	}
	ALBEDO = c; ROUGHNESS = 0.12; SPECULAR = 0.6;
	EMISSION = c * 0.10 * daylight;
}
