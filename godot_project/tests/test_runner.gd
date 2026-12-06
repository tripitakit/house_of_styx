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
const WeatherSystemScript := preload("res://src/weather_system.gd")
const ProceduralAudioScript := preload("res://src/procedural_audio.gd")
const RadarMinimapScript := preload("res://src/radar_minimap.gd")
const AtmosphereVisualsScript := preload("res://src/atmosphere_visuals.gd")
const PilotAnimatorScript := preload("res://src/pilot_animator.gd")
const EcosystemModelScript := preload("res://src/ecosystem_model.gd")
const FloatingOrganismScript := preload("res://src/floating_organism.gd")
const FlightEffectsScript := preload("res://src/flight_effects.gd")
const VisorOverlayScript := preload("res://src/visor_overlay.gd")
const FlightInstrumentsScript := preload("res://src/flight_instruments.gd")
const CockpitDashboardScript := preload("res://src/cockpit_dashboard.gd")
const PauseMenuScript := preload("res://src/pause_menu.gd")
const MainScript := preload("res://src/main.gd")
const PlayerControllerScript := preload("res://src/player_controller.gd")
const HabitatStationScript := preload("res://src/habitat_station.gd")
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
	_run("physics_polar_and_stall_coeffs", _test_physics_polar)
	_run("physics_lift_adds_no_energy", _test_physics_energy)
	_run("physics_realistic_climb", _test_physics_realistic_climb)
	_run("physics_steep_climb_stalls", _test_physics_steep_climb_stalls)
	_run("physics_glide_and_dive", _test_physics_glide_and_dive)
	_run("physics_habitats_reachable", _test_physics_habitats_reachable)
	_run("physics_thrust_retune", _test_physics_thrust_retune)
	_run("balloon_upright_basis", _test_balloon_upright_basis)
	_run("weather_cells_loaded", _test_weather_cells)
	_run("weather_flow_updraft_downdraft_vortex", _test_weather_flow)
	_run("weather_lightning_deeps_vs_calm", _test_weather_lightning)
	_run("physics_extra_wind", _test_physics_extra_wind)
	_run("audio_synthesis", _test_audio_synthesis)
	_run("audio_svf_bandpass", _test_audio_svf_bandpass)
	_run("audio_helmet_wind", _test_audio_helmet_wind)
	_run("radar_projection", _test_radar_projection)
	_run("pilot_animator_poses", _test_pilot_animator_poses)
	_run("pilot_animator_edge_cases", _test_pilot_animator_edge_cases)
	_run("ecosystem_composition", _test_ecosystem_composition)
	_run("expanded_world_variants", _test_expanded_world_variants)
	_run("ecosystem_drift_and_cohesion", _test_ecosystem_drift)
	_run("ecosystem_profiles_and_fallback", _test_ecosystem_profiles)
	_run("ecosystem_wind_drift", _test_ecosystem_wind_drift)
	_run("organism_wind_trail_and_dock_speed", _test_organism_trail_and_dock_speed)
	_run("suit_refuel_profiles", _test_suit_refuel_profiles)
	_run("flight_effects_unit", _test_flight_effects_unit)
	_run("visor_state", _test_visor_state)
	_run("flight_instruments_unit", _test_flight_instruments_unit)
	_run("pause_menu_and_audio_unit", _test_pause_menu_unit)
	_run("suit_relaxed_balance", _test_suit_relaxed_balance)
	_run("audio_electric_engine_and_soft_alarm", _test_audio_engine_alarm)
	_run("cockpit_dashboard_unit", _test_cockpit_dashboard_unit)
	_run("suit_gauges_dashboard", _test_suit_gauges)
	_run("collision_rebound", _test_collision_rebound)
	_run("primary_feathers_orientation", _test_primary_feathers_unit)
	_run("wing_pitch_closure_curve", _test_wing_pitch_closure)
	_run("wing_segment_rotations", _test_wing_segment_rotations)
	_run("expanded_world_data", _test_expanded_world_data)
	_run("impact_shake_and_visor_flash", _test_impact_shake_flash_unit)
	_run("suit_apply_impact", _test_suit_apply_impact)
	_run("audio_impact_thud", _test_audio_impact)
	_run("hud_marker_alpha_unit", _test_marker_alpha_unit)
	_run("lightning_irregular_thresholds", _test_lightning_thresholds)
	_run("thunder_envelope_near_far", _test_thunder_envelope)
	_run("thunder_synthesis_near_vs_far", _test_thunder_synthesis)
	_run("thunder_delay_by_distance", _test_thunder_delay)
	_run("calm_band_factor", _test_calm_band_factor)
	_run("throttle_keys_and_boost", _test_throttle_keys)
	_run("doubled_drafts", _test_doubled_drafts)
	_run("flight_gauges_integrated", _test_flight_gauges_integrated)
	_run("first_person_basis_and_glint", _test_first_person_units)
	_run("helmet_visor_overlay", _test_helmet_visor_overlay)
	_run("acid_wear_halved", _test_acid_wear_halved)
	_run("wing_damage_suit", _test_wing_damage_suit)
	_run("wing_lift_scale_physics", _test_wing_lift_physics)
	_run("wing_damage_hud_dashboard_effects", _test_wing_damage_ui)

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
		_run("pilot_standing_at_spawn", _test_pilot_standing_at_spawn)
		_run("main_scene_smoke", _test_scene_smoke)
		_run("hud_layout_inside_viewport", _test_hud_layout)
		_run("hud_marker_clamp", _test_hud_marker_clamp)
		_run("hud_aoa_and_stall_alarm", _test_hud_aoa_and_stall_alarm)
		_run("chase_camera_vertical_pitch", _test_camera_vertical)
		_run("scene_weather_audio_radar", _test_scene_weather_audio_radar)
		_run("scene_lightning_visuals", _test_scene_lightning_visuals)
		_run("steampunk_pilot", _test_steampunk_pilot)
		_run("steampunk_habitats", _test_steampunk_habitats)
		_run("pilot_launch_and_landing", _test_pilot_launch_and_landing)
		_run("ecosystem_scene_crowns", _test_ecosystem_scene_crowns)
		_run("dock_on_wild_floaters_and_trawler", _test_dock_on_organisms)
		_run("organisms_wind_drift_in_scene", _test_organisms_wind_scene)
		_run("ecosystem_radar_and_hud", _test_ecosystem_radar_hud)
		_run("flight_effects_in_scene", _test_flight_effects_scene)
		_run("hud_phase1_layout", _test_hud_phase1_layout)
		_run("target_cycling", _test_target_cycling)
		_run("pause_menu_in_scene", _test_pause_menu_scene)
		_run("hud_discreet_markers", _test_hud_discreet_markers)
		_run("balloon_closed_loop_in_scene", _test_balloon_closed_loop_scene)
		_run("balloon_upright_in_scene", _test_balloon_upright_scene)
		_run("cloud_decks_3d_and_billows", _test_cloud_decks_scene)
		_run("calm_band_visuals", _test_calm_band_visuals)
		_run("hull_colliders_in_scene", _test_hull_colliders_scene)
		_run("collisions_in_scene", _test_collisions_scene)
		_run("primary_feathers_in_scene", _test_primary_feathers_scene)
		_run("wing_no_vertical_spoilers", _test_wing_no_spoilers_scene)
		_run("wing_3d_articulation_in_scene", _test_wing_articulation_scene)
		_run("wing_balloon_retract_in_scene", _test_wing_balloon_retract_scene)
		_run("opaque_styx_organisms", _test_opaque_organisms_scene)
		_run("new_habitat_styles", _test_new_habitat_styles)
		_run("trawler_variant_models", _test_trawler_variant_models)
		_run("floater_variant_models", _test_floater_variant_models)
		_run("physics_bodies_synced", _test_physics_sync_scene)
		_run("wing_collider_lateral_contact", _test_wing_collider_scene)
		_run("collided_feedback_wiring", _test_collided_wiring_scene)
		_run("drafts_doubled_in_scene", _test_drafts_scene)
		_run("throttle_in_scene", _test_throttle_scene)
		_run("launch_outward_from_habitats_in_scene", _test_launch_outward_scene)
		_run("first_person_camera_in_scene", _test_first_person_scene)
		_run("wing_damage_in_scene", _test_wing_damage_scene)
		_run("scene_performance_budget", _test_scene_performance_budget)
		_run("habitat_lod_physics_and_animation", _test_habitat_lod)
		_run("organism_lod_physics_and_animation", _test_organism_lod)
		_run("shared_materials_lights_and_detail_fade", _test_shared_materials_and_fade)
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
	_check(m.habitats.size() == 18, "18 habitat nel JSON (%d)" % m.habitats.size())
	var high := 0
	var max_alt := 0.0
	for h in m.habitats:
		if float(h["alt_km"]) >= 58.0:
			high += 1
		max_alt = maxf(max_alt, float(h["alt_km"]))
	_check(high == 14, "14 habitat d'alta quota >= 58 km (%d)" % high)
	_approx(max_alt, 62.8, 0.001, "habitat piu' alto a 62.8 km")
	var by_id := {}
	for h in m.habitats:
		by_id[str(h["id"])] = h
	# I 4 habitat storici restano invariati.
	for ref in [["relais_daquillon", 52.0, Vector2(0.0, 0.0), "frontier_aerostat"],
			["causapscal_profondeurs", 46.0, Vector2(320.0, -240.0), "bio_trawler"],
			["poste_saint_laurent", 56.0, Vector2(-360.0, -280.0), "colony_relay"],
			["causapscal_vents", 61.5, Vector2(120.0, -620.0), "colony_aerostat"]]:
		var h: Dictionary = by_id.get(ref[0], {})
		_check(not h.is_empty() and is_equal_approx(float(h["alt_km"]), ref[1]) and (h["pos_xz"] as Vector2).is_equal_approx(ref[2])
			and str(h["style"]) == ref[3], "habitat storico %s invariato" % ref[0])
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
	var t := _simulate_suit(suit, atmo, 60.0, 1.0 / 60.0, 0.0, false)
	_check(suit.status == SuitSystemsScript.Status.OVERHEAT, "OVERHEAT a 42 km")
	_check(t >= 18.0 and t <= 26.0, "a 42 km morte in ~18-26 s (t=%.2f)" % t)
	_approx(suit.suit_heat, 100.0, 0.001, "suit_heat = 100")
	_check(suit.energy > 0.0, "morto con energia ancora disponibile (raffreddamento attivo)")
	var suit2 := SuitSystemsScript.new()
	var t2 := _simulate_suit(suit2, m.sample(43.5), 90.0, 1.0 / 60.0, 0.0, false)
	_check(suit2.status == SuitSystemsScript.Status.OVERHEAT, "OVERHEAT a 43.5 km")
	_check(t2 >= 32.0 and t2 <= 50.0, "a 43.5 km morte in ~32-50 s (t=%.2f)" % t2)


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
	_approx(100.0 - suit.oxygen, SuitSystemsScript.OXYGEN_RATE, 0.0001, "consumo base 0.15 %/s")
	var hot := SuitSystemsScript.new()
	hot.suit_heat = 80.0
	hot.step(0.1, m.sample(52.0), 0.0, false, false)
	_approx((100.0 - hot.oxygen) / 0.1, SuitSystemsScript.OXYGEN_RATE * SuitSystemsScript.OXYGEN_HEAT_MULTIPLIER, 0.0001, "consumo O2 +25% con suit_heat > 50")
	suit.oxygen = 0.1
	suit.step(1.0, atmo, 0.0, false, false)
	_check(suit.status == SuitSystemsScript.Status.HYPOXIA, "oxygen = 0 -> HYPOXIA")
	_check(suit.oxygen == 0.0, "ossigeno non negativo")


func _test_suit_balloon() -> void:
	var m := _model()
	var S := SuitSystemsScript
	_approx(S.BALLOON_GAS_RATE, 0.0, 0.0, "pallone a circuito chiuso: nessuna perdita di gas")
	var suit := S.new()
	_check(suit.can_deploy_balloon(), "pallone disponibile al 100%")
	_check(suit.deploy_balloon(), "dispiegamento riuscito")
	_approx(suit.oxygen, 100.0 - S.BALLOON_O2_COST, 0.0001, "15% di O2 trasferito al pallone")
	_approx(suit.balloon_stored_o2, S.BALLOON_O2_COST, 0.0001, "O2 conservato nel pallone")
	_check(not suit.deploy_balloon(), "secondo dispiegamento rifiutato (pallone gia' gonfio)")
	# 30 s di volo con il pallone aperto: gas e O2 nel pallone invariati.
	var o2_before := suit.oxygen
	_simulate_suit(suit, m.sample(53.0), 30.0, 1.0 / 60.0, 0.0, true)
	_approx(suit.balloon_gas, 100.0, 0.0001, "gas invariato dopo 30 s")
	_approx(suit.balloon_stored_o2, S.BALLOON_O2_COST, 0.0001, "O2 nel pallone invariato dopo 30 s")
	var breathed := o2_before - suit.oxygen
	_approx(breathed, S.OXYGEN_RATE * 30.0, 0.05, "solo consumo respiratorio in 30 s (%.3f)" % breathed)
	var o2_mid := suit.oxygen
	_approx(suit.retract_balloon(), S.BALLOON_O2_COST, 0.0001, "retract restituisce tutto l'O2")
	_approx(suit.oxygen, o2_mid + S.BALLOON_O2_COST, 0.0001, "O2 tornato nelle bombole")
	_approx(suit.balloon_stored_o2, 0.0, 0.0, "pallone vuoto dopo il ritiro")
	_approx(suit.retract_balloon(), 0.0, 0.0, "secondo ritiro: niente da restituire")
	var low := S.new()
	low.oxygen = 15.9
	_check(not low.can_deploy_balloon() and not low.deploy_balloon(), "rifiutato con O2 < 16%")
	_approx(low.oxygen, 15.9, 0.0, "O2 intatto dopo il rifiuto")
	low.oxygen = 16.0
	_check(low.deploy_balloon(), "consentito con O2 = 16%")
	_approx(low.oxygen, 1.0, 0.0001, "O2 = 16 - 15")
	_check(low.can_deploy_balloon(), "pallone gonfio: richiudibile")
	low.reset()
	_approx(low.balloon_stored_o2, 0.0, 0.0, "reset svuota il pallone")
	var dead := S.new()
	dead.kill(S.Status.OVERHEAT)
	_check(not dead.deploy_balloon(), "niente pallone da morto")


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


## Simula un assetto fisso (pitch in gradi) a quota fissa, senza turbolenza.
## Ritorna {v, vy_min, stalled_seen, aoa_deg}.
func _fly_fixed(alt_km: float, pitch_deg: float, throttle: float, seconds: float, v0: Vector3 = Vector3(0.0, 0.0, -30.0)) -> Dictionary:
	var m := _model()
	var atmo := m.sample(alt_km)
	var fp := FlightPhysicsScript.new()
	fp.turbulence_enabled = false
	var basis := _pitched_basis(pitch_deg)
	var v := v0
	var vy_min := INF
	var stalled_seen := false
	var aoa := 0.0
	var dt := 1.0 / 60.0
	for i in range(int(seconds / dt)):
		var r := fp.compute_step(v, basis, atmo, throttle, false, dt)
		v = r["velocity"]
		aoa = float(r["aoa_deg"])
		stalled_seen = stalled_seen or bool(r["is_stalled_aoa"])
		if i >= 60:
			vy_min = minf(vy_min, v.y)
	var wind := Vector3(float(atmo["wind_speed_ms"]) * FlightPhysicsScript.WIND_DRIFT_SCALE, 0.0, 0.0)
	return {"v": v, "airspeed": (v - wind).length(), "vy_min": vy_min, "stalled_seen": stalled_seen, "aoa_deg": aoa}


func _test_physics_polar() -> void:
	var c0 := FlightPhysicsScript.lift_drag_coeffs(0.0)
	_approx(c0.x, FlightPhysicsScript.CL_ZERO, 0.0001, "CL(0) = CL_ZERO")
	_approx(c0.y, FlightPhysicsScript.CD_ZERO + FlightPhysicsScript.INDUCED_DRAG_K * c0.x * c0.x, 0.0001, "CD(0) = CD0 + k CL^2")
	var edge := FlightPhysicsScript.STALL_AOA_RAD
	var below := FlightPhysicsScript.lift_drag_coeffs(edge - 0.0001)
	var above := FlightPhysicsScript.lift_drag_coeffs(edge + 0.0001)
	_check(absf(below.x - above.x) < 0.01 and absf(below.y - above.y) < 0.01, "polare continua alla soglia di stallo")
	var deep := FlightPhysicsScript.lift_drag_coeffs(edge + 0.6)
	_check(deep.x < below.x * 0.75, "la portanza crolla in stallo profondo (%.2f vs %.2f)" % [deep.x, below.x])
	_check(deep.y > below.y + 0.3, "la resistenza cresce in stallo profondo")
	var prev := FlightPhysicsScript.lift_drag_coeffs(-PI)
	var max_jump := 0.0
	for i in range(1, 2001):
		var a := -PI + TAU * float(i) / 2000.0
		var cur := FlightPhysicsScript.lift_drag_coeffs(a)
		if is_nan(cur.x) or is_nan(cur.y):
			_check(false, "polare senza NaN (aoa %.3f)" % a)
		max_jump = maxf(max_jump, maxf(absf(cur.x - prev.x), absf(cur.y - prev.y)))
		if cur.y < FlightPhysicsScript.CD_ZERO - 0.0001 or absf(cur.x) > FlightPhysicsScript.CL_MAX + 0.0001:
			_check(false, "CD >= CD0 e |CL| <= CL_MAX (aoa %.3f)" % a)
		prev = cur
	_check(max_jump < 0.05, "polare senza salti su [-PI, PI] (max %.4f)" % max_jump)
	for bad in [NAN, INF, -INF]:
		var cb := FlightPhysicsScript.lift_drag_coeffs(bad)
		_check(not (is_nan(cb.x) or is_nan(cb.y)), "aoa non finito gestito")
	_check(FlightPhysicsScript.THRUST_MAX_ACCEL * FlightPhysicsScript.THRUST_FACTOR_MAX < FlightPhysicsScript.VENUS_GRAVITY, "spinta massima sotto la gravita' (T/W < 1)")


func _test_physics_energy() -> void:
	# Senza motore, vento e pallone: dE/dt = v . a_aero <= 0 (portanza perpendicolare al flusso).
	var fp := FlightPhysicsScript.new()
	fp.turbulence_enabled = false
	var g := FlightPhysicsScript.VENUS_GRAVITY
	var worst := -INF
	for rho in [0.45, 1.35, 2.73]:
		var atmo := {"density_kg_m3": rho, "alt_km": 52.0, "wind_speed_ms": 0.0, "acid_intensity": 0.0}
		for pitch in [-60.0, -10.0, 0.0, 8.0, 25.0, 60.0]:
			for roll in [0.0, 0.8, 1.5707963]:
				var basis := Basis(Vector3.RIGHT, deg_to_rad(pitch)).rotated(Vector3.FORWARD, roll)
				for v in [Vector3(0, 0, -30), Vector3(4, -6, -22), Vector3(-3, 9, -15), Vector3(0, -20, -5), Vector3(12, 0, 0)]:
					var h := 0.01
					var r := fp.compute_step(v, basis, atmo, 0.0, false, h)
					var a: Vector3 = ((r["velocity"] as Vector3) - v) / h + Vector3.UP * g
					worst = maxf(worst, v.dot(a))
	_check(worst <= 0.001, "forze aerodinamiche solo dissipative senza motore (max dE/dt = %.5f)" % worst)
	# Lungo il flusso agisce solo la resistenza attesa: la portanza non ha componente lungo v_air.
	var max_err := 0.0
	for rho in [0.45, 1.35, 2.73]:
		var atmo := {"density_kg_m3": rho, "alt_km": 52.0, "wind_speed_ms": 0.0, "acid_intensity": 0.0}
		for pitch in [-30.0, -6.0, -3.0, 0.0, 4.0, 12.0, 40.0]:
			for v in [Vector3(0, 0, -30), Vector3(0, 2, -30), Vector3(0, -6, -22), Vector3(0, 9, -15), Vector3(0, -20, -5)]:
				var h := 0.01
				var r := fp.compute_step(v, _pitched_basis(pitch), atmo, 0.0, false, h)
				var a: Vector3 = ((r["velocity"] as Vector3) - v) / h + Vector3.UP * g
				var speed: float = (v as Vector3).length()
				var cd: float = FlightPhysicsScript.lift_drag_coeffs(deg_to_rad(float(r["aoa_deg"]))).y
				var drag: float = 0.5 * rho * speed * speed * FlightPhysicsScript.WING_AREA_OVER_MASS * cd + FlightPhysicsScript.BASE_LINEAR_DRAG * speed
				max_err = maxf(max_err, absf(a.dot((v as Vector3) / speed) + drag))
	_check(max_err < 0.001, "portanza perpendicolare a v_air (errore lungo il flusso %.5f)" % max_err)
	# Fallback a velocita' nulla: nessun NaN.
	var r0 := fp.compute_step(Vector3.ZERO, _pitched_basis(30.0), {"density_kg_m3": 1.3, "alt_km": 52.0}, 1.0, false, 0.016)
	var v0: Vector3 = r0["velocity"]
	_check(not (is_nan(v0.x) or is_nan(v0.y) or is_nan(v0.z)), "aria ferma: fallback senza NaN")
	_approx(float(r0["aoa_deg"]), 0.0, 0.0001, "aoa nullo da fermo")
	_check(not bool(r0["is_stalled_aoa"]), "nessuno stallo aerodinamico da fermo")


func _test_physics_realistic_climb() -> void:
	var r := _fly_fixed(52.0, 12.0, 1.0, 15.0)
	var vy := (r["v"] as Vector3).y
	_check(vy >= 1.5 and vy <= 11.0, "salita moderata a 12 gradi (vy=%.2f)" % vy)
	_check(not bool(r["stalled_seen"]) or vy > 0.0, "cabrata dolce senza stallo persistente")
	var r20 := _fly_fixed(52.0, 20.0, 1.0, 30.0)
	_check((r20["v"] as Vector3).y < 12.0, "nessuna salita da razzo a 20 gradi (vy=%.2f)" % (r20["v"] as Vector3).y)


func _test_physics_thrust_retune() -> void:
	var F := FlightPhysicsScript
	_check(F.THRUST_MAX_ACCEL == 4.5 and F.THRUST_DENSITY_REF == 0.45 and F.THRUST_FACTOR_MAX == 1.15, "spinta 4.5 / 0.45 / 1.15")
	_approx(F.THRUST_MAX_ACCEL * F.THRUST_FACTOR_MAX, 5.175, 0.0001, "spinta massima 5.175 m/s^2")
	var m := _model()
	var rho615 := float(m.sample(61.5)["density_kg_m3"])
	var t615 := F.THRUST_MAX_ACCEL * clampf(rho615 / F.THRUST_DENSITY_REF, F.THRUST_FACTOR_MIN, F.THRUST_FACTOR_MAX)
	var old615 := 4.2 * clampf(rho615 / 0.55, F.THRUST_FACTOR_MIN, F.THRUST_FACTOR_MAX)
	_check(t615 / old615 > 1.25, "spinta a 61.5 km +31%% (%.2f vs %.2f)" % [t615, old615])
	var rho66 := float(m.sample(66.0)["density_kg_m3"])
	_check(F.THRUST_MAX_ACCEL * clampf(rho66 / F.THRUST_DENSITY_REF, F.THRUST_FACTOR_MIN, F.THRUST_FACTOR_MAX) < F.VENUS_GRAVITY * 0.5, "a 66 km spinta < g/2")


func _test_physics_steep_climb_stalls() -> void:
	for pitch in [50.0, 60.0]:
		var r := _fly_fixed(52.0, pitch, 1.0, 12.0)
		_check(bool(r["stalled_seen"]), "stallo aerodinamico a %.0f gradi" % pitch)
		_check(float(r["vy_min"]) < 0.0, "a %.0f gradi vy diventa negativa entro 12 s (min %.2f)" % [pitch, r["vy_min"]])
		_check(float(r["airspeed"]) < 30.0, "la cabrata ripida consuma velocita' (%.1f m/s)" % r["airspeed"])


func _test_physics_glide_and_dive() -> void:
	var glide := _fly_fixed(52.0, -4.0, 0.0, 60.0)
	var vy := (glide["v"] as Vector3).y
	_check(vy >= -7.0 and vy <= -1.2, "planata a motore spento (vy=%.2f)" % vy)
	_check(float(glide["airspeed"]) / absf(vy) >= 4.0, "efficienza di planata >= 4 (%.2f)" % (float(glide["airspeed"]) / absf(vy)))
	_check(not bool(glide["stalled_seen"]), "planata senza stallo")
	var dive45 := _fly_fixed(45.0, -60.0, 0.0, 60.0)
	var dive60 := _fly_fixed(60.0, -60.0, 0.0, 60.0)
	_check(float(dive45["airspeed"]) > 30.0, "la picchiata accelera oltre la crociera")
	_check(float(dive60["airspeed"]) - float(dive45["airspeed"]) >= 12.0,
		"velocita' terminale piu' bassa nell'aria densa (45 km %.1f vs 60 km %.1f)" % [dive45["airspeed"], dive60["airspeed"]])


func _test_physics_habitats_reachable() -> void:
	var m := _model()
	for pitch in [10.0, 12.0, 14.0]:
		var fp := FlightPhysicsScript.new()
		fp.turbulence_enabled = false
		var basis := _pitched_basis(pitch)
		var y := m.altitude_km_to_world_y(52.0)
		var v := Vector3(0.0, 0.0, -30.0)
		var dt := 1.0 / 60.0
		var t := 0.0
		var max_vy := -INF
		var vy_top := 0.0
		# Habitat piu' alto dell'arcipelago espanso (62.8 km).
		var top_alt := 0.0
		for h in m.habitats:
			top_alt = maxf(top_alt, float(h["alt_km"]))
		while t < 180.0 and m.world_y_to_altitude_km(y) < top_alt:
			v = fp.compute_step(v, basis, m.sample(m.world_y_to_altitude_km(y)), 1.0, false, dt)["velocity"]
			y += v.y * dt
			t += dt
			max_vy = maxf(max_vy, v.y)
			vy_top = v.y
		_check(top_alt >= 62.8 and m.world_y_to_altitude_km(y) >= top_alt and t < 60.0, "habitat a %.1f km raggiungibile a %.0f gradi in < 60 s (t=%.1f s)" % [top_alt, pitch, t])
		_check(max_vy < 12.0, "rateo di salita mai da razzo (max %.2f)" % max_vy)
		_check(vy_top < max_vy - 0.5, "il rateo cala salendo verso l'habitat piu' alto (%.2f vs max %.2f)" % [vy_top, max_vy])


# --- Ecosistema (EcosystemModel, SuitSystems.refuel con profilo) ---------------------

func _ecosystem() -> EcosystemModelScript:
	var eco := EcosystemModelScript.new()
	_check(eco.load_from_file("res://data/venus_atmosphere.json") == OK, "ecosystem caricato dal JSON")
	return eco


func _test_ecosystem_composition() -> void:
	var eco := _ecosystem()
	var W := EcosystemModelScript.KIND_WILD_FLOATER
	var T := EcosystemModelScript.KIND_TRAWLER
	var solo_r: Array = []
	for o in eco.organisms:
		if str(o["kind"]) == W and str(o["group_id"]).is_empty():
			solo_r.append(float(o["radius_m"]))
	_check(solo_r.size() >= 3, "almeno 3 wild floaters singoli (%d)" % solo_r.size())
	_check(solo_r.min() <= 6.0 and solo_r.max() >= 20.0, "singoli da piccoli a molto grandi (%.1f..%.1f)" % [solo_r.min(), solo_r.max()])
	var flocks := 0
	var herds := 0
	for g in eco.groups:
		var radii: Array = []
		for o in eco.organisms:
			if str(o["group_id"]) == str(g["id"]):
				radii.append(float(o["radius_m"]))
		if str(g["kind"]) == W:
			flocks += 1
			_check(radii.size() >= 4 and radii.min() <= 6.0 and radii.max() >= 15.0, "branco %s: >= 4 membri di taglia mista" % g["id"])
		else:
			herds += 1
			_check(radii.size() >= 3 and radii.min() >= 10.0, "mandria %s: >= 3 trawlers grandi" % g["id"])
	_check(flocks >= 2 and herds >= 2, "almeno 2 branchi e 2 mandrie (%d, %d)" % [flocks, herds])
	_check(eco.count_kind(T) >= 6, "trawlers presenti")
	# Nessun organismo vicino ai pad degli habitat, lungo tutta l'orbita di deriva.
	var m := _model()
	var worst := INF
	for o in eco.organisms:
		for h in m.habitats:
			var xz: Vector2 = h["pos_xz"]
			var pad := Vector3(xz.x, m.altitude_km_to_world_y(float(h["alt_km"])), xz.y)
			_check((o["base_center"] as Vector3 + o["member_offset"] as Vector3).distance_to(pad) >= 35.0, "centro di %s lontano da %s" % [o["id"], h["id"]])
			# Piu' giri del corridoio del vento (0..1200 s) con ricircolo di gruppo.
			for i in range(601):
				var p := EcosystemModelScript.compute_wrapped_position(o, float(i) * 2.0)
				worst = minf(worst, p.distance_to(pad) - float(o["radius_m"]))
	_check(worst >= 35.0, "deriva lontana dai pad (margine minimo %.1f m)" % worst)
	# Nessuna collisione tra organismi (anche di gruppi diversi) su 0..1200 s.
	var min_gap := INF
	for i in range(601):
		var t := float(i) * 2.0
		var pos: Array[Vector3] = []
		for o in eco.organisms:
			pos.append(EcosystemModelScript.compute_wrapped_position(o, t))
		for a in range(pos.size()):
			for b in range(a + 1, pos.size()):
				min_gap = minf(min_gap, pos[a].distance_to(pos[b]) - float(eco.organisms[a]["radius_m"]) - float(eco.organisms[b]["radius_m"]))
	_check(min_gap > 2.0, "organismi separati (gap minimo %.1f m)" % min_gap)


## Spazio espanso: dati e varianti (trawler / floater) dell'ecosistema.
func _test_expanded_world_variants() -> void:
	var E := EcosystemModelScript
	for v in ["standard", "bathyscaphe", "siphonophore", "dredge_brig"]:
		_check(E.variant_for(E.KIND_TRAWLER, v) == v, "variante trawler %s valida" % v)
	for v in ["standard", "crowned", "lantern"]:
		_check(E.variant_for(E.KIND_WILD_FLOATER, v) == v, "variante floater %s valida" % v)
	_check(E.variant_for(E.KIND_TRAWLER, "crowned") == "standard" and E.variant_for(E.KIND_WILD_FLOATER, "bathyscaphe") == "standard",
		"variante di un altro tipo -> standard")
	_check(E.variant_for(E.KIND_TRAWLER, "") == "standard" and E.variant_for(E.KIND_WILD_FLOATER, "boh") == "standard", "variante ignota -> standard")
	var bare := E.new()
	bare.load_from_dict({"ecosystem": {"solo_floaters": [{"id": "a", "alt_km": 55.0, "pos_xz": [0.0, 0.0], "radius_m": 10.0, "variant": "lantern"},
		{"id": "b", "alt_km": 55.0, "pos_xz": [500.0, 0.0], "radius_m": 10.0}]}})
	_check(str(bare.organisms[0]["variant"]) == "lantern" and str(bare.organisms[1]["variant"]) == "standard", "variante letta dal singolo (default standard)")
	var eco := _ecosystem()
	var counts := {}
	for o in eco.organisms:
		var key := "%s:%s" % [o["kind"], o["variant"]]
		counts[key] = int(counts.get(key, 0)) + 1
	_check(int(counts.get("trawler:standard", 0)) == 16, "16 trawlers standard (%s)" % counts)
	_check(int(counts.get("trawler:bathyscaphe", 0)) == 6 and int(counts.get("trawler:dredge_brig", 0)) == 6 and int(counts.get("trawler:siphonophore", 0)) == 3,
		"6 batiscafi, 6 brigantini, 3 sifonofori (%s)" % counts)
	_check(int(counts.get("wild_floater:crowned", 0)) > 0 and int(counts.get("wild_floater:lantern", 0)) > 0, "floater crowned e lantern presenti")
	# Gruppi nuovi: coureurs distinti, quote 45.6-47.0 km, mandrie distanziate > 700 m.
	var centers: Array = []
	for id in ["herd_tremblay_abysse", "herd_marechal_fosse", "herd_bouchard_derive", "herd_desrosiers_soufre", "herd_vaillancourt_styx"]:
		var found := false
		for o in eco.organisms:
			if str(o["group_id"]) == id and int(o["member_index"]) == 0:
				found = true
				var c: Vector3 = o["base_center"]
				_check(float(o["alt_km"]) >= 45.6 and float(o["alt_km"]) <= 47.0, "%s tra 45.6 e 47.0 km" % id)
				centers.append(Vector2(c.x, c.z))
		_check(found, "mandria %s presente" % id)
	for i in range(centers.size()):
		for j in range(i + 1, centers.size()):
			_check((centers[i] as Vector2).distance_to(centers[j]) > 700.0, "mandrie nuove distanziate > 700 m")
	# Celle nuove: nessuna sul pad di un habitat (anche con la copia di riserva).
	var m := _model()
	var w := _weather()
	for c: Dictionary in w.cells:
		for h in m.habitats:
			var cxz: Vector2 = c["pos_xz"] as Vector2
			var inside_alt := absf(float(h["alt_km"]) - float(c["alt_km"])) < float(c["height_km"]) * 0.5
			_check(not (inside_alt and cxz.distance_to(h["pos_xz"] as Vector2) < float(c["radius_m"]) + 20.0), "%s non copre %s" % [c["id"], h["id"]])
	# Habitat nuovi: >= 500 m tra loro e da tutti gli altri.
	var new_ids := ["fleche_val_dor", "catamaran_lac_st_jean", "observatoire_charlevoix", "aiguille_saguenay", "catamaran_rimouski",
		"observatoire_tadoussac", "tour_magog", "catamaran_ungava"]
	for a in m.habitats:
		if not (str(a["id"]) in new_ids):
			continue
		for b in m.habitats:
			if str(a["id"]) != str(b["id"]):
				_check((a["pos_xz"] as Vector2).distance_to(b["pos_xz"] as Vector2) >= 500.0, "%s a >= 500 m da %s" % [a["id"], b["id"]])
	var styles := {}
	for h in m.habitats:
		styles[str(h["style"])] = int(styles.get(str(h["style"]), 0)) + 1
	_check(int(styles.get("colony_spire", 0)) == 3 and int(styles.get("colony_catamaran", 0)) == 3 and int(styles.get("colony_observatory", 0)) == 2,
		"3 guglie, 3 catamarani, 2 osservatori (%s)" % styles)


## I tre nuovi stili di habitat: collider, approccio al pad libero, elementi rotanti.
func _test_new_habitat_styles() -> void:
	var expect := {"colony_spire": [4, 3], "colony_catamaran": [4, 2], "colony_observatory": [3, 2]}
	for st_name: String in expect:
		var st := HabitatStation.new()
		st.configure({"id": "t_" + st_name, "name": st_name, "style": st_name, "alt_km": 60.0}, 800.0)
		root.add_child(st)
		var hull := st.get_node_or_null("HullBody") as StaticBody3D
		_check(hull != null, "%s: HullBody" % st_name)
		if hull != null:
			_check(hull.get_child_count() == int(expect[st_name][0]), "%s: %d forme di collisione (%d)" % [st_name, int(expect[st_name][0]), hull.get_child_count()])
			_check(_pad_clearance_hits(st, hull) == 0, "%s: approccio al pad libero" % st_name)
			_check(_all_unscaled(st), "%s: forme fisiche non scalate" % st_name)
			# Nessuna forma tocca il cilindro d'approccio (r 10.5, y -0.5..11).
			for box in _local_shape_aabbs(st, hull):
				var clear_r := HabitatStation.PAD_CLEAR_RADIUS
				var above := box.position.y >= HabitatStation.PAD_CLEAR_Y_MAX
				var x_clear := box.end.x < -clear_r or box.position.x > clear_r
				var z_clear := box.end.z < -clear_r or box.position.z > clear_r
				_check(above or x_clear or z_clear, "%s: collider fuori dall'approccio (%s)" % [st_name, box])
		_check(st.get_node_or_null("PadBody") != null and st.get_node_or_null("DockArea") != null, "%s: PadBody e DockArea" % st_name)
		_check((st.get("_spinners") as Array).size() >= int(expect[st_name][1]), "%s: elementi rotanti (%d)" % [st_name, (st.get("_spinners") as Array).size()])
		var beacon_ok := {"colony_spire": Color(0.55, 0.95, 0.85), "colony_catamaran": Color(1.0, 0.82, 0.45), "colony_observatory": Color(0.75, 0.72, 1.0)}
		_check((st.get("beacon_color") as Color).is_equal_approx(beacon_ok[st_name]), "%s: colore del faro" % st_name)
		# Ricchezza pre-bake (baked_*) e pochi draw call post-bake.
		_check(st.baked_metallic_part_count >= 20, "%s: parti metalliche steampunk (%d)" % [st_name, st.baked_metallic_part_count])
		_check(st.baked_part_count >= 60, "%s: geometria ricca (%d parti)" % [st_name, st.baked_part_count])
		var post_bake := st.find_children("*", "MeshInstance3D", true, false).size()
		_check(post_bake <= 25, "%s: <= 25 MeshInstance3D dopo il baking (%d)" % [st_name, post_bake])
		st.free()
	# Catamarano: due scafi gemelli a z = +-17 m.
	var cat := HabitatStation.new()
	cat.configure({"id": "t_cat", "name": "cat", "style": "colony_catamaran", "alt_km": 60.0}, 800.0)
	root.add_child(cat)
	var zs: Array = []
	for cs in cat.get_node("HullBody").get_children():
		if (cs as CollisionShape3D).shape is CapsuleShape3D:
			zs.append(snappedf((cs as CollisionShape3D).position.z, 0.01))
	zs.sort()
	_check(zs == [-17.0, 17.0], "catamarano: due scafi gemelli a z = +-17 (%s)" % [zs])
	cat.free()


## Quattro modelli di trawler: collider sotto la corona a ogni raggio, opachi, con CrownRing e reti.
func _test_trawler_variant_models() -> void:
	var E := EcosystemModelScript
	var F := FloatingOrganismScript
	_check(F.TRAWLER_BATHY_SKIN.is_equal_approx(Color(0.16, 0.27, 0.34)), "pelle del batiscafo blu-petrolio")
	_check(F.TRAWLER_SIPHON_SKIN.is_equal_approx(Color(0.32, 0.36, 0.20)) and F.TRAWLER_SIPHON_SAC.is_equal_approx(Color(0.58, 0.44, 0.22)), "colori del sifonoforo")
	_check(F.TRAWLER_BRIG_SKIN.is_equal_approx(Color(0.20, 0.32, 0.26)), "pelle del brigantino")
	for v in ["standard", "bathyscaphe", "siphonophore", "dredge_brig"]:
		for r: float in [4.0, 11.0, 14.5, 30.0]:
			var o := FloatingOrganism.new()
			o.configure({"id": "t_%s_%d" % [v, int(r)], "kind": "trawler", "radius_m": r, "variant": v, "alt_km": 46.0}, null)
			root.add_child(o)
			var label := "%s r=%.1f" % [v, r]
			_check(str(o.get("variant")) == v, "%s: variante applicata" % label)
			var hull := o.get_node_or_null("HullBody") as StaticBody3D
			_check(hull != null and hull.get_child_count() == F.trawler_hull_shape_count(v), "%s: %d forme di scafo" % [label, F.trawler_hull_shape_count(v)])
			if hull != null:
				var top_max := -INF
				for box in _local_shape_aabbs(o, hull):
					top_max = maxf(top_max, box.end.y)
				_check(top_max <= float(o.get("crown_top_y")) - F.CROWN_BODY_THICKNESS + 0.001, "%s: scafo sotto la corona (%.2f)" % [label, top_max])
				_check(_all_unscaled(o), "%s: forme fisiche non scalate" % label)
			var dome := o.get_node_or_null("Dome") as MeshInstance3D
			_check(dome != null and absf(dome.get_aabb().end.y - float(o.get("crown_top_y"))) < 0.01, "%s: cupola centrata alla corona" % label)
			_check(o.get_node_or_null("CrownRing") != null and o.get_node_or_null("CrownBody") != null and o.get_node_or_null("DockArea") != null, "%s: corona e DockArea" % label)
			_check((o.get("_tentacles") as Array).size() >= 4, "%s: reti in _tentacles" % label)
			var alpha := 0
			for pair in _mesh_materials(o):
				if (pair[1] as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					alpha += 1
			_check(alpha == 0, "%s: tutte le mesh opache (%d)" % [label, alpha])
			o.free()
	# Variante ignota -> modello standard.
	var odd := FloatingOrganism.new()
	odd.configure({"id": "t_odd", "kind": "trawler", "radius_m": 12.0, "variant": "galeone"}, null)
	root.add_child(odd)
	_check(str(odd.get("variant")) == "standard" and odd.get_node_or_null("Gondola") != null, "variante ignota -> standard")
	odd.free()
	# Geometria di riferimento dei modelli.
	var ch := F.siphonophore_chambers(14.0, 14.0 * 0.58)
	_check(ch.size() == 4 and ch[0].x < ch[1].x and ch[2].x < ch[3].x, "4 camere ordinate lungo X")
	_check(F.bathysphere_center(14.0, 8.12).y < -8.12, "batisfera sotto la gondola/ventre")
	_check(F.brig_outrigger_center(14.0, 8.12, 1.0).z > 0.0 and F.brig_outrigger_center(14.0, 8.12, -1.0).z < 0.0, "outrigger su lati opposti")
	# Eliche del batiscafo animate.
	var bathy := FloatingOrganism.new()
	bathy.configure({"id": "t_bathy", "kind": "trawler", "radius_m": 13.0, "variant": "bathyscaphe"}, null)
	root.add_child(bathy)
	var rotors: Array = bathy.get("_rotors")
	var before := (rotors[0] as Node3D).basis
	bathy.call("_process", 0.1)
	_check(rotors.size() == 2 and not (rotors[0] as Node3D).basis.is_equal_approx(before), "eliche del batiscafo ruotano")
	bathy.free()


## Varianti dei wild floater: dettagli opachi aggiuntivi, nodi attesi dai test preservati.
func _test_floater_variant_models() -> void:
	for v in ["standard", "crowned", "lantern", "boh"]:
		var o := FloatingOrganism.new()
		o.configure({"id": "f_" + v, "kind": "wild_floater", "radius_m": 14.0, "variant": v, "alt_km": 55.0}, null)
		root.add_child(o)
		var want: String = v if v in ["crowned", "lantern"] else "standard"
		_check(str(o.get("variant")) == want, "floater %s: variante %s" % [v, want])
		for n in ["Dome", "BellSkirt", "CoreSac", "CrownMembrane", "CrownBody", "HullBody", "DockArea"]:
			_check(o.get_node_or_null(n) != null, "floater %s: nodo %s" % [v, n])
		var crests := 0
		var csacs := 0
		var rims := 0
		var lobes := 0
		for c in o.get_children():
			var nm := str(c.name)
			crests += 1 if nm.begins_with("GoldCrest_") else 0
			csacs += 1 if nm.begins_with("CrestSac_") else 0
			rims += 1 if nm.begins_with("RimLantern_") else 0
			lobes += 1 if nm.begins_with("MarginLobe_") else 0
		_check(lobes >= 6 and lobes <= 8, "floater %s: corona di 6..8 lobi (%d)" % [v, lobes])
		_check(crests == (8 if want == "crowned" else 0) and csacs == (6 if want == "crowned" else 0), "floater %s: coste d'ottone (%d, %d)" % [v, crests, csacs])
		_check(rims == (12 if want == "lantern" else 0), "floater %s: lanterne sul bordo (%d)" % [v, rims])
		var alpha := 0
		for pair in _mesh_materials(o):
			if (pair[1] as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				alpha += 1
		_check(alpha == 0, "floater %s: tutte le mesh opache" % v)
		var sacs: Array = o.get("_sacs")
		for sac: Node3D in sacs:
			_check(sac is MeshInstance3D, "floater %s: sacca e' una mesh" % v)
		o.free()


func _test_ecosystem_drift() -> void:
	var eco := _ecosystem()
	var dt := 0.05
	for o in eco.organisms:
		var prev := EcosystemModelScript.compute_position(o, 0.0)
		var max_step := 0.0
		var vel_err := 0.0
		for i in range(1, 1200):
			var t := float(i) * dt
			var p := EcosystemModelScript.compute_position(o, t)
			max_step = maxf(max_step, p.distance_to(prev))
			var fd := (EcosystemModelScript.compute_position(o, t + 0.05) - EcosystemModelScript.compute_position(o, t - 0.05)) / 0.1
			vel_err = maxf(vel_err, fd.distance_to(EcosystemModelScript.compute_velocity(o, t)))
			prev = p
		var vmax := float(o["wind_vx"]) * (1.0 + EcosystemModelScript.WIND_GUST_RATIO) + float(o["drift_speed_ms"]) + 1.0
		_check(max_step <= vmax * dt, "%s: deriva continua (passo max %.3f m)" % [o["id"], max_step])
		var min_vx := INF
		for i in range(0, 1200, 3):
			min_vx = minf(min_vx, EcosystemModelScript.compute_velocity(o, float(i) * 0.5).x)
		_check(min_vx > 0.0, "%s: sempre sottovento +X (vx min %.2f)" % [o["id"], min_vx])
		_check(vel_err < 0.01, "%s: velocita' = derivata della posizione (err %.4f)" % [o["id"], vel_err])
		_check(EcosystemModelScript.compute_position(o, 30.0).distance_to(EcosystemModelScript.compute_position(o, 0.0)) > 1.0, "%s: l'organismo si muove" % o["id"])
		for bad in [NAN, INF, -INF]:
			_check(EcosystemModelScript.compute_position(o, bad).is_finite() and EcosystemModelScript.compute_velocity(o, bad).is_finite(), "%s: t non finito gestito" % o["id"])
	# Coesione: la distanza media tra i membri di ogni gruppo resta stabile nel tempo.
	for g in eco.groups:
		var members: Array = []
		for o in eco.organisms:
			if str(o["group_id"]) == str(g["id"]):
				members.append(o)
		var d0 := _mean_pair_distance(members, 0.0)
		var spread := 0.0
		for i in range(121):
			spread = maxf(spread, absf(_mean_pair_distance(members, float(i) * 5.0) - d0))
		_check(spread < 3.0, "gruppo %s coeso anche dopo i ricircoli (scarto max %.2f m su %.1f m)" % [g["id"], spread, d0])
		# Il ricircolo sposta tutto il gruppo insieme.
		for i in range(121):
			var t := float(i) * 5.0
			var shifts := {}
			for o in members:
				shifts[snappedf((EcosystemModelScript.compute_position(o, t) - EcosystemModelScript.compute_wrapped_position(o, t)).x, 0.01)] = true
			if shifts.size() != 1:
				_check(false, "gruppo %s spezzato dal ricircolo a t=%.0f" % [g["id"], t])
				break


func _test_ecosystem_wind_drift() -> void:
	var E := EcosystemModelScript
	_check(E.WIND_DRIFT_SCALE == FlightPhysicsScript.WIND_DRIFT_SCALE, "stessa scala del vento di FlightPhysics")
	_check(E.WIND_COUPLING_FLOATER == 0.9 and E.WIND_COUPLING_TRAWLER == 0.65, "accoppiamenti 0.90 / 0.65")
	_check(E.CORRIDOR_X_MAX - E.CORRIDOR_X_MIN == E.CORRIDOR_SPAN_M and E.CORRIDOR_SPAN_M == 6400.0 and E.CORRIDOR_X_MIN == -3200.0 and E.CORRIDOR_X_MAX == 3200.0, "corridoio -3200..3200 m")
	# Campionamento del vento dagli strati.
	var layers := [{"alt_km": 55.0, "wind_speed_ms": 75.0}, {"alt_km": 50.0, "wind_speed_ms": 65.0}, {"alt_km": 60.0, "wind_speed_ms": 90.0}]
	_approx(E.sample_wind_speed_ms(layers, 52.5), 70.0, 0.0001, "vento interpolato a 52.5 km")
	_approx(E.sample_wind_speed_ms(layers, 30.0), 65.0, 0.0001, "vento clampato sotto")
	_approx(E.sample_wind_speed_ms(layers, 80.0), 90.0, 0.0001, "vento clampato sopra")
	_approx(E.sample_wind_speed_ms([], 52.0), E.DEFAULT_WIND_SPEED_MS, 0.0, "fallback senza strati")
	_approx(E.sample_wind_speed_ms(layers, NAN), E.DEFAULT_WIND_SPEED_MS, 0.0, "fallback con quota NaN")
	_approx(E.sample_wind_speed_ms([42, {"alt_km": "x"}], 52.0), E.DEFAULT_WIND_SPEED_MS, 0.0, "strati malformati")
	_approx(E.wind_drift_vx(E.KIND_WILD_FLOATER, 75.0), 75.0 * 0.12 * 0.9, 0.0001, "deriva floater")
	_approx(E.wind_drift_vx(E.KIND_TRAWLER, 75.0), 75.0 * 0.12 * 0.65, 0.0001, "deriva trawler")
	_check(E.wind_drift_vx(E.KIND_WILD_FLOATER, NAN) > 0.0 and E.wind_drift_vx(E.KIND_TRAWLER, -10.0) == 0.0, "vento non finito o negativo gestito")
	# Ricircolo.
	_approx(E.corridor_wrap_shift(0.0), 0.0, 0.0, "nessuno shift dentro il corridoio")
	_approx(E.corridor_wrap_shift(3199.0), 0.0, 0.0, "ancora dentro a 3199 m")
	_approx(E.corridor_wrap_shift(3201.0), 6400.0, 0.0, "oltre il bordo sottovento: rientra")
	_approx(E.corridor_wrap_shift(-3250.0), -6400.0, 0.0, "oltre il bordo sopravento")
	_approx(E.corridor_wrap_shift(NAN), 0.0, 0.0, "x NaN gestito")
	# Dati reali: vento per quota e tipo.
	var eco := _ecosystem()
	var by_id := {}
	for o in eco.organisms:
		by_id[str(o["id"])] = o
		_check(float(o["wind_vx"]) > 0.0, "%s: deriva positiva" % o["id"])
	var high: Dictionary = by_id.get("floater_solitaire_haut", {})
	var low: Dictionary = by_id.get("flock_soufre_profond_0", {})
	var herd: Dictionary = by_id.get("herd_st_laurent_temperate_0", {})
	var young: Dictionary = by_id.get("floater_jeune_errant", {})
	if high.is_empty() or low.is_empty() or herd.is_empty() or young.is_empty():
		_check(false, "organismi di riferimento presenti")
		return
	_check(float(high["wind_vx"]) > float(low["wind_vx"]) + 1.0, "floater a 57.5 km piu' veloce di quello a 49.2 km (%.2f vs %.2f)" % [high["wind_vx"], low["wind_vx"]])
	_check(float(young["wind_vx"]) > float(herd["wind_vx"]) + 1.5, "floater piu' veloce del trawler a quota simile (%.2f vs %.2f)" % [young["wind_vx"], herd["wind_vx"]])
	for o in eco.organisms:
		var vx := float(o["wind_vx"])
		if str(o["kind"]) == E.KIND_TRAWLER:
			_check(vx >= 4.3 and vx <= 5.6, "%s: trawler 4.3-5.5 m/s (%.2f)" % [o["id"], vx])
		else:
			# Fino a ~9.8 m/s per i floater d'alta quota (vento ~90 m/s a 60 km).
			_check(vx >= 6.7 and vx <= 10.0, "%s: floater 6.8-9.8 m/s (%.2f)" % [o["id"], vx])
	# Membri dello stesso gruppo: stessa deriva.
	for g in eco.groups:
		var vxs := {}
		for o in eco.organisms:
			if str(o["group_id"]) == str(g["id"]):
				vxs[float(o["wind_vx"])] = true
		_check(vxs.size() == 1, "gruppo %s: deriva condivisa" % g["id"])
	# Spec senza wind_vx: calcolata da kind e wind_speed_ms.
	var bare := {"kind": E.KIND_TRAWLER, "wind_speed_ms": 70.0, "drift_radius_m": 50.0, "drift_speed_ms": 2.0}
	_approx(E.compute_velocity(bare, 0.0).x, E.wind_drift_vx(E.KIND_TRAWLER, 70.0) + 2.0 / 50.0 * minf(12.5, E.wind_drift_vx(E.KIND_TRAWLER, 70.0) * 0.14 / (2.0 / 50.0)), 0.0001, "deriva da kind e vento")


func _test_organism_trail_and_dock_speed() -> void:
	var F := FloatingOrganismScript
	var tr := F.wind_trail_angles(Vector2(8.0, 0.0))
	_check(tr.y < -0.25, "deriva +X: tentacoli indietro (rot_z %.3f)" % tr.y)
	_approx(tr.x, 0.0, 0.0001, "nessuna inclinazione laterale senza deriva su Z")
	_check(F.wind_trail_angles(Vector2(0.0, 6.0)).x > 0.2, "deriva +Z: inclinazione su X")
	var big := F.wind_trail_angles(Vector2(500.0, -500.0))
	_approx(big.y, -F.TENTACLE_TRAIL_MAX, 0.0001, "inclinazione clampata (Z)")
	_approx(big.x, -F.TENTACLE_TRAIL_MAX, 0.0001, "inclinazione clampata (X)")
	for bad: float in [NAN, INF, -INF]:
		var b := F.wind_trail_angles(Vector2(bad, bad))
		_check(b.is_finite() and b == Vector2.ZERO, "deriva non finita gestita")
	# Velocita' relativa d'attracco.
	var P := PlayerControllerScript
	var org: Node3D = F.new()
	var eco := _ecosystem()
	org.call("configure", eco.organisms[0])
	var drift: Vector3 = org.call("get_drift_velocity")
	var pilot_v := drift + Vector3(12.0, 0.0, 0.0)
	_approx(P.relative_approach_speed(pilot_v, org), 12.0, 0.0001, "velocita' relativa al floater in deriva")
	_check(pilot_v.length() > 12.0, "la velocita' assoluta e' maggiore")
	var habitat := Node3D.new()
	_approx(P.relative_approach_speed(Vector3(20.0, 0.0, 0.0), habitat), 20.0, 0.0001, "habitat statico: velocita' assoluta")
	_approx(P.relative_approach_speed(Vector3(3.0, 4.0, 0.0), null), 5.0, 0.0001, "senza stazione")
	_check(is_finite(P.relative_approach_speed(Vector3(NAN, 0.0, 0.0), org)), "velocita' pilota NaN gestita")
	# Ricircolo congelato con il pilota posato.
	org.call("set_pilot_docked", true)
	_check(bool(org.get("has_docked_pilot")), "set_pilot_docked(true)")
	org.free()
	habitat.free()


func _mean_pair_distance(members: Array, t: float) -> float:
	var total := 0.0
	var n := 0
	for i in range(members.size()):
		for j in range(i + 1, members.size()):
			total += EcosystemModelScript.compute_wrapped_position(members[i], t).distance_to(EcosystemModelScript.compute_wrapped_position(members[j], t))
			n += 1
	return total / float(maxi(n, 1))


func _test_ecosystem_profiles() -> void:
	var E := EcosystemModelScript
	_approx(E.crown_top_y(E.KIND_WILD_FLOATER, 10.0), 10.0 * E.DOME_HEIGHT_RATIO, 0.0001, "corona wild floater")
	_approx(E.crown_top_y(E.KIND_TRAWLER, 10.0), 10.0 * E.TRAWLER_DOME_RATIO, 0.0001, "corona trawler")
	_approx(E.crown_top_y(E.KIND_WILD_FLOATER, NAN), E.MIN_RADIUS_M * E.DOME_HEIGHT_RATIO, 0.0001, "raggio NaN clampato")
	var wf := E.refuel_profile_for_kind(E.KIND_WILD_FLOATER)
	_check(wf == {"energy": 0.0, "oxygen": 0.6, "balloon_gas": 0.45, "cooling": 0.5, "acid_repair": 0.0, "wing_repair": 0.0}, "profilo wild floater")
	var tr := E.refuel_profile_for_kind(E.KIND_TRAWLER)
	_check(tr == {"energy": 0.65, "oxygen": 0.85, "balloon_gas": 0.85, "cooling": 0.8, "acid_repair": 0.6, "wing_repair": 0.0}, "profilo trawler")
	_check(E.refuel_profile_for_kind("habitat") == {"energy": 1.0, "oxygen": 1.0, "balloon_gas": 1.0, "cooling": 1.0, "acid_repair": 1.0, "wing_repair": 1.0}, "profilo habitat")
	wf["energy"] = 9.0
	_check(float(E.refuel_profile_for_kind(E.KIND_WILD_FLOATER)["energy"]) == 0.0, "profili restituiti come copie")
	# Dati mancanti o malformati: ecosistema di riserva, nessun crash.
	var eco := E.new()
	eco.load_from_dict({})
	_check(eco.count_kind(E.KIND_WILD_FLOATER) >= 2 and eco.count_kind(E.KIND_TRAWLER) >= 3, "ecosistema di riserva senza dati")
	eco.load_from_dict({"ecosystem": {"solo_floaters": [42, {"id": "x", "alt_km": "alto", "pos_xz": [NAN, 1.0], "radius_m": 999.0}],
		"floater_flocks": [{"id": "vuoto", "members": []}], "trawler_groups": "no"}})
	_check(eco.organisms.size() == 1, "voci malformate scartate (%d)" % eco.organisms.size())
	if eco.organisms.size() == 1:
		var o: Dictionary = eco.organisms[0]
		_check(float(o["radius_m"]) == E.MAX_RADIUS_M and (o["base_center"] as Vector3).is_finite(), "valori clampati e finiti")
	_check(E.new().load_from_file("res://data/" + "non_esiste.json") == ERR_FILE_NOT_FOUND, "file mancante segnalato")


func _test_suit_refuel_profiles() -> void:
	var base := SuitSystemsScript.new()
	var same := SuitSystemsScript.new()
	for s in [base, same]:
		s.energy = 20.0
		s.oxygen = 30.0
		s.balloon_gas = 10.0
		s.suit_heat = 60.0
		s.acid_wear = 50.0
	base.refuel(0.5)
	same.refuel(0.5, 1.0, {})
	_check(base.energy == same.energy and base.oxygen == same.oxygen and base.balloon_gas == same.balloon_gas
		and base.suit_heat == same.suit_heat and base.acid_wear == same.acid_wear, "profilo vuoto = baseline")
	var wf := SuitSystemsScript.new()
	wf.energy = 20.0
	wf.oxygen = 30.0
	wf.balloon_gas = 10.0
	wf.suit_heat = 60.0
	wf.acid_wear = 50.0
	wf.refuel(0.5, 1.0, EcosystemModelScript.refuel_profile_for_kind(EcosystemModelScript.KIND_WILD_FLOATER))
	_approx(wf.energy, 20.0, 0.0001, "wild floater: nessuna ricarica energia")
	_approx(wf.acid_wear, 50.0, 0.0001, "wild floater: nessuna riparazione acido")
	_approx(wf.oxygen - 30.0, (base.oxygen - 30.0) * 0.6, 0.0001, "wild floater: O2 al 60%")
	_approx(wf.balloon_gas - 10.0, (base.balloon_gas - 10.0) * 0.45, 0.0001, "wild floater: gas al 45%")
	_approx(60.0 - wf.suit_heat, (60.0 - base.suit_heat) * 0.5, 0.0001, "wild floater: raffreddamento al 50%")
	var odd := SuitSystemsScript.new()
	odd.energy = 20.0
	odd.oxygen = 30.0
	odd.refuel(0.5, 1.0, {"energy": NAN, "oxygen": -3.0, "balloon_gas": "tanto"})
	_check(odd.energy == 20.0 and odd.oxygen == 30.0, "valori di profilo non validi -> nessun rifornimento")


# --- Fase 1: effetti, visore, strumenti, menu pausa ------------------------------------

func _test_flight_effects_unit() -> void:
	var F := FlightEffectsScript
	_approx(F.compute_trail_intensity(70.0, 1.0, 1.0, false), 0.0, 0.0001, "nessuna scia da attraccato")
	_approx(F.compute_trail_intensity(20.0, 0.0, 1.0, true), 0.0, 0.0001, "nessuna scia a bassa velocita' in volo dritto")
	var slow := F.compute_trail_intensity(30.0, 0.0, 1.0, true)
	var fast := F.compute_trail_intensity(45.0, 0.0, 1.0, true)
	var turn := F.compute_trail_intensity(45.0, 0.8, 1.0, true)
	_check(slow > 0.0 and fast > slow and turn > fast, "la scia cresce con velocita' e virata (%.2f %.2f %.2f)" % [slow, fast, turn])
	_check(F.compute_trail_intensity(30.0, 0.0, 0.3, true) < slow, "aria rarefatta: scia piu' debole")
	_approx(F.compute_trail_intensity(500.0, 5.0, 5.0, true), 1.0, 0.0001, "scia limitata a 1")
	for bad in [NAN, INF, -INF]:
		_approx(F.compute_trail_intensity(bad, 0.5, 1.0, true), 0.0, 0.0001, "velocita' non finita")
		_approx(F.compute_trail_intensity(40.0, bad, 1.0, true), 0.0, 0.0001, "virata non finita")
		_approx(F.compute_trail_intensity(40.0, 0.5, bad, true), 0.0, 0.0001, "densita' non finita")
	var fx := F.new()
	_check(fx.wing_trail_left.top_level and fx.wing_trail_right.top_level, "scie in spazio mondo (top_level)")
	_check(fx.wing_trail_left.mesh is ImmediateMesh and fx.engine_plume is CPUParticles3D and fx.decon_steam is CPUParticles3D, "nodi degli effetti")
	_check(fx.wing_trail_left.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "scie senza ombre")
	fx.update_effects(0.016, {"state": 1, "thrust": 0.8, "airspeed": 40.0})
	_check(fx.plume_active, "scia motore in volo con spinta")
	fx.update_effects(0.016, {"state": 1, "thrust": 0.02, "airspeed": 40.0})
	_check(not fx.plume_active, "nessuna scia motore senza spinta")
	fx.update_effects(0.016, {"state": 0, "thrust": 1.0, "decon_active": true})
	_check(not fx.plume_active and fx.decon_active, "attraccato: vapore di decontaminazione, motore spento")
	fx.update_effects(0.016, {"state": 0, "decon_active": false})
	_check(not fx.decon_active, "nessun vapore senza decontaminazione")
	fx.update_effects(NAN, {"state": 1, "airspeed": NAN, "thrust": INF, "roll_deg": NAN})
	_check(is_finite(fx.last_trail_intensity), "telemetria non finita gestita")
	fx.free()


func _test_visor_state() -> void:
	var V := VisorOverlayScript
	var calm := V.compute_visor_state({"state": 1, "suit_heat": 10.0, "oxygen": 90.0, "atmo": {"acid_intensity": 0.2}, "flash_intensity": 0.0}, 1.0)
	for key in ["heat_intensity", "acid_intensity", "hypoxia_intensity", "flash_intensity"]:
		_approx(float(calm[key]), 0.0, 0.0001, "condizioni normali: %s nullo" % key)
	_approx(float(V.compute_visor_state({"suit_heat": 50.0}, 0.0)["heat_intensity"]), 0.0, 0.0001, "calore 50%: nessuna vignetta")
	var h70 := float(V.compute_visor_state({"suit_heat": 70.0}, 0.0)["heat_intensity"])
	var h95 := float(V.compute_visor_state({"suit_heat": 95.0}, 0.0)["heat_intensity"])
	_check(h70 > 0.0 and h95 > h70 and h95 <= 1.0, "vignetta termica crescente (%.2f %.2f)" % [h70, h95])
	var acid_fly := float(V.compute_visor_state({"state": 1, "atmo": {"acid_intensity": 0.8}}, 0.0)["acid_intensity"])
	_approx(acid_fly, (0.8 - 0.4) / 0.55, 0.0001, "gocce acide in volo")
	_approx(float(V.compute_visor_state({"state": 0, "atmo": {"acid_intensity": 0.8}}, 0.0)["acid_intensity"]), 0.0, 0.0001, "niente gocce da attraccato")
	_approx(float(V.compute_visor_state({"state": 1, "atmo": {"acid_intensity": 0.4}}, 0.0)["acid_intensity"]), 0.0, 0.0001, "acido 0.4: niente gocce")
	_approx(float(V.compute_visor_state({"state": 1, "oxygen": 10.0}, 0.0)["hypoxia_intensity"]), 0.5, 0.0001, "ipossia a O2 10%")
	_approx(float(V.compute_visor_state({"state": 0, "oxygen": 10.0}, 0.0)["hypoxia_intensity"]), 0.0, 0.0001, "niente ipossia da attraccato")
	_approx(float(V.compute_visor_state({"state": 1, "oxygen": 20.0}, 0.0)["hypoxia_intensity"]), 0.0, 0.0001, "O2 20%: niente ipossia")
	_approx(float(V.compute_visor_state({"flash_intensity": 0.6}, 0.0)["flash_intensity"]), 0.6, 0.0001, "lampo proporzionale")
	_approx(float(V.compute_visor_state({"flash_intensity": 7.0}, 0.0)["flash_intensity"]), 1.0, 0.0001, "lampo limitato a 1")
	var weird := V.compute_visor_state({"state": NAN, "suit_heat": INF, "oxygen": NAN, "atmo": "x", "flash_intensity": NAN}, NAN)
	for key in weird.keys():
		var v := float(weird[key])
		_check(not is_nan(v) and v >= 0.0 and v <= 1.0, "input anomali: %s in [0, 1]" % key)
	var overlay := V.new()
	overlay._ready()
	_check(overlay.overlay_rect != null and overlay.shader_material != null and overlay.shader_material.shader != null, "ColorRect con visor_effects.gdshader")
	_check(overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE and overlay.overlay_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "visore trasparente al mouse")
	overlay.update_from_telemetry({"state": 1, "suit_heat": 90.0}, 0.1)
	_check(overlay.overlay_rect.visible and float(overlay.shader_material.get_shader_parameter("heat_intensity")) > 0.0, "parametri inviati allo shader")
	overlay.update_from_telemetry({"state": 1}, 0.1)
	_check(not overlay.overlay_rect.visible, "visore nitido senza effetti")
	overlay.free()


func _test_flight_instruments_unit() -> void:
	var I := FlightInstrumentsScript
	_approx(I.normalized_vario(7.5), 0.5, 0.0001, "variometro +7.5 m/s")
	_approx(I.normalized_vario(-40.0), -1.0, 0.0001, "variometro limitato in discesa")
	_approx(I.normalized_vario(40.0), 1.0, 0.0001, "variometro limitato in salita")
	_approx(I.normalized_vario(NAN), 0.0, 0.0001, "variometro NaN")
	_approx(I.normalized_vario(INF), 0.0, 0.0001, "variometro INF")
	_check(I.is_in_optimal_climb(8.0, 0.0) and I.is_in_optimal_climb(15.0, 19.4), "fascia ottimale +8..+15")
	_check(not I.is_in_optimal_climb(7.9, 0.0) and not I.is_in_optimal_climb(15.1, 0.0), "fuori fascia")
	_check(not I.is_in_optimal_climb(12.0, 19.5) and not I.is_in_optimal_climb(12.0, -20.0), "stallo AoA escluso")
	_check(not I.is_in_optimal_climb(NAN, 0.0), "NaN escluso")
	var inst := I.new()
	inst.update_from_telemetry({"state": 1, "pitch_deg": 11.0, "roll_deg": -20.0, "vertical_speed": 6.0, "aoa_deg": 21.0, "is_stalled_aoa": true})
	_check(inst.pitch_deg == 11.0 and inst.roll_deg == -20.0 and inst.vertical_speed == 6.0 and inst.aoa_deg == 21.0 and inst.is_stalled_aoa and inst.is_flying, "telemetria nello strumento")
	_check(inst.is_aoa_alarm(), "barra AoA in allarme oltre 19.5")
	inst.update_from_telemetry({"state": 0, "pitch_deg": NAN, "aoa_deg": INF})
	_check(inst.pitch_deg == 0.0 and inst.aoa_deg == 0.0 and not inst.is_flying and not inst.is_aoa_alarm(), "valori non finiti azzerati")
	# Orizzonte: semipiano "profondita'" ritagliato nel cerchio.
	var c := Vector2(70.0, 80.0)
	var half := I.clip_circle_halfplane(c, 58.0, Vector2(0.0, 1.0), 0.0)
	_check(half.size() >= 3, "poligono dell'orizzonte valido")
	var ok := true
	for p in half:
		ok = ok and p.y >= c.y - 0.01 and p.distance_to(c) <= 58.01
	_check(ok, "profondita' solo sotto l'orizzonte e dentro il quadrante")
	_check(I.clip_circle_halfplane(c, 58.0, Vector2(0.0, 1.0), 80.0).is_empty(), "muso molto alto: nessuna profondita' visibile")
	_check(inst.custom_minimum_size == Vector2.ZERO or I.INSTRUMENT_SIZE == Vector2(200.0, 160.0), "dimensione 200x160")
	inst.free()


func _test_pause_menu_unit() -> void:
	var audio: Node = ProceduralAudioScript.new()
	audio.call("set_master_volume", 0.7)
	_approx(float(audio.get("master_volume")), 0.7, 0.0001, "set_master_volume")
	audio.call("set_master_volume", 3.0)
	_approx(float(audio.get("master_volume")), 1.0, 0.0001, "volume limitato a 1")
	audio.call("set_master_volume", -1.0)
	_approx(float(audio.get("master_volume")), 0.0, 0.0001, "volume limitato a 0")
	audio.call("set_master_volume", 0.4)
	audio.call("set_master_volume", NAN)
	_approx(float(audio.get("master_volume")), 0.4, 0.0001, "volume NaN ignorato")
	audio.call("set_muted", true)
	_check(not bool(audio.get("enabled")), "set_muted(true) spegne l'audio")
	audio.call("set_muted", false)
	_check(bool(audio.get("enabled")), "set_muted(false) riaccende l'audio")

	var menu := PauseMenuScript.new()
	_check(menu.process_mode == Node.PROCESS_MODE_ALWAYS and not menu.visible and menu.mouse_filter == Control.MOUSE_FILTER_IGNORE, "menu chiuso e attivo in pausa")
	menu.setup_audio(audio)
	_approx(menu.volume_slider.value, 0.4, 0.0001, "slider allineato al volume")
	_check(menu.volume_slider.min_value == 0.0 and menu.volume_slider.max_value == 1.0 and menu.volume_slider.step == 0.05, "slider 0..1 passo 0.05")
	menu.volume_slider.value_changed.emit(0.65)
	_approx(float(audio.get("master_volume")), 0.65, 0.0001, "slider -> master_volume")
	menu.mute_button.pressed.emit()
	_check(not bool(audio.get("enabled")) and menu.mute_button.text == "Audio: MUTED", "pulsante muto")
	menu.mute_button.pressed.emit()
	_check(bool(audio.get("enabled")) and menu.mute_button.text == "Audio: ON", "pulsante audio attivo")
	# Statistiche.
	menu.record_telemetry({"state": 0, "alt_km": 52.0, "position": Vector3(0, 480, 0)}, 0.1)
	menu.record_telemetry({"state": 1, "alt_km": 52.5, "position": Vector3(0, 480, 0)}, 0.5)
	menu.record_telemetry({"state": 1, "alt_km": 53.0, "position": Vector3(0, 480, -30)}, 0.5)
	menu.record_telemetry({"state": 1, "alt_km": 51.0, "position": Vector3(40, 480, -30)}, 0.5)
	menu.record_telemetry({"state": 1, "alt_km": 51.0, "position": Vector3(4000, 480, -30)}, 0.5)
	menu.record_telemetry({"state": 1, "alt_km": NAN, "position": Vector3(NAN, 0, 0)}, NAN)
	_approx(float(menu.stats["min_alt_km"]), 51.0, 0.0001, "quota minima")
	_approx(float(menu.stats["max_alt_km"]), 53.0, 0.0001, "quota massima")
	_approx(float(menu.stats["distance_flown_m"]), 70.0, 0.001, "distanza volata (salto di respawn escluso)")
	_approx(float(menu.stats["flight_time_s"]), 2.0, 0.0001, "tempo di volo solo in volo")
	for kind in ["habitat", "trawler", "wild_floater", "wild_floater"]:
		menu.record_landing(kind)
	_check(int(menu.stats["landings_total"]) == 4 and int(menu.stats["landings_habitat"]) == 1
		and int(menu.stats["landings_trawler"]) == 1 and int(menu.stats["landings_floater"]) == 2, "atterraggi per tipo")
	var text := menu.format_stats()
	_check(text.contains("51.00 - 53.00 km") and text.contains("0.07 km") and text.contains("00:02") and text.contains("floater 2"), "riepilogo statistiche (%s)" % text)
	menu.set_paused(true)
	_check(menu.visible and menu.is_paused_menu and menu.mouse_filter == Control.MOUSE_FILTER_STOP and menu.stats_label.text == text, "menu aperto fuori dall'albero")
	_check(not menu.toggle_paused() and not menu.visible, "toggle chiude il menu")
	menu.reset_stats()
	_check(is_inf(float(menu.stats["min_alt_km"])) and int(menu.stats["landings_total"]) == 0 and menu.format_stats().contains("--"), "reset delle statistiche")
	menu.free()
	audio.free()


# --- Integrazione scena ----------------------------------------------------------

func _test_scene_smoke() -> void:
	var habitats := _scene.get_node_or_null("Habitats")
	_check(habitats != null and habitats.get_child_count() == 18, "18 habitat istanziati in scena")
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
	var names := ["CockpitDashboard", "CompassLabel", "AlarmLabel", "MessageLabel", "HintLabel"]
	for n in names:
		var c := root_ctrl.get_node_or_null(n) as Control
		_check(c != null, "%s presente" % n)
		if c != null:
			var r := c.get_global_rect()
			_check(_rect_inside(r, bounds), "%s dentro il viewport (rect=%s, viewport=%s)" % [n, r, bounds])
	var dash := root_ctrl.get_node_or_null("CockpitDashboard") as Control
	if dash != null:
		_check(dash.get_global_rect().position.x > bounds.size.x * 0.5, "CockpitDashboard ancorato a destra")
	for gone in ["TelemetryPanel", "BarsPanel", "FlightInstruments"]:
		_check(root_ctrl.get_node_or_null(gone) == null, "%s rimosso (sostituito dal cruscotto)" % gone)
	var game_over := root_ctrl.get_node_or_null("GameOver") as Control
	if game_over != null:
		_check(game_over.get_global_rect().size.is_equal_approx(bounds.size), "GameOver a schermo intero")


func _test_hud_aoa_and_stall_alarm() -> void:
	var hud := _scene.get_node_or_null("HUD")
	_check(hud != null, "HUD presente")
	if hud == null:
		return
	var base := {"state": 1, "atmo": {"zone_name": "TEMPERATE"}, "aoa_deg": 23.4, "is_stalled_aoa": true, "stalled": false}
	var dash: Control = hud.get("cockpit_dashboard")
	dash.call("update_from_telemetry", base)
	_approx(float(dash.get("aoa_deg")), 23.4, 0.0001, "angolo d'attacco sul cruscotto")
	_check(bool(dash.get("is_stalled_aoa")), "stallo AoA sul cruscotto")
	hud.call("_update_alarms", base)
	var alarm: Label = hud.get("_alarm_label")
	_check(alarm.text.contains("AERODYNAMIC STALL - lower the nose"), "allarme stallo aerodinamico")
	var rare := base.duplicate()
	rare["stalled"] = true
	hud.call("_update_alarms", rare)
	_check(not alarm.text.contains("AERODYNAMIC STALL") and alarm.text.contains("RAREFACTION STALL"), "in rarefazione solo l'allarme di rarefazione")
	var docked := base.duplicate()
	docked["state"] = 0
	hud.call("_update_alarms", docked)
	_check(not alarm.text.contains("AERODYNAMIC STALL"), "nessun allarme di stallo da attraccato")
	var calm := base.duplicate()
	calm["is_stalled_aoa"] = false
	hud.call("_update_alarms", calm)
	_check(not alarm.text.contains("AERODYNAMIC STALL"), "nessun allarme senza stallo")
	dash.call("update_from_telemetry", {"state": 1, "atmo": {}})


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


# --- Estensione: meteo, audio, radar, steampunk ------------------------------------

func _weather() -> WeatherSystemScript:
	var w := WeatherSystemScript.new()
	_check(w.load_from_file("res://data/venus_atmosphere.json") == OK, "weather_cells caricate dal JSON")
	return w


func _cell(w: WeatherSystemScript, id: String) -> Dictionary:
	for c in w.cells:
		if c["id"] == id:
			return c
	_check(false, "cella %s presente" % id)
	return {}


func _cell_point(c: Dictionary, frac_r: float = 0.0) -> Vector3:
	var center := WeatherSystemScript.cell_world_center(c)
	return center + Vector3(float(c["radius_m"]) * frac_r, 0.0, 0.0)


func _test_weather_cells() -> void:
	var w := _weather()
	_check(w.cells.size() >= 5, "almeno 5 celle meteo")
	var kinds := {}
	for c in w.cells:
		kinds[c["kind"]] = int(kinds.get(c["kind"], 0)) + 1
	_check(int(kinds.get("storm_vortex", 0)) >= 2 and int(kinds.get("updraft", 0)) >= 2 and int(kinds.get("downdraft", 0)) >= 1, "tutti i kind richiesti")
	var empty := WeatherSystemScript.new()
	empty.load_from_dict({})
	_check(empty.cells.size() == WeatherSystemScript.DEFAULT_CELLS.size(), "celle di riserva con dati vuoti")
	var bad := WeatherSystemScript.new()
	bad.load_from_dict({"weather_cells": [{"kind": "tornado"}, {"kind": "updraft", "vertical_ms": 999.0, "radius_m": -5.0}]})
	_check(bad.cells.size() == 1, "kind non valido scartato")
	_check(float(bad.cells[0]["vertical_ms"]) <= WeatherSystemScript.MAX_VERTICAL_FLOW_MS, "vertical_ms clampato")
	_check(float(bad.cells[0]["radius_m"]) >= 1.0, "raggio positivo")


func _test_weather_flow() -> void:
	var w := _weather()
	var up := _cell(w, "colonne_thermique_nord")
	var f_up := w.sample_flow(_cell_point(up), float(up["alt_km"]), 0.0)
	_check(float(f_up["updraft_ms"]) > 5.0, "updraft > 5 m/s dentro la cella updraft (%.2f)" % float(f_up["updraft_ms"]))
	_check(f_up["active_cell_kind"] == "updraft", "cella attiva = updraft")
	var down := _cell(w, "chute_des_profondeurs")
	var f_down := w.sample_flow(_cell_point(down), float(down["alt_km"]), 0.0)
	_check(float(f_down["updraft_ms"]) < -5.0, "downdraft < -5 m/s (%.2f)" % float(f_down["updraft_ms"]))
	var vortex := _cell(w, "styx_maelstrom")
	var f_vort := w.sample_flow(_cell_point(vortex, 0.5), float(vortex["alt_km"]), 0.0)
	_check(float(f_vort["swirl_ms"]) > 5.0, "swirl > 5 m/s nel vortice (%.2f)" % float(f_vort["swirl_ms"]))
	_check(bool(f_vort["in_vortex"]) and bool(f_vort["in_storm"]), "in_vortex e in_storm nel vortice")
	_check(float(f_vort["storm_intensity"]) > 0.5, "tempesta intensa nel vortice")
	var f_eye := w.sample_flow(_cell_point(vortex, 0.0), float(vortex["alt_km"]), 0.0)
	var wd: Vector3 = f_eye["wind_delta"]
	_check(not (is_nan(wd.x) or is_nan(wd.y) or is_nan(wd.z)), "nessun NaN all'occhio del vortice")
	_check(float(f_eye["swirl_ms"]) < 0.001, "swirl nullo all'occhio")
	var f_far := w.sample_flow(Vector3(5000.0, 1000.0, 5000.0), 65.0, 0.0)
	_check((f_far["wind_delta"] as Vector3) == Vector3.ZERO and not bool(f_far["in_storm"]), "nessun flusso lontano dalle celle")
	var f_edge := w.sample_flow(_cell_point(up, 0.999), float(up["alt_km"]), 0.0)
	_check(absf(float(f_edge["updraft_ms"])) < 0.5, "decadimento morbido al bordo")
	var f_nan := w.sample_flow(Vector3(NAN, 0.0, 0.0), NAN, NAN)
	_check((f_nan["wind_delta"] as Vector3) == Vector3.ZERO, "input NaN gestiti")
	# Vortice: velocita' tangenziale perpendicolare al raggio.
	var swirl_v: Vector3 = f_vort["wind_delta"]
	_check(absf(Vector2(swirl_v.x, swirl_v.z).normalized().dot(Vector2.RIGHT)) < 0.05, "vento del vortice tangenziale")


func _test_weather_lightning() -> void:
	var w := _weather()
	var vortex := _cell(w, "styx_maelstrom")
	var pos := _cell_point(vortex, 0.3)
	var strikes := 0
	var max_flash := 0.0
	var times: Array = []
	var near := 0
	var far := 0
	var t := 0.0
	for i in range(90 * 60):
		var r := w.step_lightning(1.0 / 60.0, pos, 46.0)
		t += 1.0 / 60.0
		if bool(r["struck"]):
			strikes += 1
			times.append(t)
			var d := float(r["distance_m"])
			_check(d >= 0.0 and not is_nan(d), "distanza fulmine valida")
			_check((r["strike_pos"] as Vector3).y > (r["strike_end"] as Vector3).y, "fulmine dall'alto verso il basso")
			_check(bool(r["is_near"]) == (d < WeatherSystemScript.NEAR_LIGHTNING_DIST_M), "is_near coerente con la distanza (%.0f m)" % d)
			if bool(r["is_near"]):
				near += 1
			else:
				far += 1
				_check(d >= 280.0, "fulmine lontano oltre 280 m (%.0f m)" % d)
		max_flash = maxf(max_flash, float(r["flash_intensity"]))
	_check(strikes >= 4 and strikes <= 18, "fulmini piu' rari a 46 km (%d in 90 s)" % strikes)
	_check(near > 0 and far > 0, "sia fulmini vicini (%d) sia lontani (%d)" % [near, far])
	_check(max_flash > 0.0, "flash_intensity > 0")
	# Intervalli non uniformi: niente cadenza a metronomo.
	var gaps: Array = []
	for i in range(1, times.size()):
		gaps.append(float(times[i]) - float(times[i - 1]))
	if gaps.size() >= 3:
		var gmin := 1.0e9
		var gmax := 0.0
		for g: float in gaps:
			gmin = minf(gmin, g)
			gmax = maxf(gmax, g)
		_check(gmax - gmin > 1.5 and gmax > gmin * 1.4, "intervalli irregolari (%.1f..%.1f s)" % [gmin, gmax])
	var calm := _weather()
	var calm_strikes := 0
	for i in range(60 * 60):
		if bool(calm.step_lightning(1.0 / 60.0, Vector3(0.0, 1000.0, -100.0), 65.0)["struck"]):
			calm_strikes += 1
	_check(calm_strikes == 0, "nessun fulmine a 65 km in aria calma")
	var w2 := _weather()
	var r0 := w2.step_lightning(0.0, pos, 46.0)
	var rn := w2.step_lightning(NAN, pos, 46.0)
	_check(not bool(r0["struck"]) and not bool(rn["struck"]), "dt nullo o NaN: nessun fulmine")
	_check(not is_nan(float(rn["flash_intensity"])), "dt NaN senza NaN")
	_check(WeatherSystemScript.deep_storm_intensity(60.0) == 0.0 and WeatherSystemScript.deep_storm_intensity(45.0) > 0.4, "tempeste di fondo solo in profondita'")


func _test_physics_extra_wind() -> void:
	var m := _model()
	var atmo := m.sample(50.0)
	var v0 := Vector3(0.0, 0.0, -30.0)
	var base := FlightPhysicsScript.new()
	base.turbulence_enabled = false
	var legacy: Vector3 = base.compute_step(v0, Basis.IDENTITY, atmo, 0.5, false, 0.05)["velocity"]
	var zero_wind: Vector3 = FlightPhysicsScript.new().compute_step(v0, Basis.IDENTITY, atmo, 0.5, false, 0.05, Vector3.ZERO)["velocity"]
	var fp_z := FlightPhysicsScript.new()
	fp_z.turbulence_enabled = false
	zero_wind = fp_z.compute_step(v0, Basis.IDENTITY, atmo, 0.5, false, 0.05, Vector3.ZERO)["velocity"]
	_check(legacy == zero_wind, "extra_wind = ZERO identico alla baseline")
	var vy := {}
	for label in ["none", "up", "down"]:
		var fp := FlightPhysicsScript.new()
		fp.turbulence_enabled = false
		var flow := Vector3.ZERO
		if label == "up":
			flow = Vector3(0.0, 10.0, 0.0)
		elif label == "down":
			flow = Vector3(0.0, -10.0, 0.0)
		var v := v0
		for i in range(30):
			v = fp.compute_step(v, Basis.IDENTITY, atmo, 0.5, false, 1.0 / 30.0, flow)["velocity"]
		vy[label] = v.y
	_check(float(vy["up"]) > float(vy["none"]) + 3.0, "updraft +10 solleva (%.2f vs %.2f)" % [vy["up"], vy["none"]])
	_check(float(vy["down"]) < float(vy["none"]) - 3.0, "downdraft -10 trascina in basso (%.2f vs %.2f)" % [vy["down"], vy["none"]])
	var fp_s := FlightPhysicsScript.new()
	var vs := Vector3(0.0, 0.0, -50.0)
	for i in range(60):
		var r := fp_s.compute_step(vs, Basis(Vector3.RIGHT, 0.6), m.sample(66.0), 1.0, false, 1.0 / 60.0, Vector3(0.0, 15.0, 0.0))
		_check(bool(r["is_stalled_rarefaction"]), "stallo a 66 km con updraft")
		_check((r["velocity"] as Vector3).y < vs.y, "vincolo di stallo con updraft (step %d)" % i)
		vs = r["velocity"]
	var fp_n := FlightPhysicsScript.new()
	var rn := fp_n.compute_step(v0, Basis.IDENTITY, atmo, 0.5, false, 0.05, Vector3(NAN, INF, 0.0))
	var vn: Vector3 = rn["velocity"]
	_check(not (is_nan(vn.x) or is_nan(vn.y)), "extra_wind NaN sanificato")
	_check((rn["weather_wind"] as Vector3) == Vector3.ZERO, "weather_wind sanificato nel risultato")
	# Vento del vortice al traverso (pilota rivolto a Est, flusso verso +Z): deriva laterale.
	var east := Basis(Vector3.UP, -PI * 0.5)
	var vz := {}
	for label in ["none", "swirl"]:
		var fp_w := FlightPhysicsScript.new()
		fp_w.turbulence_enabled = false
		var flow_w := Vector3(0.0, 0.0, 12.0) if label == "swirl" else Vector3.ZERO
		var vw := Vector3(20.0, 0.0, 0.0)
		for i in range(60):
			vw = fp_w.compute_step(vw, east, atmo, 0.5, false, 1.0 / 30.0, flow_w)["velocity"]
		vz[label] = vw.z
	_check(float(vz["swirl"]) > float(vz["none"]) + 1.0, "vortice trascina lateralmente (%.2f vs %.2f)" % [vz["swirl"], vz["none"]])


func _test_audio_synthesis() -> void:
	var audio: Node = ProceduralAudioScript.new()
	var n := 4096
	var quiet := {"airspeed": 0.0, "wind_speed_ms": 70.0, "turbulence": 0.0, "thrust": 0.0, "density_factor": 1.1, "docked": true, "alarm": false}
	var buf_quiet: PackedFloat32Array = audio.call("synthesize_buffer", n, quiet)
	_check(buf_quiet.size() == n, "buffer della lunghezza richiesta")
	var rms_quiet: float = ProceduralAudioScript.rms(buf_quiet)
	var states := {
		"motore": {"airspeed": 0.0, "wind_speed_ms": 70.0, "thrust": 1.0, "density_factor": 1.1, "docked": false, "alarm": false},
		"vento": {"airspeed": 70.0, "wind_speed_ms": 100.0, "turbulence": 1.5, "thrust": 0.0, "density_factor": 0.5, "docked": false, "alarm": false},
		"allarme": {"airspeed": 0.0, "wind_speed_ms": 70.0, "thrust": 0.0, "density_factor": 1.1, "docked": false, "alarm": true},
	}
	for key in states:
		var b: PackedFloat32Array = audio.call("synthesize_buffer", n, states[key])
		_check(_buffer_valid(b), "campioni finiti in [-1,1] (%s)" % key)
		_check(ProceduralAudioScript.rms(b) > rms_quiet * 2.0, "RMS %s > attraccato silenzioso (%.4f vs %.4f)" % [key, ProceduralAudioScript.rms(b), rms_quiet])
	audio.call("trigger_thunder", 1.0, 50.0)
	_check(bool(audio.call("is_thunder_active")), "tuono attivo dopo trigger_thunder")
	var b_thunder: PackedFloat32Array = audio.call("synthesize_buffer", n, quiet)
	_check(_buffer_valid(b_thunder), "campioni tuono validi")
	_check(ProceduralAudioScript.rms(b_thunder) > rms_quiet * 2.0, "RMS tuono > silenzio")
	_check(_buffer_valid(buf_quiet), "campioni silenzio validi")
	_approx(ProceduralAudioScript.thunder_attenuation(1.0, 250.0), 0.5, 0.0001, "attenuazione 1/(1+d/250)")
	_check((audio.call("synthesize_buffer", 0, quiet) as PackedFloat32Array).is_empty(), "frame_count 0 -> buffer vuoto")
	var odd: PackedFloat32Array = audio.call("synthesize_buffer", 256, {"airspeed": NAN, "thrust": INF, "density_factor": -5.0, "docked": false, "alarm": true}, NAN)
	_check(_buffer_valid(odd), "stato e mix_rate anomali gestiti")
	var loud := {"airspeed": 75.0, "wind_speed_ms": 108.0, "turbulence": 3.0, "thrust": 1.0, "density_factor": 2.2, "docked": false, "alarm": true}
	audio.set("master_volume", 5.0)
	audio.call("trigger_thunder", 1.0, 0.0)
	_check(_buffer_valid(audio.call("synthesize_buffer", n, loud)), "clamp in [-1,1] anche a volume eccessivo")
	audio.free()


func _color_dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _buffer_valid(b: PackedFloat32Array) -> bool:
	for v in b:
		if is_nan(v) or is_inf(v) or v < -1.0 or v > 1.0:
			return false
	return true


func _test_radar_projection() -> void:
	var r := RadarMinimapScript.RADAR_RADIUS_PX
	var ahead := RadarMinimapScript.project_to_radar(Vector2.ZERO, 0.0, Vector2(0.0, -RadarMinimapScript.RADAR_RANGE_M * 0.5))
	_check((ahead["offset"] as Vector2).is_equal_approx(Vector2(0.0, -r * 0.5)), "davanti -> in alto (%s)" % ahead["offset"])
	_check(not bool(ahead["clamped"]), "entro portata non clampato")
	var right := RadarMinimapScript.project_to_radar(Vector2.ZERO, 0.0, Vector2(300.0, 0.0))
	_check((right["offset"] as Vector2).x > 0.0 and absf((right["offset"] as Vector2).y) < 0.001, "a destra -> +x")
	var far := RadarMinimapScript.project_to_radar(Vector2.ZERO, 0.0, Vector2(0.0, 2000.0))
	_check(bool(far["clamped"]) and absf((far["offset"] as Vector2).length() - r) < 0.001, "oltre portata clampato sul bordo")
	_approx(float(far["distance_m"]), 2000.0, 0.001, "distanza reale")
	# Heading 90 (Est): un bersaglio a Est e' davanti.
	var east := RadarMinimapScript.project_to_radar(Vector2(100.0, 50.0), 90.0, Vector2(500.0, 50.0))
	_check((east["offset"] as Vector2).y < 0.0 and absf((east["offset"] as Vector2).x) < 0.001, "heading-up a 90 gradi")
	var behind := RadarMinimapScript.project_to_radar(Vector2.ZERO, 180.0, Vector2(0.0, -400.0))
	_check((behind["offset"] as Vector2).y > 0.0, "dietro -> in basso")
	var zero := RadarMinimapScript.project_to_radar(Vector2.ZERO, 0.0, Vector2(10.0, 10.0), 0.0)
	_check((zero["offset"] as Vector2) == Vector2.ZERO, "range 0 gestito")
	_check(RadarMinimapScript.altitude_glyph(1.0) == "^" and RadarMinimapScript.altitude_glyph(-1.0) == "v" and RadarMinimapScript.altitude_glyph(0.1) == "=", "glifi delta quota")


func _anchored_rect(c: Control, vp: Vector2) -> Rect2:
	var p0 := Vector2(c.anchor_left * vp.x + c.offset_left, c.anchor_top * vp.y + c.offset_top)
	var p1 := Vector2(c.anchor_right * vp.x + c.offset_right, c.anchor_bottom * vp.y + c.offset_bottom)
	return Rect2(p0, p1 - p0)


func _test_scene_weather_audio_radar() -> void:
	var audio := _scene.get_node_or_null("ProceduralAudio")
	_check(audio != null and audio.get_script() == ProceduralAudioScript, "ProceduralAudio in scena")
	var hud := _scene.get_node_or_null("HUD")
	var radar := hud.get_node_or_null("HudRoot/RadarMinimap") as Control if hud != null else null
	_check(radar != null, "RadarMinimap nell'HUD")
	if radar != null:
		var bounds := radar.get_viewport_rect()
		_check(_rect_inside(radar.get_global_rect(), bounds), "radar dentro il viewport reale")
		_check(radar.anchor_left == 1.0 and radar.anchor_top == 1.0, "radar ancorato in basso a destra")
		for vp in [Vector2(1280.0, 720.0), Vector2(1600.0, 900.0), Vector2(1920.0, 1080.0)]:
			_check(_rect_inside(_anchored_rect(radar, vp), Rect2(Vector2.ZERO, vp)), "radar visibile a %s" % vp)
		_check((radar.get("last_blips") as Array).size() == 18, "18 habitat sul radar")
		hud.call("_update_markers")
		for child in hud.get_node("HudRoot").get_children():
			if child is Label and (child as Label).visible and str((child as Label).text).contains(" km "):
				_check(not (child as Control).get_global_rect().intersects(radar.get_global_rect()), "marker non sovrapposto al radar")
		_check((radar.get("last_cell_blips") as Array).size() >= 5, "celle meteo sul radar")
	var player := _scene.get_node_or_null("Player")
	_check(player != null and player.has_signal("lightning_struck"), "segnale lightning_struck")
	_check(player != null and player.get("weather") != null, "WeatherSystem collegato al pilota")
	if player != null:
		var captured: Array = []
		var cb := func(d: Dictionary) -> void: captured.append(d)
		player.connect("telemetry_updated", cb)
		player.call("_emit_telemetry")
		player.disconnect("telemetry_updated", cb)
		_check(not captured.is_empty(), "telemetria emessa")
		if not captured.is_empty():
			for key in ["updraft_ms", "swirl_ms", "storm_intensity", "in_storm", "in_vortex", "weather_cell_kind", "flash_intensity", "density_factor"]:
				_check((captured[0] as Dictionary).has(key), "telemetria meteo: %s" % key)
	var hud_src := (HudControllerScript as Script).source_code
	for alarm in ["ELECTRIC STORM", "VORTEX", "UPDRAFT", "DOWNDRAFT"]:
		_check(hud_src.contains(alarm), "allarme %s" % alarm)


func _test_scene_lightning_visuals() -> void:
	var visuals := _scene.get_node_or_null("AtmosphereVisuals")
	_check(visuals != null and visuals.has_method("trigger_lightning"), "trigger_lightning esposto")
	if visuals == null:
		return
	_check((visuals.get("weather_nodes") as Array).size() >= 5, "celle meteo visualizzate in 3D")
	visuals.call("trigger_lightning", Vector3(0.0, 600.0, -50.0), Vector3(10.0, 480.0, -60.0), 0.9)
	var root_l := visuals.get("lightning_root") as Node3D
	var light := visuals.get("lightning_light") as OmniLight3D
	_check(root_l != null and root_l.visible, "saetta visibile")
	_check(light != null and light.light_energy > 0.0, "luce del fulmine accesa")
	_check(float(visuals.get("flash_level")) > 0.0, "flash ambientale attivo")
	var segs: Array = visuals.get("lightning_segments")
	var visible_segs := 0
	for seg in segs:
		if (seg as Node3D).visible:
			visible_segs += 1
			var b := (seg as Node3D).global_basis
			_check(not is_nan(b.x.x), "segmento senza NaN")
	_check(visible_segs >= AtmosphereVisualsScript.BOLT_SEGMENTS, "saetta spezzata in piu' segmenti")
	visuals.call("trigger_lightning", Vector3(NAN, 0, 0), Vector3.ZERO, 1.0)
	visuals.call("trigger_lightning", Vector3.ZERO, Vector3.ZERO, 0.0)
	var pts: Array = AtmosphereVisualsScript.bolt_points(Vector3(0, 100, 0), Vector3(0, 0, 0), 8, 3)
	_check(pts.size() == 9 and (pts[0] as Vector3) == Vector3(0, 100, 0) and (pts[8] as Vector3) == Vector3.ZERO, "estremi della saetta fissi")


func _materials_in(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D and (node as MeshInstance3D).material_override is StandardMaterial3D:
		out.append((node as MeshInstance3D).material_override)
	for child in node.get_children():
		out.append_array(_materials_in(child))
	return out


func _count_metallic(node: Node, min_metallic: float) -> int:
	var n := 0
	for m in _materials_in(node):
		if (m as StandardMaterial3D).metallic >= min_metallic:
			n += 1
	return n


func _test_steampunk_pilot() -> void:
	var player := _scene.get_node_or_null("Player")
	if player == null:
		_check(false, "Player presente")
		return
	var engine := player.find_child("FlatpackEngine", true, false) as Node3D
	_check(engine != null, "nodo FlatpackEngine")
	if engine != null:
		var body := engine.get_node_or_null("FlatpackBody") as MeshInstance3D
		var sz: Vector3 = (body.mesh as BoxMesh).size if body != null else Vector3.ZERO
		_check(sz.y <= 0.28 and sz.x >= 0.7 and sz.z >= 0.85, "flatpack basso e largo (%s)" % sz)
		_check(engine.find_child("Nozzle_L", true, false) != null and engine.find_child("Nozzle_R", true, false) != null, "doppi ugelli")
	var visor := player.find_child("SilverVisor", true, false) as MeshInstance3D
	_check(visor != null, "nodo SilverVisor")
	if visor != null:
		var vm := visor.material_override as StandardMaterial3D
		_check(vm != null and vm.metallic >= 0.9 and vm.roughness <= 0.12, "visiera argentata riflettente")
		_check(vm != null and vm.albedo_color.is_equal_approx(Color(0.86, 0.90, 0.95)), "argento freddo a calore basso")
	for wing_name in ["WingLeft", "WingRight"]:
		var wing := player.find_child(wing_name, true, false) as Node3D
		_check(wing != null, "%s presente" % wing_name)
		if wing == null:
			continue
		var segs := 0
		for c in wing.get_children():
			if str(c.name).begins_with("WingSegment_"):
				segs += 1
		_check(segs >= 3, "%s con almeno 3 sezioni (%d)" % [wing_name, segs])
		_check(_count_metallic(wing, 0.6) >= 6, "%s con centine/longheroni in ottone" % wing_name)
		_check(wing.find_child("Primaries", true, false) != null, "%s con penne remiganti" % wing_name)
	_check(player.find_child("PressureSuit", true, false) != null, "tuta pressurizzata dettagliata")
	# La visiera si tinge di rosso solo con il calore.
	var suit: Variant = player.get("suit")
	suit.suit_heat = 95.0
	player.call("_update_visuals", 0.016)
	var vm2 := visor.material_override as StandardMaterial3D if visor != null else null
	_check(vm2 != null and vm2.emission_energy_multiplier > 0.5, "visiera emissiva con calore alto")
	suit.suit_heat = 0.0
	player.call("_update_visuals", 0.016)


func _test_steampunk_habitats() -> void:
	var habitats := _scene.get_node_or_null("Habitats")
	if habitats == null:
		_check(false, "Habitats presente")
		return
	var with_spinners := 0
	var bio_found := false
	for st in habitats.get_children():
		var spinners: Array = st.get("_spinners")
		if spinners.size() > 0:
			with_spinners += 1
		_check(int(st.get("baked_metallic_part_count")) >= 20, "%s con materiali metallici steampunk (%d pre-bake)" % [st.get("display_name"), int(st.get("baked_metallic_part_count"))])
		_check(int(st.get("baked_part_count")) >= 60, "%s: geometria ricca pre-bake (%d)" % [st.get("display_name"), int(st.get("baked_part_count"))])
		_check(st.find_children("*", "MeshInstance3D", true, false).size() <= 25, "%s: <= 25 MeshInstance3D dopo il baking" % st.get("display_name"))
		_check(st.get_node_or_null("DockArea") != null and st.get_node_or_null("PadDetails") != null, "%s mantiene DockArea e dettagli pad" % st.get("display_name"))
		if st.get("style") == "bio_trawler":
			bio_found = true
			var translucent := 0
			for m in _materials_in(st):
				if (m as StandardMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					translucent += 1
			_check(translucent >= 4, "bio_trawler con sacche biologiche traslucide")
	_check(with_spinners >= 3, "rotori/ingranaggi animati su almeno 3 stili (%d)" % with_spinners)
	_check(bio_found, "bio_trawler presente e distinguibile")
	# I rotori girano davvero.
	for st in habitats.get_children():
		var spinners: Array = st.get("_spinners")
		if spinners.is_empty():
			continue
		var s0 := spinners[0] as Node3D
		var before := s0.transform.basis
		var saved: Variant = st.get("lod_target")
		st.set("lod_target", null)   # LOD spento: l'animazione e' sempre attiva
		st.call("_process", 0.1)
		st.set("lod_target", saved)
		_check(not s0.transform.basis.is_equal_approx(before), "rotore animato in %s" % st.get("display_name"))


# --- Postura eretta e animazioni di salto / atterraggio -------------------------

const POSE_CHANNELS: Array = ["body_pitch", "body_y_offset", "helmet_pitch", "leg_bend", "leg_spread", "arm_pitch", "wing_fold", "wing_flare"]


func _pose_finite(pose: Dictionary) -> bool:
	for key in POSE_CHANNELS:
		if not pose.has(key):
			return false
		var v := float(pose[key])
		if is_nan(v) or is_inf(v):
			return false
	return true


func _pose_peak(pose_value: int, key: String, p0: float, p1: float, use_max: bool) -> float:
	var best := -INF if use_max else INF
	for i in range(101):
		var p := lerpf(p0, p1, float(i) / 100.0)
		var v := float(PilotAnimatorScript.evaluate_pose(pose_value, p)[key])
		best = maxf(best, v) if use_max else minf(best, v)
	return best


func _test_pilot_animator_poses() -> void:
	var A := PilotAnimatorScript
	var std := A.evaluate_pose(A.Pose.STANDING, 1.0, 0.0)
	_approx(std["body_pitch"], PI * 0.5, 0.0001, "STANDING busto verticale")
	_approx(std["helmet_pitch"], -PI * 0.5, 0.0001, "STANDING visiera avanti")
	_approx(std["body_y_offset"], A.STANDING_BODY_Y, 0.0001, "STANDING stivali sul pad")
	_approx(std["leg_bend"], 0.05, 0.0001, "STANDING gambe quasi tese")
	_approx(std["leg_spread"], 0.10, 0.0001, "STANDING leggera divaricazione")
	_approx(std["wing_fold"], 1.0, 0.0001, "STANDING ali ripiegate")
	_approx(std["wing_flare"], 0.0, 0.0001, "STANDING niente flare")
	# Respiro: oscillazione di +-0.025 m attorno a 0.75.
	var breath := A.evaluate_pose(A.Pose.STANDING, 1.0, PI / (2.0 * 2.2))
	_approx(breath["body_y_offset"], A.STANDING_BODY_Y + 0.025, 0.0001, "respiro al picco")
	var fly := A.evaluate_pose(A.Pose.FLYING, 0.5)
	for key in POSE_CHANNELS:
		_approx(float(fly[key]), 0.0, 0.0001, "FLYING %s = 0" % key)

	# Salto: fase 1 accovacciamento, fase 2 slancio, fase 3 volo prono.
	_check(_pose_peak(A.Pose.LAUNCHING, "leg_bend", 0.0, 0.28, true) >= 0.55, "salto: gambe piegate >= 0.55")
	_check(_pose_peak(A.Pose.LAUNCHING, "body_y_offset", 0.0, 0.28, false) < A.STANDING_BODY_Y - 0.18, "salto: baricentro abbassato")
	_check(float(A.evaluate_pose(A.Pose.LAUNCHING, 0.28)["arm_pitch"]) < 0.0, "salto: braccia indietro in carica")
	_approx(float(A.evaluate_pose(A.Pose.LAUNCHING, 0.28)["body_pitch"]), 1.15, 0.01, "salto: busto inclinato in avanti")
	_approx(float(A.evaluate_pose(A.Pose.LAUNCHING, 0.28)["wing_fold"]), 0.65, 0.01, "salto: ali iniziano ad aprirsi")
	_check(_pose_peak(A.Pose.LAUNCHING, "body_y_offset", 0.28, 0.62, true) >= A.STANDING_BODY_Y + 0.15, "salto: picco di slancio")
	_approx(float(A.evaluate_pose(A.Pose.LAUNCHING, 0.62)["body_pitch"]), 0.25, 0.01, "salto: busto verso orizzontale")
	_check(float(A.evaluate_pose(A.Pose.LAUNCHING, 0.62)["wing_fold"]) <= 0.06, "salto: ali aperte")
	var launch_end := A.evaluate_pose(A.Pose.LAUNCHING, 1.0)
	for key in POSE_CHANNELS:
		_approx(float(launch_end[key]), float(fly[key]), 0.0001, "fine salto = FLYING (%s)" % key)
	var launch_start := A.evaluate_pose(A.Pose.LAUNCHING, 0.0)
	for key in POSE_CHANNELS:
		_approx(float(launch_start[key]), float(std[key]), 0.0001, "inizio salto = STANDING (%s)" % key)

	# Atterraggio: flare, ammortizzazione, ritorno in piedi.
	_check(_pose_peak(A.Pose.LANDING, "wing_flare", 0.0, 0.42, true) >= 0.65, "atterraggio: flare alare")
	_approx(float(A.evaluate_pose(A.Pose.LANDING, 0.42)["body_pitch"]), PI * 0.5, 0.01, "atterraggio: busto raddrizzato")
	_approx(float(A.evaluate_pose(A.Pose.LANDING, 0.42)["body_y_offset"]), A.STANDING_BODY_Y + 0.25, 0.01, "atterraggio: gambe sotto il corpo")
	_check(_pose_peak(A.Pose.LANDING, "body_y_offset", 0.42, 0.72, false) < A.STANDING_BODY_Y - 0.18, "atterraggio: crouch d'impatto")
	_check(_pose_peak(A.Pose.LANDING, "leg_bend", 0.42, 0.72, true) >= 0.60, "atterraggio: gambe ammortizzano")
	_check(float(A.evaluate_pose(A.Pose.LANDING, 0.72)["wing_flare"]) <= 0.01, "atterraggio: flare chiuso")
	_approx(float(A.evaluate_pose(A.Pose.LANDING, 0.72)["wing_fold"]), 0.8, 0.01, "atterraggio: ali si richiudono")
	var land_end := A.evaluate_pose(A.Pose.LANDING, 1.0)
	for key in POSE_CHANNELS:
		_approx(float(land_end[key]), float(std[key]), 0.0001, "fine atterraggio = STANDING (%s)" % key)
	var land_start := A.evaluate_pose(A.Pose.LANDING, 0.0)
	for key in POSE_CHANNELS:
		_approx(float(land_start[key]), float(fly[key]), 0.0001, "inizio atterraggio = FLYING (%s)" % key)

	# Contro-rotazione: la visiera resta sempre orizzontale e rivolta in avanti.
	for pose_value in [A.Pose.LAUNCHING, A.Pose.LANDING]:
		for i in range(21):
			var pz := A.evaluate_pose(pose_value, float(i) / 20.0)
			_approx(float(pz["helmet_pitch"]) + float(pz["body_pitch"]), 0.0, 0.0001, "visiera allineata all'orizzonte")

	# Continuita': nessuno scatto tra campioni a passo 1%.
	var max_jump := 0.0
	for pose_value in [A.Pose.LAUNCHING, A.Pose.LANDING]:
		var prev := A.evaluate_pose(pose_value, 0.0)
		for i in range(1, 101):
			var cur := A.evaluate_pose(pose_value, float(i) / 100.0)
			for key in POSE_CHANNELS:
				max_jump = maxf(max_jump, absf(float(cur[key]) - float(prev[key])))
			prev = cur
	_check(max_jump < 0.12, "curve continue (salto max %.3f)" % max_jump)

	# Macchina a stati: transizioni automatiche a fine durata.
	var an := A.new()
	_check(an.pose == A.Pose.STANDING and is_equal_approx(an.progress, 1.0), "stato iniziale STANDING")
	an.start_launch()
	_check(an.pose == A.Pose.LAUNCHING and an.progress == 0.0, "start_launch -> LAUNCHING")
	for i in range(6):
		an.step(0.1)
	_check(an.pose == A.Pose.LAUNCHING, "ancora LAUNCHING a 0.6 s")
	var r := an.step(0.1)
	_check(an.pose == A.Pose.FLYING and int(r["pose"]) == A.Pose.FLYING, "LAUNCHING -> FLYING dopo 0.65 s")
	an.start_landing()
	_check(an.pose == A.Pose.LANDING, "start_landing -> LANDING")
	for i in range(5):
		an.step(0.1)
	_check(an.pose == A.Pose.LANDING, "ancora LANDING a 0.5 s")
	r = an.step(0.11)
	_check(an.pose == A.Pose.STANDING and int(r["pose"]) == A.Pose.STANDING, "LANDING -> STANDING dopo 0.60 s")
	an.set_flying()
	_check(an.pose == A.Pose.FLYING, "set_flying")
	an.reset_standing()
	_check(an.pose == A.Pose.STANDING and an.progress == 1.0, "reset_standing")
	_check(A.pose_name(A.Pose.LANDING) == "LANDING", "pose_name")


func _test_pilot_animator_edge_cases() -> void:
	var A := PilotAnimatorScript
	# Clamping di p.
	for pose_value in [A.Pose.STANDING, A.Pose.LAUNCHING, A.Pose.FLYING, A.Pose.LANDING]:
		var lo := A.evaluate_pose(pose_value, -3.0)
		var hi := A.evaluate_pose(pose_value, 7.0)
		var nan_p := A.evaluate_pose(pose_value, NAN, NAN)
		_check(_pose_finite(lo) and _pose_finite(hi) and _pose_finite(nan_p), "pose finite con p anomalo (%d)" % pose_value)
		_approx(float(lo["progress"]), 0.0, 0.0, "p < 0 clampato")
		_approx(float(hi["progress"]), 1.0, 0.0, "p > 1 clampato")
		for key in POSE_CHANNELS:
			_approx(float(lo[key]), float(A.evaluate_pose(pose_value, 0.0)[key]), 0.0001, "p<0 = p=0 (%s)" % key)
			_approx(float(hi[key]), float(A.evaluate_pose(pose_value, 1.0)[key]), 0.0001, "p>1 = p=1 (%s)" % key)
	# dt anomali: stato invariato, uscita finita.
	var an := A.new()
	an.start_launch()
	an.step(0.2)
	var before_p := an.progress
	for dt in [0.0, -1.0, NAN, INF, -INF]:
		var r := an.step(dt)
		_check(_pose_finite(r), "step(%s) senza NaN" % str(dt))
		_check(an.pose == A.Pose.LAUNCHING and is_equal_approx(an.progress, before_p), "step(%s) non altera lo stato" % str(dt))
		_check(not is_nan(an.idle_time) and not is_inf(an.idle_time), "idle_time finito dopo step(%s)" % str(dt))
	# dt enorme: chiude l'animazione senza superare p = 1.
	var big := an.step(1000.0)
	_check(an.pose == A.Pose.FLYING and an.progress == 1.0 and _pose_finite(big), "dt enorme chiude il salto")
	# Interruzioni: decollo a meta' atterraggio e atterraggio a meta' salto.
	an.start_landing()
	an.step(0.25)
	an.start_launch()
	_check(an.pose == A.Pose.LAUNCHING and an.progress == 0.0, "launch a meta' LANDING -> LAUNCHING pulito")
	var first := an.step(0.0)
	var mid_landing := A.evaluate_pose(A.Pose.LANDING, 0.25 / A.LANDING_DURATION_S)
	_approx(float(first["body_pitch"]), float(mid_landing["body_pitch"]), 0.0001, "nessuno scatto all'interruzione (busto)")
	_approx(float(first["helmet_pitch"]), -float(first["body_pitch"]), 0.0001, "visiera coerente in dissolvenza")
	var finite_all := true
	for i in range(10):
		finite_all = finite_all and _pose_finite(an.step(0.1))
	_check(finite_all and an.pose == A.Pose.FLYING, "salto interrotto concluso in FLYING")
	an.start_launch()
	an.step(0.2)
	an.start_landing()
	_check(an.pose == A.Pose.LANDING and an.progress == 0.0, "atterraggio a meta' LAUNCHING -> LANDING pulito")
	finite_all = true
	for i in range(10):
		finite_all = finite_all and _pose_finite(an.step(0.1))
	_check(finite_all and an.pose == A.Pose.STANDING, "atterraggio interrotto concluso in STANDING")


func _rig_node(player: Node, node_name: String) -> Node3D:
	return player.find_child(node_name, true, false) as Node3D


func _check_standing_rig(player: Node, label: String) -> void:
	var animator: Variant = player.get("animator")
	_check(animator != null and int(animator.pose) == PilotAnimatorScript.Pose.STANDING, "%s: posa STANDING" % label)
	var rig := _rig_node(player, "BodyRig")
	var helmet := _rig_node(player, "Helmet")
	_check(rig != null and helmet != null, "%s: BodyRig e Helmet presenti" % label)
	if rig == null or helmet == null:
		return
	_approx(rig.rotation.x, PI * 0.5, 0.06, "%s: BodyRig verticale" % label)
	_check(rig.position.y >= 0.6, "%s: BodyRig sollevato sul pad (%.2f)" % [label, rig.position.y])
	_approx(helmet.rotation.x, -PI * 0.5, 0.06, "%s: casco contro-ruotato" % label)
	_check(is_equal_approx(float(player.get("last_pose").get("wing_fold", -1.0)), 1.0), "%s: ali ripiegate" % label)
	# Visiera rivolta in avanti lungo l'orizzonte del pilota.
	var visor := _rig_node(player, "SilverVisor")
	var fwd := -(player as Node3D).global_transform.basis.z
	if visor != null:
		var d := visor.global_position - helmet.global_position
		_check(d.dot(fwd) > 0.15 and absf(d.y) < 0.12, "%s: visiera guarda avanti (%s)" % [label, d])
	# Stivali appoggiati sulla superficie d'appoggio (pad o corona: punto di attracco - 1.4 m).
	var station := player.get("current_station") as Node3D
	if station != null:
		var surface_y: float = (station.call("get_dock_position") as Vector3).y - EcosystemModelScript.CROWN_DOCK_HEIGHT
		for ankle_name in ["AnkleLeft", "AnkleRight"]:
			var ankle := _rig_node(player, ankle_name)
			if ankle == null:
				_check(false, "%s: %s presente" % [label, ankle_name])
				continue
			var sole := ankle.global_transform * Vector3(0.0, -0.02, 0.35)
			var gap := sole.y - surface_y
			_check(gap > -0.08 and gap < 0.3, "%s: suola %s sul pad (gap %.2f m)" % [label, ankle_name, gap])
		# La testa sta sopra gli stivali.
		_check(helmet.global_position.y > surface_y + 2.0, "%s: casco in alto (pilota eretto)" % label)


func _test_pilot_standing_at_spawn() -> void:
	var player := _scene.get_node_or_null("Player")
	if player == null:
		_check(false, "Player presente")
		return
	for node_name in ["BodyRig", "LegLeft", "LegRight", "KneeLeft", "KneeRight", "ArmLeft", "ArmRight",
			"FlatpackEngine", "SilverVisor", "WingLeft", "WingRight", "PressureSuit", "Balloon"]:
		_check(_rig_node(player, node_name) != null, "nodo %s presente" % node_name)
	var rig := _rig_node(player, "BodyRig")
	if rig != null:
		for child_name in ["PressureSuit", "Helmet", "WingLeft", "WingRight", "FlatpackEngine"]:
			_check(rig.get_node_or_null(child_name) != null, "%s figlio di BodyRig" % child_name)
		_check(rig.get_parent().get_node_or_null("Balloon") != null, "Balloon resta figlio di Visual")
	_check_standing_rig(player, "spawn")


func _test_pilot_launch_and_landing() -> void:
	var player := _scene.get_node_or_null("Player")
	if player == null:
		_check(false, "Player presente")
		return
	var A := PilotAnimatorScript
	if int(player.get("state")) != 0:
		player.call("respawn")
	_check_standing_rig(player, "respawn")
	var station := player.get("current_station") as Node3D
	var animator: Variant = player.get("animator")
	var rig := _rig_node(player, "BodyRig")
	var helmet := _rig_node(player, "Helmet")
	var knee := _rig_node(player, "KneeLeft")
	var wing_seg := _rig_node(player, "WingLeft").get_node("WingSegment_0") as Node3D

	# Telemetria con stato e avanzamento della posa.
	var captured: Array = []
	var cb := func(d: Dictionary) -> void: captured.append(d)
	player.connect("telemetry_updated", cb)
	player.call("_emit_telemetry")
	player.disconnect("telemetry_updated", cb)
	_check(captured.size() == 1 and captured[0].has("pose_state") and captured[0].has("pose_progress"), "telemetria con pose_state/pose_progress")
	if captured.size() == 1:
		_check(int(captured[0]["pose_state"]) == A.Pose.STANDING, "telemetria: STANDING da attraccato")

	# Decollo: LAUNCHING immediato con stato di volo gia' attivo.
	player.call("launch")
	_check(int(player.get("state")) == 1 and int(animator.pose) == A.Pose.LAUNCHING, "launch() -> FLYING + LAUNCHING")
	var pose: Dictionary = animator.step(0.18)
	player.call("_apply_pose", pose)
	_check(float(pose["leg_bend"]) >= 0.45 and float(pose["body_y_offset"]) < A.STANDING_BODY_Y - 0.15, "salto: accovacciamento")
	_check(knee != null and knee.rotation.x < -0.8, "salto: ginocchio piegato nel rig (%.2f)" % (knee.rotation.x if knee else 0.0))
	_check(rig.position.y < A.STANDING_BODY_Y - 0.15, "salto: BodyRig abbassato")
	pose = animator.step(0.13)
	player.call("_apply_pose", pose)
	_check(float(pose["body_y_offset"]) > A.STANDING_BODY_Y + 0.10, "salto: slancio verso l'alto")
	for i in range(4):
		pose = animator.step(0.1)
	player.call("_apply_pose", pose)
	_check(int(animator.pose) == A.Pose.FLYING, "dopo ~0.65 s -> FLYING")
	_approx(rig.rotation.x, 0.0, 0.01, "volo: busto prono")
	_approx(helmet.rotation.x, 0.0, 0.01, "volo: casco allineato")
	_approx(float(pose["wing_fold"]), 0.0, 0.01, "volo: ali aperte")
	_approx(wing_seg.rotation.y, 0.12, 0.01, "volo: sezione alare in assetto di volo")

	# Atterraggio dal volo con la firma a un solo argomento.
	player.call("dock_at", station)
	_check(int(player.get("state")) == 0 and int(animator.pose) == A.Pose.LANDING, "dock_at(station) dal volo -> LANDING")
	pose = animator.step(0.18)
	player.call("_apply_pose", pose)
	_check(float(pose["wing_flare"]) >= 0.60, "atterraggio: flare alare (%.2f)" % float(pose["wing_flare"]))
	pose = animator.step(0.17)
	player.call("_apply_pose", pose)
	_check(float(pose["leg_bend"]) >= 0.50 and float(pose["body_y_offset"]) < A.STANDING_BODY_Y - 0.15, "atterraggio: ammortizzazione")
	for i in range(3):
		pose = animator.step(0.1)
	player.call("_apply_pose", pose)
	player.set("last_pose", pose)
	_check(int(animator.pose) == A.Pose.STANDING, "dopo ~0.60 s -> STANDING")
	_approx(rig.rotation.x, PI * 0.5, 0.01, "atterraggio concluso: busto verticale")
	_approx(float(pose["wing_fold"]), 1.0, 0.01, "atterraggio concluso: ali ripiegate")
	_check(absf(wing_seg.rotation.y - 1.45) < 0.01, "ali ripiegate dietro la schiena")

	# Decollo a meta' atterraggio: nessuno stato bloccato.
	player.call("launch")
	player.call("dock_at", station)
	animator.step(0.2)
	player.call("launch")
	_check(int(animator.pose) == A.Pose.LAUNCHING, "launch durante LANDING -> LAUNCHING")
	var ok := true
	for i in range(8):
		pose = animator.step(0.1)
		player.call("_apply_pose", pose)
		ok = ok and _pose_finite(pose) and not is_nan(rig.rotation.x)
	_check(ok and int(animator.pose) == A.Pose.FLYING, "salto interrotto concluso in volo senza NaN")

	# Respawn: subito in piedi, anche partendo dal volo.
	player.call("_die", SuitSystemsScript.Status.OVERHEAT)
	player.call("respawn")
	_check_standing_rig(player, "respawn dopo morte")


# --- Ecosistema nella scena --------------------------------------------------------

func _organisms() -> Array:
	var root := _scene.get_node_or_null("Ecosystem")
	return root.get_children() if root != null else []


func _test_ecosystem_scene_crowns() -> void:
	var root := _scene.get_node_or_null("Ecosystem")
	_check(root != null, "Main/Ecosystem presente")
	if root == null:
		return
	var eco := _ecosystem()
	var orgs := _organisms()
	_check(orgs.size() == eco.organisms.size(), "tutti gli organismi istanziati (%d/%d)" % [orgs.size(), eco.organisms.size()])
	var kinds := {}
	for org in orgs:
		var o := org as Node3D
		var kind := str(o.get("organism_kind"))
		var r := float(o.get("radius_m"))
		kinds[kind] = true
		var crown := EcosystemModelScript.crown_top_y(kind, r)
		_approx(float(o.get("crown_top_y")), crown, 0.0001, "%s: corona coerente" % o.name)
		var dock: Vector3 = o.call("get_dock_position")
		_approx(dock.y - o.global_position.y, crown + EcosystemModelScript.CROWN_DOCK_HEIGHT, 0.001, "%s: attracco sulla sommita'" % o.name)
		_check(Vector2(dock.x - o.global_position.x, dock.z - o.global_position.z).length() < 0.001, "%s: attracco sull'asse della cupola" % o.name)
		var body := o.get_node_or_null("CrownBody") as StaticBody3D
		var area := o.get_node_or_null("DockArea") as Area3D
		_check(body != null and area != null, "%s: CrownBody e DockArea presenti" % o.name)
		if body == null or area == null:
			continue
		var bshape := body.get_child(0) as CollisionShape3D
		var bcyl := bshape.shape as CylinderShape3D
		_approx(bshape.position.y + bcyl.height * 0.5, crown, 0.001, "%s: collider a filo corona" % o.name)
		_approx(bcyl.radius, clampf(r * 0.72, 3.0, 18.0), 0.001, "%s: raggio collider" % o.name)
		var ashape := area.get_child(0) as CollisionShape3D
		var acyl := ashape.shape as CylinderShape3D
		_check(ashape.position.y >= crown, "%s: DockArea centrata sulla sommita'" % o.name)
		_approx(ashape.position.y - acyl.height * 0.5, crown - 1.0, 0.001, "%s: DockArea da corona - 1 m" % o.name)
		_approx(ashape.position.y + acyl.height * 0.5, crown + 9.0, 0.001, "%s: DockArea fino a corona + 9 m" % o.name)
		_check(acyl.radius >= 6.5 and acyl.radius >= r * 0.85 - 0.001, "%s: DockArea comoda (%.1f m)" % [o.name, acyl.radius])
		_check(area.monitoring and not area.monitorable, "%s: DockArea monitoring" % o.name)
		_check(o.global_position.is_finite() and (o.call("get_drift_velocity") as Vector3).is_finite(), "%s: posizione e deriva finite" % o.name)
		if kind == EcosystemModelScript.KIND_TRAWLER:
			_check(o.get_node_or_null("CrownRing") != null, "%s: anello d'ottone sulla corona" % o.name)
			_check(not bool(o.get("is_safe_respawn")), "%s: trawler non e' punto di respawn" % o.name)
		else:
			_check(o.get_node_or_null("CrownMembrane") != null, "%s: membrana sulla corona" % o.name)
	_check(kinds.has("wild_floater") and kinds.has("trawler"), "wild floaters e trawlers in scena")
	# _process robusto con delta non validi.
	if not orgs.is_empty():
		var o0 := orgs[0] as Node3D
		var before := o0.position
		for bad in [NAN, INF, -1.0, 0.0]:
			o0.call("_process", bad)
		_check(o0.position == before, "delta non validi ignorati")


func _pick_organism(kind: String, want_small: bool, want_large: bool) -> Node3D:
	var best: Node3D = null
	for org in _organisms():
		var o := org as Node3D
		if str(o.get("organism_kind")) != kind:
			continue
		var r := float(o.get("radius_m"))
		if best == null or (want_small and r < float(best.get("radius_m"))) or (want_large and r > float(best.get("radius_m"))):
			best = o
	return best


func _test_organisms_wind_scene() -> void:
	var player := _scene.get_node_or_null("Player") as Node3D
	var root := _scene.get_node_or_null("Ecosystem")
	if player == null or root == null:
		_check(false, "Player ed Ecosystem presenti")
		return
	var orgs: Array = root.get_children()
	_check(orgs.size() >= 10, "organismi in scena (%d)" % orgs.size())
	var weathered := 0
	for org: Node3D in orgs:
		if org.get("_weather") != null:
			weathered += 1
	_check(weathered == orgs.size(), "celle meteo passate a tutti gli organismi (%d/%d)" % [weathered, orgs.size()])
	# Avanzano sottovento e trascinano tentacoli e reti all'indietro (LOD spento: animazione piena).
	for org: Node3D in orgs:
		org.set("lod_target", null)
		var x0 := org.position.x + float(org.get("_wrap_shift_x"))
		for i in range(20):
			org.call("_process", 0.1)
		var dx := org.position.x + float(org.get("_wrap_shift_x")) - x0
		_check(dx > 3.0 * 2.0 * 0.86, "%s avanza verso +X (%.1f m in 2 s)" % [org.name, dx])
		var tz := 0.0
		var n := 0
		for child in org.get_children():
			if str(child.name).begins_with("Tentacle_") or str(child.name).begins_with("TrawlNet_"):
				tz += (child as Node3D).rotation.z
				n += 1
		_check(n > 0 and tz / float(n) < -0.1, "%s: scia all'indietro (rot_z media %.3f)" % [org.name, tz / float(maxi(n, 1))])
		org.set("lod_target", player)
	# Ricircolo congelato con il pilota posato, ripreso dopo il decollo.
	var org: Node3D = null
	for o: Node3D in orgs:
		if str(o.get("organism_kind")) == EcosystemModelScript.KIND_WILD_FLOATER and str(o.get("group_id")).is_empty():
			org = o
			break
	if org == null:
		_check(false, "floater singolo presente")
		return
	var spec: Dictionary = org.call("get_spec")
	var t_cross := -1.0
	for i in range(1, 4000):
		var t := float(i) * 0.5
		var a := EcosystemModelScript.compute_position(spec, t)
		var b := EcosystemModelScript.compute_position(spec, t + 1.0)
		if EcosystemModelScript.corridor_wrap_shift(a.x) != EcosystemModelScript.corridor_wrap_shift(b.x):
			t_cross = t
			break
	_check(t_cross > 0.0, "il floater raggiunge il bordo del corridoio")
	if t_cross <= 0.0:
		return
	org.set("_time", t_cross)
	org.call("_process", 0.001)
	var shift0 := float(org.get("_wrap_shift_x"))
	if int(player.get("state")) != 1:
		player.call("launch")
	player.call("dock_at", org, true)
	_check(bool(org.get("has_docked_pilot")), "pilota posato: ricircolo congelato")
	var max_jump := 0.0
	var prev := player.global_position
	for i in range(30):
		org.call("_process", 0.1)
		player.call("_process_docked", 0.1)
		max_jump = maxf(max_jump, player.global_position.distance_to(prev))
		prev = player.global_position
	_approx(float(org.get("_wrap_shift_x")), shift0, 0.0, "nessun ricircolo sotto i piedi del pilota")
	_check(max_jump < 2.0, "il pilota segue la deriva senza teletrasporti (passo max %.2f m)" % max_jump)
	player.call("launch")
	_check(not bool(org.get("has_docked_pilot")), "decollo: ricircolo riattivato")
	org.call("_process", 0.1)
	_approx(absf(float(org.get("_wrap_shift_x")) - shift0), EcosystemModelScript.CORRIDOR_SPAN_M, 0.001, "dopo il decollo il gruppo rientra dal bordo sopravento")
	player.call("respawn")
	_check(not bool(org.get("has_docked_pilot")), "respawn: nessun pilota sul floater")


func _test_dock_on_organisms() -> void:
	var player := _scene.get_node_or_null("Player")
	if player == null:
		_check(false, "Player presente")
		return
	var A := PilotAnimatorScript
	if int(player.get("state")) != 0:
		player.call("respawn")
	var habitat := player.get("last_station") as Node3D
	_check(habitat != null and habitat.get("organism_kind") == null, "respawn iniziale su un habitat")
	var animator: Variant = player.get("animator")
	var suit: Variant = player.get("suit")
	var cases := [
		["small_floater", _pick_organism(EcosystemModelScript.KIND_WILD_FLOATER, true, false)],
		["large_floater", _pick_organism(EcosystemModelScript.KIND_WILD_FLOATER, false, true)],
		["trawler", _pick_organism(EcosystemModelScript.KIND_TRAWLER, false, false)],
	]
	_check(float((cases[0][1] as Node3D).get("radius_m")) <= 6.0, "floater piccolo disponibile")
	_check(float((cases[1][1] as Node3D).get("radius_m")) >= 20.0, "floater molto grande disponibile")
	for c in cases:
		var label: String = c[0]
		var org := c[1] as Node3D
		if org == null:
			_check(false, "%s presente" % label)
			continue
		var is_trawler := str(org.get("organism_kind")) == EcosystemModelScript.KIND_TRAWLER
		player.call("launch")
		_check(int(player.get("state")) == 1, "%s: in volo prima dell'attracco" % label)
		player.call("dock_at", org)
		_check(int(player.get("state")) == 0 and player.get("current_station") == org, "%s: DOCKED sulla corona" % label)
		_check(int(animator.pose) == A.Pose.LANDING, "%s: animazione LANDING" % label)
		var pose: Dictionary = {}
		for i in range(8):
			pose = animator.step(0.1)
		player.call("_apply_pose", pose)
		player.set("last_pose", pose)
		_check_standing_rig(player, label)
		_check(player.get("last_station") == habitat, "%s: last_station resta l'habitat" % label)
		# Telemetria del tipo di stazione.
		var captured: Array = []
		var cb := func(d: Dictionary) -> void: captured.append(d)
		player.connect("telemetry_updated", cb)
		player.call("_emit_telemetry")
		player.disconnect("telemetry_updated", cb)
		_check(captured.size() == 1 and str(captured[0].get("docked_kind", "")) == str(org.get("organism_kind")), "%s: docked_kind in telemetria" % label)
		# Deriva: l'organismo si muove e il pilota posato lo segue.
		suit.energy = 40.0
		suit.oxygen = 40.0
		suit.balloon_gas = 30.0
		suit.suit_heat = 60.0
		suit.acid_wear = 50.0
		var start := (player as Node3D).global_position
		org.call("_process", 3.0)
		player.call("_process_docked", 1.0)
		var dock: Vector3 = org.call("get_dock_position")
		_check((player as Node3D).global_position.distance_to(dock) < 0.001, "%s: il pilota segue la corona" % label)
		_check((player as Node3D).global_position.distance_to(start) > 0.5, "%s: deriva seguita (%.2f m)" % [label, (player as Node3D).global_position.distance_to(start)])
		_check(float(suit.oxygen) > 40.0 and float(suit.balloon_gas) > 30.0 and float(suit.suit_heat) < 60.0, "%s: O2 e gas crescono, calore cala" % label)
		if is_trawler:
			_check(float(suit.energy) > 40.0 and float(suit.acid_wear) < 50.0, "trawler: energia ricaricata e acido riparato")
		else:
			_approx(float(suit.energy), 40.0, 0.0001, "%s: energia invariata" % label)
		# Salto dalla corona: FLYING con la deriva orizzontale ereditata.
		var drift: Vector3 = org.call("get_drift_velocity")
		var fwd := -(player as Node3D).global_transform.basis.z
		player.call("launch")
		_check(int(player.get("state")) == 1 and int(animator.pose) == A.Pose.LAUNCHING, "%s: salto -> FLYING + LAUNCHING" % label)
		var v: Vector3 = player.get("velocity")
		var expected := fwd * 22.0 + Vector3.UP * 3.5 + Vector3(drift.x, 0.0, drift.z)
		_check(v.distance_to(expected) < 0.01, "%s: deriva sommata al salto (%s vs %s)" % [label, v, expected])
		player.call("dock_at", org, true)
	player.call("launch")
	player.call("respawn")
	_check(player.get("current_station") == habitat and int(player.get("state")) == 0, "respawn sull'habitat sicuro")


func _test_ecosystem_radar_hud() -> void:
	var hud := _scene.get_node_or_null("HUD")
	if hud == null:
		_check(false, "HUD presente")
		return
	var orgs := _organisms()
	_check((hud.get("organisms") as Array).size() == orgs.size(), "organismi passati all'HUD")
	_check((hud.get("_markers") as Array).size() == (hud.get("stations") as Array).size(), "marker testuali solo per gli habitat")
	var radar: Variant = hud.get("radar_minimap")
	hud.call("_update_radar", {"position": Vector3(0.0, 480.0, 0.0), "heading_deg": 0.0, "atmo": {"wind_speed_ms": 60.0}})
	var blips: Array = radar.last_organism_blips
	_check(blips.size() == orgs.size(), "un blip per organismo (%d)" % blips.size())
	var kinds := {}
	for b in blips:
		kinds[str(b["kind"])] = true
		_check(b.has("offset") and b.has("clamped") and b.has("radius_m") and b.has("delta_glyph") and b.has("color"), "blip completo")
	_check(kinds.has("wild_floater") and kinds.has("trawler"), "blip di entrambi i tipi")
	_check(RadarMinimapScript.organism_blip_px(24.0) > RadarMinimapScript.organism_blip_px(5.0), "blip proporzionale alla taglia")
	_check(not is_nan(RadarMinimapScript.organism_blip_px(NAN)), "blip con raggio NaN")
	# Radar senza organismi (firma precedente) ancora valida.
	radar.update_radar(Vector3.ZERO, 0.0, [], [], 0.0)
	_check((radar.last_organism_blips as Array).is_empty(), "firma retrocompatibile senza organismi")
	hud.call("_update_radar", {"position": Vector3(0.0, 480.0, 0.0), "heading_deg": 0.0, "atmo": {}})
	var alarm: Label = hud.get("_alarm_label")
	var base := {"state": 0, "atmo": {}, "station_name": "Leviathan Floater"}
	var wf := base.duplicate()
	wf["docked_kind"] = "wild_floater"
	hud.call("_update_alarms", wf)
	_check(alarm.text.contains("PERCHED ON Leviathan Floater (O2 + gas | no energy) [SPACE/F to jump]"), "avviso posa su wild floater")
	var tr := base.duplicate()
	tr["docked_kind"] = "trawler"
	tr["station_name"] = "D'Aquillon Herd 1"
	hud.call("_update_alarms", tr)
	_check(alarm.text.contains("DOCKED ON TRAWLER D'Aquillon Herd 1 (resupply) [SPACE/F to jump]"), "avviso attracco su trawler")
	var hb := base.duplicate()
	hb["docked_kind"] = "habitat"
	hb["station_name"] = "Relais D'Aquillon"
	hud.call("_update_alarms", hb)
	_check(alarm.text.contains("DOCKED - Relais D'Aquillon (resupply) [SPACE/F to take off]"), "avviso habitat invariato")
	var fly := {"state": 1, "atmo": {}, "pad_zone_name": "Sulphur Flock 1", "pad_zone_kind": "wild_floater"}
	hud.call("_update_alarms", fly)
	_check(alarm.text.contains("CROWN OF Sulphur Flock 1") and alarm.text.contains("no energy"), "avvicinamento a un wild floater")
	fly["pad_zone_kind"] = "trawler"
	hud.call("_update_alarms", fly)
	_check(alarm.text.contains("TRAWLER RING Sulphur Flock 1"), "avvicinamento a un trawler")
	fly["pad_zone_kind"] = "habitat"
	hud.call("_update_alarms", fly)
	_check(alarm.text.contains("PAD ZONE Sulphur Flock 1"), "avvicinamento a un habitat invariato")
	# Gli avvisi piu' lunghi restano dentro il viewport.
	var root_ctrl := hud.get_node_or_null("HudRoot") as Control
	if root_ctrl != null:
		var bounds := root_ctrl.get_viewport_rect()
		for n in ["AlarmLabel", "MessageLabel", "HintLabel", "TelemetryPanel", "BarsPanel"]:
			var ctl := root_ctrl.get_node_or_null(n) as Control
			if ctl != null:
				_check(_rect_inside(ctl.get_global_rect(), bounds), "%s dentro il viewport" % n)


# --- Fase 1 nella scena ------------------------------------------------------------

func _test_flight_effects_scene() -> void:
	var player := _scene.get_node_or_null("Player") as Node3D
	if player == null:
		_check(false, "Player presente")
		return
	var fx := player.get_node_or_null("FlightEffects")
	_check(fx != null, "FlightEffects figlio del pilota")
	if fx == null:
		return
	for tip in ["WingTipLeft", "WingTipRight"]:
		_check(_rig_node(player, tip) != null, "%s sulla punta dell'ala" % tip)
	_check(_rig_node(player, "PlumeOrigin") != null, "origine della scia del motore")
	if int(player.get("state")) != 0:
		player.call("respawn")
	var habitat := player.get("current_station") as Node3D
	player.call("launch")
	for i in range(20):
		player.global_position += Vector3(0.0, 0.0, -1.2)
		fx.call("update_effects", 0.016, {"state": 1, "airspeed": 60.0, "roll_input": 0.5, "density_factor": 1.0, "thrust": 1.0})
	var left: Array = fx.get("trail_points_left")
	var right: Array = fx.get("trail_points_right")
	_check(left.size() >= 10 and right.size() >= 10, "scie popolate ad alta velocita' (%d, %d)" % [left.size(), right.size()])
	_check(left.size() <= FlightEffectsScript.TRAIL_MAX_POINTS, "scia limitata a TRAIL_MAX_POINTS")
	_check((fx.get("engine_plume") as CPUParticles3D).emitting, "scia del motore in volo con spinta")
	var mesh := (fx.get("wing_trail_left") as MeshInstance3D).mesh as ImmediateMesh
	_check(mesh.get_surface_count() == 1, "nastro della scia costruito")
	# Telemetria di assetto in volo.
	var basis0 := player.global_transform.basis
	player.global_transform.basis = Basis.from_euler(Vector3(deg_to_rad(10.0), 0.0, 0.0))
	player.call("_emit_telemetry")
	var tele: Dictionary = player.get("last_telemetry")
	_approx(float(tele.get("pitch_deg", 0.0)), 10.0, 0.05, "pitch_deg in telemetria")
	player.global_transform.basis = Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(-30.0)))
	player.call("_emit_telemetry")
	tele = player.get("last_telemetry")
	_approx(float(tele.get("roll_deg", 0.0)), 30.0, 0.05, "roll_deg positivo con ala destra giu'")
	_check(tele.has("roll_input") and tele.has("decon_active"), "roll_input e decon_active in telemetria")
	player.global_transform.basis = basis0
	# Attracco: scie svuotate, motore spento.
	player.call("dock_at", habitat)
	_check((fx.get("trail_points_left") as Array).is_empty() and (fx.get("trail_points_right") as Array).is_empty(), "dock_at svuota le scie")
	_check(mesh.get_surface_count() == 0, "mesh della scia ripulita")
	var suit: Variant = player.get("suit")
	suit.acid_wear = 0.8
	_check(bool(player.call("is_decon_active")), "decontaminazione su habitat con acido > 0.5")
	player.call("_emit_telemetry")
	fx.call("update_effects", 0.016, player.get("last_telemetry"))
	_check((fx.get("decon_steam") as CPUParticles3D).emitting and not (fx.get("engine_plume") as CPUParticles3D).emitting, "vapore su habitat, motore spento")
	suit.acid_wear = 0.0
	_check(not bool(player.call("is_decon_active")), "nessuna decontaminazione senza usura")
	var floater := _pick_organism(EcosystemModelScript.KIND_WILD_FLOATER, false, true)
	var trawler := _pick_organism(EcosystemModelScript.KIND_TRAWLER, false, false)
	if floater != null and trawler != null:
		player.call("launch")
		player.call("dock_at", floater, true)
		suit.acid_wear = 0.8
		player.call("_emit_telemetry")
		fx.call("update_effects", 0.016, player.get("last_telemetry"))
		_check(not bool(player.call("is_decon_active")) and not (fx.get("decon_steam") as CPUParticles3D).emitting, "niente vapore su wild floater")
		player.call("launch")
		player.call("dock_at", trawler, true)
		_check(bool(player.call("is_decon_active")), "vapore su trawler (acid_repair > 0)")
		suit.acid_wear = 0.0
	# Respawn: scie svuotate.
	player.call("launch")
	for i in range(8):
		player.global_position += Vector3(0.0, 0.0, -1.2)
		fx.call("update_effects", 0.016, {"state": 1, "airspeed": 60.0, "thrust": 1.0})
	player.call("respawn")
	_check((fx.get("trail_points_left") as Array).is_empty(), "respawn svuota le scie")
	_check(player.get("current_station") == habitat, "di nuovo sull'habitat")


func _hud_rect(c: Control, vp: Vector2) -> Rect2:
	var a := Vector2(c.anchor_left, c.anchor_top) * vp + Vector2(c.offset_left, c.offset_top)
	var b := Vector2(c.anchor_right, c.anchor_bottom) * vp + Vector2(c.offset_right, c.offset_bottom)
	return Rect2(a, b - a)


func _test_hud_phase1_layout() -> void:
	var hud := _scene.get_node_or_null("HUD")
	var root_ctrl := hud.get_node_or_null("HudRoot") as Control if hud != null else null
	if root_ctrl == null:
		_check(false, "HudRoot presente")
		return
	_check(root_ctrl.get_child(0).name == "VisorOverlay", "VisorOverlay primo figlio (dietro ai pannelli)")
	_check(root_ctrl.get_child(root_ctrl.get_child_count() - 1).name == "PauseMenu", "PauseMenu ultimo figlio (sopra tutto)")
	var names := ["CockpitDashboard", "RadarMinimap", "CompassLabel", "TargetLabel", "AlarmLabel", "MessageLabel", "HintLabel"]
	for vp in [Vector2(1280.0, 720.0), Vector2(1600.0, 900.0), Vector2(1920.0, 1080.0)]:
		var rects := {}
		for n in names:
			var c := root_ctrl.get_node_or_null(n) as Control
			_check(c != null, "%s presente" % n)
			if c == null:
				continue
			rects[n] = _hud_rect(c, vp)
			_check(_rect_inside(rects[n], Rect2(Vector2.ZERO, vp)), "%s dentro %s (%s)" % [n, vp, rects[n]])
		if rects.size() == names.size():
			for i in range(names.size()):
				for j in range(i + 1, names.size()):
					_check(not (rects[names[i]] as Rect2).intersects(rects[names[j]]), "%s e %s separati a %s" % [names[i], names[j], vp])
		_check((rects.get("CockpitDashboard", Rect2()) as Rect2).size.is_equal_approx(CockpitDashboardScript.DASHBOARD_SIZE), "cruscotto 320x484 a %s" % vp)
	for gone in ["TelemetryPanel", "BarsPanel", "FlightInstruments"]:
		_check(root_ctrl.get_node_or_null(gone) == null, "niente %s separato" % gone)
	var hint := root_ctrl.get_node_or_null("HintLabel") as Label
	_check(hint.text.contains("TAB target") and hint.text.contains("ESC pause"), "aiuto con TAB e ESC")
	_check(hint.get_combined_minimum_size().x <= hint.offset_right - hint.offset_left, "riga di aiuto dentro la sua area (%.0f px)" % hint.get_combined_minimum_size().x)
	# Strumenti alimentati dalla telemetria reale.
	var player := _scene.get_node_or_null("Player")
	player.call("_emit_telemetry")
	var dash: Variant = hud.get("cockpit_dashboard")
	var tele: Dictionary = player.get("last_telemetry")
	hud.call("on_telemetry", tele)
	_approx(float(dash.vertical_speed), float(tele["vertical_speed"]), 0.0001, "variometro dalla telemetria")
	_approx(float(dash.alt_km), float(tele["alt_km"]), 0.0001, "altimetro dalla telemetria")
	_check(dash.is_flying == (int(tele["state"]) == 1), "stato di volo nel cruscotto")


func _test_target_cycling() -> void:
	var hud := _scene.get_node_or_null("HUD")
	if hud == null:
		_check(false, "HUD presente")
		return
	var stations: Array = hud.get("stations")
	var targets: Array = hud.get("nav_targets")
	var orgs := _organisms()
	var herds := {}
	var expected := stations.size()
	for o in orgs:
		if str(o.get("organism_kind")) == "trawler":
			if not herds.has(str(o.get("group_id"))):
				herds[str(o.get("group_id"))] = true
				expected += 1
		elif str(o.get("group_id")).is_empty() or float(o.get("radius_m")) >= 15.0:
			expected += 1
	_check(targets.size() == expected, "bersagli navigabili (%d/%d)" % [targets.size(), expected])
	for i in range(stations.size()):
		_check(targets[i] == stations[i], "habitat per primi")
	var leaders := 0
	for t in targets:
		if str(t.get("organism_kind")) == "trawler":
			leaders += 1
	_check(leaders == herds.size() and leaders >= 2, "un leader per mandria (%d)" % leaders)
	_check(int(hud.get("selected_target_index")) == -1 and hud.call("get_selected_target") == null, "nessun bersaglio all'avvio")
	var tlabel: Label = hud.get("_target_label")
	var tmarker: Label = hud.get("_target_marker")
	var markers: Array = hud.get("_markers")
	var radar: Variant = hud.get("radar_minimap")
	var player := _scene.get_node_or_null("Player")
	player.call("_emit_telemetry")
	var first: Node3D = hud.call("cycle_target")
	_check(first == stations[0], "TAB: primo bersaglio = primo habitat")
	_check(tlabel.text.begins_with("TARGET: %s |" % str(first.get("display_name"))), "bersaglio sotto la bussola (%s)" % tlabel.text)
	_check(str(radar.last_selected_blip.get("name", "")) == str(first.get("display_name")), "mirino sul radar")
	_check((markers[0] as Label).text.begins_with(HudControllerScript.TARGET_PREFIX), "marker dell'habitat evidenziato")
	_check(not (markers[1] as Label).text.begins_with(HudControllerScript.TARGET_PREFIX), "altri marker normali")
	_check(not tmarker.visible, "marker dedicato nascosto per un habitat")
	var seen_organism := false
	var steps := 0
	var current: Node3D = first
	while current != null and steps < 50:
		current = hud.call("cycle_target")
		steps += 1
		if current != null and not stations.has(current):
			if not seen_organism:
				seen_organism = true
				_check(tmarker.visible and tmarker.text.begins_with(HudControllerScript.TARGET_PREFIX + str(current.get("display_name"))), "marker dedicato per un organismo")
				var vp := (hud.get_node("HudRoot") as Control).get_viewport_rect().size
				_check(_rect_inside(Rect2(tmarker.position, tmarker.size), Rect2(Vector2.ZERO, vp)), "marker del bersaglio dentro il viewport")
				_check(not Rect2(tmarker.position, tmarker.size).intersects(radar.get_global_rect()), "marker del bersaglio lontano dal radar")
	_check(seen_organism, "il ciclo raggiunge gli organismi")
	_check(steps == targets.size(), "dopo l'ultimo bersaglio torna a nessuno (%d passi)" % steps)
	_check(int(hud.get("selected_target_index")) == -1 and tlabel.text.is_empty() and (radar.last_selected_blip as Dictionary).is_empty() and not tmarker.visible, "deselezione completa")
	for m in markers:
		_check(not (m as Label).text.begins_with(HudControllerScript.TARGET_PREFIX), "nessun marker evidenziato")
	_check(HudControllerScript.clock_direction(0.0, Vector3.ZERO, Vector3(0, 0, -10)) == 12, "bersaglio davanti: ore 12")
	_check(HudControllerScript.clock_direction(0.0, Vector3.ZERO, Vector3(10, 0, 0)) == 3, "bersaglio a destra: ore 3")
	_check(HudControllerScript.clock_direction(90.0, Vector3.ZERO, Vector3(10, 0, 0)) == 12, "muso a Est: bersaglio a Est davanti")
	_check(HudControllerScript.clock_direction(NAN, Vector3.ZERO, Vector3(1, 0, 0)) == 12, "heading NaN gestito")
	# Bersaglio invalidato: saltato senza errori.
	var ghost := Node3D.new()
	targets.append(ghost)
	ghost.free()
	for i in range(targets.size()):
		hud.call("cycle_target")
	_check(int(hud.get("selected_target_index")) == -1, "nodi non validi saltati")
	targets.pop_back()


func _test_pause_menu_scene() -> void:
	var hud := _scene.get_node_or_null("HUD")
	var audio := _scene.get_node_or_null("ProceduralAudio")
	if hud == null or audio == null:
		_check(false, "HUD e audio presenti")
		return
	var menu: Variant = hud.get("pause_menu")
	_check(menu != null and menu.audio_ref == audio, "menu pausa collegato a ProceduralAudio")
	_check(hud.process_mode == Node.PROCESS_MODE_ALWAYS, "HUD attivo in pausa (ESC)")
	var vol0 := float(audio.get("master_volume"))
	menu.volume_slider.value = 0.55
	_approx(float(audio.get("master_volume")), 0.55, 0.0001, "slider -> volume della scena")
	menu.mute_button.pressed.emit()
	_check(not bool(audio.get("enabled")), "muto sulla scena")
	menu.mute_button.pressed.emit()
	_check(bool(audio.get("enabled")), "audio riattivato")
	audio.call("set_master_volume", vol0)
	# Atterraggi contati dal segnale docked.
	var player := _scene.get_node_or_null("Player")
	var before := int(menu.stats["landings_total"])
	var tr_before := int(menu.stats["landings_trawler"])
	var trawler := _pick_organism(EcosystemModelScript.KIND_TRAWLER, false, false)
	player.call("launch")
	player.call("dock_at", trawler)
	_check(int(menu.stats["landings_total"]) == before + 1 and int(menu.stats["landings_trawler"]) == tr_before + 1, "atterraggio su trawler contato")
	player.call("launch")
	player.call("respawn")
	_check(int(menu.stats["landings_habitat"]) >= 1, "atterraggi su habitat contati")
	# Pausa reale dell'albero e ripresa.
	_check(menu.toggle_paused() and paused and menu.visible, "ESC: gioco in pausa")
	_check((menu.stats_label as Label).text.contains("SESSION STATISTICS"), "statistiche nel menu")
	var resumed := [false]
	var cb := func() -> void: resumed[0] = true
	menu.resume_requested.connect(cb)
	menu.resume_button.pressed.emit()
	menu.resume_requested.disconnect(cb)
	_check(not paused and not menu.visible and resumed[0], "Riprendi: gioco ripreso")
	menu.set_paused(true)
	menu.set_paused(false)
	_check(not paused, "albero non in pausa a fine test")


# --- Playtest polish: bilanciamento, audio, cruscotto, marker, pallone O2 -------------

func _test_suit_relaxed_balance() -> void:
	var S := SuitSystemsScript
	_approx(S.IDLE_ENERGY_RATE, 0.02, 0.0, "IDLE_ENERGY_RATE 0.02")
	_approx(S.THRUST_ENERGY_RATE, 0.24, 0.0, "THRUST_ENERGY_RATE 0.24")
	_approx(S.OXYGEN_RATE, 0.15, 0.0, "OXYGEN_RATE 0.15")
	_check(100.0 / S.OXYGEN_RATE > 600.0, "autonomia O2 > 10 min (%.0f s)" % (100.0 / S.OXYGEN_RATE))
	var m := _model()
	# Spinta piena a 55 km (nessun carico termico): autonomia di energia > 350 s.
	var suit := S.new()
	var t := 0.0
	while suit.energy > 0.0 and t < 1000.0 and suit.status == S.Status.ALIVE:
		suit.step(0.5, m.sample(55.0), 1.0, false, false)
		t += 0.5
	_check(t > 350.0, "autonomia energia a spinta piena > 350 s (%.0f s)" % t)
	# Equilibrio termico invariato: passivo + attivo compensano fino a ~107 C.
	var cap := S.PASSIVE_COOLING + S.ACTIVE_COOLING_MAX
	_check(S.compute_heat_influx(104.0) < cap and S.compute_heat_influx(110.0) > cap, "equilibrio del raffreddamento a ~107 C")
	var deep := S.new()
	_simulate_suit(deep, m.sample(47.0), 120.0, 0.1, 0.0, false)
	_check(deep.suit_heat < 1.0, "a 47 km nessun accumulo di calore in 120 s (%.2f)" % deep.suit_heat)


func _test_audio_engine_alarm() -> void:
	var A := ProceduralAudioScript
	_approx(A.ENGINE_FREQ_MIN, 420.0, 0.0, "ENGINE_FREQ_MIN 420")
	_approx(A.ENGINE_FREQ_MAX, 1200.0, 0.0, "ENGINE_FREQ_MAX 1200")
	_approx(A.ENGINE_JET_FREQ_MIN, 240.0, 0.0, "ENGINE_JET_FREQ_MIN 240")
	_approx(A.ENGINE_JET_FREQ_MAX, 720.0, 0.0, "ENGINE_JET_FREQ_MAX 720")
	_approx(A.ENGINE_WHINE2_MAX_HZ, 1950.0, 0.0, "ENGINE_WHINE2_MAX_HZ 1950")
	_check(A.ENGINE_MAX_AMP <= 0.16, "ENGINE_MAX_AMP <= 0.16")
	_approx(A.ALARM_FREQ_MIN, 440.0, 0.0, "ALARM_FREQ_MIN 440")
	_approx(A.ALARM_FREQ_MAX, 560.0, 0.0, "ALARM_FREQ_MAX 560")
	_approx(A.ALARM_PULSE_HZ, 1.2, 0.0, "ALARM_PULSE_HZ 1.2")
	_check(A.ALARM_MAX_AMP <= 0.10, "ALARM_MAX_AMP <= 0.10")
	# Inviluppo morbido: nullo ai bordi della finestra e fuori, massimo al centro.
	_approx(A.alarm_envelope(0.0), 0.0, 0.0001, "inviluppo nullo all'attacco")
	_approx(A.alarm_envelope(A.ALARM_DUTY * 0.5), 1.0, 0.0001, "inviluppo pieno a meta' impulso")
	_approx(A.alarm_envelope(A.ALARM_DUTY - 0.0005), 0.0, 0.001, "inviluppo quasi nullo a fine impulso")
	_approx(A.alarm_envelope(0.6), 0.0, 0.0, "silenzio fuori dalla finestra")
	_approx(A.alarm_envelope(NAN), 0.0, 0.0, "inviluppo NaN gestito")
	var quiet := {"airspeed": 0.0, "wind_speed_ms": 70.0, "turbulence": 0.0, "thrust": 0.0, "density_factor": 1.1, "docked": true, "alarm": false}
	var engine := {"airspeed": 0.0, "wind_speed_ms": 70.0, "turbulence": 0.0, "thrust": 1.0, "density_factor": 1.1, "docked": false, "alarm": false}
	var a_quiet: Node = A.new()
	var rms_quiet := A.rms(a_quiet.call("synthesize_buffer", 22050, quiet))
	a_quiet.free()
	var a_eng: Node = A.new()
	_approx(float(a_eng.get("master_volume")), 0.35, 0.0, "volume di default 0.35")
	var b_eng: PackedFloat32Array = a_eng.call("synthesize_buffer", 22050, engine)
	var rms_eng := A.rms(b_eng)
	_check(_buffer_valid(b_eng), "campioni del motore finiti in [-1, 1]")
	_check(rms_eng > rms_quiet * 2.0, "motore udibile (%.4f vs %.4f)" % [rms_eng, rms_quiet])
	_check(rms_eng < 0.22, "motore contenuto a volume 0.35 (rms %.4f)" % rms_eng)
	# Turbina: contenuto acuto e turbinoso (differenze tra campioni grandi rispetto all'rms).
	var d_eng := 0.0
	for i in range(1, b_eng.size()):
		d_eng += (b_eng[i] - b_eng[i - 1]) * (b_eng[i] - b_eng[i - 1])
	var hf_eng := sqrt(d_eng / float(b_eng.size() - 1)) / maxf(rms_eng, 0.000001)
	_check(hf_eng > 0.28 and hf_eng < 0.70, "motore caldo da micro-turbina (rapporto %.3f in 0.28..0.70)" % hf_eng)
	# Piu' spinta = tono piu' alto (passaggi per lo zero al secondo).
	var zc_low := _zero_cross_rate(A, engine, 0.2)
	var zc_high := _zero_cross_rate(A, engine, 1.0)
	_check(zc_high > zc_low * 1.25, "spinta 1.0 piu' acuta di 0.2 (%.0f vs %.0f Hz)" % [zc_high, zc_low])
	# Attacco morbido: il primo blocco breve e' piu' piano del regime.
	var a_attack: Node = A.new()
	var b_attack: PackedFloat32Array = a_attack.call("synthesize_buffer", 512, engine)
	_check(A.rms(b_attack) < rms_eng, "attacco morbido della turbina")
	a_attack.free()
	a_eng.free()
	# Allarme da solo: picco limitato dall'ampiezza (nessun hard clipping).
	var a_al: Node = A.new()
	var b_al: PackedFloat32Array = a_al.call("synthesize_buffer", 22050, {"docked": true, "alarm": true})
	var peak := 0.0
	for v in b_al:
		peak = maxf(peak, absf(v))
	var limit := (A.ALARM_MAX_AMP + 0.03) * 0.35 * 2.0
	_check(peak <= limit, "allarme senza clipping (picco %.4f <= %.4f)" % [peak, limit])
	_check(A.rms(b_al) > rms_quiet, "allarme udibile")
	# Attivazione: solo emergenze vitali, mai per la sola tempesta.
	var base := {"state": 1, "atmo": {}, "suit_heat": 10.0, "oxygen": 90.0, "stalled": false, "in_storm": true, "overheat_warning": true}
	a_al.call("update_from_telemetry", base)
	_check(not bool((a_al.get("state") as Dictionary)["alarm"]), "tempesta senza emergenza: nessun allarme")
	for case: Array in [["suit_heat", 65.0], ["oxygen", 17.9], ["stalled", true]]:
		var d := base.duplicate()
		d[case[0]] = case[1]
		a_al.call("update_from_telemetry", d)
		_check(bool((a_al.get("state") as Dictionary)["alarm"]), "allarme per %s = %s" % [case[0], case[1]])
	var hot_docked := base.duplicate()
	hot_docked["suit_heat"] = 90.0
	hot_docked["state"] = 0
	a_al.call("update_from_telemetry", hot_docked)
	_check(not bool((a_al.get("state") as Dictionary)["alarm"]), "nessun allarme da attraccato")
	var below := base.duplicate()
	below["suit_heat"] = 64.9
	below["oxygen"] = 18.0
	a_al.call("update_from_telemetry", below)
	_check(not bool((a_al.get("state") as Dictionary)["alarm"]), "sotto soglia: nessun allarme")
	a_al.free()


func _test_cockpit_dashboard_unit() -> void:
	var D := CockpitDashboardScript
	_check(D.DASHBOARD_SIZE == Vector2(320.0, 484.0), "cruscotto 320x484")
	_approx(D.altitude_to_ratio(40.0), 0.0, 0.0001, "40 km in fondo alla scala")
	_approx(D.altitude_to_ratio(70.0), 1.0, 0.0001, "70 km in cima alla scala")
	_approx(D.altitude_to_ratio(55.0), 0.5, 0.0001, "55 km a meta'")
	_approx(D.altitude_to_ratio(20.0), 0.0, 0.0, "sotto scala limitato")
	_approx(D.altitude_to_ratio(90.0), 1.0, 0.0, "sopra scala limitato")
	_approx(D.altitude_to_ratio(NAN), 0.0, 0.0, "quota NaN gestita")
	var expect := [[42.0, "LETHAL_HEAT"], [46.0, "DEEPS"], [52.0, "TEMPERATE"], [61.5, "HIGH_COLONY"], [66.0, "RAREFACTION"],
		[30.0, "LETHAL_HEAT"], [80.0, "RAREFACTION"], [44.0, "DEEPS"], [49.0, "TEMPERATE"], [59.0, "HIGH_COLONY"], [63.8, "RAREFACTION"]]
	for e: Array in expect:
		_check(D.zone_name_for_altitude(e[0]) == e[1], "%.1f km -> %s (%s)" % [e[0], e[1], D.zone_name_for_altitude(e[0])])
	var seen := {}
	for band: Dictionary in D.ZONE_BANDS:
		var mid := (float(band["min_km"]) + float(band["max_km"])) * 0.5
		_check(D.zone_color_for_altitude(mid) == band["color"], "colore fascia %s" % band["name"])
		seen[band["color"]] = true
	_check(seen.size() == 5, "5 fasce con colori distinti")
	var c_nan := D.zone_color_for_altitude(NAN)
	_check(not (is_nan(c_nan.r) or is_nan(c_nan.g) or is_nan(c_nan.b)), "colore con quota NaN valido")
	_check(D.ZONE_BANDS[0]["min_km"] == D.ALT_MIN_KM and D.ZONE_BANDS[4]["max_km"] == D.ALT_MAX_KM, "fasce coprono 40-70 km")
	for i in range(D.ZONE_BANDS.size() - 1):
		_check(D.ZONE_BANDS[i]["max_km"] == D.ZONE_BANDS[i + 1]["min_km"], "fasce contigue %d" % i)
	_approx(D.gauge_ratio(37.5, 0.0, 75.0), 0.5, 0.0001, "gauge a meta'")
	_approx(D.gauge_ratio(-10.0, 0.0, 75.0), 0.0, 0.0, "gauge limitato in basso")
	_approx(D.gauge_ratio(500.0, 0.0, 75.0), 1.0, 0.0, "gauge limitato in alto")
	_approx(D.gauge_ratio(NAN, 0.0, 75.0), 0.0, 0.0, "gauge NaN")
	_approx(D.gauge_ratio(5.0, 3.0, 3.0), 0.0, 0.0, "gauge con scala nulla")
	var dash: Control = D.new()
	dash._ready()
	_check(dash.mouse_filter == Control.MOUSE_FILTER_IGNORE, "cruscotto trasparente al mouse")
	dash.update_from_telemetry({"state": 1, "alt_km": 47.5, "pitch_deg": 10.0, "roll_deg": -20.0, "vertical_speed": 3.0,
		"aoa_deg": 21.0, "is_stalled_aoa": true, "airspeed": 33.0, "thrust": 0.6,
		"atmo": {"temp_c": 96.0, "wind_speed_ms": 80.0, "acid_intensity": 0.7, "pressure_bar": 1.3},
		"energy": 70.0, "oxygen": 60.0, "balloon_stored_o2": 15.0, "balloon_active": true, "suit_heat": 30.0, "acid_wear": 12.0})
	_approx(dash.alt_km, 47.5, 0.0001, "quota letta")
	_approx(dash.temp_c, 96.0, 0.0001, "temperatura letta")
	_approx(dash.balloon_stored_o2, 15.0, 0.0001, "O2 nel pallone letto")
	_check(dash.balloon_active and dash.is_stalled_aoa and dash.is_flying, "flag letti")
	dash.update_from_telemetry({"state": NAN, "alt_km": NAN, "airspeed": INF, "thrust": 9.0, "atmo": "x", "oxygen": -5.0, "balloon_stored_o2": NAN})
	_check(is_finite(dash.alt_km) and is_finite(dash.airspeed) and dash.thrust == 1.0 and dash.oxygen == 0.0 and dash.balloon_stored_o2 == 0.0,
		"telemetria anomala gestita")
	dash.free()


func _test_suit_gauges() -> void:
	var D := CockpitDashboardScript
	var dash: Control = D.new()
	_check(not dash.has_method("_draw_suit_bars") and not dash.has_method("_draw_bar"), "vecchie barre rimosse")
	_check(dash.has_method("_draw_suit_gauges") and dash.has_method("_draw_suit_dial"), "quadranti della tuta presenti")
	dash.update_from_telemetry({"energy": 70.0, "oxygen": 60.0, "balloon_stored_o2": 15.0, "suit_heat": 30.0, "acid_wear": 12.0})
	var specs: Array = dash.suit_gauge_specs()
	_check(specs.size() == 4, "4 quadranti")
	var ids := []
	var labels := []
	for sp: Dictionary in specs:
		ids.append(sp["id"])
		labels.append(sp["label"])
	_check(ids == ["energy", "oxygen", "suit_heat", "acid_wear"], "ordine dei quadranti")
	_check(labels == ["ENERGY", "OXYGEN", "SUIT HEAT", "ACID WEAR"], "etichette dei quadranti")
	var centers := [Vector2(84, 339), Vector2(236, 339), Vector2(84, 410), Vector2(236, 410)]
	var panel := Rect2(Vector2.ZERO, D.DASHBOARD_SIZE)
	var rects: Array[Rect2] = []
	for i in range(4):
		var sp: Dictionary = specs[i]
		_check(sp["center"] == centers[i] and float(sp["radius"]) == 28.0, "%s: centro e raggio" % sp["id"])
		var r: Rect2 = D.suit_dial_rect(sp["center"], sp["radius"])
		rects.append(r)
		_check(panel.encloses(r), "%s dentro il cruscotto" % sp["id"])
		_check(D.SUIT_PANEL_RECT.encloses(r), "%s dentro la sotto-plancia" % sp["id"])
		_check(r.position.y > 302.0, "%s sotto la fascia centrale" % sp["id"])
		_check(not r.intersects(D.BALLOON_PLAQUE_RECT), "%s non copre la targa del pallone" % sp["id"])
		# Valore ed etichetta nella bocca inferiore dell'arco, sopra la targa.
		_check(Vector2(sp["center"]).y + 29.0 < D.BALLOON_PLAQUE_RECT.position.y, "%s: testi sopra la targa" % sp["id"])
	for a in range(4):
		for b in range(a + 1, 4):
			_check(not rects[a].intersects(rects[b]), "quadranti %d e %d separati" % [a, b])
	_check(panel.encloses(D.BALLOON_PLAQUE_RECT) and D.SUIT_PANEL_RECT.encloses(D.BALLOON_PLAQUE_RECT), "targa dentro la sotto-plancia")
	var oxy: Dictionary = specs[1]
	_approx(float(oxy["ratio"]), 0.6, 0.0001, "O2 al 60%")
	_approx(float(oxy["extra_ratio"]), 0.75, 0.0001, "arco dorato fino al 75% (O2 nel pallone)")
	_approx(float(oxy["tick_ratio"]), 0.16, 0.0, "tacca minima O2 al 16%")
	_approx(float(specs[2]["tick_ratio"]), 0.5, 0.0, "tacca calore al 50%")
	_approx(float(specs[0]["extra_ratio"]) + float(specs[0]["tick_ratio"]), 0.0, 0.0, "energia senza arco extra")
	dash.update_from_telemetry({"energy": 70.0, "oxygen": 95.0, "balloon_stored_o2": 15.0, "suit_heat": 30.0, "acid_wear": 12.0})
	_approx(float(dash.suit_gauge_specs()[1]["extra_ratio"]), 1.0, 0.0001, "arco dorato limitato a 100%")
	dash.update_from_telemetry({"energy": 70.0, "oxygen": 60.0, "balloon_stored_o2": 0.0, "suit_heat": 30.0, "acid_wear": 12.0})
	_approx(float(dash.suit_gauge_specs()[1]["extra_ratio"]), 0.0, 0.0, "nessun arco dorato a pallone chiuso")
	# Colori alle soglie.
	var cases := [
		[{"energy": 8.0}, 0, D.ALERT_RED], [{"energy": 20.0}, 0, D.AMBER], [{"energy": 60.0}, 0, D.ENERGY_BLUE],
		[{"oxygen": 15.0}, 1, D.ALERT_RED], [{"oxygen": 50.0}, 1, D.OXYGEN_GREEN],
		[{"suit_heat": 80.0}, 2, D.ALERT_RED], [{"suit_heat": 60.0}, 2, D.AMBER], [{"suit_heat": 20.0}, 2, D.OK_GREEN],
		[{"acid_wear": 90.0}, 3, D.ALERT_RED], [{"acid_wear": 40.0}, 3, D.ACID_YELLOW]]
	for c: Array in cases:
		var data := {"energy": 70.0, "oxygen": 60.0, "suit_heat": 30.0, "acid_wear": 12.0}
		data.merge(c[0], true)
		dash.update_from_telemetry(data)
		var col: Color = dash.suit_gauge_specs()[c[1]]["color"]
		_check(col == c[2], "colore %s con %s" % [specs[c[1]]["id"], c[0]])
	# Targa del pallone.
	_check(D.balloon_status_text(60.0, 15.0) == "BALLOON: ACTIVE +15% O2", "targa: pallone attivo")
	_check(D.balloon_status_text(60.0, 0.0) == "BALLOON: READY", "targa: pronto")
	_check(D.balloon_status_text(10.0, 0.0) == "BALLOON: LOW O2", "targa: O2 scarso")
	_check(D.balloon_status_text(16.0, 0.0) == "BALLOON: READY", "targa: soglia 16%")
	_check(D.balloon_status_text(NAN, NAN) == "BALLOON: LOW O2", "targa: valori NaN")
	dash.free()


func _test_expanded_world_data() -> void:
	var m := _model()
	var w := WeatherSystemScript.new()
	_check(w.load_from_file("res://data/venus_atmosphere.json") == OK, "celle meteo caricate")
	_check(w.cells.size() == 13 and WeatherSystemScript.DEFAULT_CELLS.size() == 13, "13 celle meteo e DEFAULT_CELLS allineato")
	var json_ids: Array = []
	for c in w.cells:
		json_ids.append(str(c["id"]))
	for c in WeatherSystemScript.DEFAULT_CELLS:
		_check(str(c["id"]) in json_ids, "DEFAULT_CELLS %s nel JSON" % c["id"])
	for id in ["colonne_thermique_est", "colonne_thermique_nord_ouest", "vortex_meridional", "abime_oriental",
			"colonne_thermique_extreme_est", "colonne_thermique_extreme_ouest", "maelstrom_sud_est", "abime_sud_ouest"]:
		_check(id in json_ids, "nuova cella %s" % id)
	# Nessuna cella copre il pad di un habitat.
	for c in w.cells:
		for h in m.habitats:
			var cxz: Vector2 = c["pos_xz"] if c["pos_xz"] is Vector2 else Vector2(c["pos_xz"][0], c["pos_xz"][1])
			var d := cxz.distance_to(h["pos_xz"] as Vector2)
			var inside_alt := absf(float(h["alt_km"]) - float(c["alt_km"])) < float(c["height_km"]) * 0.5
			_check(not (inside_alt and d < float(c["radius_m"]) + 20.0), "%s non copre il pad di %s" % [c["id"], h["id"]])
	var eco := _ecosystem()
	var W := EcosystemModelScript.KIND_WILD_FLOATER
	var T := EcosystemModelScript.KIND_TRAWLER
	_check(eco.organisms.size() == 75, "75 organismi (%d)" % eco.organisms.size())
	_check(eco.count_kind(W, true) == 15, "15 floater solitari (%d)" % eco.count_kind(W, true))
	_check(eco.count_kind(T) == 31, "31 trawlers (%d)" % eco.count_kind(T))
	var flocks := 0
	var herds := 0
	for g in eco.groups:
		if str(g["kind"]) == T:
			herds += 1
		else:
			flocks += 1
	_check(flocks == 7 and herds == 10, "7 branchi e 10 mandrie (%d, %d)" % [flocks, herds])
	for o in eco.organisms:
		var z := float((o["base_center"] as Vector3).z + (o["member_offset"] as Vector3).z)
		_check(absf(z) <= 2600.0, "%s: Z entro il settore +-2500 m (%.0f)" % [o["id"], z])
		var x := float((o["base_center"] as Vector3).x + (o["member_offset"] as Vector3).x)
		_check(x >= EcosystemModelScript.CORRIDOR_X_MIN and x < EcosystemModelScript.CORRIDOR_X_MAX, "%s nel corridoio" % o["id"])
	# Strati di vento di riserva: senza "layers" il vento segue comunque la quota.
	var bare := EcosystemModelScript.new()
	bare.load_from_dict({"ecosystem": {"solo_floaters": [{"id": "hi", "alt_km": 60.0, "pos_xz": [0.0, 0.0], "radius_m": 10.0}]}})
	_approx(float(bare.organisms[0]["wind_speed_ms"]), 90.0, 0.001, "DEFAULT_LAYERS: 90 m/s a 60 km")
	_check(EcosystemModelScript.DEFAULT_LAYERS.size() == 7, "DEFAULT_LAYERS con 7 strati")


func _test_impact_shake_flash_unit() -> void:
	var cam := ChaseCameraScript.new()
	_approx(cam.get_impact_shake(), 0.0, 0.0, "camera ferma senza urti")
	cam.add_impact_shake(1.0)
	_approx(cam.get_impact_shake(), ChaseCameraScript.IMPACT_SHAKE_MAX, 0.0001, "picco 0.65 con severita' 1")
	cam.add_impact_shake(0.2)
	_approx(cam.get_impact_shake(), 0.65, 0.0001, "un colpo lieve non riduce la scossa in corso")
	cam.add_impact_shake(NAN)
	cam.add_impact_shake(-1.0)
	_approx(cam.get_impact_shake(), 0.65, 0.0001, "severita' NaN o negativa ignorata")
	cam._process(0.1)
	_approx(cam.get_impact_shake(), 0.65 * exp(-6.5 * 0.1), 0.0001, "decadimento esponenziale")
	for i in range(120):
		cam._process(1.0 / 60.0)
	_approx(cam.get_impact_shake(), 0.0, 0.0, "la scossa si esaurisce")
	var cam2 := ChaseCameraScript.new()
	cam2.add_impact_shake(5.0)
	_approx(cam2.get_impact_shake(), 0.65, 0.0001, "severita' clampata a 1")
	cam.free()
	cam2.free()
	var visor := VisorOverlayScript.new()
	visor._build()
	var data := {"state": 1, "suit_heat": 0.0, "oxygen": 100.0, "atmo": {"acid_intensity": 0.0}}
	var before := VisorOverlayScript.compute_visor_state(data, 0.0)
	visor.trigger_impact_flash(0.18)
	_check(visor.get_impact_flash() > 0.3 and visor.overlay_rect.visible, "flash visibile anche per un contatto lieve (%.2f)" % visor.get_impact_flash())
	visor.trigger_impact_flash(1.0)
	_approx(visor.get_impact_flash(), VisorOverlayScript.IMPACT_FLASH_MAX, 0.0001, "flash massimo con severita' 1")
	_approx(float(visor.shader_material.get_shader_parameter("flash_intensity")), 0.85, 0.0001, "flash inviato allo shader")
	_check(VisorOverlayScript.compute_visor_state(data, 0.0) == before, "compute_visor_state invariato")
	visor.update_from_telemetry(data, 0.1)
	_check(visor.get_impact_flash() < 0.85 and visor.get_impact_flash() > 0.0, "il flash decade")
	for i in range(120):
		visor.update_from_telemetry(data, 1.0 / 60.0)
	_check(visor.get_impact_flash() == 0.0 and not visor.overlay_rect.visible, "flash esaurito, visore pulito")
	visor.trigger_impact_flash(NAN)
	_check(visor.get_impact_flash() == 0.0, "flash NaN ignorato")
	visor.free()


func _test_wing_pitch_closure() -> void:
	var P := PlayerControllerScript
	_check(P.WING_PITCH_DIVE_FULL_DEG == -75.0 and P.WING_PITCH_OPEN_HIGH_DEG == 45.0 and P.WING_PITCH_CLIMB_FULL_DEG == 85.0, "soglie -75 / 45 / 85")
	for p in [0.0, 10.0, 30.0, 45.0]:
		_approx(P.pitch_wing_closure(p), 0.0, 0.0, "ali aperte a %.0f gradi" % p)
	_check(P.pitch_wing_closure(-30.0) > 0.25 and P.pitch_wing_closure(-60.0) > 0.75, "picchiata: -30 > 0.25, -60 > 0.75")
	for p in [-75.0, -80.0, -90.0]:
		_approx(P.pitch_wing_closure(p), 1.0, 0.0001, "chiuse a %.0f gradi" % p)
	_approx(P.pitch_wing_closure(65.0), 0.5, 0.0001, "meta' chiusura a +65 gradi")
	for p in [85.0, 88.0, 90.0]:
		_approx(P.pitch_wing_closure(p), 1.0, 0.0001, "chiuse a +%.0f gradi" % p)
	for v in [NAN, INF, -INF]:
		_approx(P.pitch_wing_closure(v), 0.0, 0.0, "valore non finito -> 0")
	# Monotonia: crescente scendendo da 0 a -90 e salendo da 45 a 90; continua.
	var prev := 0.0
	for i in range(1, 91):
		var c := P.pitch_wing_closure(-float(i))
		_check(c >= prev - 1e-9 and c - prev < 0.05, "picchiata monotona e continua a -%d" % i)
		prev = c
	prev = 0.0
	for i in range(46, 91):
		var c := P.pitch_wing_closure(float(i))
		_check(c >= prev - 1e-9 and c - prev < 0.06, "cabrata monotona e continua a +%d" % i)
		prev = c


func _test_wing_segment_rotations() -> void:
	var P := PlayerControllerScript
	var open_r := P.compute_wing_segment_rotations(1.0, 0.0, 0.0)
	var open_l := P.compute_wing_segment_rotations(-1.0, 0.0, 0.0)
	_check(open_r.size() == 3 and open_l.size() == 3, "3 porzioni alari")
	_approx(open_l[0].y, 0.12, 1e-6, "ala sinistra aperta: WingSegment_0 a 0.12 rad")
	_approx(open_r[0].y, -0.12, 1e-6, "ala destra aperta: freccia speculare")
	for i in range(3):
		var wave := sin(-float(i) * 0.45) * 0.05 * (0.5 + 0.5 * float(i))
		_check(open_r[i].is_equal_approx(Vector3(float(P.WING_OPEN_TWIST[i]), -float(P.WING_OPEN_SWEEPS[i]), float(P.WING_OPEN_ARCH[i]) + wave)),
			"porzione %d aperta: twist/freccia/arco (+onda)" % i)
		var fold_r := P.compute_wing_segment_rotations(1.0, 1.0, 0.3)[i]
		_check(fold_r.is_equal_approx(Vector3(float(P.WING_FOLD_TWIST[i]), -float(P.WING_FOLD_SWEEPS[i]), float(P.WING_FOLD_ARCH[i]))),
			"porzione %d piegata (pallone/pad)" % i)
		var dive_r := P.compute_wing_segment_rotations(1.0, 0.0, 1.0, 0.8, 1.3)[i]
		_check(dive_r.is_equal_approx(Vector3(float(P.WING_DIVE_TWIST[i]), -float(P.WING_DIVE_SWEEPS[i]), float(P.WING_DIVE_ARCH[i]))),
			"porzione %d in picchiata (senza onda ne' freccia da velocita')" % i)
	# Simmetria e chiusura monotona verso dietro (mai in avanti) al crescere di pitch_closure.
	for wave in [0.0, 1.1, 2.7]:
		for k in range(11):
			var c := float(k) / 10.0
			var r := P.compute_wing_segment_rotations(1.0, 0.0, c, 0.5, wave)
			var l := P.compute_wing_segment_rotations(-1.0, 0.0, c, 0.5, wave)
			for i in range(3):
				_check(l[i].is_equal_approx(Vector3(r[i].x, -r[i].y, -r[i].z)), "simmetria porzione %d (c %.1f)" % [i, c])
				_check(-r[i].y > 0.0, "porzione %d sempre verso dietro (c %.1f)" % [i, c])
	var prev: Array = [-INF, -INF, -INF]
	for k in range(11):
		var r := P.compute_wing_segment_rotations(1.0, 0.0, float(k) / 10.0, 0.3)
		for i in range(3):
			_check(-r[i].y >= float(prev[i]) - 1e-6, "freccia porzione %d monotona con la chiusura" % i)
			prev[i] = -r[i].y
	# Onda elastica: muove l'arco in volo, sparisce da chiuse.
	var w1 := P.compute_wing_segment_rotations(1.0, 0.0, 0.0, 0.0, 0.0)
	var w2 := P.compute_wing_segment_rotations(1.0, 0.0, 0.0, 0.0, 1.5)
	_check(absf(w1[2].z - w2[2].z) > 0.01 and is_equal_approx(w1[0].y, w2[0].y), "onda elastica sull'arco, freccia invariata")
	var bad := P.compute_wing_segment_rotations(NAN, NAN, INF, NAN, INF)
	var finite := true
	for v in bad:
		finite = finite and (v as Vector3).is_finite()
	_check(bad.size() == 3 and finite, "ingressi non finiti gestiti")


func _test_wing_no_spoilers_scene() -> void:
	var player := _scene.get_node_or_null("Player")
	if player == null:
		_check(false, "Player presente")
		return
	for wing_name in ["WingLeft", "WingRight"]:
		var tip := player.find_child(wing_name, true, false).get_node_or_null("Primaries") as Node3D
		if tip == null:
			_check(false, "%s/Primaries presente" % wing_name)
			continue
		var names: Array = []
		var boxes := 0
		for c in tip.get_children():
			names.append(str(c.name))
			if c is MeshInstance3D and (c as MeshInstance3D).mesh is BoxMesh:
				boxes += 1
		names.sort()
		var marker := "WingTipLeft" if wing_name == "WingLeft" else "WingTipRight"
		_check(names == ["Feather_0", "Feather_1", "Feather_2", "Feather_3", "Feather_4", marker], "%s/Primaries: solo 5 penne e %s (%s)" % [wing_name, marker, names])
		_check(boxes == 0, "%s: nessuno spoiler verticale" % wing_name)
		for f in range(5):
			var fm := tip.get_node_or_null("Feather_%d" % f) as MeshInstance3D
			_check(fm != null and fm.mesh is PrismMesh, "%s Feather_%d e' un PrismMesh" % [wing_name, f])


## Origine di ogni porzione (e di Primaries) = estremita' 3D della porzione precedente.
func _wing_joint_gap(wing: Node3D) -> float:
	var side: float = wing.get_meta("side", 1.0)
	var spans: Array = wing.get_meta("spans", [])
	var worst := 0.0
	var expected := Vector3.ZERO
	for i in range(spans.size()):
		var seg := wing.get_node("WingSegment_%d" % i) as Node3D
		worst = maxf(worst, seg.position.distance_to(expected))
		expected = seg.position + seg.basis * Vector3(side * float(spans[i]) * 0.95, 0.0, 0.0)
	worst = maxf(worst, (wing.get_node("Primaries") as Node3D).position.distance_to(expected))
	return worst


func _wing_pose_points(wing: Node3D, rig: Node3D) -> Array:
	var pts: Array = []
	for i in range(3):
		pts.append(rig.global_transform.affine_inverse() * (wing.get_node("WingSegment_%d" % i) as Node3D).global_position)
	var tip := wing.get_node("Primaries") as Node3D
	pts.append(rig.global_transform.affine_inverse() * tip.global_position)
	for f in range(5):
		pts.append(rig.global_transform.affine_inverse() * (tip.get_node("Feather_%d" % f) as Node3D).global_position)
	return pts


func _test_wing_articulation_scene() -> void:
	var player := _scene.get_node_or_null("Player") as Node3D
	if player == null:
		_check(false, "Player presente")
		return
	var rig := player.find_child("BodyRig", true, false) as Node3D
	var wl := player.find_child("WingLeft", true, false) as Node3D
	var wr := player.find_child("WingRight", true, false) as Node3D
	if int(player.get("state")) != 0:
		player.call("respawn")
	player.call("launch")
	player.set_physics_process(false)
	var animator: Variant = player.get("animator")
	for i in range(10):
		animator.step(0.1)
	player.set("last_pose", animator.step(0.0))
	var configs := [["aperto", 0.0, false], ["picchiata -60", -60.0, false], ["cabrata +80", 80.0, false], ["pallone", 0.0, true]]
	var open_seg0 := Vector3.ZERO
	var open_tip_z := 0.0
	for cfg in configs:
		player.velocity = Vector3.ZERO
		player.global_basis = Basis.from_euler(Vector3(deg_to_rad(float(cfg[1])), 0.0, 0.0))
		player.set("balloon_active", bool(cfg[2]))
		player.set("_wing_flex_phase", 0.9)
		for i in range(90):
			player.call("_update_visuals", 1.0 / 60.0)
		var label: String = cfg[0]
		var c := float(player.get("_pitch_wing_closure"))
		var r := float(player.get("_balloon_retract"))
		if label == "aperto":
			_check(c == 0.0 and r == 0.0, "aperto: nessuna chiusura")
			open_seg0 = (wr.get_node("WingSegment_0") as Node3D).rotation
			open_tip_z = (wr.get_node("Primaries") as Node3D).position.z
		elif label == "pallone":
			_approx(r, 1.0, 0.0001, "pallone: ali completamente retratte")
		else:
			_check(c > 0.75, "%s: chiusura col beccheggio (%.2f)" % [label, c])
		for w in [wl, wr]:
			_check(_wing_joint_gap(w) < 0.001, "%s %s: giunzioni unite (%.5f m)" % [label, w.name, _wing_joint_gap(w)])
			for i in range(3):
				var rot := (w.get_node("WingSegment_%d" % i) as Node3D).rotation
				_check(absf(rot.z) > 0.005 or absf(rot.x) > 0.005, "%s %s porzione %d: flessione 3D (%s)" % [label, w.name, i, rot])
		# Simmetria: punti dell'ala sinistra = specchio su X di quelli dell'ala destra (riferimento BodyRig).
		var pl := _wing_pose_points(wl, rig)
		var pr := _wing_pose_points(wr, rig)
		var asym := 0.0
		for k in range(pl.size()):
			asym = maxf(asym, (pl[k] as Vector3).distance_to(Vector3(-(pr[k] as Vector3).x, (pr[k] as Vector3).y, (pr[k] as Vector3).z)))
		_check(asym < 0.001, "%s: ali simmetriche su X, Y, Z (scarto %.5f m)" % [label, asym])
		# In chiusura la punta va indietro rispetto all'ala aperta.
		if label != "aperto":
			var tip_r := wr.get_node("Primaries") as Node3D
			_check(tip_r.position.z > open_tip_z + 0.2, "%s: punta raccolta verso dietro (z %.2f > %.2f)" % [label, tip_r.position.z, open_tip_z])
	_approx(open_seg0.y, -0.12, 0.01, "aperto: freccia di spalla 0.12 rad")
	_check(open_seg0.z > 0.1, "aperto: spalla sollevata ad arco (%.2f)" % open_seg0.z)
	player.set("balloon_active", false)
	player.global_basis = Basis.IDENTITY
	player.set_physics_process(true)
	player.call("respawn")


func _test_wing_balloon_retract_scene() -> void:
	var player := _scene.get_node_or_null("Player") as Node3D
	if player == null:
		_check(false, "Player presente")
		return
	var wc := player.get_node_or_null("WingCollider") as CollisionShape3D
	var wr := player.find_child("WingRight", true, false) as Node3D
	if int(player.get("state")) != 0:
		player.call("respawn")
	player.call("launch")
	player.set_physics_process(false)
	var animator: Variant = player.get("animator")
	for i in range(10):
		animator.step(0.1)
	player.set("last_pose", animator.step(0.0))
	player.velocity = Vector3.ZERO
	player.global_basis = Basis.IDENTITY
	var suit: Variant = player.get("suit")
	suit.reset()
	_check(not wc.disabled, "ali aperte in volo: WingCollider attivo")
	player.call("_toggle_balloon")
	_check(bool(player.get("balloon_active")) and wc.disabled, "pallone aperto: WingCollider disattivo")
	var prev := float(player.get("_balloon_retract"))
	var rising := true
	for i in range(20):
		player.call("_update_visuals", 1.0 / 60.0)
		var r := float(player.get("_balloon_retract"))
		rising = rising and r >= prev
		prev = r
	_check(rising and prev > 0.5 and prev < 1.0, "ritrazione graduale in sincronia col pallone (%.2f)" % prev)
	for i in range(60):
		player.call("_update_visuals", 1.0 / 60.0)
	_approx(float(player.get("_balloon_retract")), 1.0, 0.0001, "ali retratte del tutto")
	var seg1 := wr.get_node("WingSegment_1") as Node3D
	_check(seg1.rotation.is_equal_approx(Vector3(PlayerControllerScript.WING_FOLD_TWIST[1], -PlayerControllerScript.WING_FOLD_SWEEPS[1], PlayerControllerScript.WING_FOLD_ARCH[1])),
		"porzione centrale nella piega compatta (%s)" % seg1.rotation)
	player.call("_toggle_balloon")
	_check(not bool(player.get("balloon_active")) and not wc.disabled, "pallone chiuso in volo: WingCollider di nuovo attivo")
	prev = float(player.get("_balloon_retract"))
	var falling := true
	for i in range(90):
		player.call("_update_visuals", 1.0 / 60.0)
		var r := float(player.get("_balloon_retract"))
		falling = falling and r <= prev
		prev = r
	_check(falling and prev == 0.0, "ali riaperte automaticamente")
	_approx((wr.get_node("WingSegment_0") as Node3D).rotation.y, -0.12, 0.01, "assetto di volo ripristinato")
	player.set_physics_process(true)
	player.call("respawn")


func _primary_dir(side: float, f: int) -> Vector3:
	return Basis.from_euler(PlayerControllerScript.primary_feather_rotation(side, f)) * Vector3.UP


func _test_primary_feathers_unit() -> void:
	var P := PlayerControllerScript
	_check(P.PRIMARY_COUNT == 5 and is_equal_approx(P.PRIMARY_FAN_BASE, 0.35) and is_equal_approx(P.PRIMARY_FAN_STEP, 0.16),
		"costanti del ventaglio")
	for side: float in [-1.0, 1.0]:
		var prev_z := -INF
		for f in range(P.PRIMARY_COUNT):
			var d := _primary_dir(side, f)
			_check(signf(d.x) == side and absf(d.x) > 0.5, "penna %d lato %+.0f in fuori (%s)" % [f, side, d])
			_check(d.z > 0.3, "penna %d lato %+.0f all'indietro (%s)" % [f, side, d])
			_check(absf(d.y) < 0.01, "penna %d lato %+.0f nel piano alare" % [f, side])
			_check(d.z > prev_z, "ventaglio che si apre verso dietro (penna %d)" % f)
			prev_z = d.z
	for f in range(P.PRIMARY_COUNT):
		var r := _primary_dir(1.0, f)
		var l := _primary_dir(-1.0, f)
		_check(l.is_equal_approx(Vector3(-r.x, r.y, r.z)) and l.distance_to(Vector3(-r.x, r.y, r.z)) < 1e-4,
			"penna %d simmetrica" % f)


func _test_primary_feathers_scene() -> void:
	var player := _scene.get_node_or_null("Player") as Node3D
	if player == null:
		_check(false, "Player presente")
		return
	for wing_name in ["WingLeft", "WingRight"]:
		var wing := player.find_child(wing_name, true, false) as Node3D
		var tip := wing.get_node_or_null("Primaries") as Node3D if wing != null else null
		if tip == null:
			_check(false, "%s/Primaries presente" % wing_name)
			continue
		var side := float(wing.get_meta("side", 1.0))
		var last := Vector3(side * cos(0.42), 0.0, sin(0.42))
		_check(tip.get_node_or_null("WingTip%s" % ("Right" if side > 0.0 else "Left")) != null, "%s marker della punta" % wing_name)
		var n := 0
		for f in range(5):
			var feather := tip.get_node_or_null("Feather_%d" % f) as MeshInstance3D
			if feather == null:
				_check(false, "%s Feather_%d presente" % [wing_name, f])
				continue
			n += 1
			# Ali aperte (fold = 0): Primaries non ruotata, riferimento = nodo ala.
			var d := (feather.transform.basis * Vector3.UP).normalized()
			_check(d.dot(last) > 0.6 and d.z > 0.0, "%s Feather_%d segue la freccia (dot %.2f, z %.2f)" % [wing_name, f, d.dot(last), d.z])
		_check(n == 5, "%s con 5 penne" % wing_name)


func _mesh_materials(root: Node) -> Array:
	var out: Array = []
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mat := (n as MeshInstance3D).material_override as BaseMaterial3D
		if mat != null:
			out.append([n, mat])
	return out


func _test_opaque_organisms_scene() -> void:
	var eco := _scene.get_node_or_null("Ecosystem")
	var habitats := _scene.get_node_or_null("Habitats")
	if eco == null or habitats == null:
		_check(false, "Ecosystem e Habitats presenti")
		return
	_check(eco.get_child_count() == 75, "75 organismi in scena (%d)" % eco.get_child_count())
	var n_float := 0
	var n_trawl := 0
	var seen_variants := {}
	for org: Node3D in eco.get_children():
		var alpha := 0
		for pair in _mesh_materials(org):
			if (pair[1] as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
				alpha += 1
		_check(alpha == 0, "%s: nessuna mesh in TRANSPARENCY_ALPHA (%d)" % [org.name, alpha])
		var dome := org.get_node_or_null("Dome") as MeshInstance3D
		_check(dome != null and (dome.material_override as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
			"%s: cupola opaca" % org.name)
		var top := dome.get_aabb().end.y if dome != null else 0.0
		_approx(top, float(org.get("crown_top_y")), 0.01, "%s: sommita' della cupola a crown_top_y" % org.name)
		var bodies: Array = []
		var sacs: Array = org.get("_sacs")
		bodies.append_array(sacs)
		if str(org.get("organism_kind")) == EcosystemModelScript.KIND_TRAWLER:
			n_trawl += 1
			var vname := str(org.get("variant"))
			seen_variants[vname] = true
			_check(org.get_node_or_null("CrownRing") != null, "%s: CrownRing (%s)" % [org.name, vname])
			var nets := 0
			var cages := 0
			for c in org.get_children():
				if str(c.name).begins_with("TrawlNet_"):
					nets += 1
					if c.get_node_or_null("Cage") != null:
						cages += 1
			match vname:
				"bathyscaphe":
					bodies.append(org.get_node_or_null("ArmoredHull"))
					var bathy := org.get_node_or_null("Bathysphere") as Node3D
					_check(bathy != null and bathy.position.y < -float(org.get("crown_top_y")), "%s: batisfera sotto lo scafo" % org.name)
					var lit := 0
					if bathy != null:
						for c in bathy.get_children():
							if str(c.name).begins_with("Porthole_") and ((c as MeshInstance3D).material_override as BaseMaterial3D).emission_enabled:
								lit += 1
					_check(lit == 6, "%s: 6 oblo' illuminati sulla batisfera (%d)" % [org.name, lit])
					_check((org.get("_rotors") as Array).size() == 2, "%s: doppie eliche laterali" % org.name)
					_check(nets == 4 and cages == 2, "%s: 4 reti con gabbie pesanti (%d, %d)" % [org.name, nets, cages])
				"siphonophore":
					for i in range(4):
						bodies.append(org.get_node_or_null("Chamber_%d" % i))
					_check(sacs.size() == 4, "%s: 4 camere assiali (%d)" % [org.name, sacs.size()])
					var fins := 0
					for c in org.get_children():
						if str(c.name).begins_with("SideFin_"):
							fins += 1
							bodies.append(c)
					_check(fins == 6, "%s: pinne membranose laterali (%d)" % [org.name, fins])
					_check(nets == 8, "%s: 8 reti-tentacolo (%d)" % [org.name, nets])
				"dredge_brig":
					bodies.append(org.get_node_or_null("BrigHull"))
					bodies.append(org.get_node_or_null("DeflectorSail"))
					_check(sacs.size() == 2 and org.get_node_or_null("Outrigger_0") != null and org.get_node_or_null("Outrigger_1") != null, "%s: 2 sacche outrigger" % org.name)
					var sail := org.get_node_or_null("DeflectorSail") as Node3D
					_check(sail != null and sail.position.x < -float(org.get("radius_m")), "%s: vela dorsale a poppa, fuori dalla corona" % org.name)
					_check(nets == 4, "%s: 4 reti (%d)" % [org.name, nets])
				_:
					for i in range(3):
						bodies.append(org.get_node_or_null("HullBulge_%d" % i))
					_check(sacs.size() == FloatingOrganismScript.TRAWLER_LOBE_COUNT, "%s: 4 lobi laterali" % org.name)
					var gondola := org.get_node_or_null("Gondola") as Node3D
					_check(gondola != null and gondola.position.y < -float(org.get("crown_top_y")), "%s: gondola sotto il ventre" % org.name)
					var ports := 0
					if gondola != null:
						for c in gondola.get_children():
							if str(c.name).begins_with("Porthole_"):
								var pm := (c as MeshInstance3D).material_override as BaseMaterial3D
								if pm.emission_enabled and is_equal_approx(pm.emission_energy_multiplier, 2.2) and pm.emission.is_equal_approx(Color(1.0, 0.78, 0.36)):
									ports += 1
					_check(ports >= 6, "%s: oblo' caldi emissivi (%d)" % [org.name, ports])
					_check(nets == 6, "%s: 6 reti da strascico" % org.name)
					_check(org.get_node_or_null("TailFin") != null, "%s: pinna di coda" % org.name)
					_check(org.get_node_or_null("CopperTank_0") != null and org.get_node_or_null("CopperTank_1") != null, "%s: 2 cisterne di rame" % org.name)
		else:
			n_float += 1
			bodies.append(org.get_node_or_null("BellSkirt"))
			var lobes := 0
			for sac: Node3D in sacs:
				if str(sac.name).begins_with("MarginLobe_"):
					lobes += 1
					_check(Vector2(sac.position.x, sac.position.z).length() > float(org.get("radius_m")) * 0.7, "%s: lobo sul bordo della campana" % org.name)
			_check(lobes >= 6 and lobes <= 8, "%s: corona di 6..8 lobi (%d)" % [org.name, lobes])
			_check(org.get_node_or_null("CoreSac") != null, "%s: sacco viscerale" % org.name)
			var two_seg := 0
			for c in org.get_children():
				if str(c.name).begins_with("Tentacle_") and c.get_node_or_null("Knee") != null:
					two_seg += 1
			_check(two_seg >= 4, "%s: tentacoli bi-segmentati (%d)" % [org.name, two_seg])
		for b in bodies:
			var mi := b as MeshInstance3D
			_check(mi != null and (mi.material_override as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
				"%s: massa portante opaca (%s)" % [org.name, mi.name if mi != null else "?"])
	_check(n_float == 44 and n_trawl == 31, "44 floaters e 31 trawlers (%d, %d)" % [n_float, n_trawl])
	for v in ["standard", "bathyscaphe", "siphonophore", "dredge_brig"]:
		_check(seen_variants.has(v), "trawler %s in scena" % v)
	# Habitat: le sacche traslucide scrivono nel depth buffer (nessun TRANSPARENCY_ALPHA puro).
	for st: Node3D in habitats.get_children():
		if str(st.get("style")) != "bio_trawler":
			continue
		var alpha := 0
		var prepass := 0
		for pair in _mesh_materials(st):
			var t := (pair[1] as BaseMaterial3D).transparency
			alpha += 1 if t == BaseMaterial3D.TRANSPARENCY_ALPHA else 0
			prepass += 1 if t == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS else 0
		_check(alpha == 0, "%s: nessun TRANSPARENCY_ALPHA (%d)" % [st.name, alpha])
		if str(st.get("style")) == "bio_trawler":
			_check(prepass > 0, "%s: sacche traslucide con depth pre-pass (%d)" % [st.name, prepass])
	var cam := _scene.get_node_or_null("ChaseCamera") as Camera3D
	_check(cam != null and cam.far >= 8500.0, "camera visibile fino a 8500 m")


func _body_xform(body: CollisionObject3D) -> Transform3D:
	return PhysicsServer3D.body_get_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM)


func _test_physics_sync_scene() -> void:
	var eco := _scene.get_node_or_null("Ecosystem")
	var habitats := _scene.get_node_or_null("Habitats")
	if eco == null or habitats == null:
		_check(false, "Ecosystem e Habitats presenti")
		return
	var org := eco.get_child(0) as Node3D
	# Senza lod_target la sincronizzazione e' sempre attiva (il LOD e' testato a parte).
	org.set("lod_target", null)
	org.call("_process", 0.5)
	for nm in ["HullBody", "CrownBody"]:
		var body := org.get_node_or_null(nm) as StaticBody3D
		_check(body != null and _body_xform(body).origin.is_equal_approx(body.global_transform.origin)
			and body.global_position.is_equal_approx(org.global_position), "%s/%s sincronizzato subito col physics server" % [org.name, nm])
	var st := habitats.get_child(0) as Node3D
	st.set("lod_target", null)
	st.call("_process", 0.7)
	for nm in ["HullBody", "PadBody"]:
		var body := st.get_node_or_null(nm) as StaticBody3D
		_check(body != null and _body_xform(body).is_equal_approx(body.global_transform), "%s/%s sincronizzato subito col physics server" % [st.name, nm])
	var lod_player := _scene.get_node_or_null("Player")
	org.set("lod_target", lod_player)
	st.set("lod_target", lod_player)


func _test_wing_collider_scene() -> void:
	var player := _scene.get_node_or_null("Player") as CharacterBody3D
	if player == null:
		_check(false, "Player presente")
		return
	var wc := player.get_node_or_null("WingCollider") as CollisionShape3D
	_check(wc != null, "WingCollider presente")
	if wc == null:
		return
	var cap := wc.shape as CapsuleShape3D
	_check(cap != null and is_equal_approx(cap.radius, 0.42) and is_equal_approx(cap.height, 5.4), "capsula 0.42 x 5.4")
	_check(wc.scale == Vector3.ONE and _all_unscaled(player), "collider del pilota non scalati")
	_check(wc.position.is_equal_approx(Vector3(0.0, 0.25, 0.15)) and is_equal_approx(wc.rotation.z, PI * 0.5), "capsula orizzontale lungo X")
	_check((wc.global_transform.basis * Vector3.UP).normalized().dot(player.global_transform.basis.x.normalized()) > 0.99 or
		(wc.global_transform.basis * Vector3.UP).normalized().dot(player.global_transform.basis.x.normalized()) < -0.99, "asse della capsula lungo l'apertura alare")
	# Attraccato/morto: disattivo. In volo: attivo.
	if int(player.get("state")) == 2:
		player.call("respawn")
	if int(player.get("state")) == 1:
		player.call("respawn")
	_check(int(player.get("state")) == 0 and wc.disabled, "WingCollider disattivo da attraccato")
	player.call("launch")
	_check(int(player.get("state")) == 1 and not wc.disabled, "WingCollider attivo in volo")
	player.call("_die", SuitSystemsScript.Status.IMPACT)
	_check(wc.disabled, "WingCollider disattivo da morto")
	player.call("respawn")
	player.call("launch")
	# Contatto laterale: un palo a 2.3 m di lato manca il busto (sfera 1.2 m) ma non l'ala.
	var pole := StaticBody3D.new()
	pole.name = "TestPole"
	var ps := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(0.4, 30.0, 0.4)
	ps.shape = pbox
	pole.add_child(ps)
	_scene.add_child(pole)
	var captured: Array = []
	var cb := func(sp: float, sev: float, nm: String) -> void: captured.append([sp, sev, nm])
	player.connect("collided", cb)
	var suit: Variant = player.get("suit")
	var origin := Vector3(6000.0, 1500.0, 6000.0)
	var results: Array = []
	for enabled in [true, false]:
		suit.reset()
		captured.clear()
		player.global_transform = Transform3D(Basis.IDENTITY, origin)
		player.force_update_transform()
		pole.global_position = origin + Vector3(2.3, 0.0, -5.0)
		pole.force_update_transform()
		wc.disabled = not enabled
		player.set("_impact_cooldown", 0.0)
		var hit := false
		for i in range(1200):
			var pre := Vector3(0.0, 0.0, -4.0)
			player.velocity = pre
			player.move_and_slide()
			if player.get_slide_collision_count() > 0:
				hit = true
				player.call("_resolve_collisions", pre)
				break
		results.append([hit, player.velocity, captured.duplicate(), float(suit.acid_wear)])
	wc.disabled = int(player.get("state")) != 1
	player.disconnect("collided", cb)
	pole.queue_free()
	var on: Array = results[0]
	var off: Array = results[1]
	_check(bool(on[0]), "l'ala tocca il palo laterale")
	_check(not bool(off[0]), "senza WingCollider il busto passa accanto al palo")
	_check((on[1] as Vector3).z > 0.0, "rimbalzo all'indietro dopo il contatto alare (vz %.2f)" % (on[1] as Vector3).z)
	var cap_events: Array = on[2]
	_check(cap_events.size() == 1 and is_equal_approx(float(cap_events[0][1]), PlayerControllerScript.CONTACT_FEEDBACK_SEVERITY)
		and float(cap_events[0][0]) >= 2.5 and float(cap_events[0][0]) < 6.0, "contatto lieve: collided con severita' 0.18 (%s)" % [cap_events])
	_approx(float(on[3]), 0.0, 0.0001, "contatto lieve senza danni alla tuta")
	_check(SuitSystemsScript.IMPACT_SAFE_SPEED_MS == 6.0 and PlayerControllerScript.CONTACT_FEEDBACK_SPEED_MS == 2.5, "soglie 2.5 / 6.0 m/s")
	player.call("respawn")


func _test_collided_wiring_scene() -> void:
	var player := _scene.get_node_or_null("Player")
	var cam := _scene.get_node_or_null("ChaseCamera")
	var hud := _scene.get_node_or_null("HUD")
	var visor: Variant = hud.get("visor_overlay") if hud != null else null
	if player == null or cam == null or not (visor is Object):
		_check(false, "Player, ChaseCamera e VisorOverlay presenti")
		return
	var audio := _scene.get_node_or_null("ProceduralAudio")
	player.emit_signal("collided", 3.0, 0.18, "Test")
	_check(float(cam.call("get_impact_shake")) > 0.1, "player.collided -> scossa della camera")
	_check(float((visor as Object).call("get_impact_flash")) > 0.2, "player.collided -> flash del visore")
	_check(audio != null and bool(audio.call("is_impact_active")), "player.collided -> colpo audio")


func _test_collision_rebound() -> void:
	var P := PlayerControllerScript
	var n := Vector3(0.0, 0.0, 1.0)
	var rigid: Dictionary = P.compute_collision_rebound(Vector3(0.0, 0.0, -20.0), Vector3.ZERO, n, false)
	_approx(float(rigid["closing_speed"]), 20.0, 0.0001, "velocita' di chiusura frontale")
	_approx(float(rigid["effective_speed"]), 20.0, 0.0001, "struttura rigida: velocita' piena")
	_approx((rigid["velocity"] as Vector3).z, 20.0 * P.RESTITUTION_RIGID, 0.0001, "rimbalzo secco lungo la normale")
	var bio: Dictionary = P.compute_collision_rebound(Vector3(0.0, 0.0, -20.0), Vector3.ZERO, n, true)
	_approx(float(bio["effective_speed"]), 13.0, 0.0001, "membrana: -35% di velocita' effettiva")
	_check((bio["velocity"] as Vector3).z > (rigid["velocity"] as Vector3).z, "membrana piu' elastica")
	var slow: Dictionary = P.compute_collision_rebound(Vector3(0.0, 0.0, -2.0), Vector3.ZERO, n, false)
	_approx((slow["velocity"] as Vector3).z, P.IMPACT_MIN_PUSH_MS, 0.0001, "spinta minima di distacco")
	var oblique: Dictionary = P.compute_collision_rebound(Vector3(10.0, 0.0, -10.0), Vector3.ZERO, n, false)
	_approx((oblique["velocity"] as Vector3).x, 10.0 * P.TANGENT_RETENTION, 0.0001, "componente tangenziale smorzata")
	_approx(float(oblique["closing_speed"]), 10.0, 0.0001, "solo la componente normale conta")
	var away: Dictionary = P.compute_collision_rebound(Vector3(0.0, 0.0, 5.0), Vector3.ZERO, n, false)
	_check(float(away["closing_speed"]) == 0.0 and away["velocity"] == Vector3(0.0, 0.0, 5.0), "nessun urto se ci si allontana")
	var moving: Dictionary = P.compute_collision_rebound(Vector3(8.0, 0.0, 0.0), Vector3(8.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), true)
	_approx(float(moving["closing_speed"]), 0.0, 0.0001, "stessa deriva dell'organismo: nessun urto")
	var unnorm: Dictionary = P.compute_collision_rebound(Vector3(0.0, -10.0, 0.0), Vector3.ZERO, Vector3(0.0, 5.0, 0.0), false)
	_approx(float(unnorm["closing_speed"]), 10.0, 0.0001, "normale non unitaria normalizzata")
	for bad: Vector3 in [Vector3(NAN, 0.0, 0.0), Vector3(INF, INF, INF)]:
		var r: Dictionary = P.compute_collision_rebound(bad, bad, bad, true)
		_check((r["velocity"] as Vector3).is_finite() and is_finite(float(r["effective_speed"])), "vettori non finiti gestiti")


func _test_suit_apply_impact() -> void:
	var S := SuitSystemsScript
	_check(S.Status.IMPACT == 3 and S.status_name(S.Status.IMPACT) == "IMPACT", "stato IMPACT")
	_check(S.IMPACT_SAFE_SPEED_MS == 6.0 and S.IMPACT_LETHAL_SPEED_MS == 38.0, "soglie 6 / 38 m/s")
	var suit := S.new()
	var r := suit.apply_impact(5.0)
	_check(not bool(r["damaged"]) and suit.acid_wear == 0.0 and suit.oxygen == 100.0 and suit.energy == 100.0, "urto lieve: nessun danno")
	r = suit.apply_impact(NAN)
	_check(not bool(r["damaged"]), "velocita' NaN ignorata")
	r = suit.apply_impact(20.0)
	var sev := (20.0 - 6.0) / 32.0
	_check(bool(r["damaged"]) and not bool(r["lethal"]) and suit.status == S.Status.ALIVE, "urto medio: danno, ancora vivo")
	_approx(float(r["severity"]), sev, 0.0001, "severita' proporzionale")
	_approx(suit.acid_wear, lerpf(8.0, 55.0, sev), 0.0001, "usura strutturale")
	_approx(suit.oxygen, 100.0 - lerpf(3.0, 22.0, sev), 0.0001, "perdita d'urto di O2")
	_approx(suit.energy, 100.0 - lerpf(2.0, 15.0, sev), 0.0001, "perdita d'urto di energia")
	suit.reset()
	r = suit.apply_impact(38.0)
	_check(bool(r["lethal"]) and suit.status == S.Status.IMPACT and suit.acid_wear == 100.0, "schianto a 38 m/s: IMPACT")
	_check(not bool(suit.apply_impact(50.0)["damaged"]), "nessun danno dopo la morte")
	suit.reset()
	# Membrana: 40 m/s di chiusura -> 26 m/s effettivi, non letale.
	var bio: Dictionary = PlayerControllerScript.compute_collision_rebound(Vector3(0.0, 0.0, -40.0), Vector3.ZERO, Vector3.BACK, true)
	r = suit.apply_impact(float(bio["effective_speed"]))
	_check(bool(r["damaged"]) and not bool(r["lethal"]), "membrana biologica attutisce lo schianto")
	suit.reset()
	suit.acid_wear = 90.0
	r = suit.apply_impact(30.0)
	_check(suit.status == S.Status.IMPACT and bool(r["lethal"]), "tuta gia' usurata: cedimento su urto forte")
	suit.reset()
	suit.oxygen = 4.0
	suit.apply_impact(12.0)
	_check(suit.status == S.Status.HYPOXIA, "O2 esaurito dall'urto: ipossia")
	suit.reset()
	suit.kill(S.Status.IMPACT)
	_check(suit.status == S.Status.IMPACT and suit.acid_wear == 100.0, "kill(IMPACT)")
	var hud_text: String = HudControllerScript.DEATH_TEXT.get("IMPACT", "")
	_check(hud_text.begins_with("STRUCTURAL IMPACT"), "testo di morte IMPACT")


func _test_audio_impact() -> void:
	var A := ProceduralAudioScript
	_check(A.IMPACT_DURATION_S == 0.22 and A.IMPACT_MAX_AMP == 0.28, "costanti del colpo")
	var audio: Node = A.new()
	var quiet := {"airspeed": 0.0, "wind_speed_ms": 0.0, "thrust": 0.0, "density_factor": 1.0, "docked": true, "alarm": false}
	var b_quiet: PackedFloat32Array = audio.call("synthesize_buffer", 2048, quiet)
	audio.call("trigger_impact", NAN)
	audio.call("trigger_impact", 0.0)
	audio.call("trigger_impact", -1.0)
	_check(not bool(audio.call("is_impact_active")), "severita' non valida ignorata")
	audio.call("trigger_impact", 1.0)
	_check(bool(audio.call("is_impact_active")), "colpo attivo")
	var b: PackedFloat32Array = audio.call("synthesize_buffer", int(A.MIX_RATE * 0.3), quiet)
	_check(_buffer_valid(b), "campioni del colpo in [-1, 1]")
	_check(A.rms(b) > A.rms(b_quiet) * 3.0, "colpo udibile (%.4f vs %.4f)" % [A.rms(b), A.rms(b_quiet)])
	var peak := 0.0
	var d := 0.0
	for i in range(b.size()):
		peak = maxf(peak, absf(b[i]))
		if i > 0:
			d += (b[i] - b[i - 1]) * (b[i] - b[i - 1])
	_check(peak < 0.9, "nessun clipping (picco %.3f)" % peak)
	_check(sqrt(d / float(b.size() - 1)) / maxf(A.rms(b), 0.000001) < 0.16, "colpo sordo, senza alte frequenze")
	_check(not bool(audio.call("is_impact_active")), "colpo finito dopo 0.22 s")
	audio.call("trigger_impact", 0.01)
	_approx(float(audio.get("_impact_level")), 0.15, 0.0001, "severita' minima 0.15")
	audio.free()
	_approx(A.impact_envelope(0.5), 0.0, 0.0, "inviluppo nullo dopo la durata")
	_approx(A.impact_envelope(NAN), 0.0, 0.0, "inviluppo con NaN")


## AABB di ogni CollisionShape3D di `body` nello spazio locale di `owner_node`.
func _local_shape_aabbs(owner_node: Node3D, body: Node3D) -> Array[AABB]:
	var out: Array[AABB] = []
	var inv := owner_node.global_transform.affine_inverse()
	for cs in body.get_children():
		if cs is CollisionShape3D and (cs as CollisionShape3D).shape != null:
			var mesh := (cs as CollisionShape3D).shape.get_debug_mesh()
			out.append((inv * (cs as CollisionShape3D).global_transform) * mesh.get_aabb())
	return out


## Punto dentro una primitiva (coordinate locali della CollisionShape3D).
func _point_in_shape(shape: Shape3D, p: Vector3) -> bool:
	if shape is SphereShape3D:
		return p.length() <= (shape as SphereShape3D).radius
	if shape is BoxShape3D:
		var h := (shape as BoxShape3D).size * 0.5
		return absf(p.x) <= h.x and absf(p.y) <= h.y and absf(p.z) <= h.z
	if shape is CylinderShape3D:
		var c := shape as CylinderShape3D
		return Vector2(p.x, p.z).length() <= c.radius and absf(p.y) <= c.height * 0.5
	if shape is CapsuleShape3D:
		var k := shape as CapsuleShape3D
		var seg := maxf(k.height * 0.5 - k.radius, 0.0)
		return Vector3(p.x, p.y - clampf(p.y, -seg, seg), p.z).length() <= k.radius
	return false


## Punti del cilindro d'approccio sopra il pad che cadono dentro una forma di HullBody.
func _pad_clearance_hits(st: Node3D, hull: StaticBody3D) -> int:
	var C := HabitatStation
	var hits := 0
	var shapes: Array = []
	for cs in hull.get_children():
		if cs is CollisionShape3D:
			shapes.append([(cs as CollisionShape3D).shape, ((st.global_transform.affine_inverse() * (cs as CollisionShape3D).global_transform)).affine_inverse()])
	for iy in range(12):
		var y := lerpf(C.PAD_CLEAR_Y_MIN, C.PAD_CLEAR_Y_MAX, float(iy) / 11.0)
		for ir in range(8):
			var rr := C.PAD_CLEAR_RADIUS * float(ir) / 7.0
			for ia in range(32):
				var a := TAU * float(ia) / 32.0
				var p := Vector3(cos(a) * rr, y, sin(a) * rr)
				for sh: Array in shapes:
					if _point_in_shape(sh[0], (sh[1] as Transform3D) * p):
						hits += 1
	return hits


func _all_unscaled(root: Node) -> bool:
	for n in root.find_children("*", "", true, false):
		if (n is StaticBody3D or n is CollisionShape3D) and not (n as Node3D).scale.is_equal_approx(Vector3.ONE):
			return false
	return true


func _test_hull_colliders_scene() -> void:
	var habitats := _scene.get_node_or_null("Habitats")
	var eco := _scene.get_node_or_null("Ecosystem")
	if habitats == null or eco == null:
		_check(false, "Habitats ed Ecosystem presenti")
		return
	var styles := {}
	for st: Node3D in habitats.get_children():
		var hull := st.get_node_or_null("HullBody") as StaticBody3D
		_check(hull != null, "%s: HullBody presente" % st.name)
		if hull == null:
			continue
		styles[str(st.get("style"))] = true
		var aabbs := _local_shape_aabbs(st, hull)
		_check(aabbs.size() >= 2, "%s: collider strutturali (%d)" % [st.name, aabbs.size()])
		_check(_all_unscaled(st), "%s: corpi e forme fisiche non scalati" % st.name)
		_check(st.get_node_or_null("PadBody") != null, "%s: PadBody mantenuto" % st.name)
		var hits := _pad_clearance_hits(st, hull)
		_check(hits == 0, "%s: approccio al pad libero (%d punti invasi)" % [st.name, hits])
	_check(styles.size() == 7, "collider in tutti e 7 gli stili (%s)" % [styles.keys()])
	var n_org := 0
	for org: Node3D in eco.get_children():
		var hull := org.get_node_or_null("HullBody") as StaticBody3D
		_check(hull != null, "%s: HullBody presente" % org.name)
		if hull == null:
			continue
		n_org += 1
		_check(_all_unscaled(org), "%s: corpi e forme fisiche non scalati" % org.name)
		var aabbs := _local_shape_aabbs(org, hull)
		var expected := 2
		if str(org.get("organism_kind")) == EcosystemModelScript.KIND_TRAWLER:
			expected = FloatingOrganismScript.trawler_hull_shape_count(str(org.get("variant")))
		_check(aabbs.size() == expected, "%s: %d forme (%d)" % [org.name, expected, aabbs.size()])
		var top_max := -INF
		for box in aabbs:
			top_max = maxf(top_max, box.end.y)
		var limit := float(org.get("crown_top_y")) - FloatingOrganismScript.CROWN_BODY_THICKNESS
		_check(top_max <= limit + 0.001, "%s: corpo sotto la corona (%.2f <= %.2f)" % [org.name, top_max, limit])
	_check(n_org == eco.get_child_count() and n_org >= 10, "HullBody su tutti gli organismi (%d)" % n_org)


## Porta il pilota in volo a `gap` metri (oltre il raggio del suo collider) dal punto `surface`
## lungo la normale `n`, con velocita' `speed` verso la superficie (+ `carry`), e avanza fino all'urto.
## Esegue un frame minimo su habitat e organismi (il LOD fisico segue la nuova posizione del pilota).
func _wake_obstacles(player: Node3D) -> void:
	for group in ["Habitats", "Ecosystem"]:
		var holder := _scene.get_node_or_null(group)
		if holder == null:
			continue
		for n in holder.get_children():
			n.call("_process", 0.0001)
	_check(player != null, "pilota presente per il LOD fisico")


func _fly_into(player: Node3D, surface: Vector3, n: Vector3, speed: float, carry: Vector3, captured: Array) -> void:
	var suit: Variant = player.get("suit")
	if int(player.get("state")) == 2:
		player.call("respawn")
	if int(player.get("state")) == 0:
		player.call("launch")
	suit.reset()
	player.set("pad_zone_station", null)
	player.set("_dock_cooldown", 5.0)
	player.set("_impact_cooldown", 0.0)
	player.set("balloon_active", false)
	player.global_transform = Transform3D(Basis.looking_at(-n, Vector3.UP if absf(n.y) < 0.9 else Vector3.FORWARD), surface + n * 1.5)
	# Come in gioco, gli ostacoli vicini riattivano la fisica al frame successivo al teletrasporto.
	_wake_obstacles(player)
	player.set("velocity", -n * speed + carry)
	var before := captured.size()
	for i in range(30):
		if captured.size() > before or int(player.get("state")) != 1:
			break
		player.set("pad_zone_station", null)
		player.call("_process_flying", 1.0 / 60.0, float(player.call("get_altitude_km")))


func _test_collisions_scene() -> void:
	var player := _scene.get_node_or_null("Player") as Node3D
	var audio := _scene.get_node_or_null("ProceduralAudio")
	var habitats := _scene.get_node_or_null("Habitats")
	var eco := _scene.get_node_or_null("Ecosystem")
	if player == null or audio == null or habitats == null or eco == null:
		_check(false, "nodi della scena presenti")
		return
	var captured: Array = []
	var cb := func(sp: float, sev: float, nm: String) -> void: captured.append([sp, sev, nm])
	player.connect("collided", cb)
	var suit: Variant = player.get("suit")
	# 1) Decollo dal pad: nessun falso impatto.
	if int(player.get("state")) == 2:
		player.call("respawn")
	if int(player.get("state")) != 0:
		player.call("respawn")
	player.call("launch")
	for i in range(20):
		player.call("_process_flying", 1.0 / 60.0, float(player.call("get_altitude_km")))
	_check(captured.is_empty() and float(suit.acid_wear) < 1.0, "decollo senza falsi impatti")
	# 2) Scafo metallico di Relais D'Aquillon (involucro frontier) a 20 m/s.
	var frontier: Node3D = null
	for st: Node3D in habitats.get_children():
		if str(st.get("style")) == "frontier_aerostat":
			frontier = st
	if frontier == null:
		_check(false, "habitat frontier presente")
		player.disconnect("collided", cb)
		return
	var surface := frontier.to_global(Vector3(-24.0, 26.0, 13.0))
	_fly_into(player, surface, Vector3.BACK, 20.0, Vector3.ZERO, captured)
	_check(captured.size() == 1, "urto contro lo scafo rilevato da move_and_slide (%d)" % captured.size())
	if captured.size() == 1:
		_check(str(captured[0][2]) == str(frontier.get("display_name")), "ostacolo: %s" % captured[0][2])
		_check(float(captured[0][0]) > 15.0 and float(captured[0][0]) < 25.0, "velocita' d'urto ~20 m/s (%.1f)" % captured[0][0])
	_check((player.get("velocity") as Vector3).z > 0.0, "rimbalzo all'indietro dallo scafo")
	_check(float(suit.acid_wear) > 20.0 and float(suit.oxygen) < 100.0 and float(suit.energy) < 100.0, "danno alla tuta (usura %.1f)" % suit.acid_wear)
	_check(int(player.get("state")) == 1 and suit.status == SuitSystemsScript.Status.ALIVE, "urto medio: ancora in volo")
	_check(bool(audio.call("is_impact_active")), "colpo sordo nel casco (Main -> ProceduralAudio)")
	# 3) Membrana di un grande wild floater: urto attutito.
	var floater: Node3D = null
	for org: Node3D in eco.get_children():
		if str(org.get("organism_kind")) == EcosystemModelScript.KIND_WILD_FLOATER and float(org.get("radius_m")) >= 20.0:
			floater = org
	if floater != null:
		var r := float(floater.get("radius_m"))
		var ct := float(floater.get("crown_top_y"))
		var band_h := maxf(ct * 1.05, 0.8)
		var yc := ct - FloatingOrganismScript.CROWN_BODY_THICKNESS - 0.05 - band_h * 0.5
		# Il floater e' stato spostato piu' volte in questo frame: allinea subito il server fisico.
		floater.force_update_transform()
		for body in floater.find_children("*", "CollisionObject3D", true, false):
			(body as Node3D).force_update_transform()
		var fsurf := floater.to_global(Vector3(0.0, yc, r * 0.9))
		var drift: Vector3 = floater.call("get_drift_velocity")
		var n0 := captured.size()
		_fly_into(player, fsurf, Vector3.BACK, 20.0, Vector3(drift.x, 0.0, 0.0), captured)
		_check(captured.size() == n0 + 1, "urto contro la cupola del floater rilevato")
		if captured.size() == n0 + 1:
			_check(str(captured[n0][2]) == str(floater.get("display_name")), "ostacolo biologico: %s" % captured[n0][2])
			_check(float(captured[n0][0]) < 20.0 * 0.7, "membrana: velocita' effettiva ridotta (%.1f)" % captured[n0][0])
		_check((player.get("velocity") as Vector3).z - drift.z > 0.0, "rimbalzo elastico dalla membrana")
		_check(suit.status == SuitSystemsScript.Status.ALIVE, "membrana: pilota vivo")
	else:
		_check(false, "floater grande presente")
	# 4) Schianto violento: morte per cedimento strutturale.
	_fly_into(player, surface, Vector3.BACK, 45.0, Vector3.ZERO, captured)
	_check(int(player.get("state")) == 2, "schianto a 45 m/s: pilota morto")
	_check(str(player.get("death_cause")) == "IMPACT", "causa di morte IMPACT (%s)" % player.get("death_cause"))
	player.disconnect("collided", cb)
	player.call("respawn")
	_check(int(player.get("state")) == 0 and suit.status == SuitSystemsScript.Status.ALIVE, "rinascita dopo lo schianto")


func _test_marker_alpha_unit() -> void:
	var H := HudControllerScript
	_check(H.MARKER_SIZE == Vector2(180.0, 30.0), "MARKER_SIZE 180x30")
	_approx(H.compute_marker_alpha(100.0, false, true), 0.92, 0.0001, "selezionato davanti")
	_approx(H.compute_marker_alpha(100.0, true, true), 0.65, 0.0001, "selezionato alle spalle")
	_approx(H.compute_marker_alpha(100.0, true, false), 0.22, 0.0001, "alle spalle: molto discreto")
	_approx(H.compute_marker_alpha(150.0, false, false), 0.55, 0.0001, "vicino: 0.55")
	_approx(H.compute_marker_alpha(750.0, false, false), 0.34, 0.0001, "lontano: 0.34")
	_approx(H.compute_marker_alpha(450.0, false, false), 0.445, 0.0001, "a meta' strada")
	_check(H.compute_marker_alpha(5000.0, false, false) >= 0.34, "molto lontano limitato a 0.34")
	var prev := 1.0
	for d: float in [0.0, 200.0, 400.0, 600.0, 800.0]:
		var a := H.compute_marker_alpha(d, false, false)
		_check(a <= 0.55 and a <= prev, "opacita' non crescente con la distanza (%.0f m: %.3f)" % [d, a])
		prev = a
	for bad: float in [NAN, INF, -INF]:
		var a := H.compute_marker_alpha(bad, false, false)
		_check(not is_nan(a) and a >= 0.0 and a <= 0.55, "distanza non finita gestita")


func _test_hud_discreet_markers() -> void:
	var hud := _scene.get_node_or_null("HUD")
	var root_ctrl := hud.get_node_or_null("HudRoot") as Control if hud != null else null
	if root_ctrl == null:
		_check(false, "HudRoot presente")
		return
	while hud.get("selected_target_index") != -1:
		hud.call("cycle_target")
	hud.call("_update_markers")
	var markers: Array = hud.get("_markers")
	_check(markers.size() == 18, "18 marker habitat")
	var dash := root_ctrl.get_node("CockpitDashboard") as Control
	var radar := root_ctrl.get_node("RadarMinimap") as Control
	var bounds := root_ctrl.get_viewport_rect()
	for m: Label in markers:
		if not m.visible:
			continue
		_check(m.get_theme_font_size("font_size") == 11, "font 11 per marker non selezionato")
		_check(m.get_theme_constant("outline_size") == 2, "outline leggero 2 px")
		_check(m.modulate.a <= 0.55 + 0.0001, "marker non selezionato discreto (alpha %.2f)" % m.modulate.a)
		var r := m.get_global_rect()
		_check(r.size.y <= HudControllerScript.MARKER_SIZE.y + 0.5, "marker alto al massimo 30 px (%.0f)" % r.size.y)
		_check(_rect_inside(r, bounds), "marker nel viewport")
		_check(not r.intersects(dash.get_global_rect()), "marker lontano dal cruscotto")
		_check(not r.intersects(radar.get_global_rect()), "marker lontano dal radar")
	# Il primo bersaglio TAB e' un habitat: marker evidenziato e piu' opaco.
	hud.call("cycle_target")
	var sel: Node3D = hud.call("get_selected_target")
	var idx := (hud.get("stations") as Array).find(sel)
	_check(idx >= 0, "primo bersaglio = habitat")
	if idx >= 0:
		hud.call("_update_markers")
		var m: Label = markers[idx]
		_check(m.text.begins_with(HudControllerScript.TARGET_PREFIX), "prefisso del bersaglio")
		_check(m.get_theme_font_size("font_size") == 12, "font 12 per il bersaglio")
		_check(m.modulate.a >= 0.65 - 0.0001, "bersaglio ben visibile (alpha %.2f)" % m.modulate.a)
		_check(not m.get_global_rect().intersects(dash.get_global_rect()) and not m.get_global_rect().intersects(radar.get_global_rect()),
			"bersaglio lontano da cruscotto e radar")
	while hud.get("selected_target_index") != -1:
		hud.call("cycle_target")


func _test_balloon_closed_loop_scene() -> void:
	var player := _scene.get_node_or_null("Player")
	var hud := _scene.get_node_or_null("HUD")
	if player == null or hud == null:
		_check(false, "Player e HUD presenti")
		return
	var S := SuitSystemsScript
	var suit: Variant = player.get("suit")
	var home: Node3D = player.get("last_station")
	suit.reset()
	player.call("launch")
	var o2_start := float(suit.oxygen)
	player.call("_toggle_balloon")
	_check(bool(player.get("balloon_active")), "B: pallone dispiegato")
	_approx(float(suit.oxygen), o2_start - S.BALLOON_O2_COST, 0.0001, "15% di O2 nel pallone")
	player.call("_emit_telemetry")
	var tele: Dictionary = player.get("last_telemetry")
	_approx(float(tele.get("balloon_stored_o2", -1.0)), S.BALLOON_O2_COST, 0.0001, "telemetria balloon_stored_o2")
	hud.call("on_telemetry", tele)
	_approx(float((hud.get("cockpit_dashboard") as Control).get("balloon_stored_o2")), S.BALLOON_O2_COST, 0.0001, "cruscotto mostra l'O2 nel pallone")
	# Volo con pallone aperto: nessun ritiro automatico, gas invariato.
	var gas := float(suit.balloon_gas)
	for i in range(120):
		player.call("_process_flying", 1.0 / 60.0, float(player.call("get_altitude_km")))
	_check(bool(player.get("balloon_active")), "il pallone non si chiude da solo")
	_approx(float(suit.balloon_gas), gas, 0.0001, "gas del pallone invariato in volo")
	# Ritiro con B: O2 restituito.
	var o2_before := float(suit.oxygen)
	player.call("_toggle_balloon")
	_check(not bool(player.get("balloon_active")), "B: pallone ritirato")
	_approx(float(suit.oxygen), o2_before + S.BALLOON_O2_COST, 0.0001, "O2 restituito alle bombole")
	_approx(float(suit.balloon_stored_o2), 0.0, 0.0, "pallone vuoto")
	# Attracco con pallone aperto: O2 recuperato automaticamente.
	player.call("_toggle_balloon")
	var o2_open := float(suit.oxygen)
	player.call("dock_at", home, true)
	_check(not bool(player.get("balloon_active")), "attracco chiude il pallone")
	_approx(float(suit.oxygen), minf(o2_open + S.BALLOON_O2_COST, 100.0), 0.0001, "attracco: O2 tornato nelle bombole")
	_approx(float(suit.balloon_stored_o2), 0.0, 0.0, "attracco: pallone vuoto")
	# O2 insufficiente: rifiuto.
	player.call("launch")
	suit.oxygen = 10.0
	player.call("_toggle_balloon")
	_check(not bool(player.get("balloon_active")), "pallone rifiutato con O2 < 16%")
	_approx(float(suit.oxygen), 10.0, 0.0001, "O2 intatto dopo il rifiuto")
	player.call("dock_at", home, true)
	suit.reset()


# --- Pallone d'emergenza sempre verticale -------------------------------------------

func _pilot_attitude(yaw_deg: float, pitch_deg: float, roll_deg: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Basis(Vector3.RIGHT, deg_to_rad(pitch_deg)) * Basis(Vector3.FORWARD, deg_to_rad(roll_deg))


func _basis_ok(b: Basis) -> bool:
	for v: Vector3 in [b.x, b.y, b.z]:
		if not v.is_finite() or absf(v.length() - 1.0) > 0.0001:
			return false
	return absf(b.x.dot(b.y)) < 0.0001 and absf(b.y.dot(b.z)) < 0.0001 and absf(b.z.dot(b.x)) < 0.0001 and absf(b.determinant() - 1.0) < 0.0001


func _test_balloon_upright_basis() -> void:
	var P := PlayerControllerScript
	_check(P.BALLOON_ANCHOR_LOCAL == Vector3(0.0, 0.35, 0.0), "ancoraggio del pallone a (0, 0.35, 0)")
	var bad := 0
	var cases := 0
	for yaw: float in [0.0, 37.0, -110.0, 180.0]:
		for pitch: float in [0.0, 45.0, -45.0, 89.0, -89.0, 90.0, -90.0]:
			for roll: float in [0.0, 60.0, -60.0, 180.0]:
				cases += 1
				var pb := _pilot_attitude(yaw, pitch, roll)
				var b: Basis = P.upright_balloon_basis(pb, Vector3(0.6, 0.0, -0.8))
				if not (_basis_ok(b) and b.y.is_equal_approx(Vector3.UP)):
					bad += 1
	_check(bad == 0, "base verticale e ortonormale per tutti gli assetti (%d/%d errati)" % [bad, cases])
	# Segue la sola rotta orizzontale.
	var b37: Basis = P.upright_balloon_basis(_pilot_attitude(37.0, 30.0, 60.0))
	var want := -Basis(Vector3.UP, deg_to_rad(37.0)).z
	_check((-b37.z).distance_to(want) < 0.0001, "il pallone segue lo yaw del pilota")
	# Muso in verticale: usa la rotta di riserva.
	var b90: Basis = P.upright_balloon_basis(_pilot_attitude(0.0, 90.0, 0.0), Vector3(1.0, 0.3, 0.0))
	_check((-b90.z).distance_to(Vector3.RIGHT) < 0.0001, "a 90 gradi usa la rotta di riserva")
	var b_nan: Basis = P.upright_balloon_basis(Basis(Vector3(NAN, 0, 0), Vector3(0, NAN, 0), Vector3(0, 0, NAN)), Vector3(NAN, 0.0, NAN))
	_check(_basis_ok(b_nan) and b_nan.y.is_equal_approx(Vector3.UP), "base non finita gestita senza NaN")
	var b_zero: Basis = P.upright_balloon_basis(_pilot_attitude(0.0, -90.0, 0.0), Vector3.UP)
	_check(_basis_ok(b_zero) and b_zero.y.is_equal_approx(Vector3.UP), "riserva verticale -> FORWARD")


func _test_balloon_upright_scene() -> void:
	var player := _scene.get_node_or_null("Player") as Node3D
	if player == null:
		_check(false, "Player presente")
		return
	var balloon := _rig_node(player, "Balloon")
	var rig := _rig_node(player, "BodyRig")
	var visual := player.get_node_or_null("Visual")
	_check(balloon != null and visual != null and balloon.get_parent() == visual, "Balloon resta figlio di Visual")
	if balloon == null or rig == null:
		return
	var envelope: MeshInstance3D = null
	for child in balloon.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh is SphereMesh:
			envelope = child
	_check(envelope != null, "involucro del pallone presente")
	if envelope == null:
		return
	var home: Node3D = player.get("last_station")
	var suit: Variant = player.get("suit")
	suit.reset()
	player.call("launch")
	player.call("_toggle_balloon")
	_check(bool(player.get("balloon_active")), "pallone aperto")
	player.set("_balloon_scale", 1.0)
	var start := player.global_transform
	var rig_local_up: Vector3 = Vector3.ZERO
	for att: Vector3 in [Vector3(0, 0, 0), Vector3(20, 45, 0), Vector3(0, -60, 0), Vector3(-75, 90, 0),
			Vector3(0, 0, 60), Vector3(110, 0, -90), Vector3(0, 0, 180), Vector3(30, 45, 180)]:
		var label := "yaw %.0f pitch %.0f roll %.0f" % [att.x, att.y, att.z]
		player.global_transform = Transform3D(_pilot_attitude(att.x, att.y, att.z), start.origin)
		player.call("_update_visuals", 0.0)
		var bb := balloon.global_transform.basis
		_check(bb.y.normalized().dot(Vector3.UP) > 0.9999, "%s: pallone verticale" % label)
		_check(bb.x.is_finite() and bb.y.is_finite() and bb.z.is_finite(), "%s: nessun NaN" % label)
		var e := envelope.global_position
		var p := player.global_position
		_check(absf(e.x - p.x) < 0.05 and absf(e.z - p.z) < 0.05, "%s: involucro sulla verticale del pilota (%.3f, %.3f)" % [label, e.x - p.x, e.z - p.z])
		_check(e.y > p.y + 3.5, "%s: involucro sopra il pilota (%.2f m)" % [label, e.y - p.y])
		# Il pilota ruota sotto il pallone: BodyRig resta solidale al Player.
		var local_up: Vector3 = (player.global_transform.basis.inverse() * rig.global_transform.basis.y).normalized()
		if rig_local_up == Vector3.ZERO:
			rig_local_up = local_up
		_check(local_up.distance_to(rig_local_up) < 0.001, "%s: BodyRig ruota col pilota" % label)
		if absf(att.y) >= 60.0 or absf(att.z) >= 90.0:
			_check(rig.global_transform.basis.y.normalized().dot(Vector3.UP) < 0.9, "%s: BodyRig non resta verticale" % label)
	player.global_transform = start
	player.call("_toggle_balloon")
	player.call("_update_visuals", 0.0)
	player.call("dock_at", home, true)
	suit.reset()


# --- Tuoni realistici, fascia di quiete, nuvole 3D -----------------------------------

func _test_lightning_thresholds() -> void:
	var W := WeatherSystemScript
	_approx(W.BASE_LIGHTNING_RATE, 0.08, 0.0, "BASE_LIGHTNING_RATE 0.08")
	_approx(W.LIGHTNING_CELL_RATE_SCALE, 0.35, 0.0, "LIGHTNING_CELL_RATE_SCALE 0.35")
	_approx(W.NEAR_LIGHTNING_DIST_M, 220.0, 0.0, "NEAR_LIGHTNING_DIST_M 220")
	var distinct := {}
	for i in range(64):
		var th := W.strike_threshold(i)
		_check(th >= 1.15 and th <= 2.85, "soglia %d in [1.15, 2.85] (%.3f)" % [i, th])
		_approx(th, W.strike_threshold(i), 0.0, "soglia deterministica")
		if i < 8:
			distinct[snappedf(th, 0.001)] = true
	_check(distinct.size() >= 5, "almeno 5 soglie distinte nei primi 8 fulmini (%d)" % distinct.size())
	_approx(W.strike_threshold(-5), W.strike_threshold(0), 0.0, "indice negativo come 0")
	var near := 0
	for i in range(100):
		if W.is_near_strike_index(i):
			near += 1
	_check(near >= 30 and near <= 50, "circa 40%% di fulmini vicini (%d/100)" % near)
	# Cella fuori portata: il tasso di fondo e' l'unico contributo.
	var w := _weather()
	var vortex := _cell(w, "styx_maelstrom")
	var center := WeatherSystemScript.cell_world_center(vortex)
	# Cella isolata: le correnti raddoppiate vicine (portata 2.5 x raggio) non devono contribuire.
	w.cells = [vortex]
	var full := w.lightning_rate_at(center, float(vortex["alt_km"]), 1.0)
	_approx(full, W.BASE_LIGHTNING_RATE + float(vortex["lightning_rate"]) * W.LIGHTNING_CELL_RATE_SCALE, 0.0001, "tasso al centro cella scalato del 35%")


func _test_thunder_envelope() -> void:
	var A := ProceduralAudioScript
	_approx(A.THUNDER_FREQ_MIN, 24.0, 0.0, "THUNDER_FREQ_MIN 24")
	_approx(A.THUNDER_FREQ_MAX, 58.0, 0.0, "THUNDER_FREQ_MAX 58")
	_approx(A.THUNDER_DISTANCE_REF_M, 250.0, 0.0, "THUNDER_DISTANCE_REF_M 250")
	_approx(A.thunder_near_factor(30.0), 1.0, 0.0, "30 m: vicino")
	_approx(A.thunder_near_factor(210.0), 0.5, 0.0001, "210 m: a meta'")
	_approx(A.thunder_near_factor(500.0), 0.0, 0.0, "500 m: lontano")
	_approx(A.thunder_near_factor(NAN), 0.0, 0.0, "NaN: lontano")
	# Lontano: nessuno schiocco, crescita graduale fino al climax, poi coda.
	var far_s := []
	for t: float in [0.0, 0.10, 0.35, 1.05, 2.5, 5.0]:
		var e: Dictionary = A.thunder_envelope(t, 0.0)
		_approx(float(e["crack"]), 0.0, 0.0, "lontano: niente schiocco a %.2f s" % t)
		far_s.append(float(e["swell"]))
	_approx(float(far_s[0]), 0.0, 0.0001, "lontano: parte da 0")
	_check(far_s[3] > far_s[2] and far_s[2] > far_s[1], "lontano: crescita graduale (%.2f < %.2f < %.2f)" % [far_s[1], far_s[2], far_s[3]])
	_approx(float(far_s[3]), 1.0, 0.0001, "lontano: climax a 1.05 s")
	_check(far_s[4] < far_s[3] and far_s[5] > 0.0, "lontano: coda lunga")
	_approx(float(A.thunder_envelope(6.3, 0.0)["total"]), 0.0, 0.0, "lontano: finito dopo ~6.2 s")
	# Vicino: schiocco forte subito, climax rapido a 0.30 s.
	var crack_max := 0.0
	for t: float in [0.005, 0.015, 0.03, 0.05]:
		crack_max = maxf(crack_max, float(A.thunder_envelope(t, 1.0)["crack"]))
	_check(crack_max > 0.5, "vicino: schiocco > 0.5 nei primi 0.05 s (%.2f)" % crack_max)
	_approx(float(A.thunder_envelope(0.30, 1.0)["swell"]), 1.0, 0.0001, "vicino: climax a 0.30 s")
	_approx(float(A.thunder_envelope(0.5, 1.0)["crack"]), 0.0, 0.0, "schiocco finito dopo 0.24 s")
	_approx(float(A.thunder_envelope(4.3, 1.0)["total"]), 0.0, 0.0, "vicino: finito dopo ~4.2 s")
	for bad: float in [NAN, -1.0]:
		var e: Dictionary = A.thunder_envelope(bad, 0.5)
		_approx(float(e["total"]), 0.0, 0.0, "eta' anomala gestita")
	var weird: Dictionary = A.thunder_envelope(0.4, NAN)
	_check(not is_nan(float(weird["total"])) and float(weird["total"]) <= 1.0, "near_factor NaN gestito")


func _thunder_profile(distance_m: float) -> Dictionary:
	var a: Node = ProceduralAudioScript.new()
	var silent := {"airspeed": 0.0, "wind_speed_ms": 0.0, "thrust": 0.0, "density_factor": 1.0, "docked": true, "alarm": false}
	a.call("trigger_thunder", 1.0, distance_m)
	var buf: PackedFloat32Array = a.call("synthesize_buffer", 22050 * 3, silent)
	var win := 2205
	var peak_t := 0.0
	var peak := 0.0
	for i in range(buf.size() / win):
		var acc := 0.0
		for j in range(win):
			acc += buf[i * win + j] * buf[i * win + j]
		var r := sqrt(acc / float(win))
		if r > peak:
			peak = r
			peak_t = float(i) * 0.1
	var first := 0.0
	for j in range(5512):
		first += buf[j] * buf[j]
	var hf := 0.0
	var lf := 0.0
	for j in range(1, buf.size()):
		var d := buf[j] - buf[j - 1]
		hf += d * d
		lf += buf[j] * buf[j]
	var valid := _buffer_valid(buf)
	a.free()
	return {"peak_t": peak_t, "first_rms": sqrt(first / 5512.0), "hf_ratio": hf / maxf(lf, 1e-9), "valid": valid}


func _test_thunder_synthesis() -> void:
	var near := _thunder_profile(100.0)
	var far := _thunder_profile(500.0)
	_check(bool(near["valid"]) and bool(far["valid"]), "campioni finiti in [-1, 1]")
	_check(float(near["first_rms"]) > float(far["first_rms"]) * 4.0, "vicino: piu' energia nei primi 0.25 s (%.4f vs %.4f)" % [near["first_rms"], far["first_rms"]])
	_check(float(near["hf_ratio"]) > float(far["hf_ratio"]) * 20.0, "vicino: piu' contenuto medio-alto (schiocco) (%.4f vs %.5f)" % [near["hf_ratio"], far["hf_ratio"]])
	_check(float(far["peak_t"]) > 0.6, "lontano: picco di RMS dopo 0.6 s (%.1f s)" % far["peak_t"])
	_check(float(near["peak_t"]) < 0.6, "vicino: climax rapido (%.1f s)" % near["peak_t"])
	# Il tuono finisce: dopo la coda non e' piu' attivo.
	var a: Node = ProceduralAudioScript.new()
	a.call("trigger_thunder", 1.0, 500.0)
	_check(bool(a.call("is_thunder_active")), "tuono attivo")
	a.call("synthesize_buffer", 22050 * 7, {"docked": true})
	_check(not bool(a.call("is_thunder_active")), "tuono esaurito dopo ~6.2 s")
	a.call("trigger_thunder", NAN, 100.0)
	_check(not bool(a.call("is_thunder_active")), "intensita' NaN ignorata")
	a.free()


func _test_thunder_delay() -> void:
	_approx(MainScript.MAX_THUNDER_DELAY_S, 2.6, 0.0, "MAX_THUNDER_DELAY_S 2.6")
	_approx(MainScript.thunder_delay_for_distance(0.0), 0.0, 0.0, "0 m: sincrono")
	_approx(MainScript.thunder_delay_for_distance(40.0), 0.0, 0.0, "40 m: sincrono")
	_check(MainScript.thunder_delay_for_distance(100.0) > 0.0, "100 m: piccolo ritardo")
	_check(MainScript.thunder_delay_for_distance(219.0) < 0.55, "vicino: < 0.55 s")
	_check(MainScript.thunder_delay_for_distance(600.0) > 1.5, "lontano: ritardo naturale")
	_approx(MainScript.thunder_delay_for_distance(5000.0), 2.6, 0.0, "limite 2.6 s")
	_approx(MainScript.thunder_delay_for_distance(NAN), 0.0, 0.0, "NaN gestito")


## Passaggi per lo zero al secondo (~ frequenza dominante) del motore a una data spinta.
func _zero_cross_rate(A: GDScript, base: Dictionary, thrust: float) -> float:
	var data := base.duplicate()
	data["thrust"] = thrust
	var a: Node = A.new()
	var b := PackedFloat32Array()
	for k in range(3):
		b = a.call("synthesize_buffer", 22050, data)
	a.free()
	var crossings := 0
	for i in range(1, b.size()):
		if (b[i - 1] < 0.0) != (b[i] < 0.0):
			crossings += 1
	return float(crossings) * 0.5 * 22050.0 / float(b.size())


## Filtro passa-banda a variabili di stato: guadagno 1 sul centro, forte attenuazione lontano.
func _test_audio_svf_bandpass() -> void:
	var A := ProceduralAudioScript
	var c: Vector4 = A.svf_bp_coeffs(2000.0, 15.0, 22050.0)
	var g := tan(PI * 2000.0 / 22050.0)
	_approx(c.w, 1.0 / 15.0, 0.000001, "k = 1/Q")
	_approx(c.x, 1.0 / (1.0 + g * (g + c.w)), 0.000001, "a1 ZDF")
	_approx(c.y, g * c.x, 0.000001, "a2 = g*a1")
	_approx(c.z, g * c.y, 0.000001, "a3 = g*a2")
	# Frequenza oltre Nyquist o Q assurdo: coefficienti comunque finiti.
	for args: Array in [[1.0e9, 15.0], [-50.0, 15.0], [2000.0, 0.0], [2000.0, -3.0]]:
		var cc: Vector4 = A.svf_bp_coeffs(args[0], args[1], 22050.0)
		_check(is_finite(cc.x) and is_finite(cc.y) and is_finite(cc.z) and is_finite(cc.w) and cc.x > 0.0, "coefficienti finiti per fc=%s q=%s" % [args[0], args[1]])
	var gains := {}
	for f: float in [2000.0, 6000.0, 600.0]:
		var a: Node = A.new()
		var peak := 0.0
		for i in range(8000):
			var y: float = a.call("_svf_step", sin(TAU * f * float(i) / 22050.0), c, 1)
			if i > 4000:
				peak = maxf(peak, absf(y))
		a.free()
		gains[f] = peak
	_check(gains[2000.0] > 0.85 and gains[2000.0] < 1.15, "guadagno ~1 sulla frequenza centrale (%.3f)" % gains[2000.0])
	_check(gains[6000.0] < 0.15 and gains[600.0] < 0.15, "banda stretta: fuori centro < 0.15 (%.3f, %.3f)" % [gains[6000.0], gains[600.0]])


## Sibilo del vento sui toni alti, ad alta risonanza.
func _test_audio_helmet_wind() -> void:
	var A := ProceduralAudioScript
	_check(A.WIND_WHISTLE1_MIN_HZ == 1100.0 and A.WIND_WHISTLE1_MAX_HZ == 2400.0 and A.WIND_WHISTLE1_Q == 7.5, "primo sibilo 1100..2400 Hz, Q 7.5")
	_check(A.WIND_WHISTLE2_MIN_HZ == 1850.0 and A.WIND_WHISTLE2_MAX_HZ == 3600.0 and A.WIND_WHISTLE2_Q == 10.0, "secondo sibilo 1850..3600 Hz, Q 10")
	_check(A.WIND_WHISTLE1_Q < 12.0 and A.WIND_WHISTLE2_Q < 12.0, "risonanza ariosa, niente fischietto")
	_check(A.WIND_WHISTLE_SPEED_REF_MS == 65.0, "riferimento velocita' del sibilo 65 m/s")
	_check(A.WIND_CUTOFF_MIN_HZ == 110.0 and A.WIND_CUTOFF_MAX_HZ == 340.0, "corpo del vento scuro e basso")
	# Niente LFO ciclico da sirena: le raffiche sono rumore filtrato.
	var src := FileAccess.get_file_as_string("res://src/procedural_audio.gd")
	_check(not src.contains("_whistle_lfo"), "nessun LFO ciclico del sibilo")
	_check(src.contains("_wind_gust_lp"), "raffiche aperiodiche da rumore passa-basso")
	var quiet := {"airspeed": 0.0, "wind_speed_ms": 70.0, "turbulence": 0.0, "thrust": 0.0, "density_factor": 1.1, "docked": true, "alarm": false}
	var cases := {"quiet": quiet}
	for sp: float in [5.0, 25.0, 70.0]:
		cases["air%d" % int(sp)] = {"airspeed": sp, "wind_speed_ms": 80.0, "turbulence": 1.5, "thrust": 0.0, "density_factor": 0.5, "docked": false, "alarm": false}
	var res := {}
	for key: String in cases:
		var a: Node = A.new()
		a.set("master_volume", 0.35)
		var b := PackedFloat32Array()
		for k in range(4):
			b = a.call("synthesize_buffer", 8192, cases[key])
		_check(_buffer_valid(b), "campioni vento validi (%s)" % key)
		var d := 0.0
		for i in range(1, b.size()):
			d += (b[i] - b[i - 1]) * (b[i] - b[i - 1])
		var r := A.rms(b)
		res[key] = Vector2(r, sqrt(d / float(b.size() - 1)) / maxf(r, 0.000001))
		a.free()
	var w: Vector2 = res["air70"]
	var q: Vector2 = res["quiet"]
	var slow: Vector2 = res["air5"]
	var mid: Vector2 = res["air25"]
	_check(w.x > q.x * 2.0, "vento udibile in volo veloce (%.4f vs %.4f)" % [w.x, q.x])
	_check(w.x < 0.14, "vento contenuto (rms %.4f < 0.14)" % w.x)
	_check(w.y > 0.35, "sibilo risonante ad alta velocita' (rapporto %.3f)" % w.y)
	_check(slow.y < 0.16, "da fermi niente fischio nonostante il vento zonale (rapporto %.3f)" % slow.y)
	_check(w.x > mid.x * 1.8, "il sibilo cresce con la velocita' (%.4f vs %.4f)" % [w.x, mid.x])
	_check(mid.y > slow.y and w.y > mid.y, "il tono si schiarisce con la velocita'")


func _test_calm_band_factor() -> void:
	var V := AtmosphereVisualsScript
	_check(V.CALM_BAND_MIN_KM == 51.0 and V.CALM_BAND_MAX_KM == 56.5, "canyon di quiete 51-56.5 km")
	_check(V.CALM_RAMP_OUT_KM == 1.0 and V.CALM_RAMP_IN_KM == 0.5, "raccordo netto 1.0 / 0.5 km")
	_check(V.CALM_FOG_MULTIPLIER == 0.22, "nebbia del canyon al 22%")
	for alt: float in [51.5, 53.0, 54.0, 55.0, 56.0]:
		_approx(V.calm_band_factor(alt), 1.0, 0.0001, "quiete piena a %.1f km" % alt)
	for alt: float in [40.0, 47.0, 49.5, 50.0, 57.5, 58.5, 62.0, 70.0]:
		_approx(V.calm_band_factor(alt), 0.0, 0.0001, "nessuna quiete a %.1f km" % alt)
	var mid_lo := V.calm_band_factor(50.75)
	var mid_hi := V.calm_band_factor(56.75)
	_approx(mid_lo, 0.5, 0.0001, "raccordo inferiore a meta' (50.75 km)")
	_approx(mid_hi, 0.5, 0.0001, "raccordo superiore a meta' (56.75 km)")
	var prev := 0.0
	for i in range(21):
		var a := 49.9 + float(i) * 0.1
		var f := V.calm_band_factor(a)
		_check(f >= prev - 0.0001, "raccordo monotono (%.1f km)" % a)
		prev = f
	for bad: float in [NAN, INF, -INF]:
		_approx(V.calm_band_factor(bad), 0.0, 0.0, "quota non finita gestita")
	_approx(V.CLOUD_SNAP_STEP_M, V.CLOUD_MESH_SIZE_M / float(V.CLOUD_SUBDIVISIONS + 1), 0.0001, "snap = passo dei vertici")
	var lower := 0
	var upper := 0
	for deck: Dictionary in V.CLOUD_DECKS:
		if float(deck["alt_km"]) <= 50.2:
			lower += 1
		elif float(deck["alt_km"]) >= 56.8:
			upper += 1
		_check(float(deck["relief_m"]) > 0.0 and float(deck["relief_m"]) <= 72.0, "rilievo 3D fino a 72 m")
	_check(lower == 2 and upper == 2, "due strati fino a 50.2 km e due da 56.8 km")
	var sea: Dictionary = V.CLOUD_DECKS[1]
	var vault: Dictionary = V.CLOUD_DECKS[2]
	_check(float(sea["alt_km"]) == 50.2 and float(sea["relief_m"]) == 72.0 and float(sea["coverage"]) == 0.92 and float(sea["opacity"]) == 0.96,
		"oceano inferiore denso e scolpito a 50.2 km")
	_check(float(vault["alt_km"]) == 56.8 and float(vault["relief_m"]) == 65.0 and float(vault["coverage"]) == 0.84 and float(vault["opacity"]) == 0.92,
		"volta superiore a 56.8 km")
	# Il canyon sta tutto tra i due bordi: quiete piena solo sopra il mare e sotto la volta.
	_check(V.calm_band_factor(float(sea["alt_km"])) < 0.1 and V.calm_band_factor(float(vault["alt_km"])) < 0.5, "bordi del canyon fuori dalla quiete piena")


func _test_cloud_decks_scene() -> void:
	var visuals := _scene.get_node_or_null("AtmosphereVisuals")
	if visuals == null:
		_check(false, "AtmosphereVisuals presente")
		return
	var V := AtmosphereVisualsScript
	var layers: Array = visuals.get("cloud_layers")
	_check(layers.size() == 4, "4 strati nuvolosi")
	for layer: MeshInstance3D in layers:
		var plane := layer.mesh as PlaneMesh
		_check(plane != null and plane.subdivide_width == 64 and plane.subdivide_depth == 64, "%s suddiviso 64x64" % layer.name)
		var verts: PackedVector3Array = plane.get_mesh_arrays()[Mesh.ARRAY_VERTEX]
		var xs := {}
		for v in verts:
			xs[snappedf(v.x, 0.001)] = true
		var keys: Array = xs.keys()
		keys.sort()
		_approx(float(keys[1]) - float(keys[0]), V.CLOUD_SNAP_STEP_M, 0.001, "passo dei vertici = snap 87.5 m")
		var mat := layer.material_override as ShaderMaterial
		_check(float(mat.get_shader_parameter("relief_height")) > 0.0, "rilievo 3D attivo su %s" % layer.name)
		_check(mat.get_shader_parameter("sun_dir") is Vector3, "direzione del sole passata allo shader")
		_check(fposmod(layer.position.x, V.CLOUD_SNAP_STEP_M) < 0.001 or fposmod(layer.position.x, V.CLOUD_SNAP_STEP_M) > V.CLOUD_SNAP_STEP_M - 0.001, "strato agganciato al passo di 87.5 m")
	var billows: Array = visuals.get("cloud_billows")
	_check(V.BILLOW_SPAN_M == 1800.0, "cumuli in un raggio di 1800 m")
	_check(V.CLOUD_PLANE_SIZE == 5600.0 and V.CLOUD_SNAP_STEP_M == 87.5, "piano nuvole 5600 m, passo 87.5 m")
	_check(billows.size() == 36, "36 cumuli 3D (%d)" % billows.size())
	var root_b := visuals.get_node_or_null("CloudBillows")
	_check(root_b != null and root_b.get_child_count() == 36, "contenitore CloudBillows")
	var model := _model()
	var lower := 0
	var upper := 0
	for b: Node3D in billows:
		var alt := model.world_y_to_altitude_km(b.global_position.y)
		var is_lower := bool(b.get_meta("lower", false))
		if is_lower and alt >= 50.3 - 0.01 and alt <= 50.8 + 0.01:
			lower += 1
		elif not is_lower and alt >= 56.2 - 0.01 and alt <= 56.7 + 0.01:
			upper += 1
		var lobes := b.get_child_count()
		_check(lobes >= 3 and lobes <= 4, "3-4 lobi per cumulo")
		for lobe: MeshInstance3D in b.get_children():
			var sm := lobe.mesh as SphereMesh
			_check(sm != null and sm.radius >= 35.0 and sm.radius <= 95.0, "lobo di raggio 35-95 m")
			_check(lobe.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "cumuli senza ombre")
			var m := lobe.material_override as StandardMaterial3D
			var want_alpha := V.BILLOW_LOWER_ALPHA if bool(b.get_meta("lower", false)) else V.BILLOW_UPPER_ALPHA
			_check(m != null and m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL,
				"cumulo illuminato per pixel")
			_check(m != null and is_equal_approx(m.roughness, 0.95) and m.emission_enabled and is_equal_approx(m.albedo_color.a, want_alpha),
				"cumulo ruvido, emissione morbida, opacita' %.2f" % want_alpha)
	_check(lower == 22 and upper == 14, "22 torri sul mare inferiore e 14 banchi sotto la volta (%d / %d)" % [lower, upper])
	# Deriva col vento e riposizionamento attorno al pilota.
	var player := _scene.get_node_or_null("Player") as Node3D
	var b0: Node3D = billows[0]
	var base0: Vector2 = b0.get_meta("base_xz")
	visuals.call("_update_billows", 1.0, player.global_position)
	var base1: Vector2 = b0.get_meta("base_xz")
	_check(base1.x > base0.x, "i cumuli derivano verso +X col vento")
	for b: Node3D in billows:
		var off := Vector2(b.position.x - player.global_position.x, b.position.z - player.global_position.z)
		_check(absf(off.x) <= V.BILLOW_SPAN_M * 0.5 + 0.01 and absf(off.y) <= V.BILLOW_SPAN_M * 0.5 + 0.01, "cumulo attorno al pilota")


func _test_calm_band_visuals() -> void:
	var visuals := _scene.get_node_or_null("AtmosphereVisuals")
	var player := _scene.get_node_or_null("Player")
	if visuals == null or player == null:
		_check(false, "AtmosphereVisuals e Player presenti")
		return
	var V := AtmosphereVisualsScript
	var model := _model()
	var env := visuals.get("environment") as Environment
	var atmo54 := model.sample(54.0)
	visuals.call("update_for_altitude", 54.0, atmo54, Vector3.ZERO)
	var base54 := float(atmo54["fog_density"]) * V.FOG_DENSITY_SCALE
	_approx(env.fog_density, base54 * 0.22, 0.000001, "nebbia ridotta al 22% a 54 km")
	var t54 := clampf((54.0 - AtmosphereModelScript.ALTITUDE_MIN_KM) / (AtmosphereModelScript.ALTITUDE_MAX_KM - AtmosphereModelScript.ALTITUDE_MIN_KM), 0.0, 1.0)
	var plain_top := Color(0.45, 0.16, 0.05).lerp(Color(0.86, 0.88, 0.95), t54)
	var sky := visuals.get("sky_material") as ProceduralSkyMaterial
	var top54: Color = visuals.get("_base_sky_top")
	_check(_color_dist(top54, plain_top.lerp(V.CALM_SKY_TOP, 0.55)) < 0.001, "zenit del canyon verso CALM_SKY_TOP (55%)")
	_check(_color_dist(top54, V.CALM_SKY_TOP) < _color_dist(plain_top, V.CALM_SKY_TOP), "zenit piu' vicino alla tinta del canyon")
	var plain_hor: Color = (atmo54["fog_color"] as Color).lightened(0.1)
	_check(_color_dist(sky.sky_horizon_color, plain_hor.lerp(V.CALM_SKY_HORIZON, 0.5)) < 0.001, "orizzonte avorio-dorato nel canyon (50%)")
	_check(env.fog_density < base54, "aria piu' limpida nella fascia di quiete")
	_approx(float(visuals.get("last_calm_factor")), 1.0, 0.0001, "fattore di quiete 1 a 54 km")
	var acid_atmo := atmo54.duplicate()
	acid_atmo["acid_intensity"] = 0.9
	visuals.call("update_for_altitude", 54.0, acid_atmo, Vector3.ZERO)
	_check(not (visuals.get("acid_rain") as CPUParticles3D).emitting, "niente pioggia acida nel cuore della quiete")
	var sun := visuals.get("sun") as DirectionalLight3D
	var sun54 := sun.light_energy
	var atmo47 := model.sample(47.0)
	visuals.call("update_for_altitude", 47.0, atmo47, Vector3.ZERO)
	_approx(env.fog_density, float(atmo47["fog_density"]) * V.FOG_DENSITY_SCALE, 0.000001, "nebbia piena a 47 km")
	var t47 := clampf((47.0 - AtmosphereModelScript.ALTITUDE_MIN_KM) / (AtmosphereModelScript.ALTITUDE_MAX_KM - AtmosphereModelScript.ALTITUDE_MIN_KM), 0.0, 1.0)
	_check(_color_dist(visuals.get("_base_sky_top"), Color(0.45, 0.16, 0.05).lerp(Color(0.86, 0.88, 0.95), t47)) < 0.001, "cielo normale fuori dal canyon")
	var atmo60 := model.sample(60.0)
	visuals.call("update_for_altitude", 60.0, atmo60, Vector3.ZERO)
	_approx(env.fog_density, float(atmo60["fog_density"]) * V.FOG_DENSITY_SCALE, 0.000001, "nebbia piena a 60 km")
	visuals.call("update_for_altitude", 47.0, atmo47, Vector3.ZERO)
	var rain47 := atmo47.duplicate()
	rain47["acid_intensity"] = 0.9
	visuals.call("update_for_altitude", 47.0, rain47, Vector3.ZERO)
	_check((visuals.get("acid_rain") as CPUParticles3D).emitting, "pioggia acida sotto la fascia di quiete")
	_check(sun54 > sun.light_energy, "sole piu' forte nella fascia di quiete")
	# Ripristino per la quota reale del pilota.
	var alt: float = player.call("get_altitude_km")
	visuals.call("update_for_altitude", alt, model.sample(alt), Vector3.ZERO)


func _key(keycode: int, physical: int = 0, unicode: int = 0) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = keycode as Key
	k.physical_keycode = physical as Key
	k.unicode = unicode
	k.pressed = true
	return k


func _test_throttle_keys() -> void:
	var P := PlayerControllerScript
	var tops := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]
	var pads := [KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6, KEY_KP_7, KEY_KP_8, KEY_KP_9]
	for i in range(9):
		var want := float(i + 1) * 0.1
		_approx(P.throttle_preset_from_key(tops[i]), want, 0.0001, "tasto %d -> %.1f" % [i + 1, want])
		_approx(P.throttle_preset_from_key(pads[i]), want, 0.0001, "tastierino %d -> %.1f" % [i + 1, want])
		_approx(P.throttle_preset_from_key(0, tops[i]), want, 0.0001, "physical %d -> %.1f" % [i + 1, want])
	_approx(P.throttle_preset_from_key(KEY_0), 1.0, 0.0, "tasto 0 -> 100%")
	_approx(P.throttle_preset_from_key(KEY_KP_0), 1.0, 0.0, "tastierino 0 -> 100%")
	_approx(P.throttle_preset_from_key(KEY_BACKSLASH), 0.0, 0.0, "KEY_BACKSLASH -> spento")
	_approx(P.throttle_preset_from_key(0, KEY_BACKSLASH), 0.0, 0.0, "physical BACKSLASH -> spento")
	_approx(P.throttle_preset_from_key(KEY_NONE, KEY_QUOTELEFT, 92), 0.0, 0.0, "layout italiano: unicode 92 -> spento")
	for other in [KEY_A, KEY_W, KEY_SHIFT, KEY_SPACE, KEY_TAB, KEY_ESCAPE, KEY_B, KEY_KP_ADD]:
		_approx(P.throttle_preset_from_key(other), -1.0, 0.0, "tasto %d ignorato" % other)
	# Shift = impulso 100% sopra il preset; senza energia sempre zero.
	_approx(P.effective_thrust_ratio(0.3, 1.0, true), 1.0, 0.0, "Shift con preset 30% -> 100%")
	_approx(P.effective_thrust_ratio(0.3, 0.0, true), 0.3, 0.0001, "rilascio Shift -> preset 30%")
	_approx(P.effective_thrust_ratio(0.0, 0.0, true), 0.0, 0.0, "motore spento")
	_approx(P.effective_thrust_ratio(0.8, 1.0, false), 0.0, 0.0, "energia esaurita: zero con Shift")
	_approx(P.effective_thrust_ratio(0.8, 0.0, false), 0.0, 0.0, "energia esaurita: zero con preset")
	_approx(P.effective_thrust_ratio(NAN, INF, true), 0.0, 0.0, "valori non finiti -> 0")
	_approx(P.effective_thrust_ratio(2.0, -1.0, true), 1.0, 0.0, "preset limitato a 1")


func _test_doubled_drafts() -> void:
	var want := {"colonne_thermique_nord": 180.0, "colonne_thermique_ouest": 160.0, "chute_des_profondeurs": 200.0,
		"colonne_thermique_est": 220.0, "colonne_thermique_nord_ouest": 220.0, "abime_oriental": 220.0,
		"styx_maelstrom": 150.0, "aquillon_cyclone": 130.0, "vortex_meridional": 160.0,
		"colonne_thermique_extreme_est": 240.0, "colonne_thermique_extreme_ouest": 240.0, "maelstrom_sud_est": 180.0, "abime_sud_ouest": 220.0}
	var from_json := _weather()
	var fallback := WeatherSystemScript.new()
	for w: WeatherSystemScript in [from_json, fallback]:
		_check(w.cells.size() == 13, "13 celle")
		for c: Dictionary in w.cells:
			_approx(float(c["radius_m"]), float(want[c["id"]]), 0.0, "%s raggio %.0f" % [c["id"], want[c["id"]]])
	# Il flusso verticale copre il nuovo raggio: a 1.5x il vecchio raggio dall'asse c'e' ancora corrente.
	var up := _cell(from_json, "colonne_thermique_nord")
	var center := WeatherSystemScript.cell_world_center(up)
	var probe := center + Vector3(135.0, 0.0, 0.0)
	var flow: Dictionary = from_json.sample_flow(probe, float(up["alt_km"]))
	_check((flow["wind_delta"] as Vector3).y > 0.5, "corrente ascensionale attiva a 135 m dall'asse (%.2f)" % (flow["wind_delta"] as Vector3).y)
	# Radar: raggio in pixel proporzionale al raggio raddoppiato.
	var radar := RadarMinimapScript.new()
	radar.call("update_radar", Vector3.ZERO, 0.0, [], from_json.cells)
	var blips: Array = radar.get("last_cell_blips")
	var px_up := 0.0
	for b: Dictionary in blips:
		if b["kind"] == "updraft":
			px_up = maxf(px_up, float(b["radius_px"]))
	_approx(px_up, 240.0 * RadarMinimapScript.RADAR_RADIUS_PX / RadarMinimapScript.RADAR_RANGE_M, 0.0001, "radar: raggio massimo updraft 240 m")
	radar.free()


func _test_flight_gauges_integrated() -> void:
	var D := CockpitDashboardScript
	var dash: Variant = D.new()
	dash.update_from_telemetry({"airspeed": 40.0, "thrust": 0.3, "atmo": {"temp_c": 90.0, "wind_speed_ms": 70.0, "acid_intensity": 0.4, "pressure_bar": 0.8}})
	var specs: Array = dash.flight_gauge_specs()
	var ids := []
	var labels := []
	for sp: Dictionary in specs:
		ids.append(sp["id"])
		labels.append(sp["label"])
	_check(ids == ["airspeed", "temp", "wind", "thrust", "acid"], "5 quadranti di volo in ordine")
	_check(labels == ["AIR m/s", "TEMP °C", "WIND m/s", "THRUST %", "ACID %"], "etichette dei quadranti di volo")
	var centers := [Vector2(56, 200), Vector2(160, 200), Vector2(264, 200), Vector2(88, 266), Vector2(232, 266)]
	var panel := Rect2(Vector2.ZERO, D.DASHBOARD_SIZE)
	var rects: Array[Rect2] = []
	for i in range(5):
		var sp: Dictionary = specs[i]
		_check(sp["center"] == centers[i] and float(sp["radius"]) == 27.0, "%s: centro e raggio" % sp["id"])
		var r: Rect2 = D.suit_dial_rect(sp["center"], sp["radius"])
		rects.append(r)
		_check(panel.encloses(r), "%s dentro il cruscotto" % sp["id"])
		_check(r.position.y > D.DIVIDER_TOP_Y and r.end.y < D.DIVIDER_SUIT_Y, "%s tra le linee y=166 e y=302" % sp["id"])
		# Valore (cy+15) ed etichetta (cy+27) restano sopra la linea successiva.
		_check(Vector2(sp["center"]).y + 27.0 < D.DIVIDER_SUIT_Y, "%s: testi dentro la fascia" % sp["id"])
	for sp: Dictionary in dash.suit_gauge_specs():
		var r: Rect2 = D.suit_dial_rect(sp["center"], sp["radius"])
		rects.append(r)
		_check(r.position.y > D.DIVIDER_SUIT_Y and not r.intersects(D.BALLOON_PLAQUE_RECT), "%s sotto y=302 e sopra la targa" % sp["id"])
	_check(rects.size() == 9, "9 quadranti in tutto")
	for a in range(rects.size()):
		for b in range(a + 1, rects.size()):
			_check(not rects[a].intersects(rects[b]), "quadranti %d e %d separati" % [a, b])
	# Pressione centrata tra THRUST e ACID senza toccarli.
	var p_rect := Rect2(D.PRESSURE_TEXT_X - 40.0, D.FLIGHT_ROW2_Y - 8.0, 80.0, 14.0)
	_check(not p_rect.intersects(rects[3]) and not p_rect.intersects(rects[4]), "pressione tra i due quadranti")
	# Valori e colori.
	var thr: Dictionary = specs[3]
	_approx(float(thr["ratio"]), 0.3, 0.0001, "THRUST ratio 0.3")
	_check(thr["value_text"] == "30%" and thr["color"] == D.AMBER, "THRUST 30% ambra")
	_check(str(specs[4]["value_text"]) == "40%" and specs[4]["color"] == D.ACID_YELLOW, "ACID 40% giallo")
	_check(specs[1]["color"] == D.AMBER, "TEMP 90 C ambra")
	dash.update_from_telemetry({"atmo": {"acid_intensity": 0.8}})
	_check(dash.flight_gauge_specs()[4]["color"] == D.ALERT_RED, "ACID oltre 70% rosso")
	dash.update_from_telemetry({"atmo": {"acid_intensity": 0.1}})
	_check(dash.flight_gauge_specs()[4]["color"] == D.TEXT, "ACID basso neutro")
	dash.update_from_telemetry({"thrust": 5.0, "atmo": {"acid_intensity": NAN}})
	_approx(float(dash.flight_gauge_specs()[3]["ratio"]), 1.0, 0.0, "THRUST limitato a 100%")
	_approx(float(dash.flight_gauge_specs()[4]["ratio"]), 0.0, 0.0, "ACID NaN -> 0")
	dash.free()


func _test_drafts_scene() -> void:
	var visuals := _scene.get_node_or_null("AtmosphereVisuals")
	var cell_node := visuals.find_child("WeatherCell_ColonneThermiqueNord", true, false) as Node3D if visuals != null else null
	if cell_node == null:
		_check(false, "anelli della colonna termica nord presenti")
		return
	var max_r := 0.0
	for ring in cell_node.get_node("Spin").get_children():
		max_r = maxf(max_r, ((ring as MeshInstance3D).mesh as TorusMesh).outer_radius)
	_check(max_r > 0.75 * 180.0 and max_r <= 0.85 * 180.0 + 0.01, "anelli scalati sul raggio 180 m (%.1f)" % max_r)
	_check(max_r > 0.85 * 90.0 * 1.5, "anelli piu' larghi del vecchio raggio")


func _test_throttle_scene() -> void:
	var player := _scene.get_node_or_null("Player")
	if player == null:
		_check(false, "Player presente")
		return
	player.call("respawn")
	player.call("launch")
	_check(int(player.get("state")) == 1, "in volo")
	_approx(float(player.get("throttle_preset")), 0.0, 0.0, "launch: preset azzerato")
	var suit: SuitSystemsScript = player.get("suit")
	var alt: float = player.call("get_altitude_km")
	player.set("last_atmo", (player.get("atmosphere") as AtmosphereModelScript).sample(alt))
	player.call("_unhandled_input", _key(KEY_3))
	_approx(float(player.get("throttle_preset")), 0.3, 0.0001, "tasto 3 -> preset 30%")
	player.call("_process_flying", 0.016, alt)
	_approx(float(player.get("thrust_ratio")), 0.3, 0.0001, "spinta 30% persistente senza tasti")
	Input.action_press("thrust")
	player.call("_process_flying", 0.016, alt)
	_approx(float(player.get("thrust_ratio")), 1.0, 0.0001, "Shift premuto: 100%")
	Input.action_release("thrust")
	player.call("_process_flying", 0.016, alt)
	_approx(float(player.get("thrust_ratio")), 0.3, 0.0001, "Shift rilasciato: torna al 30%")
	player.call("_unhandled_input", _key(KEY_0))
	_approx(float(player.get("throttle_preset")), 1.0, 0.0, "tasto 0 -> 100%")
	player.call("_unhandled_input", _key(KEY_NONE, KEY_QUOTELEFT, 92))
	_approx(float(player.get("throttle_preset")), 0.0, 0.0, "'\\' -> motore spento")
	player.call("_unhandled_input", _key(KEY_KP_7))
	_approx(float(player.get("throttle_preset")), 0.7, 0.0001, "tastierino 7 -> 70%")
	var saved_energy := suit.energy
	suit.energy = 0.0
	Input.action_press("thrust")
	player.call("_process_flying", 0.016, alt)
	_approx(float(player.get("thrust_ratio")), 0.0, 0.0, "energia esaurita: zero anche con preset e Shift")
	Input.action_release("thrust")
	suit.energy = saved_energy
	# Reset del preset su dock / die / respawn.
	var station: Node3D = player.get("last_station")
	player.call("dock_at", station, true)
	_approx(float(player.get("throttle_preset")), 0.0, 0.0, "dock_at: preset azzerato")
	_check(int(player.get("state")) == 0, "attraccato")
	player.call("_unhandled_input", _key(KEY_5))
	_approx(float(player.get("throttle_preset")), 0.0, 0.0, "da attraccato i tasti motore sono ignorati")
	player.call("launch")
	player.call("_unhandled_input", _key(KEY_5))
	_approx(float(player.get("throttle_preset")), 0.5, 0.0001, "tasto 5 in volo")
	player.call("_die", SuitSystemsScript.Status.OVERHEAT)
	_approx(float(player.get("throttle_preset")), 0.0, 0.0, "_die: preset azzerato")
	player.set("throttle_preset", 0.6)
	player.call("respawn")
	_approx(float(player.get("throttle_preset")), 0.0, 0.0, "respawn: preset azzerato")
	var hud := _scene.get_node_or_null("HUD")
	var hint := hud.get_node_or_null("HudRoot/HintLabel") as Label if hud != null else null
	_check(hint != null and hint.text.contains("1-0/\\ thrust (SHIFT 100%)"), "aiuto con 1-0/\\ thrust (SHIFT 100%)")
	_check(hint != null and hint.get_combined_minimum_size().x <= 884.0, "riga di aiuto entro 884 px")


## Simula n tick di volo; ritorna il numero di tick con contatti fisici.
func _fly_ticks(player: Node, n: int) -> int:
	var hit_ticks := 0
	for i in range(n):
		player.call("_physics_process", 1.0 / 60.0)
		if (player as CharacterBody3D).get_slide_collision_count() > 0:
			hit_ticks += 1
		if int(player.get("state")) != 1:
			break
	return hit_ticks


func _test_launch_outward_scene() -> void:
	var player := _scene.get_node_or_null("Player") as CharacterBody3D
	var habitats := _scene.get_node_or_null("Habitats")
	if player == null or habitats == null:
		_check(false, "Player e Habitats presenti")
		return
	var stations := habitats.get_children()
	_check(stations.size() == 18, "18 habitat in scena")
	var collided_count := [0]
	var on_collided := func(_s: float, _sev: float, _o: String) -> void: collided_count[0] += 1
	player.connect("collided", on_collided)
	var suit: SuitSystemsScript = player.get("suit")
	var spawn: Node3D = null
	for st: Node3D in stations:
		if str(st.get("habitat_id")) == "relais_daquillon":
			spawn = st
	for st: Node3D in stations:
		var sname := str(st.get("display_name"))
		var out: Vector3 = st.call("get_dock_forward")
		_check(absf(out.y) < 0.00001 and absf(out.length() - 1.0) < 0.0001, "%s: dock_forward orizzontale e unitario" % sname)
		var to_hull := st.to_global(Vector3(-26.0, 0.0, 0.0)) - st.global_position
		to_hull.y = 0.0
		_check(out.dot(to_hull.normalized()) < -0.5, "%s: dock_forward opposto allo scafo" % sname)
		# Serbatoi sul fianco -Z: nessun collider dello scafo nel corridoio +X davanti al pad.
		var hull := st.get_node_or_null("HullBody") as StaticBody3D
		var tank_ok := false
		if hull != null:
			for cs in hull.get_children():
				var box := (cs as CollisionShape3D).shape as BoxShape3D if cs is CollisionShape3D else null
				if box != null and box.size.is_equal_approx(Vector3(8.4, 3.6, 2.2)):
					var p := (cs as CollisionShape3D).position
					tank_ok = p.z < -HabitatStationScript.PAD_RADIUS and absf(p.x) < 0.001
		_check(tank_ok, "%s: blocco serbatoi sul fianco -Z" % sname)
		_check(hull != null and _pad_clearance_hits(st, hull) == 0, "%s: pad ancora sgombro" % sname)
		for pitch_down in [0.0, 0.35]:
			for mode in ["instant", "landing"]:
				player.call("respawn")
				player.call("dock_at", st, true)
				if mode == "landing":
					# Arrivo in volo con la prua verso lo scafo (-X): l'attracco deve girare il pilota.
					player.call("launch")
					player.global_position = st.call("get_dock_position") + Vector3(0.0, 2.0, 0.0)
					player.look_at(player.global_position - out, Vector3.UP)
					player.call("dock_at", st)
				var fwd := -player.global_transform.basis.z
				_check(fwd.dot(out) > 0.99, "%s (%s): muso verso l'esterno (%.3f)" % [sname, mode, fwd.dot(out)])
				collided_count[0] = 0
				player.call("launch")
				if pitch_down > 0.0:
					Input.action_press("pitch_down", pitch_down)
				var hits := _fly_ticks(player, 120)
				Input.action_release("pitch_down")
				_check(hits == 0 and collided_count[0] == 0, "%s (%s, picchiata %.2f): decollo senza contatti (%d tick, %d urti)" % [sname, mode, pitch_down, hits, collided_count[0]])
				_check(suit.status == SuitSystemsScript.Status.ALIVE, "%s (%s): pilota vivo" % [sname, mode])
		# Respawn dopo aver puntato lo scafo: di nuovo rivolto all'esterno.
		player.call("respawn")
		player.call("dock_at", st, true)
		player.set("last_station", st)
		player.call("launch")
		player.look_at(player.global_position - out, Vector3.UP)
		player.call("respawn")
		_check((-player.global_transform.basis.z).dot(out) > 0.99, "%s: respawn rivolto all'esterno" % sname)
	player.disconnect("collided", on_collided)
	# Spawn iniziale: Relais D'Aquillon, muso verso +X della stazione.
	if spawn != null:
		player.set("last_station", spawn)
		player.call("respawn")
		_check((-player.global_transform.basis.z).dot(spawn.call("get_dock_forward")) > 0.99, "spawn Relais D'Aquillon rivolto all'esterno")


func _is_orthonormal(b: Basis, tol: float = 0.001) -> bool:
	if not b.is_finite():
		return false
	var ok := absf(b.x.length() - 1.0) < tol and absf(b.y.length() - 1.0) < tol and absf(b.z.length() - 1.0) < tol
	ok = ok and absf(b.x.dot(b.y)) < tol and absf(b.y.dot(b.z)) < tol and absf(b.x.dot(b.z)) < tol
	return ok and b.determinant() > 0.0


func _test_first_person_units() -> void:
	var C := ChaseCameraScript
	_check(C.CameraMode.THIRD_PERSON == 0 and C.CameraMode.FIRST_PERSON == 1, "modi camera 0/1")
	_approx(C.FIRST_PERSON_SHAKE_ANGLE, 0.014, 0.0, "scossa angolare 0.014 rad")
	var eyes := [Basis.IDENTITY, Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.0)), Basis.from_euler(Vector3(-PI * 0.5, 0.3, 0.0)),
		Basis.from_euler(Vector3(0.2, 1.0, PI)), Basis.from_euler(Vector3(0.0, 0.0, PI * 0.5)), Basis.IDENTITY.scaled(Vector3(2.0, 0.5, 3.0))]
	for i in range(eyes.size()):
		var e: Basis = eyes[i]
		var b0: Basis = C.first_person_basis(e, 0.0, 0.7, -0.4)
		_check(_is_orthonormal(b0), "basis %d ortonormale senza scossa" % i)
		_check((-b0.z).dot(-e.orthonormalized().z) > 0.9999, "basis %d: senza scossa guarda come gli occhi" % i)
		var b1: Basis = C.first_person_basis(e, 0.02, 1.5, -1.2)
		_check(_is_orthonormal(b1), "basis %d ortonormale con scossa" % i)
		var dev := (-b1.z).angle_to(-e.orthonormalized().z)
		_check(dev > 0.0 and dev < 0.06, "basis %d: scossa piccola (%.4f rad)" % [i, dev])
	_check(_is_orthonormal(C.first_person_basis(Basis(), NAN, INF, NAN)), "NaN/INF: basis valida")
	_check(C.first_person_basis(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), 0.01, 1.0, 1.0).is_finite(), "basis degenere: fallback finito")
	var bad := Basis(Vector3(NAN, 0, 0), Vector3.UP, Vector3.BACK)
	_check(_is_orthonormal(C.first_person_basis(bad, 0.01, 1.0, 1.0)), "basis NaN: fallback ortonormale")
	var V := VisorOverlayScript
	for p in [-90.0, -60.0, -10.0, 0.0, 20.0, 75.0, 90.0]:
		for alt in [40.0, 44.0, 52.0, 62.0, 70.0]:
			var g: float = V.compute_sun_glint(p, alt)
			_check(g >= 0.0 and g <= 1.0, "glint in [0,1] (%.0f deg, %.0f km)" % [p, alt])
			_approx(g, V.compute_sun_glint(p, alt), 0.0, "glint deterministico")
	_check(V.compute_sun_glint(30.0, 62.0) > V.compute_sun_glint(30.0, 46.0), "glint piu' forte in quota")
	_check(V.compute_sun_glint(40.0, 55.0) > V.compute_sun_glint(-40.0, 55.0), "glint piu' forte col muso in su")
	var gn: float = V.compute_sun_glint(NAN, INF)
	_approx(gn, V.compute_sun_glint(0.0, 52.0), 0.000001, "NaN/INF -> valori di default")
	_approx(V.compute_sun_glint(0.0, 52.0), clampf((52.0 - 44.0) / 18.0, 0.2, 1.0) * 0.45, 0.000001, "glint a 0 deg e 52 km")


func _test_helmet_visor_overlay() -> void:
	var v := VisorOverlayScript.new()
	v.call("_build")
	var calm := {"state": 1, "suit_heat": 10.0, "oxygen": 90.0, "atmo": {"acid_intensity": 0.1}, "pitch_deg": 20.0, "roll_deg": -30.0, "alt_km": 58.0}
	v.update_from_telemetry(calm, 0.016)
	_check(not v.overlay_rect.visible, "3a persona calma: overlay nascosto")
	_approx(float(v.shader_material.get_shader_parameter("helmet_visor")), 0.0, 0.0, "3a persona: helmet_visor 0")
	v.set_first_person_mode(true)
	_check(v.first_person_mode and v.overlay_rect.visible, "1a persona: overlay visibile")
	_approx(float(v.shader_material.get_shader_parameter("helmet_visor")), 1.0, 0.0, "1a persona: helmet_visor 1")
	v.update_from_telemetry(calm, 0.016)
	_approx(float(v.shader_material.get_shader_parameter("helmet_pitch_rad")), deg_to_rad(20.0), 0.0001, "pitch al visore")
	_approx(float(v.shader_material.get_shader_parameter("helmet_roll_rad")), deg_to_rad(-30.0), 0.0001, "roll al visore")
	_approx(float(v.shader_material.get_shader_parameter("sun_glint")), VisorOverlayScript.compute_sun_glint(20.0, 58.0), 0.0001, "sun_glint al visore")
	_check(v.last_state.keys().size() == 4, "compute_visor_state: sempre 4 chiavi")
	v.update_from_telemetry({"pitch_deg": NAN, "roll_deg": INF, "alt_km": NAN}, 0.016)
	_check(is_finite(v.helmet_pitch_rad) and is_finite(v.helmet_roll_rad) and is_finite(v.sun_glint), "telemetria NaN: riflessi finiti")
	v.set_first_person_mode(false)
	v.update_from_telemetry(calm, 0.016)
	_check(not v.overlay_rect.visible, "ritorno in 3a persona: overlay nascosto")
	v.free()


func _test_first_person_scene() -> void:
	var cam := _scene.get_node_or_null("ChaseCamera") as Camera3D
	var player := _scene.get_node_or_null("Player") as Node3D
	var hud := _scene.get_node_or_null("HUD")
	var visor: Variant = hud.get("visor_overlay") if hud != null else null
	if cam == null or player == null or not (visor is Object):
		_check(false, "ChaseCamera, Player e VisorOverlay presenti")
		return
	var helmet := player.find_child("Helmet", true, false) as Node3D
	_check(InputMap.has_action("toggle_camera"), "azione toggle_camera")
	var has_v := false
	for ev in InputMap.action_get_events("toggle_camera"):
		if ev is InputEventKey and ((ev as InputEventKey).physical_keycode == KEY_V or (ev as InputEventKey).keycode == KEY_V):
			has_v = true
	_check(has_v, "toggle_camera sul tasto V")
	player.call("respawn")
	var st: Node3D = player.get("last_station")
	_check(int(cam.get("camera_mode")) == 0, "default: terza persona")
	_check(helmet != null and helmet.visible, "default: casco visibile")
	_check(not bool((visor as Object).get("first_person_mode")), "default: visore in 3a persona")
	# Tasto V -> prima persona.
	cam.call("_unhandled_input", _key(KEY_V, KEY_V))
	_check(int(cam.get("camera_mode")) == 1 and bool(cam.call("is_first_person")), "V: prima persona")
	_check(not helmet.visible and bool(player.get("is_first_person_active")), "1a persona: casco nascosto")
	_check(bool((visor as Object).get("first_person_mode")), "1a persona: visore del casco attivo")
	_check(((visor as Object).get("overlay_rect") as ColorRect).visible, "1a persona: overlay del visore visibile")
	var f0: float = cam.call("target_fov_for_speed", 0.0)
	var f1: float = cam.call("target_fov_for_speed", 500.0)
	_approx(f0, 76.0, 0.0001, "FOV 1a persona da fermo 76")
	_approx(f1, 98.0, 0.0001, "FOV 1a persona veloce 98")
	var fp: Transform3D = player.call("get_first_person_transform")
	_check(cam.global_position.distance_to(fp.origin) < 0.001, "camera sugli occhi del pilota")
	# Il pilota (con wing-kit) e' alto ~3.3 m: gli occhi stanno ~1.8 m sopra il punto di attracco.
	var eye_h := fp.origin.y - player.global_position.y
	_check(eye_h > 1.5 and eye_h < 2.3, "in piedi: occhi a ~1.8 m sopra l'attracco (%.2f m)" % eye_h)
	_check(fp.origin.y > st.global_position.y + 2.5, "in piedi: occhi ben sopra il pad")
	var out: Vector3 = st.call("get_dock_forward")
	_check((-cam.global_transform.basis.z).dot(out) > 0.9, "in piedi: sguardo verso l'esterno")
	for i in range(5):
		cam.call("_process", 0.016)
	fp = player.call("get_first_person_transform")
	_check(cam.global_position.distance_to(fp.origin) < 0.001, "camera agganciata al casco durante _process")
	# Assetti estremi in volo: nessun gimbal lock, sempre allineata alla vista.
	player.call("launch")
	for e in [Vector3(PI * 0.5, 0, 0), Vector3(-PI * 0.5, 0, 0), Vector3(0, 0, PI * 0.5), Vector3(0, 0, -PI * 0.5), Vector3(0.3, 1.2, PI), Vector3(PI * 0.5, 0.7, PI * 0.5)]:
		player.global_transform.basis = Basis.from_euler(e)
		cam.call("_process", 0.016)
		var b := cam.global_transform.basis
		fp = player.call("get_first_person_transform")
		_check(_is_orthonormal(b, 0.01), "assetto %s: basis ortonormale" % e)
		_check((-b.z).dot(-fp.basis.z) > 0.99, "assetto %s: allineata agli occhi (%.4f)" % [e, (-b.z).dot(-fp.basis.z)])
		_check(cam.global_position.distance_to(fp.origin) < 0.001, "assetto %s: posizione sugli occhi" % e)
	# Urto in prima persona: scossa e flash restano attivi.
	player.emit_signal("collided", 4.0, 0.4, "Test")
	_check(float(cam.call("get_impact_shake")) > 0.1, "1a persona: scossa da urto")
	_check(float((visor as Object).call("get_impact_flash")) > 0.2, "1a persona: flash sul visore")
	var fp2: Transform3D = player.call("get_first_person_transform")
	cam.call("_process", 0.016)
	_check(cam.global_transform.basis.is_finite(), "scossa: basis finita")
	# Di nuovo V -> terza persona dietro al pilota.
	cam.call("_unhandled_input", _key(KEY_V, KEY_V))
	_check(int(cam.get("camera_mode")) == 0, "V di nuovo: terza persona")
	_check(helmet.visible and not bool(player.get("is_first_person_active")), "3a persona: casco visibile")
	_check(not bool((visor as Object).get("first_person_mode")), "3a persona: visore normale")
	_check(cam.global_position.distance_to(player.global_position) > 5.0, "3a persona: camera dietro al pilota")
	_approx(float(cam.call("target_fov_for_speed", 0.0)), 68.0, 0.0001, "FOV 3a persona invariato")
	var hint := hud.get_node_or_null("HudRoot/HintLabel") as Label
	_check(hint != null and hint.text.contains("V view"), "aiuto con V view")
	_check(hint != null and hint.get_combined_minimum_size().x <= 884.0, "riga di aiuto entro 884 px (%.0f)" % hint.get_combined_minimum_size().x)
	player.call("respawn")


func _test_acid_wear_halved() -> void:
	var S := SuitSystemsScript
	_approx(S.ACID_WEAR_RATE, 0.25, 0.0, "ACID_WEAR_RATE 0.25")
	var suit := S.new()
	var atmo := _model().sample(52.0)
	atmo["acid_intensity"] = 1.0
	for i in range(100):
		suit.step(1.0, atmo, 0.0, false, false)
	_approx(suit.acid_wear, 25.0, 0.001, "100 s con acido pieno -> 25%% (%.3f)" % suit.acid_wear)


func _test_wing_damage_suit() -> void:
	var S := SuitSystemsScript
	_check(S.WING_DAMAGE_MIN == 12.0 and S.WING_DAMAGE_MAX == 70.0 and S.WING_HIT_MULTIPLIER == 1.35 and S.WING_REPAIR_RATE == 30.0, "costanti ali")
	var suit := S.new()
	_approx(suit.wing_integrity, 100.0, 0.0, "ali integre all'inizio")
	_check(not suit.is_wings_broken() and suit.wing_health_ratio() == 1.0, "ali sane")
	var soft: Dictionary = suit.apply_impact(5.9)
	_check(not bool(soft["damaged"]) and float(soft["wing_damage"]) == 0.0 and not bool(soft["wings_broken"]), "sotto 6 m/s nessun danno alle ali")
	_approx(suit.wing_integrity, 100.0, 0.0, "ali intatte dopo contatto lieve")
	var sev := (20.0 - 6.0) / (38.0 - 6.0)
	var r: Dictionary = suit.apply_impact(20.0)
	var want := lerpf(12.0, 70.0, sev)
	_approx(float(r["wing_damage"]), want, 0.0001, "urto 20 m/s: danno ali %.1f" % want)
	_approx(suit.wing_integrity, 100.0 - want, 0.0001, "integrita' ridotta")
	var hit := S.new()
	var rw: Dictionary = hit.apply_impact(20.0, true)
	_approx(float(rw["wing_damage"]), want * 1.35, 0.0001, "colpo sull'ala x1.35")
	var weak := S.new()
	_approx(float(weak.apply_impact(6.0)["wing_damage"]), 12.0, 0.0001, "urto minimo: 12 punti")
	var rep := S.new()
	var n := 0
	while not rep.is_wings_broken() and n < 20 and rep.status == S.Status.ALIVE:
		rep.oxygen = 100.0
		rep.acid_wear = 0.0
		rep.apply_impact(25.0, true)
		n += 1
	_check(rep.is_wings_broken() and rep.wing_integrity == 0.0, "urti ripetuti: ali spezzate (%d urti)" % n)
	_check(rep.status == S.Status.ALIVE, "ali spezzate ma pilota vivo")
	var dead := S.new()
	var rl: Dictionary = dead.apply_impact(38.0)
	_check(bool(rl["lethal"]) and bool(rl["wings_broken"]) and dead.wing_integrity == 0.0, "urto letale: ali a 0")
	_approx(float(rl["wing_damage"]), 100.0, 0.0, "urto letale: danno pieno")
	dead.reset()
	_approx(dead.wing_integrity, 100.0, 0.0, "reset: ali a 100")
	# Riparazione solo sugli habitat.
	var E := EcosystemModelScript
	for kind in ["wild_floater", "trawler"]:
		var s2 := S.new()
		s2.wing_integrity = 30.0
		s2.energy = 50.0
		s2.oxygen = 50.0
		s2.acid_wear = 40.0
		s2.refuel(2.0, 1.0, E.refuel_profile_for_kind(kind))
		_approx(s2.wing_integrity, 30.0, 0.0, "%s: ali non riparate" % kind)
		_check(s2.oxygen > 50.0, "%s: O2 ricaricato" % kind)
	var tr := S.new()
	tr.acid_wear = 40.0
	tr.energy = 50.0
	tr.refuel(2.0, 1.0, E.refuel_profile_for_kind("trawler"))
	_check(tr.acid_wear < 40.0 and tr.energy > 50.0, "trawler: energia e acido si ricaricano")
	var hb := S.new()
	hb.wing_integrity = 10.0
	hb.refuel(1.0, 1.0, E.refuel_profile_for_kind("habitat"))
	_approx(hb.wing_integrity, 40.0, 0.0001, "habitat: +30%/s")
	hb.refuel(5.0, 1.0, E.refuel_profile_for_kind("habitat"))
	_approx(hb.wing_integrity, 100.0, 0.0, "habitat: fino a 100")
	var base := S.new()
	base.wing_integrity = 0.0
	base.refuel(1.0)
	_approx(base.wing_integrity, 30.0, 0.0001, "profilo vuoto = habitat")


func _test_wing_lift_physics() -> void:
	var F := FlightPhysicsScript
	_approx(F.BROKEN_WING_SIDE_DRAG_FACTOR, 0.25, 0.0, "smorzamento laterale residuo 0.25")
	_approx(F.wing_lift_scale(0.5), 0.5, 0.0, "scala 0.5")
	_approx(F.wing_lift_scale(-1.0), 0.0, 0.0, "scala limitata a 0")
	_approx(F.wing_lift_scale(3.0), 1.0, 0.0, "scala limitata a 1")
	_approx(F.wing_lift_scale(NAN), 1.0, 0.0, "NaN -> 1")
	_approx(F.wing_lift_scale(INF), 1.0, 0.0, "INF -> 1")
	var phys := F.new()
	phys.turbulence_enabled = false
	var atmo := _model().sample(52.0)
	var b := Basis.from_euler(Vector3(deg_to_rad(5.0), 0.0, 0.0))
	var v := Vector3(0.0, -2.0, -40.0)
	var full: Dictionary = phys.compute_step(v, b, atmo, 0.0, false, 0.016)
	var full2: Dictionary = phys.compute_step(v, b, atmo, 0.0, false, 0.016, Vector3.ZERO, 1.0)
	_approx(float(full["lift_force"]), float(full2["lift_force"]), 0.0, "default = ali sane")
	_approx(float(full["wing_lift_scale"]), 1.0, 0.0, "wing_lift_scale nel risultato")
	var half: Dictionary = phys.compute_step(v, b, atmo, 0.0, false, 0.016, Vector3.ZERO, 0.5)
	_approx(float(half["lift_force"]), float(full["lift_force"]) * 0.5, 0.0001, "portanza dimezzata a 50%")
	var broken: Dictionary = phys.compute_step(v, b, atmo, 0.0, false, 0.016, Vector3.ZERO, 0.0)
	_approx(float(broken["lift_force"]), 0.0, 0.0, "ali spezzate: portanza zero")
	_check((broken["velocity"] as Vector3).y < (full["velocity"] as Vector3).y, "ali spezzate: si cade di piu'")
	var steep := Vector3(0.0, -30.0, -10.0)
	var st_full: Dictionary = phys.compute_step(steep, Basis.IDENTITY, atmo, 0.0, false, 0.016)
	var st_broken: Dictionary = phys.compute_step(steep, Basis.IDENTITY, atmo, 0.0, false, 0.016, Vector3.ZERO, 0.0)
	_check(bool(st_full["is_stalled_aoa"]) and not bool(st_broken["is_stalled_aoa"]), "senza ali nessuno stallo alare")
	var side := Vector3(15.0, 0.0, -30.0)
	var sd_full: Dictionary = phys.compute_step(side, Basis.IDENTITY, atmo, 0.0, false, 0.05)
	var sd_broken: Dictionary = phys.compute_step(side, Basis.IDENTITY, atmo, 0.0, false, 0.05, Vector3.ZERO, 0.0)
	_check((sd_broken["velocity"] as Vector3).x > (sd_full["velocity"] as Vector3).x, "ali spezzate: meno smorzamento laterale")


func _test_wing_damage_ui() -> void:
	var D := CockpitDashboardScript
	_check(D.wing_status_color(100.0) == D.OK_GREEN and D.wing_status_color(75.0) == D.OK_GREEN, "WINGS verde >= 75")
	_check(D.wing_status_color(60.0) == D.AMBER and D.wing_status_color(40.0) == D.AMBER, "WINGS ambra >= 40")
	_check(D.wing_status_color(39.0) == D.ALERT_RED and D.wing_status_color(0.0) == D.ALERT_RED, "WINGS rosso sotto 40")
	var dash: Variant = D.new()
	dash.update_from_telemetry({"wing_integrity": 42.0})
	_approx(float(dash.wing_integrity), 42.0, 0.0, "cruscotto: integrita' ali dalla telemetria")
	dash.update_from_telemetry({"wing_integrity": NAN})
	_approx(float(dash.wing_integrity), 100.0, 0.0, "cruscotto: NaN -> 100")
	_check(dash.flight_gauge_specs().size() == 5 and dash.suit_gauge_specs().size() == 4, "quadranti invariati")
	dash.free()
	var fx := FlightEffectsScript.new()
	fx.update_effects(0.016, {"state": 1, "airspeed": 60.0, "roll_deg": 40.0, "density_factor": 1.0})
	_check(fx.last_trail_intensity > 0.0, "scie con ali sane in virata")
	fx.update_effects(0.016, {"state": 1, "airspeed": 60.0, "roll_deg": 40.0, "density_factor": 1.0, "wings_broken": true})
	_approx(fx.last_trail_intensity, 0.0, 0.0, "ali spezzate: nessuna scia")
	_check(fx.trail_points_left.is_empty() and fx.trail_points_right.is_empty(), "ali spezzate: scie cancellate")
	fx.free()


func _test_wing_damage_scene() -> void:
	var player := _scene.get_node_or_null("Player")
	var hud := _scene.get_node_or_null("HUD")
	if player == null or hud == null:
		_check(false, "Player e HUD presenti")
		return
	var suit: SuitSystemsScript = player.get("suit")
	var P := PlayerControllerScript
	_check(P.BROKEN_WING_CONTROL_SCALE == 0.35 and P.WING_DAMAGE_PRIMARIES_PCT == 75.0 and P.WING_DAMAGE_OUTER_PCT == 40.0, "costanti danno ali")
	player.call("respawn")
	var habitat: Node3D = player.get("last_station")
	var wl := player.get("_wing_left") as Node3D
	var wr := player.get("_wing_right") as Node3D
	var collider := player.get("_wing_collider") as CollisionShape3D
	player.call("launch")
	player.call("_sync_wing_collider")
	_check(not collider.disabled, "in volo: collider ali attivo")
	var stages := [[100.0, true, true, true], [74.0, true, true, false], [39.0, true, false, false], [0.0, false, false, false]]
	for st: Array in stages:
		suit.wing_integrity = float(st[0])
		player.call("_update_wing_damage_visuals")
		for w: Node3D in [wl, wr]:
			_check(w.visible == bool(st[1]) and (w.get_node("WingSegment_0") as Node3D).visible == bool(st[1]), "%s a %.0f%%: ala %s" % [w.name, st[0], st[1]])
			_check((w.get_node("WingSegment_1") as Node3D).visible == bool(st[2]) and (w.get_node("WingSegment_2") as Node3D).visible == bool(st[2]), "%s a %.0f%%: sezioni esterne %s" % [w.name, st[0], st[2]])
			_check((w.get_node("Primaries") as Node3D).visible == bool(st[3]), "%s a %.0f%%: remiganti %s" % [w.name, st[0], st[3]])
	# Ali spezzate in volo: niente portanza, comandi al 35%, collider spento, allarme.
	suit.wing_integrity = 0.0
	player.call("_sync_wing_collider")
	_check(collider.disabled, "ali spezzate: collider disattivato")
	var alt: float = player.call("get_altitude_km")
	player.set("last_atmo", (player.get("atmosphere") as AtmosphereModelScript).sample(alt))
	Input.action_press("pitch_up")
	player.call("_process_flying", 0.016, alt)
	Input.action_release("pitch_up")
	_approx(float(player.get("_pitch_input")), 0.35, 0.0001, "ali spezzate: beccheggio al 35%")
	var lf: Dictionary = player.get("last_flight")
	_approx(float(lf["lift_force"]), 0.0, 0.0, "ali spezzate: portanza zero in volo")
	player.call("_emit_telemetry")
	var tele: Dictionary = player.get("last_telemetry")
	_check(float(tele["wing_integrity"]) == 0.0 and bool(tele["wings_broken"]), "telemetria ali")
	hud.call("on_telemetry", tele)
	var alarm := hud.get("_alarm_label") as Label
	_check(alarm.text.contains("WINGS BROKEN - deploy balloon [B] & dock at habitat"), "allarme WINGS BROKEN")
	var dash: Variant = hud.get("cockpit_dashboard")
	_approx(float(dash.wing_integrity), 0.0, 0.0, "cruscotto: WINGS 0%")
	# Il pallone resta disponibile.
	player.call("_toggle_balloon")
	_check(bool(player.get("balloon_active")), "ali spezzate: il pallone si apre")
	player.call("_toggle_balloon")
	# Ali danneggiate ma non spezzate: allarme WING DAMAGE.
	suit.wing_integrity = 50.0
	player.call("_emit_telemetry")
	hud.call("on_telemetry", player.get("last_telemetry"))
	_check(alarm.text.contains("WING DAMAGE (50%) - repair at habitat"), "allarme WING DAMAGE")
	# Floater e trawler non riparano le ali.
	for kind in [EcosystemModelScript.KIND_WILD_FLOATER, EcosystemModelScript.KIND_TRAWLER]:
		var org := _pick_organism(kind, false, false)
		if org == null:
			_check(false, "organismo %s presente" % kind)
			continue
		suit.wing_integrity = 20.0
		suit.oxygen = 50.0
		player.call("dock_at", org, true)
		for i in range(30):
			player.call("_process_docked", 0.1)
		_approx(suit.wing_integrity, 20.0, 0.0, "%s: ali non riparate" % kind)
		_check(suit.oxygen > 50.0, "%s: O2 ricaricato" % kind)
		player.call("_emit_telemetry")
		hud.call("on_telemetry", player.get("last_telemetry"))
		_check(alarm.text.contains("repair only at a habitat"), "%s: avviso riparazione solo su habitat" % kind)
		player.call("launch")
	# Habitat: riparazione a 30%/s fino a 100, ali visibili e collider attivo al decollo.
	suit.wing_integrity = 0.0
	player.call("dock_at", habitat, true)
	player.call("_process_docked", 1.0)
	_approx(suit.wing_integrity, 30.0, 0.001, "habitat: +30% in 1 s")
	for i in range(30):
		player.call("_process_docked", 0.1)
	_approx(suit.wing_integrity, 100.0, 0.0, "habitat: ali riparate al 100%")
	player.call("_update_wing_damage_visuals")
	_check(wl.visible and wr.visible and (wl.get_node("Primaries") as Node3D).visible, "ali di nuovo visibili")
	player.call("launch")
	_check(not collider.disabled, "decollo: collider ali riattivato")
	player.call("respawn")


# --- Ottimizzazione FPS: batching statico, materiali condivisi, luci e LOD ---------------

func _count_render_load(node: Node, acc: Dictionary) -> void:
	if node is MeshInstance3D:
		acc["meshes"] = int(acc["meshes"]) + 1
		var mo := (node as MeshInstance3D).material_override
		if mo != null:
			(acc["materials"] as Dictionary)[mo] = true
	for c in node.get_children():
		_count_render_load(c, acc)


## Spec #8: la scena istanziata passa da 6887 MeshInstance3D / 2901 materiali unici (baseline misurata)
## a un budget molto piu' basso. Habitat + ecosistema (i soli sottoalberi ottimizzati) restano entro
## 85 materiali; Player e AtmosphereVisuals (373 mesh, 63 materiali) non fanno parte dello scope.
func _test_scene_performance_budget() -> void:
	var total := {"meshes": 0, "materials": {}}
	_count_render_load(_scene, total)
	var world := {"meshes": 0, "materials": {}}
	for group in ["Habitats", "Ecosystem"]:
		_count_render_load(_scene.get_node(group), world)
	_check(int(total["meshes"]) <= 3000, "MeshInstance3D in scena <= 3000 (baseline 6887): %d" % int(total["meshes"]))
	_check((total["materials"] as Dictionary).size() <= 160, "materiali unici in scena <= 160 (baseline 2901): %d" % (total["materials"] as Dictionary).size())
	_check((world["materials"] as Dictionary).size() <= 85, "materiali unici di habitat + ecosistema <= 85: %d" % (world["materials"] as Dictionary).size())
	_check(int(world["meshes"]) <= 2500, "mesh di habitat + ecosistema <= 2500: %d" % int(world["meshes"]))
	var player := _scene.get_node("Player")
	for st: Node3D in _scene.get_node("Habitats").get_children():
		var n := st.find_children("*", "MeshInstance3D", true, false).size()
		_check(n <= 25, "%s: <= 25 MeshInstance3D dopo il baking (%d)" % [st.name, n])
		_check(int(st.get("baked_part_count")) >= 60 and int(st.get("baked_metallic_part_count")) >= 20,
			"%s: ricchezza pre-bake (%d parti, %d metalliche)" % [st.name, int(st.get("baked_part_count")), int(st.get("baked_metallic_part_count"))])
		_check(st.get("lod_target") == player, "%s: lod_target = pilota" % st.name)
		var baked := st.find_children("BakedMesh_*", "MeshInstance3D", true, false)
		_check(not baked.is_empty(), "%s: ha mesh fuse BakedMesh_*" % st.name)
		for b: MeshInstance3D in baked:
			# Zero pop-in: le mesh fuse restano visibili fino a far (8500 m).
			_check(b.visibility_range_end == 0.0 and b.material_override != null and b.mesh.get_surface_count() >= 1,
				"%s/%s: sempre visibile, un materiale" % [st.name, b.name])
	for org: Node3D in _scene.get_node("Ecosystem").get_children():
		_check(org.get("lod_target") == player, "%s: lod_target = pilota" % org.name)
		var dome := org.get_node_or_null("Dome") as MeshInstance3D
		_check(dome != null and dome.visibility_range_end == 0.0, "%s: Dome sempre visibile (niente pop-in)" % org.name)
		_check(org.get_node_or_null("HullBody") != null and org.get_node_or_null("CrownBody") != null and org.get_node_or_null("DockArea") != null,
			"%s: CrownBody, HullBody e DockArea intatti" % org.name)


func _lod_target_at(pos: Vector3) -> Node3D:
	var t := Node3D.new()
	root.add_child(t)
	t.global_position = pos
	return t


func _test_habitat_lod() -> void:
	var st := HabitatStation.new()
	st.configure({"id": "lod_hab", "name": "Lod Hab", "style": "colony_relay", "alt_km": 60.0, "pos_xz": Vector2(40000.0, 40000.0)}, 800.0)
	root.add_child(st)
	_check(st.lod_target == null and not st.get("_physics_sleeping"), "senza lod_target: tutto attivo")
	var pad := st.get_node("PadBody") as StaticBody3D
	var hull := st.get_node("HullBody") as StaticBody3D
	var spinner := (st.get("_spinners") as Array)[0] as Node3D
	var base: Vector3 = st.get("_base_position")
	st.call("_process", 0.1)
	_check(pad.collision_layer == 1 and hull.collision_layer == 1, "lod_target null: collision_layer = 1")
	var before := spinner.transform.basis
	st.call("_process", 0.1)
	_check(not spinner.transform.basis.is_equal_approx(before), "lod_target null: spinner animati")
	# Lontano (1500 m): niente fisica e niente animazioni CPU.
	var target := _lod_target_at(base + Vector3(1500.0, 0.0, 0.0))
	st.lod_target = target
	var light := st.get("_beacon_light") as OmniLight3D
	light.light_energy = 7.0
	before = spinner.transform.basis
	st.call("_process", 0.1)
	_check(pad.collision_layer == 0 and hull.collision_layer == 0, "oltre 280 m: collision_layer = 0")
	_check(bool(st.get("_physics_sleeping")), "_physics_sleeping attivo")
	_check(spinner.transform.basis.is_equal_approx(before) and is_equal_approx(light.light_energy, 7.0), "oltre 900 m: spinner e faro sospesi")
	# Fascia 280..900 m: fisica spenta, animazioni attive.
	target.global_position = base + Vector3(500.0, 0.0, 0.0)
	st.call("_process", 0.1)
	_check(pad.collision_layer == 0 and hull.collision_layer == 0, "a 500 m: fisica ancora spenta")
	_check(not spinner.transform.basis.is_equal_approx(before) and not is_equal_approx(light.light_energy, 7.0), "a 500 m: spinner e faro animati")
	# Entro 280 m la fisica torna subito.
	target.global_position = base + Vector3(120.0, 0.0, 0.0)
	st.call("_process", 0.1)
	_check(pad.collision_layer == 1 and hull.collision_layer == 1 and not bool(st.get("_physics_sleeping")), "entro 280 m: collision_layer torna 1")
	# Target liberato: tutto attivo.
	target.global_position = base + Vector3(3000.0, 0.0, 0.0)
	st.call("_process", 0.1)
	_check(pad.collision_layer == 0, "di nuovo lontano: fisica spenta")
	target.free()
	st.call("_process", 0.1)
	_check(pad.collision_layer == 1 and hull.collision_layer == 1, "target non valido: tutto attivo")
	st.free()


func _test_organism_lod() -> void:
	var eco := _scene.get_node("Ecosystem")
	var spec: Dictionary = (eco.get_child(0) as Node).call("get_spec").duplicate()
	spec["id"] = "lod_org"
	var org := FloatingOrganismScript.new()
	org.configure(spec, _scene.get("weather"))
	root.add_child(org)
	org.call("_process", 0.01)
	var crown := org.get_node("CrownBody") as StaticBody3D
	var hull := org.get_node("HullBody") as StaticBody3D
	var tent := (org.get("_tentacles") as Array)[0] as Node3D
	var sac := (org.get("_sacs") as Array)[0] as Node3D
	_check(org.lod_target == null and crown.collision_layer == 1, "senza lod_target: tutto attivo")
	var pos0 := org.position
	# Lontano (1500 m): niente fisica, niente animazioni; la deriva resta fluida.
	var target := _lod_target_at(org.position + Vector3(0.0, 0.0, 1500.0))
	org.lod_target = target
	var rot0 := tent.rotation
	var scale0 := sac.scale
	var last := org.position
	var max_step := 0.0
	var min_step := INF
	for i in range(30):
		org.call("_process", 1.0 / 30.0)
		var step := org.position.distance_to(last)
		max_step = maxf(max_step, step)
		min_step = minf(min_step, step)
		last = org.position
		target.global_position = org.position + Vector3(0.0, 0.0, 1500.0)
	_check(crown.collision_layer == 0 and hull.collision_layer == 0, "oltre 280 m: collision_layer = 0")
	_check(tent.rotation.is_equal_approx(rot0) and sac.scale.is_equal_approx(scale0), "oltre 1100 m: tentacoli e sacche sospesi")
	_check(org.position.distance_to(pos0) > 1.0 and min_step > 0.0, "oltre 1100 m: la deriva avanza ad ogni frame (%.3f m min/frame)" % min_step)
	_check(max_step < 2.0 * min_step + 0.01, "deriva liscia, senza scatti (%.3f / %.3f)" % [min_step, max_step])
	# Fascia media (700 m): animazioni a ~15 Hz, deriva ad ogni frame.
	target.global_position = org.position + Vector3(0.0, 0.0, 700.0)
	org.set("_anim_accum", 0.0)
	rot0 = tent.rotation
	var p1 := org.position
	org.call("_process", 0.02)
	_check(tent.rotation.is_equal_approx(rot0), "a 700 m: nessuna animazione prima di ANIM_MID_INTERVAL_S")
	_check(not org.position.is_equal_approx(p1), "a 700 m: la deriva si aggiorna comunque ad ogni frame")
	for i in range(3):
		org.call("_process", 0.02)
	_check(not tent.rotation.is_equal_approx(rot0), "a 700 m: animazione dopo ~0.066 s")
	_check(crown.collision_layer == 0, "a 700 m: fisica spenta")
	# Vicino (100 m): fisica attiva e animazione ad ogni frame.
	target.global_position = org.position + Vector3(0.0, 0.0, 100.0)
	rot0 = tent.rotation
	org.call("_process", 0.01)
	_check(crown.collision_layer == 1 and hull.collision_layer == 1 and not bool(org.get("_physics_sleeping")), "entro 280 m: collision_layer torna 1")
	_check(not tent.rotation.is_equal_approx(rot0), "entro 450 m: animazione ad ogni frame")
	# Pilota posato: sempre tutto attivo anche se il target e' lontano.
	target.global_position = org.position + Vector3(0.0, 0.0, 3000.0)
	org.set_pilot_docked(true)
	rot0 = tent.rotation
	org.call("_process", 0.01)
	_check(crown.collision_layer == 1 and not tent.rotation.is_equal_approx(rot0), "con pilota posato il LOD e' ignorato")
	org.set_pilot_docked(false)
	# Meteo: lontano lo scarto decade senza query sample_flow.
	org.set("_weather_offset", Vector3(6.0, 2.0, -3.0))
	for i in range(60):
		org.call("_process", 0.1)
		target.global_position = org.position + Vector3(0.0, 0.0, 3000.0)
	_check((org.get("_weather_offset") as Vector3).length() < 0.2, "oltre 1100 m lo scarto meteo decade verso zero")
	target.free()
	org.call("_process", 0.01)
	_check(crown.collision_layer == 1, "target non valido: tutto attivo")
	org.free()


func _test_shared_materials_and_fade() -> void:
	var a := HabitatStation.new()
	a.configure({"id": "mat_a", "name": "A", "style": "colony_relay", "alt_km": 60.0, "pos_xz": Vector2(50000.0, 0.0)}, 800.0)
	var b := HabitatStation.new()
	b.configure({"id": "mat_b", "name": "B", "style": "colony_aerostat", "alt_km": 60.0, "pos_xz": Vector2(50000.0, 500.0)}, 800.0)
	root.add_child(a)
	root.add_child(b)
	_check(a.call("_brass_mat") == b.call("_brass_mat") and a.call("_copper_mat") == b.call("_copper_mat")
		and a.call("_copper_mat") != a.call("_iron_mat"), "ottone/rame condivisi tra stazioni, rame e ferro distinti")
	_check(a.call("_mat", Color(0.1, 0.2, 0.3), 0.5, 0.1) == b.call("_mat", Color(0.1, 0.2, 0.3), 0.5, 0.1), "_mat: stessi parametri -> stessa istanza")
	_check(a.call("_mat", Color(0.1, 0.2, 0.3), 0.5, 0.1) != a.call("_mat", Color(0.1, 0.2, 0.3), 0.6, 0.1), "_mat: parametri diversi -> istanze diverse")
	_check(a.call("_emissive", Color.RED, 2.0) == b.call("_emissive", Color.RED, 2.0), "_emissive condiviso")
	_check(a.call("_glass_mat") == b.call("_glass_mat") and a.call("_translucent", Color.GREEN) == b.call("_translucent", Color.GREEN), "vetro e traslucido condivisi")
	_check(a.get("_beacon_material") != b.get("_beacon_material"), "il materiale del faro e' dedicato (emissione animata)")
	# Luci con distance fade nativo.
	var lights := 0
	for st: Node3D in _scene.get_node("Habitats").get_children():
		for l: OmniLight3D in st.find_children("*", "OmniLight3D", true, false):
			lights += 1
			_check(l.distance_fade_enabled and is_equal_approx(l.distance_fade_begin, HabitatStation.LIGHT_FADE_BEGIN_M)
				and is_equal_approx(l.distance_fade_length, HabitatStation.LIGHT_FADE_LENGTH_M), "%s: luce con distance fade" % st.name)
	for org: Node3D in _scene.get_node("Ecosystem").get_children():
		for l: OmniLight3D in org.find_children("*", "OmniLight3D", true, false):
			lights += 1
			_check(l.distance_fade_enabled and is_equal_approx(l.distance_fade_begin, FloatingOrganismScript.LIGHT_FADE_BEGIN_M)
				and is_equal_approx(l.distance_fade_length, FloatingOrganismScript.LIGHT_FADE_LENGTH_M), "%s: luce con distance fade" % org.name)
	_check(lights >= 18 + 53, "luci di stazioni (18) e trawler (53 fari/gondole) coperte (%d)" % lights)
	a.free()
	b.free()
	# Materiali condivisi tra organismi; dissolvenza solo su tentacoli e reti.
	var orgs := _scene.get_node("Ecosystem").get_children()
	_check(orgs[0].call("_mat", Color(0.3, 0.3, 0.3), 0.5, 0.2) == orgs[1].call("_mat", Color(0.3, 0.3, 0.3), 0.5, 0.2), "organismi: _mat condiviso")
	_check(orgs[0].call("_opaque_organic", Color(0.5, 0.5, 0.5)) == orgs[1].call("_opaque_organic", Color(0.5, 0.5, 0.5)), "organismi: _opaque_organic condiviso")
	for org: Node3D in orgs:
		var knees: Array = org.get("_tentacle_knees")
		var bends: Array = org.get("_knee_bends")
		_check(bends.size() == knees.size(), "%s: _knee_bends parallelo a _tentacle_knees" % org.name)
		for i in range(knees.size()):
			_check((knees[i] as Node).get_meta("bend") == bends[i], "%s: bend %d coerente col meta" % [org.name, i])
		var faded := 0
		for pivot: Node3D in org.get("_tentacles"):
			for mi: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
				faded += 1
				_check(mi.visibility_range_end == 1500.0 and mi.visibility_range_end_margin == 250.0
					and mi.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF,
					"%s/%s: dissolvenza graduale nella foschia" % [org.name, mi.name])
		_check(faded > 0, "%s: tentacoli/reti con dissolvenza (%d)" % [org.name, faded])
		for nm in ["Dome", "HullBulge_0", "ArmoredHull", "Chamber_0", "BrigHull", "CoreSac", "CrownRing"]:
			var big := org.get_node_or_null(nm) as MeshInstance3D
			if big != null:
				_check(big.visibility_range_end == 0.0, "%s/%s: mai nascosto" % [org.name, nm])
	# Baking dei dettagli anonimi: nodi nominati intatti.
	var floater: Node3D = null
	var trawler: Node3D = null
	for org: Node3D in orgs:
		if floater == null and str(org.get("organism_kind")) == "wild_floater" and str(org.get("variant")) == "standard":
			floater = org
		if trawler == null and str(org.get("organism_kind")) == "trawler" and str(org.get("variant")) == "standard":
			trawler = org
	_check(floater != null and floater.get_node_or_null("BakedDetails_0") != null, "floater: BakedDetails_0 presente")
	_check(trawler != null and trawler.get_node_or_null("BakedDetails_0") != null, "trawler: BakedDetails_0 presente")
	for nm in ["Dome", "BellSkirt", "CoreSac", "CrownMembrane", "MarginLobe_0", "Tentacle_0", "Tentacle_0/Knee"]:
		_check(floater != null and floater.get_node_or_null(nm) != null, "floater: %s intatto" % nm)
	for nm in ["Dome", "HullBulge_0", "SideLobe_0", "Gondola", "Gondola/Porthole_0", "TailFin", "CopperTank_0", "CrownRing", "TrawlNet_0", "TrawlNet_0/Cage"]:
		_check(trawler != null and trawler.get_node_or_null(nm) != null, "trawler: %s intatto" % nm)
	for org: Node3D in [floater, trawler]:
		var anon := 0
		for c in org.get_children():
			if c is MeshInstance3D and (str(c.name).begins_with("@") or str(c.name).begins_with("MeshInstance3D")):
				anon += 1
		_check(anon <= 4, "%s: poche mesh anonime residue (%d)" % [org.name, anon])
