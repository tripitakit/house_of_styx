class_name WeatherSystem
extends RefCounted
## Meteo deterministico di Venere: celle temporalesche con vortici, correnti ascensionali
## (updraft), discensionali (downdraft) e fulmini nelle profondita' (< 53 km).
##
## Nessuna casualita': fulmini e pulsazioni usano accumulatori e fasi deterministiche,
## cosi' i test e le repliche numeriche sono riproducibili.

const MAX_VERTICAL_FLOW_MS: float = 18.0
const MAX_SWIRL_MS: float = 22.0
const DEEP_LIGHTNING_MAX_ALT_KM: float = 53.0
const FLASH_DECAY_RATE: float = 3.2

## Quota sotto cui l'intensita' temporalesca di fondo e' massima.
const DEEP_STORM_FLOOR_ALT_KM: float = 44.0
## Intensita' temporalesca di fondo massima (fuori dalle celle).
const DEEP_STORM_BASE: float = 0.6
## Sopra questa quota, fuori da celle temporalesche, non cadono fulmini.
const CALM_ALT_KM: float = 58.0
## Fulmini al secondo con storm_intensity = 1 (solo componente di fondo).
const BASE_LIGHTNING_RATE: float = 0.08
## Le celle temporalesche contribuiscono con il 35% del loro lightning_rate (fulmini piu' rari).
const LIGHTNING_CELL_RATE_SCALE: float = 0.35
## Sotto questa distanza il fulmine e' "vicino" (schiocco secco e tuono quasi immediato).
const NEAR_LIGHTNING_DIST_M: float = 220.0
## Soglia irregolare dell'accumulatore: in [MIN, MIN + SPAN] (niente cadenza a metronomo).
const STRIKE_THRESHOLD_MIN: float = 1.15
const STRIKE_THRESHOLD_SPAN: float = 1.70
## Quota dei fulmini vicini (circa 40%) e lontani (circa 60%) rispetto al pilota.
const NEAR_STRIKE_SHARE: float = 0.4
const NEAR_SPREAD_MIN_M: float = 55.0
const NEAR_SPREAD_MAX_M: float = 185.0
const FAR_SPREAD_MIN_M: float = 300.0
const FAR_SPREAD_MAX_M: float = 760.0
## Le celle temporalesche generano fulmini fino a questa frazione del raggio (fuori dalla cella).
const LIGHTNING_REACH_FACTOR: float = 2.5
## Pulsazione lenta delle correnti verticali (+-15%).
const PULSE_AMPLITUDE: float = 0.15
const PULSE_SPEED: float = 0.7

const WORLD_Y_PER_KM: float = 40.0
const ALTITUDE_MIN_KM: float = 40.0

const KIND_STORM_VORTEX: String = "storm_vortex"
const KIND_UPDRAFT: String = "updraft"
const KIND_DOWNDRAFT: String = "downdraft"
const VALID_KINDS: Array = ["storm_vortex", "updraft", "downdraft"]

