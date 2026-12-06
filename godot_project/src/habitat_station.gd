class_name HabitatStation
extends Node3D
## Habitat fluttuante costruito proceduralmente.
##
## L'origine del nodo coincide con il centro della superficie del pad di atterraggio.
## Stili: "frontier_aerostat", "colony_relay", "colony_aerostat", "colony_spire",
## "colony_catamaran", "colony_observatory" (La Colonie, artificiali) e "bio_trawler"
## (Causapscal-des-Profondeurs, organico).

signal pilot_entered_pad(station: Node3D, body: Node3D)
signal pilot_exited_pad(station: Node3D, body: Node3D)

const PAD_RADIUS: float = 10.0
const PAD_THICKNESS: float = 1.0
const DOCK_HEIGHT: float = 1.4
const DOCK_ZONE_RADIUS: float = 15.0
const DOCK_ZONE_HEIGHT: float = 12.0
const BOB_AMPLITUDE: float = 1.2
const BOB_SPEED: float = 0.35
## Cilindro d'approccio sopra il pad: nessun collider strutturale puo' invaderlo.
const PAD_CLEAR_RADIUS: float = 10.5
## Albero del faro dietro il pad, in diagonale: fuori dalla linea della camera (asse -X)
## quando il pilota attracca rivolto verso l'esterno (+X), e lontano dai serbatoi (-Z).
const BEACON_MAST_XZ: Vector2 = Vector2(-6.4, 6.4)
const PAD_CLEAR_Y_MIN: float = -0.5
const PAD_CLEAR_Y_MAX: float = 11.0
## LOD di prossimita' (pilota = lod_target): fisica e animazioni CPU solo entro questi raggi.
const PHYSICS_ACTIVE_RADIUS_M: float = 280.0
const ANIM_ACTIVE_RADIUS_M: float = 900.0
## Le luci dei fari sfumano con la distanza (nessuna luce inviata allo shader oltre il fade).
const LIGHT_FADE_BEGIN_M: float = 350.0
const LIGHT_FADE_LENGTH_M: float = 200.0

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
var _hull_body: StaticBody3D
var _pad_body: StaticBody3D
## Rotori, eliche e ingranaggi animati (ruotano attorno al proprio asse locale Z).
var _spinners: Array[Node3D] = []
var _spinner_speeds: Array[float] = []
var _built: bool = false
## Bersaglio del LOD (il pilota, impostato da Main). Se null fisica e animazioni restano sempre attive.
var lod_target: Node3D = null
## Mesh e mesh metalliche (metallic >= 0.6) della stazione PRIMA del baking statico.
var baked_part_count: int = 0
var baked_metallic_part_count: int = 0
var _physics_sleeping: bool = false
## Materiali condivisi tra tutte le stazioni (stessi parametri -> stessa istanza).
static var _material_cache: Dictionary = {}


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
	var near_phys := true
	var near_anim := true
	if lod_target != null and is_instance_valid(lod_target):
		var dist_sq := _base_position.distance_squared_to(lod_target.global_position)
		near_phys = dist_sq <= PHYSICS_ACTIVE_RADIUS_M * PHYSICS_ACTIVE_RADIUS_M
		near_anim = dist_sq <= ANIM_ACTIVE_RADIUS_M * ANIM_ACTIVE_RADIUS_M
	_set_physics_sleeping(not near_phys)
	if near_phys:
		_sync_physics_bodies()
	if not near_anim:
		return
	for i in range(_spinners.size()):
		_spinners[i].rotate_object_local(Vector3.FORWARD, delta * _spinner_speeds[i])
	if _beacon_light:
		var pulse := 0.5 + 0.5 * sin(_bob_time * 3.2)
		_beacon_light.light_energy = 1.2 + 2.4 * pulse
		_beacon_material.emission_energy_multiplier = 1.0 + 3.0 * pulse


## Lontano dal pilota i corpi statici escono dal PhysicsServer (collision_layer 0): nessun costo
## e nessun contatto possibile; entro il raggio tornano subito sul layer 1.
func _set_physics_sleeping(sleeping: bool) -> void:
	if sleeping == _physics_sleeping:
		return
	_physics_sleeping = sleeping
	for body in [_pad_body, _hull_body]:
		if body != null and is_instance_valid(body):
			(body as StaticBody3D).collision_layer = 0 if sleeping else 1


## Il physics server riceve subito la nuova posa (niente scafo "in ritardo" di un frame).
func _sync_physics_bodies() -> void:
	if not is_inside_tree():
		return
	force_update_transform()
	for body in [_pad_body, _hull_body]:
		if body != null and is_instance_valid(body):
			(body as StaticBody3D).force_update_transform()


## Posizione globale in cui il pilota si aggancia (sopra il pad).
func get_dock_position() -> Vector3:
	return to_global(Vector3(0.0, DOCK_HEIGHT, 0.0))


## Direzione orizzontale verso l'esterno rispetto allo scafo (-X): +X locale della piattaforma.
func get_dock_forward() -> Vector3:
	var out := global_transform.basis.x if is_inside_tree() else transform.basis.x
	out.y = 0.0
	return out.normalized() if out.length_squared() > 0.0001 else Vector3.RIGHT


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
		"colony_spire":
			beacon_color = Color(0.55, 0.95, 0.85)
			_build_colony_spire()
		"colony_catamaran":
			beacon_color = Color(1.0, 0.82, 0.45)
			_build_colony_catamaran()
		"colony_observatory":
			beacon_color = Color(0.75, 0.72, 1.0)
			_build_colony_observatory()
		_:
			beacon_color = Color(1.0, 0.68, 0.25)
			_build_frontier_aerostat()
	_build_pad()
	_build_hull()
	_build_pad_details()
	_build_beacon()
	_build_dock_area()
	_bake_static_meshes()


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
	_pad_body = body


