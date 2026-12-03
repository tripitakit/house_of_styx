class_name PlayerController
extends CharacterBody3D
## Pilota *coureur des vents* in terza persona: tuta pressurizzata, wing-kit motorizzato
## e pallone di sicurezza. Integra AtmosphereModel + FlightPhysics + SuitSystems.

const AtmosphereModelScript := preload("res://src/atmosphere_model.gd")
const FlightPhysicsScript := preload("res://src/flight_physics.gd")
const SuitSystemsScript := preload("res://src/suit_systems.gd")

enum FlightState { DOCKED, FLYING, DEAD }

signal telemetry_updated(data: Dictionary)
signal state_changed(new_state: int)
signal hud_message(text: String, color: Color)
signal docked(station: Node3D)
signal launched(station: Node3D)
signal died(cause: String, respawn_station_name: String)
signal respawned(station: Node3D)

const SAFETY_FLOOR_ALT_KM: float = 39.5
const DOCK_MAX_SPEED: float = 18.0
const LAUNCH_SPEED: float = 24.0
const LAUNCH_LIFT: float = 6.0
const AUTO_DOCK_COOLDOWN: float = 2.0

@export var pitch_rate: float = 1.4
@export var roll_rate: float = 2.2
@export var yaw_from_bank: float = 1.1
@export var auto_level_rate: float = 0.7

var atmosphere: AtmosphereModelScript
var physics: FlightPhysicsScript = FlightPhysicsScript.new()
var suit: SuitSystemsScript = SuitSystemsScript.new()

var state: int = FlightState.FLYING
var balloon_active: bool = false
var thrust_ratio: float = 0.0
var current_station: Node3D = null
var last_station: Node3D = null
var pad_zone_station: Node3D = null
var death_cause: String = ""
var last_atmo: Dictionary = {}
var last_flight: Dictionary = {}

var _dock_cooldown: float = 0.0
var _pitch_input: float = 0.0
var _roll_input: float = 0.0
var _anim_time: float = 0.0

# Nodi visivi procedurali.
var _visual_root: Node3D
var _wing_left: Node3D
var _wing_right: Node3D
var _engine_material: StandardMaterial3D
var _engine_light: OmniLight3D
var _balloon_root: Node3D
var _balloon_scale: float = 0.0
var _visor_material: StandardMaterial3D


func _ready() -> void:
	_build_collision()
	_build_visuals()


func setup(model: AtmosphereModelScript) -> void:
	atmosphere = model


func get_altitude_km() -> float:
	if atmosphere == null:
		return AtmosphereModelScript.ALTITUDE_MIN_KM + global_position.y / AtmosphereModelScript.WORLD_Y_PER_KM
	return atmosphere.world_y_to_altitude_km(global_position.y)


# --- Ciclo principale -----------------------------------------------------------

func _physics_process(delta: float) -> void:
	if atmosphere == null:
		return
	_anim_time += delta
	_dock_cooldown = maxf(_dock_cooldown - delta, 0.0)
	var alt := get_altitude_km()
	last_atmo = atmosphere.sample(alt)

	match state:
		FlightState.DOCKED:
			_process_docked(delta)
		FlightState.FLYING:
			_process_flying(delta, alt)
		FlightState.DEAD:
			_process_dead(delta)

	_update_visuals(delta)
	_emit_telemetry()


func _process_flying(delta: float, alt: float) -> void:
	_pitch_input = Input.get_axis("pitch_down", "pitch_up")
	_roll_input = Input.get_axis("roll_left", "roll_right")

	# Assetto: beccheggio e rollio locali, virata indotta dall'inclinazione.
	rotate_object_local(Vector3.RIGHT, _pitch_input * pitch_rate * delta)
	rotate_object_local(Vector3.FORWARD, _roll_input * roll_rate * delta)
	var right := global_transform.basis.x
	rotate(Vector3.UP, right.y * yaw_from_bank * delta)
	if absf(_roll_input) < 0.1:
		rotate_object_local(Vector3.FORWARD, right.y * auto_level_rate * delta)
	transform.basis = transform.basis.orthonormalized()

	thrust_ratio = Input.get_action_strength("thrust") if suit.can_use_thrust() else 0.0

	if Input.is_action_just_pressed("toggle_balloon"):
		_toggle_balloon()

	last_flight = physics.compute_step(velocity, global_transform.basis, last_atmo, thrust_ratio, balloon_active, delta)
	velocity = last_flight["velocity"]
	move_and_slide()

	suit.step(delta, last_atmo, thrust_ratio, balloon_active, false)
	if balloon_active and suit.balloon_gas <= 0.0:
		balloon_active = false
		hud_message.emit("PALLONE ESAURITO: gas terminato", Color(1.0, 0.6, 0.3))

	# Pavimento di sicurezza: sotto 39.5 km la tuta cede istantaneamente.
	var floor_y := atmosphere.altitude_km_to_world_y(SAFETY_FLOOR_ALT_KM)
	if global_position.y < floor_y or alt < SAFETY_FLOOR_ALT_KM:
		global_position.y = floor_y
		suit.kill(SuitSystemsScript.Status.OVERHEAT)

	if suit.status != SuitSystemsScript.Status.ALIVE:
		_die(suit.status)
		return

	# Attracco: automatico se lento dentro la zona pad, oppure su comando.
	if pad_zone_station != null:
		var wants_dock := Input.is_action_just_pressed("dock_or_launch")
		if wants_dock or (_dock_cooldown <= 0.0 and velocity.length() < DOCK_MAX_SPEED):
			dock_at(pad_zone_station)


