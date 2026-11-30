shader_type spatial;
render_mode cull_disabled;

uniform sampler2D ripple_normals : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 deep_water : source_color = vec4(0.21, 0.43, 0.55, 1.0);
uniform vec4 shoal_water : source_color = vec4(0.39, 0.63, 0.62, 1.0);
uniform vec4 foam_tint : source_color = vec4(0.83, 0.90, 0.80, 1.0);
uniform float flow_speed = 1.0;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// Ribbon UVs run across the river. Lake UVs are radial around (0.5, 0.5).
	float bank = min(UV.x, 1.0 - UV.x);
	if (UV2.x > 0.5 && UV2.x < 1.5) {
		bank = 0.5 - length(UV - vec2(0.5));
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	if (UV2.y > 0.5) {
		float time = TIME * flow_speed;
		vec2 drift = vec2(0.055, 0.022) * time;
		vec2 wave_a = texture(ripple_normals, world_xz * 0.102 + drift).rg * 2.0 - 1.0;
		vec2 wave_b = texture(ripple_normals, world_xz * 0.071 - drift.yx * 0.72).rg * 2.0 - 1.0;
		vec2 waves = wave_a * 0.65 + wave_b * 0.35;
		NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(waves.x * 0.35, 1.0, waves.y * 0.35));
		float shore = 1.0 - smoothstep(0.02, 0.24, bank);
		if (UV2.x > 1.5) {
			shore += 0.45;
		}
		float foam = (1.0 - smoothstep(0.012, 0.058, bank + waves.x * 0.018))
			* smoothstep(-0.14, 0.2, waves.y);
		ALBEDO = mix(deep_water.rgb, shoal_water.rgb, clamp(shore + waves.x * 0.22, 0.0, 1.0));
		ALBEDO = mix(ALBEDO, foam_tint.rgb, foam * 0.62);
		ROUGHNESS = 0.36;
		SPECULAR = 0.42;
	}
}
