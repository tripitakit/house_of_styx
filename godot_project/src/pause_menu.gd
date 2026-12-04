class_name PauseMenu
extends Control
## Menu pausa (Esc): ferma il gioco con get_tree().paused, mostra i comandi, regola volume e
## muto di ProceduralAudio e riporta le statistiche della sessione (quote, distanza, tempo
## di volo, atterraggi per tipo). Resta attivo in pausa (PROCESS_MODE_ALWAYS).

signal resume_requested

const STATE_FLYING: int = 1
## Salto di posizione oltre il quale il campione non conta come distanza volata (respawn).
const MAX_STEP_JUMP_M: float = 150.0
const CONTROLS_TEXT: String = "W/S beccheggio   A/D rollio   SHIFT spinta   B pallone\nSPAZIO/F attracco/decollo   TAB bersaglio   R rinascita   ESC pausa"

var is_paused_menu: bool = false
var audio_ref: Node = null
var volume_slider: HSlider
var mute_button: Button
var resume_button: Button
var stats_label: Label
var stats: Dictionary = {}

var _last_pos: Vector3 = Vector3.ZERO
var _has_last_pos: bool = false


func _init() -> void:
	name = "PauseMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	reset_stats()
	_build()


func setup_audio(audio_node: Node) -> void:
	audio_ref = audio_node
	if audio_ref != null:
		var vol: Variant = audio_ref.get("master_volume")
		if vol is float:
			volume_slider.set_value_no_signal(clampf(vol, 0.0, 1.0))
	_refresh_mute_label()


func set_paused(paused: bool) -> void:
	is_paused_menu = paused
	visible = paused
	mouse_filter = Control.MOUSE_FILTER_STOP if paused else Control.MOUSE_FILTER_IGNORE
	stats_label.text = format_stats()
	if is_inside_tree():
		get_tree().paused = paused
		if not paused:
			var focused := get_viewport().gui_get_focus_owner()
			if focused != null and is_ancestor_of(focused):
				focused.release_focus()


func toggle_paused() -> bool:
	set_paused(not is_paused_menu)
	return is_paused_menu


func record_telemetry(data: Dictionary, delta: float) -> void:
	var dt := _num(delta, 0.0)
	var alt: Variant = data.get("alt_km", null)
	if alt is float or alt is int:
		var a := float(alt)
		if not (is_nan(a) or is_inf(a)):
			stats["min_alt_km"] = minf(float(stats["min_alt_km"]), a)
			stats["max_alt_km"] = maxf(float(stats["max_alt_km"]), a)
	var flying := int(_num(data.get("state", 0), 0.0)) == STATE_FLYING
	var pos: Variant = data.get("position", null)
	if not flying or not (pos is Vector3) or not (pos as Vector3).is_finite():
		_has_last_pos = false
		return
	if dt > 0.0:
		stats["flight_time_s"] = float(stats["flight_time_s"]) + dt
	var p: Vector3 = pos
	if _has_last_pos:
		var step := p.distance_to(_last_pos)
		if step < MAX_STEP_JUMP_M:
			stats["distance_flown_m"] = float(stats["distance_flown_m"]) + step
	_last_pos = p
	_has_last_pos = true


## kind: "habitat", "trawler" oppure "wild_floater".
func record_landing(kind: String) -> void:
	stats["landings_total"] = int(stats["landings_total"]) + 1
	match kind:
		"trawler":
			stats["landings_trawler"] = int(stats["landings_trawler"]) + 1
		"wild_floater":
			stats["landings_floater"] = int(stats["landings_floater"]) + 1
		_:
			stats["landings_habitat"] = int(stats["landings_habitat"]) + 1


func reset_stats() -> void:
	stats = {
		"min_alt_km": INF,
		"max_alt_km": -INF,
		"distance_flown_m": 0.0,
		"flight_time_s": 0.0,
		"landings_total": 0,
		"landings_habitat": 0,
		"landings_trawler": 0,
		"landings_floater": 0,
	}
	_has_last_pos = false


func format_stats() -> String:
	var lo := float(stats["min_alt_km"])
	var hi := float(stats["max_alt_km"])
	var alt_text := "--" if is_inf(lo) or is_inf(hi) else "%.2f - %.2f km" % [lo, hi]
	var t := int(float(stats["flight_time_s"]))
	return "\n".join(PackedStringArray([
		"STATISTICHE DI SESSIONE",
		"Quota min - max:   %s" % alt_text,
		"Distanza volata:   %.2f km" % (float(stats["distance_flown_m"]) / 1000.0),
		"Tempo di volo:     %02d:%02d" % [t / 60, t % 60],
		"Atterraggi:        %d  (habitat %d | trawler %d | floater %d)" % [
			int(stats["landings_total"]), int(stats["landings_habitat"]),
			int(stats["landings_trawler"]), int(stats["landings_floater"])],
	]))


func _on_volume_changed(value: float) -> void:
	if audio_ref != null and audio_ref.has_method("set_master_volume"):
		audio_ref.call("set_master_volume", value)


func _on_mute_pressed() -> void:
	if audio_ref != null and audio_ref.has_method("set_muted"):
		audio_ref.call("set_muted", bool(audio_ref.get("enabled")))
	_refresh_mute_label()


func _on_resume_pressed() -> void:
	set_paused(false)
	resume_requested.emit()


func _refresh_mute_label() -> void:
	var on := audio_ref == null or bool(audio_ref.get("enabled"))
	mute_button.text = "Audio: ATTIVO" if on else "Audio: MUTO"


func _build() -> void:
	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.color = Color(0.04, 0.02, 0.0, 0.62)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.name = "PausePanel"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.06, 0.03, 0.92)
	style.border_color = Color(0.85, 0.66, 0.3)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(560.0, 0.0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(_label("PAUSA", 26, Color(1.0, 0.85, 0.5)))
	box.add_child(_label(CONTROLS_TEXT, 14, Color(0.95, 0.92, 0.85)))

	var vol_row := HBoxContainer.new()
	vol_row.add_child(_label("Volume", 15, Color(0.95, 0.92, 0.85)))
	volume_slider = HSlider.new()
	volume_slider.name = "VolumeSlider"
	volume_slider.min_value = 0.0
	volume_slider.max_value = 1.0
	volume_slider.step = 0.05
	volume_slider.value = 0.35
	volume_slider.custom_minimum_size = Vector2(260.0, 20.0)
	volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume_slider.value_changed.connect(_on_volume_changed)
	vol_row.add_child(volume_slider)
	box.add_child(vol_row)

	mute_button = Button.new()
	mute_button.name = "MuteButton"
	mute_button.text = "Audio: ATTIVO"
	mute_button.pressed.connect(_on_mute_pressed)
	box.add_child(mute_button)

	stats_label = _label("", 14, Color(0.85, 1.0, 0.8))
	stats_label.name = "StatsLabel"
	box.add_child(stats_label)

	resume_button = Button.new()
	resume_button.name = "ResumeButton"
	resume_button.text = "Riprendi (ESC)"
	resume_button.pressed.connect(_on_resume_pressed)
	box.add_child(resume_button)


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


static func _num(v: Variant, fallback: float) -> float:
	if not (v is float or v is int):
		return fallback
	var f := float(v)
	return fallback if (is_nan(f) or is_inf(f)) else f
