extends Node3D
## Orchestratore di scena: carica l'atmosfera VIRA, istanzia i 4 habitat e l'ecosistema
## (wild floaters e trawlers), posiziona il pilota sul pad di Relais D'Aquillon e collega
## pilota, visuals, HUD e telecamera.

const AtmosphereModelScript := preload("res://src/atmosphere_model.gd")
const HabitatStationScript := preload("res://src/habitat_station.gd")
const WeatherSystemScript := preload("res://src/weather_system.gd")
const EcosystemModelScript := preload("res://src/ecosystem_model.gd")
const FloatingOrganismScript := preload("res://src/floating_organism.gd")
## Velocita' del suono per ritardare il tuono rispetto al lampo (con un tetto giocabile).
const SPEED_OF_SOUND_MS: float = 343.0
const MAX_THUNDER_DELAY_S: float = 2.6
## Entro questa distanza il tuono e' sincrono col lampo.
const THUNDER_SYNC_DIST_M: float = 40.0
const DATA_PATH: String = "res://data/venus_atmosphere.json"

## Mappa input di riserva (se project.godot non la definisse).
const DEFAULT_INPUTS: Dictionary = {
	"pitch_up": [KEY_S, KEY_DOWN],
	"pitch_down": [KEY_W, KEY_UP],
	"roll_left": [KEY_A, KEY_LEFT],
	"roll_right": [KEY_D, KEY_RIGHT],
	"thrust": [KEY_SHIFT, KEY_J],
	"toggle_balloon": [KEY_B],
	"dock_or_launch": [KEY_SPACE, KEY_F],
	"restart": [KEY_R],
	"cycle_target": [KEY_TAB],
	"pause": [KEY_ESCAPE],
	"toggle_camera": [KEY_V],
}

@onready var visuals: Node3D = $AtmosphereVisuals
@onready var habitats_root: Node3D = $Habitats
@onready var player: CharacterBody3D = $Player
@onready var chase_camera: Camera3D = $ChaseCamera
@onready var hud: CanvasLayer = $HUD
@onready var audio: Node = $ProceduralAudio

var atmosphere: AtmosphereModelScript
var stations: Array = []
var weather: WeatherSystemScript
var ecosystem: EcosystemModelScript
var organisms: Array = []
var ecosystem_root: Node3D
var _spawn_done: bool = false


func _ready() -> void:
	_ensure_input_actions()

	atmosphere = AtmosphereModelScript.new()
	var err := atmosphere.load_from_file(DATA_PATH)
	if err != OK:
		push_warning("venus_atmosphere.json not loaded (error %d): using fallback VIRA profile." % err)

	weather = WeatherSystemScript.new()
	var werr := weather.load_from_file(DATA_PATH)
	if werr != OK:
		push_warning("weather_cells not loaded (error %d): using fallback cells." % werr)

	ecosystem = EcosystemModelScript.new()
	var eerr := ecosystem.load_from_file(DATA_PATH)
	if eerr != OK:
		push_warning("ecosystem not loaded (error %d): using fallback ecosystem." % eerr)

	_spawn_habitats()
	_spawn_ecosystem()

	player.call("setup", atmosphere, weather)
	player.connect("lightning_struck", _on_lightning_struck)
	player.connect("telemetry_updated", _on_telemetry)
	player.connect("hud_message", Callable(hud, "show_message"))
	player.connect("died", _on_player_died)
	player.connect("respawned", _on_player_respawned)
	player.connect("collided", _on_player_collided)

	# LOD di prossimita': fisica e animazioni CPU di habitat e organismi dipendono dal pilota.
	for station in stations:
		station.set("lod_target", player)
	for org in organisms:
		org.set("lod_target", player)

	visuals.call("setup", atmosphere, player)
	visuals.call("setup_weather", weather.cells)
	hud.call("setup", player, chase_camera, stations, weather.cells, organisms)
	hud.call("setup_audio", audio)
	player.connect("docked", _on_player_docked)

	var spawn := _find_spawn_station()
	if spawn != null:
		player.call("dock_at", spawn, true)
	_spawn_done = true
	chase_camera.call("set_target", player)


