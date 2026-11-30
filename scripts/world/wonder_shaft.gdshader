shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled;

uniform float strength = 0.0;

void fragment() {
	float edge = smoothstep(0.08, 0.74, abs(dot(normalize(NORMAL), normalize(VIEW))));
	float height_fade = smoothstep(0.0, 0.18, 1.0 - UV.y) * (1.0 - smoothstep(0.18, 1.0, 1.0 - UV.y));
	ALBEDO = vec3(1.0, 0.71, 0.27);
	ALPHA = strength * edge * height_fade;
}