## Celle di riserva (uguali a venus_atmosphere.json) se i dati mancano.
const DEFAULT_CELLS: Array = [
	{"id": "styx_maelstrom", "kind": "storm_vortex", "pos_xz": [200.0, -40.0], "alt_km": 46.5, "radius_m": 150.0, "height_km": 6.0, "vertical_ms": -6.5, "swirl_ms": 14.0, "lightning_rate": 0.45},
	{"id": "aquillon_cyclone", "kind": "storm_vortex", "pos_xz": [-130.0, -390.0], "alt_km": 47.5, "radius_m": 130.0, "height_km": 5.0, "vertical_ms": 6.0, "swirl_ms": 12.0, "lightning_rate": 0.38},
	{"id": "colonne_thermique_nord", "kind": "updraft", "pos_xz": [70.0, -330.0], "alt_km": 53.0, "radius_m": 180.0, "height_km": 8.0, "vertical_ms": 10.5, "swirl_ms": 2.0, "lightning_rate": 0.0},
	{"id": "colonne_thermique_ouest", "kind": "updraft", "pos_xz": [-220.0, -120.0], "alt_km": 50.5, "radius_m": 160.0, "height_km": 6.0, "vertical_ms": 9.0, "swirl_ms": 3.0, "lightning_rate": 0.0},
	{"id": "chute_des_profondeurs", "kind": "downdraft", "pos_xz": [260.0, -400.0], "alt_km": 49.0, "radius_m": 200.0, "height_km": 5.0, "vertical_ms": -10.0, "swirl_ms": 4.0, "lightning_rate": 0.1},
	{"id": "colonne_thermique_est", "kind": "updraft", "pos_xz": [780.0, -360.0], "alt_km": 54.5, "radius_m": 220.0, "height_km": 8.0, "vertical_ms": 11.0, "swirl_ms": 2.0, "lightning_rate": 0.0},
	{"id": "colonne_thermique_nord_ouest", "kind": "updraft", "pos_xz": [-680.0, -760.0], "alt_km": 55.5, "radius_m": 220.0, "height_km": 8.0, "vertical_ms": 11.0, "swirl_ms": 2.0, "lightning_rate": 0.0},
	{"id": "vortex_meridional", "kind": "storm_vortex", "pos_xz": [-540.0, 680.0], "alt_km": 46.8, "radius_m": 160.0, "height_km": 6.0, "vertical_ms": 7.0, "swirl_ms": 14.5, "lightning_rate": 0.42},
	{"id": "abime_oriental", "kind": "downdraft", "pos_xz": [1080.0, 640.0], "alt_km": 49.0, "radius_m": 220.0, "height_km": 5.0, "vertical_ms": -10.0, "swirl_ms": 4.0, "lightning_rate": 0.12},
	{"id": "colonne_thermique_extreme_est", "kind": "updraft", "pos_xz": [2040.0, -1120.0], "alt_km": 54.0, "radius_m": 240.0, "height_km": 8.0, "vertical_ms": 11.5, "swirl_ms": 2.0, "lightning_rate": 0.0},
	{"id": "colonne_thermique_extreme_ouest", "kind": "updraft", "pos_xz": [-2060.0, -960.0], "alt_km": 55.0, "radius_m": 240.0, "height_km": 8.0, "vertical_ms": 11.5, "swirl_ms": 2.0, "lightning_rate": 0.0},
	{"id": "maelstrom_sud_est", "kind": "storm_vortex", "pos_xz": [1260.0, 1780.0], "alt_km": 46.5, "radius_m": 180.0, "height_km": 6.0, "vertical_ms": 6.5, "swirl_ms": 14.0, "lightning_rate": 0.4},
	{"id": "abime_sud_ouest", "kind": "downdraft", "pos_xz": [-1860.0, 1120.0], "alt_km": 49.0, "radius_m": 220.0, "height_km": 5.0, "vertical_ms": -10.0, "swirl_ms": 4.0, "lightning_rate": 0.12},
]

var cells: Array = []
var flash_intensity: float = 0.0

var _time: float = 0.0
var _lightning_accum: float = 0.5
var _strike_count: int = 0


func _init() -> void:
	_load_cells(DEFAULT_CELLS)


func load_from_dict(data: Dictionary) -> void:
	var raw: Variant = data.get("weather_cells", [])
	if raw is Array and not (raw as Array).is_empty():
		_load_cells(raw)
	if cells.is_empty():
		_load_cells(DEFAULT_CELLS)


func load_from_file(path: String = "res://data/venus_atmosphere.json") -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return ERR_PARSE_ERROR
	load_from_dict(parsed)
	return OK


## Centro della cella nello spazio 3D del mondo.
static func cell_world_center(cell: Dictionary) -> Vector3:
	var xz: Vector2 = cell["pos_xz"]
	return Vector3(xz.x, (float(cell["alt_km"]) - ALTITUDE_MIN_KM) * WORLD_Y_PER_KM, xz.y)


