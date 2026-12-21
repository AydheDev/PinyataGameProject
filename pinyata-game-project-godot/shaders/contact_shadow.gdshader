shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float opacity : hint_range(0.0, 1.0) = 0.65;
void fragment(){
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.009, 0.004, 0.018);
	ALPHA = opacity * (1.0 - smoothstep(0.08, 1.0, r));
}
