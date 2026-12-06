// Banco nuvoloso stratificato di Venere, animato dal vento di super-rotazione (+X).
// Superficie 3D irregolare: il vertex shader solleva cupole, creste e valli cumuliformi
// (rilievo fino a relief_height metri) e stima la luce del sole sui versanti.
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
// Rilievo 3D (0 = strato piatto, retrocompatibile).
uniform float relief_height = 0.0;
uniform float billow_scale = 0.0021;
uniform vec3 sun_dir = vec3(0.45, 0.8, 0.4);
uniform float deck_seed = 0.0;

varying vec3 world_pos;
varying float crest_factor;
varying float slope_light;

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

// Dettaglio ad alta frequenza del fragment: solo 3 ottave (le altre sono sotto il pixel).
// Normalizzato (0.96875 / 0.875) per mantenere media e contrasto dell'fBm a 5 ottave.
float fbm_detail(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		v += amp * value_noise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		amp *= 0.5;
	}
	return v * 1.1071;
}

// Altezza cumuliforme in [0, 1]: base fBm + cupole arrotondate (cresta del rumore "ridged"
// invertito), cosi' la superficie non e' ne' piatta ne' a onde regolari.
float cloud_relief(vec2 p) {
	float base = fbm(p);
	float domes = pow(1.0 - abs(2.0 * fbm(p * 1.65 + 7.3) - 1.0), 1.4);
	return clamp(base * 0.62 + domes * 0.55 - 0.12, 0.0, 1.0);
}

vec2 relief_coords(vec2 xz) {
	vec2 drift = vec2(TIME * wind_speed * wind_scale, TIME * 1.5);
	return (xz - drift) * billow_scale + vec2(deck_seed * 13.7, deck_seed * 5.3);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = relief_coords(w.xz);
	float h = cloud_relief(p);
	VERTEX.y += (h - 0.35) * relief_height;
	crest_factor = clamp(h, 0.0, 1.0);
	// Versanti rivolti al sole: l'altezza cala andando verso il sole (differenza finita).
	vec2 to_sun = normalize(sun_dir.xz + vec2(0.0001, 0.0));
	float step_m = 40.0;
	float h_sun = cloud_relief(p + to_sun * step_m * billow_scale);
	float slope = (h - h_sun) * relief_height / step_m;
	slope_light = clamp(0.45 + slope * 2.8, 0.0, 1.0);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float dist = length(world_pos.xz - CAMERA_POSITION_WORLD.xz);
	float far_fade = 1.0 - smoothstep(fade_distance * 0.6, fade_distance, dist);
	float vertical = abs(CAMERA_POSITION_WORLD.y - world_pos.y);
	float close_fade = smoothstep(0.0, near_fade, vertical);
	if (far_fade * close_fade <= 0.001) {
		// Fuori da fade_distance (o a filo del piano) ALPHA e' comunque 0: niente fBm per pixel.
		ALBEDO = cloud_color.rgb;
		ALPHA = 0.0;
	} else {
		vec2 drift = vec2(TIME * wind_speed * wind_scale, TIME * 1.5);
		vec2 p = (world_pos.xz - drift) * noise_scale;
		float n = fbm(p);
		float detail = fbm_detail(p * 3.1 + vec2(TIME * 0.02, 0.0));
		float density = smoothstep(1.0 - coverage, 1.0 - coverage + 0.35, n * 0.75 + detail * 0.35);
		// Le cupole sono molto piu' dense delle valli: superficie scolpita e leggibile.
		float relief_on = step(0.001, relief_height);
		density = clamp(density * mix(1.0, 0.65 + 0.7 * crest_factor, relief_on), 0.0, 1.0);

		// Valli e lati in ombra -> shadow_color pieno; creste soleggiate -> cloud_color schiarito (+22%).
		float lit = clamp(detail * 0.4 + crest_factor * 0.45 + slope_light * 0.55 - 0.22, 0.0, 1.0);
		vec3 col = mix(shadow_color.rgb, cloud_color.rgb, mix(clamp(detail * 1.2, 0.0, 1.0), lit, relief_on));
		col = mix(col, min(cloud_color.rgb * 1.22, vec3(1.0)), crest_factor * slope_light * 0.45 * relief_on);

		ALBEDO = col;
		ALPHA = clamp(density * opacity * far_fade * close_fade, 0.0, 1.0);
	}
}
