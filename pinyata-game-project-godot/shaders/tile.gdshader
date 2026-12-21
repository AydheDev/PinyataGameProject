shader_type spatial;
uniform float drive;
varying vec2 pos;
void vertex(){ pos = VERTEX.xz; }

void fragment(){
	vec2 tile = pos / 1.48;
	vec2 edge = abs(fract(tile) - 0.5);
	float distance_to_seam = 0.5 - max(edge.x, edge.y);
	float bevel = smoothstep(0.0, 0.026, distance_to_seam);
	float checker = mod(floor(tile.x) + floor(tile.y), 2.0);
	vec3 clay = mix(vec3(0.98, 0.48, 0.36), vec3(0.99, 0.52, 0.397), checker);
	ALBEDO = mix(clay, vec3(0.54, 0.116, 0.30), drive) * (0.71 + 0.29 * bevel);
	ROUGHNESS = 0.68;
}
