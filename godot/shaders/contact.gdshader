shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, cull_disabled;
// Sombra de contacto (oclusión ambiental con el suelo). INSTANCE_CUSTOM: medio ancho, medio fondo, radio de esquina, fuerza.
varying vec4 k;
varying vec2 q;
void vertex() { k = INSTANCE_CUSTOM; q = UV * 2.0 - 1.0; }
void fragment() {
	vec2 b = k.xy; float soft = 0.75 + k.z * 0.35;
	vec2 p = q * (b + soft);
	vec2 d = abs(p) - b + k.z;
	float s = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - k.z;
	float a = 1.0 - smoothstep(-k.z * 0.9 - 0.05, soft, s);
	ALBEDO = mix(vec3(1.0), vec3(0.46, 0.38, 0.52), a * a * k.w);
}
