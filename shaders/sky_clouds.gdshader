shader_type sky;

uniform vec3 sky_top : source_color = vec3(0.16, 0.42, 0.80);
uniform vec3 sky_horizon : source_color = vec3(0.68, 0.80, 0.90);
uniform vec3 ground_color : source_color = vec3(0.28, 0.25, 0.19);
uniform vec3 sun_color : source_color = vec3(1.0, 0.94, 0.82);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.05;
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(sky_horizon, sky_top, pow(h, 0.55));

	if (dir.y < 0.0) {
		col = mix(sky_horizon, ground_color, clamp(-dir.y * 4.0, 0.0, 1.0));
	} else {
		// Güneş diski ve halesi
		vec3 sun_dir = normalize(LIGHT0_DIRECTION);
		float sun_dot = max(dot(dir, sun_dir), 0.0);
		float sun_disc = smoothstep(0.9985, 0.9994, sun_dot);
		float sun_halo = pow(sun_dot, 24.0) * 0.45 + pow(sun_dot, 4.0) * 0.12;
		col += sun_color * (sun_disc * 3.0 + sun_halo);

		// Hareketli bulutlar
		if (dir.y > 0.02) {
			vec2 uv = dir.xz / (dir.y + 0.18) * 1.4 + vec2(TIME * 0.008, TIME * 0.004);
			float c = fbm(uv);
			float cloud_mask = smoothstep(0.48, 0.78, c) * smoothstep(0.02, 0.22, dir.y);
			vec3 cloud_col = mix(vec3(0.75, 0.79, 0.84), vec3(1.0, 0.98, 0.94), smoothstep(0.45, 0.85, c));
			col = mix(col, cloud_col, cloud_mask * 0.85);
		}
	}

	COLOR = col;
}
