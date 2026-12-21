shader_type spatial;
render_mode cull_disabled;
uniform float damage = 0.0;
uniform float previous_damage = 0.0;
uniform float fall = 1.0;

// Blender UV0 holds a per-flap tear threshold and azimuth.
void vertex() {
	if (damage >= UV.x) {
		if (previous_damage >= UV.x || fall >= 1.0) {
			VERTEX = vec3(0.0);
		} else {
			float a = UV.y * TAU;
			VERTEX.xz += vec2(cos(a), sin(a)) * (0.58 + 0.2 * sin(UV.x * 37.0)) * fall;
			VERTEX.y += fall * (0.93 + 0.16 * cos(a * 3.0) - 2.15 * fall);
		}
	}
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(0.74));
	ROUGHNESS = 0.94;
	SPECULAR = 0.16;
}
