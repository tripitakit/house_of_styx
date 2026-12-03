class_name FlightPhysics
extends RefCounted
## Aerodinamica del wing-kit motorizzato nell'atmosfera di Venere.
##
## Tutte le "forze" sono accelerazioni (m/s^2) per un pilota di massa unitaria.
## Portanza, resistenza e spinta del propulsore intubato dipendono dalla densita' rho.
## Sopra ~64 km (rho < 0.25 kg/m^3) scatta lo stallo da rarefazione: ne' ali ne' motore
## possono sostenere la quota e il pilota ricade verso strati piu' densi.

const VENUS_GRAVITY: float = 8.87               # m/s^2 (0.904 g)
const REF_DENSITY_KG_M3: float = 1.225          # densita' di riferimento ~1 bar
const RAREFACTION_DENSITY_THRESHOLD: float = 0.25 # sotto questa soglia: stallo da rarefazione
const BALLOON_EQUILIBRIUM_ALT_KM: float = 53.0  # quota neutra del pallone di sicurezza

const MAX_SPEED: float = 75.0
const MAX_DT: float = 0.1
const WIND_DRIFT_SCALE: float = 0.12

const DENSITY_FACTOR_MIN: float = 0.04
const DENSITY_FACTOR_MAX: float = 2.2

## Portanza: a = LIFT_COEFF * rho * v_forward^2 (volo livellato a ~30 m/s a 52 km).
const LIFT_COEFF: float = 0.0075
const MAX_LIFT_ACCEL: float = 14.2

## Spinta del propulsore intubato: a = THRUST_MAX_ACCEL * input * clamp(rho / 0.55, 0.08, 1.15).
const THRUST_MAX_ACCEL: float = 12.0
const THRUST_DENSITY_REF: float = 0.55
const THRUST_FACTOR_MIN: float = 0.08
const THRUST_FACTOR_MAX: float = 1.15

## Resistenza: quadratica in rho * |v_air| + piccola componente lineare.
const DRAG_COEFF: float = 0.0029
const BASE_LINEAR_DRAG: float = 0.02

## Allineamento aerodinamico della velocita' al muso (effetto "banderuola" delle ali).
const ALIGN_RATE: float = 1.6

## Pallone di sicurezza.
const BALLOON_LIFT_GAIN: float = 0.6            # m/s^2 per km di scarto * densita'
const BALLOON_DENSITY_MIN: float = 0.3
const BALLOON_DENSITY_MAX: float = 2.0
const BALLOON_MAX_BUOYANCY: float = 26.6        # ~3 g
const BALLOON_DRAG: float = 0.9

## Stallo da rarefazione.
const STALL_SUPPORT_RATIO: float = 0.6          # max frazione di g sostenibile da ali + motore
const STALL_MIN_SINK_ACCEL: float = 2.2         # caduta minima garantita (m/s^2)

## Turbolenza deterministica (somma di sinusoidi, niente casualita').
const TURBULENCE_ACCEL: float = 1.6

var turbulence_enabled: bool = true
var _time: float = 0.0


