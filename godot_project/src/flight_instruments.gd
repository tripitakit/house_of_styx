class_name FlightInstruments
extends Control
## Strumento di volo in ottone (200x160 px): orizzonte artificiale con fascia di cabrata
## ottimale (+8..+15 gradi), variometro (+-15 m/s) e barra dell'angolo d'attacco con la
## soglia di stallo (19.5 gradi).

const INSTRUMENT_SIZE: Vector2 = Vector2(200.0, 160.0)
const OPTIMAL_CLIMB_MIN_DEG: float = 8.0
const OPTIMAL_CLIMB_MAX_DEG: float = 15.0
const STALL_AOA_DEG: float = 19.5
const VARIO_RANGE_MS: float = 15.0
const AOA_SCALE_DEG: float = 25.0
const HORIZON_RADIUS_PX: float = 58.0
const PIXELS_PER_DEG: float = 1.9

const BRASS: Color = Color(0.85, 0.66, 0.3)
const BRASS_DARK: Color = Color(0.4, 0.28, 0.12)
const SKY: Color = Color(0.86, 0.66, 0.36)
const DEPTHS: Color = Color(0.36, 0.2, 0.09)
const BAND: Color = Color(0.35, 1.0, 0.45, 0.45)
const OK_GREEN: Color = Color(0.4, 1.0, 0.5)
const ALERT_RED: Color = Color(1.0, 0.3, 0.2)

var pitch_deg: float = 0.0
var roll_deg: float = 0.0
var vertical_speed: float = 0.0
var aoa_deg: float = 0.0
var is_stalled_aoa: bool = false
var is_flying: bool = false


func _ready() -> void:
	custom_minimum_size = INSTRUMENT_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func update_from_telemetry(data: Dictionary) -> void:
	pitch_deg = _num(data.get("pitch_deg", 0.0))
	roll_deg = _num(data.get("roll_deg", 0.0))
	vertical_speed = _num(data.get("vertical_speed", 0.0))
	aoa_deg = _num(data.get("aoa_deg", 0.0))
	is_stalled_aoa = bool(data.get("is_stalled_aoa", false))
	is_flying = int(_num(data.get("state", 1))) == 1
	queue_redraw()


static func normalized_vario(vertical_speed_ms: float) -> float:
	if is_nan(vertical_speed_ms) or is_inf(vertical_speed_ms):
		return 0.0
	return clampf(vertical_speed_ms / VARIO_RANGE_MS, -1.0, 1.0)


static func is_in_optimal_climb(pitch_deg_val: float, aoa_deg_val: float) -> bool:
	if is_nan(pitch_deg_val) or is_nan(aoa_deg_val):
		return false
	return pitch_deg_val >= OPTIMAL_CLIMB_MIN_DEG and pitch_deg_val <= OPTIMAL_CLIMB_MAX_DEG and absf(aoa_deg_val) < STALL_AOA_DEG


func is_aoa_alarm() -> bool:
	return is_stalled_aoa or absf(aoa_deg) >= STALL_AOA_DEG


