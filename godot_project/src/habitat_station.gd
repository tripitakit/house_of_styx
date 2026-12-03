class_name HabitatStation
extends Node3D
## Habitat fluttuante costruito proceduralmente.
##
## L'origine del nodo coincide con il centro della superficie del pad di atterraggio.
## Stili: "frontier_aerostat", "colony_relay", "colony_aerostat" (La Colonie, artificiali)
## e "bio_trawler" (Causapscal-des-Profondeurs, organico).

signal pilot_entered_pad(station: Node3D, body: Node3D)
signal pilot_exited_pad(station: Node3D, body: Node3D)

const PAD_RADIUS: float = 10.0
const PAD_THICKNESS: float = 1.0
const DOCK_HEIGHT: float = 1.4
const DOCK_ZONE_RADIUS: float = 15.0
const DOCK_ZONE_HEIGHT: float = 12.0
const BOB_AMPLITUDE: float = 1.2
const BOB_SPEED: float = 0.35

var habitat_id: String = "habitat"
var display_name: String = "Habitat"
var style: String = "frontier_aerostat"
var alt_km: float = 52.0
var is_spawn: bool = false
var description: String = ""
var beacon_color: Color = Color(1.0, 0.7, 0.3)

var dock_area: Area3D
var _base_position: Vector3 = Vector3.ZERO
var _bob_time: float = 0.0
var _bob_phase: float = 0.0
var _beacon_light: OmniLight3D
var _beacon_material: StandardMaterial3D
var _spinners: Array[Node3D] = []
var _built: bool = false


## Configura l'habitat dai dati JSON normalizzati di AtmosphereModel.
func configure(data: Dictionary, world_y: float) -> void:
	habitat_id = str(data.get("id", habitat_id))
	display_name = str(data.get("name", display_name))
	style = str(data.get("style", style))
	alt_km = float(data.get("alt_km", alt_km))
	is_spawn = bool(data.get("is_spawn", false))
	description = str(data.get("description", ""))
	var pos_xz: Variant = data.get("pos_xz", Vector2.ZERO)
	var xz: Vector2 = pos_xz if pos_xz is Vector2 else Vector2.ZERO
	_base_position = Vector3(xz.x, world_y, xz.y)
	position = _base_position
	_bob_phase = float(abs(habitat_id.hash()) % 628) / 100.0
	name = habitat_id.to_pascal_case()


func _ready() -> void:
	if not _built:
		_build()


func _process(delta: float) -> void:
	_bob_time += delta
	position = _base_position + Vector3(0.0, sin(_bob_time * BOB_SPEED + _bob_phase) * BOB_AMPLITUDE, 0.0)
	rotation.z = sin(_bob_time * BOB_SPEED * 0.7 + _bob_phase) * 0.012
	for s in _spinners:
		s.rotate_object_local(Vector3.FORWARD, delta * 1.8)
	if _beacon_light:
		var pulse := 0.5 + 0.5 * sin(_bob_time * 3.2)
		_beacon_light.light_energy = 1.2 + 2.4 * pulse
		_beacon_material.emission_energy_multiplier = 1.0 + 3.0 * pulse


## Posizione globale in cui il pilota si aggancia (sopra il pad).
func get_dock_position() -> Vector3:
	return to_global(Vector3(0.0, DOCK_HEIGHT, 0.0))


func get_beacon_position() -> Vector3:
	return to_global(Vector3(0.0, 9.0, 0.0))


func _build() -> void:
	_built = true
	match style:
		"bio_trawler":
			beacon_color = Color(0.4, 1.0, 0.55)
			_build_bio_trawler()
		"colony_relay":
			beacon_color = Color(0.35, 0.9, 1.0)
			_build_colony_relay()
		"colony_aerostat":
			beacon_color = Color(0.85, 0.92, 1.0)
			_build_colony_aerostat()
		_:
			beacon_color = Color(1.0, 0.68, 0.25)
			_build_frontier_aerostat()
	_build_pad()
	_build_beacon()
	_build_dock_area()


# --- Elementi comuni ----------------------------------------------------------

