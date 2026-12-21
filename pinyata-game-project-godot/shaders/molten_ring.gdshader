shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform bool popped = false;

float twinkle(vec2 p, float radius) {
	float blade = 0.75 + 0.25 * cos(5.0 * atan(p.y, p.x) + 0.75);
	float d = length(p) / radius;
	return 1.0 - smoothstep(blade - 0.13,blade,d) + 0.56 * exp(-d * d);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.5;
	float r = length(p);
	float gap = abs(r - 1.0);
	float line = 1.0 - smoothstep(0.006, 0.011 + fwidth(r), gap);
	float bloom = exp(-22.0 * gap);
	float glint = pow(max(0.0, cos(atan(p.y, p.x) * 11.0)), 18.0);
	vec3 gold = vec3(1.0, 0.42, 0.046) * (bloom + glint * bloom * 0.55);
	ALBEDO = gold + vec3(1.0, 0.93, 0.52) * line;
	if (popped) {
		float spark = twinkle(p - vec2(0.48,0.49),0.15)
			+ twinkle(p - vec2(-0.67,-0.37),0.12)
			+ twinkle(p - vec2(-0.19,0.79),0.08)
			+ twinkle(p - vec2(0.7,-0.18),0.1);
		ALBEDO += vec3(1.6, 1.06, 0.15) * spark;
	}
	ALPHA = strength;
}

