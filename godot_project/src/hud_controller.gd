class_name HudController
extends CanvasLayer
## HUD del coureur des vents: telemetria atmosferica, barre risorse, allarmi contestuali,
## bussola, marker 3D->2D verso gli habitat e schermata di Game Over.

const FlightPhysicsScript := preload("res://src/flight_physics.gd")
const SuitSystemsScript := preload("res://src/suit_systems.gd")

const STATE_DOCKED: int = 0
const STATE_FLYING: int = 1
const STATE_DEAD: int = 2
const MARKER_SIZE: Vector2 = Vector2(260.0, 40.0)

const ZONE_LABELS: Dictionary = {
	"LETHAL_HEAT": "CALORE LETALE",
	"DEEPS": "LE PROFONDITA'",
	"TEMPERATE": "FASCIA TEMPERATA",
	"HIGH_COLONY": "LA COLONIE (ALTA QUOTA)",
	"RAREFACTION": "RAREFAZIONE",
}

const DEATH_TEXT: Dictionary = {
	"OVERHEAT": "SURRISCALDAMENTO\nLa tuta non riesce piu' a dissipare il calore delle profondita'.",
	"HYPOXIA": "IPOSSIA\nOssigeno della tuta esaurito.",
}

var player: Node3D
var camera: Camera3D
var stations: Array = []

var _root: Control
var bars_panel: Panel
var _telemetry_label: Label
var _compass_label: Label
var _alarm_label: Label
var _message_label: Label
var _hint_label: Label
var _bars: Dictionary = {}
var _markers: Array[Label] = []
var _game_over: ColorRect
var _game_over_label: Label
var _message_time: float = 0.0
var _blink_time: float = 0.0
var _last_data: Dictionary = {}


func _ready() -> void:
	layer = 10
	_build()


func setup(player_node: Node3D, camera_node: Camera3D, station_nodes: Array) -> void:
	player = player_node
	camera = camera_node
	stations = station_nodes
	for m in _markers:
		m.queue_free()
	_markers.clear()
	for s in stations:
		var marker := _make_label(14, Color(1.0, 1.0, 1.0))
		marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		marker.add_theme_constant_override("outline_size", 4)
		marker.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
		var c: Variant = s.get("beacon_color")
		if c is Color:
			marker.add_theme_color_override("font_color", c)
		_root.add_child(marker)
		_markers.append(marker)


func on_telemetry(data: Dictionary) -> void:
	_last_data = data
	_update_telemetry(data)
	_update_bars(data)
	_update_alarms(data)


func show_message(text: String, color: Color = Color.WHITE) -> void:
	_message_label.text = text
	_message_label.add_theme_color_override("font_color", color)
	_message_label.modulate.a = 1.0
	_message_time = 3.0


func show_game_over(cause: String, station_name: String) -> void:
	var text: String = DEATH_TEXT.get(cause, "MORTE: %s" % cause)
	var where := station_name if not station_name.is_empty() else "ultimo habitat"
	_game_over_label.text = "SEI MORTO: %s\n\nPremi [R] per rinascere a %s con risorse al 100%%" % [text, where]
	_game_over.visible = true


func hide_game_over() -> void:
	_game_over.visible = false


func _process(delta: float) -> void:
	_blink_time += delta
	if _message_time > 0.0:
		_message_time -= delta
		_message_label.modulate.a = clampf(_message_time / 0.8, 0.0, 1.0)
	_alarm_label.modulate.a = 0.55 + 0.45 * absf(sin(_blink_time * 5.0))
	_update_markers()


# --- Aggiornamenti ------------------------------------------------------------------

func _update_telemetry(data: Dictionary) -> void:
	var atmo: Dictionary = data.get("atmo", {})
	var alt := float(data.get("alt_km", 0.0))
	var zone := str(atmo.get("zone_name", ""))
	var lines := PackedStringArray([
		"QUOTA       %6.2f km" % alt,
		"ZONA        %s" % ZONE_LABELS.get(zone, zone),
		"TEMPERATURA %6.1f C" % float(atmo.get("temp_c", 0.0)),
		"PRESSIONE   %6.2f bar" % float(atmo.get("pressure_bar", 0.0)),
		"DENSITA'    %6.3f kg/m3" % float(atmo.get("density_kg_m3", 0.0)),
		"VENTO (+X)  %6.1f m/s" % float(atmo.get("wind_speed_ms", 0.0)),
		"ACIDO H2SO4 %5.0f %%" % (float(atmo.get("acid_intensity", 0.0)) * 100.0),
		"",
		"VELOCITA'   %6.1f m/s" % float(data.get("ground_speed", 0.0)),
		"V. ARIA     %6.1f m/s" % float(data.get("airspeed", 0.0)),
		"V. VERTIC.  %+6.1f m/s" % float(data.get("vertical_speed", 0.0)),
		"SPINTA      %5.0f %%" % (float(data.get("thrust", 0.0)) * 100.0),
	])
	_telemetry_label.text = "\n".join(lines)

	var heading := float(data.get("heading_deg", 0.0))
	_compass_label.text = "%s  %03d°  %s" % [_compass_strip(heading), int(round(heading)) % 360, _cardinal(heading)]


