class_name FloatingOrganism
extends Node3D
## Organismo aerostatico di Venere: wild floater selvatico (da piccolo a colossale) o trawler
## bio-ingegnerizzato con imbragatura d'ottone. Geometria 100% procedurale.
##
## Il pilota si posa in piedi sulla sommita' della cupola (corona): CrownBody sostiene gli
## stivali a crown_top_y, DockArea copre la corona e get_dock_position() sta a
## crown_top_y + CROWN_DOCK_HEIGHT, come il pad di HabitatStation. L'organismo deriva
## sottovento (+X) secondo EcosystemModel.compute_position, ricircola nel corridoio del vento
## (mai mentre il pilota e' posato) e viene deviato dolcemente dalle celle meteo.
## Il pilota posato lo segue.

const EcosystemModelScript := preload("res://src/ecosystem_model.gd")
const WeatherSystemScript := preload("res://src/weather_system.gd")

signal pilot_entered_pad(station: Node3D, body: Node3D)
signal pilot_exited_pad(station: Node3D, body: Node3D)

const CROWN_BODY_THICKNESS: float = 1.0
const DOCK_ZONE_BELOW: float = 1.0
const DOCK_ZONE_ABOVE: float = 9.0
const DOCK_ZONE_MIN_RADIUS: float = 6.5
const BEACON_HEIGHT: float = 3.0
const TENTACLE_SWAY: float = 0.14
## Scia di tentacoli e reti: inclinazione all'indietro proporzionale alla deriva orizzontale.
const TENTACLE_TRAIL_SCALE: float = 0.048
const TENTACLE_TRAIL_MAX: float = 0.58
## Deflessione elastica smorzata dalle celle meteo (si somma alla deriva).
const WEATHER_HORIZ_RESPONSE: float = 1.1
const WEATHER_VERT_RESPONSE: float = 1.0
const WEATHER_MAX_HORIZ_M: float = 12.0
const WEATHER_MAX_VERT_M: float = 10.0
const WEATHER_FOLLOW_RATE: float = 0.9
const BREATH_SPEED: float = 0.9

## Pelli opache e coriacee (The House of Styx): scrivono nel depth buffer, quindi restano
## visibili a ogni distanza anche dietro i banchi di nuvole trasparenti.
const FLOATER_SKIN: Color = Color(0.72, 0.76, 0.30)        # campana sulfurea coriacea opaca
const FLOATER_CORE: Color = Color(0.38, 0.42, 0.20)        # sacco viscerale inferiore opaco
const FLOATER_SAC: Color = Color(0.86, 0.64, 0.24)         # lobi periferici opachi ambra-ocra
const FLOATER_VEIN: Color = Color(0.55, 1.0, 0.45)         # venature bioluminescenti
const TRAWLER_SKIN: Color = Color(0.24, 0.34, 0.27)        # pelle coriacea verde-ardesia opaca
const TRAWLER_LOBE: Color = Color(0.32, 0.44, 0.33)        # sacche aerostatiche laterali opache
const TRAWLER_BATHY_SKIN: Color = Color(0.16, 0.27, 0.34)  # blu-ardesia corazzato da abisso
const TRAWLER_SIPHON_SKIN: Color = Color(0.32, 0.36, 0.20) # bio-convoglio verde-oliva
const TRAWLER_SIPHON_SAC: Color = Color(0.58, 0.44, 0.22)  # camere e pinne ocra-bronzo
const TRAWLER_BRIG_SKIN: Color = Color(0.20, 0.32, 0.26)   # brigantino verde abissale
const PORTHOLE_COLOR: Color = Color(1.0, 0.78, 0.36)
const PORTHOLE_ENERGY: float = 2.2
const IRON_COLOR: Color = Color(0.22, 0.21, 0.2)
const TRAWLER_LOBE_COUNT: int = 4
const BRASS_COLOR: Color = Color(0.78, 0.58, 0.26)
const COPPER_COLOR: Color = Color(0.72, 0.38, 0.2)
## Velocita' di rotazione delle eliche del batiscafo (rad/s).
const BATHY_PROP_SPEED: float = 3.2

## LOD di prossimita' (il pilota e' lod_target): fisica entro PHYSICS_ACTIVE_RADIUS_M; animazioni
## secondarie piene entro ANIM_NEAR_RADIUS_M, a ~15 Hz fino a ANIM_FAR_RADIUS_M, sospese oltre.
## La deriva (position) si aggiorna sempre ad ogni frame: nessuno scatto visibile.
const PHYSICS_ACTIVE_RADIUS_M: float = 280.0
const ANIM_NEAR_RADIUS_M: float = 450.0
const ANIM_FAR_RADIUS_M: float = 1100.0
const ANIM_MID_INTERVAL_S: float = 0.066
## Luci con dissolvenza nativa in distanza.
const LIGHT_FADE_BEGIN_M: float = 180.0
const LIGHT_FADE_LENGTH_M: float = 120.0
## Tentacoli e reti sfumano nella foschia (VISIBILITY_RANGE_FADE_SELF): scafi e cupole mai.
const DETAIL_FADE_END_M: float = 1500.0
const DETAIL_FADE_MARGIN_M: float = 250.0
const LOD_NEAR: int = 0
const LOD_MID: int = 1
const LOD_FAR: int = 2

var organism_id: String = "organism"
var display_name: String = "Wild Floater"
var organism_kind: String = "wild_floater"   # "wild_floater" | "trawler"
var group_id: String = ""                    # "" se singolo, altrimenti id del branco/mandria
## Modello visivo: trawler "standard" | "bathyscaphe" | "siphonophore" | "dredge_brig";
## wild floater "standard" | "crowned" | "lantern".
var variant: String = "standard"
var alt_km: float = 52.0
var radius_m: float = 10.0
var beacon_color: Color = Color(0.65, 0.92, 0.45)
var is_safe_respawn: bool = false
var dock_area: Area3D
## Pilota posato sulla corona: il ricircolo nel corridoio resta congelato.
var has_docked_pilot: bool = false

var crown_top_y: float = 5.2
var _spec: Dictionary = {}
var _time: float = 0.0
var _built: bool = false
var _tentacles: Array[Node3D] = []
## Snodi inferiori dei tentacoli bi-segmentati del wild floater.
var _tentacle_knees: Array[Node3D] = []
var _crown_body: StaticBody3D
var _hull_body: StaticBody3D
var _sacs: Array[Node3D] = []
## Eliche animate (ruotano attorno al proprio asse locale Z).
var _rotors: Array[Node3D] = []
var _beacon_light: OmniLight3D
var _weather: WeatherSystemScript = null
var _wrap_shift_x: float = 0.0
var _weather_offset: Vector3 = Vector3.ZERO
var _weather_vel: Vector3 = Vector3.ZERO
var _member_offset: Vector3 = Vector3.ZERO
## Bersaglio del LOD (il pilota, impostato da Main). Se null tutto resta attivo ad ogni frame.
var lod_target: Node3D = null
## Piega a riposo di ogni snodo (parallela a _tentacle_knees): evita get_meta() ad ogni frame.
var _knee_bends: Array[Vector2] = []
var _lod_level: int = LOD_NEAR
var _physics_sleeping: bool = false
var _anim_accum: float = 0.0
var _flow_accum: float = 0.0
## Materiali condivisi tra tutti gli organismi (stessi parametri -> stessa istanza).
static var _material_cache: Dictionary = {}


