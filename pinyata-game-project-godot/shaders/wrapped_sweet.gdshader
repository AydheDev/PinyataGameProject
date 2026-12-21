shader_type spatial;
varying vec3 local;
void vertex() {
	float h = abs(VERTEX.y);
	// Cinched wrapper, with flared pleats at both ends.
	float crimp = 1.0 - smoothstep(0.062, 0.167, h) * 0.79;
	float fluting = sin(atan(VERTEX.z, VERTEX.x) * 5.0);
	VERTEX.xz *= crimp + smoothstep(0.17, 0.255, h) * (0.53 + 0.22 * fluting);
	local = VERTEX;
}
void fragment() {
	float stripe = sin((local.y + local.z * 0.42) * 53.0);
	ALBEDO = mix(COLOR.rgb, vec3(1.0,0.97,0.90), smoothstep(0.26,0.58,stripe) * 0.94);
	ROUGHNESS = 0.27;
}

