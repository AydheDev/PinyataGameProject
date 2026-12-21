shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.77,0.54,0.75,0.27);
void fragment(){
	vec3 n = normalize(NORMAL);
	float rim = pow(1.0 - max(0.0, dot(n,VIEW)), 2.1);
	float high = smoothstep(0.977, 0.999, dot(n,normalize(vec3(-0.38,0.55,0.75))));
	float band = smoothstep(0.9, 0.997, dot(n,normalize(vec3(0.0,0.748,0.66))));
	float shine = clamp(high * 0.9 + band * 0.65 + rim, 0.0, 1.0);
	ALBEDO = mix(tint.rgb, vec3(1.0,0.965,1.0),shine);
	ALPHA = mix(tint.a,0.92,shine);
}

