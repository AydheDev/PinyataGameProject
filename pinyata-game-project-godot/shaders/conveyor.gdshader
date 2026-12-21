shader_type spatial;
uniform float travel;
uniform float drive;
uniform vec2 metres_per_unit = vec2(1.0);
uniform vec4 surface_tint : source_color = vec4(1.0);
varying vec3 pos;
void vertex(){ pos = VERTEX; }

void fragment(){
	vec2 p = pos.xz * metres_per_unit;
	float lane = fract((p.y - travel) / 1.25);
	float weave = sin(TAU * 52.0 * lane + 24.0 * p.x) * sin(89.0 * p.x - lane * 18.0 * TAU);
	float seam = 1.0 - smoothstep(0.001, 0.014, min(lane, 1.0 - lane));
	float edge = smoothstep(0.43, 0.5, abs(UV.x - 0.5));
	vec3 canvas = mix(vec3(0.205, 0.215, 0.286), vec3(0.30, 0.17, 0.39), drive);
	ALBEDO = canvas * (1.0 + weave * 0.024 - seam * 0.062 - edge * 0.36) * surface_tint.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.13;
}
