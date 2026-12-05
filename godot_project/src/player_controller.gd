class_name PlayerController
extends CharacterBody3D
## Pilota *coureur des vents* in terza persona: tuta pressurizzata, wing-kit motorizzato
## e pallone di sicurezza. Integra AtmosphereModel + FlightPhysics + SuitSystems.

const AtmosphereModelScript := preload("res://src/atmosphere_model.gd")
const FlightPhysicsScript := preload("res://src/flight_physics.gd")
const SuitSystemsScript := preload("res://src/suit_systems.gd")
const WeatherSystemScript := preload("res://src/weather_system.gd")
const PilotAnimatorScript := preload("res://src/pilot_animator.gd")
const FlightEffectsScript := preload("res://src/flight_effects.gd")

enum FlightState { DOCKED, FLYING, DEAD }

signal telemetry_updated(data: Dictionary)
signal state_changed(new_state: int)
signal hud_message(text: String, color: Color)
signal docked(station: Node3D)
signal launched(station: Node3D)
signal died(cause: String, respawn_station_name: String)
signal respawned(station: Node3D)
signal lightning_struck(intensity: float, distance_m: float)
signal collided(impact_speed: float, severity: float, obstacle_name: String)

const SAFETY_FLOOR_ALT_KM: float = 39.5
const DOCK_MAX_SPEED: float = 18.0
const LAUNCH_SPEED: float = 22.0
const LAUNCH_LIFT: float = 3.5
## Stallo aerodinamico: il muso cala da solo (rad/s) finche' punta sopra questa soglia.
const STALL_RECOVERY_PITCH_RATE: float = 0.55
const STALL_RECOVERY_NOSE_Y: float = -0.15
const AUTO_DOCK_COOLDOWN: float = 2.0
## Urti contro scafi e organismi: rimbalzo lungo la normale, danno sopra 6 m/s effettivi.
const IMPACT_COOLDOWN_S: float = 0.45
const LAUNCH_IMPACT_COOLDOWN_S: float = 0.25
## Contatto lieve (2.5..6 m/s): rimbalzo, colpetto audio, scossa e flash, nessun danno alla tuta.
const CONTACT_FEEDBACK_SPEED_MS: float = 2.5
const CONTACT_FEEDBACK_SEVERITY: float = 0.18
const CONTACT_COOLDOWN_RATIO: float = 0.75
## Collider alare: capsula orizzontale lungo X (apertura), attiva solo in volo.
const WING_COLLIDER_RADIUS: float = 0.42
const WING_COLLIDER_HEIGHT: float = 5.4
const WING_COLLIDER_POS: Vector3 = Vector3(0.0, 0.25, 0.15)
const RESTITUTION_RIGID: float = 0.35
const RESTITUTION_BIO: float = 0.52
const TANGENT_RETENTION: float = 0.72
const IMPACT_MIN_PUSH_MS: float = 3.5
const IMPACT_BIO_MULT: float = 0.65
## Ventaglio delle penne remiganti: angolo (rad) della penna f-esima rispetto all'apertura alare.
const PRIMARY_FAN_BASE: float = 0.35
const PRIMARY_FAN_STEP: float = 0.16
const PRIMARY_COUNT: int = 5
const KIND_HABITAT: String = "habitat"
const KIND_WILD_FLOATER: String = "wild_floater"
const KIND_TRAWLER: String = "trawler"

@export var pitch_rate: float = 1.15
@export var roll_rate: float = 2.2
@export var yaw_from_bank: float = 1.1
@export var auto_level_rate: float = 0.7

var atmosphere: AtmosphereModelScript
var physics: FlightPhysicsScript = FlightPhysicsScript.new()
var suit: SuitSystemsScript = SuitSystemsScript.new()
var weather: WeatherSystemScript = null

var state: int = FlightState.FLYING
var balloon_active: bool = false
var thrust_ratio: float = 0.0
## Potenza motore persistente scelta con 1..9 / 0 (100%) e spenta con '\'. Shift da' un impulso al 100%.
var throttle_preset: float = 0.0
## Vista in prima persona attiva (casco nascosto per non occludere la camera).
var is_first_person_active: bool = false
var current_station: Node3D = null
var last_station: Node3D = null
var pad_zone_station: Node3D = null
var death_cause: String = ""
var last_atmo: Dictionary = {}
var last_flight: Dictionary = {}
var last_weather: Dictionary = {}
var last_lightning: Dictionary = {}
## Pose procedurali del pilota (in piedi, salto, volo, atterraggio).
var animator: PilotAnimatorScript = PilotAnimatorScript.new()
var last_pose: Dictionary = {}
## Scie alari, scia motore e vapore di decontaminazione.
var flight_effects: FlightEffectsScript
## Ultima telemetria emessa (usata anche dagli effetti di volo).
var last_telemetry: Dictionary = {}

var _dock_cooldown: float = 0.0
var _impact_cooldown: float = 0.0
var _wing_collider: CollisionShape3D
var _pitch_input: float = 0.0
var _roll_input: float = 0.0
var _anim_time: float = 0.0

# Nodi visivi procedurali.
var _visual_root: Node3D
var _body_pivot: Node3D
var _helmet_root: Node3D
var _arm_pivots: Array = []
var _leg_pivots: Array = []
var _knee_pivots: Array = []
var _ankle_pivots: Array = []
var _wing_left: Node3D
var _wing_right: Node3D
var _engine_material: StandardMaterial3D
var _engine_light: OmniLight3D
var _balloon_root: Node3D
var _balloon_scale: float = 0.0
## Ultima rotta orizzontale valida: serve quando il pilota punta il muso in verticale.
var _balloon_flat_heading: Vector3 = Vector3.FORWARD
var _visor_material: StandardMaterial3D
## Rotazione di radice delle ali: solo rollio differenziale e diedro (la freccia sta nelle giunzioni).
var _wing_flight_left: Vector3 = Vector3.ZERO
var _wing_flight_right: Vector3 = Vector3.ZERO
## Ritrazione delle ali col pallone aperto [0, 1] e chiusura dovuta al beccheggio [0, 1].
var _balloon_retract: float = 0.0
var _pitch_wing_closure: float = 0.0
## Velocita' normalizzata (freccia extra) e fase dell'onda elastica sulle giunzioni.
var _wing_speed_k: float = 0.0
var _wing_flex_phase: float = 0.0


func _ready() -> void:
	_build_collision()
	_build_visuals()
	_build_flight_effects()


func _build_flight_effects() -> void:
	flight_effects = FlightEffectsScript.new()
	add_child(flight_effects)
	flight_effects.configure(
		_wing_left.get_node_or_null("Primaries/WingTipLeft") as Node3D if _wing_left else null,
		_wing_right.get_node_or_null("Primaries/WingTipRight") as Node3D if _wing_right else null,
		_body_pivot.get_node_or_null("FlatpackEngine/PlumeOrigin") as Node3D if _body_pivot else null)


func setup(model: AtmosphereModelScript, weather_system: WeatherSystemScript = null) -> void:
	atmosphere = model
	weather = weather_system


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
	_impact_cooldown = maxf(_impact_cooldown - delta, 0.0)
	var alt := get_altitude_km()
	last_atmo = atmosphere.sample(alt)
	_update_weather(delta, alt)

	if state != FlightState.DEAD:
		last_pose = animator.step(delta)

	match state:
		FlightState.DOCKED:
			_process_docked(delta)
		FlightState.FLYING:
			_process_flying(delta, alt)
		FlightState.DEAD:
			_process_dead(delta)

	_update_visuals(delta)
	_emit_telemetry()
	if flight_effects != null:
		flight_effects.update_effects(delta, last_telemetry)