func configure(spec: Dictionary, weather_system: WeatherSystemScript = null) -> void:
	_spec = spec.duplicate()
	organism_id = str(spec.get("id", organism_id))
	display_name = str(spec.get("name", display_name))
	organism_kind = EcosystemModelScript.KIND_TRAWLER if str(spec.get("kind", "")) == EcosystemModelScript.KIND_TRAWLER else EcosystemModelScript.KIND_WILD_FLOATER
	group_id = str(spec.get("group_id", ""))
	variant = EcosystemModelScript.variant_for(organism_kind, str(spec.get("variant", EcosystemModelScript.VARIANT_STANDARD)))
	radius_m = clampf(float(spec.get("radius_m", radius_m)), EcosystemModelScript.MIN_RADIUS_M, EcosystemModelScript.MAX_RADIUS_M)
	is_safe_respawn = bool(spec.get("is_safe_respawn", false))
	crown_top_y = EcosystemModelScript.crown_top_y(organism_kind, radius_m)
	beacon_color = Color(1.0, 0.76, 0.38) if organism_kind == EcosystemModelScript.KIND_TRAWLER else Color(0.65, 0.92, 0.45)
	name = organism_id.to_pascal_case()
	_member_offset = EcosystemModelScript._vec(spec, "member_offset")
	_weather = weather_system
	_wrap_shift_x = 0.0
	_weather_offset = Vector3.ZERO
	_weather_vel = Vector3.ZERO
	has_docked_pilot = false
	_time = 0.0
	_lod_level = LOD_NEAR
	# Fase deterministica: gli organismi non animano tutti nello stesso frame.
	_anim_accum = float(absi(organism_id.hash()) % 1000) / 1000.0 * ANIM_MID_INTERVAL_S
	_flow_accum = 0.0
	_update_motion(0.0)


func set_pilot_docked(docked: bool) -> void:
	has_docked_pilot = docked


## Inclinazione (rot_x, rot_z) di un tentacolo appeso lungo -Y per una deriva orizzontale
## (x, z): con deriva +X il tentacolo resta indietro verso -X (rot_z < 0). Clamp e NaN sicuri.
static func wind_trail_angles(drift_xz: Vector2) -> Vector2:
	var vx := 0.0 if (is_nan(drift_xz.x) or is_inf(drift_xz.x)) else drift_xz.x
	var vz := 0.0 if (is_nan(drift_xz.y) or is_inf(drift_xz.y)) else drift_xz.y
	return Vector2(clampf(vz * TENTACLE_TRAIL_SCALE, -TENTACLE_TRAIL_MAX, TENTACLE_TRAIL_MAX),
		clampf(-vx * TENTACLE_TRAIL_SCALE, -TENTACLE_TRAIL_MAX, TENTACLE_TRAIL_MAX))


func _ready() -> void:
	if not _built:
		_build()


func _process(delta: float) -> void:
	if is_nan(delta) or is_inf(delta) or delta <= 0.0:
		return
	_time += delta
	_lod_level = _compute_lod_level()
	_update_motion(delta)
	if _lod_level == LOD_FAR:
		return
	# Il pilota posato non dipende dal LOD; vicino anima ad ogni frame, in fascia media a ~15 Hz.
	for rotor in _rotors:
		rotor.rotate_object_local(Vector3.FORWARD, delta * BATHY_PROP_SPEED)
	if _beacon_light:
		_beacon_light.light_energy = 1.4 + 1.2 * (0.5 + 0.5 * sin(_time * 2.6))
	if _lod_level == LOD_MID:
		_anim_accum += delta
		if _anim_accum < ANIM_MID_INTERVAL_S:
			return
		_anim_accum = fmod(_anim_accum, ANIM_MID_INTERVAL_S)
	_animate_secondary()


## Respiro delle sacche interne; tentacoli e reti trascinati all'indietro dalla deriva,
## con un'oscillazione piu' viva quando il vento corre (la corona resta ferma).
func _animate_secondary() -> void:
	var breath := sin(_time * BREATH_SPEED + float(_spec.get("bob_phase", 0.0)))
	for s in _sacs:
		s.scale = Vector3.ONE * (1.0 + 0.05 * breath)
	var vel := get_drift_velocity()
	var flat := Vector2(vel.x, vel.z)
	var trail := wind_trail_angles(flat)
	var speed_hz := 0.8 + flat.length() * 0.12
	for i in range(_tentacles.size()):
		var ph := _time * speed_hz + float(i) * 1.3
		_tentacles[i].rotation = Vector3(trail.x + sin(ph) * TENTACLE_SWAY, 0.0, trail.y + cos(ph * 0.7) * TENTACLE_SWAY)
	for i in range(_tentacle_knees.size()):
		var kph := _time * speed_hz * 1.3 + float(i) * 0.9
		var bend := _knee_bends[i]
		_tentacle_knees[i].rotation = Vector3(bend.x + trail.x * 0.6 + sin(kph) * TENTACLE_SWAY * 1.4, 0.0,
			bend.y + trail.y * 0.6 + cos(kph * 0.8) * TENTACLE_SWAY * 1.4)


## Livello di dettaglio in base alla distanza dal pilota (sempre pieno se posato o senza target).
func _compute_lod_level() -> int:
	if has_docked_pilot or lod_target == null or not is_instance_valid(lod_target) or not is_inside_tree():
		return LOD_NEAR
	var dist_sq := global_position.distance_squared_to(lod_target.global_position)
	if dist_sq > ANIM_FAR_RADIUS_M * ANIM_FAR_RADIUS_M:
		return LOD_FAR
	if dist_sq > ANIM_NEAR_RADIUS_M * ANIM_NEAR_RADIUS_M:
		return LOD_MID
	return LOD_NEAR


## True se i corpi statici devono stare nel PhysicsServer (entro 280 m, pilota posato o senza target).
func _physics_active() -> bool:
	if has_docked_pilot or lod_target == null or not is_instance_valid(lod_target) or not is_inside_tree():
		return true
	return global_position.distance_squared_to(lod_target.global_position) <= PHYSICS_ACTIVE_RADIUS_M * PHYSICS_ACTIVE_RADIUS_M


## Punto di aggancio del pilota: sopra la sommita' della cupola (stivali a filo corona).
func get_dock_position() -> Vector3:
	return to_global(Vector3(0.0, crown_top_y + EcosystemModelScript.CROWN_DOCK_HEIGHT, 0.0))


func get_beacon_position() -> Vector3:
	return to_global(Vector3(0.0, crown_top_y + BEACON_HEIGHT, 0.0))


func get_refuel_profile() -> Dictionary:
	return EcosystemModelScript.refuel_profile_for_kind(organism_kind)


func get_drift_velocity() -> Vector3:
	var v := EcosystemModelScript.compute_velocity(_spec, _time) + _weather_vel
	return v if v.is_finite() else Vector3.ZERO


func get_spec() -> Dictionary:
	return _spec


func _update_motion(delta: float) -> void:
	var raw_pos := EcosystemModelScript.compute_position(_spec, _time)
	# Ricircolo di gruppo nel corridoio del vento, congelato col pilota posato (niente teletrasporti).
	if not has_docked_pilot:
		_wrap_shift_x = EcosystemModelScript.corridor_wrap_shift(raw_pos.x - _member_offset.x)
	var base_pos := raw_pos - Vector3(_wrap_shift_x, 0.0, 0.0)
	if _weather != null and delta > 0.0 and is_finite(delta):
		match _lod_level:
			LOD_FAR:
				# Lontano: niente query meteo, lo scarto decade dolcemente (deriva sempre fluida).
				var old := _weather_offset
				_weather_offset = old.lerp(Vector3.ZERO, clampf(delta * WEATHER_FOLLOW_RATE, 0.0, 1.0))
				_weather_vel = (_weather_offset - old) / delta
				_flow_accum = 0.0
			LOD_MID:
				_flow_accum += delta
				if _flow_accum >= ANIM_MID_INTERVAL_S:
					_follow_weather(base_pos, _flow_accum)
					_flow_accum = 0.0
			_:
				_follow_weather(base_pos, delta)
				_flow_accum = 0.0
	position = base_pos + _weather_offset
	alt_km = EcosystemModelScript.ALTITUDE_MIN_KM + position.y / EcosystemModelScript.WORLD_Y_PER_KM
	_sync_physics_bodies()