## Poligono del cerchio tagliato dal semipiano dot(p - c, n) >= d (Sutherland-Hodgman).
static func clip_circle_halfplane(center: Vector2, radius: float, n: Vector2, d: float, segments: int = 48) -> PackedVector2Array:
	var circle := PackedVector2Array()
	for i in range(segments):
		var a := TAU * float(i) / float(segments)
		circle.append(center + Vector2(cos(a), sin(a)) * radius)
	var out := PackedVector2Array()
	for i in range(circle.size()):
		var p := circle[i]
		var q := circle[(i + 1) % circle.size()]
		var dp := (p - center).dot(n) - d
		var dq := (q - center).dot(n) - d
		if dp >= 0.0:
			out.append(p)
		if (dp >= 0.0) != (dq >= 0.0):
			out.append(p.lerp(q, dp / (dp - dq)))
	return out


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var rect := Rect2(Vector2.ZERO, INSTRUMENT_SIZE)
	draw_rect(rect, Color(0.08, 0.05, 0.02, 0.78))
	draw_rect(rect, BRASS, false, 2.0)

	# Orizzonte artificiale: il semipiano "profondita'" ruota col rollio e scorre col beccheggio.
	var c := Vector2(70.0, 80.0)
	var r := HORIZON_RADIUS_PX
	var phi := deg_to_rad(-roll_deg)
	var n := Vector2(-sin(phi), cos(phi))
	var along := Vector2(cos(phi), sin(phi))
	var pitch_px := clampf(pitch_deg, -60.0, 60.0) * PIXELS_PER_DEG
	draw_circle(c, r, SKY)
	var ground := clip_circle_halfplane(c, r, n, pitch_px)
	if ground.size() >= 3:
		draw_colored_polygon(ground, DEPTHS)
	# Fascia di cabrata ottimale (+8..+15 gradi sopra l'orizzonte).
	var lo := (clampf(pitch_deg, -60.0, 60.0) - OPTIMAL_CLIMB_MAX_DEG) * PIXELS_PER_DEG
	var hi := (clampf(pitch_deg, -60.0, 60.0) - OPTIMAL_CLIMB_MIN_DEG) * PIXELS_PER_DEG
	var half_w := 26.0
	var band := PackedVector2Array([
		c + n * lo - along * half_w, c + n * lo + along * half_w,
		c + n * hi + along * half_w, c + n * hi - along * half_w])
	var band_inside := true
	for p in band:
		band_inside = band_inside and p.distance_to(c) < r
	if band_inside:
		draw_colored_polygon(band, BAND)
	# Tacche di beccheggio +-15 gradi.
	for k: float in [-15.0, -10.0, -5.0, 5.0, 10.0, 15.0]:
		var off := (clampf(pitch_deg, -60.0, 60.0) - k) * PIXELS_PER_DEG
		var w := 14.0 if absf(k) == 10.0 else 8.0
		var a := c + n * off - along * w
		var b := c + n * off + along * w
		if a.distance_to(c) < r and b.distance_to(c) < r:
			draw_line(a, b, Color(1.0, 0.95, 0.85, 0.8), 1.0)
	draw_arc(c, r, 0.0, TAU, 48, BRASS, 3.0, true)
	# Sagoma fissa del velivolo in ottone.
	var sym_col := OK_GREEN if is_in_optimal_climb(pitch_deg, aoa_deg) and is_flying else BRASS.lightened(0.2)
	draw_polyline(PackedVector2Array([c + Vector2(-24, 0), c + Vector2(-9, 0), c + Vector2(-4, 5), c + Vector2(0, 0),
		c + Vector2(4, 5), c + Vector2(9, 0), c + Vector2(24, 0)]), sym_col, 2.5, true)

	# Variometro: colonnina dal centro (verde in salita, rossa in discesa).
	var vx := 146.0
	var top := 20.0
	var bottom := 140.0
	var mid := (top + bottom) * 0.5
	draw_rect(Rect2(vx, top, 16.0, bottom - top), BRASS_DARK)
	var vn := normalized_vario(vertical_speed)
	var fill_h := vn * (bottom - top) * 0.5
	var vcol := OK_GREEN if vn >= 0.0 else ALERT_RED
	draw_rect(Rect2(vx + 2.0, mid - maxf(fill_h, 0.0), 12.0, absf(fill_h)), vcol)
	draw_line(Vector2(vx - 2.0, mid), Vector2(vx + 18.0, mid), BRASS, 1.5)
	draw_rect(Rect2(vx, top, 16.0, bottom - top), BRASS, false, 1.0)

	# Barra AoA con soglia di stallo.
	var ax := 172.0
	draw_rect(Rect2(ax, top, 16.0, bottom - top), BRASS_DARK)
	var aoa_n := clampf(absf(aoa_deg) / AOA_SCALE_DEG, 0.0, 1.0)
	var acol := ALERT_RED if is_aoa_alarm() else Color(0.95, 0.85, 0.5)
	draw_rect(Rect2(ax + 2.0, bottom - aoa_n * (bottom - top), 12.0, aoa_n * (bottom - top)), acol)
	var stall_y := bottom - (STALL_AOA_DEG / AOA_SCALE_DEG) * (bottom - top)
	draw_line(Vector2(ax - 3.0, stall_y), Vector2(ax + 19.0, stall_y), ALERT_RED, 2.0)
	draw_rect(Rect2(ax, top, 16.0, bottom - top), BRASS, false, 1.0)

	if font != null:
		draw_string(font, Vector2(vx - 2.0, 154.0), "VAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, BRASS.lightened(0.3))
		draw_string(font, Vector2(ax - 2.0, 154.0), "AoA", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, BRASS.lightened(0.3))
		draw_string(font, Vector2(10.0, 154.0), "%+.0f / %+.0f" % [pitch_deg, roll_deg], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, BRASS.lightened(0.3))


static func _num(v: Variant) -> float:
	if not (v is float or v is int):
		return 0.0
	var f := float(v)
	return 0.0 if (is_nan(f) or is_inf(f)) else f
