class_name EcosystemModel
extends RefCounted
## Ecosistema aerostatico di Venere (The House of Styx): wild floaters selvatici (singoli e
## branchi) e mandrie di trawlers bio-ingegnerizzati dei coureurs des vents.
##
## Carica la sezione "ecosystem" di venus_atmosphere.json in una lista piatta di organismi
## normalizzati e calcola in modo deterministico la deriva sottovento (+X, guidata dal vento
## di super-rotazione dello strato di quota), il respiro verticale, la geometria della corona
## sommitale e i profili di rifornimento. Nessuna casualita'.

const KIND_WILD_FLOATER: String = "wild_floater"
const KIND_TRAWLER: String = "trawler"
const MIN_RADIUS_M: float = 4.0
const MAX_RADIUS_M: float = 30.0
const DOME_HEIGHT_RATIO: float = 0.52       # altezza della cupola / raggio (wild floater)
const TRAWLER_DOME_RATIO: float = 0.58
const CROWN_DOCK_HEIGHT: float = 1.4        # come HabitatStation.DOCK_HEIGHT: stivali a filo cupola
const WORLD_Y_PER_KM: float = 40.0
const ALTITUDE_MIN_KM: float = 40.0

## Deriva guidata dal vento di super-rotazione (+X, stessa scala giocabile di FlightPhysics).
const WIND_DRIFT_SCALE: float = 0.12
const WIND_COUPLING_FLOATER: float = 0.90     # ~6.8..8.9 m/s lungo +X
const WIND_COUPLING_TRAWLER: float = 0.65     # ~4.7..5.2 m/s lungo +X (reti da strascico)
const DEFAULT_WIND_SPEED_MS: float = 65.0
const WIND_GUST_RATIO: float = 0.14           # modulazione +-14% su X -> vx sempre > 0
const DRIFT_Z_MEANDER: float = 0.20           # meandro laterale su Z (zero collisioni tra quote)
## Corridoio del vento: chi esce sottovento rientra dal bordo sopravento.
const CORRIDOR_X_MIN: float = -3200.0
const CORRIDOR_X_MAX: float = 3200.0
const CORRIDOR_SPAN_M: float = 6400.0
const MAX_DRIFT_RADIUS_M: float = 200.0
const MAX_DRIFT_SPEED_MS: float = 12.0
## Fase d'orbita tra gruppi diversi e respiro individuale sfasato tra membri.
const GROUP_PHASE_STEP: float = 1.9
const MEMBER_BOB_PHASE_STEP: float = 1.37
const BOB_SPEED_BASE: float = 0.32
const BOB_SPEED_STEP: float = 0.06
const BOB_AMP_RATIO: float = 0.05
const BOB_AMP_MIN: float = 0.3
const BOB_AMP_MAX: float = 1.2

## Ecosistema di riserva (sottoinsieme di venus_atmosphere.json) se i dati mancano.
const DEFAULT_ECOSYSTEM: Dictionary = {
	"solo_floaters": [
		{"id": "floater_leviathan_styx", "name": "Leviathan Floater", "alt_km": 53.2, "pos_xz": [85.0, -95.0], "radius_m": 24.0, "drift_radius_m": 45.0, "drift_speed_ms": 2.2},
		{"id": "floater_jeune_errant", "name": "Young Wandering Floater", "alt_km": 51.2, "pos_xz": [-95.0, -60.0], "radius_m": 5.2, "drift_radius_m": 35.0, "drift_speed_ms": 3.8},
	],
	"floater_flocks": [
		{"id": "flock_brume_doree", "name": "Brume Doree Flock", "alt_km": 54.0, "center_xz": [-180.0, -180.0], "drift_radius_m": 75.0, "drift_speed_ms": 3.2,
			"members": [
				{"offset": [0.0, 0.0, 0.0], "radius_m": 16.5},
				{"offset": [36.0, 4.0, -24.0], "radius_m": 9.5},
				{"offset": [-32.0, -3.0, -18.0], "radius_m": 6.0},
				{"offset": [18.0, 7.0, 32.0], "radius_m": 4.8},
			]},
	],
	"trawler_groups": [
		{"id": "herd_daquillon_profondeurs", "name": "D'Aquillon Herd", "alt_km": 47.4, "center_xz": [235.0, -145.0], "drift_radius_m": 55.0, "drift_speed_ms": 2.0,
			"members": [
				{"offset": [0.0, 0.0, 0.0], "radius_m": 14.5},
				{"offset": [-48.0, 3.0, -34.0], "radius_m": 12.0},
				{"offset": [44.0, -2.5, -28.0], "radius_m": 11.0},
			]},
	],
}

