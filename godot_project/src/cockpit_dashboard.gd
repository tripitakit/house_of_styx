class_name CockpitDashboard
extends Control
## Cruscotto unico in ottone (320x484 px) che sostituisce telemetria testuale, barre risorse
## e strumento di volo separato:
## - fascia alta: altimetro verticale 40-70 km a bande colorate, orizzonte artificiale,
##   variometro e barra dell'angolo d'attacco;
## - fascia centrale: cinque quadranti ad arco (aria, temperatura, vento; spinta, acido) + pressione;
## - fascia bassa: quattro quadranti della tuta (energia, ossigeno + pallone, calore, usura acido).
## Nessun fondo scuro interno: tutti gli strumenti poggiano sullo sfondo traslucido PANEL_BG.
## La geometria riusa gli helper puri di FlightInstruments.

const FlightInstrumentsScript := preload("res://src/flight_instruments.gd")

const DASHBOARD_SIZE: Vector2 = Vector2(320.0, 484.0)
const ALT_MIN_KM: float = 40.0
const ALT_MAX_KM: float = 70.0
const ZONE_BANDS: Array = [
	{"name": "LETHAL_HEAT", "min_km": 40.0, "max_km": 44.0, "color": Color(0.92, 0.18, 0.12)},
	{"name": "DEEPS", "min_km": 44.0, "max_km": 49.0, "color": Color(0.95, 0.52, 0.16)},
	{"name": "TEMPERATE", "min_km": 49.0, "max_km": 59.0, "color": Color(0.28, 0.82, 0.42)},
	{"name": "HIGH_COLONY", "min_km": 59.0, "max_km": 63.8, "color": Color(0.45, 0.78, 0.95)},
	{"name": "RAREFACTION", "min_km": 63.8, "max_km": 70.0, "color": Color(0.75, 0.3, 0.85)},
]

const AIRSPEED_MAX_MS: float = 75.0
const TEMP_MIN_C: float = -45.0
const TEMP_MAX_C: float = 145.0
const TEMP_WARN_C: float = 80.0
const TEMP_LETHAL_C: float = 117.0
const WIND_MAX_MS: float = 115.0
const GAUGE_SWEEP_DEG: float = 240.0
const HORIZON_CENTER: Vector2 = Vector2(154.0, 84.0)
const HORIZON_RADIUS_PX: float = 52.0
const PIXELS_PER_DEG: float = 1.7
const AOA_SCALE_DEG: float = 25.0

const PANEL_BG: Color = Color(0.07, 0.045, 0.02, 0.82)
const BRASS: Color = Color(0.85, 0.66, 0.3)
const BRASS_DARK: Color = Color(0.36, 0.25, 0.1)
const TEXT: Color = Color(1.0, 0.93, 0.8)
const SKY: Color = Color(0.86, 0.66, 0.36)
const DEPTHS: Color = Color(0.36, 0.2, 0.09)
const BAND: Color = Color(0.35, 1.0, 0.45, 0.45)
const OK_GREEN: Color = Color(0.4, 1.0, 0.5)
const ALERT_RED: Color = Color(1.0, 0.3, 0.2)
const AMBER: Color = Color(1.0, 0.72, 0.2)
const ENERGY_BLUE: Color = Color(0.35, 0.75, 1.0)
const OXYGEN_GREEN: Color = Color(0.25, 0.9, 0.6)
const BALLOON_GOLD: Color = Color(1.0, 0.68, 0.2)
const ACID_YELLOW: Color = Color(0.82, 0.95, 0.25)
## Fascia centrale: 5 quadranti di volo in due righe (3 + 2).
const FLIGHT_DIAL_RADIUS: float = 27.0
const FLIGHT_ROW1_Y: float = 200.0
const FLIGHT_ROW2_Y: float = 266.0
const FLIGHT_ROW1_XS: Array = [56.0, 160.0, 264.0]
const FLIGHT_ROW2_XS: Array = [88.0, 232.0]
const PRESSURE_TEXT_X: float = 160.0
const DIVIDER_TOP_Y: float = 166.0
const DIVIDER_SUIT_Y: float = 302.0
## Fascia della tuta: griglia 2x2 di quadranti ad arco + targa del pallone.
const SUIT_DIAL_RADIUS: float = 28.0
const SUIT_ROW1_Y: float = 339.0
const SUIT_ROW2_Y: float = 410.0
const SUIT_COL_LEFT_X: float = 84.0
const SUIT_COL_RIGHT_X: float = 236.0
## Area logica della fascia tuta (solo riferimento per i test: nessun riempimento disegnato).
const SUIT_PANEL_RECT: Rect2 = Rect2(10.0, 302.0, 300.0, 174.0)
const BALLOON_PLAQUE_RECT: Rect2 = Rect2(18.0, 452.0, 284.0, 20.0)
const SUIT_DIAL_BEZEL: float = 3.0
## Lunetta aperta nella bocca inferiore dell'arco (rad oltre la scala): valore ed etichetta restano liberi.
const BEZEL_MOUTH_MARGIN: float = 0.12
const BALLOON_MIN_O2_PCT: float = 16.0

