shader_type spatial;
render_mode specular_disabled;

uniform sampler2D terrain_colors : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 snow_color : source_color = vec4(0.82, 0.87, 0.91, 1.0);
uniform float snow_mix = 0.0;

varying vec2 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec3 terrain = texture(terrain_colors, ground_position / 108.0).rgb;
	ALBEDO = mix(terrain, snow_color.rgb, snow_mix);
	ROUGHNESS = 1.0;
}
