shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.16, 0.24, 0.10, 1.0);
uniform vec4 highlight_color : source_color = vec4(0.28, 0.36, 0.16, 1.0);
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
uniform float wind_strength = 0.012;
uniform float wind_speed = 0.65;

varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(213.41, 389.73));
	p += dot(p, p + 21.31);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	vec3 original_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float near_wind = 1.0 - smoothstep(25.0, 75.0, distance(CAMERA_POSITION_WORLD, original_pos));
	float phase = TIME * wind_speed + dot(MODEL_MATRIX[3].xz, vec2(0.19, 0.13));
	VERTEX.x += sin(phase + VERTEX.z * 0.8) * wind_strength * near_wind * clamp(VERTEX.y + 0.6, 0.0, 1.0);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float variation = noise2(world_pos.xz * 0.23);
	vec3 leaves = mix(base_color.rgb, highlight_color.rgb, variation);
	float snow = snow_cover * smoothstep(0.22, 0.72, normalize(world_normal).y + (variation - 0.5) * 0.12);
	ALBEDO = mix(leaves, vec3(0.76, 0.82, 0.85), snow);
	ROUGHNESS = mix(0.88, 0.78, snow);
	METALLIC = 0.0;
}
