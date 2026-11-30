shader_type spatial;

// UV2.x is the movement weight authored in tools/blender/units.py.
// Instance custom data supplies the amount and weapon type for this soldier.
void vertex() {
	float amount = INSTANCE_CUSTOM.r * UV2.x;
	float weapon = INSTANCE_CUSTOM.g;
	if (amount != 0.0) {
		if (weapon == 4.0) {
			VERTEX.z += amount;
		} else {
			vec3 pivot;
			mat3 turn;
			float c = cos(amount);
			float s = sin(amount);
			if (weapon == 1.0) {
				pivot = vec3(0.41, 1.53, -0.25); // Sling hand.
				turn = mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c));
			} else {
				pivot = weapon == 2.0 ? vec3(0.37, 0.94, -0.28) : vec3(0.0, 0.83, -0.30);
				turn = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
			}
			VERTEX = pivot + turn * (VERTEX - pivot);
			NORMAL = turn * NORMAL;
		}
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.88;
}
