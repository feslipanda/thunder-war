shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec4 base_color : source_color = vec4(0.34, 0.38, 0.23, 1.0);
uniform vec4 rock_color : source_color = vec4(0.42, 0.36, 0.26, 1.0);
uniform vec4 dry_color : source_color = vec4(0.46, 0.40, 0.28, 1.0);
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D grass_detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D snow_detail : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

float surface_height(vec2 uv, float stone, float snow) {
	float grass = texture(grass_detail, uv).r;
	float soil = texture(soil_detail, uv).r;
	float height = mix(grass, soil, stone);
	if (snow_cover > 0.01) {
		height = mix(height, texture(snow_detail, uv).r, snow);
	}
	return height;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 p = world_pos.xz;
	float distance_to_view = length(VERTEX);
	float detail = 1.0 - smoothstep(35.0, 160.0, distance_to_view);
	float broad = noise2(p * 0.012);
	float patches = noise2(p * 0.047 + vec2(12.4, 8.1));
	float grain = noise2(p * 0.72);
	float slope = 1.0 - clamp(normalize(world_normal).y, 0.0, 1.0);
	float stone = smoothstep(0.13, 0.43, slope + (patches - 0.5) * 0.10);
	vec3 ground = mix(base_color.rgb, dry_color.rgb, clamp(broad * 0.72 + patches * 0.28, 0.0, 1.0));
	vec3 rock = rock_color.rgb * mix(0.82, 1.13, patches);
	vec3 color = mix(ground, rock, stone);
	float snow = snow_cover * (1.0 - smoothstep(0.17, 0.48, slope + (patches - 0.5) * 0.11));
	vec3 snow_color = mix(base_color.rgb, dry_color.rgb, 0.56 + patches * 0.35);
	color = mix(color, snow_color, snow);
	vec2 detail_uv = p / 18.0;
	float surface_grain = 0.5;
	if (detail > 0.001) {
		surface_grain = surface_height(detail_uv, stone, snow);
	}
	color *= 1.0 + ((grain - 0.5) * 0.10 + (surface_grain - 0.5) * 0.55) * detail;
	ALBEDO = color;
	ROUGHNESS = mix(0.92, 0.74, snow) + (grain - 0.5) * 0.05 * detail;
	METALLIC = 0.0;
	AO = mix(0.86, 1.0, patches);
	if (detail > 0.001) {
		float nx = surface_height(detail_uv + vec2(0.0009765625, 0.0), stone, snow) - surface_grain;
		float nz = surface_height(detail_uv + vec2(0.0, 0.0009765625), stone, snow) - surface_grain;
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(-nx, 0.0, -nz) * detail * 1.4);
	}
}