func _process_flying(delta: float, alt: float) -> void:
	# Con le ali spezzate restano solo il corpo e i tronchi: comandi al 35%.
	var ctrl_scale := BROKEN_WING_CONTROL_SCALE if suit.is_wings_broken() else 1.0
	_pitch_input = Input.get_axis("pitch_down", "pitch_up") * ctrl_scale
	_roll_input = Input.get_axis("roll_left", "roll_right") * ctrl_scale

	# Assetto: beccheggio e rollio locali, virata indotta dall'inclinazione.
	rotate_object_local(Vector3.RIGHT, _pitch_input * pitch_rate * delta)
	rotate_object_local(Vector3.FORWARD, _roll_input * roll_rate * delta)
	# Stallo aerodinamico: coppia di recupero che abbassa il muso per riprendere velocita'.
	if bool(last_flight.get("is_stalled_aoa", false)) and not balloon_active:
		if (-global_transform.basis.z).y > STALL_RECOVERY_NOSE_Y:
			rotate_object_local(Vector3.RIGHT, -STALL_RECOVERY_PITCH_RATE * delta)
	var right := global_transform.basis.x
	rotate(Vector3.UP, right.y * yaw_from_bank * delta)
	if absf(_roll_input) < 0.1:
		rotate_object_local(Vector3.FORWARD, right.y * auto_level_rate * ctrl_scale * delta)
	transform.basis = transform.basis.orthonormalized()

	thrust_ratio = effective_thrust_ratio(throttle_preset, Input.get_action_strength("thrust"), suit.can_use_thrust())

	if Input.is_action_just_pressed("toggle_balloon"):
		_toggle_balloon()

	var extra_wind: Vector3 = last_weather.get("wind_delta", Vector3.ZERO)
	last_flight = physics.compute_step(velocity, global_transform.basis, last_atmo, thrust_ratio, balloon_active, delta, extra_wind, suit.wing_health_ratio())
	velocity = last_flight["velocity"]
	var pre_slide_vel := velocity
	move_and_slide()

	# Attracco prima degli urti: un atterraggio morbido nella zona pad non fa danni.
	if pad_zone_station != null:
		var wants_dock := Input.is_action_just_pressed("dock_or_launch")
		if wants_dock or (_dock_cooldown <= 0.0 and relative_approach_speed(pre_slide_vel, pad_zone_station) < DOCK_MAX_SPEED):
			dock_at(pad_zone_station)
			return
	_resolve_collisions(pre_slide_vel)

	# Pallone a circuito chiuso: nessun ritiro automatico (il gas non si consuma).
	suit.step(delta, last_atmo, thrust_ratio, balloon_active, false)

	# Pavimento di sicurezza: sotto 39.5 km la tuta cede istantaneamente.
	var floor_y := atmosphere.altitude_km_to_world_y(SAFETY_FLOOR_ALT_KM)
	if global_position.y < floor_y or alt < SAFETY_FLOOR_ALT_KM:
		global_position.y = floor_y
		suit.kill(SuitSystemsScript.Status.OVERHEAT)

	if suit.status != SuitSystemsScript.Status.ALIVE:
		_die(suit.status)
		return


## Meteo: correnti nel punto del pilota e fulmini (anche da attraccato o morto, per la scena).
func _update_weather(delta: float, alt: float) -> void:
	if weather == null:
		last_weather = {}
		return
	last_weather = weather.sample_flow(global_position, alt, _anim_time)
	var strike := weather.step_lightning(delta, global_position, alt)
	if bool(strike.get("struck", false)):
		last_lightning = strike
		lightning_struck.emit(float(strike["flash_intensity"]), float(strike["distance_m"]))


func _process_docked(delta: float) -> void:
	thrust_ratio = 0.0
	if current_station != null:
		global_position = current_station.get_dock_position()
	velocity = Vector3.ZERO
	suit.step(delta, last_atmo, 0.0, false, true)
	var prof: Dictionary = {}
	if current_station != null and current_station.has_method("get_refuel_profile"):
		prof = current_station.call("get_refuel_profile")
	suit.refuel(delta, 1.0, prof)
	last_flight = {
		"velocity": Vector3.ZERO, "lift_force": 0.0, "thrust_force": 0.0, "buoyancy_force": 0.0,
		"is_stalled_rarefaction": false, "airspeed": 0.0, "turbulence": 0.0,
		"aoa_deg": 0.0, "is_stalled_aoa": false,
	}
	if Input.is_action_just_pressed("dock_or_launch"):
		launch()


func _process_dead(delta: float) -> void:
	thrust_ratio = 0.0
	velocity = velocity.lerp(Vector3.ZERO, clampf(delta * 1.5, 0.0, 1.0))
	if Input.is_action_just_pressed("restart"):
		respawn()


# --- Azioni ---------------------------------------------------------------------

## Pallone a circuito chiuso: al dispiegamento presta O2 dalle bombole, alla chiusura lo rende.
func _toggle_balloon() -> void:
	if balloon_active:
		var rec := suit.retract_balloon()
		balloon_active = false
		_sync_wing_collider()
		hud_message.emit("Balloon stowed: +%.0f%% O2 recovered" % rec, Color(0.9, 0.9, 0.9))
	elif suit.deploy_balloon():
		balloon_active = true
		_sync_wing_collider()
		hud_message.emit("BALLOON DEPLOYED (-%.0f%% O2 transferred)" % SuitSystemsScript.BALLOON_O2_COST, Color(0.6, 0.9, 1.0))
	else:
		hud_message.emit("BALLOON REFUSED: not enough O2 (need >= %.0f%%)" % SuitSystemsScript.BALLOON_MIN_O2, Color(1.0, 0.35, 0.3))


## instant = true (spawn / respawn): subito in piedi. Dal volo: animazione di atterraggio.
func dock_at(station: Node3D, instant: bool = false) -> void:
	if station == null or state == FlightState.DEAD:
		return
	throttle_preset = 0.0
	var previous_state := state
	if instant or previous_state != FlightState.FLYING:
		animator.reset_standing()
		_balloon_retract = 0.0
		_pitch_wing_closure = 0.0
	else:
		animator.start_landing()
	last_pose = animator.step(0.0)
	_apply_pose(last_pose)
	if current_station != station:
		_set_station_pilot_docked(current_station, false)
	current_station = station
	_set_station_pilot_docked(station, true)
	# Respawn solo su stazioni sicure (habitat): floaters e trawlers non diventano punto di rinascita.
	if is_safe_respawn_station(station):
		last_station = station
	state = FlightState.DOCKED
	_sync_wing_collider()
	# All'attracco il pallone si chiude e l'O2 prestato torna nelle bombole.
	if balloon_active or suit.balloon_stored_o2 > 0.0:
		suit.retract_balloon()
	balloon_active = false
	velocity = Vector3.ZERO
	# Atterra livellato. Sugli habitat il muso punta sempre verso l'esterno (scafo alle spalle),
	# cosi' il salto non finisce contro la struttura; sugli organismi resta la rotta d'arrivo.
	var fwd := -global_transform.basis.z
	if station.has_method("get_dock_forward"):
		var df: Variant = station.call("get_dock_forward")
		if df is Vector3 and (df as Vector3).is_finite():
			fwd = df
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.FORWARD
	var dir := fwd.normalized()
	var dock_pos: Vector3 = station.get_dock_position()
	if is_inside_tree():
		global_position = dock_pos
		look_at(dock_pos + dir, Vector3.UP)
	else:
		transform = Transform3D(Basis.looking_at(dir, Vector3.UP), dock_pos)
	if flight_effects != null:
		flight_effects.clear_trails()
	state_changed.emit(state)
	docked.emit(station)
	var wing_note := " - wings not repaired here, dock at a habitat" if suit.wing_integrity < SuitSystemsScript.RESOURCE_MAX else ""
	match station_kind(station):
		KIND_WILD_FLOATER:
			hud_message.emit("PERCHED on %s: extracting O2 and gas, no energy recharge%s" % [_station_name(station), wing_note], Color(0.7, 1.0, 0.45))
		KIND_TRAWLER:
			hud_message.emit("DOCKED on trawler %s: reduced resupply%s" % [_station_name(station), wing_note], Color(0.5, 1.0, 0.85))
		_:
			hud_message.emit("DOCKED at %s: resupplying" % _station_name(station), Color(0.5, 1.0, 0.6))


func launch() -> void:
	if state != FlightState.DOCKED:
		return
	var station := current_station
	state = FlightState.FLYING
	throttle_preset = 0.0
	_sync_wing_collider()
	current_station = null
	_set_station_pilot_docked(station, false)
	_dock_cooldown = AUTO_DOCK_COOLDOWN
	_impact_cooldown = LAUNCH_IMPACT_COOLDOWN_S
	var fwd := -global_transform.basis.z
	velocity = fwd * LAUNCH_SPEED + Vector3.UP * LAUNCH_LIFT
	# Salto da un organismo in deriva: eredita la sua velocita' orizzontale.
	if station != null and is_instance_valid(station) and station.has_method("get_drift_velocity"):
		var drift: Variant = station.call("get_drift_velocity")
		if drift is Vector3 and (drift as Vector3).is_finite():
			velocity += Vector3((drift as Vector3).x, 0.0, (drift as Vector3).z)
	global_position += Vector3.UP * 1.5
	animator.start_launch()
	last_pose = animator.step(0.0)
	_apply_pose(last_pose)
	state_changed.emit(state)
	launched.emit(station)
	hud_message.emit("Released: flying", Color(0.9, 0.9, 0.9))