## Strati di vento di riserva (da venus_atmosphere.json) se "layers" manca o e' vuoto.
const DEFAULT_LAYERS: Array = [
	{"alt_km": 40.0, "wind_speed_ms": 45.0},
	{"alt_km": 45.0, "wind_speed_ms": 55.0},
	{"alt_km": 50.0, "wind_speed_ms": 65.0},
	{"alt_km": 55.0, "wind_speed_ms": 75.0},
	{"alt_km": 60.0, "wind_speed_ms": 90.0},
	{"alt_km": 65.0, "wind_speed_ms": 100.0},
	{"alt_km": 70.0, "wind_speed_ms": 108.0},
]

## Varianti visive ammesse (campo "variant" di singoli, branchi e mandrie); altro -> "standard".
const VARIANT_STANDARD: String = "standard"
const TRAWLER_VARIANTS: Array = ["standard", "bathyscaphe", "siphonophore", "dredge_brig"]
const FLOATER_VARIANTS: Array = ["standard", "crowned", "lantern"]

const PROFILE_WILD_FLOATER: Dictionary = {"energy": 0.0, "oxygen": 0.6, "balloon_gas": 0.45, "cooling": 0.5, "acid_repair": 0.0, "wing_repair": 0.0}
const PROFILE_TRAWLER: Dictionary = {"energy": 0.65, "oxygen": 0.85, "balloon_gas": 0.85, "cooling": 0.8, "acid_repair": 0.6, "wing_repair": 0.0}
const PROFILE_HABITAT: Dictionary = {"energy": 1.0, "oxygen": 1.0, "balloon_gas": 1.0, "cooling": 1.0, "acid_repair": 1.0, "wing_repair": 1.0}

## Lista piatta normalizzata: singoli, membri dei branchi e membri delle mandrie di trawlers.
var organisms: Array = []
## Gruppi (branchi e mandrie): {"id", "name", "kind", "member_ids"}.
var groups: Array = []
## Strati atmosferici ("layers" di venus_atmosphere.json) per campionare il vento di quota.
var _layers: Array = []


func _init() -> void:
	load_from_dict({"ecosystem": DEFAULT_ECOSYSTEM})


func load_from_dict(data: Dictionary) -> void:
	var eco: Variant = data.get("ecosystem", null)
	if not (eco is Dictionary) or not _has_any_organism(eco):
		eco = DEFAULT_ECOSYSTEM
	var layers: Variant = data.get("layers", [])
	_layers = layers if (layers is Array and not (layers as Array).is_empty()) else DEFAULT_LAYERS
	_load(eco)
	if organisms.is_empty():
		_load(DEFAULT_ECOSYSTEM)


func load_from_file(path: String = "res://data/venus_atmosphere.json") -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return ERR_PARSE_ERROR
	load_from_dict(parsed)
	return OK


func count_kind(kind: String, solo_only: bool = false) -> int:
	var n := 0
	for o in organisms:
		if str(o["kind"]) == kind and (not solo_only or str(o["group_id"]).is_empty()):
			n += 1
	return n


