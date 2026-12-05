class_name HudController
extends CanvasLayer
## HUD del coureur des vents: cruscotto grafico unico (CockpitDashboard), allarmi contestuali,
## bussola, radar, marker 3D->2D discreti verso gli habitat e schermata di Game Over.

const FlightPhysicsScript := preload("res://src/flight_physics.gd")
const SuitSystemsScript := preload("res://src/suit_systems.gd")
const RadarMinimapScript := preload("res://src/radar_minimap.gd")
const VisorOverlayScript := preload("res://src/visor_overlay.gd")
const CockpitDashboardScript := preload("res://src/cockpit_dashboard.gd")
const PauseMenuScript := preload("res://src/pause_menu.gd")
const TARGET_COLOR: Color = Color(1.0, 0.84, 0.35)
const TARGET_PREFIX: String = "▶ "
## Wild floaters "di rilievo" navigabili con TAB (oltre ai solitari).
const NAV_FLOATER_MIN_RADIUS_M: float = 15.0

const STATE_DOCKED: int = 0
const STATE_FLYING: int = 1
const STATE_DEAD: int = 2
const MARKER_SIZE: Vector2 = Vector2(180.0, 30.0)
const MARKER_FONT_SIZE: int = 11
const MARKER_SELECTED_FONT_SIZE: int = 12
const MARKER_OUTLINE_SIZE: int = 2
const MARKER_OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.55)
const MARKER_LINE_SPACING: int = -4

const ZONE_LABELS: Dictionary = {
	"LETHAL_HEAT": "LETHAL HEAT",
	"DEEPS": "THE DEEPS",
	"TEMPERATE": "TEMPERATE BAND",
	"HIGH_COLONY": "LA COLONIE (HIGH ALTITUDE)",
	"RAREFACTION": "RAREFACTION",
}

const DEATH_TEXT: Dictionary = {
	"OVERHEAT": "OVERHEATING\nThe suit can no longer shed the heat of the deeps.",
	"HYPOXIA": "HYPOXIA\nSuit oxygen depleted.",
	"IMPACT": "STRUCTURAL IMPACT\nViolent collision: pressure suit failure.",
}

var player: Node3D
var camera: Camera3D
var stations: Array = []

var _root: Control
var cockpit_dashboard: CockpitDashboardScript
var radar_minimap: RadarMinimapScript
var weather_cells: Array = []
## Organismi dell'ecosistema: solo sul radar (nessun marker testuale 3D).
var organisms: Array = []
## Bersagli navigabili con TAB: habitat, un leader per mandria di trawlers, floaters di rilievo.
var nav_targets: Array = []
var selected_target_index: int = -1
var visor_overlay: VisorOverlayScript
var pause_menu: PauseMenuScript
var _target_label: Label
var _target_marker: Label
var _marker_colors: Array = []
var _compass_label: Label
var _alarm_label: Label
var _message_label: Label
var _hint_label: Label
var _markers: Array[Label] = []
var _game_over: ColorRect
var _game_over_label: Label
var _message_time: float = 0.0
var _blink_time: float = 0.0
var _last_data: Dictionary = {}


func _ready() -> void:
	layer = 10
	# Attivo anche in pausa: ESC deve poter riaprire il gioco.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func setup(player_node: Node3D, camera_node: Camera3D, station_nodes: Array, cells: Array = [], organism_nodes: Array = []) -> void:
	weather_cells = cells
	organisms = organism_nodes
	player = player_node
	camera = camera_node
	stations = station_nodes
	# La camera notifica il cambio di vista: il visore del casco segue la prima persona.
	if camera != null and camera.has_signal("mode_changed"):
		if not camera.is_connected("mode_changed", _on_camera_mode_changed):
			camera.connect("mode_changed", _on_camera_mode_changed)
		var m: Variant = camera.get("camera_mode")
		_on_camera_mode_changed(int(m) if m != null else 0)
	for m in _markers:
		m.queue_free()
	_markers.clear()
	_marker_colors.clear()
	for s in stations:
		var marker := _make_marker_label(Color(1.0, 1.0, 1.0))
		var c: Variant = s.get("beacon_color")
		if c is Color:
			marker.add_theme_color_override("font_color", c)
		_marker_colors.append(c if c is Color else Color.WHITE)
		_root.add_child(marker)
		_markers.append(marker)
	# Il menu pausa resta sopra i marker appena creati.
	if pause_menu != null:
		_root.move_child(pause_menu, _root.get_child_count() - 1)
	_build_nav_targets()


