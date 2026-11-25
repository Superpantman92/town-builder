shader_type spatial;

uniform vec4 field_green : source_color;
uniform vec4 shade_green : source_color = vec4(0.36, 0.59, 0.30, 1.0);
uniform vec4 meadow_green : source_color = vec4(0.43, 0.66, 0.34, 1.0);
uniform vec4 sunlit_green : source_color = vec4(0.48, 0.69, 0.35, 1.0);
uniform vec2 yard_centre;
uniform vec2 gate_outward;
uniform float wall_radius;

varying vec2 world_xz;

float hash_cell(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float ground_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 blend = fract(point);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(
		mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + vec2(1.0, 1.0)), blend.x),
		blend.y
	);
}

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 offset = world_xz - yard_centre;
	float radius = length(offset);
	vec3 grass = field_green.rgb;
	if (radius < wall_radius + 1.8) {
		float mottling = ground_noise(world_xz * 0.20) * 0.79
			+ ground_noise(world_xz * 0.52 + vec2(4.1, 7.3)) * 0.21;
		vec3 yard = mix(shade_green.rgb, meadow_green.rgb, smoothstep(0.19, 0.55, mottling));
		yard = mix(yard, sunlit_green.rgb, smoothstep(0.51, 0.84, mottling));

		float at_wall = smoothstep(wall_radius - 2.8, wall_radius + 0.1, radius);
		float across_gate = abs(dot(offset, vec2(gate_outward.y, -gate_outward.x)));
		float gate_gap = step(0.0, dot(offset, gate_outward)) * (1.0 - smoothstep(1.4, 2.6, across_gate));
		yard *= 1.0 - 0.16 * at_wall * (1.0 - gate_gap);
		grass = mix(yard, grass, smoothstep(wall_radius + 0.15, wall_radius + 1.8, radius));
	}
	ALBEDO = grass;
	ROUGHNESS = 1.0;
}
