class_name ChaseCamera
extends Camera3D
## Telecamera del pilota con due modalita' (tasto V, azione toggle_camera):
## - terza persona: offset elastico dietro al pilota, FOV dinamico con la velocita' e
##   micro-tremolio da turbolenza, surriscaldamento e stallo;
## - prima persona: ancorata agli occhi nel casco, segue l'assetto 3D completo (anche a
##   +-90 gradi e in rollio) con micro-scossa angolare e FOV piu' ampio.

enum CameraMode { THIRD_PERSON, FIRST_PERSON }

signal mode_changed(new_mode: int)

## Ampiezza angolare (rad) della micro-scossa in prima persona per unita' di scossa.
const FIRST_PERSON_SHAKE_ANGLE: float = 0.014

@export var distance: float = 11.0
@export var height: float = 3.4
@export var look_ahead: float = 8.0
@export var follow_stiffness: float = 4.5
@export var rotation_stiffness: float = 6.0
@export var base_fov: float = 68.0
@export var max_fov: float = 92.0
@export var fov_speed_ref: float = 75.0
@export var first_person_base_fov: float = 76.0
@export var first_person_max_fov: float = 98.0

var target: Node3D = null
var camera_mode: int = CameraMode.THIRD_PERSON

## Scossa impulsiva da urto: picco massimo e decadimento esponenziale (1/s).
const IMPACT_SHAKE_MAX: float = 0.65
const IMPACT_SHAKE_DECAY: float = 6.5

var _shake_strength: float = 0.0
## Scossa da urto corrente: sale con add_impact_shake, decade in _process.
var _impact_shake: float = 0.0
var _shake_time: float = 0.0
## Direzione orizzontale del muso: aggiornata solo se il pilota non e' in verticale.
var _flat_heading: Vector3 = Vector3.FORWARD
## Direzione di inseguimento = _flat_heading + parte del beccheggio (mai accumulata).
var _heading: Vector3 = Vector3.FORWARD
var _speed: float = 0.0


func _ready() -> void:
	top_level = true
	fov = base_fov
	near = 0.2
	far = 6000.0
	current = true


func set_target(node: Node3D) -> void:
	target = node
	if target != null:
		if target.has_method("set_first_person_view"):
			target.call("set_first_person_view", is_first_person())
		snap_to_target()


func is_first_person() -> bool:
	return camera_mode == CameraMode.FIRST_PERSON


func set_camera_mode(mode: int) -> void:
	camera_mode = CameraMode.FIRST_PERSON if mode == CameraMode.FIRST_PERSON else CameraMode.THIRD_PERSON
	if target != null and is_instance_valid(target) and target.has_method("set_first_person_view"):
		target.call("set_first_person_view", is_first_person())
	if target != null and is_instance_valid(target):
		snap_to_target()
	mode_changed.emit(camera_mode)


func toggle_camera_mode() -> int:
	set_camera_mode(CameraMode.FIRST_PERSON if camera_mode == CameraMode.THIRD_PERSON else CameraMode.THIRD_PERSON)
	return camera_mode


func _unhandled_input(event: InputEvent) -> void:
	if is_inside_tree() and get_tree().paused:
		return
	var pressed := false
	if InputMap.has_action("toggle_camera") and event.is_action_pressed("toggle_camera", false):
		pressed = true
	elif event is InputEventKey:
		var k := event as InputEventKey
		pressed = k.pressed and not k.echo and (k.keycode == KEY_V or k.physical_keycode == KEY_V)
	if not pressed:
		return
	toggle_camera_mode()
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func snap_to_target() -> void:
	if target == null or not is_instance_valid(target):
		return
	_update_heading()
	if is_first_person():
		var fp := _first_person_xform()
		global_position = fp.origin
		global_transform.basis = first_person_basis(fp.basis, 0.0, 0.0, 0.0)
		return
	global_position = _desired_position()
	global_transform.basis = safe_looking_basis(_look_point() - global_position, global_transform.basis)


## Occhi del pilota (fallback: trasformata del pilota stesso).
func _first_person_xform() -> Transform3D:
	if target.has_method("get_first_person_transform"):
		var fp: Variant = target.call("get_first_person_transform")
		if fp is Transform3D and (fp as Transform3D).is_finite():
			return fp
	return target.global_transform


## Basis degli occhi + micro-rotazione di scossa (yaw sx, pitch sy), sempre ortonormale.
static func first_person_basis(eye_basis: Basis, shake_amp: float, sx: float, sy: float) -> Basis:
	var base := Basis.IDENTITY
	if eye_basis.is_finite() and absf(eye_basis.determinant()) > 0.000001:
		base = eye_basis.orthonormalized()
		if not base.is_finite():
			base = Basis.IDENTITY
	var amp := 0.0 if (is_nan(shake_amp) or is_inf(shake_amp)) else shake_amp
	var ax := 0.0 if (is_nan(sx) or is_inf(sx)) else sx * amp
	var ay := 0.0 if (is_nan(sy) or is_inf(sy)) else sy * amp
	var b := (base * Basis(Vector3.UP, ax) * Basis(Vector3.RIGHT, ay)).orthonormalized()
	return b if b.is_finite() else base


