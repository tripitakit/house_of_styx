class_name SuitSystems
extends RefCounted
## Sistemi vitali della tuta pressurizzata del *coureur des vents*.
##
## Modello deterministico (nessuna casualita'): energia, ossigeno, gas del pallone,
## bilancio termico, usura da acido solforico, rifornimento e condizioni di morte.
## Tutte le grandezze sono percentuali in [0, 100]; i tassi sono in %/s.

enum Status { ALIVE, OVERHEAT, HYPOXIA }

const RESOURCE_MAX: float = 100.0

# --- Bilancio termico -------------------------------------------------------
## Oltre questa temperatura esterna la tuta inizia ad assorbire calore (~49.3 km).
const HEAT_THRESHOLD_C: float = 80.0
## Flusso termico entrante per ogni grado sopra la soglia.
const HEAT_GAIN_PER_C: float = 0.4
## Oltre questa temperatura (~44 km) il carico termico accelera e supera sempre il raffreddamento.
const LETHAL_TEMP_C: float = 117.0
const LETHAL_HEAT_BASE: float = 1.0
const LETHAL_HEAT_GAIN_PER_C: float = 0.2
## Dissipazione passiva (sempre attiva).
const PASSIVE_COOLING: float = 2.0
## Raffreddamento attivo massimo (richiede energia). Passivo + attivo compensano fino a ~107 C.
const ACTIVE_COOLING_MAX: float = 9.0
## Con acid_wear = 100 il raffreddamento perde il 30% di efficienza.
const ACID_COOLING_PENALTY: float = 0.3
const OVERHEAT_WARNING_HEAT: float = 50.0

# --- Energia -----------------------------------------------------------------
const IDLE_ENERGY_RATE: float = 0.05
const THRUST_ENERGY_RATE: float = 0.7
const COOLING_ENERGY_RATE: float = 0.4

# --- Ossigeno ----------------------------------------------------------------
const OXYGEN_RATE: float = 0.45
const OXYGEN_HEAT_MULTIPLIER: float = 1.35
const OXYGEN_HEAT_THRESHOLD: float = 50.0

# --- Pallone di sicurezza ---------------------------------------------------
const BALLOON_GAS_RATE: float = 4.5
const BALLOON_MIN_GAS: float = 5.0

# --- Acido e rifornimento ---------------------------------------------------
const ACID_WEAR_RATE: float = 0.5
const REFUEL_RATE: float = 35.0
const RECOVERY_RATE: float = 50.0

var energy: float = 100.0
var oxygen: float = 100.0
var balloon_gas: float = 100.0
var suit_heat: float = 0.0
var acid_wear: float = 0.0
var status: int = Status.ALIVE

## Diagnostica dell'ultimo step (per HUD e test).
var last_heat_in: float = 0.0
var last_cooling: float = 0.0


func reset() -> void:
	energy = RESOURCE_MAX
	oxygen = RESOURCE_MAX
	balloon_gas = RESOURCE_MAX
	suit_heat = 0.0
	acid_wear = 0.0
	status = Status.ALIVE
	last_heat_in = 0.0
	last_cooling = 0.0