## Intensita' temporalesca di fondo: nulla sopra 53 km, cresce scendendo verso 44 km.
static func deep_storm_intensity(alt_km: float) -> float:
	if is_nan(alt_km):
		return 0.0
	var span := DEEP_LIGHTNING_MAX_ALT_KM - DEEP_STORM_FLOOR_ALT_KM
	return DEEP_STORM_BASE * clampf((DEEP_LIGHTNING_MAX_ALT_KM - alt_km) / span, 0.0, 1.0)


## Pesi della cella nel punto dato: {"radial", "vertical", "r", "inside"}.
## radial = 1 al centro e 0 al bordo; vertical = 1 alla quota della cella e 0 ai limiti.
static func cell_weights(cell: Dictionary, world_pos: Vector3, alt_km: float) -> Dictionary:
	var xz: Vector2 = cell["pos_xz"]
	var d := Vector2(world_pos.x, world_pos.z) - xz
	var r := d.length()
	var radius := float(cell["radius_m"])
	var half := float(cell["height_km"]) * 0.5
	var dz := absf(alt_km - float(cell["alt_km"]))
	if r >= radius or dz >= half:
		return {"radial": 0.0, "vertical": 0.0, "r": r, "inside": false, "d": d}
	var rr := clampf(r / radius, 0.0, 1.0)
	var c_r := cos(PI * 0.5 * rr)
	var c_v := cos(PI * 0.5 * dz / half)
	return {"radial": c_r * c_r, "vertical": c_v * c_v, "r": r, "inside": true, "d": d, "rr": rr}


func sample_flow(world_pos: Vector3, alt_km: float, time_s: float = 0.0) -> Dictionary:
	var result := {
		"wind_delta": Vector3.ZERO,
		"updraft_ms": 0.0,
		"swirl_ms": 0.0,
		"storm_intensity": 0.0,
		"in_storm": false,
		"in_vortex": false,
		"active_cell_kind": "",
	}
	if is_nan(alt_km) or is_nan(world_pos.x) or is_nan(world_pos.z):
		return result
	var t := 0.0 if is_nan(time_s) or is_inf(time_s) else time_s

	var vertical := 0.0
	var swirl := Vector2.ZERO
	var storm := deep_storm_intensity(alt_km)
	var best_weight := 0.0
	for i in range(cells.size()):
		var cell: Dictionary = cells[i]
		var w := cell_weights(cell, world_pos, alt_km)
		if not bool(w["inside"]):
			continue
		var wv := float(w["vertical"])
		var pulse := 1.0 + PULSE_AMPLITUDE * sin(t * PULSE_SPEED + float(i) * 1.7)
		vertical += float(cell["vertical_ms"]) * float(w["radial"]) * wv * pulse
		# Profilo tangenziale liscio: nullo all'occhio (r = 0) e al bordo, massimo a meta' raggio.
		var r := float(w["r"])
		if r > 0.0001:
			var d: Vector2 = w["d"]
			var tangent := Vector2(-d.y, d.x) / r
			swirl += tangent * float(cell["swirl_ms"]) * sin(PI * float(w["rr"])) * wv
		var weight := float(w["radial"]) * wv
		var kind := str(cell["kind"])
		if kind == KIND_STORM_VORTEX:
			result["in_vortex"] = true
			result["in_storm"] = true
			storm = maxf(storm, clampf(0.45 + 0.55 * weight + float(cell["lightning_rate"]) * 0.3, 0.0, 1.0))
		elif float(cell["lightning_rate"]) > 0.3:
			result["in_storm"] = true
		if weight > best_weight or str(result["active_cell_kind"]).is_empty():
			best_weight = weight
			result["active_cell_kind"] = kind

	vertical = clampf(vertical, -MAX_VERTICAL_FLOW_MS, MAX_VERTICAL_FLOW_MS)
	if swirl.length() > MAX_SWIRL_MS:
		swirl = swirl.normalized() * MAX_SWIRL_MS
	result["wind_delta"] = Vector3(swirl.x, vertical, swirl.y)
	result["updraft_ms"] = vertical
	result["swirl_ms"] = swirl.length()
	result["storm_intensity"] = clampf(storm, 0.0, 1.0)
	if storm >= 0.5:
		result["in_storm"] = true
	return result


