shader_type spatial;
uniform float travel;
uniform float drive;
varying vec3 pos;
void vertex(){ pos = VERTEX; }
void fragment(){
	float row = fract((pos.z - travel + abs(pos.x)*0.07)/1.25);
	float seam = smoothstep(0.015,0.046,min(row,1.0-row));
	ALBEDO = mix(vec3(0.028,0.16,0.16),vec3(0.061,0.29,0.30),seam);
	ALBEDO = mix(ALBEDO, mix(vec3(0.14, 0.05, 0.31), vec3(0.24, 0.17, 0.49), seam), drive);
	EMISSION = vec3(0.19, 0.05, 0.36) * drive * (1.0 - seam);
	ROUGHNESS = 0.89;
}
