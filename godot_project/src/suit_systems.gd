class_name SuitSystems
extends RefCounted
## Sistemi vitali della tuta pressurizzata del *coureur des vents*.
##
## Modello deterministico (nessuna casualita'): energia, ossigeno, gas del pallone,
## bilancio termico, usura da acido solforico, rifornimento e condizioni di morte.
## Tutte le grandezze sono percentuali in [0, 100]; i tassi sono in %/s.

enum Status { ALIVE, OVERHEAT, HYPOXIA, IMPACT }

const RESOURCE_MAX: float = 100.0

# --- Urti strutturali (velocita' normale d'impatto effettiva, m/s) ---
const IMPACT_SAFE_SPEED_MS: float = 6.0
const IMPACT_LETHAL_SPEED_MS: float = 38.0
const IMPACT_WEAR_MIN: float = 8.0
const IMPACT_WEAR_MAX: float = 55.0
const IMPACT_O2_LOSS_MIN: float = 3.0
const IMPACT_O2_LOSS_MAX: float = 22.0
const IMPACT_ENERGY_LOSS_MIN: float = 2.0
const IMPACT_ENERGY_LOSS_MAX: float = 15.0

# --- Bilancio termico (~3x piu' lento sotto 44 km, equilibrio invariato a ~107 C) ---
## Oltre questa temperatura esterna la tuta inizia ad assorbire calore (~49.3 km).
const HEAT_THRESHOLD_C: float = 80.0
## Flusso termico entrante per ogni grado sopra la soglia.
const HEAT_GAIN_PER_C: float = 0.14
## Oltre questa temperatura (~44 km) il carico termico accelera e supera sempre il raffreddamento.
const LETHAL_TEMP_C: float = 117.0
const LETHAL_HEAT_BASE: float = 0.45
const LETHAL_HEAT_GAIN_PER_C: float = 0.08
## Dissipazione passiva (sempre attiva).
const PASSIVE_COOLING: float = 0.7
## Raffreddamento attivo massimo (richiede energia). Passivo + attivo compensano fino a ~107 C.
const ACTIVE_COOLING_MAX: float = 3.1
## Con acid_wear = 100 il raffreddamento perde il 30% di efficienza.
const ACID_COOLING_PENALTY: float = 0.3
const OVERHEAT_WARNING_HEAT: float = 50.0

# --- Energia (~3x autonomia) --------------------------------------------------
const IDLE_ENERGY_RATE: float = 0.02
const THRUST_ENERGY_RATE: float = 0.24
const COOLING_ENERGY_RATE: float = 0.14

# --- Ossigeno (~3x autonomia: ~667 s) ------------------------------------------
const OXYGEN_RATE: float = 0.15
const OXYGEN_HEAT_MULTIPLIER: float = 1.25
const OXYGEN_HEAT_THRESHOLD: float = 50.0

# --- Pallone a circuito chiuso con le bombole O2 (zero perdita di gas) -------
const BALLOON_GAS_RATE: float = 0.0
## Ossigeno trasferito dalle bombole al pallone al dispiegamento (restituito alla chiusura).
const BALLOON_O2_COST: float = 15.0
## Ossigeno minimo nelle bombole per poter dispiegare il pallone.
const BALLOON_MIN_O2: float = 16.0
const BALLOON_MIN_GAS: float = 5.0

# --- Acido e rifornimento ---------------------------------------------------
const ACID_WEAR_RATE: float = 0.25
## Danni alle ali negli urti (punti di integrita' su 100) e riparazione sugli habitat (%/s).
const WING_DAMAGE_MIN: float = 12.0
const WING_DAMAGE_MAX: float = 70.0
const WING_HIT_MULTIPLIER: float = 1.35
const WING_REPAIR_RATE: float = 30.0
const REFUEL_RATE: float = 35.0
const RECOVERY_RATE: float = 50.0

var energy: float = 100.0
var oxygen: float = 100.0
var balloon_gas: float = 100.0
var suit_heat: float = 0.0
var acid_wear: float = 0.0
## Integrita' delle ali [0, 100]: a 0 le ali sono spezzate (niente portanza).
var wing_integrity: float = 100.0
var status: int = Status.ALIVE
## Ossigeno in prestito al pallone (0 = pallone chiuso); torna alle bombole con retract_balloon().
var balloon_stored_o2: float = 0.0

## Diagnostica dell'ultimo step (per HUD e test).
var last_heat_in: float = 0.0
var last_cooling: float = 0.0


func reset() -> void:
	energy = RESOURCE_MAX
	oxygen = RESOURCE_MAX
	balloon_gas = RESOURCE_MAX
	suit_heat = 0.0
	acid_wear = 0.0
	wing_integrity = RESOURCE_MAX
	status = Status.ALIVE
	balloon_stored_o2 = 0.0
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

	# --- Pallone: circuito chiuso, nessuna perdita di gas (BALLOON_GAS_RATE = 0) ---
	if balloon_active and BALLOON_GAS_RATE > 0.0 and balloon_gas > 0.0:
		balloon_gas = clampf(balloon_gas - BALLOON_GAS_RATE * dt, 0.0, RESOURCE_MAX)

	# --- Acido ---
	acid_wear = clampf(acid_wear + acid * ACID_WEAR_RATE * dt, 0.0, RESOURCE_MAX)

	# --- Condizioni di morte ---
	if suit_heat >= RESOURCE_MAX:
		status = Status.OVERHEAT
	elif oxygen <= 0.0:
		status = Status.HYPOXIA
	return status


