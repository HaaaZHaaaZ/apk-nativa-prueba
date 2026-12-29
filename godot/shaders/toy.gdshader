shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;
// Plástico blando / plastilina: color de vértice (alfa = brillo), luz de borde, sombra de contacto y barro.
global uniform float daylight;
uniform vec4 tint : source_color = vec4(1.0);
uniform float mud : hint_range(0.0, 1.0) = 0.0;
uniform float glow = 0.0;
uniform float rim = 0.42;
uniform float ao = 0.35;
uniform float snow = 0.0;      // nieve acumulada en lo que mira hacia arriba
varying float up;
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
	up = NORMAL.y;
}
void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(1.55)) * tint.rgb;
	float gloss = COLOR.a;
	if (mud > 0.01 && gloss < 0.9) {
		float m = smoothstep(1.02 - mud, 1.12 - mud, noise(opos * 6.5) * 0.75 + (0.5 - opos.y * 0.28) * 0.5);
		base = mix(base, vec3(0.155, 0.070, 0.030), m * 0.92);
		gloss = mix(gloss, 0.62, m);
	}
	if (snow > 0.01 && gloss < 0.95) {
		float s = smoothstep(0.66, 0.74, up * 0.55 + noise(opos * 2.3) * 0.50) * smoothstep(0.22, 0.45, wy) * snow;
		base = mix(base, vec3(0.86, 0.93, 1.0), s);
		gloss = mix(gloss, 0.12, s);
	}
	// oclusión ambiental horneada en el modelo (UV.x), con un tinte cálido para que no ensucie
	float occ = smoothstep(0.12, 0.80, UV.x);
	base *= mix(vec3(0.50, 0.38, 0.45), vec3(1.0), occ);
	AO = occ;
	AO_LIGHT_AFFECT = 0.0;
	base *= mix(1.0 - ao, 1.0, smoothstep(-0.05, 0.55, wy));
	// luz de cielo arriba y rebote del suelo abajo
	vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 hemi = mix(vec3(0.20, 0.13, 0.07), vec3(0.13, 0.19, 0.28), nw.y * 0.5 + 0.5) * mix(0.35, 1.0, daylight);
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = base;
	ROUGHNESS = mix(0.88, 0.10, gloss);
	SPECULAR = mix(0.25, 0.7, gloss);
	EMISSION = (base * 0.55 + vec3(0.10)) * f * rim * mix(0.75, 1.0, daylight) + base * glow + base * hemi * occ;
}
