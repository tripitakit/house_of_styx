class_name PilotAnimator
extends RefCounted
## Macchina a stati deterministica delle pose del pilota: in piedi sul pad (STANDING),
## salto al decollo (LAUNCHING), volo prono (FLYING) e atterraggio con flare (LANDING).
##
## Ogni canale della posa e' una curva a keyframe interpolata con smoothstep: continua,
## liscia e riproducibile. Le tabelle LAUNCH_KEYS / LANDING_KEYS sono scritte come
## letterali numerici (leggibili anche dalla replica Python dei test).

enum Pose { STANDING, LAUNCHING, FLYING, LANDING }

const LAUNCH_DURATION_S: float = 0.65
const LANDING_DURATION_S: float = 0.60
const STANDING_BODY_PITCH: float = PI * 0.5   # +90 gradi attorno a +X: testa verso +Y, piedi verso -Y, schiena verso +Z
const STANDING_BODY_Y: float = 0.75           # stivali sulla superficie del pad (DOCK_HEIGHT = 1.4)
const CROUCH_DIP_M: float = 0.30              # abbassamento del baricentro in accovacciamento
const LEAP_BOOST_M: float = 0.45              # slancio verticale visivo del salto dal pad

## Posa in piedi (respiro escluso).
const STANDING_LEG_BEND: float = 0.05
const STANDING_LEG_SPREAD: float = 0.10
const BREATH_AMPLITUDE_M: float = 0.025
const BREATH_SPEED: float = 2.2
## Dissolvenza quando un'animazione ne interrompe un'altra a meta'.
const BLEND_TIME_S: float = 0.12

const CHANNELS: Array = ["body_pitch", "body_y_offset", "leg_bend", "leg_spread", "arm_pitch", "wing_fold", "wing_flare"]

## Salto dal pad: carica (0..0.28), spinta (0.28..0.62), assestamento prono (0.62..1).
## body_y_offset: 0.75 -> 0.45 (0.75 - CROUCH_DIP_M) -> 1.20 (0.75 + LEAP_BOOST_M) -> 0.
const LAUNCH_KEYS: Dictionary = {
	"body_pitch": [[0.0, 1.5707963267948966], [0.28, 1.15], [0.62, 0.25], [1.0, 0.0]],
	"body_y_offset": [[0.0, 0.75], [0.28, 0.45], [0.47, 1.2], [0.62, 0.95], [1.0, 0.0]],
	"leg_bend": [[0.0, 0.05], [0.28, 0.62], [0.5, 0.0], [1.0, 0.0]],
	"leg_spread": [[0.0, 0.1], [0.28, 0.14], [0.62, 0.04], [1.0, 0.0]],
	"arm_pitch": [[0.0, 0.0], [0.28, -0.7], [0.55, 1.0], [0.78, 0.3], [1.0, 0.0]],
	"wing_fold": [[0.0, 1.0], [0.28, 0.65], [0.5, 0.05], [0.62, 0.05], [1.0, 0.0]],
	"wing_flare": [[0.0, 0.0], [1.0, 0.0]],
}

## Atterraggio: richiamata/flare (0..0.42), impatto e ammortizzazione (0.42..0.72),
## ritorno in piedi (0.72..1). body_y_offset: 0 -> 1.0 (0.75 + 0.25) -> 0.47 -> 0.75.
const LANDING_KEYS: Dictionary = {
	"body_pitch": [[0.0, 0.0], [0.42, 1.5707963267948966], [0.58, 1.25], [0.72, 1.35], [1.0, 1.5707963267948966]],
	"body_y_offset": [[0.0, 0.0], [0.42, 1.0], [0.58, 0.47], [0.72, 0.5], [1.0, 0.75]],
	"leg_bend": [[0.0, 0.0], [0.42, 0.3], [0.58, 0.7], [0.72, 0.62], [1.0, 0.05]],
	"leg_spread": [[0.0, 0.0], [0.42, 0.08], [0.58, 0.16], [1.0, 0.1]],
	"arm_pitch": [[0.0, 0.0], [0.42, 0.4], [0.58, 0.9], [0.72, 0.6], [1.0, 0.0]],
	"wing_fold": [[0.0, 0.0], [0.42, 0.1], [0.72, 0.8], [1.0, 1.0]],
	"wing_flare": [[0.0, 0.0], [0.3, 0.85], [0.42, 0.8], [0.72, 0.0], [1.0, 0.0]],
}

var pose: int = Pose.STANDING
var progress: float = 1.0
var idle_time: float = 0.0

