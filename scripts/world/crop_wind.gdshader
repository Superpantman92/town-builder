shader_type spatial;

uniform bool withered = false;

void vertex() {
	// Crop roots stay in the soil. A travelling wave bends the heads.
	float stalk = clamp(VERTEX.y - 0.35, 0.0, 0.55);
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float gust = sin(TIME * 2.3 + dot(world, vec2(0.65, 0.46)));
	stalk *= withered ? 0.15 : 1.0;
	VERTEX.x += stalk * (0.10 + 0.24 * gust);
	VERTEX.z += stalk * 0.15 * sin(TIME * 1.8 + world.y * 0.9);
}

void fragment() {
	ALBEDO = withered ? mix(COLOR.rgb * 0.55, vec3(0.43, 0.36, 0.28), 0.72) : COLOR.rgb;
	ROUGHNESS = 0.88;
}