## Collider strutturali (StaticBody3D "HullBody"): solo primitive non scalate, dimensionate
## con radius/height/size. Il cilindro d'approccio sopra il pad resta libero.
func _build_hull() -> void:
	var hull := StaticBody3D.new()
	hull.name = "HullBody"
	add_child(hull)
	_hull_body = hull
	var r90 := Vector3(0.0, 0.0, PI * 0.5)
	# Blocco serbatoi esterno al pad (comune a tutti gli stili), sul fianco -Z: il settore +X di decollo resta libero.
	_add_hull_shape(_box_shape(Vector3(8.4, 3.6, 2.2)), Vector3(0.0, 1.0, -(PAD_RADIUS + 2.2)))
	match style:
		"bio_trawler":
			_add_hull_shape(_sphere_shape(15.0), Vector3(-22.0, 22.0, 0.0))
			_add_hull_shape(_sphere_shape(10.5), Vector3(-36.0, 18.0, 14.0))
			_add_hull_shape(_sphere_shape(11.5), Vector3(-34.0, 20.0, -15.0))
			_add_hull_shape(_sphere_shape(8.0), Vector3(-8.0, 24.0, -10.0))
			_add_hull_shape(_capsule_shape(5.8, 20.0), Vector3(-22.0, 4.0, 0.0), r90)
		"colony_relay":
			_add_hull_shape(_cylinder_shape(7.5, 11.0), Vector3(-26.0, 10.5, 0.0))
			_add_hull_shape(_sphere_shape(9.5), Vector3(-26.0, 20.5, 0.0))
			# Anello esterno a segmenti: salta quelli che invaderebbero l'approccio al pad.
			for i in range(8):
				var a := TAU * float(i) / 8.0
				var pos := Vector3(-26.0 + cos(a) * 17.5, 10.0, sin(a) * 17.5)
				var seg := Vector3(3.4, 2.4, 13.5)
				var reach := Vector2(seg.x, seg.z).length() * 0.5
				if Vector2(pos.x, pos.z).length() - reach > PAD_CLEAR_RADIUS:
					_add_hull_shape(_box_shape(seg), pos, Vector3(0.0, -a, 0.0))
		"colony_aerostat":
			_add_hull_shape(_capsule_shape(18.0, 74.0), Vector3(-34.0, 30.0, 0.0), r90)
			_add_hull_shape(_cylinder_shape(14.5, 10.5), Vector3(-34.0, 4.5, 0.0))
			for z in [-10.0, 10.0]:
				_add_hull_shape(_cylinder_shape(2.0, 6.5), Vector3(2.0, 24.0, z), r90)
			# Guglia superiore.
			_add_hull_shape(_cylinder_shape(1.8, 12.0), Vector3(-34.0, 52.0, 0.0))
		"colony_spire":
			_add_hull_shape(_cylinder_shape(14.0, 10.0), Vector3(-28.0, 34.0, 0.0))
			_add_hull_shape(_cylinder_shape(5.5, 28.0), Vector3(-28.0, 15.0, 0.0))
			_add_hull_shape(_box_shape(Vector3(10.0, 4.0, 10.0)), Vector3(-28.0, 2.0, 0.0))
		"colony_catamaran":
			# Due scafi gemelli: le capsule (asse lungo X) restano sopra y = 15.5.
			for z in [-17.0, 17.0]:
				_add_hull_shape(_capsule_shape(10.5, 62.0), Vector3(-30.0, 26.0, z), r90)
			_add_hull_shape(_box_shape(Vector3(16.0, 5.0, 12.0)), Vector3(-28.0, 3.0, 0.0))
		"colony_observatory":
			_add_hull_shape(_sphere_shape(12.5), Vector3(-30.0, 24.0, 0.0))
			_add_hull_shape(_cylinder_shape(7.5, 16.0), Vector3(-30.0, 9.0, 0.0))
		_:
			_add_hull_shape(_capsule_shape(13.0, 52.0), Vector3(-24.0, 26.0, 0.0), r90)
			_add_hull_shape(_box_shape(Vector3(18.0, 5.0, 8.0)), Vector3(-22.0, 2.0, 0.0))
			for z in [-17.5, 17.5]:
				_add_hull_shape(_cylinder_shape(1.6, 4.5), Vector3(-18.0, 16.0, z), r90)
			# Pinna di coda.
			_add_hull_shape(_box_shape(Vector3(6.5, 8.5, 4.0)), Vector3(5.0, 28.0, 0.0))


