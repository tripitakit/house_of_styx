class_name FlightPhysics
extends RefCounted
## Aerodinamica del wing-kit motorizzato nell'atmosfera di Venere.
##
## Tutte le "forze" sono accelerazioni (m/s^2) per un pilota di massa unitaria.
## Modello a conservazione dell'energia: la portanza e' sempre perpendicolare alla
## velocita' relativa all'aria (non aggiunge ne' toglie energia cinetica), la resistenza
## e' opposta al flusso e la spinta del flatpack resta sotto la gravita' (T/W < 1).
## Cabrare converte velocita' in quota; oltre STALL_AOA_RAD l'ala stalla.
## Sopra ~64 km (rho < 0.25 kg/m^3) scatta lo stallo da rarefazione: ne' ali ne' motore
## possono sostenere la quota e il pilota ricade verso strati piu' densi.

## Smorzamento laterale residuo (tronchi d'ala e corpo) con le ali spezzate.
const BROKEN_WING_SIDE_DRAG_FACTOR: float = 0.25
const VENUS_GRAVITY: float = 8.87               # m/s^2 (0.904 g)
const REF_DENSITY_KG_M3: float = 1.225          # densita' di riferimento ~1 bar
const RAREFACTION_DENSITY_THRESHOLD: float = 0.25 # sotto questa soglia: stallo da rarefazione
const BALLOON_EQUILIBRIUM_ALT_KM: float = 53.0  # quota neutra del pallone di sicurezza

const MAX_SPEED: float = 75.0
const MAX_DT: float = 0.1
const WIND_DRIFT_SCALE: float = 0.12

const DENSITY_FACTOR_MIN: float = 0.04
const DENSITY_FACTOR_MAX: float = 2.2

## Carico alare S/m (~3.4 m^2 per ~95 kg di pilota + tuta + flatpack).
const WING_AREA_OVER_MASS: float = 0.036
## Polare: CL(aoa) lineare fino allo stallo, CD = CD0 + k * CL^2 (+ extra in stallo).
const CL_ZERO: float = 0.38                     # portanza a aoa 0 (volo livellato ~30 m/s a 52 km)
const CL_SLOPE: float = 3.2                     # pendenza per radiante di aoa
const CL_MAX: float = 1.45                      # picco prima dello stallo
const STALL_AOA_RAD: float = 0.34               # ~19.5 gradi: soglia dello stallo aerodinamico
const STALL_BLEND_RAD: float = 0.45             # ampiezza della transizione verso lo stallo profondo
const CD_ZERO: float = 0.07                     # resistenza parassita (tuta + flatpack + profilo)
const INDUCED_DRAG_K: float = 0.072             # resistenza indotta k * CL^2
const STALL_DRAG_EXTRA: float = 0.42            # resistenza aggiuntiva in stallo profondo
const SIDE_DRAG_COEFF: float = 0.45             # smorzamento dello scivolamento laterale (dissipativo)
const MAX_LIFT_ACCEL: float = 16.0              # tetto numerico anti-esplosione
const BASE_LINEAR_DRAG: float = 0.015
## Sotto questa velocita' di avanzamento l'ala non porta piu' (stallo per bassa velocita').
const STALL_MIN_FORWARD_SPEED: float = 9.0

## Propulsore flatpack: a = THRUST_MAX_ACCEL * input * clamp(rho / 0.45, 0.08, 1.15).
## Massimo 4.5 * 1.15 = 5.175 m/s^2 (~0.58 g): salita agevole fino a 61.5 km (~42 s), mai razzo.
const THRUST_MAX_ACCEL: float = 4.5
const THRUST_DENSITY_REF: float = 0.45
const THRUST_FACTOR_MIN: float = 0.08
const THRUST_FACTOR_MAX: float = 1.15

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

