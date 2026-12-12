shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.16, 0.24, 0.10, 1.0);
uniform vec4 highlight_color : source_color = vec4(0.28, 0.36, 0.16, 1.0);
uniform float wind_strength = 0.025;
uniform float wind_speed = 0.8;

float hash21(vec2 p) {
	p = fract(p * vec2(213.41, 389.73));
	p += dot(p, p + 21.31);
	return fract(p.x * p.y);
}

void vertex() {
	float phase = TIME * wind_speed + hash21(vec2(float(INSTANCE_ID), 17.0));
	VERTEX.x += sin(phase + VERTEX.z * 1.7) * wind_strength * clamp(VERTEX.y, 0.0, 1.0);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float variation = hash21(wp.xz * 0.42);
	ALBEDO = mix(base_color.rgb, highlight_color.rgb, variation);
	ROUGHNESS = 0.82;
	METALLIC = 0.0;
}