var last_data: Dictionary = {}
var alt_km: float = 52.0
var pitch_deg: float = 0.0
var roll_deg: float = 0.0
var vertical_speed: float = 0.0
var aoa_deg: float = 0.0
var is_stalled_aoa: bool = false
var is_flying: bool = false
var airspeed: float = 0.0
var thrust: float = 0.0
var temp_c: float = 20.0
var wind_speed_ms: float = 65.0
var acid_intensity: float = 0.0
var pressure_bar: float = 1.0
var energy: float = 100.0
var oxygen: float = 100.0
var balloon_stored_o2: float = 0.0
var balloon_active: bool = false
var suit_heat: float = 0.0
var acid_wear: float = 0.0
var wing_integrity: float = 100.0


func _ready() -> void:
	custom_minimum_size = DASHBOARD_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func update_from_telemetry(data: Dictionary) -> void:
	last_data = data
	var atmo: Dictionary = data.get("atmo", {}) if data.get("atmo", {}) is Dictionary else {}
	alt_km = _num(data.get("alt_km", alt_km), alt_km)
	pitch_deg = _num(data.get("pitch_deg", 0.0), 0.0)
	roll_deg = _num(data.get("roll_deg", 0.0), 0.0)
	vertical_speed = _num(data.get("vertical_speed", 0.0), 0.0)
	aoa_deg = _num(data.get("aoa_deg", 0.0), 0.0)
	is_stalled_aoa = bool(data.get("is_stalled_aoa", false))
	is_flying = int(_num(data.get("state", 1), 1.0)) == 1
	airspeed = _num(data.get("airspeed", 0.0), 0.0)
	thrust = clampf(_num(data.get("thrust", 0.0), 0.0), 0.0, 1.0)
	temp_c = _num(atmo.get("temp_c", temp_c), temp_c)
	wind_speed_ms = _num(atmo.get("wind_speed_ms", wind_speed_ms), wind_speed_ms)
	acid_intensity = clampf(_num(atmo.get("acid_intensity", 0.0), 0.0), 0.0, 1.0)
	pressure_bar = _num(atmo.get("pressure_bar", pressure_bar), pressure_bar)
	energy = clampf(_num(data.get("energy", energy), energy), 0.0, 100.0)
	oxygen = clampf(_num(data.get("oxygen", oxygen), oxygen), 0.0, 100.0)
	balloon_stored_o2 = clampf(_num(data.get("balloon_stored_o2", 0.0), 0.0), 0.0, 100.0)
	balloon_active = bool(data.get("balloon_active", false))
	suit_heat = clampf(_num(data.get("suit_heat", 0.0), 0.0), 0.0, 100.0)
	acid_wear = clampf(_num(data.get("acid_wear", 0.0), 0.0), 0.0, 100.0)
	wing_integrity = clampf(_num(data.get("wing_integrity", 100.0), 100.0), 0.0, 100.0)
	queue_redraw()


