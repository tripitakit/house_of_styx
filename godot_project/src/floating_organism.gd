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

const FLOATER_SKIN: Color = Color(0.62, 0.74, 0.3, 0.42)      # verde-sulfureo traslucido
const FLOATER_SAC: Color = Color(0.92, 0.72, 0.3, 0.35)       # ambra-oliva
const FLOATER_VEIN: Color = Color(0.55, 1.0, 0.45)            # venature bioluminescenti
const TRAWLER_SKIN: Color = Color(0.36, 0.66, 0.55, 0.5)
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


# --- Costruzione ---------------------------------------------------------------

func _build() -> void:
	_built = true
	if organism_kind == EcosystemModelScript.KIND_TRAWLER:
		_build_trawler()
	else:
		_build_wild_floater()
	_build_crown_dock()
	_build_hull()


## Cupola ellissoidale con la sommita' esattamente a crown_top_y.
func _add_dome(color: Color, node_name: String) -> MeshInstance3D:
	var dome := SphereMesh.new()
	dome.radius = radius_m
	dome.height = crown_top_y * 2.0
	dome.radial_segments = 32
	dome.rings = 16
	var mi := _add_mesh(self, dome, _translucent(color), Vector3.ZERO)
	mi.name = node_name
	return mi


## Anello sulla superficie della cupola alla quota locale y.
func _dome_ring(y: float, thickness: float, material: Material) -> void:
	var t := clampf(y / crown_top_y, -0.99, 0.99)
	var rr := radius_m * sqrt(1.0 - t * t)
	var ring := TorusMesh.new()
	ring.inner_radius = maxf(rr - thickness, 0.05)
	ring.outer_radius = rr + thickness
	ring.rings = 32
	_add_mesh(self, ring, material, Vector3(0.0, y, 0.0))


func _build_wild_floater() -> void:
	var r := radius_m
	var h := crown_top_y
	_add_dome(FLOATER_SKIN, "Dome")
	# Venature bioluminescenti e coste radiali.
	var vein := _emissive(FLOATER_VEIN, 1.4)
	for k in [0.3, 0.62, 0.86]:
		_dome_ring(h * k, maxf(r * 0.012, 0.05), vein)
	for i in range(8):
		var a := TAU * float(i) / 8.0
		var rib := _box(Vector3(maxf(r * 0.02, 0.08), h * 0.9, maxf(r * 0.02, 0.08)))
		var mi := _add_mesh(self, rib, vein, Vector3(cos(a) * r * 0.62, h * 0.45, sin(a) * r * 0.62))
		mi.rotation = Vector3(sin(a) * 0.55, 0.0, -cos(a) * 0.55)
	# Sacche di idrogeno semi-visibili.
	for i in range(3):
		var a := TAU * float(i) / 3.0 + 0.4
		var sac := _sphere(r * 0.32)
		var s := _add_mesh(self, sac, _translucent(FLOATER_SAC), Vector3(cos(a) * r * 0.36, h * 0.15, sin(a) * r * 0.36))
		_sacs.append(s)
	# Membrana fotosintetica piana sulla corona: guida l'atterraggio dall'alto.
	var pad := CylinderMesh.new()
	var pad_h := 0.12 + h * 0.08
	pad.top_radius = clampf(r * 0.3, 1.6, 5.0)
	pad.bottom_radius = pad.top_radius * 1.05
	pad.height = pad_h
	pad.radial_segments = 24
	var plate := _add_mesh(self, pad, _emissive(Color(0.58, 0.78, 0.32), 0.3), Vector3(0.0, h - pad_h * 0.5, 0.0))
	plate.name = "CrownMembrane"
	# Tentacoli oscillanti che raccolgono aerosol acidi.
	var count := clampi(4 + int(r / 5.0), 4, 8)
	var tent_mat := _translucent(Color(0.7, 0.8, 0.35, 0.55))
	for i in range(count):
		var a := TAU * float(i) / float(count)
		var length := r * (1.2 + 0.5 * float(i % 3) / 2.0)
		var pivot := Node3D.new()
		pivot.name = "Tentacle_%d" % i
		pivot.position = Vector3(cos(a) * r * 0.5, -h * 0.6, sin(a) * r * 0.5)
		add_child(pivot)
		var tent := CylinderMesh.new()
		tent.top_radius = maxf(r * 0.018, 0.06)
		tent.bottom_radius = maxf(r * 0.006, 0.03)
		tent.height = length
		tent.radial_segments = 6
		_add_mesh(pivot, tent, tent_mat, Vector3(0.0, -length * 0.5, 0.0))
		_tentacles.append(pivot)


