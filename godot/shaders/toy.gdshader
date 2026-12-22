shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;
// Plástico blando / plastilina: color de vértice (alfa = brillo), luz de borde, sombra de contacto y barro.
global uniform float daylight;
uniform vec4 tint : source_color = vec4(1.0);
uniform float mud : hint_range(0.0, 1.0) = 0.0;
uniform float glow = 0.0;
uniform float rim = 0.42;
uniform float ao = 0.35;
varying vec3 opos;
varying float wy;

float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
	opos = VERTEX;
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}
void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(1.55)) * tint.rgb;
	float gloss = COLOR.a;
	if (mud > 0.01 && gloss < 0.9) {
		float m = smoothstep(1.02 - mud, 1.12 - mud, noise(opos * 6.5) * 0.75 + (0.5 - opos.y * 0.28) * 0.5);
		base = mix(base, vec3(0.155, 0.070, 0.030), m * 0.92);
		gloss = mix(gloss, 0.62, m);
	}
	base *= mix(1.0 - ao, 1.0, smoothstep(-0.05, 0.55, wy));
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = base;
	ROUGHNESS = mix(0.88, 0.10, gloss);
	SPECULAR = mix(0.25, 0.7, gloss);
	EMISSION = (base * 0.55 + vec3(0.10)) * f * rim * mix(0.75, 1.0, daylight) + base * glow;
}
