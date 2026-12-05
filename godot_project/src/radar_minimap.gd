class_name RadarMinimap
extends Control
## Minimappa radar *heading-up* in stile strumento d'ottone: anelli di distanza,
## habitat con indicatore di quota relativa, echi di tempeste/vortici, organismi
## dell'ecosistema (wild floaters e trawlers) e freccia del vento.
##
## Convenzione: heading 0 = muso verso -Z (Nord). In alto sul radar c'e' sempre il muso.

const RADAR_SIZE: Vector2 = Vector2(180.0, 180.0)
const RADAR_RANGE_M: float = 1400.0
const RADAR_RADIUS_PX: float = 78.0
const ALT_DELTA_THRESHOLD_KM: float = 0.3
const WORLD_Y_PER_KM: float = 40.0
const ALTITUDE_MIN_KM: float = 40.0

const BRASS: Color = Color(0.85, 0.66, 0.3)
const BRASS_DARK: Color = Color(0.45, 0.32, 0.14)
const SCREEN_BG: Color = Color(0.06, 0.09, 0.07, 0.88)
const SCREEN_LINE: Color = Color(0.45, 0.85, 0.55, 0.45)
const CELL_COLORS: Dictionary = {
	"storm_vortex": Color(0.75, 0.45, 1.0, 0.35),
	"updraft": Color(0.4, 1.0, 0.55, 0.28),
	"downdraft": Color(1.0, 0.35, 0.25, 0.3),
}
## Organismi: cerchietti verde-oliva (wild floater) e rombi verde-acqua bordati d'ottone (trawler).
const FLOATER_BLIP_COLOR: Color = Color(0.6, 0.78, 0.28, 0.9)
const TRAWLER_BLIP_COLOR: Color = Color(0.3, 0.9, 0.8, 0.95)
const ORGANISM_BLIP_MIN_PX: float = 1.8
const ORGANISM_BLIP_MAX_PX: float = 4.0

## Proiezioni dell'ultimo aggiornamento (per HUD e test).
var last_blips: Array = []
var last_cell_blips: Array = []
var last_organism_blips: Array = []
## Bersaglio selezionato con TAB: {"offset", "clamped", "name"} oppure {}.
var last_selected_blip: Dictionary = {}
const TARGET_RETICLE: Color = Color(1.0, 0.84, 0.35)
var wind_offset: Vector2 = Vector2.ZERO

var _player_pos: Vector3 = Vector3.ZERO
var _heading_deg: float = 0.0
var _wind_speed: float = 0.0


func _ready() -> void:
	custom_minimum_size = RADAR_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false


