shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
// Hierba, flores y copas: se mecen con el viento. El color de instancia multiplica al del vértice.
global uniform float daylight;
global uniform float wind;
uniform float sway = 0.10;
uniform float rim = 0.35;
uniform float snow = 0.0;
varying float up;
void vertex() {
	up = NORMAL.y;
	vec3 o = MODEL_MATRIX[3].xyz;
	float a = TIME * 1.7 + o.x * 0.7 + o.z * 0.5;
	float k = max(VERTEX.y, 0.0) * sway * wind;
	VERTEX.x += (sin(a) + 0.4 * sin(a * 2.3 + 1.0)) * k;
	VERTEX.z += cos(a * 0.8) * k * 0.6;
	float top = clamp(VERTEX.y * 2.2, 0.0, 1.0);
	COLOR.rgb *= mix(0.80, 1.06, top);
}
void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(1.6));
	base = mix(base, vec3(0.86, 0.93, 1.0), smoothstep(0.10, 0.45, up) * snow);
	base *= mix(vec3(0.34, 0.40, 0.36), vec3(1.0), smoothstep(0.10, 0.80, UV.x));
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = base;
	ROUGHNESS = 1.0;
	EMISSION = (base * 0.6) * f * rim * mix(0.25, 1.0, daylight);
}