func _build_pad() -> void:
	var organic := style == "bio_trawler"
	var pad_color := Color(0.32, 0.5, 0.3) if organic else Color(0.36, 0.34, 0.32)
	var pad_mesh := CylinderMesh.new()
	pad_mesh.top_radius = PAD_RADIUS
	pad_mesh.bottom_radius = PAD_RADIUS * (0.75 if organic else 0.92)
	pad_mesh.height = PAD_THICKNESS
	pad_mesh.radial_segments = 32
	_add_mesh(self, pad_mesh, _mat(pad_color, 0.85), Vector3(0.0, -PAD_THICKNESS * 0.5, 0.0))

	# Anello luminoso di atterraggio.
	var ring := TorusMesh.new()
	ring.inner_radius = PAD_RADIUS * 0.78
	ring.outer_radius = PAD_RADIUS * 0.84
	ring.rings = 32
	_add_mesh(self, ring, _emissive(beacon_color, 1.6), Vector3(0.0, 0.05, 0.0))

	var body := StaticBody3D.new()
	body.name = "PadBody"
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = PAD_RADIUS
	cyl.height = PAD_THICKNESS
	shape.shape = cyl
	shape.position = Vector3(0.0, -PAD_THICKNESS * 0.5, 0.0)
	body.add_child(shape)
	add_child(body)


func _build_beacon() -> void:
	var mast := CylinderMesh.new()
	mast.top_radius = 0.15
	mast.bottom_radius = 0.25
	mast.height = 8.0
	_add_mesh(self, mast, _mat(Color(0.25, 0.25, 0.27), 0.5), Vector3(-PAD_RADIUS + 1.0, 4.0, 0.0))
	var bulb := SphereMesh.new()
	bulb.radius = 0.7
	bulb.height = 1.4
	_beacon_material = _emissive(beacon_color, 3.0)
	_add_mesh(self, bulb, _beacon_material, Vector3(-PAD_RADIUS + 1.0, 8.6, 0.0))
	_beacon_light = OmniLight3D.new()
	_beacon_light.light_color = beacon_color
	_beacon_light.omni_range = 70.0
	_beacon_light.light_energy = 2.0
	_beacon_light.position = Vector3(-PAD_RADIUS + 1.0, 9.0, 0.0)
	add_child(_beacon_light)


func _build_dock_area() -> void:
	dock_area = Area3D.new()
	dock_area.name = "DockArea"
	dock_area.monitoring = true
	dock_area.monitorable = false
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = DOCK_ZONE_RADIUS
	cyl.height = DOCK_ZONE_HEIGHT
	shape.shape = cyl
	shape.position = Vector3(0.0, DOCK_ZONE_HEIGHT * 0.5 - 1.0, 0.0)
	dock_area.add_child(shape)
	add_child(dock_area)
	dock_area.body_entered.connect(_on_dock_body_entered)
	dock_area.body_exited.connect(_on_dock_body_exited)


func _on_dock_body_entered(body: Node3D) -> void:
	pilot_entered_pad.emit(self, body)


func _on_dock_body_exited(body: Node3D) -> void:
	pilot_exited_pad.emit(self, body)


# --- Stili --------------------------------------------------------------------

## Relais D'Aquillon: aerostato di frontiera, involucro rattoppato e gondola leggera.
func _build_frontier_aerostat() -> void:
	var envelope_color := Color(0.78, 0.48, 0.24)
	var center := Vector3(-24.0, 26.0, 0.0)
	_add_mesh(self, _sphere(1.0), _mat(envelope_color, 0.7), center, Vector3.ZERO, Vector3(30.0, 13.0, 16.0))
	# Fasce di rinforzo.
	for i in range(5):
		var band := TorusMesh.new()
		band.inner_radius = 0.97
		band.outer_radius = 1.02
		var x := -0.8 + i * 0.4
		var r := sqrt(maxf(1.0 - x * x, 0.05))
		_add_mesh(self, band, _mat(Color(0.35, 0.24, 0.16), 0.9), center + Vector3(x * 30.0, 0.0, 0.0),
			Vector3(0.0, 0.0, PI * 0.5), Vector3(r * 13.0, 1.0, r * 16.0))
	# Gondola e cavi.
	_add_mesh(self, _box(Vector3(18.0, 5.0, 8.0)), _mat(Color(0.42, 0.36, 0.3), 0.8), Vector3(-22.0, 2.0, 0.0))
	for z in [-3.5, 3.5]:
		for x in [-28.0, -16.0]:
			_add_cable(Vector3(x, 4.5, z), Vector3(x, 14.0, z * 2.0))
	# Passerella verso il pad.
	_add_mesh(self, _box(Vector3(6.0, 0.4, 3.0)), _mat(Color(0.3, 0.28, 0.26), 0.9), Vector3(-11.0, -0.2, 0.0))
	# Pinne di coda.
	_add_mesh(self, _box(Vector3(6.0, 8.0, 0.4)), _mat(envelope_color.darkened(0.25), 0.8), center + Vector3(29.0, 4.0, 0.0))
	_add_mesh(self, _box(Vector3(6.0, 0.4, 9.0)), _mat(envelope_color.darkened(0.25), 0.8), center + Vector3(29.0, 0.0, 0.0))