func _spawn_habitats() -> void:
	for data in atmosphere.habitats:
		var station: Node3D = HabitatStationScript.new()
		station.call("configure", data, atmosphere.altitude_km_to_world_y(float(data["alt_km"])))
		habitats_root.add_child(station)
		station.connect("pilot_entered_pad", Callable(player, "on_pad_entered"))
		station.connect("pilot_exited_pad", Callable(player, "on_pad_exited"))
		stations.append(station)


## Wild floaters (singoli e branchi) e mandrie di trawlers nel nodo Main/Ecosystem.
func _spawn_ecosystem() -> void:
	ecosystem_root = Node3D.new()
	ecosystem_root.name = "Ecosystem"
	add_child(ecosystem_root)
	for spec in ecosystem.organisms:
		var org: Node3D = FloatingOrganismScript.new()
		org.call("configure", spec, weather)
		ecosystem_root.add_child(org)
		org.connect("pilot_entered_pad", Callable(player, "on_pad_entered"))
		org.connect("pilot_exited_pad", Callable(player, "on_pad_exited"))
		organisms.append(org)


func _find_spawn_station() -> Node3D:
	for s in stations:
		if bool(s.get("is_spawn")):
			return s
	return stations[0] if not stations.is_empty() else null


func _on_telemetry(data: Dictionary) -> void:
	visuals.call("update_for_altitude", float(data["alt_km"]), data["atmo"], data["position"])
	hud.call("on_telemetry", data)
	chase_camera.call("update_from_telemetry", data)
	audio.call("update_from_telemetry", data)


## Lampo subito, tuono ritardato in base alla distanza (velocita' del suono).
func _on_lightning_struck(intensity: float, distance_m: float) -> void:
	var strike: Dictionary = player.get("last_lightning")
	visuals.call("trigger_lightning", strike.get("strike_pos", player.global_position + Vector3(0, 80, 0)),
		strike.get("strike_end", player.global_position), intensity)
	var delay := thunder_delay_for_distance(distance_m)
	if delay <= 0.01:
		audio.call("trigger_thunder", intensity, distance_m)
	else:
		get_tree().create_timer(delay).timeout.connect(
			func() -> void: audio.call("trigger_thunder", intensity, distance_m))


## Ritardo acustico del tuono: 0 s entro 40 m, < 0.55 s per i vicini (< 220 m), fino a 2.6 s.
static func thunder_delay_for_distance(distance_m: float) -> float:
	if is_nan(distance_m):
		return 0.0
	return clampf(maxf(distance_m - THUNDER_SYNC_DIST_M, 0.0) / SPEED_OF_SOUND_MS, 0.0, MAX_THUNDER_DELAY_S)


## Statistiche di sessione: atterraggi per tipo di stazione (spawn escluso).
func _on_player_docked(station: Node3D) -> void:
	if not _spawn_done:
		return
	var menu: Variant = hud.get("pause_menu")
	if menu != null:
		menu.call("record_landing", str(player.call("station_kind", station)))


func _on_player_died(cause: String, station_name: String) -> void:
	hud.call("show_game_over", cause, station_name)


## Urto strutturale: colpo sordo nel casco, scossa della camera e lampo sul visore.
func _on_player_collided(_impact_speed: float, severity: float, _obstacle_name: String) -> void:
	if audio != null:
		audio.call("trigger_impact", severity)
	if chase_camera != null and chase_camera.has_method("add_impact_shake"):
		chase_camera.call("add_impact_shake", severity)
	var visor: Variant = hud.get("visor_overlay") if hud != null else null
	if visor is Object and is_instance_valid(visor) and (visor as Object).has_method("trigger_impact_flash"):
		(visor as Object).call("trigger_impact_flash", severity)


func _on_player_respawned(_station: Node3D) -> void:
	hud.call("hide_game_over")
	chase_camera.call("snap_to_target")


func _ensure_input_actions() -> void:
	for action in DEFAULT_INPUTS.keys():
		if InputMap.has_action(action) and not InputMap.action_get_events(action).is_empty():
			continue
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for keycode in DEFAULT_INPUTS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = keycode
			InputMap.action_add_event(action, ev)
