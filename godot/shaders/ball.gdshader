shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform vec3 c1 : source_color = vec3(1.0, 0.36, 0.42);
uniform vec3 c2 : source_color = vec3(1.0, 0.82, 0.25);
uniform vec3 c3 : source_color = vec3(0.33, 0.70, 1.0);
varying vec3 o;
void vertex() { o = normalize(VERTEX); }
void fragment() {
	float a = fract(atan(o.z, o.x) / 6.28318 + 0.5) * 6.0; int i = int(floor(a));
	vec3 c = i == 0 ? c1 : (i == 2 ? c2 : (i == 4 ? c3 : vec3(1.0, 0.99, 0.96)));
	c = mix(vec3(1.0, 0.99, 0.96), c, step(abs(o.y), 0.94));
	ALBEDO = c; ROUGHNESS = 0.22; SPECULAR = 0.6;
	EMISSION = c * 0.45 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
}