func _update_bars(data: Dictionary) -> void:
	_set_bar("energy", float(data.get("energy", 0.0)))
	_set_bar("oxygen", float(data.get("oxygen", 0.0)))
	_set_bar("balloon_gas", float(data.get("balloon_gas", 0.0)))
	_set_bar("suit_heat", float(data.get("suit_heat", 0.0)))
	_set_bar("acid_wear", float(data.get("acid_wear", 0.0)))


func _update_alarms(data: Dictionary) -> void:
	var atmo: Dictionary = data.get("atmo", {})
	var alarms := PackedStringArray()
	var state := int(data.get("state", STATE_FLYING))
	if state == STATE_DOCKED:
		alarms.append("ATTRACCATO - %s (rifornimento) [SPAZIO/F per decollare]" % str(data.get("station_name", "")))
	if bool(data.get("stalled", false)):
		alarms.append("STALLO RAREFAZIONE - scendere di quota")
	if bool(data.get("overheat_warning", false)) or str(atmo.get("zone_name", "")) == "LETHAL_HEAT":
		alarms.append("SURRISCALDAMENTO - calore tuta %.0f%%" % float(data.get("suit_heat", 0.0)))
	if float(atmo.get("acid_intensity", 0.0)) > 0.5 and state == STATE_FLYING:
		alarms.append("PIOGGIA ACIDA")
	if bool(data.get("balloon_active", false)):
		alarms.append("PALLONE ATTIVO")
	if float(data.get("oxygen", 100.0)) < 20.0 and state == STATE_FLYING:
		alarms.append("OSSIGENO BASSO")
	if float(data.get("energy", 100.0)) <= 0.0 and state == STATE_FLYING:
		alarms.append("BATTERIA ESAURITA - motore e raffreddamento spenti")
	if state == STATE_FLYING and not str(data.get("pad_zone_name", "")).is_empty():
		alarms.append("ZONA PAD %s - rallenta sotto 18 m/s o premi F" % str(data.get("pad_zone_name", "")))
	_alarm_label.text = "\n".join(alarms)


func _update_markers() -> void:
	if camera == null or player == null:
		return
	var viewport_size := _root.get_viewport_rect().size
	var margin := 10.0
	var half := MARKER_SIZE * 0.5
	for i in range(mini(_markers.size(), stations.size())):
		var station: Node3D = stations[i]
		var marker := _markers[i]
		if not is_instance_valid(station):
			marker.visible = false
			continue
		var world_pos: Vector3 = station.call("get_beacon_position") if station.has_method("get_beacon_position") else station.global_position
		var dist := player.global_position.distance_to(world_pos)
		var st_alt := float(station.get("alt_km"))
		var alt_now := float(_last_data.get("alt_km", st_alt))
		var arrow := "="
		if st_alt - alt_now > 0.3:
			arrow = "^"
		elif st_alt - alt_now < -0.3:
			arrow = "v"
		marker.text = "%s\n%.0f m | %.1f km %s" % [str(station.get("display_name")), dist, st_alt, arrow]
		marker.visible = true
		var behind := camera.is_position_behind(world_pos)
		var screen := camera.unproject_position(world_pos)
		if behind:
			# Habitat alle spalle: marker sul bordo inferiore, dal lato opposto.
			screen = viewport_size - screen
			screen.y = viewport_size.y
		marker.size = MARKER_SIZE
		marker.position = clamp_marker_center(screen, viewport_size, margin) - half


## Centro del marker limitato in modo che l'etichetta (MARKER_SIZE) resti tutta nel viewport.
static func clamp_marker_center(screen: Vector2, viewport_size: Vector2, margin: float = 10.0) -> Vector2:
	var half := MARKER_SIZE * 0.5
	var min_x := half.x + margin
	var max_x := maxf(viewport_size.x - half.x - margin, min_x)
	var min_y := half.y + margin
	var max_y := maxf(viewport_size.y - half.y - margin, min_y)
	return Vector2(clampf(screen.x, min_x, max_x), clampf(screen.y, min_y, max_y))


func _set_bar(key: String, value: float) -> void:
	if not _bars.has(key):
		return
	var bar: ProgressBar = _bars[key]
	bar.value = clampf(value, 0.0, 100.0)


# --- Costruzione UI ---------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var telemetry_panel := _panel(Vector2.ZERO, Vector2(300.0, 320.0))
	telemetry_panel.name = "TelemetryPanel"
	_place(telemetry_panel, Control.PRESET_TOP_LEFT, 16.0, 16.0, 316.0, 336.0)
	_telemetry_label = _make_label(15, Color(1.0, 0.92, 0.75))
	_telemetry_label.position = Vector2(12.0, 8.0)
	telemetry_panel.add_child(_telemetry_label)

	bars_panel = _panel(Vector2.ZERO, Vector2(290.0, 190.0))
	bars_panel.name = "BarsPanel"
	_place(bars_panel, Control.PRESET_TOP_RIGHT, -306.0, 16.0, -16.0, 206.0)
	var bar_defs := [
		["energy", "ENERGIA", Color(0.35, 0.75, 1.0)],
		["oxygen", "OSSIGENO", Color(0.4, 1.0, 0.6)],
		["balloon_gas", "GAS PALLONE", Color(1.0, 0.6, 0.2)],
		["suit_heat", "CALORE TUTA", Color(1.0, 0.25, 0.15)],
		["acid_wear", "USURA ACIDO", Color(0.85, 0.95, 0.3)],
	]
	for i in range(bar_defs.size()):
		var def: Array = bar_defs[i]
		var label := _make_label(13, Color(0.95, 0.95, 0.95))
		label.text = def[1]
		label.position = Vector2(12.0, 10.0 + i * 34.0)
		bars_panel.add_child(label)
		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = 100.0
		bar.show_percentage = true
		bar.position = Vector2(118.0, 10.0 + i * 34.0)
		bar.size = Vector2(160.0, 20.0)
		var fill := StyleBoxFlat.new()
		fill.bg_color = def[2]
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.1, 0.1, 0.1, 0.7)
		bar.add_theme_stylebox_override("fill", fill)
		bar.add_theme_stylebox_override("background", bg)
		bars_panel.add_child(bar)
		_bars[def[0]] = bar

	_compass_label = _make_label(18, Color(1.0, 1.0, 1.0))
	_compass_label.name = "CompassLabel"
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_compass_label)
	_place(_compass_label, Control.PRESET_CENTER_TOP, -260.0, 12.0, 260.0, 42.0)

	_alarm_label = _make_label(20, Color(1.0, 0.35, 0.25))
	_alarm_label.name = "AlarmLabel"
	_alarm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alarm_label.add_theme_constant_override("outline_size", 5)
	_alarm_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_root.add_child(_alarm_label)
	_place(_alarm_label, Control.PRESET_CENTER_TOP, -360.0, 56.0, 360.0, 256.0)

	_message_label = _make_label(20, Color.WHITE)
	_message_label.name = "MessageLabel"
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.add_theme_constant_override("outline_size", 5)
	_message_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_root.add_child(_message_label)
	_place(_message_label, Control.PRESET_CENTER_BOTTOM, -360.0, -120.0, 360.0, -80.0)

	_hint_label = _make_label(13, Color(1.0, 1.0, 1.0, 0.75))
	_hint_label.name = "HintLabel"
	_hint_label.text = "W/S beccheggio  A/D rollio  SHIFT spinta  B pallone  SPAZIO/F attracco/decollo  R rinascita\nScendi sotto 44 km = surriscaldamento | Sopra ~64 km = stallo da rarefazione"
	_root.add_child(_hint_label)
	_place(_hint_label, Control.PRESET_BOTTOM_LEFT, 16.0, -52.0, 900.0, -12.0)

	_game_over = ColorRect.new()
	_game_over.color = Color(0.25, 0.03, 0.0, 0.72)
	_game_over.name = "GameOver"
	_game_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game_over.visible = false
	_root.add_child(_game_over)
	_game_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_game_over_label = _make_label(28, Color(1.0, 0.85, 0.7))
	_game_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_game_over_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_game_over.add_child(_game_over_label)
	_game_over_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Ancora un controllo con un preset e imposta gli offset relativi agli anchor
## (in Godot 4 `position` e' relativo all'origine del parent, non all'anchor).
func _place(control: Control, preset: int, left: float, top: float, right: float, bottom: float) -> void:
	control.set_anchors_preset(preset)
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom


func _panel(pos: Vector2, panel_size: Vector2) -> Panel:
	var panel := Panel.new()
	panel.position = pos
	panel.size = panel_size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.04, 0.02, 0.55)
	style.border_color = Color(1.0, 0.7, 0.35, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)
	return panel


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _compass_strip(heading: float) -> String:
	var marks := ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
	var idx := int(round(heading / 45.0)) % 8
	var left: String = marks[(idx + 7) % 8]
	var right: String = marks[(idx + 1) % 8]
	return "%s ---- [%s] ---- %s" % [left, marks[idx], right]


func _cardinal(heading: float) -> String:
	# Il vento di super-rotazione soffia verso +X (Est).
	if heading >= 45.0 and heading < 135.0:
		return "(sottovento)"
	if heading >= 225.0 and heading < 315.0:
		return "(controvento)"
	return "(vento al traverso)"