## Correnti meteo (WeatherSystem): accoppiamento convettivo verticale e trascinamento orizzontale.
const CONVECTIVE_COUPLE: float = 0.75
const CONVECTIVE_DENSITY_MIN: float = 0.25
const CONVECTIVE_DENSITY_MAX: float = 1.6
const FLOW_DRAG_COUPLE: float = 0.35

var turbulence_enabled: bool = true
var _time: float = 0.0


## Fattore [0, 1] della portanza in base all'integrita' delle ali; non finito -> 1 (ali sane).
static func wing_lift_scale(wing_integrity_ratio: float) -> float:
	if is_nan(wing_integrity_ratio) or is_inf(wing_integrity_ratio):
		return 1.0
	return clampf(wing_integrity_ratio, 0.0, 1.0)


func compute_step(
	velocity: Vector3,
	basis: Basis,
	atmo: Dictionary,
	thrust_input: float,
	balloon_active: bool,
	dt: float,
	extra_wind: Vector3 = Vector3.ZERO,
	wing_integrity_ratio: float = 1.0
) -> Dictionary:
	var v := _sanitize_vector(velocity)
	# Vortici, updraft e downdraft di WeatherSystem (ZERO = comportamento baseline identico).
	var flow := _sanitize_vector(extra_wind)
	var h := 0.0 if is_nan(dt) else clampf(dt, 0.0, MAX_DT)

	var rho := maxf(_get_float(atmo, "density_kg_m3", REF_DENSITY_KG_M3), 0.0)
	var alt := _get_float(atmo, "alt_km", BALLOON_EQUILIBRIUM_ALT_KM)
	var wind_speed := _get_float(atmo, "wind_speed_ms", 0.0)
	var acid := clampf(_get_float(atmo, "acid_intensity", 0.0), 0.0, 1.0)
	var throttle := 0.0 if is_nan(thrust_input) else clampf(thrust_input, 0.0, 1.0)
	# Ali danneggiate: portanza e smorzamento laterale in proporzione; spezzate = zero portanza.
	var wing_k := wing_lift_scale(wing_integrity_ratio)

	var stalled := rho < RAREFACTION_DENSITY_THRESHOLD
	var density_factor := clampf(rho / REF_DENSITY_KG_M3, DENSITY_FACTOR_MIN, DENSITY_FACTOR_MAX)

	var fwd := _axis_or(-basis.z, Vector3.FORWARD)
	var up := _axis_or(basis.y, Vector3.UP)
	var right := _axis_or(basis.x, Vector3.RIGHT)

	var wind := Vector3(wind_speed * WIND_DRIFT_SCALE + flow.x, 0.0, flow.z)
	var v_air := v - wind
	var airspeed := v_air.length()
	var v_fwd := v_air.dot(fwd)
	var v_up := v_air.dot(up)
	var v_side := v_air.dot(right)

	# Angolo d'attacco: positivo quando il muso sta sopra la traiettoria relativa all'aria.
	var aoa := 0.0
	if airspeed > 0.5:
		aoa = atan2(-v_up, maxf(v_fwd, 0.5))
	var coeffs := lift_drag_coeffs(aoa)
	var is_stalled_aoa := (not stalled) and wing_k > 0.0 and airspeed > 1.0 and (
		absf(aoa) > STALL_AOA_RAD or (v_fwd < STALL_MIN_FORWARD_SPEED and airspeed > 2.0))

	# Pressione dinamica per unita' di massa.
	var q_m := 0.5 * rho * airspeed * airspeed * WING_AREA_OVER_MASS
	var lift := clampf(q_m * coeffs.x, -MAX_LIFT_ACCEL, MAX_LIFT_ACCEL)
	if stalled:
		var r := rho / RAREFACTION_DENSITY_THRESHOLD
		lift *= r * r
	lift *= wing_k

	# Spinta del propulsore flatpack.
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
		"weather_wind": flow,
		"aoa_deg": rad_to_deg(aoa),
		"is_stalled_aoa": is_stalled_aoa,
		"wing_lift_scale": wing_k,
	}
	if h <= 0.0:
		return result

	# Portanza perpendicolare a v_air (lift_dir . v_air == 0): nessuna energia creata.
	var lift_dir := right.cross(v_air)
	lift_dir = lift_dir.normalized() if lift_dir.length_squared() > 0.0001 else up
	var aero := lift_dir * lift + fwd * thrust
	if stalled:
		# Ali e motore non riescono a sostenere la quota: limita il contributo verticale.
		var max_support := STALL_SUPPORT_RATIO * VENUS_GRAVITY
		if aero.y > max_support:
			aero.y = max_support

	# Resistenza opposta al flusso + smorzamento dello scivolamento laterale (solo dissipativi).
	var drag_vec := -v_air * BASE_LINEAR_DRAG
	if airspeed > 0.001:
		drag_vec -= v_air / airspeed * (q_m * coeffs.y)
	var side_drag := -right * (v_side * SIDE_DRAG_COEFF * rho * WING_AREA_OVER_MASS * maxf(airspeed, 2.0))
	side_drag *= lerpf(BROKEN_WING_SIDE_DRAG_FACTOR, 1.0, wing_k)

	var acc := aero + drag_vec + side_drag + Vector3.UP * (buoyancy - VENUS_GRAVITY)
	if balloon_active:
		acc -= v_air * BALLOON_DRAG

	# Correnti meteo: trascinamento tangenziale dei vortici e spinta convettiva verticale.
	acc += Vector3(flow.x, 0.0, flow.z) * (FLOW_DRAG_COUPLE * density_factor)
	if not stalled:
		acc.y += flow.y * CONVECTIVE_COUPLE * clampf(density_factor, CONVECTIVE_DENSITY_MIN, CONVECTIVE_DENSITY_MAX)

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

	if stalled:
		# Garanzia fisica: in rarefazione la velocita' verticale non puo' crescere.
		new_v.y = minf(new_v.y, v.y - STALL_MIN_SINK_ACCEL * h)

	if new_v.length() > MAX_SPEED:
		new_v = new_v.normalized() * MAX_SPEED

	result["velocity"] = _sanitize_vector(new_v)
	return result


## Polare dell'ala: ritorna Vector2(CL, CD) per l'angolo d'attacco dato (radianti).
## Oltre STALL_AOA_RAD la portanza crolla e la resistenza cresce con una transizione morbida.
static func lift_drag_coeffs(aoa_rad: float) -> Vector2:
	var a := 0.0 if (is_nan(aoa_rad) or is_inf(aoa_rad)) else aoa_rad
	if absf(a) <= STALL_AOA_RAD:
		var cl := clampf(CL_ZERO + CL_SLOPE * a, -CL_MAX, CL_MAX)
		return Vector2(cl, CD_ZERO + INDUCED_DRAG_K * cl * cl)
	var excess := clampf((absf(a) - STALL_AOA_RAD) / STALL_BLEND_RAD, 0.0, 1.0)
	var s := excess * excess * (3.0 - 2.0 * excess)
	var cl_edge := clampf(CL_ZERO + CL_SLOPE * signf(a) * STALL_AOA_RAD, -CL_MAX, CL_MAX)
	var cl_post := 0.55 * sin(2.0 * clampf(a, -PI * 0.5, PI * 0.5))
	var cl_stall := lerpf(cl_edge, cl_post, s)
	return Vector2(cl_stall, CD_ZERO + INDUCED_DRAG_K * cl_edge * cl_edge + STALL_DRAG_EXTRA * s)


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


static func _axis_or(axis: Vector3, fallback: Vector3) -> Vector3:
	if axis.length_squared() < 0.000001:
		return fallback
	return axis.normalized()


static func _get_float(d: Dictionary, key: String, fallback: float) -> float:
	var val: Variant = d.get(key, fallback)
	if val is float or val is int:
		var f := float(val)
		return fallback if is_nan(f) or is_inf(f) else f
	return fallback