## Fulmini al secondo nel punto dato (fondo delle profondita' + celle vicine).
func lightning_rate_at(world_pos: Vector3, alt_km: float, storm_intensity: float) -> float:
	var rate := BASE_LIGHTNING_RATE * storm_intensity
	for cell in cells:
		var lr := float(cell["lightning_rate"])
		if lr <= 0.0:
			continue
		var xz: Vector2 = cell["pos_xz"]
		var reach := float(cell["radius_m"]) * LIGHTNING_REACH_FACTOR
		var dist := Vector2(world_pos.x, world_pos.z).distance_to(xz)
		var dz := absf(alt_km - float(cell["alt_km"]))
		if dist < reach and dz < float(cell["height_km"]):
			rate += lr * LIGHTNING_CELL_RATE_SCALE * (1.0 - dist / reach) * (1.0 - dz / float(cell["height_km"]))
	if alt_km > CALM_ALT_KM and storm_intensity <= 0.0:
		return 0.0
	return rate


func step_lightning(dt: float, player_pos: Vector3, alt_km: float) -> Dictionary:
	var result := {
		"struck": false,
		"strike_pos": Vector3.ZERO,
		"strike_end": Vector3.ZERO,
		"distance_m": 0.0,
		"is_near": false,
		"flash_intensity": flash_intensity,
		"storm_intensity": 0.0,
	}
	if is_nan(dt) or is_inf(dt) or dt <= 0.0 or is_nan(alt_km) or is_nan(player_pos.x) or is_nan(player_pos.z):
		return result
	_time += dt
	flash_intensity *= exp(-FLASH_DECAY_RATE * dt)
	if flash_intensity < 0.001:
		flash_intensity = 0.0

	var flow := sample_flow(player_pos, alt_km, _time)
	var storm := float(flow["storm_intensity"])
	result["storm_intensity"] = storm
	var rate := lightning_rate_at(player_pos, alt_km, storm)
	if rate > 0.0:
		_lightning_accum += rate * dt
	var thresh := strike_threshold(_strike_count)
	if _lightning_accum >= thresh:
		_lightning_accum = fposmod(_lightning_accum - thresh, thresh)
		var strike := _make_strike(player_pos, alt_km)
		_strike_count += 1
		var distance := float(strike["distance_m"])
		var intensity := clampf(1.2 - distance / 600.0, 0.25, 1.0) * clampf(0.6 + storm, 0.6, 1.0)
		flash_intensity = maxf(flash_intensity, intensity)
		result["struck"] = true
		result["strike_pos"] = strike["strike_pos"]
		result["strike_end"] = strike["strike_end"]
		result["distance_m"] = distance
		result["is_near"] = distance < NEAR_LIGHTNING_DIST_M
	result["flash_intensity"] = flash_intensity
	return result


## Soglia deterministica irregolare per l'n-esimo fulmine, in [1.15, 2.85] (nessun numero casuale).
static func strike_threshold(strike_index: int) -> float:
	var n := float(maxi(strike_index, 0))
	var u := fposmod(n * 0.61803398875 + 0.5 * (0.5 + 0.5 * sin(n * 2.17 + 0.7)), 1.0)
	return STRIKE_THRESHOLD_MIN + STRIKE_THRESHOLD_SPAN * u


## true se l'n-esimo fulmine e' vicino (circa il 40%, sequenza aurea: tipi ben mescolati).
static func is_near_strike_index(strike_index: int) -> bool:
	return fposmod(float(maxi(strike_index, 0)) * 0.61803398875 + 0.13, 1.0) < NEAR_STRIKE_SHARE


