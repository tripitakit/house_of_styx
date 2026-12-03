// Banco nuvoloso stratificato di Venere, animato dal vento di super-rotazione (+X).
// Rumore fBm procedurale: nessuna texture esterna.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform vec4 cloud_color : source_color = vec4(0.9, 0.75, 0.4, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.55, 0.35, 0.15, 1.0);
uniform float coverage : hint_range(0.0, 1.0) = 0.55;
uniform float opacity : hint_range(0.0, 1.0) = 0.8;
uniform float noise_scale = 0.004;
uniform float wind_speed = 65.0;
uniform float wind_scale = 0.12;
uniform float fade_distance = 1800.0;
uniform float near_fade = 30.0;

varying vec3 world_pos;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		v += amp * value_noise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 drift = vec2(TIME * wind_speed * wind_scale, TIME * 1.5);
	vec2 p = (world_pos.xz - drift) * noise_scale;
	float n = fbm(p);
	float detail = fbm(p * 3.1 + vec2(TIME * 0.02, 0.0));
	float density = smoothstep(1.0 - coverage, 1.0 - coverage + 0.35, n * 0.75 + detail * 0.35);

	vec3 col = mix(shadow_color.rgb, cloud_color.rgb, clamp(detail * 1.2, 0.0, 1.0));

	float dist = length(world_pos.xz - CAMERA_POSITION_WORLD.xz);
	float far_fade = 1.0 - smoothstep(fade_distance * 0.6, fade_distance, dist);
	float vertical = abs(CAMERA_POSITION_WORLD.y - world_pos.y);
	float close_fade = smoothstep(0.0, near_fade, vertical);

	ALBEDO = col;
	ALPHA = clamp(density * opacity * far_fade * close_fade, 0.0, 1.0);
}