## Posizione della quota sulla scala dell'altimetro: 0 = 40 km (basso), 1 = 70 km (alto).
static func altitude_to_ratio(alt_km_val: float) -> float:
	if is_nan(alt_km_val):
		return 0.0
	return clampf((alt_km_val - ALT_MIN_KM) / (ALT_MAX_KM - ALT_MIN_KM), 0.0, 1.0)


## Nome della fascia di quota (fuori scala: fascia estrema piu' vicina; NaN: la piu' bassa).
static func zone_name_for_altitude(alt_km_val: float) -> String:
	return str(_band_for(alt_km_val)["name"])


static func zone_color_for_altitude(alt_km_val: float) -> Color:
	return _band_for(alt_km_val)["color"]


static func _band_for(alt_km_val: float) -> Dictionary:
	var a := ALT_MIN_KM if is_nan(alt_km_val) else alt_km_val
	for band: Dictionary in ZONE_BANDS:
		if a < float(band["max_km"]):
			return band
	return ZONE_BANDS[ZONE_BANDS.size() - 1]


## Frazione [0, 1] di un valore su una scala; NaN o scala nulla -> 0.
static func gauge_ratio(value: float, min_val: float, max_val: float) -> float:
	if is_nan(value) or is_nan(min_val) or is_nan(max_val) or is_equal_approx(max_val, min_val):
		return 0.0
	return clampf((value - min_val) / (max_val - min_val), 0.0, 1.0)


# --- Disegno ------------------------------------------------------------------------

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var rect := Rect2(Vector2.ZERO, DASHBOARD_SIZE)
	draw_rect(rect, PANEL_BG)
	draw_rect(rect, BRASS, false, 2.0)
	draw_line(Vector2(8.0, DIVIDER_TOP_Y), Vector2(DASHBOARD_SIZE.x - 8.0, DIVIDER_TOP_Y), BRASS_DARK, 1.0)
	draw_line(Vector2(8.0, DIVIDER_SUIT_Y), Vector2(DASHBOARD_SIZE.x - 8.0, DIVIDER_SUIT_Y), BRASS_DARK, 1.0)
	_draw_altimeter(font)
	_draw_horizon(font)
	_draw_vario_aoa(font)
	_draw_gauges(font)
	_draw_suit_gauges(font)
	_draw_rivets()


func _draw_altimeter(font: Font) -> void:
	var x := 34.0
	var w := 16.0
	var top := 14.0
	var bottom := 136.0
	var h := bottom - top
	for band: Dictionary in ZONE_BANDS:
		var y0 := bottom - altitude_to_ratio(float(band["max_km"])) * h
		var y1 := bottom - altitude_to_ratio(float(band["min_km"])) * h
		var col: Color = band["color"]
		draw_rect(Rect2(x, y0, w, y1 - y0), Color(col.r, col.g, col.b, 0.85))
	draw_rect(Rect2(x, top, w, h), BRASS, false, 1.0)
	var km := ALT_MIN_KM
	while km <= ALT_MAX_KM + 0.01:
		var y := bottom - altitude_to_ratio(km) * h
		draw_line(Vector2(x + w, y), Vector2(x + w + 5.0, y), BRASS, 1.0)
		if font != null:
			draw_string(font, Vector2(x + w + 7.0, y + 4.0), "%d" % int(km), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, TEXT)
		km += 5.0
	# Cursore triangolare luminoso sulla quota corrente.
	var cy := bottom - altitude_to_ratio(alt_km) * h
	var zone_col := zone_color_for_altitude(alt_km)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 2.0, cy), Vector2(x - 14.0, cy - 7.0), Vector2(x - 14.0, cy + 7.0)]), zone_col.lightened(0.35))
	draw_line(Vector2(x - 2.0, cy), Vector2(x + w + 2.0, cy), Color.WHITE, 2.0)
	if font != null:
		draw_string(font, Vector2(10.0, 156.0), "%.1f km" % alt_km, HORIZONTAL_ALIGNMENT_LEFT, 76, 16, zone_col.lightened(0.45))