func update_radar(
	player_pos: Vector3,
	heading_deg: float,
	stations: Array,
	weather_cells: Array = [],
	wind_speed_ms: float = 0.0,
	organisms: Array = [],
	selected_target: Node3D = null
) -> void:
	_player_pos = player_pos
	_heading_deg = 0.0 if is_nan(heading_deg) else heading_deg
	_wind_speed = 0.0 if is_nan(wind_speed_ms) else wind_speed_ms
	var player_xz := Vector2(player_pos.x, player_pos.z)
	var player_alt := ALTITUDE_MIN_KM + player_pos.y / WORLD_Y_PER_KM

	last_blips.clear()
	for s in stations:
		if s == null or not is_instance_valid(s):
			continue
		var node := s as Node3D
		if node == null:
			continue
		var p := node.global_position if node.is_inside_tree() else node.position
		var proj := project_to_radar(player_xz, _heading_deg, Vector2(p.x, p.z))
		var st_alt := float(node.get("alt_km")) if node.get("alt_km") != null else player_alt
		var color: Variant = node.get("beacon_color")
		last_blips.append({
			"name": str(node.get("display_name")) if node.get("display_name") != null else str(node.name),
			"offset": proj["offset"],
			"clamped": proj["clamped"],
			"distance_m": proj["distance_m"],
			"delta_glyph": altitude_glyph(st_alt - player_alt),
			"color": color if color is Color else Color.WHITE,
		})

	last_cell_blips.clear()
	for c in weather_cells:
		if not (c is Dictionary):
			continue
		var xz: Variant = c.get("pos_xz", Vector2.ZERO)
		var cxz: Vector2 = xz if xz is Vector2 else Vector2.ZERO
		var proj := project_to_radar(player_xz, _heading_deg, cxz)
		last_cell_blips.append({
			"kind": str(c.get("kind", "")),
			"offset": proj["offset"],
			"clamped": proj["clamped"],
			"radius_px": float(c.get("radius_m", 100.0)) * RADAR_RADIUS_PX / RADAR_RANGE_M,
		})

	last_organism_blips.clear()
	for o in organisms:
		if o == null or not is_instance_valid(o):
			continue
		var onode := o as Node3D
		if onode == null:
			continue
		var op := onode.global_position if onode.is_inside_tree() else onode.position
		var oproj := project_to_radar(player_xz, _heading_deg, Vector2(op.x, op.z))
		var kind := str(onode.get("organism_kind")) if onode.get("organism_kind") != null else "wild_floater"
		var o_alt := float(onode.get("alt_km")) if onode.get("alt_km") != null else player_alt
		var o_radius := float(onode.get("radius_m")) if onode.get("radius_m") != null else 10.0
		last_organism_blips.append({
			"kind": kind,
			"offset": oproj["offset"],
			"clamped": oproj["clamped"],
			"radius_m": o_radius,
			"delta_glyph": altitude_glyph(o_alt - player_alt),
			"color": TRAWLER_BLIP_COLOR if kind == "trawler" else FLOATER_BLIP_COLOR,
		})

	last_selected_blip = {}
	if selected_target != null and is_instance_valid(selected_target):
		var tp := selected_target.global_position if selected_target.is_inside_tree() else selected_target.position
		var tproj := project_to_radar(player_xz, _heading_deg, Vector2(tp.x, tp.z))
		var tname: Variant = selected_target.get("display_name")
		last_selected_blip = {
			"offset": tproj["offset"],
			"clamped": tproj["clamped"],
			"name": str(tname) if tname != null else str(selected_target.name),
		}

	# Il vento di super-rotazione soffia verso +X (Est): direzione nel riferimento del radar.
	wind_offset = rotate_world_dir(Vector2(1.0, 0.0), _heading_deg)
	queue_redraw()


## Proietta un punto XZ del mondo sul radar heading-up.
static func project_to_radar(
	player_xz: Vector2,
	heading_deg: float,
	target_xz: Vector2,
	range_m: float = RADAR_RANGE_M,
	radius_px: float = RADAR_RADIUS_PX
) -> Dictionary:
	var d := target_xz - player_xz
	var distance := d.length()
	if is_nan(distance) or range_m <= 0.0 or radius_px <= 0.0:
		return {"offset": Vector2.ZERO, "clamped": false, "distance_m": 0.0 if is_nan(distance) else distance}
	var offset := rotate_world_dir(d, heading_deg) * (radius_px / range_m)
	var clamped := distance > range_m
	if clamped and offset.length_squared() > 0.0:
		offset = offset.normalized() * radius_px
	return {"offset": offset, "clamped": clamped, "distance_m": distance}


## Ruota un vettore XZ del mondo nel riferimento del radar (x = destra, y = giu' sullo schermo).
static func rotate_world_dir(d: Vector2, heading_deg: float) -> Vector2:
	var h := deg_to_rad(0.0 if is_nan(heading_deg) else heading_deg)
	var fwd := Vector2(sin(h), -cos(h))
	var right := Vector2(cos(h), sin(h))
	return Vector2(d.dot(right), -d.dot(fwd))


## Raggio del blip proporzionale alla taglia dell'organismo (4..30 m -> 1.8..4 px).
static func organism_blip_px(radius_m: float) -> float:
	var r := 10.0 if is_nan(radius_m) else radius_m
	var t := clampf((r - 4.0) / 26.0, 0.0, 1.0)
	return lerpf(ORGANISM_BLIP_MIN_PX, ORGANISM_BLIP_MAX_PX, t)


static func altitude_glyph(delta_km: float) -> String:
	if delta_km > ALT_DELTA_THRESHOLD_KM:
		return "^"
	if delta_km < -ALT_DELTA_THRESHOLD_KM:
		return "v"
	return "="


