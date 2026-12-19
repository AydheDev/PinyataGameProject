shader_type spatial;
render_mode cull_disabled;

// Each paper panel shares a tear threshold and launch direction in UV2.
uniform float damage : hint_range(0.0, 1.0) = 0.0;
uniform float previous_damage = 0.0;
uniform float fall = 1.0;

void vertex() {
	if (damage >= UV2.x) {
		if (previous_damage >= UV2.x || fall >= 1.0) {
			// Collapse the entire detached panel once it has fallen away.
			VERTEX = vec3(0.0);
		} else {
			float t = fall;
			float a = UV2.y;
			float speed = 0.48 + 0.23 * sin(37.0 * UV2.x);
			VERTEX.xz += vec2(cos(a), sin(a)) * speed * t;
			VERTEX.y += t * (0.85 + 0.18 * cos(a * 3.0) - 2.15 * t);
			VERTEX.y += 0.075 * sin(12.0 * t + a) * sin(UV.x * 48.0);
		}
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.92;
}