func respawn() -> void:
	_set_station_pilot_docked(current_station, false)
	suit.reset()
	balloon_active = false
	throttle_preset = 0.0
	death_cause = ""
	state = FlightState.FLYING
	_sync_wing_collider()
	_balloon_retract = 0.0
	_pitch_wing_closure = 0.0
	velocity = Vector3.ZERO
	var station := last_station
	if station != null:
		dock_at(station, true)
	_update_wing_damage_visuals()
	if flight_effects != null:
		flight_effects.clear_trails()
	respawned.emit(station)


func _die(status_value: int) -> void:
	_set_station_pilot_docked(current_station, false)
	state = FlightState.DEAD
	_sync_wing_collider()
	_balloon_retract = 0.0
	_pitch_wing_closure = 0.0
	balloon_active = false
	thrust_ratio = 0.0
	throttle_preset = 0.0
	death_cause = SuitSystemsScript.status_name(status_value)
	state_changed.emit(state)
	died.emit(death_cause, _station_name(last_station))


## Rimbalzo contro un ostacolo (normale verso il pilota): la componente normale si inverte
## con restituzione (membrane biologiche piu' elastiche) e spinta minima, quella tangenziale
## viene smorzata. effective_speed e' la velocita' normale d'urto (-35% sulle membrane).
static func compute_collision_rebound(pilot_vel: Vector3, obstacle_vel: Vector3, normal: Vector3, is_biological: bool) -> Dictionary:
	var pv := pilot_vel if pilot_vel.is_finite() else Vector3.ZERO
	var ov := obstacle_vel if obstacle_vel.is_finite() else Vector3.ZERO
	var n := normal.normalized() if (normal.is_finite() and normal.length_squared() > 0.000001) else Vector3.UP
	var rel := pv - ov
	var vn := rel.dot(n)
	var closing := maxf(-vn, 0.0)
	if closing <= 0.0:
		return {"velocity": pv, "closing_speed": 0.0, "effective_speed": 0.0}
	var tangent := rel - n * vn
	var e := RESTITUTION_BIO if is_biological else RESTITUTION_RIGID
	var out_rel := tangent * TANGENT_RETENTION + n * maxf(closing * e, IMPACT_MIN_PUSH_MS)
	return {
		"velocity": ov + out_rel,
		"closing_speed": closing,
		"effective_speed": closing * (IMPACT_BIO_MULT if is_biological else 1.0),
	}


## Dopo move_and_slide: sceglie l'urto piu' forte, rimbalza e applica il danno alla tuta.
func _resolve_collisions(pre_slide_vel: Vector3) -> void:
	var count := get_slide_collision_count()
	if count <= 0:
		return
	var best: Dictionary = {}
	var best_station: Node3D = null
	var best_bio := false
	var best_wing_hit := false
	for i in range(count):
		var col := get_slide_collision(i)
		if col == null:
			continue
		var station := _collision_station(col.get_collider() as Node)
		var obstacle_vel := Vector3.ZERO
		if station != null and station.has_method("get_drift_velocity"):
			var dv: Variant = station.call("get_drift_velocity")
			if dv is Vector3 and (dv as Vector3).is_finite():
				obstacle_vel = dv
		var bio := is_biological_station(station)
		var r := compute_collision_rebound(pre_slide_vel, obstacle_vel, col.get_normal(), bio)
		if best.is_empty() or float(r["closing_speed"]) > float(best["closing_speed"]):
			best = r
			best_station = station
			best_bio = bio
			best_wing_hit = _wing_collider != null and col.get_local_shape() == _wing_collider
	if best.is_empty() or float(best["closing_speed"]) <= 0.0:
		return
	velocity = best["velocity"]
	var eff := float(best["effective_speed"])
	if _impact_cooldown > 0.0 or eff < CONTACT_FEEDBACK_SPEED_MS:
		return
	var obstacle := _station_name(best_station) if best_station != null else "struttura"
	if eff < SuitSystemsScript.IMPACT_SAFE_SPEED_MS:
		# Contatto lieve: si sente e si vede, la tuta resta integra.
		_impact_cooldown = IMPACT_COOLDOWN_S * CONTACT_COOLDOWN_RATIO
		collided.emit(eff, CONTACT_FEEDBACK_SEVERITY, obstacle)
		hud_message.emit("Contact with %s (%.1f m/s)" % [obstacle, eff], Color(0.95, 0.85, 0.55))
		return
	_impact_cooldown = IMPACT_COOLDOWN_S
	var res := suit.apply_impact(eff, best_wing_hit)
	# Ali appena spezzate: il collider largo sparisce nello stesso frame.
	_sync_wing_collider()
	var sev := float(res.get("severity", 0.0))
	collided.emit(eff, maxf(sev, 0.15), obstacle)
	if bool(res.get("lethal", false)):
		hud_message.emit("CRASH into %s (%.0f m/s)" % [obstacle, eff], Color(1.0, 0.3, 0.2))
	elif bool(res.get("wings_broken", false)):
		hud_message.emit("WINGS BROKEN on %s (%.0f m/s): deploy balloon [B] and reach a habitat" % [obstacle, eff], Color(1.0, 0.3, 0.2))
	else:
		var what := "membrane of" if best_bio else "hull of"
		var wing_txt := ", wings %.0f%%" % suit.wing_integrity if float(res.get("wing_damage", 0.0)) > 0.0 else ""
		hud_message.emit("IMPACT with %s %s (%.0f m/s): suit damaged%s" % [what, obstacle, eff, wing_txt], Color(1.0, 0.7, 0.25))


## Stazione (habitat o organismo) che possiede il collider urtato, o null.
static func _collision_station(collider: Node) -> Node3D:
	var n := collider
	while n != null:
		if n.has_method("get_dock_position"):
			return n as Node3D
		n = n.get_parent()
	return null


## Organismi e bio-trawler: membrane elastiche che attutiscono l'urto.
static func is_biological_station(station: Node3D) -> bool:
	if station == null or not is_instance_valid(station):
		return false
	if station.get("organism_kind") != null:
		return true
	return str(station.get("style")) == "bio_trawler"


## Velocita' del pilota relativa alla stazione: sottrae la deriva di un organismo in moto
## (gli habitat statici non hanno get_drift_velocity: velocita' assoluta).
static func relative_approach_speed(pilot_vel: Vector3, station: Node3D) -> float:
	var v := pilot_vel if pilot_vel.is_finite() else Vector3.ZERO
	if station != null and is_instance_valid(station) and station.has_method("get_drift_velocity"):
		var drift: Variant = station.call("get_drift_velocity")
		if drift is Vector3 and (drift as Vector3).is_finite():
			return (v - (drift as Vector3)).length()
	return v.length()


func _set_station_pilot_docked(station: Node3D, is_docked: bool) -> void:
	if station != null and is_instance_valid(station) and station.has_method("set_pilot_docked"):
		station.call("set_pilot_docked", is_docked)


## Chiamati dai segnali di HabitatStation.
func on_pad_entered(station: Node3D, body: Node3D) -> void:
	if body != self:
		return
	pad_zone_station = station
	if state == FlightState.FLYING and _dock_cooldown <= 0.0 and relative_approach_speed(velocity, station) < DOCK_MAX_SPEED:
		dock_at(station)


func on_pad_exited(station: Node3D, body: Node3D) -> void:
	if body != self:
		return
	if pad_zone_station == station:
		pad_zone_station = null


# --- Telemetria -----------------------------------------------------------------

