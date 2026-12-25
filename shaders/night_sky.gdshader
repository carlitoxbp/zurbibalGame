shader_type sky;
// Cielo dinamico dia/atardecer/noche para Zurbibal (Forward+).

uniform vec3 day_top : source_color = vec3(0.24, 0.52, 0.90);
uniform vec3 day_horizon : source_color = vec3(0.66, 0.84, 0.96);
uniform vec3 sunset_top : source_color = vec3(0.22, 0.18, 0.42);
uniform vec3 sunset_horizon : source_color = vec3(0.98, 0.52, 0.28);
uniform vec3 night_top : source_color = vec3(0.04, 0.07, 0.16);
uniform vec3 night_horizon : source_color = vec3(0.08, 0.13, 0.24);
uniform vec3 ground_day : source_color = vec3(0.28, 0.33, 0.28);
uniform vec3 ground_night : source_color = vec3(0.03, 0.04, 0.08);

uniform float day_factor : hint_range(0.0, 1.0) = 1.0;      // 1 = dia, 0 = noche
uniform float sunset_factor : hint_range(0.0, 1.0) = 0.0;   // 1 = atardecer/amanecer
uniform float star_intensity : hint_range(0.0, 3.0) = 1.4;
uniform float moon_intensity : hint_range(0.0, 2.0) = 0.8;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.45;
uniform float cloud_speed : hint_range(0.0, 0.2) = 0.01;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise2(p);
		p *= 2.0;
		a *= 0.55;
	}
	return v;
}

void sky() {
	float y = clamp(EYEDIR.y, -1.0, 1.0);
	float t = clamp(y * 0.5 + 0.5, 0.0, 1.0);

	// Paleta base dia/noche.
	vec3 top = mix(night_top, day_top, day_factor);
	vec3 hor = mix(night_horizon, day_horizon, day_factor);
	top = mix(top, sunset_top, sunset_factor * 0.65);
	hor = mix(hor, sunset_horizon, sunset_factor);

	vec3 sky_col = mix(hor, top, pow(t, 0.55));

	// Suelo del cielo.
	vec3 ground_h = mix(ground_night, ground_day * 0.7, day_factor);
	ground_h = mix(ground_h, sunset_horizon * 0.35, sunset_factor);
	vec3 ground_b = ground_night;
	float gt = clamp(-y, 0.0, 1.0);
	vec3 ground_col = mix(ground_h, ground_b, pow(gt, 0.4));

	vec3 col = (y >= 0.0) ? sky_col : ground_col;

	// Nubes (dia y noche).
	if (y > 0.01) {
		vec3 dir = normalize(EYEDIR);
		vec2 uv = dir.xz / max(dir.y, 0.15);
		uv *= 0.8;
		uv += vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);

		float n1 = fbm(uv * 1.6);
		float n2 = fbm(uv * 3.8 + vec2(3.1, 1.7));
		float clouds = smoothstep(1.05 - cloud_coverage, 1.25 - cloud_coverage * 0.5, n1 * 0.75 + n2 * 0.35);
		// Desvanecer cerca del horizonte y cenit extremo.
		float horizon_fade = smoothstep(0.01, 0.18, y);
		float high_fade = 1.0 - smoothstep(0.75, 1.0, y) * 0.35;
		clouds *= horizon_fade * high_fade;

		vec3 cloud_day = vec3(0.95, 0.96, 0.98);
		vec3 cloud_sunset = vec3(1.0, 0.62, 0.42);
		vec3 cloud_night = vec3(0.10, 0.13, 0.20);

		vec3 cloud_col = mix(cloud_night, cloud_day, day_factor);
		cloud_col = mix(cloud_col, cloud_sunset, sunset_factor * 0.8);
		// Parte baja de nube un poco mas oscura.
		float shadow = smoothstep(0.2, 0.8, n2);
		cloud_col *= mix(0.75, 1.0, shadow);

		float cloud_alpha = clouds * mix(0.60, 0.98, day_factor);
		cloud_alpha = max(cloud_alpha, clouds * 0.50); // visibles tambien de noche
		col = mix(col, cloud_col, clamp(cloud_alpha, 0.0, 0.98));
	}

	// Estrellas solo de noche (sobre el cielo, detras de nubes densas se aten?an un poco).
	float night_amount = clamp(1.0 - day_factor - sunset_factor * 0.6, 0.0, 1.0);
	if (night_amount > 0.01 && y > 0.0) {
		vec3 dir = normalize(EYEDIR);
		vec3 p = floor(dir * 180.0);
		float r = hash13(p);
		float star = step(0.9975, r);
		float twinkle = 0.7 + 0.3 * sin(TIME * (1.5 + r * 6.0) + r * 20.0);
		col += vec3(star * twinkle * star_intensity * night_amount);
		vec3 p2 = floor(dir * 420.0 + 7.0);
		float r2 = hash13(p2);
		float star2 = step(0.9988, r2) * 0.6;
		col += vec3(star2 * star_intensity * night_amount);
	}

	// Luna simple.
	if (night_amount > 0.01) {
		vec3 moon_dir = normalize(vec3(0.25, 0.55, -0.78));
		float md = dot(normalize(EYEDIR), moon_dir);
		float moon = smoothstep(0.9985, 0.9996, md);
		float moon_glow = smoothstep(0.985, 0.999, md) * 0.08;
		col += vec3(0.9, 0.95, 1.0) * (moon * moon_intensity + moon_glow) * night_amount;
	}

	COLOR = col;
}
