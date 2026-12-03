extends SceneTree
## Runner di test headless.
##   godot --headless --path godot_project --script res://tests/test_runner.gd
## Esce con codice 0 se tutti i test passano, 1 altrimenti.
##
## Parte 1 (sincrona): test unitari di AtmosphereModel, SuitSystems, FlightPhysics.
## Parte 2 (frame reali): smoke test di integrazione della scena principale.

const AtmosphereModelScript := preload("res://src/atmosphere_model.gd")
const SuitSystemsScript := preload("res://src/suit_systems.gd")
const FlightPhysicsScript := preload("res://src/flight_physics.gd")
const ChaseCameraScript := preload("res://src/chase_camera.gd")
const HudControllerScript := preload("res://src/hud_controller.gd")
const MAIN_SCENE_PATH: String = "res://scenes/main.tscn"
const SMOKE_FRAMES: int = 90

var _passed: int = 0
var _failed: int = 0
var _current: String = ""
var _scene: Node = null
var _frames: int = 0
var _done: bool = false


func _initialize() -> void:
	print("== Venus Wing-Kit test runner ==")
	_run("atmosphere_reference_values", _test_atmosphere_reference_values)
	_run("atmosphere_clamping_and_nan", _test_atmosphere_clamping)
	_run("atmosphere_world_y_conversion", _test_world_y_conversion)
	_run("atmosphere_zones", _test_zones)
	_run("atmosphere_json_habitats", _test_json_habitats)
	_run("atmosphere_out_of_range_layers", _test_out_of_range_layers)
	_run("suit_overheat_at_42km", _test_suit_overheat_42km)
	_run("suit_cooling_compensates_at_47km", _test_suit_cooling_47km)
	_run("suit_no_energy_dangerous_at_47km", _test_suit_no_energy)
	_run("suit_resources_drain_and_hypoxia", _test_suit_hypoxia)
	_run("suit_balloon_gas", _test_suit_balloon)
	_run("suit_refuel", _test_suit_refuel)
	_run("suit_docked_no_consumption", _test_suit_docked)
	_run("physics_rarefaction_stall_66km", _test_physics_stall)
	_run("physics_balloon_buoyancy", _test_physics_balloon)
	_run("physics_edge_cases", _test_physics_edge_cases)
	_run("physics_wind_drift", _test_physics_wind)
	_run("physics_level_flight_52km", _test_physics_level_flight)

	var packed: PackedScene = load(MAIN_SCENE_PATH)
	_current = "main_scene_loads"
	_check(packed != null, "main.tscn caricabile")
	if packed != null:
		_scene = packed.instantiate()
		root.add_child(_scene)
	else:
		_finish()


func _process(_delta: float) -> bool:
	if _done:
		return true
	if _scene == null:
		return false
	_frames += 1
	if _frames >= SMOKE_FRAMES:
		_run("main_scene_smoke", _test_scene_smoke)
		_run("hud_layout_inside_viewport", _test_hud_layout)
		_run("hud_marker_clamp", _test_hud_marker_clamp)
		_run("chase_camera_vertical_pitch", _test_camera_vertical)
		_finish()
		return true
	return false