func _draw_horizon(font: Font) -> void:
	var c := HORIZON_CENTER
	var r := HORIZON_RADIUS_PX
	var phi := deg_to_rad(-roll_deg)
	var n := Vector2(-sin(phi), cos(phi))
	var along := Vector2(cos(phi), sin(phi))
	var p := clampf(pitch_deg, -60.0, 60.0)
	draw_circle(c, r, SKY)
	var ground := FlightInstrumentsScript.clip_circle_halfplane(c, r, n, p * PIXELS_PER_DEG)
	if ground.size() >= 3:
		draw_colored_polygon(ground, DEPTHS)
	var lo := (p - FlightInstrumentsScript.OPTIMAL_CLIMB_MAX_DEG) * PIXELS_PER_DEG
	var hi := (p - FlightInstrumentsScript.OPTIMAL_CLIMB_MIN_DEG) * PIXELS_PER_DEG
	var band := PackedVector2Array([c + n * lo - along * 24.0, c + n * lo + along * 24.0,
		c + n * hi + along * 24.0, c + n * hi - along * 24.0])
	var inside := true
	for q in band:
		inside = inside and q.distance_to(c) < r
	if inside:
		draw_colored_polygon(band, BAND)
	for k: float in [-15.0, -10.0, -5.0, 5.0, 10.0, 15.0]:
		var off := (p - k) * PIXELS_PER_DEG
		var tw := 13.0 if absf(k) == 10.0 else 7.0
		var a := c + n * off - along * tw
		var b := c + n * off + along * tw
		if a.distance_to(c) < r and b.distance_to(c) < r:
			draw_line(a, b, Color(1.0, 0.95, 0.85, 0.8), 1.0)
	draw_arc(c, r, 0.0, TAU, 48, BRASS, 3.0, true)
	var optimal := is_flying and FlightInstrumentsScript.is_in_optimal_climb(pitch_deg, aoa_deg)
	var sym := OK_GREEN if optimal else BRASS.lightened(0.2)
	draw_polyline(PackedVector2Array([c + Vector2(-22, 0), c + Vector2(-8, 0), c + Vector2(-4, 5), c + Vector2(0, 0),
		c + Vector2(4, 5), c + Vector2(8, 0), c + Vector2(22, 0)]), sym, 2.5, true)
	if font != null:
		draw_string(font, Vector2(c.x - 40.0, 156.0), "%+.0f° / %+.0f°" % [pitch_deg, roll_deg], HORIZONTAL_ALIGNMENT_CENTER, 80, 11, TEXT)


func _draw_vario_aoa(font: Font) -> void:
	var top := 14.0
	var bottom := 126.0
	var h := bottom - top
	var mid := (top + bottom) * 0.5
	# Variometro: colonnina dal centro, verde in salita e rossa in discesa.
	var vx := 236.0
	draw_rect(Rect2(vx, top, 18.0, h), BRASS_DARK)
	var vn := FlightInstrumentsScript.normalized_vario(vertical_speed)
	var fill_h := vn * h * 0.5
	draw_rect(Rect2(vx + 2.0, mid - maxf(fill_h, 0.0), 14.0, absf(fill_h)), OK_GREEN if vn >= 0.0 else ALERT_RED)
	draw_line(Vector2(vx - 3.0, mid), Vector2(vx + 21.0, mid), BRASS, 1.5)
	draw_rect(Rect2(vx, top, 18.0, h), BRASS, false, 1.0)
	# Barra AoA con soglia di stallo.
	var ax := 276.0
	draw_rect(Rect2(ax, top, 18.0, h), BRASS_DARK)
	var aoa_n := clampf(absf(aoa_deg) / AOA_SCALE_DEG, 0.0, 1.0)
	var alarm := is_stalled_aoa or absf(aoa_deg) >= FlightInstrumentsScript.STALL_AOA_DEG
	draw_rect(Rect2(ax + 2.0, bottom - aoa_n * h, 14.0, aoa_n * h), ALERT_RED if alarm else Color(0.95, 0.85, 0.5))
	var stall_y := bottom - (FlightInstrumentsScript.STALL_AOA_DEG / AOA_SCALE_DEG) * h
	draw_line(Vector2(ax - 3.0, stall_y), Vector2(ax + 21.0, stall_y), ALERT_RED, 2.0)
	draw_rect(Rect2(ax, top, 18.0, h), BRASS, false, 1.0)
	if font != null:
		draw_string(font, Vector2(vx - 10.0, 142.0), "%+.1f" % vertical_speed, HORIZONTAL_ALIGNMENT_CENTER, 38, 11, OK_GREEN if vn >= 0.0 else ALERT_RED)
		draw_string(font, Vector2(ax - 10.0, 142.0), "%.0f°" % aoa_deg, HORIZONTAL_ALIGNMENT_CENTER, 38, 11, ALERT_RED if alarm else TEXT)
		draw_string(font, Vector2(vx - 10.0, 156.0), "VAR", HORIZONTAL_ALIGNMENT_CENTER, 38, 10, BRASS.lightened(0.3))
		draw_string(font, Vector2(ax - 10.0, 156.0), "AoA", HORIZONTAL_ALIGNMENT_CENTER, 38, 10, BRASS.lightened(0.3))