func _emit_telemetry() -> void:
	var attitude := get_attitude_deg() if state == FlightState.FLYING else Vector2.ZERO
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
		"aoa_deg": float(last_flight.get("aoa_deg", 0.0)) if state == FlightState.FLYING else 0.0,
		"is_stalled_aoa": bool(last_flight.get("is_stalled_aoa", false)) and state == FlightState.FLYING,
		"lift_force": float(last_flight.get("lift_force", 0.0)),
		"thrust_force": float(last_flight.get("thrust_force", 0.0)),
		"buoyancy_force": float(last_flight.get("buoyancy_force", 0.0)),
		"turbulence": float(last_flight.get("turbulence", 0.0)),
		"energy": suit.energy,
		"oxygen": suit.oxygen,
		"balloon_gas": suit.balloon_gas,
		"balloon_stored_o2": suit.balloon_stored_o2,
		"suit_heat": suit.suit_heat,
		"acid_wear": suit.acid_wear,
		"wing_integrity": suit.wing_integrity,
		"wings_broken": suit.is_wings_broken(),
		"overheat_warning": suit.is_overheating_warning(),
		"status": suit.status,
		"death_cause": death_cause,
		"station_name": _station_name(current_station),
		"pad_zone_name": _station_name(pad_zone_station),
		"docked_kind": station_kind(current_station) if state == FlightState.DOCKED else "",
		"pad_zone_kind": station_kind(pad_zone_station),
		"density_factor": clampf(float(last_atmo.get("density_kg_m3", 1.225)) / FlightPhysicsScript.REF_DENSITY_KG_M3, 0.04, 2.2),
		"weather_wind": last_weather.get("wind_delta", Vector3.ZERO),
		"updraft_ms": float(last_weather.get("updraft_ms", 0.0)),
		"swirl_ms": float(last_weather.get("swirl_ms", 0.0)),
		"storm_intensity": float(last_weather.get("storm_intensity", 0.0)),
		"in_storm": bool(last_weather.get("in_storm", false)),
		"in_vortex": bool(last_weather.get("in_vortex", false)),
		"weather_cell_kind": str(last_weather.get("active_cell_kind", "")),
		"flash_intensity": weather.flash_intensity if weather != null else 0.0,
		"pitch_deg": attitude.x,
		"roll_deg": attitude.y,
		"roll_input": _roll_input if state == FlightState.FLYING else 0.0,
		"decon_active": is_decon_active(),
		"pose_state": animator.pose,
		"pose_progress": animator.progress,
	}
	last_telemetry = data
	telemetry_updated.emit(data)


## Assetto in gradi: x = beccheggio (muso su > 0), y = rollio (ala destra giu' > 0).
func get_attitude_deg() -> Vector2:
	var b := global_transform.basis.orthonormalized()
	var fwd := -b.z
	var pitch := rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0)))
	var roll := rad_to_deg(atan2(-b.x.y, b.y.y))
	return Vector2(_finite(pitch), _finite(roll))


## Profilo di rifornimento della stazione corrente (habitat = 1.0 ovunque).
func current_refuel_profile() -> Dictionary:
	if current_station != null and is_instance_valid(current_station) and current_station.has_method("get_refuel_profile"):
		var prof: Variant = current_station.call("get_refuel_profile")
		if prof is Dictionary:
			return prof
	return {}


## Vapore di decontaminazione: attraccato, usura acido > 0.5 e stazione che la ripara.
func is_decon_active() -> bool:
	if state != FlightState.DOCKED or current_station == null or suit.acid_wear <= 0.5:
		return false
	var prof := current_refuel_profile()
	return SuitSystemsScript._profile_rate(prof, "acid_repair") > 0.0


## "habitat", "wild_floater", "trawler" oppure "" senza stazione.
static func station_kind(station: Node3D) -> String:
	if station == null or not is_instance_valid(station):
		return ""
	var k: Variant = station.get("organism_kind")
	return str(k) if k != null else KIND_HABITAT


static func is_safe_respawn_station(station: Node3D) -> bool:
	if station == null:
		return false
	var safe: Variant = station.get("is_safe_respawn")
	return safe == null or bool(safe)


func _station_name(station: Node3D) -> String:
	if station == null:
		return ""
	var n: Variant = station.get("display_name")
	return str(n) if n != null else str(station.name)


# --- Costruzione procedurale (stile steampunk) ----------------------------------

const BRASS_COLOR: Color = Color(0.78, 0.58, 0.26)
const COPPER_COLOR: Color = Color(0.72, 0.38, 0.2)
const IRON_COLOR: Color = Color(0.22, 0.21, 0.22)
const MEMBRANE_COLOR: Color = Color(0.14, 0.12, 0.13)
const SUIT_COLOR: Color = Color(0.62, 0.56, 0.46)
const VISOR_SILVER: Color = Color(0.86, 0.90, 0.95)
## Modulo motore flatpack: larghezza (X), altezza (Y), lunghezza (Z).
const FLATPACK_SIZE: Vector3 = Vector3(0.78, 0.24, 0.95)
const WING_SEGMENTS: int = 3
## Ali spezzate: autorita' residua dei comandi (solo corpo e tronchi d'ala).
const BROKEN_WING_CONTROL_SCALE: float = 0.35
## Soglie visive del danno alle ali (integrita' %): sotto 75 via le remiganti,
## sotto 40 via le sezioni media ed esterna, a 0 ali assenti.
const WING_DAMAGE_PRIMARIES_PCT: float = 75.0
const WING_DAMAGE_OUTER_PCT: float = 40.0
## Pose delle 3 porzioni alari (spalla/omero, gomito/avambraccio, polso/mano), in rad:
## freccia (sweep, verso dietro), arco/diedro (arch, verso l'alto), torsione della corda (twist).
## Aperto: arco naturale da gabbiano/rapace.
const WING_OPEN_SWEEPS: Array = [0.12, 0.26, 0.42]
const WING_OPEN_ARCH: Array = [0.14, 0.02, -0.07]
const WING_OPEN_TWIST: Array = [0.04, 0.0, -0.04]
## Picchiata o cabrata ripida: ali raccolte all'indietro come un falco.
const WING_DIVE_SWEEPS: Array = [1.10, 1.32, 1.48]
const WING_DIVE_ARCH: Array = [0.24, -0.08, -0.22]
const WING_DIVE_TWIST: Array = [0.12, -0.06, -0.14]
## Piega anatomica compatta (pallone aperto / pad): gomito sollevato lungo il fianco.
const WING_FOLD_SWEEPS: Array = [1.45, -1.32, 1.38]
const WING_FOLD_ARCH: Array = [0.20, 0.44, -0.32]
const WING_FOLD_TWIST: Array = [0.35, 0.55, -0.20]
## Chiusura col beccheggio: piena a -75 gradi (picchiata) e a +85 gradi (cabrata quasi verticale).
const WING_PITCH_DIVE_FULL_DEG: float = -75.0
const WING_PITCH_OPEN_HIGH_DEG: float = 45.0
const WING_PITCH_CLIMB_FULL_DEG: float = 85.0
## Velocita' (1/s) di ritrazione col pallone e di chiusura col beccheggio.
const BALLOON_WING_RETRACT_RATE: float = 2.2
const PITCH_WING_CLOSURE_RATE: float = 5.0
## Gambe: anca -> ginocchio -> caviglia (lungo +Z nel riferimento prono del corpo).
const HIP_Z: float = 0.82
const THIGH_LENGTH: float = 0.56
const SHIN_LENGTH: float = 0.4
const SHOULDER_Z: float = -0.42


func _build_collision() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.2
	shape.shape = sphere
	add_child(shape)
	# Ali: le punte toccano gli scafi prima del busto. Forma non scalata, ruotata lungo X.
	_wing_collider = CollisionShape3D.new()
	_wing_collider.name = "WingCollider"
	var capsule := CapsuleShape3D.new()
	capsule.radius = WING_COLLIDER_RADIUS
	capsule.height = WING_COLLIDER_HEIGHT
	_wing_collider.shape = capsule
	_wing_collider.position = WING_COLLIDER_POS
	_wing_collider.rotation = Vector3(0.0, 0.0, PI * 0.5)
	add_child(_wing_collider)
	_sync_wing_collider()


## Collider alare attivo solo in volo ad ali aperte: attraccato, morto o col pallone aperto
## (ali retratte) niente contatti fantasma larghi 5.4 m.
## Danno visibile alle ali: remiganti perse sotto 75%, sezioni media/esterna sotto 40%,
## ali assenti a rottura totale.
func _update_wing_damage_visuals() -> void:
	var wi := suit.wing_integrity
	var wings_visible := wi > 0.0
	for wing in [_wing_left, _wing_right]:
		if wing == null or not is_instance_valid(wing):
			continue
		(wing as Node3D).visible = wings_visible
		var parts := {"WingSegment_0": wings_visible, "WingSegment_1": wi >= WING_DAMAGE_OUTER_PCT,
			"WingSegment_2": wi >= WING_DAMAGE_OUTER_PCT, "Primaries": wi >= WING_DAMAGE_PRIMARIES_PCT}
		for part in parts:
			var n := (wing as Node3D).get_node_or_null(part) as Node3D
			if n != null:
				n.visible = bool(parts[part])