## Causapscal-des-Profondeurs: bio-trawler organico, sacche gassose traslucide e tentacoli.
func _build_bio_trawler() -> void:
	var flesh := Color(0.36, 0.55, 0.38)
	var bladder := Color(0.55, 0.78, 0.5, 0.82)
	var lobes := [
		[Vector3(-22.0, 22.0, 0.0), Vector3(20.0, 14.0, 18.0)],
		[Vector3(-36.0, 18.0, 14.0), Vector3(12.0, 10.0, 11.0)],
		[Vector3(-34.0, 20.0, -15.0), Vector3(13.0, 11.0, 12.0)],
		[Vector3(-8.0, 24.0, -10.0), Vector3(9.0, 8.0, 9.0)],
	]
	for lobe in lobes:
		_add_mesh(self, _sphere(1.0), _translucent(bladder), lobe[0], Vector3.ZERO, lobe[1])
	# Nucleo carnoso e gondola organica.
	_add_mesh(self, _sphere(1.0), _mat(flesh.darkened(0.2), 0.95), Vector3(-22.0, 4.0, 0.0), Vector3.ZERO, Vector3(12.0, 6.0, 9.0))
	# Tentacoli-reti da strascico.
	for i in range(9):
		var angle := TAU * float(i) / 9.0
		var base := Vector3(-22.0 + cos(angle) * 10.0, 0.0, sin(angle) * 8.0)
		var length := 18.0 + float(i % 3) * 8.0
		var tendril := CylinderMesh.new()
		tendril.top_radius = 0.6
		tendril.bottom_radius = 0.1
		tendril.height = length
		_add_mesh(self, tendril, _mat(flesh, 0.9), base + Vector3(0.0, -length * 0.5, 0.0),
			Vector3(sin(angle) * 0.25, 0.0, cos(angle) * 0.25))
	# Punti bioluminescenti.
	for i in range(14):
		var a := TAU * float(i) / 14.0
		var p := Vector3(-22.0 + cos(a) * 19.0, 22.0 + sin(a * 2.0) * 6.0, sin(a) * 17.0)
		_add_mesh(self, _sphere(0.8), _emissive(Color(0.5, 1.0, 0.75), 2.5), p)
	# Peduncolo che collega il pad al nucleo.
	_add_mesh(self, _box(Vector3(10.0, 1.2, 4.0)), _mat(flesh, 0.95), Vector3(-10.0, -0.6, 0.0))


## Poste Saint-Laurent: stazione eolica/solare con anello rigido, pannelli e turbine.
func _build_colony_relay() -> void:
	var metal := Color(0.72, 0.74, 0.78)
	var hub := Vector3(-26.0, 10.0, 0.0)
	var torus := TorusMesh.new()
	torus.inner_radius = 16.0
	torus.outer_radius = 19.0
	torus.rings = 48
	_add_mesh(self, torus, _mat(metal, 0.35, 0.6), hub)
	_add_mesh(self, _sphere(1.0), _mat(Color(0.9, 0.9, 0.88), 0.4), hub + Vector3(0.0, 10.0, 0.0), Vector3.ZERO, Vector3(14.0, 8.0, 14.0))
	_add_mesh(self, _box(Vector3(10.0, 6.0, 10.0)), _mat(metal.darkened(0.2), 0.5, 0.4), hub)
	# Raggi e pannelli solari.
	for i in range(6):
		var a := TAU * float(i) / 6.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		_add_mesh(self, _box(Vector3(16.0, 0.5, 0.5)), _mat(metal, 0.4, 0.6), hub + dir * 8.5, Vector3(0.0, -a, 0.0))
		_add_mesh(self, _box(Vector3(7.0, 0.2, 4.0)), _mat(Color(0.1, 0.16, 0.35), 0.15, 0.3), hub + dir * 17.5 + Vector3(0.0, 1.5, 0.0), Vector3(0.0, -a, 0.15))
	# Turbine eoliche controvento.
	for z in [-12.0, 12.0]:
		var rotor := Node3D.new()
		rotor.position = hub + Vector3(-20.0, 4.0, z)
		rotor.rotation = Vector3(0.0, PI * 0.5, 0.0)
		add_child(rotor)
		for b in range(3):
			var blade := MeshInstance3D.new()
			blade.mesh = _box(Vector3(0.6, 7.0, 0.15))
			blade.material_override = _mat(Color(0.95, 0.95, 0.95), 0.5)
			var ba := TAU * float(b) / 3.0
			blade.position = Vector3(sin(ba) * 3.5, cos(ba) * 3.5, 0.0)
			blade.rotation = Vector3(0.0, 0.0, -ba)
			rotor.add_child(blade)
		_spinners.append(rotor)
	_add_mesh(self, _box(Vector3(8.0, 0.4, 3.0)), _mat(metal.darkened(0.3), 0.6, 0.4), Vector3(-12.0, -0.2, 0.0))