func _on_camera_mode_changed(mode: int) -> void:
	if visor_overlay != null:
		visor_overlay.set_first_person_mode(mode == 1)


func setup_audio(audio_node: Node) -> void:
	if pause_menu != null:
		pause_menu.setup_audio(audio_node)


## Habitat, poi un leader per mandria di trawlers, poi wild floaters solitari o colossali.
func _build_nav_targets() -> void:
	nav_targets.clear()
	selected_target_index = -1
	for s in stations:
		if s != null and is_instance_valid(s):
			nav_targets.append(s)
	var herds := {}
	for o in organisms:
		if o == null or not is_instance_valid(o) or str(o.get("organism_kind")) != "trawler":
			continue
		var gid := str(o.get("group_id"))
		if not herds.has(gid):
			herds[gid] = true
			nav_targets.append(o)
	for o in organisms:
		if o == null or not is_instance_valid(o) or str(o.get("organism_kind")) != "wild_floater":
			continue
		if str(o.get("group_id")).is_empty() or float(o.get("radius_m")) >= NAV_FLOATER_MIN_RADIUS_M:
			nav_targets.append(o)


func get_selected_target() -> Node3D:
	if selected_target_index < 0 or selected_target_index >= nav_targets.size():
		return null
	var t: Variant = nav_targets[selected_target_index]
	if t == null or not is_instance_valid(t):
		return null
	return t as Node3D


## TAB: -1 -> 0 -> ... -> ultimo -> -1 (nessun bersaglio), saltando i nodi non validi.
func cycle_target() -> Node3D:
	var n := nav_targets.size()
	if n == 0:
		selected_target_index = -1
	else:
		for _i in range(n + 1):
			selected_target_index += 1
			if selected_target_index >= n:
				selected_target_index = -1
				break
			var t: Variant = nav_targets[selected_target_index]
			if t != null and is_instance_valid(t):
				break
	_update_target_label(_last_data)
	_update_radar(_last_data)
	_update_markers()
	return get_selected_target()


func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action("pause") and event.is_action_pressed("pause"):
		if pause_menu != null:
			pause_menu.toggle_paused()
		get_viewport().set_input_as_handled()
	elif InputMap.has_action("cycle_target") and event.is_action_pressed("cycle_target") and not get_tree().paused:
		cycle_target()
		get_viewport().set_input_as_handled()


func on_telemetry(data: Dictionary) -> void:
	_last_data = data
	var dt := get_physics_process_delta_time()
	_update_compass(data)
	if cockpit_dashboard != null:
		cockpit_dashboard.update_from_telemetry(data)
	_update_alarms(data)
	_update_radar(data)
	_update_target_label(data)
	if visor_overlay != null:
		visor_overlay.update_from_telemetry(data, dt)
	if pause_menu != null:
		pause_menu.record_telemetry(data, dt)


