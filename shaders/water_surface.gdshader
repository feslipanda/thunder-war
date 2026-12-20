shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform float ice_amount : hint_range(0.0, 1.0) = 0.0;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float distance_fade = 1.0 - smoothstep(80.0, 450.0, length(VERTEX));
	float wave_a = sin(dot(p, vec2(0.63, 0.22)) + TIME * 0.7);
	float wave_b = sin(dot(p, vec2(-0.31, 0.54)) + TIME * 0.5);
	float wave = (wave_a + wave_b) * 0.5;
	vec3 deep = vec3(0.055, 0.19, 0.24);
	vec3 shallow = vec3(0.12, 0.30, 0.34);
	vec3 water = mix(deep, shallow, 0.45 + wave * 0.14 * distance_fade);
	ALBEDO = mix(water, vec3(0.24, 0.36, 0.40), ice_amount * 0.35);
	ROUGHNESS = mix(0.24, 0.48, ice_amount);
	METALLIC = 0.03;
	vec3 ripple = vec3(wave_a * 0.035, 0.0, wave_b * 0.035) * distance_fade * (1.0 - ice_amount * 0.65);
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * ripple);
}