## Correnti locali: l'organismo segue con ritardo uno scarto limitato (molla smorzata).
func _follow_weather(base_pos: Vector3, dt: float) -> void:
	var flow := _weather.sample_flow(base_pos + _weather_offset, alt_km, _time)
	var wd: Variant = flow.get("wind_delta", Vector3.ZERO)
	var d: Vector3 = wd if (wd is Vector3 and (wd as Vector3).is_finite()) else Vector3.ZERO
	var horiz := Vector2(d.x, d.z) * WEATHER_HORIZ_RESPONSE
	if horiz.length() > WEATHER_MAX_HORIZ_M:
		horiz = horiz.normalized() * WEATHER_MAX_HORIZ_M
	var target := Vector3(horiz.x, clampf(d.y * WEATHER_VERT_RESPONSE, -WEATHER_MAX_VERT_M, WEATHER_MAX_VERT_M), horiz.y)
	var old := _weather_offset
	_weather_offset = old.lerp(target, clampf(dt * WEATHER_FOLLOW_RATE, 0.0, 1.0))
	_weather_vel = (_weather_offset - old) / dt


## Il physics server riceve subito la nuova posizione dei corpi (corona e scafo). Oltre
## PHYSICS_ACTIVE_RADIUS_M i corpi escono dal PhysicsServer (collision_layer 0) e non si aggiornano.
func _sync_physics_bodies() -> void:
	if not is_inside_tree():
		return
	var active := _physics_active()
	if active == _physics_sleeping:
		_physics_sleeping = not active
		for body in [_crown_body, _hull_body]:
			if body != null and is_instance_valid(body):
				(body as StaticBody3D).collision_layer = 1 if active else 0
	if not active:
		return
	force_update_transform()
	for body in [_crown_body, _hull_body]:
		if body != null and is_instance_valid(body):
			(body as StaticBody3D).force_update_transform()


# --- Costruzione ---------------------------------------------------------------

func _build() -> void:
	_built = true
	if organism_kind == EcosystemModelScript.KIND_TRAWLER:
		_build_trawler()
	else:
		_build_wild_floater()
	_build_crown_dock()
	_build_hull()
	_bake_anonymous_static_details()
	_merge_tentacle_parts()
	_apply_detail_fade()


## Calotta emisferica opaca con la sommita' esattamente a crown_top_y (base a y = 0).
func _add_dome(color: Color, node_name: String) -> MeshInstance3D:
	var dome := SphereMesh.new()
	dome.radius = radius_m
	dome.height = crown_top_y   # calotta: y da 0 a height
	dome.is_hemisphere = true
	dome.radial_segments = 32
	dome.rings = 12
	var mi := _add_mesh(self, dome, _opaque_organic(color), Vector3.ZERO)
	mi.name = node_name
	return mi


## Campana a ombrello: calotta + bordo svasato aperto verso il basso.
func _add_bell(color: Color) -> MeshInstance3D:
	var mi := _add_dome(color, "Dome")
	var skirt := CylinderMesh.new()
	var skirt_h := maxf(crown_top_y * 0.22, 0.4)
	skirt.top_radius = radius_m * 0.99
	skirt.bottom_radius = radius_m * 1.1
	skirt.height = skirt_h
	skirt.cap_top = false
	skirt.cap_bottom = false
	skirt.radial_segments = 32
	var sk := _add_mesh(self, skirt, mi.material_override, Vector3(0.0, -skirt_h * 0.5, 0.0))
	sk.name = "BellSkirt"
	return mi


## Anello orizzontale libero di raggio dato (venature del sacco viscerale).
func _dome_ring_at(pos: Vector3, ring_radius: float, thickness: float, material: Material) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = maxf(ring_radius - thickness, 0.05)
	ring.outer_radius = ring_radius + thickness
	ring.rings = 32
	_add_mesh(self, ring, material, pos)


## Anello sulla superficie della cupola alla quota locale y.
func _dome_ring(y: float, thickness: float, material: Material) -> void:
	var t := clampf(y / crown_top_y, -0.99, 0.99)
	var rr := radius_m * sqrt(1.0 - t * t)
	var ring := TorusMesh.new()
	ring.inner_radius = maxf(rr - thickness, 0.05)
	ring.outer_radius = rr + thickness
	ring.rings = 32
	_add_mesh(self, ring, material, Vector3(0.0, y, 0.0))


## Medusa-aerostato opaca: campana a ombrello, corona di lobi marginali pulsanti, sacco
## viscerale appeso, venature bioluminescenti e tentacoli bi-segmentati.
func _build_wild_floater() -> void:
	var r := radius_m
	var h := crown_top_y
	_add_bell(FLOATER_SKIN)
	# Venature bioluminescenti in rilievo e coste radiali.
	var vein := _emissive(FLOATER_VEIN, 1.4)
	for k in [0.3, 0.62, 0.86]:
		_dome_ring(h * k, maxf(r * 0.012, 0.05), vein)
	for i in range(8):
		var a := TAU * float(i) / 8.0
		var rib := _box(Vector3(maxf(r * 0.02, 0.08), h * 0.9, maxf(r * 0.02, 0.08)))
		var mi := _add_mesh(self, rib, vein, Vector3(cos(a) * r * 0.62, h * 0.45, sin(a) * r * 0.62))
		mi.rotation = Vector3(sin(a) * 0.55, 0.0, -cos(a) * 0.55)
	# Corona periferica di lobi organici opachi sul bordo della campana.
	var lobe_mat := _opaque_organic(FLOATER_SAC, 0.7, 0.4)
	var lobe_count := clampi(6 + int(r / 10.0), 6, 8)
	for i in range(lobe_count):
		var a := TAU * float(i) / float(lobe_count)
		var lobe := SphereMesh.new()
		lobe.radius = r * 0.2
		lobe.height = r * 0.3
		lobe.radial_segments = 16
		lobe.rings = 8
		var s := _add_mesh(self, lobe, lobe_mat, Vector3(cos(a) * r * 0.78, h * 0.05, sin(a) * r * 0.78))
		s.name = "MarginLobe_%d" % i
		_sacs.append(s)
		_add_mesh(self, _sphere(maxf(r * 0.025, 0.1)), vein, Vector3(cos(a) * r * 0.9, h * 0.12, sin(a) * r * 0.9))
	# Sacco viscerale opaco appeso sotto la campana (da -0.15 h a -1.1 h).
	var core := SphereMesh.new()
	core.radius = r * 0.38
	core.height = h * 0.95
	core.radial_segments = 24
	core.rings = 12
	var cs := _add_mesh(self, core, _opaque_organic(FLOATER_CORE, 0.85, 0.3), Vector3(0.0, -h * 0.625, 0.0))
	cs.name = "CoreSac"
	_sacs.append(cs)
	_dome_ring_at(Vector3(0.0, -h * 0.4, 0.0), r * 0.33, maxf(r * 0.012, 0.05), vein)
	# Membrana fotosintetica piana sulla corona: guida l'atterraggio dall'alto.
	var pad := CylinderMesh.new()
	var pad_h := 0.12 + h * 0.08
	pad.top_radius = clampf(r * 0.3, 1.6, 5.0)
	pad.bottom_radius = pad.top_radius * 1.05
	pad.height = pad_h
	pad.radial_segments = 24
	var plate := _add_mesh(self, pad, _emissive(Color(0.58, 0.78, 0.32), 0.3), Vector3(0.0, h - pad_h * 0.5, 0.0))
	plate.name = "CrownMembrane"
	# Tentacoli filamentosi a due segmenti: snodo rastremato e punta bioluminescente.
	var count := clampi(4 + int(r / 5.0), 4, 8)
	var tent_mat := _opaque_organic(Color(0.62, 0.66, 0.3), 0.8, 0.3)
	var tip_mat := _emissive(FLOATER_VEIN, 2.0)
	for i in range(count):
		var a := TAU * float(i) / float(count)
		var length := r * (1.2 + 0.5 * float(i % 3) / 2.0)
		var upper_len := length * 0.55
		var lower_len := length * 0.45
		var pivot := Node3D.new()
		pivot.name = "Tentacle_%d" % i
		pivot.position = Vector3(cos(a) * r * 0.55, -h * 0.1, sin(a) * r * 0.55)
		add_child(pivot)
		var upper := CylinderMesh.new()
		upper.top_radius = maxf(r * 0.02, 0.07)
		upper.bottom_radius = maxf(r * 0.012, 0.05)
		upper.height = upper_len
		upper.radial_segments = 6
		_add_mesh(pivot, upper, tent_mat, Vector3(0.0, -upper_len * 0.5, 0.0))
		var knee := Node3D.new()
		knee.name = "Knee"
		knee.position = Vector3(0.0, -upper_len, 0.0)
		# Piega verso l'esterno della campana.
		var bend := Vector2(sin(a) * 0.22, -cos(a) * 0.22)
		knee.set_meta("bend", bend)
		knee.rotation = Vector3(bend.x, 0.0, bend.y)
		pivot.add_child(knee)
		_add_mesh(knee, _sphere(maxf(r * 0.016, 0.06)), tent_mat, Vector3.ZERO)
		var lower := CylinderMesh.new()
		lower.top_radius = maxf(r * 0.012, 0.05)
		lower.bottom_radius = maxf(r * 0.004, 0.02)
		lower.height = lower_len
		lower.radial_segments = 6
		_add_mesh(knee, lower, tent_mat, Vector3(0.0, -lower_len * 0.5, 0.0))
		_add_mesh(knee, _sphere(maxf(r * 0.014, 0.08)), tip_mat, Vector3(0.0, -lower_len, 0.0))
		_tentacles.append(pivot)
		_tentacle_knees.append(knee)
		_knee_bends.append(bend)
	match variant:
		"crowned":
			_add_floater_crowned()
		"lantern":
			_add_floater_lantern(vein)