## Altezza locale (Y) della sommita' della cupola rispetto all'origine dell'organismo.
static func crown_top_y(kind: String, radius_m: float) -> float:
	var r := clampf(_finite(radius_m, MIN_RADIUS_M), MIN_RADIUS_M, MAX_RADIUS_M)
	return r * (TRAWLER_DOME_RATIO if kind == KIND_TRAWLER else DOME_HEIGHT_RATIO)


## Moltiplicatori di rifornimento per SuitSystems.refuel (habitat = 1.0 ovunque).
static func refuel_profile_for_kind(kind: String) -> Dictionary:
	match kind:
		KIND_WILD_FLOATER:
			return PROFILE_WILD_FLOATER.duplicate()
		KIND_TRAWLER:
			return PROFILE_TRAWLER.duplicate()
		_:
			return PROFILE_HABITAT.duplicate()


## Vento zonale (m/s) alla quota data: interpolazione lineare tra gli strati ordinati per
## quota, clamp agli estremi. Senza strati validi (o quota non finita): DEFAULT_WIND_SPEED_MS.
static func sample_wind_speed_ms(layers: Array, alt_km: float) -> float:
	var pts: Array[Vector2] = []
	for l in layers:
		if not (l is Dictionary):
			continue
		var a := _as_float((l as Dictionary).get("alt_km", NAN))
		var w := _as_float((l as Dictionary).get("wind_speed_ms", NAN))
		if is_finite(a) and is_finite(w):
			pts.append(Vector2(a, w))
	if pts.is_empty() or not is_finite(alt_km):
		return DEFAULT_WIND_SPEED_MS
	pts.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	if alt_km <= pts[0].x:
		return pts[0].y
	if alt_km >= pts[pts.size() - 1].x:
		return pts[pts.size() - 1].y
	for i in range(pts.size() - 1):
		var lo := pts[i]
		var hi := pts[i + 1]
		if alt_km <= hi.x:
			var span := hi.x - lo.x
			return lo.y if span <= 0.0 else lerpf(lo.y, hi.y, (alt_km - lo.x) / span)
	return pts[pts.size() - 1].y


## Velocita' media di deriva sottovento (+X) per tipo di organismo.
static func wind_drift_vx(kind: String, wind_speed_ms: float) -> float:
	var coupling := WIND_COUPLING_TRAWLER if kind == KIND_TRAWLER else WIND_COUPLING_FLOATER
	return maxf(_finite(wind_speed_ms, DEFAULT_WIND_SPEED_MS), 0.0) * WIND_DRIFT_SCALE * coupling


## Spostamento (multiplo di CORRIDOR_SPAN_M) che riporta x dentro [CORRIDOR_X_MIN, CORRIDOR_X_MAX).
static func corridor_wrap_shift(x: float) -> float:
	return floor((_finite(x, 0.0) - CORRIDOR_X_MIN) / CORRIDOR_SPAN_M) * CORRIDOR_SPAN_M


## Posizione nel mondo all'istante time_s (traiettoria continua, senza ricircolo): deriva
## sottovento di gruppo + raffica su X + meandro su Z + offset del membro + respiro verticale.
## Finita anche con time_s NaN/INF.
static func compute_position(spec: Dictionary, time_s: float) -> Vector3:
	var t := _finite(time_s, 0.0)
	var k := _kinematics(spec)
	var a: float = t * k["omega"] + k["group_phase"]
	var dx: float = t * k["wind_vx"] + sin(a) * k["rx_gust"]
	var dz: float = cos(a) * k["rz"]
	var bob: float = sin(t * k["bob_speed"] + k["bob_phase"]) * k["bob_amp"]
	return _vec(spec, "base_center") + _vec(spec, "member_offset") + Vector3(dx, bob, dz)


## Derivata analitica esatta di compute_position (m/s): vx sempre > 0 (mai controvento).
static func compute_velocity(spec: Dictionary, time_s: float) -> Vector3:
	var t := _finite(time_s, 0.0)
	var k := _kinematics(spec)
	var w: float = k["omega"]
	var a: float = t * w + k["group_phase"]
	var bs: float = k["bob_speed"]
	return Vector3(k["wind_vx"] + cos(a) * w * k["rx_gust"], cos(t * bs + k["bob_phase"]) * bs * k["bob_amp"], -sin(a) * w * k["rz"])


