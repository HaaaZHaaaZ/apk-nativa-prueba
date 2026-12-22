shader_type sky;
uniform vec3 top : source_color = vec3(0.35, 0.68, 1.0);
uniform vec3 hor : source_color = vec3(0.86, 0.96, 1.0);
uniform float night = 0.0;
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void sky() {
	float y = EYEDIR.y;
	vec3 c = mix(hor, top, smoothstep(-0.05, 0.55, y));
	if (night > 0.01 && y > 0.0) {
		vec2 uv = EYEDIR.xz / (y + 0.35) * 9.0; vec2 i = floor(uv), f = fract(uv) - 0.5;
		float s = h2(i); vec2 off = (vec2(h2(i + 3.1), h2(i + 7.7)) - 0.5) * 0.6;
		float tw = 0.65 + 0.35 * sin(TIME * (1.0 + s * 3.0) + s * 40.0);
		c += vec3(1.0, 0.95, 0.75) * step(0.55, s) * (1.0 - smoothstep(0.03, 0.09, length(f - off))) * tw * night;
	}
	COLOR = c;
}
