shader_type canvas_item;
// Effetti sul visore della tuta (100% procedurali): vignetta termica pulsante, gocce e
// colature di acido solforico ai bordi, tunnel visivo da ipossia e lampo da fulmine.
// Tutto agisce sui bordi: il centro visivo resta nitido e con intensita' nulle alpha = 0.
// In prima persona (helmet_visor = 1) aggiunge il vetro curvo del casco: velo Fresnel,
// riflessi che scorrono con beccheggio e rollio, e la cornice di ferro e ottone ai margini.

uniform float heat_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float acid_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float hypoxia_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float flash_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float time_s = 0.0;
uniform float helmet_visor : hint_range(0.0, 1.0) = 0.0;
uniform float helmet_pitch_rad = 0.0;
uniform float helmet_roll_rad = 0.0;
uniform float sun_glint : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Composizione "over" con alpha non premoltiplicato.
vec4 over(vec4 acc, vec3 color, float alpha) {
	float a = clamp(alpha, 0.0, 1.0);
	return vec4(color * a + acc.rgb * (1.0 - a), a + acc.a * (1.0 - a));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p * vec2(1.0, 1.15));
	vec4 acc = vec4(0.0);
	float r_visor = length(p * vec2(0.92, 1.05));

	// Vetro curvo del casco (solo prima persona): sotto gli altri effetti.
	if (helmet_visor > 0.001) {
		// Velo Fresnel: il vetro si schiarisce verso i bordi.
		float fresnel = smoothstep(0.45, 0.98, r_visor);
		acc = over(acc, vec3(0.93, 0.9, 0.82), helmet_visor * fresnel * 0.05);
		// Coordinate del vetro: ruotano col rollio e scorrono col beccheggio.
		float cr = cos(-helmet_roll_rad);
		float sr = sin(-helmet_roll_rad);
		vec2 q = vec2(cr * p.x - sr * p.y, sr * p.x + cr * p.y);
		q.y += clamp(helmet_pitch_rad, -1.2, 1.2) * 0.28;
		float glint = 0.45 + 0.55 * clamp(sun_glint, 0.0, 1.0);
		// Arco di luce del cielo sulla calotta superiore (y < 0 = alto dello schermo).
		float arc_d = abs(length(q - vec2(0.12, 1.05)) - 1.78);
		float arc = exp(-pow(arc_d / 0.04, 2.0)) * smoothstep(-0.25, -0.62, q.y) * (1.0 - smoothstep(0.55, 0.95, abs(q.x - 0.12)));
		acc = over(acc, vec3(1.0, 0.94, 0.78), helmet_visor * arc * glint * 0.22);
		// Contro-riflesso caldo delle nubi sotto, sul lato opposto del vetro.
		float low = smoothstep(0.42, 0.95, q.y) * (1.0 - smoothstep(0.15, 0.85, abs(q.x + 0.3)));
		acc = over(acc, vec3(0.95, 0.6, 0.25), helmet_visor * low * 0.14);
		// Micro-bande speculari ai lati, curve e traslucide, lontane dal mirino centrale.
		float bx = abs(q.x) + 0.16 * q.y * q.y;
		float band = exp(-pow((bx - 0.84) / 0.025, 2.0)) * smoothstep(0.7, 0.2, abs(q.y));
		acc = over(acc, vec3(1.0, 0.97, 0.9), helmet_visor * band * glint * 0.09);
	}

	// Ipossia: tunnel scuro che stringe il campo visivo.
	float tunnel = smoothstep(0.3, 1.1, r);
	acc = over(acc, vec3(0.02, 0.02, 0.06), hypoxia_intensity * tunnel * 0.92);

	// Calore: vignetta rosso-arancio pulsante.
	float heat_edge = smoothstep(0.55, 1.25, r);
	float pulse = 0.8 + 0.2 * sin(time_s * 6.0);
	acc = over(acc, vec3(1.0, 0.28, 0.05), heat_intensity * heat_edge * pulse * 0.85);

	// Acido: gocce che colano lentamente lungo i bordi del visore.
	float acid_edge = smoothstep(0.72, 1.2, r);
	vec2 grid = vec2(44.0, 25.0);
	vec2 cell_uv = UV * grid;
	float column = floor(cell_uv.x);
	float speed = 0.25 + 0.5 * hash21(vec2(column, 7.0));
	cell_uv.y -= time_s * speed;
	vec2 cell = floor(cell_uv);
	vec2 f = fract(cell_uv) - 0.5;
	float present = step(0.62, hash21(cell));
	vec2 jitter = vec2(hash21(cell + 3.1), hash21(cell + 9.7)) - 0.5;
	float drop = smoothstep(0.24, 0.1, length((f - jitter * 0.4) * vec2(1.0, 0.7)));
	float streak = smoothstep(0.08, 0.0, abs(f.x - jitter.x * 0.4)) * smoothstep(-0.5, 0.2, f.y) * 0.35;
	acc = over(acc, vec3(0.78, 0.86, 0.25), acid_intensity * acid_edge * present * max(drop, streak) * 0.6);

	// Lampo elettrico: bagliore bianco-azzurro dai bordi.
	float flash_edge = smoothstep(0.15, 1.1, r);
	acc = over(acc, vec3(0.85, 0.92, 1.0), flash_intensity * flash_edge * 0.6);

	// Cornice del casco (solo prima persona), discreta: un'ombra di ferro brunito solo negli
	// angoli estremi (mai opaca) e un filo d'ottone tenue. Con r_visor < 1.0 non c'e' cornice:
	// i bordi laterali e quasi tutto lo schermo restano liberi per vedere il mondo.
	if (helmet_visor > 0.001) {
		float frame = smoothstep(1.06, 1.38, r_visor);
		acc = over(acc, vec3(0.07, 0.055, 0.04), helmet_visor * frame * 0.5);
		float brass = exp(-pow((r_visor - 1.1) / 0.012, 2.0));
		acc = over(acc, vec3(0.7, 0.52, 0.24), helmet_visor * brass * 0.25);
	}

	COLOR = vec4(acc.a > 0.0001 ? acc.rgb / acc.a : vec3(0.0), acc.a);
}