func _sync_wing_collider() -> void:
	if _wing_collider != null:
		_wing_collider.disabled = (state != FlightState.FLYING) or balloon_active or suit.is_wings_broken()


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "Visual"
	add_child(_visual_root)
	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyRig"
	_visual_root.add_child(_body_pivot)
	_build_suit()
	_build_helmet()
	_wing_left = _build_wing(-1.0)
	_wing_right = _build_wing(1.0)
	_build_flatpack_engine()
	_build_balloon()


## Tuta pressurizzata: corpetto segmentato, collare d'ottone, spallacci, bombole O2,
## avambracci e stivali rinforzati. Pilota prono, testa verso -Z.
func _build_suit() -> void:
	var suit_root := Node3D.new()
	suit_root.name = "PressureSuit"
	_body_pivot.add_child(suit_root)
	var suit_mat := _mat(SUIT_COLOR, 0.7)
	var plate_mat := _mat(SUIT_COLOR.darkened(0.25), 0.45, 0.35)
	var brass := _brass_mat()
	var copper := _copper_mat()

	# Corpetto a segmenti (busto corazzato).
	for i in range(4):
		var seg := CylinderMesh.new()
		seg.top_radius = 0.42 - i * 0.03
		seg.bottom_radius = 0.44 - i * 0.03
		seg.height = 0.36
		seg.radial_segments = 16
		_add_mesh(suit_root, seg, plate_mat if i % 2 == 0 else suit_mat, Vector3(0.0, 0.0, -0.45 + i * 0.37), Vector3(PI * 0.5, 0.0, 0.0))
		var band := TorusMesh.new()
		band.inner_radius = 0.40 - i * 0.03
		band.outer_radius = 0.46 - i * 0.03
		_add_mesh(suit_root, band, brass, Vector3(0.0, 0.0, -0.27 + i * 0.37), Vector3(PI * 0.5, 0.0, 0.0))
	# Collare d'ottone.
	var collar := TorusMesh.new()
	collar.inner_radius = 0.28
	collar.outer_radius = 0.42
	_add_mesh(suit_root, collar, brass, Vector3(0.0, 0.05, -0.72), Vector3(PI * 0.5, 0.0, 0.0))
	# Spallacci.
	for side in [-1.0, 1.0]:
		_add_mesh(suit_root, _sphere(0.24), plate_mat, Vector3(side * 0.46, 0.1, -0.5), Vector3.ZERO, Vector3(1.0, 0.7, 1.3))
		_add_mesh(suit_root, _box(Vector3(0.06, 0.06, 0.4)), brass, Vector3(side * 0.5, 0.26, -0.5))
		# Bombole O2 in rame sui fianchi.
		var tank := CylinderMesh.new()
		tank.top_radius = 0.1
		tank.bottom_radius = 0.1
		tank.height = 0.62
		_add_mesh(suit_root, tank, copper, Vector3(side * 0.3, 0.3, 0.75), Vector3(PI * 0.5, 0.0, 0.0))
		_add_mesh(suit_root, _sphere(0.1), copper, Vector3(side * 0.3, 0.3, 0.44))
		_add_mesh(suit_root, _cylinder(0.035, 0.08), brass, Vector3(side * 0.3, 0.3, 1.08), Vector3(PI * 0.5, 0.0, 0.0))
	for side in [-1.0, 1.0]:
		_build_arm(suit_root, side, suit_mat, copper, brass)
		_build_leg(suit_root, side, suit_mat, brass)


## Braccio articolato alla spalla: braccio, avambraccio rinforzato in rame e guanto.
func _build_arm(suit_root: Node3D, side: float, suit_mat: Material, copper: Material, brass: Material) -> void:
	var shoulder := Node3D.new()
	shoulder.name = "ArmRight" if side > 0.0 else "ArmLeft"
	shoulder.position = Vector3(side * 0.52, -0.05, SHOULDER_Z)
	suit_root.add_child(shoulder)
	var arm := CapsuleMesh.new()
	arm.radius = 0.11
	arm.height = 0.8
	_add_mesh(shoulder, arm, suit_mat, Vector3(0.0, 0.0, 0.37), Vector3(PI * 0.5, 0.0, 0.0))
	var bracer := CylinderMesh.new()
	bracer.top_radius = 0.13
	bracer.bottom_radius = 0.14
	bracer.height = 0.3
	_add_mesh(shoulder, bracer, copper, Vector3(0.0, 0.0, 0.62), Vector3(PI * 0.5, 0.0, 0.0))
	_add_mesh(shoulder, _sphere(0.12), brass, Vector3(0.0, 0.0, 0.0))
	_add_mesh(shoulder, _sphere(0.1), _iron_mat(), Vector3(0.0, 0.0, 0.8))
	_arm_pivots.append(shoulder)


## Gamba articolata: anca (LegX) -> coscia -> ginocchio (KneeX) -> stinco -> caviglia -> stivale.
func _build_leg(suit_root: Node3D, side: float, suit_mat: Material, brass: Material) -> void:
	var suffix := "Right" if side > 0.0 else "Left"
	var hip := Node3D.new()
	hip.name = "Leg" + suffix
	hip.position = Vector3(side * 0.2, -0.05, HIP_Z)
	suit_root.add_child(hip)
	var thigh := CapsuleMesh.new()
	thigh.radius = 0.16
	thigh.height = 0.66
	_add_mesh(hip, thigh, suit_mat, Vector3(0.0, 0.0, THIGH_LENGTH * 0.5), Vector3(PI * 0.5, 0.0, 0.0))
	var knee := Node3D.new()
	knee.name = "Knee" + suffix
	knee.position = Vector3(0.0, 0.0, THIGH_LENGTH)
	hip.add_child(knee)
	_add_mesh(knee, _sphere(0.15), _copper_mat(), Vector3.ZERO)
	var shin := CapsuleMesh.new()
	shin.radius = 0.14
	shin.height = 0.52
	_add_mesh(knee, shin, suit_mat, Vector3(0.0, 0.0, SHIN_LENGTH * 0.5), Vector3(PI * 0.5, 0.0, 0.0))
	var ankle := Node3D.new()
	ankle.name = "Ankle" + suffix
	ankle.position = Vector3(0.0, -0.03, SHIN_LENGTH)
	knee.add_child(ankle)
	# Stivale rinforzato: suola in fondo (+Z), cinghia d'ottone sul collo del piede.
	_add_mesh(ankle, _box(Vector3(0.24, 0.26, 0.36)), _iron_mat(), Vector3(0.0, -0.02, 0.17))
	_add_mesh(ankle, _box(Vector3(0.26, 0.05, 0.2)), brass, Vector3(0.0, 0.13, 0.02))
	_leg_pivots.append(hip)
	_knee_pivots.append(knee)
	_ankle_pivots.append(ankle)


## Punto di vista degli occhi nel sistema locale del casco (davanti al centro, sotto la visiera).
const FIRST_PERSON_EYE_LOCAL: Vector3 = Vector3(0.0, 0.04, -0.22)


## Trasformata globale degli occhi del pilota: segue il casco (e quindi assetto e animazioni).
func get_first_person_transform() -> Transform3D:
	if _helmet_root != null and is_instance_valid(_helmet_root):
		var xform := _helmet_root.global_transform if _helmet_root.is_inside_tree() else _helmet_root.transform
		var origin := xform * FIRST_PERSON_EYE_LOCAL
		var basis := xform.basis.orthonormalized()
		if origin.is_finite() and basis.is_finite():
			return Transform3D(basis, origin)
	return global_transform if is_inside_tree() else transform


## In prima persona il guscio del casco sparisce: la camera e' dentro di esso.
func set_first_person_view(enabled: bool) -> void:
	is_first_person_active = enabled
	if _helmet_root != null and is_instance_valid(_helmet_root):
		_helmet_root.visible = not enabled