## Descrizione deterministica dei 5 quadranti di volo (layout, rapporti, zone e colori).
func flight_gauge_specs() -> Array:
	var r := FLIGHT_DIAL_RADIUS
	var warn := gauge_ratio(TEMP_WARN_C, TEMP_MIN_C, TEMP_MAX_C)
	var lethal := gauge_ratio(TEMP_LETHAL_C, TEMP_MIN_C, TEMP_MAX_C)
	var temp_col := ALERT_RED if temp_c >= TEMP_LETHAL_C else (AMBER if temp_c >= TEMP_WARN_C else TEXT)
	var acid_col := ALERT_RED if acid_intensity > 0.7 else (ACID_YELLOW if acid_intensity > 0.25 else TEXT)
	return [
		{"id": "airspeed", "label": "AIR m/s", "center": Vector2(FLIGHT_ROW1_XS[0], FLIGHT_ROW1_Y), "radius": r,
			"value_text": "%.0f" % airspeed, "ratio": gauge_ratio(airspeed, 0.0, AIRSPEED_MAX_MS), "color": TEXT, "zones": []},
		{"id": "temp", "label": "TEMP °C", "center": Vector2(FLIGHT_ROW1_XS[1], FLIGHT_ROW1_Y), "radius": r,
			"value_text": "%.0f°" % temp_c, "ratio": gauge_ratio(temp_c, TEMP_MIN_C, TEMP_MAX_C), "color": temp_col,
			"zones": [[0.0, warn, OK_GREEN], [warn, lethal, AMBER], [lethal, 1.0, ALERT_RED]]},
		{"id": "wind", "label": "WIND m/s", "center": Vector2(FLIGHT_ROW1_XS[2], FLIGHT_ROW1_Y), "radius": r,
			"value_text": "%.0f" % wind_speed_ms, "ratio": gauge_ratio(wind_speed_ms, 0.0, WIND_MAX_MS), "color": TEXT, "zones": []},
		{"id": "thrust", "label": "THRUST %", "center": Vector2(FLIGHT_ROW2_XS[0], FLIGHT_ROW2_Y), "radius": r,
			"value_text": "%.0f%%" % (thrust * 100.0), "ratio": clampf(thrust, 0.0, 1.0), "color": AMBER,
			"zones": [[0.0, 0.7, AMBER.darkened(0.45)], [0.7, 1.0, AMBER]]},
		{"id": "acid", "label": "ACID %", "center": Vector2(FLIGHT_ROW2_XS[1], FLIGHT_ROW2_Y), "radius": r,
			"value_text": "%.0f%%" % (acid_intensity * 100.0), "ratio": clampf(acid_intensity, 0.0, 1.0), "color": acid_col,
			"zones": [[0.0, 0.25, OK_GREEN.darkened(0.45)], [0.25, 0.6, ACID_YELLOW], [0.6, 1.0, ALERT_RED]]},
	]