func _finish() -> void:
	_done = true
	print("== RISULTATO: %d passati, %d falliti ==" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# --- Infrastruttura ---------------------------------------------------------------

func _run(test_name: String, fn: Callable) -> void:
	_current = test_name
	var before := _failed
	fn.call()
	if _failed == before:
		print("  [OK]   %s" % test_name)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("  [FAIL] %s: %s" % [_current, msg])


func _approx(a: float, b: float, tol: float, msg: String) -> void:
	_check(absf(a - b) <= tol, "%s (atteso %.4f, ottenuto %.4f)" % [msg, b, a])


func _model() -> AtmosphereModelScript:
	var m := AtmosphereModelScript.new()
	var err := m.load_from_file("res://data/venus_atmosphere.json")
	_check(err == OK, "venus_atmosphere.json caricato")
	return m


func _level_basis() -> Basis:
	return Basis.IDENTITY


func _pitched_basis(deg: float) -> Basis:
	return Basis(Vector3.RIGHT, deg_to_rad(deg))


# --- AtmosphereModel ----------------------------------------------------------

func _test_atmosphere_reference_values() -> void:
	var m := _model()
	var s50 := m.sample(50.0)
	_approx(s50["temp_c"], 75.0, 0.5, "T(50)")
	_approx(s50["pressure_bar"], 1.08, 0.01, "P(50)")
	_approx(s50["density_kg_m3"], 1.62, 0.01, "rho(50)")
	var s40 := m.sample(40.0)
	_approx(s40["temp_c"], 143.0, 0.5, "T(40)")
	_approx(s40["pressure_bar"], 3.55, 0.01, "P(40)")
	var s65 := m.sample(65.0)
	_approx(s65["temp_c"], -30.0, 0.5, "T(65)")
	_approx(s65["pressure_bar"], 0.10, 0.01, "P(65)")
	_approx(s65["density_kg_m3"], 0.21, 0.01, "rho(65)")
	var s525 := m.sample(52.5)
	_approx(s525["temp_c"], 51.0, 0.01, "interpolazione lineare T(52.5)")
	_check(s50["fog_color"] is Color, "fog_color e' un Color")
	for key in ["alt_km", "temp_c", "pressure_bar", "density_kg_m3", "wind_speed_ms", "acid_intensity", "fog_color", "fog_density", "zone_name"]:
		_check(s50.has(key), "sample() contiene la chiave %s" % key)


func _test_atmosphere_clamping() -> void:
	var m := _model()
	var low := m.sample(10.0)
	var high := m.sample(120.0)
	_approx(low["temp_c"], 143.0, 0.001, "clamp sotto 40 km")
	_approx(high["temp_c"], -43.0, 0.001, "clamp sopra 70 km")
	var nan_s := m.sample(NAN)
	for key in ["temp_c", "pressure_bar", "density_kg_m3", "wind_speed_ms", "acid_intensity", "fog_density"]:
		_check(not is_nan(float(nan_s[key])), "sample(NAN) senza NaN su %s" % key)
	var inf_s := m.sample(INF)
	_check(not is_nan(float(inf_s["temp_c"])), "sample(INF) senza NaN")


func _test_world_y_conversion() -> void:
	var m := _model()
	_approx(m.altitude_km_to_world_y(40.0), 0.0, 0.0001, "40 km -> y=0")
	_approx(m.altitude_km_to_world_y(70.0), 1200.0, 0.0001, "70 km -> y=1200")
	_approx(m.world_y_to_altitude_km(480.0), 52.0, 0.0001, "y=480 -> 52 km")
	_approx(m.world_y_to_altitude_km(-20.0), 39.5, 0.0001, "y=-20 -> 39.5 km (pavimento)")
	for alt in [41.3, 52.0, 63.7]:
		_approx(m.world_y_to_altitude_km(m.altitude_km_to_world_y(alt)), alt, 0.0001, "round trip %.1f" % alt)


func _test_zones() -> void:
	var m := _model()
	_check(m.sample(42.0)["zone_name"] == "LETHAL_HEAT", "42 km = LETHAL_HEAT")
	_check(m.sample(46.0)["zone_name"] == "DEEPS", "46 km = DEEPS")
	_check(m.sample(52.0)["zone_name"] == "TEMPERATE", "52 km = TEMPERATE")
	_check(m.sample(60.0)["zone_name"] == "HIGH_COLONY", "60 km = HIGH_COLONY")
	_check(m.sample(66.0)["zone_name"] == "RAREFACTION", "66 km = RAREFACTION")


func _test_json_habitats() -> void:
	var m := _model()
	_check(m.habitats.size() == 4, "4 habitat nel JSON")
	var names: Array = []
	for h in m.habitats:
		names.append(h["name"])
	for expected in ["Relais D'Aquillon", "Causapscal-des-Profondeurs", "Poste Saint-Laurent", "Causapscal-des-Vents"]:
		_check(expected in names, "habitat %s presente" % expected)
	var spawn := m.get_spawn_habitat()
	_check(spawn.get("id", "") == "relais_daquillon", "spawn su Relais D'Aquillon")
	_approx(float(spawn.get("alt_km", 0.0)), 52.0, 0.001, "spawn a 52 km")


func _test_out_of_range_layers() -> void:
	var m := AtmosphereModelScript.new()
	m.load_from_dict({"layers": [
		{"alt_km": 20.0, "temp_c": 300.0, "pressure_bar": 9.0, "density_kg_m3": 9.0, "wind_speed_ms": 10.0, "acid_intensity": 3.0, "fog_color_hex": "#ff0000", "fog_density": 0.02},
		{"alt_km": 90.0, "temp_c": -80.0, "pressure_bar": 0.001, "density_kg_m3": -1.0, "wind_speed_ms": 120.0, "acid_intensity": -1.0, "fog_color_hex": "nope", "fog_density": 0.0},
	]})
	for alt in [10.0, 40.0, 55.0, 70.0, 99.0]:
		var s := m.sample(alt)
		_check(not is_nan(float(s["temp_c"])), "nessun NaN a %.0f km" % alt)
		_check(float(s["density_kg_m3"]) >= 0.0, "densita' non negativa a %.0f km" % alt)
		_check(float(s["acid_intensity"]) >= 0.0 and float(s["acid_intensity"]) <= 1.0, "acido in [0,1] a %.0f km" % alt)
	var empty := AtmosphereModelScript.new()
	empty.load_from_dict({})
	_approx(empty.sample(50.0)["temp_c"], 75.0, 0.5, "profilo di riserva con dizionario vuoto")


# --- SuitSystems --------------------------------------------------------------

func _simulate_suit(suit: SuitSystemsScript, atmo: Dictionary, seconds: float, dt: float, thrust: float, balloon: bool) -> float:
	var t := 0.0
	while t < seconds and suit.status == SuitSystemsScript.Status.ALIVE:
		suit.step(dt, atmo, thrust, balloon, false)
		t += dt
	return t


func _test_suit_overheat_42km() -> void:
	var m := _model()
	var atmo := m.sample(42.0)
	_check(float(atmo["temp_c"]) > 125.0, "42 km ~130 C")
	var suit := SuitSystemsScript.new()
	var t := _simulate_suit(suit, atmo, 25.0, 1.0 / 60.0, 0.0, false)
	_check(suit.status == SuitSystemsScript.Status.OVERHEAT, "OVERHEAT a 42 km")
	_check(t <= 25.0, "morte entro 25 s (t=%.2f)" % t)
	_approx(suit.suit_heat, 100.0, 0.001, "suit_heat = 100")
	_check(suit.energy > 0.0, "morto con energia ancora disponibile (raffreddamento attivo)")
	var suit2 := SuitSystemsScript.new()
	var t2 := _simulate_suit(suit2, m.sample(43.9), 60.0, 1.0 / 60.0, 0.0, false)
	_check(t2 >= 6.0 and t2 <= 25.0, "sotto 44 km morte in ~10-18 s (t=%.2f)" % t2)


func _test_suit_cooling_47km() -> void:
	var m := _model()
	var suit := SuitSystemsScript.new()
	_simulate_suit(suit, m.sample(47.0), 60.0, 0.1, 0.5, false)
	_check(suit.status == SuitSystemsScript.Status.ALIVE, "a 47 km il raffreddamento attivo compensa")
	_check(suit.energy > 0.0, "energia ancora disponibile dopo 60 s")
	_check(suit.suit_heat < 1.0, "calore stabile a 47 km")
	_check(suit.energy < 100.0, "il raffreddamento consuma energia")


func _test_suit_no_energy() -> void:
	var m := _model()
	var suit := SuitSystemsScript.new()
	suit.energy = 0.0
	_check(not suit.can_use_thrust(), "senza energia niente spinta")
	suit.step(1.0, m.sample(47.0), 1.0, false, false)
	_check(suit.suit_heat > 0.0, "senza energia il calore sale a 47 km")
	_check(suit.energy == 0.0, "energia non negativa")


func _test_suit_hypoxia() -> void:
	var m := _model()
	var atmo := m.sample(55.0)
	var suit := SuitSystemsScript.new()
	suit.step(1.0, atmo, 1.0, false, false)
	_check(suit.energy < 100.0, "l'energia cala con il motore acceso")
	_check(suit.oxygen < 100.0, "l'ossigeno cala in volo")
	_approx(100.0 - suit.oxygen, SuitSystemsScript.OXYGEN_RATE, 0.0001, "consumo base 0.45 %/s")
	var hot := SuitSystemsScript.new()
	hot.suit_heat = 80.0
	hot.step(0.1, m.sample(52.0), 0.0, false, false)
	_approx((100.0 - hot.oxygen) / 0.1, SuitSystemsScript.OXYGEN_RATE * SuitSystemsScript.OXYGEN_HEAT_MULTIPLIER, 0.0001, "consumo O2 +35% con suit_heat > 50")
	suit.oxygen = 0.2
	suit.step(1.0, atmo, 0.0, false, false)
	_check(suit.status == SuitSystemsScript.Status.HYPOXIA, "oxygen = 0 -> HYPOXIA")
	_check(suit.oxygen == 0.0, "ossigeno non negativo")


func _test_suit_balloon() -> void:
	var m := _model()
	var suit := SuitSystemsScript.new()
	_check(suit.can_deploy_balloon(), "pallone disponibile al 100%")
	suit.step(1.0, m.sample(53.0), 0.0, true, false)
	_approx(suit.balloon_gas, 100.0 - SuitSystemsScript.BALLOON_GAS_RATE, 0.0001, "consumo gas 4.5 %/s")
	suit.balloon_gas = 5.0
	_check(not suit.can_deploy_balloon(), "pallone rifiutato con gas <= 5")
	suit.balloon_gas = 1.0
	suit.step(1.0, m.sample(53.0), 0.0, true, false)
	_check(suit.balloon_gas == 0.0, "gas non negativo")


func _test_suit_refuel() -> void:
	var suit := SuitSystemsScript.new()
	suit.energy = 3.0
	suit.oxygen = 12.0
	suit.balloon_gas = 0.0
	suit.suit_heat = 80.0
	suit.acid_wear = 60.0
	for i in range(10):
		suit.refuel(0.5)
	_approx(suit.energy, 100.0, 0.0001, "energia 100")
	_approx(suit.oxygen, 100.0, 0.0001, "ossigeno 100")
	_approx(suit.balloon_gas, 100.0, 0.0001, "gas 100")
	_approx(suit.suit_heat, 0.0, 0.0001, "calore 0")
	_approx(suit.acid_wear, 0.0, 0.0001, "acido 0")
	suit.refuel(-1.0)
	_approx(suit.energy, 100.0, 0.0001, "refuel con dt negativo ignorato")


func _test_suit_docked() -> void:
	var m := _model()
	var suit := SuitSystemsScript.new()
	suit.step(10.0, m.sample(46.0), 1.0, true, true)
	_approx(suit.oxygen, 100.0, 0.0001, "nessun consumo di O2 attraccato")
	_approx(suit.suit_heat, 0.0, 0.0001, "nessun calore attraccato")


# --- FlightPhysics --------------------------------------------------------------

func _test_physics_stall() -> void:
	var m := _model()
	var atmo := m.sample(66.0)
	_check(float(atmo["density_kg_m3"]) < 0.20, "rho(66) < 0.20")
	for pitch in [0.0, 20.0, 45.0, 80.0]:
		var fp := FlightPhysicsScript.new()
		var v := Vector3(0.0, 0.0, -50.0)
		var basis := _pitched_basis(pitch)
		var vy_start := v.y
		var stalled_all := true
		for i in range(60):
			var r := fp.compute_step(v, basis, atmo, 1.0, false, 1.0 / 60.0)
			stalled_all = stalled_all and bool(r["is_stalled_rarefaction"])
			_check((r["velocity"] as Vector3).y < v.y, "vy decresce (pitch %.0f, step %d)" % [pitch, i])
			v = r["velocity"]
		_check(stalled_all, "is_stalled_rarefaction sempre true a 66 km (pitch %.0f)" % pitch)
		_check(v.y < vy_start, "nessuna salita possibile a 66 km (pitch %.0f)" % pitch)
	var fp2 := FlightPhysicsScript.new()
	var ok := fp2.compute_step(Vector3(0, 0, -40), Basis.IDENTITY, m.sample(55.0), 1.0, false, 0.016)
	_check(not bool(ok["is_stalled_rarefaction"]), "nessuno stallo a 55 km")


func _test_physics_balloon() -> void:
	var m := _model()
	var fp := FlightPhysicsScript.new()
	fp.turbulence_enabled = false
	var r := fp.compute_step(Vector3.ZERO, Basis.IDENTITY, m.sample(45.0), 0.0, true, 0.05)
	_check(float(r["buoyancy_force"]) > FlightPhysicsScript.VENUS_GRAVITY, "spinta pallone > g a 45 km")
	_check((r["velocity"] as Vector3).y > 0.0, "accelerazione verso l'alto a 45 km")
	var b45 := FlightPhysicsScript.compute_buoyancy(45.0, float(m.sample(45.0)["density_kg_m3"]))
	var b55 := FlightPhysicsScript.compute_buoyancy(55.0, float(m.sample(55.0)["density_kg_m3"]))
	_check(b55 < b45, "spinta attenuata sopra la quota neutra")
	_check(b55 <= FlightPhysicsScript.VENUS_GRAVITY, "sopra 54 km nessuna salita netta")
	var off := fp.compute_step(Vector3.ZERO, Basis.IDENTITY, m.sample(45.0), 0.0, false, 0.05)
	_approx(float(off["buoyancy_force"]), 0.0, 0.0001, "nessuna spinta con pallone chiuso")
	# Frenata delle picchiate.
	var dive := Vector3(0.0, -60.0, 0.0)
	var with_b := fp.compute_step(dive, Basis.IDENTITY, m.sample(55.0), 0.0, true, 0.1)
	var without_b := fp.compute_step(dive, Basis.IDENTITY, m.sample(55.0), 0.0, false, 0.1)
	_check((with_b["velocity"] as Vector3).y > (without_b["velocity"] as Vector3).y, "il pallone frena la picchiata")


func _test_physics_edge_cases() -> void:
	var m := _model()
	var fp := FlightPhysicsScript.new()
	var atmo := m.sample(52.0)
	var r0 := fp.compute_step(Vector3.ZERO, Basis.IDENTITY, atmo, 0.0, false, 0.0)
	_check((r0["velocity"] as Vector3) == Vector3.ZERO, "dt = 0 lascia la velocita' invariata")
	var rneg := fp.compute_step(Vector3(1, 2, 3), Basis.IDENTITY, atmo, 1.0, false, -1.0)
	_check((rneg["velocity"] as Vector3) == Vector3(1, 2, 3), "dt negativo ignorato")
	var rz := fp.compute_step(Vector3.ZERO, Basis.IDENTITY, atmo, 1.0, false, 0.016)
	var vz: Vector3 = rz["velocity"]
	_check(not (is_nan(vz.x) or is_nan(vz.y) or is_nan(vz.z)), "velocita' nulla senza NaN")
	var rnan := fp.compute_step(Vector3(NAN, 0, 0), Basis.IDENTITY, atmo, NAN, false, NAN)
	var vn: Vector3 = rnan["velocity"]
	_check(not (is_nan(vn.x) or is_nan(vn.y) or is_nan(vn.z)), "input NaN gestiti")
	var rneg_thrust := fp.compute_step(Vector3(0, 0, -20), Basis.IDENTITY, atmo, -1.0, false, 0.016)
	_check(float(rneg_thrust["thrust_force"]) == 0.0, "spinta negativa clampata a 0")
	var rzero_thrust := fp.compute_step(Vector3(0, 0, -20), Basis.IDENTITY, atmo, 0.0, false, 0.016)
	_check(float(rzero_thrust["thrust_force"]) == 0.0, "spinta nulla senza input")
	var fast := fp.compute_step(Vector3(0, 0, -500), Basis.IDENTITY, atmo, 1.0, false, 0.016)
	_check((fast["velocity"] as Vector3).length() <= FlightPhysicsScript.MAX_SPEED + 0.0001, "velocita' limitata a 75 m/s")
	# dt enorme clampato a 0.1.
	var fp_a := FlightPhysicsScript.new()
	fp_a.turbulence_enabled = false
	var fp_b := FlightPhysicsScript.new()
	fp_b.turbulence_enabled = false
	var big := fp_a.compute_step(Vector3(0, 0, -30), Basis.IDENTITY, atmo, 1.0, false, 5.0)
	var capped := fp_b.compute_step(Vector3(0, 0, -30), Basis.IDENTITY, atmo, 1.0, false, 0.1)
	_check((big["velocity"] as Vector3).is_equal_approx(capped["velocity"]), "dt clampato a 0.1")
	# Spinta dipendente dalla densita'.
	var t52 := fp.compute_step(Vector3.ZERO, Basis.IDENTITY, m.sample(52.0), 1.0, false, 0.016)
	var t66 := fp.compute_step(Vector3.ZERO, Basis.IDENTITY, m.sample(66.0), 1.0, false, 0.016)
	_check(float(t66["thrust_force"]) < float(t52["thrust_force"]) * 0.5, "spinta ridotta in rarefazione")


func _test_physics_wind() -> void:
	var m := _model()
	var fp := FlightPhysicsScript.new()
	fp.turbulence_enabled = false
	var v := Vector3.ZERO
	for i in range(300):
		v = fp.compute_step(v, Basis.IDENTITY, m.sample(60.0), 0.0, true, 0.05)["velocity"]
	_check(v.x > 3.0, "deriva verso +X per il vento di super-rotazione (vx=%.2f)" % v.x)
	_check(v.x <= 90.0 * FlightPhysicsScript.WIND_DRIFT_SCALE + 0.5, "deriva limitata dalla scala giocabile")


func _test_physics_level_flight() -> void:
	var m := _model()
	var fp := FlightPhysicsScript.new()
	fp.turbulence_enabled = false
	var r := fp.compute_step(Vector3(0.0, 0.0, -30.0), Basis.IDENTITY, m.sample(52.0), 0.0, false, 0.016)
	_check(absf(float(r["lift_force"]) - FlightPhysicsScript.VENUS_GRAVITY) < 1.5, "portanza ~ g a 30 m/s e 52 km")
	_check(not bool(r["is_stalled_rarefaction"]), "nessuno stallo a 52 km")


# --- Integrazione scena ----------------------------------------------------------

func _test_scene_smoke() -> void:
	var habitats := _scene.get_node_or_null("Habitats")
	_check(habitats != null and habitats.get_child_count() == 4, "4 habitat istanziati in scena")
	if habitats != null:
		var styles: Array = []
		for child in habitats.get_children():
			styles.append(child.get("style"))
		_check("bio_trawler" in styles and "colony_aerostat" in styles and "frontier_aerostat" in styles,
			"stili distinti aerostato/bio-trawler")
	var player := _scene.get_node_or_null("Player")
	_check(player != null, "Player presente")
	if player != null:
		_check(int(player.get("state")) == 0, "pilota DOCKED allo spawn")
		var alt: float = player.call("get_altitude_km")
		_check(absf(alt - 52.0) < 0.2, "spawn a ~52 km su Relais D'Aquillon (alt=%.2f)" % alt)
		var station: Node = player.get("current_station")
		_check(station != null and str(station.get("display_name")) == "Relais D'Aquillon", "attraccato a Relais D'Aquillon")
		player.call("launch")
		_check(int(player.get("state")) == 1, "launch() -> FLYING")
		player.call("_die", SuitSystemsScript.Status.OVERHEAT)
		_check(int(player.get("state")) == 2 and str(player.get("death_cause")) == "OVERHEAT", "morte per OVERHEAT")
		player.call("respawn")
		_check(int(player.get("state")) == 0, "respawn -> DOCKED sull'ultimo habitat")
		var suit: Variant = player.get("suit")
		_check(suit != null and float(suit.energy) == 100.0 and float(suit.oxygen) == 100.0, "risorse al 100% dopo respawn")
	var cam := _scene.get_node_or_null("ChaseCamera")
	_check(cam is Camera3D, "ChaseCamera presente")
	var visuals := _scene.get_node_or_null("AtmosphereVisuals")
	_check(visuals != null and (visuals.get("cloud_layers") as Array).size() >= 3, "strati nuvolosi creati")


# --- Regressioni REVIEW iterazione 1 ----------------------------------------------

func _rect_inside(rect: Rect2, bounds: Rect2) -> bool:
	return rect.size.x > 0.0 and rect.size.y > 0.0 \
		and rect.position.x >= bounds.position.x - 0.5 and rect.position.y >= bounds.position.y - 0.5 \
		and rect.end.x <= bounds.end.x + 0.5 and rect.end.y <= bounds.end.y + 0.5


func _test_hud_layout() -> void:
	var hud := _scene.get_node_or_null("HUD")
	_check(hud != null, "HUD presente")
	if hud == null:
		return
	var root_ctrl := hud.get_node_or_null("HudRoot") as Control
	_check(root_ctrl != null, "HudRoot presente")
	if root_ctrl == null:
		return
	var bounds := root_ctrl.get_viewport_rect()
	_check(bounds.size.x > 0.0 and bounds.size.y > 0.0, "viewport con dimensioni valide")
	var names := ["TelemetryPanel", "BarsPanel", "CompassLabel", "AlarmLabel", "MessageLabel", "HintLabel"]
	for n in names:
		var c := root_ctrl.get_node_or_null(n) as Control
		_check(c != null, "%s presente" % n)
		if c != null:
			var r := c.get_global_rect()
			_check(_rect_inside(r, bounds), "%s dentro il viewport (rect=%s, viewport=%s)" % [n, r, bounds])
	var bars := root_ctrl.get_node_or_null("BarsPanel") as Control
	if bars != null:
		_check(bars.get_global_rect().position.x > bounds.size.x * 0.5, "BarsPanel ancorato a destra")
		for child in bars.get_children():
			if child is ProgressBar:
				_check(_rect_inside((child as Control).get_global_rect(), bounds), "barra risorsa visibile")
	var game_over := root_ctrl.get_node_or_null("GameOver") as Control
	if game_over != null:
		_check(game_over.get_global_rect().size.is_equal_approx(bounds.size), "GameOver a schermo intero")


func _test_hud_marker_clamp() -> void:
	var half := HudControllerScript.MARKER_SIZE * 0.5
	for vp in [Vector2(1600.0, 900.0), Vector2(1280.0, 720.0), Vector2(200.0, 60.0)]:
		var bounds := Rect2(Vector2.ZERO, vp)
		for p in [Vector2(-500.0, -500.0), Vector2(0.0, 0.0), Vector2(vp.x, vp.y), Vector2(vp.x + 900.0, vp.y * 0.5), Vector2(vp.x * 0.5, vp.y * 0.5)]:
			var c := HudControllerScript.clamp_marker_center(p, vp, 10.0)
			var r := Rect2(c - half, HudControllerScript.MARKER_SIZE)
			if vp.x >= HudControllerScript.MARKER_SIZE.x + 20.0:
				_check(_rect_inside(r, bounds), "marker %s intero nel viewport %s (rect=%s)" % [p, vp, r])
			_check(not (is_nan(c.x) or is_nan(c.y)), "marker senza NaN (viewport %s)" % vp)
	# I marker reali della scena restano interi nel viewport.
	var hud := _scene.get_node_or_null("HUD")
	var root_ctrl := hud.get_node_or_null("HudRoot") as Control if hud != null else null
	if root_ctrl != null:
		hud.call("_update_markers")
		var bounds := root_ctrl.get_viewport_rect()
		for child in root_ctrl.get_children():
			if child is Label and (child as Label).visible and str((child as Label).text).contains(" km "):
				_check(_rect_inside((child as Control).get_global_rect(), bounds), "marker habitat intero: %s" % (child as Label).text.split("\n")[0])


func _test_camera_vertical() -> void:
	for pitch_deg in [90.0, -90.0, 89.9]:
		var target := Node3D.new()
		root.add_child(target)
		target.global_position = Vector3(0.0, 500.0, 0.0)
		target.rotate_object_local(Vector3.UP, 0.7)
		var cam: Camera3D = ChaseCameraScript.new()
		cam.current = false
		root.add_child(cam)
		cam.call("set_target", target)
		target.rotate_object_local(Vector3.RIGHT, deg_to_rad(pitch_deg))
		var flat_before: Vector3 = cam.get("_flat_heading")
		for i in range(240):
			cam.call("_process", 1.0 / 60.0)
			var h: Vector3 = cam.call("get_heading")
			if absf(h.dot(Vector3.UP)) > 0.6 or is_nan(h.x):
				_check(false, "heading converge verso UP/DOWN (pitch %.1f, frame %d, h=%s)" % [pitch_deg, i, h])
				break
		var h_end: Vector3 = cam.call("get_heading")
		_check(absf(h_end.dot(Vector3.UP)) < 0.6, "heading stabile dopo 240 frame (pitch %.1f)" % pitch_deg)
		var flat_after: Vector3 = cam.get("_flat_heading")
		if absf(pitch_deg) >= 89.99:
			_check(flat_after.is_equal_approx(flat_before), "_flat_heading conservato in verticale")
		var b := cam.global_transform.basis
		_check(not (is_nan(b.x.x) or is_nan(b.y.y) or is_nan(b.z.z)), "basis camera senza NaN")
		_check(b.orthonormalized().is_equal_approx(b), "basis camera ortonormale")
		cam.queue_free()
		target.queue_free()
	# Guardia di collinearita'.
	var fallback := Basis(Vector3.RIGHT, 0.3)
	_check(ChaseCameraScript.safe_looking_basis(Vector3.UP * 5.0, fallback) == fallback, "looking_at verso UP -> fallback")
	_check(ChaseCameraScript.safe_looking_basis(Vector3.DOWN, fallback) == fallback, "looking_at verso DOWN -> fallback")
	_check(ChaseCameraScript.safe_looking_basis(Vector3.ZERO, fallback) == fallback, "direzione nulla -> fallback")
	var ok := ChaseCameraScript.safe_looking_basis(Vector3(0.0, 0.0, -1.0), fallback)
	_check(ok.is_equal_approx(Basis.IDENTITY), "direzione valida -> looking_at normale")