## Causapscal-des-Vents: grande aerostato amministrativo a piu' ponti.
func _build_colony_aerostat() -> void:
	var white := Color(0.93, 0.92, 0.88)
	var center := Vector3(-34.0, 30.0, 0.0)
	_add_mesh(self, _sphere(1.0), _mat(white, 0.35), center, Vector3.ZERO, Vector3(40.0, 18.0, 24.0))
	for i in range(3):
		var deck := CylinderMesh.new()
		deck.top_radius = 15.0 - i * 3.0
		deck.bottom_radius = 15.5 - i * 3.0
		deck.height = 3.0
		deck.radial_segments = 32
		_add_mesh(self, deck, _mat(Color(0.6, 0.63, 0.7), 0.4, 0.5), Vector3(-34.0, 1.0 + i * 3.4, 0.0))
		# Finestre illuminate.
		for w in range(12):
			var a := TAU * float(w) / 12.0
			var r := 15.2 - i * 3.0
			_add_mesh(self, _box(Vector3(1.2, 0.8, 0.2)), _emissive(Color(1.0, 0.88, 0.6), 1.8),
				Vector3(-34.0 + cos(a) * r, 1.0 + i * 3.4, sin(a) * r), Vector3(0.0, -a + PI * 0.5, 0.0))
	# Antenna e luci di posizione.
	_add_mesh(self, _box(Vector3(0.4, 14.0, 0.4)), _mat(Color(0.5, 0.5, 0.55), 0.4, 0.7), center + Vector3(0.0, 24.0, 0.0))
	_add_mesh(self, _sphere(0.6), _emissive(Color(1.0, 0.2, 0.2), 3.0), center + Vector3(0.0, 31.0, 0.0))
	for x in [-38.0, 38.0]:
		_add_mesh(self, _sphere(0.5), _emissive(Color(0.6, 0.8, 1.0), 2.5), center + Vector3(x, 0.0, 0.0))
	# Cavi di sospensione.
	for z in [-10.0, 10.0]:
		for x in [-46.0, -22.0]:
			_add_cable(Vector3(x, 8.0, z), Vector3(x, 16.0, z * 1.6))
	_add_mesh(self, _box(Vector3(14.0, 0.5, 4.0)), _mat(Color(0.55, 0.58, 0.64), 0.5, 0.4), Vector3(-15.0, -0.25, 0.0))


# --- Helper mesh/materiali --------------------------------------------------------

func _add_mesh(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3,
		rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _add_cable(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.01:
		return
	var cable := CylinderMesh.new()
	cable.top_radius = 0.08
	cable.bottom_radius = 0.08
	cable.height = length
	cable.radial_segments = 6
	var mi := _add_mesh(self, cable, _mat(Color(0.15, 0.14, 0.13), 0.9), (from + to) * 0.5)
	var dir := (to - from).normalized()
	var axis := Vector3.UP.cross(dir)
	if axis.length_squared() > 0.000001:
		mi.basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))


func _sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 24
	m.rings = 12
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _mat(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(color, 0.4)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _translucent(color: Color) -> StandardMaterial3D:
	var m := _mat(color, 0.3)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.rim_enabled = true
	m.rim = 0.6
	return m