## Variante "crowned": coste radiali d'ottone in rilievo e seconda corona di sacche ocra.
func _add_floater_crowned() -> void:
	var r := radius_m
	var h := crown_top_y
	var gold := _mat(Color(0.92, 0.72, 0.28), 0.45, 0.25)
	for i in range(8):
		var a := TAU * (float(i) + 0.5) / 8.0
		var crest := _box(Vector3(maxf(r * 0.035, 0.12), h * 0.9, maxf(r * 0.035, 0.12)))
		var mi := _add_mesh(self, crest, gold, Vector3(cos(a) * r * 0.66, h * 0.45, sin(a) * r * 0.66))
		mi.name = "GoldCrest_%d" % i
		mi.rotation = Vector3(sin(a) * 0.55, 0.0, -cos(a) * 0.55)
	var sac_mat := _opaque_organic(FLOATER_SAC, 0.7, 0.4)
	for i in range(6):
		var a := TAU * float(i) / 6.0 + PI / 6.0
		var sac := _add_mesh(self, _sphere(r * 0.1), sac_mat, Vector3(cos(a) * r * 0.5, h * 0.78, sin(a) * r * 0.5))
		sac.name = "CrestSac_%d" % i
		_sacs.append(sac)


## Variante "lantern": sfere bioluminescenti extra sul bordo e nucleo viscerale costolato.
func _add_floater_lantern(vein: Material) -> void:
	var r := radius_m
	var h := crown_top_y
	var lamp := _emissive(Color(1.0, 0.85, 0.45), 2.4)
	for i in range(12):
		var a := TAU * float(i) / 12.0
		var bulb := _add_mesh(self, _sphere(maxf(r * 0.04, 0.15)), lamp, Vector3(cos(a) * r * 1.03, -h * 0.02, sin(a) * r * 1.03))
		bulb.name = "RimLantern_%d" % i
	for dy: float in [-0.25, 0.0, 0.25]:
		var ratio := dy / 0.475
		var rr := r * 0.38 * sqrt(maxf(1.0 - ratio * ratio, 0.05)) * 1.02
		_dome_ring_at(Vector3(0.0, -h * 0.625 + dy * h, 0.0), rr, maxf(r * 0.014, 0.06), vein)


## Trawler opaco: cupola sommitale con CrownRing, faro e reti da strascico comuni a tutti i
## modelli; lo scafo dipende da `variant` (standard, bathyscaphe, siphonophore, dredge_brig).
func _build_trawler() -> void:
	match variant:
		"bathyscaphe":
			_build_trawler_bathyscaphe()
		"siphonophore":
			_build_trawler_siphonophore()
		"dredge_brig":
			_build_trawler_dredge_brig()
		_:
			_build_trawler_standard()
	_build_trawler_crown()


## Colosso da pesca atmosferica opaco (modello storico verde-ardesia): scafo fusiforme lungo
## X (deriva sottovento), 4 lobi laterali imbragati in ottone, gondola abitata con oblo'
## caldi, cisterne di rame, pinne di coda e reti da strascico con gabbie.
func _build_trawler_standard() -> void:
	var r := radius_m
	var h := crown_top_y
	var brass := _mat(BRASS_COLOR, 0.35, 0.85)
	var copper := _mat(COPPER_COLOR, 0.4, 0.8)
	var iron := _mat(IRON_COLOR, 0.55, 0.7)
	var skin := _opaque_organic(TRAWLER_SKIN, 0.82, 0.3)
	_add_dome(TRAWLER_SKIN, "Dome")
	# Scafo biologico fusiforme: tre rigonfiamenti lungo X cinti da anelli d'ottone.
	var hull_y := -h * 0.15
	for i in range(3):
		var x := (float(i) - 1.0) * r * 0.55
		var bulge := SphereMesh.new()
		bulge.radius = r * 0.62 * (1.0 if i == 1 else 0.9)
		bulge.height = r * 1.1 * (1.0 if i == 1 else 0.9)
		bulge.radial_segments = 24
		bulge.rings = 12
		var b := _add_mesh(self, bulge, skin, Vector3(x, hull_y, 0.0))
		b.name = "HullBulge_%d" % i
	for x in [-0.85, -0.28, 0.28, 0.85]:
		var ring := TorusMesh.new()
		var rr := r * (0.5 if absf(x) < 0.5 else 0.4)
		ring.inner_radius = rr - maxf(r * 0.02, 0.1)
		ring.outer_radius = rr + maxf(r * 0.02, 0.1)
		ring.rings = 24
		var rm := _add_mesh(self, ring, brass, Vector3(x * r, hull_y, 0.0))
		rm.rotation = Vector3(0.0, 0.0, PI * 0.5)
	# Lobi laterali opachi imbragati in fasce d'ottone e cavi d'acciaio.
	var lobe_mat := _opaque_organic(TRAWLER_LOBE, 0.8, 0.35)
	var cable := _mat(Color(0.55, 0.56, 0.58), 0.4, 0.9)
	for p in trawler_lobe_positions(r, h):
		var lobe := SphereMesh.new()
		lobe.radius = r * 0.36
		lobe.height = r * 0.6
		lobe.radial_segments = 16
		lobe.rings = 8
		var s := _add_mesh(self, lobe, lobe_mat, p)
		s.name = "SideLobe_%d" % _sacs.size()
		_sacs.append(s)
		for dy in [-0.12, 0.12]:
			var band := TorusMesh.new()
			band.inner_radius = r * 0.33
			band.outer_radius = r * 0.37
			band.rings = 20
			_add_mesh(self, band, brass, p + Vector3(0.0, dy * r, 0.0))
		var strap := _box(Vector3(maxf(r * 0.015, 0.06), r * 0.5, maxf(r * 0.015, 0.06)))
		var sm := _add_mesh(self, strap, cable, (p + Vector3(0.0, hull_y, 0.0)) * Vector3(1.0, 0.5, 0.6))
		sm.rotation = Vector3(signf(p.z) * 0.9, 0.0, 0.0)
	# Imbragatura della cupola.
	_dome_ring(0.0, maxf(r * 0.03, 0.15), brass)
	_dome_ring(h * 0.55, maxf(r * 0.025, 0.12), brass)
	# Gondola d'equipaggio rigida appesa sotto la pancia, con oblo' caldi.
	var gondola := Node3D.new()
	gondola.name = "Gondola"
	gondola.position = Vector3(0.0, -h * 1.15, 0.0)
	add_child(gondola)
	var gsize := trawler_gondola_size(r)
	_add_mesh(gondola, _box(gsize), iron, Vector3.ZERO)
	_add_mesh(gondola, _box(Vector3(gsize.x * 1.02, maxf(r * 0.02, 0.12), gsize.z * 1.04)), brass, Vector3(0.0, gsize.y * 0.5, 0.0))
	_add_mesh(gondola, _box(Vector3(gsize.x * 0.6, gsize.y * 0.5, gsize.z * 0.8)), iron, Vector3(0.0, -gsize.y * 0.6, 0.0))
	var glow := _emissive(PORTHOLE_COLOR, PORTHOLE_ENERGY)
	for side in [-1.0, 1.0]:
		for k in range(5):
			var px := (float(k) - 2.0) / 2.0 * gsize.x * 0.38
			var port := CylinderMesh.new()
			port.top_radius = maxf(gsize.y * 0.16, 0.18)
			port.bottom_radius = port.top_radius
			port.height = 0.08
			port.radial_segments = 12
			var pm := _add_mesh(gondola, port, glow, Vector3(px, gsize.y * 0.08, side * (gsize.z * 0.5 + 0.03)))
			pm.name = "Porthole_%d" % (k + (5 if side > 0.0 else 0))
			pm.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var gondola_light := OmniLight3D.new()
	gondola_light.light_color = PORTHOLE_COLOR
	gondola_light.light_energy = 1.2
	gondola_light.omni_range = maxf(r * 0.9, 8.0)
	gondola_light.position = Vector3(0.0, -gsize.y, 0.0)
	_fade_light(gondola_light)
	gondola.add_child(gondola_light)
	# Quattro cavi di sospensione verso lo scafo.
	var hang := absf(-h * 1.15 - hull_y) - r * 0.4
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var c := CylinderMesh.new()
			c.top_radius = maxf(r * 0.008, 0.04)
			c.bottom_radius = c.top_radius
			c.height = maxf(hang, 0.5)
			c.radial_segments = 4
			_add_mesh(gondola, c, cable, Vector3(cx * gsize.x * 0.42, gsize.y * 0.5 + c.height * 0.5, cz * gsize.z * 0.42))
	# Due grandi cisterne di rame lungo i fianchi.
	for side in [-1.0, 1.0]:
		var tank := CylinderMesh.new()
		tank.top_radius = r * 0.12
		tank.bottom_radius = r * 0.12
		tank.height = r * 0.7
		var t := _add_mesh(self, tank, copper, Vector3(0.0, -h * 0.95, side * r * 0.42))
		t.name = "CopperTank_%d" % (1 if side > 0.0 else 0)
		t.rotation = Vector3(0.0, 0.0, PI * 0.5)
		for bx in [-0.25, 0.25]:
			var tb := TorusMesh.new()
			tb.inner_radius = r * 0.115
			tb.outer_radius = r * 0.14
			var tr := _add_mesh(self, tb, brass, Vector3(bx * r, -h * 0.95, side * r * 0.42))
			tr.rotation = Vector3(0.0, 0.0, PI * 0.5)
	# Pinne caudali stabilizzatrici a -X (coda sopravento).
	var fin_mat := _opaque_organic(TRAWLER_SKIN.darkened(0.2), 0.85, 0.2)
	var tail_x := -r * 1.25
	var vfin := _add_mesh(self, _box(Vector3(r * 0.45, r * 0.5, maxf(r * 0.04, 0.15))), fin_mat, Vector3(tail_x, hull_y + r * 0.2, 0.0))
	vfin.name = "TailFin"
	for side in [-1.0, 1.0]:
		_add_mesh(self, _box(Vector3(r * 0.4, maxf(r * 0.04, 0.15), r * 0.35)), fin_mat, Vector3(tail_x, hull_y, side * r * 0.3))
	_add_mesh(self, _box(Vector3(r * 0.47, maxf(r * 0.02, 0.1), maxf(r * 0.05, 0.18))), brass, Vector3(tail_x, hull_y + r * 0.45, 0.0))
	_add_trawl_nets(brass, 6, 0.6, 0.7, 1.5, 0.5)


