shader_type spatial;
uniform bool hazard = false;
uniform float damage : hint_range(0.0, 1.0) = 0.0;
varying vec2 panel;
void vertex() {
	panel = VERTEX.xz;
}
void fragment() {
	vec3 paint = hazard ? vec3(0.82, 0.035, 0.054) : vec3(0.012, 0.45, 0.33);
	float radius = length(panel);
	float tear = abs(sin(atan(panel.y, panel.x + 0.0001) * 3.0 + sin(radius * 32.0) * 0.55));
	float ink = (1.0 - smoothstep(0.10, 0.19 + damage * 0.25, tear))
		* smoothstep(0.48 - damage * 0.45, 0.56 - damage * 0.45, radius)
		* smoothstep(0.0, 0.12, damage);
	ALBEDO = mix(paint, vec3(0.018, 0.009, 0.032), ink);
	ROUGHNESS = 0.76;
}
