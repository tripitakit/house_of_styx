class_name FlightEffects
extends Node3D
## Effetti di volo procedurali del pilota: scie traslucide dalle punte delle ali (nastri
## ImmediateMesh in spazio mondo), scia calda del motore flatpack e vapore di
## decontaminazione quando la stazione d'attracco ripara l'usura da acido.

const TRAIL_MAX_POINTS: int = 28
const TRAIL_MIN_DIST_M: float = 0.45
const TRAIL_HALF_WIDTH_M: float = 0.14
const TRAIL_SPEED_MIN_MS: float = 24.0
const TRAIL_SPEED_FULL_MS: float = 52.0
const TRAIL_MIN_INTENSITY: float = 0.02
const TRAIL_TURN_WEIGHT: float = 0.45
const PLUME_THRUST_MIN: float = 0.05
const STATE_FLYING: int = 1

var wing_trail_left: MeshInstance3D
var wing_trail_right: MeshInstance3D
var engine_plume: CPUParticles3D
var decon_steam: CPUParticles3D

var trail_points_left: Array[Vector3] = []
var trail_points_right: Array[Vector3] = []
var last_trail_intensity: float = 0.0
## Stato voluto degli emettitori: CPUParticles3D.emitting si imposta solo dentro l'albero.
var plume_active: bool = false
var decon_active: bool = false

var _left_tip: Node3D
var _right_tip: Node3D
var _engine: Node3D
var _trail_material: StandardMaterial3D


func _init() -> void:
	name = "FlightEffects"
	_build()


func configure(left_tip: Node3D, right_tip: Node3D, engine_node: Node3D) -> void:
	_left_tip = left_tip
	_right_tip = right_tip
	_engine = engine_node


## Intensita' delle scie [0, 1]: velocita' oltre 24 m/s, virata, densita' dell'aria.
static func compute_trail_intensity(airspeed: float, roll_abs: float, density_factor: float, flying: bool) -> float:
	if not flying:
		return 0.0
	for v in [airspeed, roll_abs, density_factor]:
		if is_nan(v) or is_inf(v):
			return 0.0
	var speed_k := clampf((airspeed - TRAIL_SPEED_MIN_MS) / (TRAIL_SPEED_FULL_MS - TRAIL_SPEED_MIN_MS), 0.0, 1.0)
	var turn_k := clampf(roll_abs, 0.0, 1.0) * TRAIL_TURN_WEIGHT
	return clampf((speed_k + turn_k) * clampf(density_factor, 0.15, 1.4), 0.0, 1.0)


func update_effects(delta: float, data: Dictionary) -> void:
	var flying := int(_num(data.get("state", 0))) == STATE_FLYING
	var roll_abs := maxf(absf(_num(data.get("roll_input", 0.0))), absf(_num(data.get("roll_deg", 0.0))) / 60.0)
	last_trail_intensity = compute_trail_intensity(_num(data.get("airspeed", 0.0)), roll_abs,
		_num(data.get("density_factor", 1.0)), flying)
	# Ali spezzate: niente scie dalle punte (le ali non ci sono piu').
	var wings_broken := bool(data.get("wings_broken", false))
	if wings_broken:
		last_trail_intensity = 0.0
	if not flying or wings_broken:
		clear_trails()
	else:
		_advance_trail(trail_points_left, _left_tip)
		_advance_trail(trail_points_right, _right_tip)
		_rebuild_trail(wing_trail_left, trail_points_left)
		_rebuild_trail(wing_trail_right, trail_points_right)

	# Scia del motore: solo in volo con spinta.
	var thrust := clampf(_num(data.get("thrust", 0.0)), 0.0, 1.0)
	plume_active = flying and thrust > PLUME_THRUST_MIN
	if is_inside_tree():
		engine_plume.emitting = plume_active
		if _engine != null and is_instance_valid(_engine) and _engine.is_inside_tree():
			engine_plume.global_transform = _engine.global_transform
	engine_plume.initial_velocity_min = 2.0 + 6.0 * thrust
	engine_plume.initial_velocity_max = 4.0 + 10.0 * thrust

	# Vapore di decontaminazione: attraccato su una stazione che ripara l'acido.
	decon_active = bool(data.get("decon_active", false))
	if is_inside_tree():
		decon_steam.emitting = decon_active