func _process_docked(delta: float) -> void:
	thrust_ratio = 0.0
	if current_station != null:
		global_position = current_station.get_dock_position()
	velocity = Vector3.ZERO
	suit.step(delta, last_atmo, 0.0, false, true)
	suit.refuel(delta)
	last_flight = {
		"velocity": Vector3.ZERO, "lift_force": 0.0, "thrust_force": 0.0, "buoyancy_force": 0.0,
		"is_stalled_rarefaction": false, "airspeed": 0.0, "turbulence": 0.0,
	}
	if Input.is_action_just_pressed("dock_or_launch"):
		launch()


func _process_dead(delta: float) -> void:
	thrust_ratio = 0.0
	velocity = velocity.lerp(Vector3.ZERO, clampf(delta * 1.5, 0.0, 1.0))
	if Input.is_action_just_pressed("restart"):
		respawn()


# --- Azioni ---------------------------------------------------------------------

func _toggle_balloon() -> void:
	if balloon_active:
		balloon_active = false
		hud_message.emit("Pallone di sicurezza ritirato", Color(0.9, 0.9, 0.9))
	elif suit.can_deploy_balloon():
		balloon_active = true
		hud_message.emit("PALLONE DI SICUREZZA DISPIEGATO", Color(0.6, 0.9, 1.0))
	else:
		hud_message.emit("PALLONE RIFIUTATO: gas insufficiente (%.0f%%)" % suit.balloon_gas, Color(1.0, 0.35, 0.3))


func dock_at(station: Node3D) -> void:
	if station == null or state == FlightState.DEAD:
		return
	current_station = station
	last_station = station
	state = FlightState.DOCKED
	balloon_active = false
	velocity = Vector3.ZERO
	# Atterra livellato mantenendo la sola direzione orizzontale del muso.
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.FORWARD
	global_position = station.get_dock_position()
	look_at(global_position + fwd.normalized(), Vector3.UP)
	state_changed.emit(state)
	docked.emit(station)
	hud_message.emit("ATTRACCATO a %s: rifornimento in corso" % _station_name(station), Color(0.5, 1.0, 0.6))


func launch() -> void:
	if state != FlightState.DOCKED:
		return
	var station := current_station
	state = FlightState.FLYING
	current_station = null
	_dock_cooldown = AUTO_DOCK_COOLDOWN
	var fwd := -global_transform.basis.z
	velocity = fwd * LAUNCH_SPEED + Vector3.UP * LAUNCH_LIFT
	global_position += Vector3.UP * 1.5
	state_changed.emit(state)
	launched.emit(station)
	hud_message.emit("Sganciato: in volo", Color(0.9, 0.9, 0.9))


func respawn() -> void:
	suit.reset()
	balloon_active = false
	death_cause = ""
	state = FlightState.FLYING
	velocity = Vector3.ZERO
	var station := last_station
	if station != null:
		dock_at(station)
	respawned.emit(station)


func _die(status_value: int) -> void:
	state = FlightState.DEAD
	balloon_active = false
	thrust_ratio = 0.0
	death_cause = SuitSystemsScript.status_name(status_value)
	state_changed.emit(state)
	died.emit(death_cause, _station_name(last_station))


## Chiamati dai segnali di HabitatStation.
func on_pad_entered(station: Node3D, body: Node3D) -> void:
	if body != self:
		return
	pad_zone_station = station
	if state == FlightState.FLYING and _dock_cooldown <= 0.0 and velocity.length() < DOCK_MAX_SPEED:
		dock_at(station)