## Riga sotto la bussola: TARGET: nome | distanza | dislivello | direzione a ore.
func _update_target_label(data: Dictionary) -> void:
	if _target_label == null:
		return
	var target := get_selected_target()
	if target == null:
		_target_label.text = ""
		return
	var pos: Variant = data.get("position", player.global_position if player != null else Vector3.ZERO)
	var p: Vector3 = pos if pos is Vector3 else Vector3.ZERO
	var tp := target.global_position if target.is_inside_tree() else target.position
	var alt_now := float(data.get("alt_km", 0.0))
	var t_alt := float(target.get("alt_km")) if target.get("alt_km") != null else alt_now
	var delta_km := t_alt - alt_now
	var arrow := RadarMinimapScript.altitude_glyph(delta_km)
	var heading := float(data.get("heading_deg", 0.0))
	_target_label.text = "TARGET: %s | %.0f m | %+.1f km %s | %d o'clock" % [
		_target_name(target), p.distance_to(tp), delta_km, arrow, clock_direction(heading, p, tp)]


## Direzione del bersaglio "a ore" rispetto al muso (12 = davanti, 3 = destra, 6 = dietro).
static func clock_direction(heading_deg: float, from: Vector3, to: Vector3) -> int:
	var d := Vector2(to.x - from.x, to.z - from.z)
	if d.length_squared() < 0.0001 or is_nan(heading_deg):
		return 12
	var bearing := rad_to_deg(atan2(d.x, -d.y))
	var rel := fposmod(bearing - heading_deg, 360.0)
	var hour := int(round(rel / 30.0)) % 12
	return 12 if hour == 0 else hour


func _target_name(node: Node3D) -> String:
	var n: Variant = node.get("display_name")
	return str(n) if n != null else str(node.name)


func show_message(text: String, color: Color = Color.WHITE) -> void:
	_message_label.text = text
	_message_label.add_theme_color_override("font_color", color)
	_message_label.modulate.a = 1.0
	_message_time = 3.0


func show_game_over(cause: String, station_name: String) -> void:
	var text: String = DEATH_TEXT.get(cause, "DEATH: %s" % cause)
	var where := station_name if not station_name.is_empty() else "last habitat"
	_game_over_label.text = "YOU DIED: %s\n\nPress [R] to respawn at %s with full resources" % [text, where]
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

func _update_compass(data: Dictionary) -> void:
	var heading := float(data.get("heading_deg", 0.0))
	_compass_label.text = "%s  %03d°  %s" % [_compass_strip(heading), int(round(heading)) % 360, _cardinal(heading)]