## Draga-batiscafo corazzata blu-petrolio: scafo ellissoidale con fasce d'ottone, batisfera
## inferiore con oblo' illuminati, doppie eliche di poppa e gabbie pesanti.
func _build_trawler_bathyscaphe() -> void:
	var r := radius_m
	var h := crown_top_y
	var brass := _mat(BRASS_COLOR, 0.35, 0.85)
	var iron := _mat(IRON_COLOR, 0.55, 0.7)
	_add_dome(TRAWLER_BATHY_SKIN, "Dome")
	var armor := _opaque_organic(TRAWLER_BATHY_SKIN, 0.55, 0.25)
	var hull_y := -h * 0.15
	var hull := _add_mesh(self, _sphere(1.0), armor, Vector3(0.0, hull_y, 0.0))
	hull.name = "ArmoredHull"
	hull.scale = Vector3(r * 1.35, r * 0.5, r * 0.62)
	for x in [-0.9, -0.45, 0.0, 0.45, 0.9]:
		var k := sqrt(maxf(1.0 - (x / 1.35) * (x / 1.35), 0.04))
		_add_hull_band(Vector3(x * r, hull_y, 0.0), r * 0.5 * k, r * 0.62 * k, brass)
	# Chiglia di ferro e piastre rivettate sul dorso.
	_add_mesh(self, _box(Vector3(r * 1.9, maxf(r * 0.05, 0.2), maxf(r * 0.12, 0.4))), iron, Vector3(0.0, hull_y - r * 0.5, 0.0))
	for x in [-0.6, 0.0, 0.6]:
		_add_mesh(self, _box(Vector3(r * 0.4, maxf(r * 0.03, 0.12), r * 0.5)), iron, Vector3(x * r, hull_y + r * 0.49, 0.0))
	# Batisfera inferiore con oblo' caldi (opachi, emissivi) e puntone d'ottone.
	var sb := r * 0.3
	var bathy := Node3D.new()
	bathy.name = "Bathysphere"
	bathy.position = bathysphere_center(r, h)
	add_child(bathy)
	_add_mesh(bathy, _sphere(sb), armor, Vector3.ZERO)
	var ring := TorusMesh.new()
	ring.inner_radius = sb * 0.98
	ring.outer_radius = sb * 1.08
	ring.rings = 24
	_add_mesh(bathy, ring, brass, Vector3.ZERO)
	var glow := _emissive(PORTHOLE_COLOR, PORTHOLE_ENERGY)
	for i in range(6):
		var a := TAU * float(i) / 6.0
		var port := CylinderMesh.new()
		port.top_radius = maxf(sb * 0.2, 0.25)
		port.bottom_radius = port.top_radius
		port.height = 0.1
		port.radial_segments = 12
		var pm := _add_mesh(bathy, port, glow, Vector3(cos(a) * sb * 0.99, sb * 0.1, sin(a) * sb * 0.99))
		pm.name = "Porthole_%d" % i
		pm.rotation = Vector3(PI * 0.5 - 0.0, -a + PI * 0.5, 0.0)
	var dive_light := OmniLight3D.new()
	dive_light.light_color = PORTHOLE_COLOR
	dive_light.light_energy = 1.4
	dive_light.omni_range = maxf(r * 0.9, 8.0)
	_fade_light(dive_light)
	bathy.add_child(dive_light)
	var strut_top := hull_y - r * 0.5
	var strut_bottom := bathy.position.y + sb
	var strut := CylinderMesh.new()
	strut.top_radius = maxf(r * 0.05, 0.2)
	strut.bottom_radius = strut.top_radius
	strut.height = maxf(strut_top - strut_bottom, 0.3)
	strut.radial_segments = 8
	_add_mesh(self, strut, brass, Vector3(0.0, (strut_top + strut_bottom) * 0.5, 0.0))
	# Doppie eliche laterali di poppa su gondole di rame.
	for side in [-1.0, 1.0]:
		var nacelle := _add_mesh(self, _cylinder_mesh(maxf(r * 0.08, 0.3), r * 0.4), _mat(COPPER_COLOR, 0.4, 0.8),
			Vector3(-r * 1.3, hull_y, side * r * 0.72))
		nacelle.rotation = Vector3(0.0, 0.0, PI * 0.5)
		_add_rotor(Vector3(-r * 1.55, hull_y, side * r * 0.72), maxf(r * 0.28, 1.2), 4, brass)
	_add_trawl_nets(brass, 4, 0.7, 0.5, 1.2, 2.0)