func on_pad_exited(station: Node3D, body: Node3D) -> void:
	if body != self:
		return
	if pad_zone_station == station:
		pad_zone_station = null


# --- Telemetria -----------------------------------------------------------------

func _emit_telemetry() -> void:
	var fwd := -global_transform.basis.z
	var heading := fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)
	var data := {
		"alt_km": get_altitude_km(),
		"atmo": last_atmo,
		"velocity": velocity,
		"airspeed": float(last_flight.get("airspeed", velocity.length())),
		"ground_speed": velocity.length(),
		"vertical_speed": velocity.y,
		"heading_deg": heading,
		"position": global_position,
		"state": state,
		"thrust": thrust_ratio,
		"balloon_active": balloon_active,
		"stalled": bool(last_flight.get("is_stalled_rarefaction", false)),
		"lift_force": float(last_flight.get("lift_force", 0.0)),
		"thrust_force": float(last_flight.get("thrust_force", 0.0)),
		"buoyancy_force": float(last_flight.get("buoyancy_force", 0.0)),
		"turbulence": float(last_flight.get("turbulence", 0.0)),
		"energy": suit.energy,
		"oxygen": suit.oxygen,
		"balloon_gas": suit.balloon_gas,
		"suit_heat": suit.suit_heat,
		"acid_wear": suit.acid_wear,
		"overheat_warning": suit.is_overheating_warning(),
		"status": suit.status,
		"death_cause": death_cause,
		"station_name": _station_name(current_station),
		"pad_zone_name": _station_name(pad_zone_station),
	}
	telemetry_updated.emit(data)


func _station_name(station: Node3D) -> String:
	if station == null:
		return ""
	var n: Variant = station.get("display_name")
	return str(n) if n != null else str(station.name)


# --- Costruzione procedurale ----------------------------------------------------

func _build_collision() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.2
	shape.shape = sphere
	add_child(shape)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "Visual"
	add_child(_visual_root)

	var suit_mat := _mat(Color(0.82, 0.78, 0.7), 0.6)
	var dark_mat := _mat(Color(0.22, 0.22, 0.25), 0.5, 0.4)

	# Corpo del pilota in posizione prona (asse lungo -Z).
	var torso := CapsuleMesh.new()
	torso.radius = 0.42
	torso.height = 1.9
	_add_mesh(_visual_root, torso, suit_mat, Vector3(0.0, 0.0, 0.15), Vector3(PI * 0.5, 0.0, 0.0))
	var helmet := SphereMesh.new()
	helmet.radius = 0.36
	helmet.height = 0.72
	_add_mesh(_visual_root, helmet, suit_mat, Vector3(0.0, 0.1, -1.05))
	_visor_material = _mat(Color(0.1, 0.15, 0.2), 0.1, 0.8)
	_visor_material.emission_enabled = true
	_visor_material.emission = Color(1.0, 0.65, 0.25)
	_visor_material.emission_energy_multiplier = 0.4
	var visor := SphereMesh.new()
	visor.radius = 0.25
	visor.height = 0.3
	_add_mesh(_visual_root, visor, _visor_material, Vector3(0.0, 0.08, -1.32))
	# Gambe.
	for side in [-1.0, 1.0]:
		var leg := CapsuleMesh.new()
		leg.radius = 0.16
		leg.height = 1.1
		_add_mesh(_visual_root, leg, suit_mat, Vector3(side * 0.2, -0.05, 1.45), Vector3(PI * 0.5, 0.0, 0.0))

	# Ali articolate (spalla come pivot).
	_wing_left = _build_wing(-1.0)
	_wing_right = _build_wing(1.0)

	# Motore intubato sulla schiena.
	var duct := CylinderMesh.new()
	duct.top_radius = 0.34
	duct.bottom_radius = 0.28
	duct.height = 0.9
	_add_mesh(_visual_root, duct, dark_mat, Vector3(0.0, 0.48, 0.45), Vector3(PI * 0.5, 0.0, 0.0))
	_engine_material = _mat(Color(1.0, 0.5, 0.15), 0.3)
	_engine_material.emission_enabled = true
	_engine_material.emission = Color(1.0, 0.55, 0.2)
	_engine_material.emission_energy_multiplier = 0.2
	var nozzle := CylinderMesh.new()
	nozzle.top_radius = 0.24
	nozzle.bottom_radius = 0.24
	nozzle.height = 0.05
	_add_mesh(_visual_root, nozzle, _engine_material, Vector3(0.0, 0.48, 0.92), Vector3(PI * 0.5, 0.0, 0.0))
	_engine_light = OmniLight3D.new()
	_engine_light.light_color = Color(1.0, 0.55, 0.2)
	_engine_light.omni_range = 6.0
	_engine_light.light_energy = 0.0
	_engine_light.position = Vector3(0.0, 0.48, 1.4)
	_visual_root.add_child(_engine_light)

	# Pallone di sicurezza (scalato da 0 a 1 quando attivo).
	_balloon_root = Node3D.new()
	_balloon_root.name = "Balloon"
	_balloon_root.position = Vector3(0.0, 0.6, 0.2)
	_balloon_root.scale = Vector3.ONE * 0.001
	_balloon_root.visible = false
	_visual_root.add_child(_balloon_root)
	var envelope := SphereMesh.new()
	envelope.radius = 2.4
	envelope.height = 3.4
	var balloon_mat := _mat(Color(1.0, 0.45, 0.12), 0.45)
	balloon_mat.rim_enabled = true
	balloon_mat.rim = 0.5
	_add_mesh(_balloon_root, envelope, balloon_mat, Vector3(0.0, 4.6, 0.0))
	for i in range(4):
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var tether := CylinderMesh.new()
		tether.top_radius = 0.025
		tether.bottom_radius = 0.025
		tether.height = 3.3
		tether.radial_segments = 4
		_add_mesh(_balloon_root, tether, dark_mat, Vector3(cos(a) * 0.5, 1.6, sin(a) * 0.5),
			Vector3(sin(a) * 0.28, 0.0, -cos(a) * 0.28))