func _add_hull_shape(shape: Shape3D, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
	cs.rotation = rot
	_hull_body.add_child(cs)
	return cs


func _box_shape(size: Vector3) -> BoxShape3D:
	var b := BoxShape3D.new()
	b.size = size
	return b


func _sphere_shape(radius: float) -> SphereShape3D:
	var sp := SphereShape3D.new()
	sp.radius = radius
	return sp


func _cylinder_shape(radius: float, height: float) -> CylinderShape3D:
	var c := CylinderShape3D.new()
	c.radius = radius
	c.height = height
	return c


func _capsule_shape(radius: float, height: float) -> CapsuleShape3D:
	var c := CapsuleShape3D.new()
	c.radius = radius
	c.height = height
	return c


func _build_beacon() -> void:
	var mast := CylinderMesh.new()
	mast.top_radius = 0.15
	mast.bottom_radius = 0.25
	mast.height = 8.0
	_add_mesh(self, mast, _mat(Color(0.25, 0.25, 0.27), 0.5), Vector3(BEACON_MAST_XZ.x, 4.0, BEACON_MAST_XZ.y))
	var bulb := SphereMesh.new()
	bulb.radius = 0.7
	bulb.height = 1.4
	# Unico materiale non condiviso: l'emissione pulsa nel tempo (vedi _process).
	_beacon_material = _make_emissive(beacon_color, 3.0)
	_add_mesh(self, bulb, _beacon_material, Vector3(BEACON_MAST_XZ.x, 8.6, BEACON_MAST_XZ.y))
	_beacon_light = OmniLight3D.new()
	_beacon_light.light_color = beacon_color
	_beacon_light.omni_range = 70.0
	_beacon_light.light_energy = 2.0
	_beacon_light.position = Vector3(BEACON_MAST_XZ.x, 9.0, BEACON_MAST_XZ.y)
	_beacon_light.distance_fade_enabled = true
	_beacon_light.distance_fade_begin = LIGHT_FADE_BEGIN_M
	_beacon_light.distance_fade_length = LIGHT_FADE_LENGTH_M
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


# --- Dettagli steampunk del pad -------------------------------------------------

## Colonnette con lanterne d'ottone sul bordo del pad e serbatoi di rifornimento in rame
## collegati da tubi (fuori dall'area di atterraggio, nessuna collisione).
func _build_pad_details() -> void:
	var details := Node3D.new()
	details.name = "PadDetails"
	add_child(details)
	for i in range(8):
		var a := TAU * float(i) / 8.0 + PI / 8.0
		var p := Vector3(cos(a) * (PAD_RADIUS - 0.4), 0.0, sin(a) * (PAD_RADIUS - 0.4))
		_add_mesh(details, _cylinder(0.12, 1.1), _brass_mat(), p + Vector3(0.0, 0.55, 0.0))
		_add_mesh(details, _sphere(0.22), _emissive(Color(1.0, 0.78, 0.4), 1.6), p + Vector3(0.0, 1.25, 0.0))
		_add_mesh(details, _cylinder(0.26, 0.06), _brass_mat(), p + Vector3(0.0, 1.5, 0.0))
	# Serbatoi di rifornimento (energia, ossigeno, gas pallone) in rame, sul fianco -Z del pad.
	for k in range(3):
		var tx := -3.0 + k * 3.0
		var tank_pos := Vector3(tx, 1.2, -(PAD_RADIUS + 2.2))
		_add_mesh(details, _cylinder(1.0, 2.4), _copper_mat(), tank_pos)
		_add_mesh(details, _sphere(1.0), _copper_mat(), tank_pos + Vector3(0.0, 1.2, 0.0), Vector3.ZERO, Vector3(1.0, 0.45, 1.0))
		_add_mesh(details, _torus(0.95, 1.08), _brass_mat(), tank_pos + Vector3(0.0, 0.6, 0.0))
		_add_mesh(details, _torus(0.95, 1.08), _brass_mat(), tank_pos + Vector3(0.0, -0.6, 0.0))
		_add_pipe(details, tank_pos + Vector3(0.0, -0.6, 1.0), Vector3(tx * 0.6, 0.15, -(PAD_RADIUS - 1.5)), _copper_mat())
	_add_mesh(details, _box(Vector3(8.0, 2.6, 1.2)), _iron_mat(), Vector3(0.0, -0.4, -(PAD_RADIUS + 2.2)))


# --- Stili --------------------------------------------------------------------

## Relais D'Aquillon: aerostato di frontiera con costolature meridiane d'ottone, gondola
## in ferro/ottone con oblo' caldi, doppie eliche laterali e cisterne sferiche in rame.
func _build_frontier_aerostat() -> void:
	var envelope_color := Color(0.7, 0.45, 0.25)
	var center := Vector3(-24.0, 26.0, 0.0)
	_add_mesh(self, _sphere(1.0), _mat(envelope_color, 0.75), center, Vector3.ZERO, Vector3(30.0, 13.0, 16.0))
	# Anelli trasversali d'ottone.
	for i in range(5):
		var x := -0.8 + i * 0.4
		var r := sqrt(maxf(1.0 - x * x, 0.05))
		_add_mesh(self, _torus(0.97, 1.03), _brass_mat(), center + Vector3(x * 30.0, 0.0, 0.0),
			Vector3(0.0, 0.0, PI * 0.5), Vector3(r * 13.2, 1.0, r * 16.2))
	# Costolature meridiane d'ottone.
	for m in range(4):
		var tilt := PI * 0.5 + (float(m) - 1.5) * 0.45
		_add_mesh(self, _torus(0.985, 1.015), _brass_mat(), center, Vector3(tilt, 0.0, 0.0), Vector3(30.2, 1.0, 14.6))
	# Gondola in ferro con fascia d'ottone e oblo' illuminati.
	var gondola := Vector3(-22.0, 2.0, 0.0)
	_add_mesh(self, _box(Vector3(18.0, 5.0, 8.0)), _iron_mat(), gondola)
	_add_mesh(self, _box(Vector3(18.4, 0.5, 8.4)), _brass_mat(), gondola + Vector3(0.0, 2.6, 0.0))
	_add_mesh(self, _box(Vector3(18.4, 0.4, 8.4)), _brass_mat(), gondola + Vector3(0.0, -2.4, 0.0))
	_add_portholes(gondola, Vector2(18.0, 8.0), 6, Color(1.0, 0.72, 0.35))
	for z in [-3.5, 3.5]:
		for x in [-28.0, -16.0]:
			_add_cable(Vector3(x, 4.5, z), Vector3(x, 14.0, z * 2.0))
	# Passerella in ferro rivettato verso il pad.
	_add_mesh(self, _box(Vector3(6.0, 0.4, 3.0)), _iron_mat(), Vector3(-11.0, -0.2, 0.0))
	for x in [-13.5, -8.5]:
		_add_mesh(self, _cylinder(0.08, 1.2), _brass_mat(), Vector3(x, 0.6, 1.4))
		_add_mesh(self, _cylinder(0.08, 1.2), _brass_mat(), Vector3(x, 0.6, -1.4))
	# Doppie eliche laterali.
	for side in [-1.0, 1.0]:
		var nacelle := center + Vector3(6.0, -10.0, side * 17.5)
		_add_mesh(self, _cylinder(1.0, 4.0), _copper_mat(), nacelle, Vector3(0.0, 0.0, PI * 0.5))
		_add_mesh(self, _box(Vector3(1.0, 0.4, 3.0)), _iron_mat(), nacelle + Vector3(0.0, 0.0, -side * 2.0))
		_add_propeller(nacelle + Vector3(2.3, 0.0, 0.0), Vector3(0.0, PI * 0.5, 0.0), 3.2, 4, 3.0 * side)
	# Cisterne sferiche in rame sotto la gondola.
	for z in [-2.5, 2.5]:
		_add_mesh(self, _sphere(1.6), _copper_mat(), gondola + Vector3(-5.0, -3.8, z))
		_add_mesh(self, _torus(1.5, 1.7), _brass_mat(), gondola + Vector3(-5.0, -3.8, z))
	# Pinne di coda in ferro con bordo d'ottone.
	_add_mesh(self, _box(Vector3(6.0, 8.0, 0.4)), _iron_mat(), center + Vector3(29.0, 4.0, 0.0))
	_add_mesh(self, _box(Vector3(6.0, 0.4, 9.0)), _iron_mat(), center + Vector3(29.0, 0.0, 0.0))
	_add_mesh(self, _box(Vector3(6.2, 0.3, 0.5)), _brass_mat(), center + Vector3(29.0, 8.0, 0.0))


## Causapscal-des-Profondeurs: bio-trawler organico. Sacche biologiche traslucide
## imbragate in anelli d'ottone, argani in ferro, zavorra in rame, tentacoli con gabbie.
func _build_bio_trawler() -> void:
	var flesh := Color(0.36, 0.55, 0.38)
	var bladder := Color(0.55, 0.78, 0.5, 0.8)
	var lobes := [
		[Vector3(-22.0, 22.0, 0.0), Vector3(20.0, 14.0, 18.0)],
		[Vector3(-36.0, 18.0, 14.0), Vector3(12.0, 10.0, 11.0)],
		[Vector3(-34.0, 20.0, -15.0), Vector3(13.0, 11.0, 12.0)],
		[Vector3(-8.0, 24.0, -10.0), Vector3(9.0, 8.0, 9.0)],
	]
	for lobe in lobes:
		var c: Vector3 = lobe[0]
		var sc: Vector3 = lobe[1]
		_add_mesh(self, _sphere(1.0), _translucent(bladder), c, Vector3.ZERO, sc)
		# Imbragatura: anello equatoriale e due anelli verticali d'ottone.
		_add_mesh(self, _torus(0.98, 1.04), _brass_mat(), c, Vector3.ZERO, Vector3(sc.x, 1.0, sc.z))
		_add_mesh(self, _torus(0.98, 1.03), _brass_mat(), c, Vector3(PI * 0.5, 0.0, 0.0), Vector3(sc.x, 1.0, sc.y))
		_add_mesh(self, _torus(0.98, 1.03), _brass_mat(), c, Vector3(0.0, 0.0, PI * 0.5), Vector3(sc.y, 1.0, sc.z))
	# Nucleo carnoso con piastre di ferro rivettate.
	var core := Vector3(-22.0, 4.0, 0.0)
	_add_mesh(self, _sphere(1.0), _mat(flesh.darkened(0.2), 0.95), core, Vector3.ZERO, Vector3(12.0, 6.0, 9.0))
	_add_mesh(self, _box(Vector3(14.0, 1.0, 6.0)), _iron_mat(), core + Vector3(0.0, -5.0, 0.0))
	# Argani industriali in ferro con tamburo d'ottone.
	for z in [-6.0, 6.0]:
		var winch := core + Vector3(6.0, -4.0, z)
		_add_mesh(self, _box(Vector3(3.0, 2.0, 2.0)), _iron_mat(), winch)
		_add_mesh(self, _cylinder(0.9, 2.4), _brass_mat(), winch + Vector3(0.0, 1.4, 0.0), Vector3(PI * 0.5, 0.0, 0.0))
	# Cisterne di zavorra in rame.
	for x in [-30.0, -14.0]:
		_add_mesh(self, _cylinder(1.4, 5.0), _copper_mat(), Vector3(x, -2.0, 0.0), Vector3(PI * 0.5, 0.0, 0.0))
		_add_mesh(self, _torus(1.3, 1.55), _brass_mat(), Vector3(x, -2.0, 0.0), Vector3(PI * 0.5, 0.0, 0.0))
	# Tentacoli-reti da strascico con gabbie di raccolta d'ottone.
	for i in range(9):
		var angle := TAU * float(i) / 9.0
		var base := Vector3(-22.0 + cos(angle) * 10.0, 0.0, sin(angle) * 8.0)
		var length := 18.0 + float(i % 3) * 8.0
		var tendril := CylinderMesh.new()
		tendril.top_radius = 0.6
		tendril.bottom_radius = 0.1
		tendril.height = length
		var tilt := Vector3(sin(angle) * 0.25, 0.0, cos(angle) * 0.25)
		_add_mesh(self, tendril, _mat(flesh, 0.9), base + Vector3(0.0, -length * 0.5, 0.0), tilt)
		if i % 2 == 0:
			var cage_pos := base + Vector3(cos(angle) * length * 0.24, -length, -sin(angle) * length * 0.24)
			for ring in range(3):
				_add_mesh(self, _torus(0.9, 1.0), _brass_mat(), cage_pos + Vector3(0.0, ring * 0.7, 0.0), Vector3.ZERO, Vector3(1.2, 1.0, 1.2))
			_add_mesh(self, _cylinder(0.05, 1.6), _brass_mat(), cage_pos + Vector3(0.0, 0.7, 0.0))
	# Punti bioluminescenti.
	for i in range(14):
		var a := TAU * float(i) / 14.0
		var p := Vector3(-22.0 + cos(a) * 19.0, 22.0 + sin(a * 2.0) * 6.0, sin(a) * 17.0)
		_add_mesh(self, _sphere(0.8), _emissive(Color(0.5, 1.0, 0.75), 2.5), p)
	# Peduncolo organico che collega il pad al nucleo.
	_add_mesh(self, _box(Vector3(10.0, 1.2, 4.0)), _mat(flesh, 0.95), Vector3(-10.0, -0.6, 0.0))


## Poste Saint-Laurent: anello in ottone/rame con ingranaggio rotante, turbine eoliche,
## pannelli solari, bobine condensatrici in rame e cupola d'osservazione vetrata.
func _build_colony_relay() -> void:
	var hub := Vector3(-26.0, 10.0, 0.0)
	_add_mesh(self, _torus(16.0, 19.0), _brass_mat(), hub)
	_add_mesh(self, _torus(15.4, 16.0), _copper_mat(), hub + Vector3(0.0, 0.8, 0.0))
	_add_mesh(self, _sphere(1.0), _mat(Color(0.86, 0.84, 0.78), 0.45, 0.3), hub + Vector3(0.0, 10.0, 0.0), Vector3.ZERO, Vector3(14.0, 8.0, 14.0))
	_add_mesh(self, _torus(0.98, 1.03), _brass_mat(), hub + Vector3(0.0, 10.0, 0.0), Vector3.ZERO, Vector3(14.0, 1.0, 14.0))
	_add_mesh(self, _box(Vector3(10.0, 6.0, 10.0)), _iron_mat(), hub)
	# Cupola d'osservazione vetrata con montanti d'ottone.
	var dome := SphereMesh.new()
	dome.radius = 4.5
	dome.height = 4.5
	dome.is_hemisphere = true
	_add_mesh(self, dome, _glass_mat(), hub + Vector3(0.0, 3.0, 0.0))
	for i in range(6):
		var a := TAU * float(i) / 6.0
		_add_mesh(self, _torus(4.45, 4.6), _brass_mat(), hub + Vector3(0.0, 3.0, 0.0), Vector3(PI * 0.5, a, 0.0), Vector3(1.0, 1.0, 1.0))
	# Raggi e pannelli solari.
	for i in range(6):
		var a := TAU * float(i) / 6.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		_add_mesh(self, _box(Vector3(16.0, 0.5, 0.5)), _brass_mat(), hub + dir * 8.5, Vector3(0.0, -a, 0.0))
		_add_mesh(self, _box(Vector3(7.0, 0.2, 4.0)), _mat(Color(0.1, 0.16, 0.35), 0.15, 0.3), hub + dir * 17.5 + Vector3(0.0, 1.5, 0.0), Vector3(0.0, -a, 0.15))
	# Ingranaggio rotante sotto il mozzo (asse verticale).
	var gear := _add_spinner(hub + Vector3(0.0, -3.6, 0.0), Vector3(PI * 0.5, 0.0, 0.0), 0.6)
	gear.name = "MainGear"
	_add_mesh(gear, _cylinder(5.0, 0.8), _brass_mat(), Vector3.ZERO, Vector3(PI * 0.5, 0.0, 0.0))
	for t in range(16):
		var ta := TAU * float(t) / 16.0
		_add_mesh(gear, _box(Vector3(1.0, 1.0, 0.8)), _brass_mat(), Vector3(cos(ta) * 5.3, sin(ta) * 5.3, 0.0), Vector3(0.0, 0.0, ta))
	# Bobine condensatrici in rame.
	for z in [-7.0, 7.0]:
		var coil := hub + Vector3(6.0, 4.0, z)
		_add_mesh(self, _cylinder(0.5, 5.0), _iron_mat(), coil)
		for c in range(7):
			_add_mesh(self, _torus(0.55, 0.85), _copper_mat(), coil + Vector3(0.0, -2.0 + c * 0.65, 0.0))
		_add_mesh(self, _sphere(0.9), _emissive(Color(0.5, 0.85, 1.0), 2.0), coil + Vector3(0.0, 3.0, 0.0))
	# Turbine eoliche controvento.
	for z in [-12.0, 12.0]:
		_add_mesh(self, _cylinder(0.5, 3.0), _copper_mat(), hub + Vector3(-18.6, 4.0, z), Vector3(0.0, 0.0, PI * 0.5))
		_add_propeller(hub + Vector3(-20.0, 4.0, z), Vector3(0.0, PI * 0.5, 0.0), 3.5, 3, 1.8)
	_add_mesh(self, _box(Vector3(8.0, 0.4, 3.0)), _iron_mat(), Vector3(-12.0, -0.2, 0.0))


## Causapscal-des-Vents: grande dirigibile vittoriano multiponte con costolature d'ottone,
## balaustre, doppie eliche controrotanti, doppi camini di sfiato e guglia sommitale.
func _build_colony_aerostat() -> void:
	var white := Color(0.9, 0.88, 0.82)
	var center := Vector3(-34.0, 30.0, 0.0)
	_add_mesh(self, _sphere(1.0), _mat(white, 0.45, 0.1), center, Vector3.ZERO, Vector3(40.0, 18.0, 24.0))
	for i in range(7):
		var x := -0.85 + i * 0.283
		var r := sqrt(maxf(1.0 - x * x, 0.05))
		_add_mesh(self, _torus(0.97, 1.02), _brass_mat(), center + Vector3(x * 40.0, 0.0, 0.0),
			Vector3(0.0, 0.0, PI * 0.5), Vector3(r * 18.2, 1.0, r * 24.2))
	for m in range(3):
		var tilt := PI * 0.5 + (float(m) - 1.0) * 0.5
		_add_mesh(self, _torus(0.985, 1.015), _brass_mat(), center, Vector3(tilt, 0.0, 0.0), Vector3(40.3, 1.0, 21.0))
	# Ponti con balaustre e finestre illuminate.
	for i in range(3):
		var deck_y := 1.0 + i * 3.4
		var radius := 15.0 - i * 3.0
		var deck := CylinderMesh.new()
		deck.top_radius = radius
		deck.bottom_radius = radius + 0.5
		deck.height = 3.0
		deck.radial_segments = 32
		_add_mesh(self, deck, _iron_mat(), Vector3(-34.0, deck_y, 0.0))
		_add_mesh(self, _torus(radius + 0.4, radius + 0.6), _brass_mat(), Vector3(-34.0, deck_y + 2.4, 0.0))
		for w in range(12):
			var a := TAU * float(w) / 12.0
			var px := -34.0 + cos(a) * (radius + 0.5)
			var pz := sin(a) * (radius + 0.5)
			_add_mesh(self, _cylinder(0.08, 0.9), _brass_mat(), Vector3(px, deck_y + 1.95, pz))
			_add_mesh(self, _cylinder(0.45, 0.2), _emissive(Color(1.0, 0.85, 0.55), 1.8),
				Vector3(-34.0 + cos(a) * (radius + 0.2), deck_y, sin(a) * (radius + 0.2)), Vector3(PI * 0.5, -a + PI * 0.5, 0.0))
	# Doppie eliche controrotanti a poppa.
	for side in [-1.0, 1.0]:
		var nacelle := center + Vector3(36.0, -6.0, side * 10.0)
		_add_mesh(self, _cylinder(1.4, 6.0), _copper_mat(), nacelle, Vector3(0.0, 0.0, PI * 0.5))
		_add_mesh(self, _torus(1.3, 1.6), _brass_mat(), nacelle, Vector3(0.0, 0.0, PI * 0.5))
		_add_propeller(nacelle + Vector3(3.4, 0.0, 0.0), Vector3(0.0, PI * 0.5, 0.0), 4.5, 4, 2.6 * side)
	# Doppi camini di sfiato in rame.
	for z in [-4.0, 4.0]:
		var stack := center + Vector3(10.0, 18.0, z)
		_add_mesh(self, _cylinder(1.1, 7.0), _copper_mat(), stack)
		_add_mesh(self, _torus(1.0, 1.4), _brass_mat(), stack + Vector3(0.0, 3.4, 0.0))
		_add_mesh(self, _cylinder(0.9, 0.3), _mat(Color(0.05, 0.05, 0.05), 0.9), stack + Vector3(0.0, 3.55, 0.0))
	# Guglia sommitale con luce di posizione.
	var spire := CylinderMesh.new()
	spire.top_radius = 0.0
	spire.bottom_radius = 1.2
	spire.height = 14.0
	_add_mesh(self, spire, _brass_mat(), center + Vector3(0.0, 24.0, 0.0))
	_add_mesh(self, _sphere(0.6), _emissive(Color(1.0, 0.2, 0.2), 3.0), center + Vector3(0.0, 31.4, 0.0))
	for x in [-38.0, 38.0]:
		_add_mesh(self, _sphere(0.5), _emissive(Color(0.6, 0.8, 1.0), 2.5), center + Vector3(x, 0.0, 0.0))
	for z in [-10.0, 10.0]:
		for x in [-46.0, -22.0]:
			_add_cable(Vector3(x, 8.0, z), Vector3(x, 16.0, z * 1.6))
	_add_mesh(self, _box(Vector3(14.0, 0.5, 4.0)), _iron_mat(), Vector3(-15.0, -0.25, 0.0))


## Fleche Val-d'Or: guglia solare stratosferica. Guscio lenticolare avorio/ottone in cima a una
## torre reticolare di ferro, 4 grandi ali solari radiali e 3 eliche controrotanti.
func _build_colony_spire() -> void:
	var hub := Vector3(-28.0, 34.0, 0.0)
	_add_mesh(self, _sphere(1.0), _mat(Color(0.93, 0.9, 0.8), 0.4, 0.15), hub, Vector3.ZERO, Vector3(24.0, 10.0, 24.0))
	# Anelli d'ottone sul guscio: equatore e due paralleli.
	for dy in [-6.0, 0.0, 6.0]:
		var k := sqrt(maxf(1.0 - (dy / 10.0) * (dy / 10.0), 0.05))
		_add_mesh(self, _torus(0.97, 1.03), _brass_mat(), hub + Vector3(0.0, dy, 0.0), Vector3.ZERO, Vector3(24.0 * k, 1.0, 24.0 * k))
	_add_mesh(self, _sphere(2.2), _emissive(Color(0.55, 0.95, 0.85), 1.6), hub + Vector3(0.0, 10.4, 0.0))
	# Torre reticolare: 4 montanti, anelli d'ottone e controventi diagonali in ferro.
	var tower := Vector3(-28.0, 0.0, 0.0)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			_add_mesh(self, _cylinder(0.4, 27.0), _iron_mat(), tower + Vector3(cx * 2.6, 16.5, cz * 2.6))
	for i in range(6):
		var ty := 5.0 + float(i) * 4.6
		_add_mesh(self, _torus(3.5, 3.85), _brass_mat(), tower + Vector3(0.0, ty, 0.0))
		if i < 5:
			for side in [-1.0, 1.0]:
				_add_pipe(self, tower + Vector3(-2.6, ty, side * 2.6), tower + Vector3(2.6, ty + 4.6, side * 2.6), _iron_mat())
				_add_pipe(self, tower + Vector3(side * 2.6, ty, -2.6), tower + Vector3(side * 2.6, ty + 4.6, 2.6), _iron_mat())
	# Piattaforma di base con serbatoi in rame.
	_add_mesh(self, _box(Vector3(10.0, 4.0, 10.0)), _iron_mat(), Vector3(-28.0, 2.0, 0.0))
	_add_mesh(self, _box(Vector3(10.4, 0.4, 10.4)), _brass_mat(), Vector3(-28.0, 4.1, 0.0))
	for z in [-3.0, 3.0]:
		_add_mesh(self, _sphere(1.5), _copper_mat(), Vector3(-31.0, 5.6, z))
		_add_mesh(self, _torus(1.4, 1.6), _brass_mat(), Vector3(-31.0, 5.6, z))
	# Quattro grandi ali solari radiali blu-indaco su longheroni d'ottone.
	for i in range(4):
		var a := TAU * float(i) / 4.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		_add_mesh(self, _box(Vector3(18.0, 0.5, 0.5)), _brass_mat(), hub + dir * 17.0, Vector3(0.0, -a, 0.0))
		_add_mesh(self, _box(Vector3(14.0, 0.25, 7.0)), _mat(Color(0.12, 0.14, 0.45), 0.15, 0.35), hub + dir * 33.0 + Vector3(0.0, 0.4, 0.0), Vector3(0.0, -a, 0.0))
		_add_mesh(self, _box(Vector3(14.2, 0.3, 0.4)), _brass_mat(), hub + dir * 33.0 + Vector3(0.0, 0.6, 0.0), Vector3(0.0, -a, 0.0))
	# Tre eliche controrotanti sulla torre.
	for i in range(3):
		var py := 9.0 + float(i) * 7.0
		var spin := 2.4 if i % 2 == 0 else -2.4
		_add_mesh(self, _cylinder(0.9, 3.0), _copper_mat(), Vector3(-25.2, py, 0.0), Vector3(0.0, 0.0, PI * 0.5))
		_add_propeller(Vector3(-23.4, py, 0.0), Vector3(0.0, PI * 0.5, 0.0), 3.4, 4, spin)
	# Passerella verso il pad.
	_add_mesh(self, _box(Vector3(8.0, 0.4, 3.0)), _iron_mat(), Vector3(-12.0, -0.2, 0.0))
	_add_mesh(self, _box(Vector3(6.0, 0.4, 3.0)), _iron_mat(), Vector3(-19.0, -0.2, 0.0))


## Catamaran Lac-Saint-Jean: due scafi dirigibili gemelli in tela crema-perla uniti da tre
## ponti-trave, gondola centrale sospesa con oblo' caldi e doppie eliche di poppa.
func _build_colony_catamaran() -> void:
	var canvas := Color(0.92, 0.88, 0.76)
	for z in [-17.0, 17.0]:
		var center := Vector3(-30.0, 26.0, z)
		_add_mesh(self, _sphere(1.0), _mat(canvas, 0.55, 0.1), center, Vector3.ZERO, Vector3(32.0, 11.0, 11.0))
		for i in range(5):
			var x := -0.8 + float(i) * 0.4
			var r := sqrt(maxf(1.0 - x * x, 0.05))
			_add_mesh(self, _torus(0.97, 1.03), _brass_mat(), center + Vector3(x * 32.0, 0.0, 0.0),
				Vector3(0.0, 0.0, PI * 0.5), Vector3(r * 11.2, 1.0, r * 11.2))
		_add_mesh(self, _sphere(0.6), _emissive(Color(1.0, 0.82, 0.45), 2.4), center + Vector3(-31.5, 0.0, 0.0))
	# Tre ponti-trave trasversali in ferro con fasce d'ottone.
	for x in [-44.0, -30.0, -16.0]:
		_add_mesh(self, _box(Vector3(1.6, 1.6, 36.0)), _iron_mat(), Vector3(x, 22.0, 0.0))
		_add_mesh(self, _box(Vector3(1.9, 1.9, 1.2)), _brass_mat(), Vector3(x, 22.0, -8.0))
		_add_mesh(self, _box(Vector3(1.9, 1.9, 1.2)), _brass_mat(), Vector3(x, 22.0, 8.0))
	# Gondola centrale sospesa ai ponti, con oblo' illuminati.
	var gondola := Vector3(-28.0, 3.0, 0.0)
	_add_mesh(self, _box(Vector3(16.0, 5.0, 12.0)), _iron_mat(), gondola)
	_add_mesh(self, _box(Vector3(16.4, 0.5, 12.4)), _brass_mat(), gondola + Vector3(0.0, 2.6, 0.0))
	_add_mesh(self, _box(Vector3(16.4, 0.4, 12.4)), _brass_mat(), gondola + Vector3(0.0, -2.4, 0.0))
	_add_portholes(gondola, Vector2(16.0, 12.0), 6, Color(1.0, 0.72, 0.35))
	for x in [-34.0, -22.0]:
		for z in [-5.0, 5.0]:
			_add_cable(Vector3(x, 5.5, z), Vector3(x * 1.04 + 1.0, 22.0, z))
	# Doppie eliche di poppa, una per scafo.
	for side in [-1.0, 1.0]:
		var nacelle := Vector3(4.0, 26.0, side * 17.0)
		_add_mesh(self, _cylinder(1.3, 4.0), _copper_mat(), nacelle, Vector3(0.0, 0.0, PI * 0.5))
		_add_mesh(self, _torus(1.2, 1.5), _brass_mat(), nacelle, Vector3(0.0, 0.0, PI * 0.5))
		_add_propeller(nacelle + Vector3(2.6, 0.0, 0.0), Vector3(0.0, PI * 0.5, 0.0), 4.2, 4, 2.8 * side)
	# Cisterne in rame sotto la gondola e passerella verso il pad.
	for z in [-2.5, 2.5]:
		_add_mesh(self, _sphere(1.5), _copper_mat(), gondola + Vector3(-4.0, -3.7, z))
		_add_mesh(self, _torus(1.4, 1.6), _brass_mat(), gondola + Vector3(-4.0, -3.7, z))
	_add_mesh(self, _box(Vector3(10.0, 0.4, 3.0)), _iron_mat(), Vector3(-15.0, -0.2, 0.0))


## Observatoire Charlevoix: cupola geodetica vetrata e dorata con due anelli giroscopici rotanti,
## grande telescopio d'ottone su un corpo cilindrico di ferro, cisterne di rame inferiori.
func _build_colony_observatory() -> void:
	var dome := Vector3(-30.0, 24.0, 0.0)
	_add_mesh(self, _sphere(12.0), _glass_mat(), dome)
	# Nervature geodetiche dorate: 6 meridiani e 3 paralleli.
	for i in range(6):
		var a := PI * float(i) / 6.0
		_add_mesh(self, _torus(11.9, 12.2), _brass_mat(), dome, Vector3(PI * 0.5, a, 0.0))
	for dy in [-6.0, 0.0, 6.0]:
		var k := sqrt(maxf(1.0 - (dy / 12.0) * (dy / 12.0), 0.05))
		_add_mesh(self, _torus(11.9 * k, 12.2 * k), _brass_mat(), dome + Vector3(0.0, dy, 0.0))
	# Anelli giroscopici concentrici (ruotano attorno a un asse nel proprio piano).
	var gyro_a := _add_spinner(dome, Vector3.ZERO, 0.7)
	gyro_a.name = "GyroRingOuter"
	_add_mesh(gyro_a, _torus(8.0, 8.5), _brass_mat(), Vector3.ZERO)
	var gyro_b := _add_spinner(dome, Vector3(0.0, PI * 0.5, 0.0), -0.5)
	gyro_b.name = "GyroRingInner"
	_add_mesh(gyro_b, _torus(5.6, 6.0), _copper_mat(), Vector3.ZERO)
	_add_mesh(self, _sphere(2.2), _emissive(Color(0.75, 0.72, 1.0), 1.8), dome)
	# Corpo cilindrico in ferro con fasce d'ottone.
	_add_mesh(self, _cylinder(7.5, 16.0), _iron_mat(), Vector3(-30.0, 9.0, 0.0))
	for y in [2.0, 9.0, 16.0]:
		_add_mesh(self, _torus(7.4, 7.9), _brass_mat(), Vector3(-30.0, y, 0.0))
	for i in range(8):
		var a := TAU * float(i) / 8.0
		_add_mesh(self, _cylinder(0.5, 0.15), _emissive(Color(1.0, 0.85, 0.55), 1.8),
			Vector3(-30.0 + cos(a) * 7.55, 9.0, sin(a) * 7.55), Vector3(PI * 0.5, -a + PI * 0.5, 0.0))
	# Grande telescopio tubolare in ottone, inclinato verso +X.
	var dir := Vector3(cos(0.7), sin(0.7), 0.0)
	var base := Vector3(-24.0, 31.0, 0.0)
	var tube := _add_mesh(self, _cylinder(1.3, 16.0), _brass_mat(), base + dir * 8.0)
	tube.basis = Basis(Vector3.UP.cross(dir).normalized(), Vector3.UP.angle_to(dir))
	var lens := _add_mesh(self, _cylinder(1.0, 0.3), _emissive(Color(0.75, 0.72, 1.0), 2.2), base + dir * 16.1)
	lens.basis = tube.basis
	_add_mesh(self, _torus(1.3, 1.7), _copper_mat(), base + dir * 3.0, Vector3(0.0, 0.0, 0.7 - PI * 0.5))
	# Cisterne in rame sotto il corpo e passerella verso il pad.
	for x in [-36.0, -24.0]:
		for z in [-4.5, 4.5]:
			_add_mesh(self, _sphere(2.2), _copper_mat(), Vector3(x, -1.8, z))
			_add_mesh(self, _torus(2.1, 2.4), _brass_mat(), Vector3(x, -1.8, z))
	_add_mesh(self, _box(Vector3(12.5, 0.4, 3.0)), _iron_mat(), Vector3(-16.25, -0.2, 0.0))


# --- Elementi steampunk riutilizzabili ----------------------------------------------

## Nodo rotante (asse locale Z) registrato in _spinners.
func _add_spinner(pos: Vector3, rot: Vector3, speed: float) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	node.rotation = rot
	add_child(node)
	_spinners.append(node)
	_spinner_speeds.append(speed)
	return node


## Elica a `blades` pale d'ottone con mozzo in rame; ruota attorno all'asse locale Z.
func _add_propeller(pos: Vector3, rot: Vector3, blade_len: float, blades: int, speed: float) -> Node3D:
	var rotor := _add_spinner(pos, rot, speed)
	rotor.name = "Propeller_%d" % _spinners.size()
	_add_mesh(rotor, _sphere(0.6), _copper_mat(), Vector3.ZERO)
	for b in range(blades):
		var ba := TAU * float(b) / float(blades)
		_add_mesh(rotor, _box(Vector3(0.7, blade_len, 0.12)), _brass_mat(),
			Vector3(sin(ba) * blade_len * 0.5, cos(ba) * blade_len * 0.5, 0.0), Vector3(0.0, 0.25, -ba))
	return rotor


## Fila di oblo' illuminati su un lato lungo di un volume (centro, dimensioni XZ).
func _add_portholes(center: Vector3, footprint: Vector2, count: int, color: Color) -> void:
	for i in range(count):
		var x := center.x - footprint.x * 0.4 + footprint.x * 0.8 * float(i) / float(maxi(count - 1, 1))
		for side in [-1.0, 1.0]:
			var p := Vector3(x, center.y + 0.4, center.z + side * (footprint.y * 0.5 + 0.05))
			_add_mesh(self, _cylinder(0.55, 0.12), _emissive(color, 2.0), p, Vector3(PI * 0.5, 0.0, 0.0))
			_add_mesh(self, _torus(0.5, 0.7), _brass_mat(), p, Vector3(PI * 0.5, 0.0, 0.0))


func _add_pipe(parent: Node3D, from: Vector3, to: Vector3, material: Material) -> void:
	var length := from.distance_to(to)
	if length < 0.01:
		return
	var mi := _add_mesh(parent, _cylinder(0.18, length), material, (from + to) * 0.5)
	var dir := (to - from).normalized()
	var axis := Vector3.UP.cross(dir)
	if axis.length_squared() > 0.000001:
		mi.basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))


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
	var key := "m|%s|%.4f|%.4f" % [_color_key(color), roughness, metallic]
	if not _material_cache.has(key):
		_material_cache[key] = _make_mat(color, roughness, metallic)
	return _material_cache[key]


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var key := "e|%s|%.4f" % [_color_key(color), energy]
	if not _material_cache.has(key):
		_material_cache[key] = _make_emissive(color, energy)
	return _material_cache[key]