func _update_alarms(data: Dictionary) -> void:
	var atmo: Dictionary = data.get("atmo", {})
	var alarms := PackedStringArray()
	var state := int(data.get("state", STATE_FLYING))
	if state == STATE_DOCKED:
		var station_name := str(data.get("station_name", ""))
		match str(data.get("docked_kind", "")):
			"wild_floater":
				alarms.append("PERCHED ON %s (O2 + gas | no energy) [SPACE/F to jump]" % station_name)
			"trawler":
				alarms.append("DOCKED ON TRAWLER %s (resupply) [SPACE/F to jump]" % station_name)
			_:
				alarms.append("DOCKED - %s (resupply) [SPACE/F to take off]" % station_name)
		# Le ali si riparano solo sugli habitat.
		var docked_kind := str(data.get("docked_kind", ""))
		if docked_kind in ["wild_floater", "trawler"] and float(data.get("wing_integrity", 100.0)) < 99.5:
			alarms.append("WINGS %.0f%% - repair only at a habitat" % float(data.get("wing_integrity", 100.0)))
	if bool(data.get("wings_broken", false)) and state != STATE_DOCKED:
		alarms.append("WINGS BROKEN - deploy balloon [B] & dock at habitat")
	elif state == STATE_FLYING and float(data.get("wing_integrity", 100.0)) < 60.0:
		alarms.append("WING DAMAGE (%.0f%%) - repair at habitat" % float(data.get("wing_integrity", 100.0)))
	if bool(data.get("stalled", false)):
		alarms.append("RAREFACTION STALL - descend")
	elif state == STATE_FLYING and bool(data.get("is_stalled_aoa", false)):
		alarms.append("AERODYNAMIC STALL - lower the nose")
	if bool(data.get("overheat_warning", false)) or str(atmo.get("zone_name", "")) == "LETHAL_HEAT":
		alarms.append("OVERHEATING - suit heat %.0f%%" % float(data.get("suit_heat", 0.0)))
	if float(atmo.get("acid_intensity", 0.0)) > 0.5 and state == STATE_FLYING:
		alarms.append("ACID RAIN")
	if bool(data.get("balloon_active", false)):
		alarms.append("BALLOON ACTIVE")
	if state == STATE_FLYING:
		if bool(data.get("in_storm", false)) or float(data.get("storm_intensity", 0.0)) >= 0.5:
			alarms.append("ELECTRIC STORM")
		if bool(data.get("in_vortex", false)):
			alarms.append("VORTEX - rotating wind %.0f m/s" % float(data.get("swirl_ms", 0.0)))
		var updraft := float(data.get("updraft_ms", 0.0))
		if updraft > 3.0:
			alarms.append("UPDRAFT +%.0f m/s" % updraft)
		elif updraft < -3.0:
			alarms.append("DOWNDRAFT %.0f m/s" % updraft)
	if float(data.get("oxygen", 100.0)) < 20.0 and state == STATE_FLYING:
		alarms.append("LOW OXYGEN")
	if float(data.get("energy", 100.0)) <= 0.0 and state == STATE_FLYING:
		alarms.append("BATTERY DEPLETED - engine and cooling off")
	if state == STATE_FLYING and not str(data.get("pad_zone_name", "")).is_empty():
		var zone_name := str(data.get("pad_zone_name", ""))
		match str(data.get("pad_zone_kind", "")):
			"wild_floater":
				alarms.append("CROWN OF %s - slow below 18 m/s or press F to perch (O2 + gas, no energy)" % zone_name)
			"trawler":
				alarms.append("TRAWLER RING %s - slow below 18 m/s or press F" % zone_name)
			_:
				alarms.append("PAD ZONE %s - slow below 18 m/s or press F" % zone_name)
	_alarm_label.text = "\n".join(alarms)


func _update_markers() -> void:
	if camera == null or player == null:
		return
	var target := get_selected_target()
	for i in range(mini(_markers.size(), stations.size())):
		var station: Node3D = stations[i]
		var marker := _markers[i]
		if not is_instance_valid(station):
			marker.visible = false
			continue
		var selected := station == target
		var base_color: Color = _marker_colors[i] if i < _marker_colors.size() else Color.WHITE
		marker.add_theme_color_override("font_color", TARGET_COLOR if selected else base_color)
		_place_world_marker(marker, station, TARGET_PREFIX if selected else "", selected)
	# Marker dedicato solo se il bersaglio e' un organismo (trawler o wild floater).
	if _target_marker != null:
		var is_organism := target != null and not stations.has(target)
		_target_marker.visible = is_organism
		if is_organism:
			_place_world_marker(_target_marker, target, TARGET_PREFIX, true)


