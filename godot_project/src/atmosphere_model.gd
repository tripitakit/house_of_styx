class_name AtmosphereModel
extends RefCounted
## Modello atmosferico di Venere (profilo VIRA 40..70 km) per il PoC *The House of Styx*.
##
## Interpola linearmente temperatura, pressione, densita', vento zonale, intensita'
## dell'acido solforico e palette visiva tra gli strati del JSON. Gestisce anche la
## conversione tra quota reale (km) e asse Y del mondo 3D (scala verticale compressa).

const ALTITUDE_MIN_KM: float = 40.0
const ALTITUDE_MAX_KM: float = 70.0
const WORLD_Y_PER_KM: float = 40.0
const DEFAULT_DATA_PATH: String = "res://data/venus_atmosphere.json"

## Confini delle zone narrative (km).
const ZONE_LETHAL_HEAT_MAX_KM: float = 44.0
const ZONE_DEEPS_MAX_KM: float = 50.0
const ZONE_TEMPERATE_MAX_KM: float = 56.0
const ZONE_HIGH_COLONY_MAX_KM: float = 63.0

const ZONE_LETHAL_HEAT: String = "LETHAL_HEAT"
const ZONE_DEEPS: String = "DEEPS"
const ZONE_TEMPERATE: String = "TEMPERATE"
const ZONE_HIGH_COLONY: String = "HIGH_COLONY"
const ZONE_RAREFACTION: String = "RAREFACTION"

## Profilo di riserva: usato se il JSON manca o e' vuoto, cosi' sample() non fallisce mai.
const DEFAULT_LAYERS: Array = [
	{"alt_km": 40.0, "temp_c": 143.0, "pressure_bar": 3.55, "density_kg_m3": 4.45, "wind_speed_ms": 45.0, "acid_intensity": 0.30, "fog_color_hex": "#7a220c", "fog_density": 0.0140},
	{"alt_km": 45.0, "temp_c": 110.0, "pressure_bar": 2.01, "density_kg_m3": 2.73, "wind_speed_ms": 55.0, "acid_intensity": 0.75, "fog_color_hex": "#9e4414", "fog_density": 0.0105},
	{"alt_km": 50.0, "temp_c": 75.0, "pressure_bar": 1.08, "density_kg_m3": 1.62, "wind_speed_ms": 65.0, "acid_intensity": 0.95, "fog_color_hex": "#c97e24", "fog_density": 0.0075},
	{"alt_km": 55.0, "temp_c": 27.0, "pressure_bar": 0.53, "density_kg_m3": 0.94, "wind_speed_ms": 75.0, "acid_intensity": 0.65, "fog_color_hex": "#dfc05a", "fog_density": 0.0048},
	{"alt_km": 60.0, "temp_c": -10.0, "pressure_bar": 0.24, "density_kg_m3": 0.47, "wind_speed_ms": 90.0, "acid_intensity": 0.30, "fog_color_hex": "#ece09a", "fog_density": 0.0028},
	{"alt_km": 65.0, "temp_c": -30.0, "pressure_bar": 0.10, "density_kg_m3": 0.21, "wind_speed_ms": 100.0, "acid_intensity": 0.10, "fog_color_hex": "#f4f0cc", "fog_density": 0.0014},
	{"alt_km": 70.0, "temp_c": -43.0, "pressure_bar": 0.04, "density_kg_m3": 0.085, "wind_speed_ms": 108.0, "acid_intensity": 0.02, "fog_color_hex": "#fbfbe8", "fog_density": 0.0006},
]

const _NUMERIC_KEYS: Array = ["temp_c", "pressure_bar", "density_kg_m3", "wind_speed_ms", "acid_intensity", "fog_density"]

var layers: Array = []
var habitats: Array = []
var constants: Dictionary = {}


func _init() -> void:
	_load_layers(DEFAULT_LAYERS)


func load_from_dict(data: Dictionary) -> void:
	var raw_layers: Variant = data.get("layers", [])
	if raw_layers is Array and not (raw_layers as Array).is_empty():
		_load_layers(raw_layers)
	if layers.is_empty():
		_load_layers(DEFAULT_LAYERS)

	habitats.clear()
	var raw_habitats: Variant = data.get("habitats", [])
	if raw_habitats is Array:
		for entry in raw_habitats:
			if entry is Dictionary:
				habitats.append(_normalize_habitat(entry))

	var raw_constants: Variant = data.get("constants", {})
	constants = (raw_constants as Dictionary).duplicate() if raw_constants is Dictionary else {}


func load_from_file(path: String = DEFAULT_DATA_PATH) -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return ERR_FILE_CANT_READ
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return ERR_PARSE_ERROR
	load_from_dict(parsed)
	return OK


func world_y_to_altitude_km(world_y: float) -> float:
	if is_nan(world_y) or is_inf(world_y):
		return ALTITUDE_MIN_KM
	return ALTITUDE_MIN_KM + world_y / WORLD_Y_PER_KM