## Posizione con ricircolo nel corridoio del vento: lo shift dipende dal centro del gruppo,
## quindi tutti i membri di un branco o di una mandria rientrano insieme.
static func compute_wrapped_position(spec: Dictionary, time_s: float) -> Vector3:
	var pos := compute_position(spec, time_s)
	var group_x := pos.x - _vec(spec, "member_offset").x
	return pos - Vector3(corridor_wrap_shift(group_x), 0.0, 0.0)


## Variante visiva valida per il tipo di organismo ("standard" se sconosciuta).
static func variant_for(kind: String, variant: String) -> String:
	var allowed: Array = TRAWLER_VARIANTS if kind == KIND_TRAWLER else FLOATER_VARIANTS
	return variant if variant in allowed else VARIANT_STANDARD


static func world_y_for_alt(alt_km: float) -> float:
	return (_finite(alt_km, ALTITUDE_MIN_KM) - ALTITUDE_MIN_KM) * WORLD_Y_PER_KM


# --- Interni ---------------------------------------------------------------------

func _load(eco: Dictionary) -> void:
	organisms.clear()
	groups.clear()
	var group_index := 0
	var solos: Variant = eco.get("solo_floaters", [])
	if solos is Array:
		for entry in solos:
			if not (entry is Dictionary):
				continue
			var center := _center(entry, "pos_xz")
			organisms.append(_make(entry, KIND_WILD_FLOATER, "", 0, group_index, center, Vector3.ZERO,
				float(_num(entry, "radius_m", 10.0)), str(entry.get("name", "Wild Floater"))))
			group_index += 1
	for section in [["floater_flocks", KIND_WILD_FLOATER], ["trawler_groups", KIND_TRAWLER]]:
		var raw: Variant = eco.get(section[0], [])
		if not (raw is Array):
			continue
		for g in raw:
			if not (g is Dictionary):
				continue
			var members: Variant = g.get("members", [])
			if not (members is Array) or (members as Array).is_empty():
				continue
			var gid := str(g.get("id", "group_%d" % group_index))
			var gname := str(g.get("name", gid))
			var center := _center(g, "center_xz")
			var ids: Array = []
			var mi := 0
			for m in members:
				if not (m is Dictionary):
					continue
				var offset := _vec3_from(m.get("offset", [0.0, 0.0, 0.0]))
				var label := "%s %d" % [gname, mi + 1]
				var org := _make(g, section[1], gid, mi, group_index, center, offset, float(_num(m, "radius_m", 10.0)), label)
				org["id"] = "%s_%d" % [gid, mi]
				organisms.append(org)
				ids.append(org["id"])
				mi += 1
			groups.append({"id": gid, "name": gname, "kind": section[1], "member_ids": ids})
			group_index += 1


func _make(src: Dictionary, kind: String, group_id: String, member_index: int, group_index: int,
		center: Vector3, offset: Vector3, radius: float, label: String) -> Dictionary:
	var r := clampf(_finite(radius, 10.0), MIN_RADIUS_M, MAX_RADIUS_M)
	var group_phase := float(group_index) * GROUP_PHASE_STEP
	# Vento campionato alla quota del gruppo: tutti i membri condividono la stessa deriva.
	var wind := sample_wind_speed_ms(_layers, float(_num(src, "alt_km", 52.0)))
	return {
		"id": str(src.get("id", "organism_%d" % group_index)),
		"name": label,
		"kind": kind,
		"group_id": group_id,
		"member_index": member_index,
		"alt_km": float(_num(src, "alt_km", 52.0)) + offset.y / WORLD_Y_PER_KM,
		"base_center": center,
		"member_offset": offset,
		"radius_m": r,
		"drift_radius_m": clampf(float(_num(src, "drift_radius_m", 40.0)), 0.0, MAX_DRIFT_RADIUS_M),
		"drift_speed_ms": clampf(float(_num(src, "drift_speed_ms", 2.5)), 0.0, MAX_DRIFT_SPEED_MS),
		"group_phase": group_phase,
		"wind_speed_ms": wind,
		"wind_vx": wind_drift_vx(kind, wind),
		"bob_amp": clampf(r * BOB_AMP_RATIO, BOB_AMP_MIN, BOB_AMP_MAX),
		"bob_speed": BOB_SPEED_BASE + BOB_SPEED_STEP * float(member_index % 3),
		"bob_phase": float(member_index) * MEMBER_BOB_PHASE_STEP + group_phase * 0.5,
		"crown_top_y": crown_top_y(kind, r),
		"variant": variant_for(kind, str(src.get("variant", VARIANT_STANDARD))),
		"is_safe_respawn": false,
	}


