shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform vec4 primary : source_color;
uniform vec4 secondary : source_color;
uniform vec4 trim : source_color;
uniform float damage : hint_range(0.0, 1.0) = 0.0;
uniform float flash = 0.0;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

vec2 seed_point(vec2 cell) {
	vec2 h = vec2(dot(cell, vec2(37.7, 91.3)), dot(cell, vec2(63.1, 42.5)));
	return 0.18 + 0.64 * fract(sin(h) * 4513.13);
}

// Distance between the two closest cell samples narrows at the paper seams.
float crack_map(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float nearest = 10.0;
	float second = 10.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			vec2 d = offset + seed_point(cell + offset) - f;
			float d2 = dot(d, d);
			second = min(second, max(nearest, d2));
			nearest = min(nearest, d2);
		}
	}
	return sqrt(second) - sqrt(nearest);
}

void fragment() {
	vec3 v = local_point;
	// Staggered rows of broad cut paper, visible on top as well as sides.
	float row = (v.y - v.z * 0.88) * 3.7;
	float strip = v.x * 5.0 + 0.5 * floor(row);
	float seam = abs(fract(strip) - 0.5);
	float lip = fract(row) + seam * 0.12;
	float band = mod(floor(row), 3.0);
	vec3 paper = mix(primary.rgb, secondary.rgb, step(0.5, band));
	paper = mix(paper, trim.rgb, step(1.5, band));
	paper *= 0.68 + 0.32 * smoothstep(0.04, 0.19, lip);
	paper *= 1.0 - 0.32 * step(0.44, seam) * step(0.36, lip);
	if (damage > 0.0) {
		vec2 p = vec2(v.x + v.y * 0.27, v.z - v.y * 0.62);
		float edge = crack_map(p * 3.25 + 0.25);
		float reveal = smoothstep(0.0, 0.18, damage * 1.45 - length(p - vec2(0.1, -0.2)));
		float width = 0.045 + damage * 0.105;
		paper = mix(paper, vec3(1.0, 0.94, 0.72), reveal * (1.0 - smoothstep(width, width + 0.08, edge)));
		paper = mix(paper, vec3(0.033, 0.008, 0.06), reveal * (1.0 - smoothstep(width - 0.025, width, edge)));
	}
	ALBEDO = paper;
	ROUGHNESS = 0.92;
	EMISSION = paper * 0.12 + vec3(flash * 0.85);
}
