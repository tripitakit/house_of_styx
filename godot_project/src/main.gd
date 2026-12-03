extends Node3D
## Orchestratore di scena: carica l'atmosfera VIRA, istanzia i 4 habitat, posiziona il
## pilota sul pad di Relais D'Aquillon e collega pilota, visuals, HUD e telecamera.

const AtmosphereModelScript := preload("res://src/atmosphere_model.gd")
const HabitatStationScript := preload("res://src/habitat_station.gd")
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
}

@onready var visuals: Node3D = $AtmosphereVisuals
@onready var habitats_root: Node3D = $Habitats
@onready var player: CharacterBody3D = $Player
@onready var chase_camera: Camera3D = $ChaseCamera
@onready var hud: CanvasLayer = $HUD

var atmosphere: AtmosphereModelScript
var stations: Array = []


func _ready() -> void:
	_ensure_input_actions()

	atmosphere = AtmosphereModelScript.new()
	var err := atmosphere.load_from_file(DATA_PATH)
	if err != OK:
		push_warning("venus_atmosphere.json non caricato (errore %d): uso il profilo VIRA di riserva." % err)

	_spawn_habitats()

	player.call("setup", atmosphere)
	player.connect("telemetry_updated", _on_telemetry)
	player.connect("hud_message", Callable(hud, "show_message"))
	player.connect("died", _on_player_died)
	player.connect("respawned", _on_player_respawned)

	visuals.call("setup", atmosphere, player)
	hud.call("setup", player, chase_camera, stations)

	var spawn := _find_spawn_station()
	if spawn != null:
		player.call("dock_at", spawn)
	chase_camera.call("set_target", player)


func _spawn_habitats() -> void:
	for data in atmosphere.habitats:
		var station: Node3D = HabitatStationScript.new()
		station.call("configure", data, atmosphere.altitude_km_to_world_y(float(data["alt_km"])))
		habitats_root.add_child(station)
		station.connect("pilot_entered_pad", Callable(player, "on_pad_entered"))
		station.connect("pilot_exited_pad", Callable(player, "on_pad_exited"))
		stations.append(station)


func _find_spawn_station() -> Node3D:
	for s in stations:
		if bool(s.get("is_spawn")):
			return s
	return stations[0] if not stations.is_empty() else null


func _on_telemetry(data: Dictionary) -> void:
	visuals.call("update_for_altitude", float(data["alt_km"]), data["atmo"], data["position"])
	hud.call("on_telemetry", data)
	chase_camera.call("update_from_telemetry", data)


func _on_player_died(cause: String, station_name: String) -> void:
	hud.call("show_game_over", cause, station_name)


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
