shader_type spatial;
render_mode depth_draw_never, cull_disabled;

uniform vec4 dust : source_color = vec4(0.48, 0.43, 0.33, 0.58);

void fragment() {
	float radius = length((UV - 0.5) * 2.0);
	float patch = 0.85 + 0.15 * sin(UV.x * 34.0 + sin(UV.y * 25.0));
	ALBEDO = dust.rgb * patch;
	ROUGHNESS = 1.0;
	ALPHA = dust.a * (1.0 - smoothstep(0.48, 1.0, radius));
}