## profile: moltiplicatori per risorsa ("energy", "oxygen", "balloon_gas", "cooling",
## "acid_repair"); chiave assente = 1.0 (profile vuoto = rifornimento completo da habitat).
func refuel(dt: float, rate_multiplier: float = 1.0, profile: Dictionary = {}) -> void:
	if is_nan(dt) or dt <= 0.0 or is_nan(rate_multiplier):
		return
	var k := dt * maxf(rate_multiplier, 0.0)
	energy = clampf(energy + REFUEL_RATE * k * _profile_rate(profile, "energy"), 0.0, RESOURCE_MAX)
	oxygen = clampf(oxygen + REFUEL_RATE * k * _profile_rate(profile, "oxygen"), 0.0, RESOURCE_MAX)
	balloon_gas = clampf(balloon_gas + REFUEL_RATE * k * _profile_rate(profile, "balloon_gas"), 0.0, RESOURCE_MAX)
	suit_heat = clampf(suit_heat - RECOVERY_RATE * k * _profile_rate(profile, "cooling"), 0.0, RESOURCE_MAX)
	acid_wear = clampf(acid_wear - RECOVERY_RATE * k * _profile_rate(profile, "acid_repair"), 0.0, RESOURCE_MAX)
	wing_integrity = clampf(wing_integrity + WING_REPAIR_RATE * k * _profile_rate(profile, "wing_repair"), 0.0, RESOURCE_MAX)


func is_wings_broken() -> bool:
	return wing_integrity <= 0.0


func wing_health_ratio() -> float:
	if is_nan(wing_integrity) or is_inf(wing_integrity):
		return 0.0
	return clampf(wing_integrity / RESOURCE_MAX, 0.0, 1.0)


## Moltiplicatore di una risorsa: >= 0; valori non numerici o non finiti -> 0 (nessun rifornimento).
static func _profile_rate(profile: Dictionary, key: String) -> float:
	if not profile.has(key):
		return 1.0
	var v: Variant = profile[key]
	if not (v is float or v is int):
		return 0.0
	var f := float(v)
	if is_nan(f) or is_inf(f):
		return 0.0
	return maxf(f, 0.0)


func can_use_thrust() -> bool:
	return status == Status.ALIVE and energy > 0.0


func can_deploy_balloon() -> bool:
	return status == Status.ALIVE and (balloon_stored_o2 > 0.0 or oxygen >= BALLOON_MIN_O2)


## Dispiega il pallone: trasferisce BALLOON_O2_COST % di ossigeno dalle bombole al pallone.
## Fallisce (false) da morto, con pallone gia' gonfio o con ossigeno < BALLOON_MIN_O2.
func deploy_balloon() -> bool:
	if status != Status.ALIVE or balloon_stored_o2 > 0.0 or oxygen < BALLOON_MIN_O2:
		return false
	oxygen = clampf(oxygen - BALLOON_O2_COST, 0.0, RESOURCE_MAX)
	balloon_stored_o2 = BALLOON_O2_COST
	return true


## Chiude il pallone e restituisce tutto l'ossigeno prestato alle bombole. Ritorna la quota resa.
func retract_balloon() -> float:
	var returned := balloon_stored_o2
	balloon_stored_o2 = 0.0
	oxygen = clampf(oxygen + returned, 0.0, RESOURCE_MAX)
	return returned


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
	elif cause == Status.IMPACT:
		acid_wear = RESOURCE_MAX


## Urto contro una struttura: sotto 6 m/s nessun danno; tra 6 e 38 m/s usura della tuta e
## perdite d'urto di O2 ed energia proporzionali; da 38 m/s cedimento strutturale (IMPACT).
func apply_impact(effective_speed_ms: float, wing_hit: bool = false) -> Dictionary:
	var none := {"damaged": false, "severity": 0.0, "lethal": false, "wing_damage": 0.0, "wings_broken": is_wings_broken()}
	if status != Status.ALIVE or is_nan(effective_speed_ms) or effective_speed_ms < IMPACT_SAFE_SPEED_MS:
		return none
	if effective_speed_ms >= IMPACT_LETHAL_SPEED_MS:
		var lost := wing_integrity
		acid_wear = RESOURCE_MAX
		wing_integrity = 0.0
		status = Status.IMPACT
		return {"damaged": true, "severity": 1.0, "lethal": true, "wing_damage": lost, "wings_broken": true}
	var sev := clampf((effective_speed_ms - IMPACT_SAFE_SPEED_MS) / (IMPACT_LETHAL_SPEED_MS - IMPACT_SAFE_SPEED_MS), 0.0, 1.0)
	acid_wear = minf(acid_wear + lerpf(IMPACT_WEAR_MIN, IMPACT_WEAR_MAX, sev), RESOURCE_MAX)
	oxygen = maxf(oxygen - lerpf(IMPACT_O2_LOSS_MIN, IMPACT_O2_LOSS_MAX, sev), 0.0)
	energy = maxf(energy - lerpf(IMPACT_ENERGY_LOSS_MIN, IMPACT_ENERGY_LOSS_MAX, sev), 0.0)
	var before := wing_integrity
	var wing_loss := lerpf(WING_DAMAGE_MIN, WING_DAMAGE_MAX, sev) * (WING_HIT_MULTIPLIER if wing_hit else 1.0)
	wing_integrity = maxf(wing_integrity - wing_loss, 0.0)
	var wing_damage := before - wing_integrity
	if oxygen <= 0.0:
		status = Status.HYPOXIA
	elif acid_wear >= RESOURCE_MAX and sev >= 0.65:
		status = Status.IMPACT
	return {"damaged": true, "severity": sev, "lethal": status != Status.ALIVE, "wing_damage": wing_damage, "wings_broken": is_wings_broken()}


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
		Status.IMPACT:
			return "IMPACT"
		_:
			return "ALIVE"


static func _get_float(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	if v is float or v is int:
		var f := float(v)
		return fallback if is_nan(f) or is_inf(f) else f
	return fallback
