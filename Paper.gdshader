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
	float fringe = abs(fract(v.x * 9.0 + v.z * 2.0) - 0.5);
	float band = fract((v.y - v.z * 0.44) * 1.65 + 0.3 + fringe * 0.15);
	vec3 paper = mix(primary.rgb, secondary.rgb, step(0.57, band));
	paper = mix(paper, trim.rgb, step(0.82, band));
	paper *= 0.90 + 0.10 * smoothstep(0.0, 0.12, fringe);
	if (damage > 0.0) {
		vec2 p = vec2(v.x + v.y * 0.27, v.z - v.y * 0.62);
		float edge = crack_map(p * 3.25 + 0.25);
		float reveal = smoothstep(0.0, 0.18, damage * 1.45 - length(p - vec2(0.1, -0.2)));
		float width = 0.045 + damage * 0.105;
		paper = mix(paper, vec3(1.0, 0.81, 0.36), reveal * (1.0 - smoothstep(width, width + 0.08, edge)));
		paper = mix(paper, vec3(0.033, 0.008, 0.06), reveal * (1.0 - smoothstep(width - 0.025, width, edge)));
	}
	ALBEDO = paper;
	ROUGHNESS = 0.92;
	EMISSION = paper * 0.12 + vec3(flash * 0.85);
}
