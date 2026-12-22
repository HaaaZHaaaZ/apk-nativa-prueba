shader_type canvas_item;
uniform float r = 0.0; uniform vec2 size = vec2(720.0, 1280.0); uniform vec4 col : source_color = vec4(1.0, 0.62, 0.72, 1.0);
void fragment() { vec2 p = (UV - 0.5) * size; float m = length(size) * 0.5; float d = length(p) - r * m;
	COLOR = vec4(mix(vec3(1.0), col.rgb, smoothstep(24.0, 28.0, d)), smoothstep(-1.5, 1.5, d)); }
