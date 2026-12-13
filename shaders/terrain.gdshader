shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec4 base_color : source_color = vec4(0.34, 0.38, 0.23, 1.0);
uniform vec4 rock_color : source_color = vec4(0.42, 0.36, 0.26, 1.0);
uniform vec4 dry_color : source_color = vec4(0.46, 0.40, 0.28, 1.0);
uniform float detail_strength : hint_range(0.0, 1.0) = 0.35;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.65;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float broad = value_noise(wp.xz * 0.018);
	float fine = value_noise(wp.xz * 0.08);
	float slope = clamp(1.0 - NORMAL.y, 0.0, 1.0);
	vec3 color = mix(base_color.rgb, dry_color.rgb, broad);
	color = mix(color, rock_color.rgb, smoothstep(0.38, 0.82, slope));
	color *= mix(0.92, 1.08, fine);
	float bump = (broad - 0.5) * normal_strength;
	ALBEDO = mix(color, color * clamp(1.0 + bump * 0.22, 0.72, 1.25), detail_strength);
	ROUGHNESS = mix(0.82, 0.96, fine);
	METALLIC = 0.0;
	AO = mix(0.74, 1.0, broad);
}