func altitude_km_to_world_y(alt_km: float) -> float:
	if is_nan(alt_km) or is_inf(alt_km):
		return 0.0
	return (alt_km - ALTITUDE_MIN_KM) * WORLD_Y_PER_KM


func sample(alt_km: float) -> Dictionary:
	var alt := clamp_altitude(alt_km)
	var first: Dictionary = layers[0]
	var last: Dictionary = layers[layers.size() - 1]
	if alt <= float(first["alt_km"]):
		return _blend(alt, first, first, 0.0)
	if alt >= float(last["alt_km"]):
		return _blend(alt, last, last, 0.0)
	for i in range(layers.size() - 1):
		var lo: Dictionary = layers[i]
		var hi: Dictionary = layers[i + 1]
		var lo_alt := float(lo["alt_km"])
		var hi_alt := float(hi["alt_km"])
		if alt <= hi_alt:
			var span := hi_alt - lo_alt
			var t := 0.0 if span <= 0.000001 else (alt - lo_alt) / span
			return _blend(alt, lo, hi, t)
	return _blend(alt, last, last, 0.0)


static func clamp_altitude(alt_km: float) -> float:
	if is_nan(alt_km):
		return ALTITUDE_MIN_KM
	return clampf(alt_km, ALTITUDE_MIN_KM, ALTITUDE_MAX_KM)


static func zone_for_altitude(alt_km: float) -> String:
	var alt := clamp_altitude(alt_km)
	if alt < ZONE_LETHAL_HEAT_MAX_KM:
		return ZONE_LETHAL_HEAT
	if alt < ZONE_DEEPS_MAX_KM:
		return ZONE_DEEPS
	if alt < ZONE_TEMPERATE_MAX_KM:
		return ZONE_TEMPERATE
	if alt <= ZONE_HIGH_COLONY_MAX_KM:
		return ZONE_HIGH_COLONY
	return ZONE_RAREFACTION


func get_spawn_habitat() -> Dictionary:
	for h in habitats:
		if bool(h.get("is_spawn", false)):
			return h
	return habitats[0] if not habitats.is_empty() else {}


func _load_layers(source: Array) -> void:
	var result: Array = []
	for entry in source:
		if entry is Dictionary and (entry as Dictionary).has("alt_km"):
			result.append(_normalize_layer(entry))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["alt_km"]) < float(b["alt_km"]))
	if not result.is_empty():
		layers = result


func _normalize_layer(entry: Dictionary) -> Dictionary:
	var layer: Dictionary = {}
	layer["alt_km"] = clamp_altitude(_safe_float(entry.get("alt_km", ALTITUDE_MIN_KM), ALTITUDE_MIN_KM))
	for key in _NUMERIC_KEYS:
		layer[key] = _safe_float(entry.get(key, 0.0), 0.0)
	layer["density_kg_m3"] = maxf(0.0, float(layer["density_kg_m3"]))
	layer["pressure_bar"] = maxf(0.0, float(layer["pressure_bar"]))
	layer["acid_intensity"] = clampf(float(layer["acid_intensity"]), 0.0, 1.0)
	layer["fog_density"] = maxf(0.0, float(layer["fog_density"]))
	var hex := str(entry.get("fog_color_hex", "#c97e24"))
	layer["fog_color"] = Color.html(hex) if Color.html_is_valid(hex) else Color(0.79, 0.49, 0.14)
	return layer


func _normalize_habitat(entry: Dictionary) -> Dictionary:
	var pos: Variant = entry.get("pos_xz", [0.0, 0.0])
	var px := 0.0
	var pz := 0.0
	if pos is Array and (pos as Array).size() >= 2:
		px = _safe_float(pos[0], 0.0)
		pz = _safe_float(pos[1], 0.0)
	return {
		"id": str(entry.get("id", "habitat")),
		"name": str(entry.get("name", "Habitat")),
		"alt_km": clamp_altitude(_safe_float(entry.get("alt_km", 52.0), 52.0)),
		"pos_xz": Vector2(px, pz),
		"style": str(entry.get("style", "frontier_aerostat")),
		"is_spawn": bool(entry.get("is_spawn", false)),
		"description": str(entry.get("description", "")),
	}


func _blend(alt: float, a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out: Dictionary = {"alt_km": alt}
	for key in _NUMERIC_KEYS:
		out[key] = lerpf(float(a[key]), float(b[key]), t)
	out["fog_color"] = (a["fog_color"] as Color).lerp(b["fog_color"] as Color, t)
	out["zone_name"] = zone_for_altitude(alt)
	return out


static func _safe_float(value: Variant, fallback: float) -> float:
	if value is float or value is int:
		var f := float(value)
		if is_nan(f) or is_inf(f):
			return fallback
		return f
	if value is String and (value as String).is_valid_float():
		return float(value)
	return fallback