## Posizione deterministica del fulmine.
## Vicino: 55-185 m dal pilota (distanza < 220 m). Lontano: 300-760 m dal pilota, verso la
## cella temporalesca piu' vicina se in portata (distanza >= 280 m).
func _make_strike(player_pos: Vector3, alt_km: float) -> Dictionary:
	var n := float(_strike_count)
	var near := is_near_strike_index(_strike_count)
	var angle := fposmod(n * 2.39996, TAU)
	var k := fposmod(n * 0.7548776662 + 0.21, 1.0)
	var spread := lerpf(NEAR_SPREAD_MIN_M, NEAR_SPREAD_MAX_M, k) if near else lerpf(FAR_SPREAD_MIN_M, FAR_SPREAD_MAX_M, k)
	if not near:
		var nearest := _nearest_storm_cell(player_pos, alt_km)
		if not nearest.is_empty():
			var to_cell := cell_world_center(nearest) - player_pos
			if Vector2(to_cell.x, to_cell.z).length_squared() > 1.0:
				# Verso la cella, con un'apertura di +-50 gradi.
				angle = atan2(to_cell.z, to_cell.x) + (fposmod(n * 0.381966, 1.0) - 0.5) * deg_to_rad(100.0)
	var top := player_pos + Vector3(cos(angle) * spread, 70.0 + fposmod(n * 13.7, 50.0), sin(angle) * spread)
	var length := 90.0 + fposmod(n * 31.1, 70.0)
	var end := top + Vector3(sin(n * 1.3) * 25.0, -length, cos(n * 1.7) * 25.0)
	var mid := (top + end) * 0.5
	return {"strike_pos": top, "strike_end": end, "distance_m": player_pos.distance_to(mid), "is_near": near}


func _nearest_storm_cell(world_pos: Vector3, alt_km: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for cell in cells:
		if float(cell["lightning_rate"]) <= 0.0:
			continue
		var xz: Vector2 = cell["pos_xz"]
		var dist := Vector2(world_pos.x, world_pos.z).distance_to(xz)
		var reach := float(cell["radius_m"]) * LIGHTNING_REACH_FACTOR
		if dist < reach and absf(alt_km - float(cell["alt_km"])) < float(cell["height_km"]) and dist < best_d:
			best_d = dist
			best = cell
	return best


func _load_cells(source: Array) -> void:
	var result: Array = []
	for entry in source:
		if entry is Dictionary:
			var c := _normalize_cell(entry)
			if not c.is_empty():
				result.append(c)
	if not result.is_empty():
		cells = result


func _normalize_cell(entry: Dictionary) -> Dictionary:
	var kind := str(entry.get("kind", ""))
	if not (kind in VALID_KINDS):
		return {}
	var pos: Variant = entry.get("pos_xz", [0.0, 0.0])
	var xz := Vector2.ZERO
	if pos is Array and (pos as Array).size() >= 2:
		xz = Vector2(_safe_float(pos[0], 0.0), _safe_float(pos[1], 0.0))
	elif pos is Vector2:
		xz = pos
	return {
		"id": str(entry.get("id", "cell")),
		"kind": kind,
		"pos_xz": xz,
		"alt_km": clampf(_safe_float(entry.get("alt_km", 50.0), 50.0), 40.0, 70.0),
		"radius_m": maxf(_safe_float(entry.get("radius_m", 100.0), 100.0), 1.0),
		"height_km": maxf(_safe_float(entry.get("height_km", 4.0), 4.0), 0.1),
		"vertical_ms": clampf(_safe_float(entry.get("vertical_ms", 0.0), 0.0), -MAX_VERTICAL_FLOW_MS, MAX_VERTICAL_FLOW_MS),
		"swirl_ms": clampf(_safe_float(entry.get("swirl_ms", 0.0), 0.0), 0.0, MAX_SWIRL_MS),
		"lightning_rate": maxf(_safe_float(entry.get("lightning_rate", 0.0), 0.0), 0.0),
	}


static func _safe_float(value: Variant, fallback: float) -> float:
	if value is float or value is int:
		var f := float(value)
		return fallback if is_nan(f) or is_inf(f) else f
	return fallback
