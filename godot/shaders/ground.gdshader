shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;
// Prado, arena del corral, camino del tractor, orilla y barro: todo pintado por fórmula, sin texturas.
uniform vec2 pen = vec2(6.4, 8.0);
uniform vec4 pond;   // x, z, radio, -
uniform vec4 mudp;   // x, z, rx, rz
uniform vec4 plaza; // x, z, rx, rz
uniform vec4 doors[8]; // puerta (x,z) -> plaza (x,z)
uniform vec4 track;  // medio ancho, medio largo, centro z, radio esquina
uniform float snow = 0.0;
uniform float mud_k = 1.0;              // calibrado del barro en Vulkan
uniform vec3 snow_tint = vec3(1.0);   // calibrado de la nieve en Vulkan
varying vec3 w;
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1,0)), f.x), mix(h2(i + vec2(0,1)), h2(i + vec2(1,1)), f.x), f.y); }
float seg(vec2 p, vec2 a, vec2 b) { vec2 q = p - a, d = b - a; return length(q - d * clamp(dot(q, d) / dot(d, d), 0.0, 1.0)); }
float rbox(vec2 p, vec2 b, float r) { vec2 d = abs(p) - b + r; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r; }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = w.xz;
	float n1 = noise(p * 0.35), n2 = noise(p * 1.7), n3 = noise(p * 6.0);
	float wob = (n2 - 0.5) * 0.35 + (n3 - 0.5) * 0.08;
	vec3 g = mix(vec3(0.200, 0.520, 0.105), vec3(0.330, 0.660, 0.150), smoothstep(0.25, 0.75, n1 * 0.7 + n2 * 0.3));
	g *= 0.96 + 0.08 * n3;
	g = mix(g, vec3(0.42, 0.72, 0.30), smoothstep(1.0, 7.0, w.y) * 0.6);
	// plaza de arena y un camino hasta la puerta de cada casa; el resto del corral es pradera clara
	float pd = rbox(p, pen - 0.1, 1.2);
	g = mix(g, mix(vec3(0.360, 0.680, 0.170), vec3(0.480, 0.780, 0.230), n1), (1.0 - smoothstep(-0.05, 0.05, pd)) * 0.75);
	vec2 q = (p - plaza.xy) / plaza.zw;
	float d = (length(q) - 1.0) * min(plaza.z, plaza.w);
	for (int i = 0; i < 8; i++) { float k = seg(p, doors[i].xy, doors[i].zw) - 0.85; float h = max(1.2 - abs(d - k), 0.0) / 1.2; d = min(d, k) - h * h * 0.3; }
	d += wob;
	vec3 sand = mix(vec3(0.800, 0.540, 0.280), vec3(0.870, 0.640, 0.370), smoothstep(0.3, 0.7, n2 * 0.6 + n1 * 0.4));
	sand *= 0.97 + 0.05 * n3;
	float s = 1.0 - smoothstep(-0.04, 0.04, d);
	vec3 c = mix(g, mix(g * 0.72, g, smoothstep(0.0, 0.30, d)), 1.0);
	c = mix(c, mix(sand * 0.86, sand, smoothstep(0.0, 0.35, -d)), s);
	float tr = abs(rbox(p - vec2(0.0, track.z), track.xy, track.w)) + wob * 0.5;
	float t = 1.0 - smoothstep(0.66, 0.74, tr);
	c = mix(c, mix(vec3(0.72, 0.47, 0.26), vec3(0.80, 0.55, 0.32), n2) * (1.0 - 0.14 * smoothstep(0.17, 0.08, abs(tr - 0.40))), t * (1.0 - s));
	float dp = length(p - pond.xy) - pond.z;
	c = mix(c, vec3(0.42, 0.72, 0.22) * (0.9 + 0.2 * n3), 1.0 - smoothstep(0.46, 0.54, dp + wob * 0.7));
	c = mix(c, vec3(0.93, 0.80, 0.56), 1.0 - smoothstep(0.16, 0.22, dp + wob * 0.4));
	vec2 m = (p - mudp.xy) / mudp.zw;
	float dm = (length(m) - 1.0) * min(mudp.z, mudp.w) + wob * 0.8;
	c = mix(c, vec3(0.42, 0.22, 0.10), 1.0 - smoothstep(0.10, 0.18, dm));
	float wet = 1.0 - smoothstep(-0.08, 0.0, dm);
	c = mix(c, mix(vec3(0.250, 0.115, 0.050), vec3(0.340, 0.170, 0.078), smoothstep(0.35, 0.65, n2)) * mud_k, wet);
	if (snow > 0.01) {
		vec3 sc = mix(vec3(0.66, 0.77, 0.91), vec3(0.74, 0.83, 0.94), smoothstep(0.2, 0.8, n1 * 0.6 + n2 * 0.4)) * snow_tint;
		float path = max(s, t);
		sc = mix(sc * 0.90, sc, smoothstep(0.0, 0.55, d));                       // borde pisado junto a la plaza
		vec3 packed = mix(c, sc * vec3(1.0, 0.95, 0.90), 0.34 + 0.22 * n1);
		vec3 sn = mix(sc, packed, path);
		float spark = step(0.9965, h2(floor(p * 26.0))) * (0.5 + 0.5 * sin(TIME * 3.0 + h2(floor(p * 26.0) + 3.0) * 60.0));
		c = mix(c, sn + spark * (1.0 - path) * 0.6, snow * (1.0 - wet));
	}
	ALBEDO = c;
	ROUGHNESS = mix(1.0, 0.22, wet);
	SPECULAR = mix(0.0, 0.5, wet);
}