## Convoglio bio-ingegnerizzato di sifonofori: 4 camere assiali ocra-bronzo cinte da collari
## d'ottone, pinne membranose laterali opache e lunghe reti-tentacolo.
func _build_trawler_siphonophore() -> void:
	var r := radius_m
	var h := crown_top_y
	var brass := _mat(BRASS_COLOR, 0.35, 0.85)
	_add_dome(TRAWLER_SIPHON_SKIN, "Dome")
	var chamber_mat := _opaque_organic(TRAWLER_SIPHON_SAC, 0.75, 0.4)
	var chambers := siphonophore_chambers(r, h)
	for i in range(chambers.size()):
		var c: Vector4 = chambers[i]
		var cm := _add_mesh(self, _sphere(c.w), chamber_mat, Vector3(c.x, c.y, c.z))
		cm.name = "Chamber_%d" % i
		_sacs.append(cm)
		_add_mesh(self, _sphere(maxf(c.w * 0.12, 0.2)), _emissive(FLOATER_VEIN, 1.6), Vector3(c.x, c.y + c.w * 0.92, c.z))
		if i < chambers.size() - 1:
			var nx := (chambers[i + 1] as Vector4).x
			var collar_x := (c.x + nx) * 0.5
			_add_hull_band(Vector3(collar_x, c.y, 0.0), c.w * 0.62, c.w * 0.62, brass)
	# Stelo assiale che lega le camere alla cupola.
	var stalk := _add_mesh(self, _cylinder_mesh(maxf(r * 0.07, 0.25), r * 2.4), _opaque_organic(TRAWLER_SIPHON_SKIN, 0.8, 0.3), Vector3(0.0, -h * 0.4, 0.0))
	stalk.rotation = Vector3(0.0, 0.0, PI * 0.5)
	# Pinne membranose laterali opache: due grandi a centro convoglio, due piccole alle estremita'.
	var fin_mat := _opaque_organic(TRAWLER_SIPHON_SAC.darkened(0.15), 0.85, 0.3)
	var fin_specs := [[0.0, 0.95, 1.0], [-0.95, 0.7, 0.55], [0.95, 0.7, 0.55]]
	for spec: Array in fin_specs:
		for side in [-1.0, 1.0]:
			var fin := _add_mesh(self, _sphere(1.0), fin_mat, Vector3(float(spec[0]) * r * 0.8, -h * 0.4, side * r * float(spec[1])))
			fin.name = "SideFin_%d_%d" % [int(roundf(float(spec[0]) * 10.0)), 1 if side > 0.0 else 0]
			fin.scale = Vector3(r * 0.5 * float(spec[2]), maxf(r * 0.035, 0.12), r * 0.3 * float(spec[2]))
			fin.rotation = Vector3(side * 0.35, 0.0, 0.0)
	_add_trawl_nets(brass, 8, 0.55, 0.5, 1.7, 0.4)


## Brigantino draga: scafo allungato verde abissale, vela-deflettore dorsale d'ottone e due
## grandi sacche-bilanciere (outrigger) distanziate su tralicci di ferro.
func _build_trawler_dredge_brig() -> void:
	var r := radius_m
	var h := crown_top_y
	var brass := _mat(BRASS_COLOR, 0.35, 0.85)
	var iron := _mat(IRON_COLOR, 0.55, 0.7)
	_add_dome(TRAWLER_BRIG_SKIN, "Dome")
	var skin := _opaque_organic(TRAWLER_BRIG_SKIN, 0.8, 0.3)
	var hull_y := brig_hull_y(h)
	var hull := _add_mesh(self, _sphere(1.0), skin, Vector3(0.0, hull_y, 0.0))
	hull.name = "BrigHull"
	hull.scale = Vector3(r * 1.3, r * 0.36, r * 0.46)
	for x in [-0.8, -0.4, 0.0, 0.4, 0.8]:
		var k := sqrt(maxf(1.0 - (x / 1.3) * (x / 1.3), 0.04))
		_add_hull_band(Vector3(x * r, hull_y, 0.0), r * 0.36 * k, r * 0.46 * k, brass)
	# Vela-deflettore dorsale d'ottone, a poppa fuori dalla corona d'atterraggio.
	var sail_x := -r * 1.05
	var sail_h := r * 0.95
	_add_mesh(self, _cylinder_mesh(maxf(r * 0.02, 0.1), sail_h), iron, Vector3(sail_x, hull_y + sail_h * 0.5, 0.0))
	var sail := _add_mesh(self, _box(Vector3(r * 0.4, sail_h * 0.85, maxf(r * 0.012, 0.08))), brass, Vector3(sail_x - r * 0.2, hull_y + sail_h * 0.5, 0.0))
	sail.name = "DeflectorSail"
	_add_mesh(self, _box(Vector3(r * 0.46, maxf(r * 0.02, 0.1), maxf(r * 0.03, 0.12))), iron, Vector3(sail_x - r * 0.2, hull_y + sail_h * 0.95, 0.0))
	# Bilancieri outrigger su tralicci.
	var sac_mat := _opaque_organic(TRAWLER_BRIG_SKIN.lightened(0.12), 0.8, 0.35)
	for side in [-1.0, 1.0]:
		var sc := brig_outrigger_center(r, h, side)
		var sac := _add_mesh(self, _sphere(r * 0.34), sac_mat, sc)
		sac.name = "Outrigger_%d" % (1 if side > 0.0 else 0)
		_sacs.append(sac)
		_add_hull_band(sc, r * 0.35, r * 0.35, brass)
		for tx in [-0.45, 0.45]:
			_add_strut(Vector3(tx * r, hull_y, side * r * 0.3), sc + Vector3(tx * r * 0.2, 0.0, -side * r * 0.2), iron)
	_add_trawl_nets(brass, 4, 0.55, 0.45, 1.5, 0.6)


## Anello d'attracco d'ottone, faro caldo e piastra sulla sommita' (comuni a ogni modello).
func _build_trawler_crown() -> void:
	var r := radius_m
	var h := crown_top_y
	var brass := _mat(BRASS_COLOR, 0.35, 0.85)
	var ring_r := clampf(r * 0.25, 2.0, 5.0)
	var plate := CylinderMesh.new()
	var plate_h := 0.12 + h * 0.06
	plate.top_radius = ring_r
	plate.bottom_radius = ring_r * 1.05
	plate.height = plate_h
	plate.radial_segments = 24
	_add_mesh(self, plate, _mat(Color(0.42, 0.4, 0.34), 0.6, 0.3), Vector3(0.0, h - plate_h * 0.5, 0.0))
	var crown_ring := TorusMesh.new()
	crown_ring.inner_radius = ring_r
	crown_ring.outer_radius = ring_r + 0.35
	crown_ring.rings = 32
	var cr := _add_mesh(self, crown_ring, brass, Vector3(0.0, h + 0.05, 0.0))
	cr.name = "CrownRing"
	var mast := CylinderMesh.new()
	mast.top_radius = 0.08
	mast.bottom_radius = 0.12
	mast.height = BEACON_HEIGHT
	_add_mesh(self, mast, brass, Vector3(ring_r + 0.2, h + BEACON_HEIGHT * 0.5, 0.0))
	_add_mesh(self, _sphere(0.4), _emissive(beacon_color, 3.0), Vector3(ring_r + 0.2, h + BEACON_HEIGHT, 0.0))
	_beacon_light = OmniLight3D.new()
	_beacon_light.light_color = beacon_color
	_beacon_light.omni_range = 40.0
	_beacon_light.light_energy = 2.0
	_beacon_light.position = Vector3(0.0, h + BEACON_HEIGHT, 0.0)
	_fade_light(_beacon_light)
	add_child(_beacon_light)