func step(dt: float, atmo: Dictionary, thrust_ratio: float, balloon_active: bool, is_docked: bool) -> int:
	if status != Status.ALIVE:
		return status
	if is_nan(dt) or dt <= 0.0:
		return status

	if is_docked:
		# Al riparo nell'habitat: nessun consumo, nessun carico termico esterno.
		last_heat_in = 0.0
		last_cooling = 0.0
		return status

	var temp_c := _get_float(atmo, "temp_c", 20.0)
	var acid := clampf(_get_float(atmo, "acid_intensity", 0.0), 0.0, 1.0)
	var thrust := clampf(thrust_ratio, 0.0, 1.0) if not is_nan(thrust_ratio) else 0.0

	# --- Calore ---
	var heat_in := compute_heat_influx(temp_c)
	var efficiency := cooling_efficiency()
	var passive := PASSIVE_COOLING * efficiency
	var active := 0.0
	if energy > 0.0 and (heat_in > 0.0 or suit_heat > 0.0):
		active = ACTIVE_COOLING_MAX * efficiency
	suit_heat = clampf(suit_heat + (heat_in - passive - active) * dt, 0.0, RESOURCE_MAX)
	last_heat_in = heat_in
	last_cooling = passive + active

	# --- Energia ---
	var energy_use := IDLE_ENERGY_RATE
	if energy > 0.0:
		energy_use += THRUST_ENERGY_RATE * thrust
		if active > 0.0:
			energy_use += COOLING_ENERGY_RATE * (active / ACTIVE_COOLING_MAX)
	energy = clampf(energy - energy_use * dt, 0.0, RESOURCE_MAX)

	# --- Ossigeno ---
	var o2_rate := OXYGEN_RATE
	if suit_heat > OXYGEN_HEAT_THRESHOLD:
		o2_rate *= OXYGEN_HEAT_MULTIPLIER
	oxygen = clampf(oxygen - o2_rate * dt, 0.0, RESOURCE_MAX)

	# --- Pallone ---
	if balloon_active and balloon_gas > 0.0:
		balloon_gas = clampf(balloon_gas - BALLOON_GAS_RATE * dt, 0.0, RESOURCE_MAX)

	# --- Acido ---
	acid_wear = clampf(acid_wear + acid * ACID_WEAR_RATE * dt, 0.0, RESOURCE_MAX)

	# --- Condizioni di morte ---
	if suit_heat >= RESOURCE_MAX:
		status = Status.OVERHEAT
	elif oxygen <= 0.0:
		status = Status.HYPOXIA
	return status


func refuel(dt: float, rate_multiplier: float = 1.0) -> void:
	if is_nan(dt) or dt <= 0.0 or is_nan(rate_multiplier):
		return
	var k := dt * maxf(rate_multiplier, 0.0)
	energy = clampf(energy + REFUEL_RATE * k, 0.0, RESOURCE_MAX)
	oxygen = clampf(oxygen + REFUEL_RATE * k, 0.0, RESOURCE_MAX)
	balloon_gas = clampf(balloon_gas + REFUEL_RATE * k, 0.0, RESOURCE_MAX)
	suit_heat = clampf(suit_heat - RECOVERY_RATE * k, 0.0, RESOURCE_MAX)
	acid_wear = clampf(acid_wear - RECOVERY_RATE * k, 0.0, RESOURCE_MAX)


func can_use_thrust() -> bool:
	return status == Status.ALIVE and energy > 0.0


func can_deploy_balloon() -> bool:
	return status == Status.ALIVE and balloon_gas > BALLOON_MIN_GAS


func is_overheating_warning() -> bool:
	return suit_heat >= OVERHEAT_WARNING_HEAT or last_heat_in > last_cooling


func is_alive() -> bool:
	return status == Status.ALIVE


## Morte forzata (es. caduta sotto il pavimento di sicurezza a 39.5 km).
func kill(cause: int) -> void:
	if status != Status.ALIVE:
		return
	status = cause
	if cause == Status.OVERHEAT:
		suit_heat = RESOURCE_MAX
	elif cause == Status.HYPOXIA:
		oxygen = 0.0


func cooling_efficiency() -> float:
	return clampf(1.0 - ACID_COOLING_PENALTY * acid_wear / RESOURCE_MAX, 0.0, 1.0)


static func compute_heat_influx(temp_c: float) -> float:
	if is_nan(temp_c):
		return 0.0
	var heat_in := 0.0
	if temp_c > HEAT_THRESHOLD_C:
		heat_in = (temp_c - HEAT_THRESHOLD_C) * HEAT_GAIN_PER_C
	if temp_c > LETHAL_TEMP_C:
		heat_in += LETHAL_HEAT_BASE + (temp_c - LETHAL_TEMP_C) * LETHAL_HEAT_GAIN_PER_C
	return heat_in


static func status_name(value: int) -> String:
	match value:
		Status.OVERHEAT:
			return "OVERHEAT"
		Status.HYPOXIA:
			return "HYPOXIA"
		_:
			return "ALIVE"


static func _get_float(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	if v is float or v is int:
		var f := float(v)
		return fallback if is_nan(f) or is_inf(f) else f
	return fallback
