shader_type spatial;
// Agua oceano/lago para Zurbibal (Forward+ / Godot 4.x).
// NO unshaded: recibe luz de sol y linterna.
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;

uniform vec4 water_color : source_color = vec4(0.06, 0.28, 0.50, 0.68);
uniform vec4 deep_color : source_color = vec4(0.02, 0.16, 0.34, 0.84);
uniform vec3 reflection_color : source_color = vec3(0.80, 0.92, 1.0);

uniform sampler2D wave_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;

uniform float wave_speed : hint_range(0.0, 3.0) = 0.35;
uniform float wave_strength : hint_range(0.0, 1.5) = 0.12;
uniform float wave_scale : hint_range(0.01, 1.0) = 0.10;
uniform float shore_distance : hint_range(0.1, 20.0) = 2.5;
uniform float fresnel_power : hint_range(0.5, 8.0) = 4.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.10;
uniform float specular_value : hint_range(0.0, 1.0) = 0.85;
uniform float noise_strength : hint_range(0.0, 2.0) = 0.8;

varying vec3 world_pos_v;

float wave_height(vec2 p) {
	float t = TIME * wave_speed;
	float n = texture(wave_noise, p * wave_scale * 0.25 + vec2(t * 0.03, t * 0.02)).r;
	float n2 = texture(wave_noise, p * wave_scale * 0.55 - vec2(t * 0.02, t * 0.04)).r;
	float w1 = sin(p.x * 0.42 + t * 1.2 + n * 2.0) * 0.45;
	float w2 = sin(p.y * 0.68 - t * 0.9 + n2 * 2.5) * 0.30;
	float w3 = sin((p.x + p.y) * 0.22 + t * 0.7) * 0.25;
	float w4 = sin((p.x * 0.7 - p.y * 0.5) * 0.35 - t * 0.5 + n * 1.5) * 0.15;
	return (w1 + w2 + w3 + w4) * wave_strength * (0.65 + n * noise_strength);
}

void vertex() {
	world_pos_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += wave_height(world_pos_v.xz);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(cross(dFdx(wp), dFdy(wp)));
	if (NORMAL.y < 0.0) {
		NORMAL = -NORMAL;
	}

	// Profundidad para orilla (si depth texture disponible).
	float depth_raw = texture(depth_texture, SCREEN_UV).r;
	vec4 scene_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth_raw, 1.0);
	scene_view.xyz /= scene_view.w;
	float scene_linear = -scene_view.z;
	float water_linear = -VERTEX.z;
	float depth_diff = max(scene_linear - water_linear, 0.0);
	float shore_fade = clamp(depth_diff / shore_distance, 0.0, 1.0);
	float shore_edge = clamp(depth_diff / 0.45, 0.0, 1.0);

	// Fresnel: de frente mas transparente, rasante mas reflejo/opaco.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), fresnel_power);

	// Color base azul verdoso, mas profundo lejos de orilla.
	vec3 col = mix(water_color.rgb, deep_color.rgb, shore_fade * 0.65);
	col = mix(col, reflection_color, fresnel * 0.30);

	float n = texture(wave_noise, wp.xz * wave_scale * 0.5 + vec2(TIME * 0.05, TIME * 0.03)).r;
	col += vec3(0.02, 0.04, 0.05) * n;

	// Alpha: frente mas transparente, rasante mas opaco. Un poco mas oscuro/opaco.
	float alpha_base = mix(water_color.a, deep_color.a, shore_fade * 0.5) * mix(0.80, 1.0, fresnel);
	alpha_base = clamp(alpha_base, 0.45, 0.84);
	// En la orilla hacer un poco mas transparente para ver transicion.
	alpha_base *= mix(0.55, 1.0, shore_edge);

	// Si la camara esta bajo el agua, no tapar la vista con una placa opaca.
	bool underwater = CAMERA_POSITION_WORLD.y < (wp.y - 0.05);
	if (underwater) {
		col = mix(col, vec3(0.08, 0.28, 0.42), 0.35);
		alpha_base = 0.18;
		ROUGHNESS = 0.35;
	} else {
		ROUGHNESS = mix(0.14, roughness_value, shore_fade);
	}

	ALBEDO = col;
	ALPHA = alpha_base;
	SPECULAR = specular_value;
	METALLIC = 0.0;
}
