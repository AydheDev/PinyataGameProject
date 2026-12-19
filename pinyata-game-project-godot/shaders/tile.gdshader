shader_type spatial;
varying vec2 pos;
void vertex(){ pos = VERTEX.xz; }
void fragment(){
	vec2 tile = (pos+vec2(0.5))/3.5;
	vec2 edge = abs(fract(tile)-0.5);
	float grout = smoothstep(0.49,0.5,max(edge.x,edge.y));
	float checker = mod(floor(tile.x)+floor(tile.y),2.0);
	ALBEDO = mix(vec3(0.35,0.61,0.58),vec3(0.38,0.64,0.59),checker)*(1.0-0.07*grout);
	ROUGHNESS = 0.95;
}