func _build_trawler() -> void:
	var r := radius_m
	var h := crown_top_y
	var brass := _mat(BRASS_COLOR, 0.35, 0.85)
	var copper := _mat(COPPER_COLOR, 0.4, 0.8)
	_add_dome(TRAWLER_SKIN, "Dome")
	# Sacche laterali traslucide (multilobate).
	var lobes := 3 if r >= 13.0 else 2
	for i in range(lobes):
		var a := TAU * float(i) / float(lobes) + 0.5
		var lobe := SphereMesh.new()
		lobe.radius = r * 0.45
		lobe.height = r * 0.7
		var s := _add_mesh(self, lobe, _translucent(Color(0.45, 0.75, 0.55, 0.45)), Vector3(cos(a) * r * 0.92, -h * 0.35, sin(a) * r * 0.92))
		_sacs.append(s)
	# Imbragatura in anelli d'ottone.
	_dome_ring(0.0, maxf(r * 0.03, 0.15), brass)
	_dome_ring(h * 0.55, maxf(r * 0.025, 0.12), brass)
	for i in range(4):
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var strap := _box(Vector3(maxf(r * 0.03, 0.15), h * 1.1, maxf(r * 0.03, 0.15)))
		var mi := _add_mesh(self, strap, brass, Vector3(cos(a) * r * 0.66, h * 0.35, sin(a) * r * 0.66))
		mi.rotation = Vector3(sin(a) * 0.6, 0.0, -cos(a) * 0.6)
	# Cisterne di raccolta in rame sotto la cupola.
	for side in [-1.0, 1.0]:
		var tank := CylinderMesh.new()
		tank.top_radius = r * 0.12
		tank.bottom_radius = r * 0.12
		tank.height = r * 0.5
		var t := _add_mesh(self, tank, copper, Vector3(side * r * 0.28, -h * 0.95, 0.0))
		t.rotation = Vector3(0.0, 0.0, PI * 0.5)
	# Reti-tentacoli da strascico con pesi e gabbie d'ottone.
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
		if i % 2 == 0:
			_add_mesh(pivot, _box(Vector3.ONE * maxf(r * 0.08, 0.5)), brass, Vector3(0.0, -length, 0.0))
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


## Corpo solido (StaticBody3D "HullBody") della cupola e delle sacche, tutto sotto CrownBody:
## la corona d'atterraggio resta libera. Solo primitive non scalate.
func _build_hull() -> void:
	var hull := StaticBody3D.new()
	hull.name = "HullBody"
	add_child(hull)
	var top_limit := crown_top_y - CROWN_BODY_THICKNESS - 0.05
	# Fascia centrale della cupola.
	var band_h := maxf(crown_top_y * 1.05, 0.8)
	_add_hull_shape(hull, _cyl_shape(radius_m * 0.90, band_h), Vector3(0.0, top_limit - band_h * 0.5, 0.0))
	# Pancia inferiore.
	_add_hull_shape(hull, _cyl_shape(radius_m * 0.62, maxf(crown_top_y * 0.70, 0.6)), Vector3(0.0, -crown_top_y * 0.60, 0.0))
	if organism_kind == EcosystemModelScript.KIND_TRAWLER:
		var lobes := 3 if radius_m >= 13.0 else 2
		for i in range(lobes):
			var a := TAU * float(i) / float(lobes) + 0.5
			var sp := SphereShape3D.new()
			sp.radius = radius_m * 0.36
			_add_hull_shape(hull, sp, Vector3(cos(a) * radius_m * 0.92, -crown_top_y * 0.35, sin(a) * radius_m * 0.92))


func _add_hull_shape(hull: StaticBody3D, shape: Shape3D, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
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


func _translucent(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.3
	m.emission_enabled = true
	m.emission = Color(color.r, color.g, color.b)
	m.emission_energy_multiplier = 0.25
	return m