## Testo, opacita' e posizione di un marker 3D->2D: dentro il viewport, lontano da radar e cruscotto.
func _place_world_marker(marker: Label, node: Node3D, prefix: String, selected: bool = false) -> void:
	var viewport_size := _root.get_viewport_rect().size
	var margin := 10.0
	var half := MARKER_SIZE * 0.5
	var world_pos: Vector3 = node.call("get_beacon_position") if node.has_method("get_beacon_position") else node.global_position
	var dist := player.global_position.distance_to(world_pos)
	var st_alt := float(node.get("alt_km")) if node.get("alt_km") != null else 0.0
	var alt_now := float(_last_data.get("alt_km", st_alt))
	var arrow := "="
	if st_alt - alt_now > 0.3:
		arrow = "^"
	elif st_alt - alt_now < -0.3:
		arrow = "v"
	var behind := camera.is_position_behind(world_pos)
	if behind and not selected:
		marker.text = "‹ %s %.0fm" % [_target_name(node), dist]
	else:
		marker.text = "%s%s\n%.0fm · %.1f km %s" % [prefix, _target_name(node), dist, st_alt, arrow]
	marker.add_theme_font_size_override("font_size", MARKER_SELECTED_FONT_SIZE if selected else MARKER_FONT_SIZE)
	marker.modulate.a = compute_marker_alpha(dist, behind, selected)
	marker.clip_text = true
	marker.visible = true
	var screen := camera.unproject_position(world_pos)
	if behind:
		# Bersaglio alle spalle: marker sul bordo inferiore, dal lato opposto.
		screen = viewport_size - screen
		screen.y = viewport_size.y
	marker.size = MARKER_SIZE
	marker.position = clamp_marker_center(screen, viewport_size, margin) - half
	# Il marker non deve coprire il radar: se si sovrappongono, sale sopra il radar.
	if radar_minimap != null:
		var radar_rect := radar_minimap.get_global_rect()
		if Rect2(marker.position, MARKER_SIZE).intersects(radar_rect):
			marker.position.y = maxf(radar_rect.position.y - MARKER_SIZE.y - 4.0, margin)
	# ...ne' il cruscotto: se lo tocca, si sposta alla sua sinistra.
	if cockpit_dashboard != null:
		var dash_rect := cockpit_dashboard.get_global_rect()
		if Rect2(marker.position, MARKER_SIZE).intersects(dash_rect):
			marker.position.x = maxf(dash_rect.position.x - MARKER_SIZE.x - 4.0, margin)


## Opacita' dei marker: bersaglio selezionato ben visibile, gli altri discreti
## (piu' tenui se lontani, quasi trasparenti se alle spalle).
static func compute_marker_alpha(distance_m: float, behind: bool, is_selected: bool) -> float:
	if is_selected:
		return 0.65 if behind else 0.92
	if behind:
		return 0.22
	if is_nan(distance_m) or is_inf(distance_m):
		return 0.34
	return lerpf(0.55, 0.34, clampf((distance_m - 150.0) / 600.0, 0.0, 1.0))


## Centro del marker limitato in modo che l'etichetta (MARKER_SIZE) resti tutta nel viewport.
static func clamp_marker_center(screen: Vector2, viewport_size: Vector2, margin: float = 10.0) -> Vector2:
	var half := MARKER_SIZE * 0.5
	var min_x := half.x + margin
	var max_x := maxf(viewport_size.x - half.x - margin, min_x)
	var min_y := half.y + margin
	var max_y := maxf(viewport_size.y - half.y - margin, min_y)
	return Vector2(clampf(screen.x, min_x, max_x), clampf(screen.y, min_y, max_y))


func _update_radar(data: Dictionary) -> void:
	if radar_minimap == null:
		return
	var atmo: Dictionary = data.get("atmo", {})
	var pos: Variant = data.get("position", Vector3.ZERO)
	radar_minimap.update_radar(pos if pos is Vector3 else Vector3.ZERO, float(data.get("heading_deg", 0.0)),
		stations, weather_cells, float(atmo.get("wind_speed_ms", 0.0)), organisms, get_selected_target())