func _center(src: Dictionary, key: String) -> Vector3:
	var xz: Variant = src.get(key, [0.0, 0.0])
	var x := 0.0
	var z := 0.0
	if xz is Array and (xz as Array).size() >= 2:
		x = _finite(_as_float(xz[0]), 0.0)
		z = _finite(_as_float(xz[1]), 0.0)
	return Vector3(x, world_y_for_alt(float(_num(src, "alt_km", 52.0))), z)


static func _has_any_organism(eco: Dictionary) -> bool:
	for key in ["solo_floaters", "floater_flocks", "trawler_groups"]:
		var v: Variant = eco.get(key, [])
		if v is Array and not (v as Array).is_empty():
			return true
	return false


static func _kinematics(spec: Dictionary) -> Dictionary:
	var radius := maxf(_num(spec, "drift_radius_m", 0.0), 0.0)
	var speed := maxf(_num(spec, "drift_speed_ms", 0.0), 0.0)
	var wind_vx := 0.0
	if spec.has("wind_vx"):
		wind_vx = maxf(_num(spec, "wind_vx", 0.0), 0.0)
	else:
		wind_vx = wind_drift_vx(str(spec.get("kind", KIND_WILD_FLOATER)), _num(spec, "wind_speed_ms", DEFAULT_WIND_SPEED_MS))
	var omega := speed / radius if radius > 0.01 else 0.0
	return {
		"omega": omega,
		"wind_vx": wind_vx,
		# Raffica limitata: |d(dx)/dt| della modulazione <= WIND_GUST_RATIO * wind_vx.
		"rx_gust": minf(radius * 0.25, (wind_vx * WIND_GUST_RATIO) / omega) if omega > 0.0001 else 0.0,
		"rz": radius * DRIFT_Z_MEANDER,
		"group_phase": _num(spec, "group_phase", 0.0),
		"bob_amp": _num(spec, "bob_amp", 0.0),
		"bob_speed": _num(spec, "bob_speed", 0.0),
		"bob_phase": _num(spec, "bob_phase", 0.0),
	}


static func _vec(spec: Dictionary, key: String) -> Vector3:
	var v: Variant = spec.get(key, Vector3.ZERO)
	if v is Vector3:
		var w: Vector3 = v
		if w.is_finite():
			return w
		return Vector3.ZERO
	return _vec3_from(v)


static func _vec3_from(v: Variant) -> Vector3:
	if v is Array and (v as Array).size() >= 3:
		return Vector3(_finite(_as_float(v[0]), 0.0), _finite(_as_float(v[1]), 0.0), _finite(_as_float(v[2]), 0.0))
	return Vector3.ZERO


static func _num(d: Dictionary, key: String, fallback: float) -> float:
	return _finite(_as_float(d.get(key, fallback)), fallback)


static func _as_float(v: Variant) -> float:
	if v is float or v is int:
		return float(v)
	return NAN


static func _finite(v: float, fallback: float) -> float:
	return fallback if (is_nan(v) or is_inf(v)) else v
