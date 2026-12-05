class_name ChaseCamera
extends Camera3D
## Telecamera in terza persona: offset elastico dietro al pilota, FOV dinamico con la
## velocita' e micro-tremolio da turbolenza, surriscaldamento e stallo.

@export var distance: float = 11.0
@export var height: float = 3.4
@export var look_ahead: float = 8.0
@export var follow_stiffness: float = 4.5
@export var rotation_stiffness: float = 6.0
@export var base_fov: float = 68.0
@export var max_fov: float = 92.0
@export var fov_speed_ref: float = 75.0

var target: Node3D = null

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
		snap_to_target()


func snap_to_target() -> void:
	if target == null:
		return
	_update_heading()
	global_position = _desired_position()
	global_transform.basis = safe_looking_basis(_look_point() - global_position, global_transform.basis)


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

	var target_fov := lerpf(base_fov, max_fov, clampf(_speed / fov_speed_ref, 0.0, 1.0))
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