func _draw_gauges(font: Font) -> void:
	for spec: Dictionary in flight_gauge_specs():
		_draw_arc_gauge(font, spec["center"], float(spec["radius"]), float(spec["ratio"]), str(spec["value_text"]),
			str(spec["label"]), spec["zones"], spec["color"])
	if font != null:
		draw_string(font, Vector2(PRESSURE_TEXT_X - 40.0, FLIGHT_ROW2_Y + 4.0), "P %.2f bar" % pressure_bar,
			HORIZONTAL_ALIGNMENT_CENTER, 80, 11, TEXT)
		draw_string(font, Vector2(PRESSURE_TEXT_X - 40.0, FLIGHT_ROW2_Y + 20.0), "WINGS %.0f%%" % wing_integrity,
			HORIZONTAL_ALIGNMENT_CENTER, 80, 11, wing_status_color(wing_integrity))


## Colore della lettura WINGS: verde >= 75%, ambra >= 40%, rosso sotto (e a rottura).
static func wing_status_color(integrity_pct: float) -> Color:
	var w := _num(integrity_pct, 0.0)
	if w >= 75.0:
		return OK_GREEN
	if w >= 40.0:
		return AMBER
	return ALERT_RED


## Quadrante ad arco di 240 gradi (apertura in basso) senza disco di fondo: lunetta d'ottone,
## pista sottile, zone colorate opzionali, tacche, ago, valore ed etichetta nella bocca dell'arco.
func _draw_arc_gauge(font: Font, c: Vector2, radius: float, ratio: float, value_text: String, label: String,
		zones: Array, value_color: Color = TEXT) -> void:
	var start := deg_to_rad(90.0 + (360.0 - GAUGE_SWEEP_DEG) * 0.5)
	var sweep := deg_to_rad(GAUGE_SWEEP_DEG)
	draw_arc(c, radius + 3.0, start - BEZEL_MOUTH_MARGIN, start + sweep + BEZEL_MOUTH_MARGIN, 40, BRASS, 1.5, true)
	draw_arc(c, radius - 1.0, start, start + sweep, 40, BRASS_DARK, 3.0, true)
	for z: Array in zones:
		draw_arc(c, radius - 1.0, start + sweep * float(z[0]), start + sweep * float(z[1]), 16, z[2], 3.0, true)
	for i in range(7):
		var a := start + sweep * float(i) / 6.0
		var d := Vector2(cos(a), sin(a))
		draw_line(c + d * (radius - 7.0), c + d * (radius - 3.0), BRASS.lightened(0.2), 1.0)
	var na := start + sweep * clampf(ratio, 0.0, 1.0)
	draw_line(c, c + Vector2(cos(na), sin(na)) * (radius - 6.0), Color(1.0, 0.4, 0.25), 2.0, true)
	draw_circle(c, 3.0, BRASS)
	if font != null:
		draw_string(font, Vector2(c.x - 30.0, c.y + 15.0), value_text, HORIZONTAL_ALIGNMENT_CENTER, 60, 13, value_color)
		draw_string(font, Vector2(c.x - 40.0, c.y + 27.0), label, HORIZONTAL_ALIGNMENT_CENTER, 80, 9, BRASS.lightened(0.3))


static func balloon_status_text(oxygen_pct: float, stored_o2_pct: float) -> String:
	if not is_nan(stored_o2_pct) and stored_o2_pct > 0.0:
		return "BALLOON: ACTIVE +%.0f%% O2" % stored_o2_pct
	if not is_nan(oxygen_pct) and oxygen_pct >= BALLOON_MIN_O2_PCT:
		return "BALLOON: READY"
	return "BALLOON: LOW O2"


