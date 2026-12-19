shader_type spatial;
uniform float travel;
varying vec3 pos;
void vertex(){ pos = VERTEX; }
void fragment(){
	float row = fract((pos.z - travel + abs(pos.x)*0.07)/1.25);
	float seam = smoothstep(0.015,0.046,min(row,1.0-row));
	ALBEDO = mix(vec3(0.028,0.16,0.16),vec3(0.061,0.29,0.30),seam);
	ROUGHNESS = 0.89;
}
