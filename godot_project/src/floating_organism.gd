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
const PORTHOLE_COLOR: Color = Color(1.0, 0.78, 0.36)
const PORTHOLE_ENERGY: float = 2.2
const IRON_COLOR: Color = Color(0.22, 0.21, 0.2)
const TRAWLER_LOBE_COUNT: int = 4
const BRASS_COLOR: Color = Color(0.78, 0.58, 0.26)
const COPPER_COLOR: Color = Color(0.72, 0.38, 0.2)

var organism_id: String = "organism"
var display_name: String = "Wild Floater"
var organism_kind: String = "wild_floater"   # "wild_floater" | "trawler"
var group_id: String = ""                    # "" se singolo, altrimenti id del branco/mandria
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
var _beacon_light: OmniLight3D
var _weather: WeatherSystemScript = null
var _wrap_shift_x: float = 0.0
var _weather_offset: Vector3 = Vector3.ZERO
var _weather_vel: Vector3 = Vector3.ZERO
var _member_offset: Vector3 = Vector3.ZERO


func configure(spec: Dictionary, weather_system: WeatherSystemScript = null) -> void:
	_spec = spec.duplicate()
	organism_id = str(spec.get("id", organism_id))
	display_name = str(spec.get("name", display_name))
	organism_kind = EcosystemModelScript.KIND_TRAWLER if str(spec.get("kind", "")) == EcosystemModelScript.KIND_TRAWLER else EcosystemModelScript.KIND_WILD_FLOATER
	group_id = str(spec.get("group_id", ""))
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
	_update_motion(delta)
	# Respiro delle sacche interne; tentacoli e reti trascinati all'indietro dalla deriva,
	# con un'oscillazione piu' viva quando il vento corre (la corona resta ferma).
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
		var knee := _tentacle_knees[i]
		var bend: Vector2 = knee.get_meta("bend", Vector2.ZERO)
		knee.rotation = Vector3(bend.x + trail.x * 0.6 + sin(kph) * TENTACLE_SWAY * 1.4, 0.0,
			bend.y + trail.y * 0.6 + cos(kph * 0.8) * TENTACLE_SWAY * 1.4)
	if _beacon_light:
		_beacon_light.light_energy = 1.4 + 1.2 * (0.5 + 0.5 * sin(_time * 2.6))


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
		# Correnti locali: l'organismo segue con ritardo uno scarto limitato (molla smorzata).
		var flow := _weather.sample_flow(base_pos + _weather_offset, alt_km, _time)
		var wd: Variant = flow.get("wind_delta", Vector3.ZERO)
		var d: Vector3 = wd if (wd is Vector3 and (wd as Vector3).is_finite()) else Vector3.ZERO
		var horiz := Vector2(d.x, d.z) * WEATHER_HORIZ_RESPONSE
		if horiz.length() > WEATHER_MAX_HORIZ_M:
			horiz = horiz.normalized() * WEATHER_MAX_HORIZ_M
		var target := Vector3(horiz.x, clampf(d.y * WEATHER_VERT_RESPONSE, -WEATHER_MAX_VERT_M, WEATHER_MAX_VERT_M), horiz.y)
		var old := _weather_offset
		_weather_offset = old.lerp(target, clampf(delta * WEATHER_FOLLOW_RATE, 0.0, 1.0))
		_weather_vel = (_weather_offset - old) / delta
	position = base_pos + _weather_offset
	alt_km = EcosystemModelScript.ALTITUDE_MIN_KM + position.y / EcosystemModelScript.WORLD_Y_PER_KM
	_sync_physics_bodies()


## Il physics server riceve subito la nuova posizione dei corpi (corona e scafo).
func _sync_physics_bodies() -> void:
	if not is_inside_tree():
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


## Colosso da pesca atmosferica opaco: cupola sommitale con CrownRing, scafo fusiforme lungo
## X (deriva sottovento), 4 lobi laterali imbragati in ottone, gondola abitata con oblo'
## caldi, cisterne di rame, pinne di coda e reti da strascico con gabbie.
func _build_trawler() -> void:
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
	# Reti da strascico con pesi e gabbie d'ottone.
	var net_mat := _mat(Color(0.3, 0.32, 0.28), 0.8)
	for i in range(6):
		var a := TAU * float(i) / 6.0
		var length := r * 1.5
		var pivot := Node3D.new()
		pivot.name = "TrawlNet_%d" % i
		pivot.position = Vector3(cos(a) * r * 0.6, -h * 0.7, sin(a) * r * 0.6)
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
			var cage := _add_mesh(pivot, _box(Vector3.ONE * maxf(r * 0.08, 0.5)), brass, Vector3(0.0, -length, 0.0))
			cage.name = "Cage"
		else:
			_add_mesh(pivot, _sphere(maxf(r * 0.05, 0.35)), brass, Vector3(0.0, -length, 0.0))
		_tentacles.append(pivot)
	# Anello d'attracco d'ottone e faro caldo sulla sommita'.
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
	add_child(_beacon_light)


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
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


## Pelle organica opaca: scrive nel depth buffer (niente pop-in dietro le nuvole).
func _opaque_organic(color: Color, roughness: float = 0.78, rim_strength: float = 0.35) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = roughness
	m.rim_enabled = true
	m.rim = rim_strength
	m.rim_tint = 0.4
	return m