## Descrizione deterministica dei 4 quadranti della tuta (layout, rapporti, soglie e colori).
func suit_gauge_specs() -> Array:
	var r := SUIT_DIAL_RADIUS
	var energy_col := ALERT_RED if energy <= 10.0 else (AMBER if energy < 25.0 else ENERGY_BLUE)
	var oxy_col := ALERT_RED if oxygen < 20.0 else OXYGEN_GREEN
	var heat_col := ALERT_RED if suit_heat > 75.0 else (AMBER if suit_heat > 50.0 else OK_GREEN)
	var acid_col := ALERT_RED if acid_wear > 75.0 else ACID_YELLOW
	var oxy_ratio := gauge_ratio(oxygen, 0.0, 100.0)
	var oxy_extra := clampf((oxygen + balloon_stored_o2) / 100.0, oxy_ratio, 1.0) if balloon_stored_o2 > 0.0 else 0.0
	return [
		{"id": "energy", "label": "ENERGY", "center": Vector2(SUIT_COL_LEFT_X, SUIT_ROW1_Y), "radius": r,
			"value": energy, "ratio": gauge_ratio(energy, 0.0, 100.0), "extra_ratio": 0.0, "tick_ratio": 0.0, "color": energy_col,
			"zones": [[0.0, 0.10, ALERT_RED], [0.10, 0.25, AMBER], [0.25, 1.0, ENERGY_BLUE.darkened(0.45)]]},
		{"id": "oxygen", "label": "OXYGEN", "center": Vector2(SUIT_COL_RIGHT_X, SUIT_ROW1_Y), "radius": r,
			"value": oxygen, "ratio": oxy_ratio, "extra_ratio": oxy_extra, "tick_ratio": 0.16, "color": oxy_col,
			"zones": [[0.0, 0.20, ALERT_RED], [0.20, 1.0, OXYGEN_GREEN.darkened(0.45)]]},
		{"id": "suit_heat", "label": "SUIT HEAT", "center": Vector2(SUIT_COL_LEFT_X, SUIT_ROW2_Y), "radius": r,
			"value": suit_heat, "ratio": gauge_ratio(suit_heat, 0.0, 100.0), "extra_ratio": 0.0, "tick_ratio": 0.50, "color": heat_col,
			"zones": [[0.0, 0.50, OK_GREEN.darkened(0.45)], [0.50, 0.75, AMBER], [0.75, 1.0, ALERT_RED]]},
		{"id": "acid_wear", "label": "ACID WEAR", "center": Vector2(SUIT_COL_RIGHT_X, SUIT_ROW2_Y), "radius": r,
			"value": acid_wear, "ratio": gauge_ratio(acid_wear, 0.0, 100.0), "extra_ratio": 0.0, "tick_ratio": 0.0, "color": acid_col,
			"zones": [[0.0, 0.75, ACID_YELLOW.darkened(0.5)], [0.75, 1.0, ALERT_RED]]},
	]


## Rettangolo occupato da un quadrante (lunetta compresa e testi sotto il perno).
static func suit_dial_rect(center: Vector2, radius: float) -> Rect2:
	var outer := radius + SUIT_DIAL_BEZEL
	return Rect2(center - Vector2(outer, outer), Vector2(outer, outer) * 2.0)


## Fascia della tuta: 4 quadranti ad arco sullo sfondo unico del pannello e targa del pallone.
func _draw_suit_gauges(font: Font) -> void:
	for spec: Dictionary in suit_gauge_specs():
		_draw_suit_dial(font, spec)
	# Targa del pallone in ottone brunito con spia di stato.
	var plaque := BALLOON_PLAQUE_RECT
	var status := balloon_status_text(oxygen, balloon_stored_o2)
	var lamp := BALLOON_GOLD if balloon_stored_o2 > 0.0 else (OK_GREEN if oxygen >= BALLOON_MIN_O2_PCT else ALERT_RED)
	draw_rect(plaque, Color(BRASS_DARK.r, BRASS_DARK.g, BRASS_DARK.b, 0.45))
	draw_rect(plaque, BRASS, false, 1.0)
	var lamp_c := Vector2(plaque.position.x + 12.0, plaque.position.y + plaque.size.y * 0.5)
	draw_circle(lamp_c, 5.5, BRASS_DARK)
	draw_circle(lamp_c, 4.0, lamp)
	if font != null:
		draw_string(font, Vector2(plaque.position.x + 24.0, plaque.position.y + 14.5), status,
			HORIZONTAL_ALIGNMENT_CENTER, plaque.size.x - 30.0, 11, lamp.lightened(0.3))