func _draw() -> void:
	var center := size * 0.5
	var r := RADAR_RADIUS_PX
	var font := ThemeDB.fallback_font

	# Cornice d'ottone con rivetti.
	draw_circle(center, r + 10.0, BRASS_DARK)
	draw_arc(center, r + 9.0, 0.0, TAU, 64, BRASS, 3.0, true)
	draw_arc(center, r + 3.0, 0.0, TAU, 64, BRASS.darkened(0.2), 2.0, true)
	for i in range(12):
		var a := TAU * float(i) / 12.0
		draw_circle(center + Vector2(cos(a), sin(a)) * (r + 6.0), 1.6, BRASS.lightened(0.3))
	draw_circle(center, r, SCREEN_BG)

	# Anelli di distanza e croce.
	for k in [0.33, 0.66, 1.0]:
		draw_arc(center, r * k, 0.0, TAU, 48, SCREEN_LINE, 1.0, true)
	draw_line(center + Vector2(-r, 0.0), center + Vector2(r, 0.0), SCREEN_LINE, 1.0)
	draw_line(center + Vector2(0.0, -r), center + Vector2(0.0, r), SCREEN_LINE, 1.0)

	# Celle meteo.
	for c in last_cell_blips:
		var col: Color = CELL_COLORS.get(c["kind"], Color(1, 1, 1, 0.2))
		var rad := clampf(float(c["radius_px"]), 3.0, r)
		var pos: Vector2 = center + c["offset"]
		if not bool(c["clamped"]):
			draw_circle(pos, rad, col)
			draw_arc(pos, rad, 0.0, TAU, 24, Color(col, 0.8), 1.0, true)

	# Nord (ruota con il muso).
	var north := rotate_world_dir(Vector2(0.0, -1.0), _heading_deg) * (r - 8.0)
	if font != null:
		draw_string(font, center + north + Vector2(-4.0, 5.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, BRASS.lightened(0.3))

	# Freccia del vento di super-rotazione.
	if _wind_speed > 0.0:
		var dir := wind_offset.normalized() if wind_offset.length_squared() > 0.0 else Vector2.RIGHT
		var base := center - dir * (r * 0.75)
		var tip := base + dir * clampf(_wind_speed / 108.0, 0.2, 1.0) * r * 0.5
		var wc := Color(0.9, 0.95, 1.0, 0.75)
		draw_line(base, tip, wc, 2.0)
		draw_line(tip, tip - dir.rotated(0.5) * 7.0, wc, 2.0)
		draw_line(tip, tip - dir.rotated(-0.5) * 7.0, wc, 2.0)

	# Organismi (sotto gli habitat, che restano sempre leggibili sopra).
	for o in last_organism_blips:
		if bool(o["clamped"]):
			continue
		var opos: Vector2 = center + o["offset"]
		var ocol: Color = o["color"]
		var px := organism_blip_px(float(o["radius_m"]))
		if str(o["kind"]) == "trawler":
			var diamond := PackedVector2Array([
				opos + Vector2(0.0, -px - 1.0), opos + Vector2(px + 1.0, 0.0),
				opos + Vector2(0.0, px + 1.0), opos + Vector2(-px - 1.0, 0.0)])
			draw_colored_polygon(diamond, ocol)
			diamond.append(diamond[0])
			draw_polyline(diamond, BRASS, 1.0, true)
		else:
			draw_circle(opos, px, ocol)

	# Habitat.
	for b in last_blips:
		var pos: Vector2 = center + b["offset"]
		var col: Color = b["color"]
		draw_circle(pos, 4.5, col)
		if bool(b["clamped"]):
			draw_arc(pos, 6.5, 0.0, TAU, 16, col, 1.0, true)
		if font != null:
			draw_string(font, pos + Vector2(6.0, -4.0), str(b["delta_glyph"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)

	# Mirino dorato a 4 tacche sul bersaglio selezionato (anche se clampato sul bordo).
	if not last_selected_blip.is_empty():
		var tpos: Vector2 = center + last_selected_blip["offset"]
		draw_arc(tpos, 8.0, 0.0, TAU, 20, TARGET_RETICLE, 1.5, true)
		for k in range(4):
			var d := Vector2.RIGHT.rotated(PI * 0.5 * float(k))
			draw_line(tpos + d * 5.0, tpos + d * 11.0, TARGET_RETICLE, 1.5)

	# Pilota al centro, muso in alto.
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -7.0), center + Vector2(5.0, 5.0), center + Vector2(-5.0, 5.0)
	]), Color(1.0, 0.85, 0.5))