## Reti da strascico con pesi e gabbie d'ottone appese sotto lo scafo (registrate in _tentacles).
## `ring_k` = raggio dell'anello d'attacco in r, `y_k` = quota in -h, `length_k` = lunghezza in r,
## `cage_k` = fattore del lato delle gabbie (0.5 -> r * 0.08; gabbie pesanti: valori piu' alti).
func _add_trawl_nets(brass: Material, count: int, ring_k: float, y_k: float, length_k: float, cage_k: float) -> void:
	var r := radius_m
	var h := crown_top_y
	var net_mat := _mat(Color(0.3, 0.32, 0.28), 0.8)
	for i in range(count):
		var a := TAU * float(i) / float(count)
		var length := r * length_k
		var pivot := Node3D.new()
		pivot.name = "TrawlNet_%d" % i
		pivot.position = Vector3(cos(a) * r * ring_k, -h * y_k, sin(a) * r * ring_k)
		add_child(pivot)
		var line := CylinderMesh.new()
		line.top_radius = maxf(r * 0.012, 0.05)
		line.bottom_radius = line.top_radius
		line.height = length
		line.radial_segments = 6
		_add_mesh(pivot, line, net_mat, Vector3(0.0, -length * 0.5, 0.0))
		# Tela della rete: pannello sottile che si allarga verso il basso.
		var mesh_net := _box(Vector3(maxf(r * 0.16, 0.8), length * 0.45, 0.04))
		_add_mesh(pivot, mesh_net, net_mat, Vector3(0.0, -length * 0.7, 0.0))
		if i % 2 == 0:
			var cage := _add_mesh(pivot, _box(Vector3.ONE * maxf(r * cage_k * 0.16, 0.5)), brass, Vector3(0.0, -length, 0.0))
			cage.name = "Cage"
		else:
			_add_mesh(pivot, _sphere(maxf(r * 0.05, 0.35)), brass, Vector3(0.0, -length, 0.0))
		_tentacles.append(pivot)


## Collider piatto sotto la corona + zona di attracco centrata sulla sommita'.
func _build_crown_dock() -> void:
	var body := StaticBody3D.new()
	body.name = "CrownBody"
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = clampf(radius_m * 0.72, 3.0, 18.0)
	cyl.height = CROWN_BODY_THICKNESS
	shape.shape = cyl
	shape.position = Vector3(0.0, crown_top_y - CROWN_BODY_THICKNESS * 0.5, 0.0)
	body.add_child(shape)
	add_child(body)
	_crown_body = body

	dock_area = Area3D.new()
	dock_area.name = "DockArea"
	dock_area.monitoring = true
	dock_area.monitorable = false
	var zone := CollisionShape3D.new()
	var zcyl := CylinderShape3D.new()
	zcyl.radius = maxf(radius_m * 0.85, DOCK_ZONE_MIN_RADIUS)
	zcyl.height = DOCK_ZONE_BELOW + DOCK_ZONE_ABOVE
	zone.shape = zcyl
	zone.position = Vector3(0.0, crown_top_y + (DOCK_ZONE_ABOVE - DOCK_ZONE_BELOW) * 0.5, 0.0)
	dock_area.add_child(zone)
	add_child(dock_area)
	dock_area.body_entered.connect(_on_dock_body_entered)
	dock_area.body_exited.connect(_on_dock_body_exited)


## Corpo solido (StaticBody3D "HullBody") di campana/scafo, ventre e parti dei trawlers,
## tutto sotto CrownBody: la corona d'atterraggio resta libera. Solo primitive non scalate.
func _build_hull() -> void:
	var hull := StaticBody3D.new()
	hull.name = "HullBody"
	add_child(hull)
	_hull_body = hull
	var r := radius_m
	var h := crown_top_y
	var top_limit := crown_top_y - CROWN_BODY_THICKNESS - 0.05
	# Fascia superiore della campana / cupola.
	var band_h := maxf(h * 1.05, 0.8)
	_add_hull_shape(hull, _cyl_shape(r * 0.92, band_h), Vector3(0.0, top_limit - band_h * 0.5, 0.0))
	# Sacco viscerale / ventre inferiore.
	_add_hull_shape(hull, _cyl_shape(r * 0.65, maxf(h * 0.85, 0.8)), Vector3(0.0, -h * 0.60, 0.0))
	if organism_kind == EcosystemModelScript.KIND_TRAWLER:
		match variant:
			"bathyscaphe":
				var cap_b := CapsuleShape3D.new()
				cap_b.radius = minf(r * 0.5, top_limit + h * 0.15 - 0.01)
				cap_b.height = r * 2.6
				_add_hull_shape(hull, cap_b, Vector3(0.0, -h * 0.15, 0.0), Vector3(0.0, 0.0, PI * 0.5))
				var bs := SphereShape3D.new()
				bs.radius = r * 0.3
				_add_hull_shape(hull, bs, bathysphere_center(r, h))
			"siphonophore":
				for c in siphonophore_chambers(r, h):
					var cs := SphereShape3D.new()
					cs.radius = c.w
					_add_hull_shape(hull, cs, Vector3(c.x, c.y, c.z))
			"dredge_brig":
				var cap_d := CapsuleShape3D.new()
				cap_d.radius = minf(r * 0.38, top_limit - brig_hull_y(h) - 0.01)
				cap_d.height = r * 2.6
				_add_hull_shape(hull, cap_d, Vector3(0.0, brig_hull_y(h), 0.0), Vector3(0.0, 0.0, PI * 0.5))
				for side in [-1.0, 1.0]:
					var os := SphereShape3D.new()
					os.radius = r * 0.34
					_add_hull_shape(hull, os, brig_outrigger_center(r, h, side))
			_:
				for p in trawler_lobe_positions(r, h):
					var sp := SphereShape3D.new()
					sp.radius = r * 0.36
					_add_hull_shape(hull, sp, p)
				var box := BoxShape3D.new()
				box.size = trawler_gondola_size(r)
				_add_hull_shape(hull, box, Vector3(0.0, -h * 1.15, 0.0))
				# Capsula longitudinale lungo X; raggio limitato sotto la corona per i trawler piccoli.
				var cap := CapsuleShape3D.new()
				cap.radius = minf(r * 0.48, top_limit + h * 0.15 - 0.01)
				cap.height = r * 2.1
				_add_hull_shape(hull, cap, Vector3(0.0, -h * 0.15, 0.0), Vector3(0.0, 0.0, PI * 0.5))