## Casco pressurizzato con anello d'ottone e visiera argentata altamente riflettente.
func _build_helmet() -> void:
	var helmet_root := Node3D.new()
	helmet_root.name = "Helmet"
	helmet_root.position = Vector3(0.0, 0.1, -1.05)
	_body_pivot.add_child(helmet_root)
	_helmet_root = helmet_root
	_add_mesh(helmet_root, _sphere(0.36), _mat(SUIT_COLOR.lightened(0.1), 0.5, 0.2), Vector3.ZERO)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.3
	ring.outer_radius = 0.37
	_add_mesh(helmet_root, ring, _brass_mat(), Vector3(0.0, -0.02, -0.15), Vector3(PI * 0.5, 0.0, 0.0))
	for side in [-1.0, 1.0]:
		_add_mesh(helmet_root, _cylinder(0.05, 0.08), _brass_mat(), Vector3(side * 0.34, 0.0, 0.0), Vector3(0.0, 0.0, PI * 0.5))
	_visor_material = StandardMaterial3D.new()
	_visor_material.albedo_color = VISOR_SILVER
	_visor_material.metallic = 0.95
	_visor_material.roughness = 0.08
	_visor_material.metallic_specular = 1.0
	_visor_material.emission_enabled = true
	_visor_material.emission = Color(1.0, 0.15, 0.08)
	_visor_material.emission_energy_multiplier = 0.0
	var visor_mesh := SphereMesh.new()
	visor_mesh.radius = 0.27
	visor_mesh.height = 0.34
	var visor := _add_mesh(helmet_root, visor_mesh, _visor_material, Vector3(0.0, -0.02, -0.24))
	visor.name = "SilverVisor"


## Ala steampunk a falco: braccio (spalla), ala media e punta con primarie appuntite.
## Centine e puntoni in ottone, membrana scura rivettata.
## Rotazione Euler della penna f-esima: apice del PrismMesh (+Y locale) in fuori (side * X)
## e all'indietro (+Z, bordo d'uscita), come le remiganti di un falco.
static func primary_feather_rotation(side: float, f: int) -> Vector3:
	var fa := side * (PRIMARY_FAN_BASE + float(f) * PRIMARY_FAN_STEP)
	return Vector3(PI * 0.5, 0.0, fa - side * PI * 0.5)