func compute_step(
	velocity: Vector3,
	basis: Basis,
	atmo: Dictionary,
	thrust_input: float,
	balloon_active: bool,
	dt: float
) -> Dictionary:
	var v := _sanitize_vector(velocity)
	var h := 0.0 if is_nan(dt) else clampf(dt, 0.0, MAX_DT)

	var rho := maxf(_get_float(atmo, "density_kg_m3", REF_DENSITY_KG_M3), 0.0)
	var alt := _get_float(atmo, "alt_km", BALLOON_EQUILIBRIUM_ALT_KM)
	var wind_speed := _get_float(atmo, "wind_speed_ms", 0.0)
	var acid := clampf(_get_float(atmo, "acid_intensity", 0.0), 0.0, 1.0)
	var throttle := 0.0 if is_nan(thrust_input) else clampf(thrust_input, 0.0, 1.0)

	var stalled := rho < RAREFACTION_DENSITY_THRESHOLD
	var density_factor := clampf(rho / REF_DENSITY_KG_M3, DENSITY_FACTOR_MIN, DENSITY_FACTOR_MAX)

	var fwd := -basis.z
	fwd = Vector3.FORWARD if fwd.length_squared() < 0.000001 else fwd.normalized()
	var up := basis.y
	up = Vector3.UP if up.length_squared() < 0.000001 else up.normalized()

	var wind := Vector3(wind_speed * WIND_DRIFT_SCALE, 0.0, 0.0)
	var v_air := v - wind
	var airspeed := v_air.length()
	var forward_speed := maxf(v_air.dot(fwd), 0.0)

	# Portanza alare lungo basis.y.
	var lift := minf(LIFT_COEFF * rho * forward_speed * forward_speed, MAX_LIFT_ACCEL)
	if stalled:
		var r := rho / RAREFACTION_DENSITY_THRESHOLD
		lift *= r * r

	# Spinta del propulsore intubato.
	var thrust_factor := clampf(rho / THRUST_DENSITY_REF, THRUST_FACTOR_MIN, THRUST_FACTOR_MAX)
	var thrust := THRUST_MAX_ACCEL * throttle * thrust_factor

	# Spinta aerostatica del pallone di sicurezza.
	var buoyancy := 0.0
	if balloon_active:
		buoyancy = compute_buoyancy(alt, rho)

	var result := {
		"velocity": v,
		"lift_force": lift,
		"thrust_force": thrust,
		"buoyancy_force": buoyancy,
		"is_stalled_rarefaction": stalled,
		"airspeed": airspeed,
		"density_factor": density_factor,
		"turbulence": 0.0,
	}
	if h <= 0.0:
		return result

	var aero := up * lift + fwd * thrust
	if stalled:
		# Ali e motore non riescono a sostenere la quota: limita il contributo verticale.
		var max_support := STALL_SUPPORT_RATIO * VENUS_GRAVITY
		if aero.y > max_support:
			aero.y = max_support

	var acc := aero + Vector3.UP * (buoyancy - VENUS_GRAVITY)
	acc -= v_air * (DRAG_COEFF * rho * airspeed + BASE_LINEAR_DRAG)
	if balloon_active:
		acc -= v_air * BALLOON_DRAG

	var turbulence := 0.0
	if turbulence_enabled:
		_time += h
		var shear := clampf((alt - 56.0) / 8.0, 0.0, 1.0)
		turbulence = TURBULENCE_ACCEL * (0.15 + 0.6 * acid + 0.4 * shear)
		acc += Vector3(
			sin(_time * 1.7) + 0.5 * sin(_time * 4.3 + 1.1),
			sin(_time * 2.3 + 0.7) + 0.5 * sin(_time * 5.9 + 2.3),
			sin(_time * 1.3 + 2.1) + 0.5 * sin(_time * 3.7 + 0.4)
		) * (turbulence / 1.5)
	result["turbulence"] = turbulence

	var new_v := v + acc * h

	# Allineamento aerodinamico: le ali orientano la velocita' relativa all'aria verso il muso.
	var new_air := new_v - wind
	var air_speed_new := new_air.length()
	if air_speed_new > 1.0 and new_air.dot(fwd) > 0.0:
		var t := clampf(ALIGN_RATE * density_factor * h, 0.0, 1.0)
		if stalled:
			t *= rho / RAREFACTION_DENSITY_THRESHOLD
		var aligned := new_air.lerp(fwd * air_speed_new, t)
		if aligned.length_squared() > 0.000001:
			new_air = aligned.normalized() * air_speed_new
		new_v = new_air + wind

	if stalled:
		# Garanzia fisica: in rarefazione la velocita' verticale non puo' crescere.
		new_v.y = minf(new_v.y, v.y - STALL_MIN_SINK_ACCEL * h)

	if new_v.length() > MAX_SPEED:
		new_v = new_v.normalized() * MAX_SPEED

	result["velocity"] = _sanitize_vector(new_v)
	return result


static func compute_buoyancy(alt_km: float, rho: float) -> float:
	if is_nan(alt_km) or is_nan(rho):
		return 0.0
	var rho_k := clampf(rho, BALLOON_DENSITY_MIN, BALLOON_DENSITY_MAX)
	var b := VENUS_GRAVITY + BALLOON_LIFT_GAIN * (BALLOON_EQUILIBRIUM_ALT_KM - alt_km) * rho_k
	return clampf(b, 0.0, BALLOON_MAX_BUOYANCY)


static func _sanitize_vector(v: Vector3) -> Vector3:
	if is_nan(v.x) or is_nan(v.y) or is_nan(v.z) or is_inf(v.x) or is_inf(v.y) or is_inf(v.z):
		return Vector3.ZERO
	return v


static func _get_float(d: Dictionary, key: String, fallback: float) -> float:
	var val: Variant = d.get(key, fallback)
	if val is float or val is int:
		var f := float(val)
		return fallback if is_nan(f) or is_inf(f) else f
	return fallback