## Aggiornato dal main con la telemetria del pilota.
func update_from_telemetry(data: Dictionary) -> void:
	_speed = float(data.get("ground_speed", 0.0))
	var turbulence := float(data.get("turbulence", 0.0))
	var heat := float(data.get("suit_heat", 0.0))
	var stalled := bool(data.get("stalled", false))
	var shake := turbulence * 0.05
	if heat > 60.0:
		shake += (heat - 60.0) / 40.0 * 0.12
	if stalled:
		shake += 0.08
	_shake_strength = clampf(shake, 0.0, 0.35)


## Colpo sulla camera per un urto: severita' [0, 1], picco fino a IMPACT_SHAKE_MAX.
func add_impact_shake(severity: float) -> void:
	if is_nan(severity) or is_inf(severity) or severity <= 0.0:
		return
	_impact_shake = maxf(_impact_shake, IMPACT_SHAKE_MAX * clampf(severity, 0.0, 1.0))


func get_impact_shake() -> float:
	return _impact_shake


## FOV verso cui tende la camera nella modalita' corrente.
func target_fov_for_speed(speed: float) -> float:
	var k := clampf(speed / fov_speed_ref, 0.0, 1.0) if not (is_nan(speed) or is_inf(speed)) else 0.0
	if is_first_person():
		return lerpf(first_person_base_fov, first_person_max_fov, k)
	return lerpf(base_fov, max_fov, k)


func _process(delta: float) -> void:
	if is_nan(delta) or is_inf(delta) or delta < 0.0:
		return
	_impact_shake *= exp(-IMPACT_SHAKE_DECAY * delta)
	if _impact_shake < 0.001:
		_impact_shake = 0.0
	if target == null or not is_instance_valid(target):
		return
	_shake_time += delta
	_update_heading()
	var speed_k := clampf(_speed / fov_speed_ref, 0.0, 1.0) if not (is_nan(_speed) or is_inf(_speed)) else 0.0
	if is_first_person():
		var fp := _first_person_xform()
		global_position = fp.origin
		var sx := sin(_shake_time * 23.0) + 0.5 * sin(_shake_time * 41.0 + 1.3)
		var sy := sin(_shake_time * 19.0 + 0.7) + 0.5 * sin(_shake_time * 37.0 + 2.1)
		global_transform.basis = first_person_basis(fp.basis, FIRST_PERSON_SHAKE_ANGLE * (_shake_strength + _impact_shake), sx, sy)
		var fp_fov := lerpf(first_person_base_fov, first_person_max_fov, speed_k)
		fov = lerpf(fov, fp_fov, clampf(delta * 2.5, 0.0, 1.0))
		return
	var desired := _desired_position()
	var k := 1.0 - exp(-follow_stiffness * delta)
	global_position = global_position.lerp(desired, k)

	var shake_offset := Vector3(
		sin(_shake_time * 23.0) + 0.5 * sin(_shake_time * 41.0 + 1.3),
		sin(_shake_time * 19.0 + 0.7) + 0.5 * sin(_shake_time * 37.0 + 2.1),
		0.0
	) * (_shake_strength + _impact_shake)
	var look_target := _look_point() + shake_offset

	var desired_basis := safe_looking_basis(look_target - global_position, global_transform.basis)
	var r := 1.0 - exp(-rotation_stiffness * delta)
	global_transform.basis = global_transform.basis.slerp(desired_basis, r).orthonormalized()

	var target_fov := lerpf(base_fov, max_fov, speed_k)
	fov = lerpf(fov, target_fov, clampf(delta * 2.5, 0.0, 1.0))


func _update_heading() -> void:
	var fwd := -target.global_transform.basis.z
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	if flat.length_squared() > 0.01:
		_flat_heading = flat.normalized()
	# Segue in parte anche il beccheggio, senza capovolgersi: si riparte sempre da
	# _flat_heading, quindi _heading non puo' convergere verso UP/DOWN.
	var pitch := clampf(fwd.y, -0.6, 0.6)
	_heading = (_flat_heading + Vector3.UP * pitch * 0.5).normalized()


func get_heading() -> Vector3:
	return _heading


## Basis.looking_at protetto: con direzione nulla o quasi parallela a UP
## restituisce `fallback` invece di generare un errore runtime.
static func safe_looking_basis(direction: Vector3, fallback: Basis) -> Basis:
	if direction.length_squared() < 0.0001:
		return fallback
	var dir := direction.normalized()
	if absf(dir.dot(Vector3.UP)) > 0.99:
		return fallback
	return Basis.looking_at(dir, Vector3.UP)


func _desired_position() -> Vector3:
	return target.global_position - _heading * distance + Vector3.UP * height


func _look_point() -> Vector3:
	return target.global_position + _heading * look_ahead