# --- Costruzione UI ---------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Effetti del visore: primo figlio, dietro a pannelli e testi.
	visor_overlay = VisorOverlayScript.new()
	visor_overlay.name = "VisorOverlay"
	visor_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(visor_overlay)
	visor_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Cruscotto grafico unico in alto a destra (sopra il radar): lato sinistro libero.
	cockpit_dashboard = CockpitDashboardScript.new()
	cockpit_dashboard.name = "CockpitDashboard"
	_root.add_child(cockpit_dashboard)
	_place(cockpit_dashboard, Control.PRESET_TOP_RIGHT, -336.0, 16.0, -16.0, 500.0)

	_compass_label = _make_label(18, Color(1.0, 1.0, 1.0))
	_compass_label.name = "CompassLabel"
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_compass_label)
	_place(_compass_label, Control.PRESET_CENTER_TOP, -260.0, 12.0, 260.0, 42.0)

	_target_label = _make_label(15, TARGET_COLOR)
	_target_label.name = "TargetLabel"
	_target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_label.add_theme_constant_override("outline_size", 4)
	_target_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	_target_label.clip_text = true
	_root.add_child(_target_label)
	_place(_target_label, Control.PRESET_CENTER_TOP, -260.0, 44.0, 260.0, 66.0)

	_alarm_label = _make_label(20, Color(1.0, 0.35, 0.25))
	_alarm_label.name = "AlarmLabel"
	_alarm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alarm_label.add_theme_constant_override("outline_size", 5)
	_alarm_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_root.add_child(_alarm_label)
	_place(_alarm_label, Control.PRESET_CENTER_TOP, -300.0, 72.0, 300.0, 240.0)

	_message_label = _make_label(20, Color.WHITE)
	_message_label.name = "MessageLabel"
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.add_theme_constant_override("outline_size", 5)
	_message_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_root.add_child(_message_label)
	_place(_message_label, Control.PRESET_CENTER_BOTTOM, -300.0, -120.0, 300.0, -80.0)

	_hint_label = _make_label(13, Color(1.0, 1.0, 1.0, 0.75))
	_hint_label.name = "HintLabel"
	_hint_label.text = "W/S pitch  A/D roll  1-0/\\ thrust (SHIFT 100%)  B balloon  SPACE/F dock/take off  V view  R respawn  TAB target  ESC pause\nBelow 44 km = overheating | Above ~64 km = rarefaction stall"
	_root.add_child(_hint_label)
	_place(_hint_label, Control.PRESET_BOTTOM_LEFT, 16.0, -52.0, 900.0, -12.0)

	radar_minimap = RadarMinimapScript.new()
	radar_minimap.name = "RadarMinimap"
	_root.add_child(radar_minimap)
	_place(radar_minimap, Control.PRESET_BOTTOM_RIGHT, -196.0, -196.0, -16.0, -16.0)

	_target_marker = _make_marker_label(TARGET_COLOR)
	_target_marker.name = "TargetMarker"
	_target_marker.visible = false
	_root.add_child(_target_marker)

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

	# Menu pausa: ultimo figlio, sopra tutto il resto.
	pause_menu = PauseMenuScript.new()
	_root.add_child(pause_menu)
	pause_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Ancora un controllo con un preset e imposta gli offset relativi agli anchor
## (in Godot 4 `position` e' relativo all'origine del parent, non all'anchor).
func _place(control: Control, preset: int, left: float, top: float, right: float, bottom: float) -> void:
	control.set_anchors_preset(preset)
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom


## Etichetta compatta per i marker 3D->2D (font piccolo, outline leggero).
func _make_marker_label(color: Color) -> Label:
	var marker := _make_label(MARKER_FONT_SIZE, color)
	marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	marker.add_theme_constant_override("outline_size", MARKER_OUTLINE_SIZE)
	marker.add_theme_color_override("font_outline_color", MARKER_OUTLINE_COLOR)
	# Interlinea stretta: due righe a 11-12 pt stanno nei 30 px di MARKER_SIZE.
	marker.add_theme_constant_override("line_spacing", MARKER_LINE_SPACING)
	return marker


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _compass_strip(heading: float) -> String:
	var marks := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var idx := int(round(heading / 45.0)) % 8
	var left: String = marks[(idx + 7) % 8]
	var right: String = marks[(idx + 1) % 8]
	return "%s ---- [%s] ---- %s" % [left, marks[idx], right]


func _cardinal(heading: float) -> String:
	# Il vento di super-rotazione soffia verso +X (Est).
	if heading >= 45.0 and heading < 135.0:
		return "(downwind)"
	if heading >= 225.0 and heading < 315.0:
		return "(upwind)"
	return "(crosswind)"