func _build_wing(side: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "WingRight" if side > 0.0 else "WingLeft"
	pivot.position = Vector3(side * 0.42, 0.2, -0.4)
	_body_pivot.add_child(pivot)
	var spans: Array = []
	var sweeps: Array = []
	var membrane := _mat(MEMBRANE_COLOR, 0.65, 0.1)
	var brass := _brass_mat()
	var rivet := _mat(BRASS_COLOR.lightened(0.25), 0.3, 0.9)

	# [lunghezza in apertura, corda alla radice, corda all'estremita', freccia (rad)]
	var segments := [
		[1.35, 1.25, 1.0, 0.12],
		[1.45, 1.0, 0.72, 0.26],
		[1.25, 0.72, 0.3, 0.42],
	]
	var root_x := 0.0
	var root_z := 0.0
	for i in range(segments.size()):
		var def: Array = segments[i]
		var span: float = def[0]
		var chord_root: float = def[1]
		var chord_tip: float = def[2]
		var sweep: float = def[3]
		var seg := Node3D.new()
		seg.name = "WingSegment_%d" % i
		seg.position = Vector3(side * root_x, 0.0, root_z)
		seg.rotation = Vector3(0.0, -side * sweep, 0.0)
		pivot.add_child(seg)
		spans.append(span)
		sweeps.append(sweep)
		# Membrana rastremata (prisma trapezoidale tramite PrismMesh + pannello).
		var chord := (chord_root + chord_tip) * 0.5
		_add_mesh(seg, _box(Vector3(span, 0.035, chord)), membrane, Vector3(side * span * 0.5, 0.0, chord * 0.35))
		var taper := PrismMesh.new()
		taper.size = Vector3(chord_root - chord_tip + 0.01, span, 0.035)
		taper.left_to_right = 0.0 if side > 0.0 else 1.0
		_add_mesh(seg, taper, membrane, Vector3(side * span * 0.5, 0.0, chord * 0.35 + chord * 0.5 + (chord_root - chord_tip) * 0.25),
			Vector3(PI * 0.5, 0.0, side * PI * 0.5))
		# Longherone di bordo d'attacco e centine in ottone.
		_add_mesh(seg, _box(Vector3(span, 0.06, 0.07)), brass, Vector3(side * span * 0.5, 0.025, -0.12))
		for k in range(3):
			var x := side * span * (0.2 + 0.3 * k)
			_add_mesh(seg, _box(Vector3(0.035, 0.045, chord * 0.95)), brass, Vector3(x, 0.03, chord * 0.35))
			_add_mesh(seg, _sphere(0.025), rivet, Vector3(x, 0.06, -0.1))
		# Puntone diagonale.
		var strut := _box(Vector3(span * 0.9, 0.03, 0.03))
		_add_mesh(seg, strut, brass, Vector3(side * span * 0.45, -0.05, chord * 0.3), Vector3(0.0, side * atan2(chord * 0.6, span), 0.0))
		root_x += span * cos(sweep) * 0.95
		root_z += span * sin(sweep) * 0.95

	# Penne remiganti appuntite all'estremita' (nessuno spoiler verticale).
	var tip := Node3D.new()
	tip.name = "Primaries"
	tip.position = Vector3(side * root_x, 0.0, root_z)
	pivot.add_child(tip)
	for f in range(PRIMARY_COUNT):
		var feather := PrismMesh.new()
		feather.size = Vector3(0.14, 0.75 - f * 0.08, 0.025)
		var fmesh := _add_mesh(tip, feather, membrane, Vector3(side * 0.2, 0.0, 0.1 + f * 0.13), primary_feather_rotation(side, f))
		fmesh.name = "Feather_%d" % f
	# Marker della punta d'ala: origine delle scie (wingtip trails).
	var tip_marker := Node3D.new()
	tip_marker.name = "WingTipRight" if side > 0.0 else "WingTipLeft"
	tip_marker.position = Vector3(side * 0.55, 0.0, 0.45)
	tip.add_child(tip_marker)
	pivot.set_meta("side", side)
	pivot.set_meta("spans", spans)
	pivot.set_meta("sweeps", sweeps)
	return pivot


## Motore flatpack ribassato aderente alla schiena: doppi ugelli piatti emissivi,
## alette di raffreddamento e tubi in rame, manometro d'ottone.
func _build_flatpack_engine() -> void:
	var engine := Node3D.new()
	engine.name = "FlatpackEngine"
	engine.position = Vector3(0.0, 0.42 + FLATPACK_SIZE.y * 0.5 - 0.1, 0.35)
	_body_pivot.add_child(engine)
	var body := _add_mesh(engine, _box(FLATPACK_SIZE), _iron_mat(), Vector3.ZERO)
	body.name = "FlatpackBody"
	# Piastra superiore e bordi d'ottone.
	_add_mesh(engine, _box(Vector3(FLATPACK_SIZE.x * 0.9, 0.02, FLATPACK_SIZE.z * 0.85)), _brass_mat(), Vector3(0.0, FLATPACK_SIZE.y * 0.5 + 0.01, 0.0))
	# Alette di raffreddamento in rame.
	for i in range(6):
		_add_mesh(engine, _box(Vector3(FLATPACK_SIZE.x * 0.8, 0.05, 0.02)), _copper_mat(), Vector3(0.0, FLATPACK_SIZE.y * 0.5 + 0.04, -0.3 + i * 0.12))
	# Doppi ugelli rettangolari emissivi.
	_engine_material = _mat(Color(1.0, 0.5, 0.15), 0.3)
	_engine_material.emission_enabled = true
	_engine_material.emission = Color(1.0, 0.55, 0.2)
	_engine_material.emission_energy_multiplier = 0.2
	for side in [-1.0, 1.0]:
		var nozzle_x: float = side * FLATPACK_SIZE.x * 0.25
		_add_mesh(engine, _box(Vector3(0.26, 0.13, 0.1)), _copper_mat(), Vector3(nozzle_x, -0.01, FLATPACK_SIZE.z * 0.5 + 0.04))
		var glow := _add_mesh(engine, _box(Vector3(0.2, 0.08, 0.02)), _engine_material, Vector3(nozzle_x, -0.01, FLATPACK_SIZE.z * 0.5 + 0.1))
		glow.name = "Nozzle_%s" % ("R" if side > 0.0 else "L")
		# Tubi di rame laterali.
		var pipe := _cylinder(0.035, FLATPACK_SIZE.z * 0.9)
		_add_mesh(engine, pipe, _copper_mat(), Vector3(side * (FLATPACK_SIZE.x * 0.5 + 0.03), 0.0, 0.0), Vector3(PI * 0.5, 0.0, 0.0))
	# Origine della scia calda tra i due ugelli (dietro il motore, +Z locale).
	var plume_origin := Node3D.new()
	plume_origin.name = "PlumeOrigin"
	plume_origin.position = Vector3(0.0, -0.01, FLATPACK_SIZE.z * 0.5 + 0.15)
	engine.add_child(plume_origin)
	# Manometro con valvola d'ottone.
	_add_mesh(engine, _cylinder(0.08, 0.04), _brass_mat(), Vector3(0.22, FLATPACK_SIZE.y * 0.5 + 0.05, -0.35))
	var dial := _add_mesh(engine, _cylinder(0.06, 0.01), _mat(Color(0.95, 0.92, 0.8), 0.4), Vector3(0.22, FLATPACK_SIZE.y * 0.5 + 0.075, -0.35))
	dial.name = "PressureGauge"
	_add_mesh(engine, _cylinder(0.03, 0.12), _brass_mat(), Vector3(-0.22, FLATPACK_SIZE.y * 0.5 + 0.08, -0.35))
	_engine_light = OmniLight3D.new()
	_engine_light.light_color = Color(1.0, 0.55, 0.2)
	_engine_light.omni_range = 6.0
	_engine_light.light_energy = 0.0
	_engine_light.position = Vector3(0.0, 0.0, FLATPACK_SIZE.z * 0.5 + 0.6)
	engine.add_child(_engine_light)


## Aggancio del pallone all'imbragatura, vicino al baricentro del pilota.
const BALLOON_ANCHOR_LOCAL: Vector3 = Vector3(0.0, 0.35, 0.0)


## Basis ortonormale sempre verticale (+Y == Vector3.UP), orientata lungo la proiezione
## orizzontale della rotta del pilota. A beccheggio +-90 gradi usa fallback_flat.
static func upright_balloon_basis(pilot_basis: Basis, fallback_flat: Vector3 = Vector3.FORWARD) -> Basis:
	var fwd := -pilot_basis.z
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	if not flat.is_finite() or flat.length_squared() < 0.0001:
		flat = Vector3(fallback_flat.x, 0.0, fallback_flat.z)
	if not flat.is_finite() or flat.length_squared() < 0.0001:
		flat = Vector3.FORWARD
	return Basis.looking_at(flat.normalized(), Vector3.UP)


## Pallone di sicurezza (scalato da 0 a 1 quando attivo), con imbragatura d'ottone.
## Resta figlio di Visual, ma _update_visuals lo tiene sempre verticale sopra il pilota.
func _build_balloon() -> void:
	_balloon_root = Node3D.new()
	_balloon_root.name = "Balloon"
	_balloon_root.position = BALLOON_ANCHOR_LOCAL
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
	var harness := TorusMesh.new()
	harness.inner_radius = 2.0
	harness.outer_radius = 2.12
	_add_mesh(_balloon_root, harness, _brass_mat(), Vector3(0.0, 4.1, 0.0))
	for i in range(4):
		var a := TAU * float(i) / 4.0 + PI * 0.25
		_add_mesh(_balloon_root, _cylinder(0.025, 3.3), _iron_mat(), Vector3(cos(a) * 0.5, 1.6, sin(a) * 0.5),
			Vector3(sin(a) * 0.28, 0.0, -cos(a) * 0.28))


func _update_visuals(delta: float) -> void:
	if _visual_root == null:
		return
	_update_wing_damage_visuals()
	var flying := state == FlightState.FLYING
	# Radice delle ali: diedro col beccheggio (entrambe le spalle su) e rollio differenziale.
	# La freccia (anche quella da velocita') sta nelle tre giunzioni.
	var speed_k := clampf(velocity.length() / FlightPhysicsScript.MAX_SPEED, 0.0, 1.0) if flying else 0.0
	var turbulence := clampf(_finite(last_flight.get("turbulence", 0.0)), 0.0, 1.0)
	var dihedral := (0.08 + _pitch_input * 0.12) if flying else 0.25
	var flap := sin(_anim_time * 7.0) * 0.015 * turbulence
	var k := clampf(delta * 6.0, 0.0, 1.0)
	_wing_flight_left = _wing_flight_left.lerp(Vector3(-_roll_input * 0.14, 0.0, -(dihedral + flap)), k)
	_wing_flight_right = _wing_flight_right.lerp(Vector3(_roll_input * 0.14, 0.0, dihedral + flap), k)
	_wing_speed_k = lerpf(_wing_speed_k, speed_k, k)
	_wing_flex_phase = fmod(_wing_flex_phase + delta * (2.5 + 4.0 * speed_k + 3.0 * turbulence), TAU * 64.0)
	# Pallone aperto: ali retratte. Picchiata o cabrata quasi verticale: ali chiuse indietro.
	if flying:
		_balloon_retract = move_toward(_balloon_retract, 1.0 if balloon_active else 0.0, delta * BALLOON_WING_RETRACT_RATE)
		var target_c := pitch_wing_closure(get_attitude_deg().x) if not balloon_active else 0.0
		_pitch_wing_closure = move_toward(_pitch_wing_closure, target_c, delta * PITCH_WING_CLOSURE_RATE)
	else:
		_balloon_retract = 0.0
		_pitch_wing_closure = 0.0
	if last_pose.is_empty():
		last_pose = animator.step(0.0)
	_apply_pose(last_pose)

	_engine_material.emission_energy_multiplier = 0.2 + thrust_ratio * 4.0
	_engine_light.light_energy = thrust_ratio * 2.5

	var target := 1.0 if balloon_active else 0.0
	_balloon_scale = move_toward(_balloon_scale, target, delta * 1.6)
	_balloon_root.visible = _balloon_scale > 0.01
	_update_balloon_pose()

	# Visiera argentata: tinta rossa ed emissione solo al crescere del calore della tuta.
	var heat_k := clampf((suit.suit_heat - 40.0) / 60.0, 0.0, 1.0)
	_visor_material.albedo_color = VISOR_SILVER.lerp(Color(0.95, 0.55, 0.5), heat_k * 0.6)
	_visor_material.emission_energy_multiplier = heat_k * 2.0


## Il pallone non segue beccheggio e rollio: resta verticale (+Y mondo) sopra il centro
## del pilota e ruota solo con la rotta orizzontale. Il pilota (BodyRig) ruota sotto di lui.
func _update_balloon_pose() -> void:
	var pilot_basis := global_transform.basis.orthonormalized() if is_inside_tree() else transform.basis.orthonormalized()
	var fwd := -pilot_basis.z
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	if flat.is_finite() and flat.length_squared() > 0.01:
		_balloon_flat_heading = flat.normalized()
	var upright := upright_balloon_basis(pilot_basis, _balloon_flat_heading)
	var scaled := upright * Basis.from_scale(Vector3.ONE * maxf(_balloon_scale, 0.001))
	if _balloon_root.is_inside_tree():
		# Origine esattamente sulla verticale del centro del pilota (scarto orizzontale nullo).
		_balloon_root.global_transform = Transform3D(scaled, global_position + BALLOON_ANCHOR_LOCAL)
	else:
		_balloon_root.basis = pilot_basis.inverse() * scaled
		_balloon_root.position = pilot_basis.inverse() * BALLOON_ANCHOR_LOCAL


## Applica la posa del PilotAnimator al rig: busto, casco, braccia, gambe e ali.
func _apply_pose(pose: Dictionary) -> void:
	if _body_pivot == null:
		return
	var body_pitch := _finite(pose.get("body_pitch", 0.0))
	var leg_bend := _finite(pose.get("leg_bend", 0.0))
	var leg_spread := _finite(pose.get("leg_spread", 0.0))
	var arm_pitch := _finite(pose.get("arm_pitch", 0.0))
	# Piega effettiva: animator (pad/atterraggio) oppure ritrazione col pallone aperto.
	var anim_fold := clampf(_finite(pose.get("wing_fold", 0.0)), 0.0, 1.0)
	var fold := maxf(anim_fold, clampf(_balloon_retract, 0.0, 1.0))
	var flare := clampf(_finite(pose.get("wing_flare", 0.0)), 0.0, 1.0)
	_body_pivot.rotation = Vector3(body_pitch, 0.0, 0.0)
	_body_pivot.position = Vector3(0.0, _finite(pose.get("body_y_offset", 0.0)), 0.0)
	# Il casco contro-ruota: la visiera argentata guarda sempre avanti (-Z).
	_helmet_root.rotation = Vector3(_finite(pose.get("helmet_pitch", -body_pitch)), 0.0, 0.0)
	# Braccia: +pitch in avanti (lato ventre), apertura laterale quando si bilancia.
	for arm in _arm_pivots:
		var side: float = signf((arm as Node3D).position.x)
		(arm as Node3D).rotation = Vector3(arm_pitch, side * absf(arm_pitch) * 0.35, 0.0)
	# Gambe: anca in avanti, ginocchio indietro (doppio), caviglia compensa: stivale in piano.
	for i in range(_leg_pivots.size()):
		var hip := _leg_pivots[i] as Node3D
		var side: float = signf(hip.position.x)
		hip.rotation = Vector3(leg_bend, side * leg_spread, 0.0)
		(_knee_pivots[i] as Node3D).rotation = Vector3(-2.0 * leg_bend, 0.0, 0.0)
		(_ankle_pivots[i] as Node3D).rotation = Vector3(leg_bend, 0.0, 0.0)
	_apply_wing_pose(_wing_left, _wing_flight_left, fold, flare)
	_apply_wing_pose(_wing_right, _wing_flight_right, fold, flare)


## Chiusura delle ali [0, 1] dal beccheggio: aperte tra 0 e +45 gradi, chiuse
## gradualmente in picchiata (piena a -75) e verso la verticale (piena a +85). NaN/INF -> 0.
static func pitch_wing_closure(pitch_deg: float) -> float:
	if is_nan(pitch_deg) or is_inf(pitch_deg):
		return 0.0
	if pitch_deg < 0.0:
		var t := clampf(-pitch_deg / absf(WING_PITCH_DIVE_FULL_DEG), 0.0, 1.0)
		return lerpf(t, t * t * (3.0 - 2.0 * t), 0.45)
	if pitch_deg > WING_PITCH_OPEN_HIGH_DEG:
		var span := maxf(WING_PITCH_CLIMB_FULL_DEG - WING_PITCH_OPEN_HIGH_DEG, 1.0)
		var t := clampf((pitch_deg - WING_PITCH_OPEN_HIGH_DEG) / span, 0.0, 1.0)
		return lerpf(t, t * t * (3.0 - 2.0 * t), 0.5)
	return 0.0


## Rotazioni Euler (twist, freccia, arco) delle 3 porzioni alari: volo aperto -> picchiata
## con pitch_closure, poi piega compatta con fold. sy > 0 porta entrambe le ali indietro (+Z),
## sz > 0 le solleva (+Y). speed_k aggiunge freccia, flex_wave un'onda elastica sulle giunzioni.
static func compute_wing_segment_rotations(side: float, fold: float, pitch_closure: float,
		speed_k: float = 0.0, flex_wave: float = 0.0) -> Array[Vector3]:
	var sd := 1.0 if (is_nan(side) or side >= 0.0) else -1.0
	var c := clampf(_finite(pitch_closure), 0.0, 1.0)
	var f := clampf(_finite(fold), 0.0, 1.0)
	var sk := clampf(_finite(speed_k), 0.0, 1.0)
	var wave := _finite(flex_wave)
	var out: Array[Vector3] = []
	for i in range(WING_SEGMENTS):
		var sy_flight := lerpf(float(WING_OPEN_SWEEPS[i]), float(WING_DIVE_SWEEPS[i]), c) + 0.08 * sk * (1.0 - c) * (0.4 + 0.3 * float(i))
		var wave_att := 1.0 - maxf(c, f)
		var joint_wave := sin(wave - float(i) * 0.45) * 0.05 * (0.5 + 0.5 * float(i)) * wave_att
		var sz_flight := lerpf(float(WING_OPEN_ARCH[i]), float(WING_DIVE_ARCH[i]), c) + joint_wave
		var sx_flight := lerpf(float(WING_OPEN_TWIST[i]), float(WING_DIVE_TWIST[i]), c)
		var sy := lerpf(sy_flight, float(WING_FOLD_SWEEPS[i]), f)
		var sz := lerpf(sz_flight, float(WING_FOLD_ARCH[i]), f)
		var sx := lerpf(sx_flight, float(WING_FOLD_TWIST[i]), f)
		out.append(Vector3(sx, -sd * sy, sd * sz))
	return out


## Ala: radice (rollio differenziale + diedro, attenuati da piega e chiusura), flare in frenata,
## catena cinematica 3D sulle tre giunzioni (sempre congiunte) e remiganti allineate all'ultima.
func _apply_wing_pose(wing: Node3D, flight_rot: Vector3, fold: float, flare: float) -> void:
	if wing == null:
		return
	var side: float = wing.get_meta("side", 1.0)
	var spans: Array = wing.get_meta("spans", [])
	var root_att := 1.0 - maxf(fold, _pitch_wing_closure * 0.7)
	wing.rotation = flight_rot * root_att + Vector3(-flare * 0.55, 0.0, -side * flare * 0.3) * (1.0 - fold)
	var seg_rots := compute_wing_segment_rotations(side, fold, _pitch_wing_closure, _wing_speed_k, _wing_flex_phase)
	var pos := Vector3.ZERO
	for i in range(mini(spans.size(), seg_rots.size())):
		var seg := wing.get_node_or_null("WingSegment_%d" % i) as Node3D
		if seg == null:
			continue
		seg.position = pos
		seg.rotation = seg_rots[i]
		pos += seg.basis * Vector3(side * float(spans[i]) * 0.95, 0.0, 0.0)
	var tip := wing.get_node_or_null("Primaries") as Node3D
	if tip != null:
		tip.position = pos
		var last := WING_SEGMENTS - 1
		var tip_sy_delta := lerpf(lerpf(0.0, float(WING_DIVE_SWEEPS[last]) - float(WING_OPEN_SWEEPS[last]), _pitch_wing_closure),
			float(WING_FOLD_SWEEPS[last]) - float(WING_OPEN_SWEEPS[last]), fold)
		var last_rot: Vector3 = seg_rots[seg_rots.size() - 1]
		tip.rotation = Vector3(last_rot.x * 0.7, -side * tip_sy_delta, last_rot.z * 0.7)


## Preset motore da un tasto: 1..9 -> 0.1..0.9, 0 -> 1.0 (riga principale e tastierino),
## '\\' -> 0.0 (KEY_BACKSLASH o unicode 92, anche su layout italiano). -1.0 per gli altri tasti.
static func throttle_preset_from_key(keycode: int, physical_keycode: int = 0, unicode: int = 0) -> float:
	if keycode == KEY_BACKSLASH or physical_keycode == KEY_BACKSLASH or unicode == 92:
		return 0.0
	for code in [keycode, physical_keycode]:
		if code >= KEY_1 and code <= KEY_9:
			return float(code - KEY_1 + 1) * 0.1
		if code == KEY_0 or code == KEY_KP_0:
			return 1.0
		if code >= KEY_KP_1 and code <= KEY_KP_9:
			return float(code - KEY_KP_1 + 1) * 0.1
	return -1.0


## Spinta effettiva: il massimo tra preset persistente e impulso Shift, zero senza energia.
static func effective_thrust_ratio(preset: float, boost_action: float, can_thrust: bool) -> float:
	if not can_thrust:
		return 0.0
	return clampf(maxf(clampf(_finite(preset), 0.0, 1.0), clampf(_finite(boost_action), 0.0, 1.0)), 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if state != FlightState.FLYING:
		return
	if is_inside_tree() and get_tree().paused:
		return
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	var preset := throttle_preset_from_key(k.keycode, k.physical_keycode, k.unicode)
	if preset >= 0.0:
		throttle_preset = preset
		if is_inside_tree():
			get_viewport().set_input_as_handled()


static func _finite(v: Variant) -> float:
	var f := float(v) if (v is float or v is int) else 0.0
	return 0.0 if (is_nan(f) or is_inf(f)) else f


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


func _box(box_size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = box_size
	return m


func _sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m


func _cylinder(radius: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = 12
	return m


func _mat(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _brass_mat() -> StandardMaterial3D:
	return _mat(BRASS_COLOR, 0.32, 0.85)


func _copper_mat() -> StandardMaterial3D:
	return _mat(COPPER_COLOR, 0.38, 0.8)


func _iron_mat() -> StandardMaterial3D:
	return _mat(IRON_COLOR, 0.55, 0.65)