var _blend_from: Dictionary = {}
var _blend_left: float = 0.0


func reset_standing() -> void:
	pose = Pose.STANDING
	progress = 1.0
	idle_time = 0.0
	_blend_left = 0.0


func start_launch() -> void:
	_begin(Pose.LAUNCHING)


func start_landing() -> void:
	_begin(Pose.LANDING)


func set_flying() -> void:
	pose = Pose.FLYING
	progress = 1.0
	_blend_left = 0.0


func is_animating() -> bool:
	return pose == Pose.LAUNCHING or pose == Pose.LANDING


func step(dt: float) -> Dictionary:
	if not (is_nan(dt) or is_inf(dt)) and dt > 0.0:
		idle_time += dt
		if pose == Pose.LAUNCHING:
			progress += dt / LAUNCH_DURATION_S
			if progress >= 1.0:
				pose = Pose.FLYING
				progress = 1.0
		elif pose == Pose.LANDING:
			progress += dt / LANDING_DURATION_S
			if progress >= 1.0:
				pose = Pose.STANDING
				progress = 1.0
				idle_time = 0.0
		if _blend_left > 0.0:
			_blend_left = maxf(_blend_left - dt, 0.0)
	var result := evaluate_pose(pose, progress, idle_time)
	if _blend_left > 0.0 and not _blend_from.is_empty():
		var w := _blend_left / BLEND_TIME_S
		for key in CHANNELS:
			result[key] = lerpf(float(result[key]), float(_blend_from[key]), w)
		result["helmet_pitch"] = -float(result["body_pitch"])
	return result


## Posa pura per (stato, avanzamento, tempo di idle). p viene clampato in [0, 1].
static func evaluate_pose(pose_value: int, p: float, t_idle: float = 0.0) -> Dictionary:
	var q := 1.0 if is_nan(p) else clampf(p, 0.0, 1.0)
	var idle := 0.0 if (is_nan(t_idle) or is_inf(t_idle)) else t_idle
	var out := {"pose": pose_value, "progress": q}
	match pose_value:
		Pose.LAUNCHING:
			for key in CHANNELS:
				out[key] = sample_curve(LAUNCH_KEYS[key], q)
		Pose.LANDING:
			for key in CHANNELS:
				out[key] = sample_curve(LANDING_KEYS[key], q)
		Pose.FLYING:
			for key in CHANNELS:
				out[key] = 0.0
		_:
			out["pose"] = Pose.STANDING
			out["body_pitch"] = STANDING_BODY_PITCH
			out["body_y_offset"] = STANDING_BODY_Y + sin(idle * BREATH_SPEED) * BREATH_AMPLITUDE_M
			out["leg_bend"] = STANDING_LEG_BEND
			out["leg_spread"] = STANDING_LEG_SPREAD
			out["arm_pitch"] = 0.0
			out["wing_fold"] = 1.0
			out["wing_flare"] = 0.0
	# Contro-rotazione del casco: la visiera argentata guarda sempre avanti (-Z).
	out["helmet_pitch"] = -float(out["body_pitch"])
	return out


## Interpolazione smoothstep tra keyframe [[p, valore], ...] ordinati per p.
static func sample_curve(keys: Array, p: float) -> float:
	if keys.is_empty():
		return 0.0
	var q := 0.0 if is_nan(p) else clampf(p, 0.0, 1.0)
	var first: Array = keys[0]
	if q <= float(first[0]):
		return float(first[1])
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		var pa := float(a[0])
		var pb := float(b[0])
		if q <= pb:
			var span := pb - pa
			var t := 1.0 if span <= 0.000001 else (q - pa) / span
			var s := t * t * (3.0 - 2.0 * t)
			return lerpf(float(a[1]), float(b[1]), s)
	var last: Array = keys[keys.size() - 1]
	return float(last[1])


static func pose_name(value: int) -> String:
	match value:
		Pose.LAUNCHING:
			return "LAUNCHING"
		Pose.FLYING:
			return "FLYING"
		Pose.LANDING:
			return "LANDING"
		_:
			return "STANDING"


## Avvia un'animazione; se ne interrompe un'altra a meta', fa una breve dissolvenza.
func _begin(new_pose: int) -> void:
	if is_animating() and progress < 1.0:
		_blend_from = evaluate_pose(pose, progress, idle_time)
		_blend_left = BLEND_TIME_S
	else:
		_blend_left = 0.0
	pose = new_pose
	progress = 0.0
