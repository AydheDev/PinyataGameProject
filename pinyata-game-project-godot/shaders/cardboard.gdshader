shader_type spatial;
uniform float damage : hint_range(0.0, 1.0) = 0.0;
varying vec3 p;

void vertex() {
	p = VERTEX * 2.0;
}

void fragment() {
	// A ragged opening grows from the crown towards the visible flank.
	float rim = dot(normalize(p), normalize(vec3(-0.45, 1.0, 0.3)));
	rim += 0.065 * sin(24.0 * p.x) + 0.045 * sin(18.0 * p.z);
	float tear = 1.12 - 1.65 * max(0.0, damage - 0.40);
	if (rim > tear) {
		discard;
	}
	float rib = 0.5 + 0.5 * sin(42.0 * p.x + 13.0 * p.z);
	vec3 kraft = mix(vec3(0.36, 0.18, 0.07), vec3(0.52, 0.30, 0.14), rib);
	ALBEDO = mix(kraft, vec3(0.92, 0.62, 0.3), smoothstep(tear - 0.08, tear, rim));
	ROUGHNESS = 0.96;
}