func _build_wing(side: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(side * 0.35, 0.18, -0.35)
	_visual_root.add_child(pivot)
	var wing_mat := _mat(Color(0.18, 0.2, 0.24), 0.4, 0.3)
	var edge_mat := _mat(Color(0.85, 0.3, 0.12), 0.5)
	# Pannello principale (rastremato tramite due box).
	_add_mesh(pivot, _box(Vector3(2.6, 0.06, 1.3)), wing_mat, Vector3(side * 1.3, 0.0, 0.35))
	_add_mesh(pivot, _box(Vector3(1.4, 0.05, 0.8)), wing_mat, Vector3(side * 3.2, 0.0, 0.55))
	# Bordo d'attacco e winglet.
	_add_mesh(pivot, _box(Vector3(3.9, 0.09, 0.12)), edge_mat, Vector3(side * 1.95, 0.02, -0.28))
	_add_mesh(pivot, _box(Vector3(0.06, 0.5, 0.7)), edge_mat, Vector3(side * 3.9, 0.22, 0.6))
	return pivot


func _update_visuals(delta: float) -> void:
	if _visual_root == null:
		return
	var flying := state == FlightState.FLYING
	# Ali: diedro con il beccheggio, svergolamento differenziale con il rollio,
	# freccia aumentata ad alta velocita'.
	var speed_k := clampf(velocity.length() / FlightPhysicsScript.MAX_SPEED, 0.0, 1.0)
	var sweep := lerpf(0.05, 0.38, speed_k) if flying else 0.6
	var dihedral := (0.08 + _pitch_input * 0.12) if flying else 0.25
	var flap := sin(_anim_time * 7.0) * 0.015 * float(last_flight.get("turbulence", 0.0))
	_wing_left.rotation = _wing_left.rotation.lerp(Vector3(-_roll_input * 0.18, -sweep, dihedral + flap), clampf(delta * 6.0, 0.0, 1.0))
	_wing_right.rotation = _wing_right.rotation.lerp(Vector3(_roll_input * 0.18, sweep, -dihedral - flap), clampf(delta * 6.0, 0.0, 1.0))

	_engine_material.emission_energy_multiplier = 0.2 + thrust_ratio * 4.0
	_engine_light.light_energy = thrust_ratio * 2.5

	var target := 1.0 if balloon_active else 0.0
	_balloon_scale = move_toward(_balloon_scale, target, delta * 1.6)
	_balloon_root.visible = _balloon_scale > 0.01
	_balloon_root.scale = Vector3.ONE * maxf(_balloon_scale, 0.001)

	var heat_k := clampf(suit.suit_heat / 100.0, 0.0, 1.0)
	_visor_material.emission = Color(1.0, 0.65, 0.25).lerp(Color(1.0, 0.1, 0.05), heat_k)
	_visor_material.emission_energy_multiplier = 0.4 + heat_k * 2.5


func _add_mesh(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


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