## Quadrante ad arco di 240 gradi: pista, zone, riempimento, arco dorato opzionale (O2 nel
## pallone), tacca di soglia, lancetta, valore e etichetta nella bocca inferiore dell'arco.
func _draw_suit_dial(font: Font, spec: Dictionary) -> void:
	var c: Vector2 = spec["center"]
	var radius: float = spec["radius"]
	var col: Color = spec["color"]
	var ratio := clampf(float(spec["ratio"]), 0.0, 1.0)
	var extra := clampf(float(spec["extra_ratio"]), 0.0, 1.0)
	var tick := float(spec["tick_ratio"])
	var start := deg_to_rad(90.0 + (360.0 - GAUGE_SWEEP_DEG) * 0.5)
	var sweep := deg_to_rad(GAUGE_SWEEP_DEG)
	draw_arc(c, radius + SUIT_DIAL_BEZEL, start - BEZEL_MOUTH_MARGIN, start + sweep + BEZEL_MOUTH_MARGIN, 40, BRASS, 1.5, true)
	draw_arc(c, radius - 3.0, start, start + sweep, 40, Color(BRASS_DARK.r, BRASS_DARK.g, BRASS_DARK.b, 0.55), 6.0, true)
	for z: Array in spec["zones"]:
		draw_arc(c, radius - 8.5, start + sweep * float(z[0]), start + sweep * float(z[1]), 16, z[2], 2.0, true)
	if ratio > 0.002:
		draw_arc(c, radius - 3.0, start, start + sweep * ratio, 40, col, 6.0, true)
	if extra > ratio + 0.002:
		draw_arc(c, radius - 3.0, start + sweep * ratio, start + sweep * extra, 24, BALLOON_GOLD, 6.0, true)
	for i in range(5):
		var a := start + sweep * float(i) / 4.0
		var d := Vector2(cos(a), sin(a))
		draw_line(c + d * (radius - 12.0), c + d * (radius - 9.0), BRASS.lightened(0.2), 1.0)
	if tick > 0.0:
		var ta := start + sweep * tick
		var td := Vector2(cos(ta), sin(ta))
		draw_line(c + td * (radius - 9.0), c + td * (radius + 1.0), Color.WHITE, 2.0)
	var na := start + sweep * ratio
	draw_line(c, c + Vector2(cos(na), sin(na)) * (radius - 10.0), Color(1.0, 0.4, 0.25), 2.0, true)
	draw_circle(c, 3.5, BRASS)
	draw_circle(c, 1.5, BRASS_DARK)
	if font != null:
		draw_string(font, Vector2(c.x - 30.0, c.y + 16.0), "%.0f%%" % clampf(float(spec["value"]), 0.0, 100.0),
			HORIZONTAL_ALIGNMENT_CENTER, 60, 14, col.lightened(0.3))
		draw_string(font, Vector2(c.x - 40.0, c.y + 27.0), str(spec["label"]), HORIZONTAL_ALIGNMENT_CENTER, 80, 9, BRASS.lightened(0.35))


## Rivetti d'ottone agli angoli del cruscotto.
func _draw_rivets() -> void:
	for p: Vector2 in [Vector2(6.0, 6.0), Vector2(DASHBOARD_SIZE.x - 6.0, 6.0),
			Vector2(6.0, DASHBOARD_SIZE.y - 6.0), Vector2(DASHBOARD_SIZE.x - 6.0, DASHBOARD_SIZE.y - 6.0)]:
		draw_circle(p, 2.6, BRASS_DARK)
		draw_circle(p, 1.6, BRASS.lightened(0.15))


static func _num(v: Variant, fallback: float) -> float:
	if not (v is float or v is int):
		return fallback
	var f := float(v)
	return fallback if (is_nan(f) or is_inf(f)) else f