func clear_trails() -> void:
	trail_points_left.clear()
	trail_points_right.clear()
	(wing_trail_left.mesh as ImmediateMesh).clear_surfaces()
	(wing_trail_right.mesh as ImmediateMesh).clear_surfaces()


func _advance_trail(points: Array[Vector3], tip: Node3D) -> void:
	if last_trail_intensity <= TRAIL_MIN_INTENSITY or tip == null or not is_instance_valid(tip) or not tip.is_inside_tree():
		# Scia che si esaurisce: consuma i punti piu' vecchi.
		if not points.is_empty():
			points.remove_at(0)
		return
	var p := tip.global_position
	if not p.is_finite():
		return
	if points.is_empty() or points[points.size() - 1].distance_to(p) >= TRAIL_MIN_DIST_M:
		points.append(p)
	while points.size() > TRAIL_MAX_POINTS:
		points.remove_at(0)


## Nastro TRIANGLE_STRIP: coda trasparente (alpha 0), punta opaca.
func _rebuild_trail(trail: MeshInstance3D, points: Array[Vector3]) -> void:
	var mesh := trail.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if points.size() < 2:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _trail_material)
	var n := points.size()
	for i in range(n):
		var dir := points[mini(i + 1, n - 1)] - points[maxi(i - 1, 0)]
		var side := dir.cross(Vector3.UP)
		side = Vector3.RIGHT if side.length_squared() < 0.000001 else side.normalized()
		var t := float(i) / float(n - 1)
		var col := Color(1.0, 0.95, 0.85, 0.55 * last_trail_intensity * t)
		var w := TRAIL_HALF_WIDTH_M * (0.3 + 0.7 * t)
		mesh.surface_set_color(col)
		mesh.surface_add_vertex(points[i] - side * w)
		mesh.surface_set_color(col)
		mesh.surface_add_vertex(points[i] + side * w)
	mesh.surface_end()


func _build() -> void:
	_trail_material = StandardMaterial3D.new()
	_trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_material.vertex_color_use_as_albedo = true
	_trail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	wing_trail_left = _make_trail("WingTrailLeft")
	wing_trail_right = _make_trail("WingTrailRight")

	engine_plume = CPUParticles3D.new()
	engine_plume.name = "EnginePlume"
	engine_plume.emitting = false
	engine_plume.amount = 48
	engine_plume.lifetime = 0.9
	engine_plume.local_coords = false
	engine_plume.direction = Vector3(0.0, 0.0, 1.0)   # dietro il motore (+Z locale)
	engine_plume.spread = 12.0
	engine_plume.gravity = Vector3(0.0, 0.6, 0.0)
	engine_plume.scale_amount_min = 0.25
	engine_plume.scale_amount_max = 0.6
	engine_plume.mesh = _particle_mesh(0.3)
	engine_plume.material_override = _particle_material(Color(1.0, 0.85, 0.65, 0.35))
	engine_plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(engine_plume)

	decon_steam = CPUParticles3D.new()
	decon_steam.name = "DeconSteam"
	decon_steam.emitting = false
	decon_steam.amount = 40
	decon_steam.lifetime = 1.6
	decon_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	decon_steam.emission_sphere_radius = 1.1
	decon_steam.direction = Vector3.UP
	decon_steam.spread = 35.0
	decon_steam.initial_velocity_min = 0.4
	decon_steam.initial_velocity_max = 1.2
	decon_steam.gravity = Vector3(0.0, 0.5, 0.0)
	decon_steam.scale_amount_min = 0.5
	decon_steam.scale_amount_max = 1.1
	decon_steam.mesh = _particle_mesh(0.35)
	decon_steam.material_override = _particle_material(Color(0.9, 0.97, 1.0, 0.3))
	decon_steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(decon_steam)


func _make_trail(node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.top_level = true
	mi.mesh = ImmediateMesh.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _particle_mesh(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 8
	s.rings = 4
	return s


func _particle_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	return m


static func _num(v: Variant) -> float:
	if not (v is float or v is int):
		return 0.0
	var f := float(v)
	return 0.0 if (is_nan(f) or is_inf(f)) else f