## Centri dei 4 lobi laterali del trawler (fianchi +-Z, davanti e dietro lungo X).
static func trawler_lobe_positions(r: float, h: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for x in [-0.45, 0.45]:
		for z in [-0.7, 0.7]:
			out.append(Vector3(x * r, -h * 0.25, z * r))
	return out


## Dimensioni della gondola d'equipaggio del trawler.
static func trawler_gondola_size(r: float) -> Vector3:
	return Vector3(r * 0.9, maxf(r * 0.24, 1.8), maxf(r * 0.38, 2.8))


## Centro della batisfera del batiscafo (sotto lo scafo, sopra le gabbie).
static func bathysphere_center(r: float, h: float) -> Vector3:
	return Vector3(0.0, -h * 1.1 - r * 0.3, 0.0)


## Camere assiali del sifonoforo: (x, y, z, raggio) lungo l'asse X di deriva.
static func siphonophore_chambers(r: float, h: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var radii := [0.36, 0.42, 0.42, 0.34]
	for i in range(4):
		out.append(Vector4((float(i) - 1.5) * r * 0.72, -h * 0.4, 0.0, r * float(radii[i])))
	return out


## Quota dello scafo allungato del brigantino.
static func brig_hull_y(h: float) -> float:
	return -h * 0.3


## Centro della sacca-bilanciere del brigantino sul lato `side` (+-1 lungo Z).
static func brig_outrigger_center(r: float, h: float, side: float) -> Vector3:
	return Vector3(0.0, brig_hull_y(h) + r * 0.1, side * r * 1.25)


## Numero di forme di HullBody per modello di trawler (2 di base + specifiche).
static func trawler_hull_shape_count(variant_name: String) -> int:
	match variant_name:
		"bathyscaphe":
			return 4
		"siphonophore":
			return 6
		"dredge_brig":
			return 5
		_:
			return 2 + TRAWLER_LOBE_COUNT + 2


func _add_hull_shape(hull: StaticBody3D, shape: Shape3D, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
	cs.rotation = rot
	hull.add_child(cs)


func _cyl_shape(radius: float, height: float) -> CylinderShape3D:
	var c := CylinderShape3D.new()
	c.radius = radius
	c.height = height
	return c


func _on_dock_body_entered(body: Node3D) -> void:
	pilot_entered_pad.emit(self, body)


func _on_dock_body_exited(body: Node3D) -> void:
	pilot_exited_pad.emit(self, body)


# --- Utilita' mesh/materiali ----------------------------------------------------

func _add_mesh(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cylinder_mesh(radius: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 12
	return c


## Fascia d'ottone attorno all'asse X, con semiassi `ry` (verticale) e `rz` (trasversale).
func _add_hull_band(center: Vector3, ry: float, rz: float, material: Material) -> void:
	var band := TorusMesh.new()
	band.inner_radius = 0.97
	band.outer_radius = 1.03
	band.rings = 24
	band.ring_segments = 8
	var mi := _add_mesh(self, band, material, center)
	mi.rotation = Vector3(0.0, 0.0, PI * 0.5)
	mi.scale = Vector3(maxf(ry, 0.1), 1.0, maxf(rz, 0.1))


## Puntone cilindrico opaco tra due punti.
func _add_strut(from: Vector3, to: Vector3, material: Material) -> void:
	var length := from.distance_to(to)
	if length < 0.01:
		return
	var mi := _add_mesh(self, _cylinder_mesh(maxf(radius_m * 0.018, 0.08), length), material, (from + to) * 0.5)
	var dir := (to - from).normalized()
	var axis := Vector3.UP.cross(dir)
	if axis.length_squared() > 0.000001:
		mi.basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))


## Elica a pale d'ottone con asse lungo X (si anima in _process).
func _add_rotor(pos: Vector3, blade_len: float, blades: int, material: Material) -> void:
	var rotor := Node3D.new()
	rotor.name = "Rotor_%d" % _rotors.size()
	rotor.position = pos
	rotor.rotation = Vector3(0.0, PI * 0.5, 0.0)
	add_child(rotor)
	_add_mesh(rotor, _sphere(maxf(blade_len * 0.14, 0.2)), material, Vector3.ZERO)
	for b in range(blades):
		var ba := TAU * float(b) / float(blades)
		var blade := _add_mesh(rotor, _box(Vector3(maxf(blade_len * 0.16, 0.15), blade_len, 0.08)), material,
			Vector3(sin(ba) * blade_len * 0.5, cos(ba) * blade_len * 0.5, 0.0))
		blade.rotation = Vector3(0.0, 0.25, -ba)
	_rotors.append(rotor)


func _sphere(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 16
	s.rings = 8
	return s


func _box(box_size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = box_size
	return b


func _mat(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var key := "m|%s|%.4f|%.4f" % [_color_key(color), roughness, metallic]
	if not _material_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		m.metallic = metallic
		_material_cache[key] = m
	return _material_cache[key]


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var key := "e|%s|%.4f" % [_color_key(color), energy]
	if not _material_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
		_material_cache[key] = m
	return _material_cache[key]


## Pelle organica opaca: scrive nel depth buffer (niente pop-in dietro le nuvole).
func _opaque_organic(color: Color, roughness: float = 0.78, rim_strength: float = 0.35) -> StandardMaterial3D:
	var key := "o|%s|%.4f|%.4f" % [_color_key(color), roughness, rim_strength]
	if not _material_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(color.r, color.g, color.b, 1.0)
		m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = roughness
		m.rim_enabled = true
		m.rim = rim_strength
		m.rim_tint = 0.4
		_material_cache[key] = m
	return _material_cache[key]


static func _color_key(color: Color) -> String:
	return "%.4f,%.4f,%.4f,%.4f" % [color.r, color.g, color.b, color.a]


## Luce con dissolvenza nativa: oltre il fade non viene nemmeno inviata allo shader.
func _fade_light(light: OmniLight3D) -> void:
	light.distance_fade_enabled = true
	light.distance_fade_begin = LIGHT_FADE_BEGIN_M
	light.distance_fade_length = LIGHT_FADE_LENGTH_M


## Cavi e tentacoli sottili sfumano nella foschia (mai di colpo); scafi e cupole restano visibili.
func _apply_detail_fade() -> void:
	for pivot in _tentacles:
		for mi in pivot.find_children("*", "MeshInstance3D", true, false):
			var g := mi as MeshInstance3D
			g.visibility_range_end = DETAIL_FADE_END_M
			g.visibility_range_end_margin = DETAIL_FADE_MARGIN_M
			g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


# --- Static mesh baking ---------------------------------------------------------------

## Fonde per materiale le micro-mesh statiche anonime (anelli, costolature, cavi, fasce, puntoni,
## piastre, piloni del faro) in nodi BakedDetails_N. Restano intatti tutti i nodi nominati, le
## sacche animate, i tentacoli/reti, i rotori e le mesh Porthole_*.
func _is_anonymous(node: Node) -> bool:
	var nm := String(node.name)
	return nm.begins_with("@") or nm.begins_with("MeshInstance3D")


func _bake_anonymous_static_details() -> void:
	var groups: Dictionary = {}
	for host: Node3D in [self, get_node_or_null("Gondola"), get_node_or_null("Bathysphere")]:
		if host == null:
			continue
		for child in host.get_children():
			var mi := child as MeshInstance3D
			if mi == null or mi in _sacs or mi.material_override == null or mi.mesh == null:
				continue
			if not _is_anonymous(mi):
				continue
			if not groups.has(mi.material_override):
				groups[mi.material_override] = [] as Array[MeshInstance3D]
			(groups[mi.material_override] as Array[MeshInstance3D]).append(mi)
	var index := 0
	for mat: Material in groups.keys():
		var members: Array[MeshInstance3D] = groups[mat]
		if members.size() < 2:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi in members:
			var xf := mi.transform
			if mi.get_parent() != self:
				xf = (mi.get_parent() as Node3D).transform * xf
			for surf in range(mi.mesh.get_surface_count()):
				st.append_from(mi.mesh, surf, xf)
		var baked := MeshInstance3D.new()
		baked.name = "BakedDetails_%d" % index
		baked.mesh = st.commit()
		baked.material_override = mat
		add_child(baked)
		index += 1
		for mi in members:
			mi.get_parent().remove_child(mi)
			mi.free()


## Dentro ogni snodo e ogni rete le parti anonime (gambo, sfere, punta, tela, peso) si fondono in
## una sola mesh a piu' superfici, una per materiale: stesso aspetto, una draw call. I nodi
## articolati (Tentacle_*, Knee, TrawlNet_*) e le gabbie nominate (Cage) restano intatti.
func _merge_tentacle_parts() -> void:
	var hosts: Array[Node3D] = []
	for pivot in _tentacles:
		hosts.append(pivot)
	for knee in _tentacle_knees:
		hosts.append(knee)
	for host in hosts:
		var by_mat: Dictionary = {}
		var members: Array[MeshInstance3D] = []
		for child in host.get_children():
			var mi := child as MeshInstance3D
			if mi == null or mi.material_override == null or mi.mesh == null or not _is_anonymous(mi):
				continue
			members.append(mi)
			if not by_mat.has(mi.material_override):
				by_mat[mi.material_override] = [] as Array[MeshInstance3D]
			(by_mat[mi.material_override] as Array[MeshInstance3D]).append(mi)
		if members.size() < 2:
			continue
		var merged := ArrayMesh.new()
		for mat: Material in by_mat.keys():
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for mi: MeshInstance3D in by_mat[mat]:
				for surf in range(mi.mesh.get_surface_count()):
					st.append_from(mi.mesh, surf, mi.transform)
			st.commit(merged)
			merged.surface_set_material(merged.get_surface_count() - 1, mat)
		var node := MeshInstance3D.new()
		node.name = "MergedParts"
		node.mesh = merged
		host.add_child(node)
		for mi in members:
			host.remove_child(mi)
			mi.free()
