shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec4 base_color : source_color = vec4(0.35, 0.38, 0.32, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.55;
uniform float metallic : hint_range(0.0, 1.0) = 0.20;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.12;
uniform float macro_scale = 18.0;
uniform float micro_scale = 76.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

void fragment() {
	float macro = noise3(local_pos * macro_scale);
	float micro = noise3(local_pos * micro_scale);
	float wear = smoothstep(0.58, 0.82, macro * 0.72 + micro * 0.28);
	vec3 color = base_color.rgb * mix(0.86, 1.08, macro);
	color = mix(color, color * 0.72, wear * detail_strength);
	ALBEDO = color;
	METALLIC = metallic;
	ROUGHNESS = clamp(roughness + (micro - 0.5) * 0.10, 0.05, 1.0);
	AO = mix(0.82, 1.0, macro);
}