func _translucent(color: Color) -> StandardMaterial3D:
	var key := "t|%s" % _color_key(color)
	if not _material_cache.has(key):
		var m := _make_mat(color, 0.3)
		# Pre-pass di profondita': resta organico e traslucido ma scrive nel depth buffer,
		# quindi non sparisce dietro i banchi di nuvole trasparenti.
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.rim_enabled = true
		m.rim = 0.6
		_material_cache[key] = m
	return _material_cache[key]


static func _color_key(color: Color) -> String:
	return "%.4f,%.4f,%.4f,%.4f" % [color.r, color.g, color.b, color.a]


func _make_mat(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _make_emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := _make_mat(color, 0.4)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _cylinder(radius: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = 16
	return m


func _torus(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 32
	m.ring_segments = 8
	return m


func _brass_mat() -> StandardMaterial3D:
	return _mat(Color(0.78, 0.58, 0.26), 0.35, 0.85)


func _copper_mat() -> StandardMaterial3D:
	return _mat(Color(0.72, 0.4, 0.22), 0.4, 0.8)


func _iron_mat() -> StandardMaterial3D:
	return _mat(Color(0.24, 0.23, 0.24), 0.6, 0.7)


func _glass_mat() -> StandardMaterial3D:
	if not _material_cache.has("glass"):
		var m := _make_mat(Color(0.7, 0.85, 0.9, 0.35), 0.05, 0.2)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material_cache["glass"] = m
	return _material_cache["glass"]


# --- Static mesh baking ---------------------------------------------------------------

## Fonde le micro-mesh statiche in un'unica mesh per materiale (stesso aspetto, una draw call
## per materiale). Restano intatti: contenitori (PadDetails, DockArea, PadBody, HullBody), il
## bulbo del faro (emissione animata) e i materiali trasparenti (l'ordinamento della trasparenza
## dipende dalle singole istanze). Le mesh degli spinner si fondono dentro il proprio spinner
## (per materiale), cosi' continuano a ruotare.
func _bake_static_meshes() -> void:
	var all_meshes: Array[MeshInstance3D] = []
	_collect_meshes(self, all_meshes)
	baked_part_count = all_meshes.size()
	baked_metallic_part_count = 0
	for mi in all_meshes:
		var bm := mi.material_override as BaseMaterial3D
		if bm != null and bm.metallic >= 0.6:
			baked_metallic_part_count += 1
	var static_meshes: Array[MeshInstance3D] = []
	var spinner_meshes: Dictionary = {}
	for mi in all_meshes:
		if not _is_bakeable(mi):
			continue
		var spinner := _owning_spinner(mi)
		if spinner == null:
			static_meshes.append(mi)
		else:
			if not spinner_meshes.has(spinner):
				spinner_meshes[spinner] = [] as Array[MeshInstance3D]
			(spinner_meshes[spinner] as Array[MeshInstance3D]).append(mi)
	_bake_into(self, static_meshes, "BakedMesh_%d")
	for spinner: Node3D in spinner_meshes.keys():
		var members: Array[MeshInstance3D] = spinner_meshes[spinner]
		_bake_into(spinner, members, "BakedSpin_%d")


func _is_bakeable(mi: MeshInstance3D) -> bool:
	var mat := mi.material_override
	if mat == null or mi.mesh == null or mat == _beacon_material:
		return false
	return not (mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)


## Raggruppa per istanza di materiale e sostituisce ogni gruppo (>= 2 mesh) con una sola
## MeshInstance3D figlia di `host`. Le trasformazioni sono relative a `host`.
func _bake_into(host: Node3D, meshes: Array[MeshInstance3D], name_pattern: String) -> void:
	var groups: Dictionary = {}
	for mi in meshes:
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
			var xf := _relative_transform(mi, host)
			for surf in range(mi.mesh.get_surface_count()):
				st.append_from(mi.mesh, surf, xf)
		var baked := MeshInstance3D.new()
		baked.name = name_pattern % index
		baked.mesh = st.commit()
		baked.material_override = mat
		host.add_child(baked)
		index += 1
		for mi in members:
			mi.get_parent().remove_child(mi)
			mi.free()


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			out.append(child)
		_collect_meshes(child, out)


## Spinner che contiene la mesh (null se statica).
func _owning_spinner(mi: Node) -> Node3D:
	var p := mi.get_parent()
	while p != null and p != self:
		if p in _spinners:
			return p as Node3D
		p = p.get_parent()
	return null


## Trasformazione della mesh rispetto a `host`, valida anche fuori dallo SceneTree.
func _relative_transform(mi: Node3D, host: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var p: Node = mi
	while p != null and p != host:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf
