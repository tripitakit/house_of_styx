class_name VisorOverlay
extends Control
## Effetti sul visore della tuta: vignetta termica, gocce di acido solforico, tunnel da
## ipossia e lampo dei fulmini. Le intensita' [0, 1] si calcolano in modo puro con
## compute_visor_state(); visor_effects.gdshader le disegna solo ai bordi dello schermo.

const VISOR_SHADER := preload("res://shaders/visor_effects.gdshader")

const HEAT_START_PCT: float = 50.0
const HEAT_FULL_PCT: float = 95.0
const HYPOXIA_START_PCT: float = 20.0
const ACID_START: float = 0.4
const ACID_SPAN: float = 0.55
const HEAT_PULSE_SPEED: float = 6.0
const STATE_DOCKED: int = 0
const STATE_FLYING: int = 1
## Lampo d'urto sul visore: picco massimo e decadimento esponenziale (1/s).
const IMPACT_FLASH_MAX: float = 0.85
const IMPACT_FLASH_DECAY: float = 5.0

var overlay_rect: ColorRect
var shader_material: ShaderMaterial
var last_state: Dictionary = {
	"heat_intensity": 0.0,
	"acid_intensity": 0.0,
	"hypoxia_intensity": 0.0,
	"flash_intensity": 0.0,
}

var _time: float = 0.0
## Lampo d'urto corrente: si somma al lampo dei fulmini senza toccare compute_visor_state().
var _impact_flash: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if overlay_rect == null:
		_build()


func _build() -> void:
	shader_material = ShaderMaterial.new()
	shader_material.shader = VISOR_SHADER
	overlay_rect = ColorRect.new()
	overlay_rect.name = "VisorRect"
	overlay_rect.color = Color(1.0, 1.0, 1.0, 1.0)
	overlay_rect.material = shader_material
	overlay_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay_rect)
	overlay_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_state()


func update_from_telemetry(data: Dictionary, delta: float) -> void:
	if not (is_nan(delta) or is_inf(delta)) and delta > 0.0:
		_time += delta
		_impact_flash *= exp(-IMPACT_FLASH_DECAY * delta)
		if _impact_flash < 0.002:
			_impact_flash = 0.0
	last_state = compute_visor_state(data, _time)
	_apply_state()


## Intensita' degli effetti del visore dalla telemetria (pura, deterministica, senza NaN).
static func compute_visor_state(data: Dictionary, time_s: float) -> Dictionary:
	var t := _num(time_s, 0.0)
	var state := int(_num(data.get("state", STATE_FLYING), float(STATE_FLYING)))
	var heat_pct := _num(data.get("suit_heat", 0.0), 0.0)
	var heat := 0.0
	if heat_pct > HEAT_START_PCT:
		heat = clampf((heat_pct - HEAT_START_PCT) / (HEAT_FULL_PCT - HEAT_START_PCT), 0.0, 1.0)
		heat *= 0.85 + 0.15 * sin(t * HEAT_PULSE_SPEED)
	var atmo: Variant = data.get("atmo", {})
	var acid_level := _num((atmo as Dictionary).get("acid_intensity", 0.0), 0.0) if atmo is Dictionary else 0.0
	var acid := 0.0
	if state == STATE_FLYING and acid_level > ACID_START:
		acid = clampf((acid_level - ACID_START) / ACID_SPAN, 0.0, 1.0)
	var oxygen := _num(data.get("oxygen", 100.0), 100.0)
	var hypoxia := 0.0
	if state != STATE_DOCKED and oxygen < HYPOXIA_START_PCT:
		hypoxia = clampf((HYPOXIA_START_PCT - oxygen) / HYPOXIA_START_PCT, 0.0, 1.0)
	return {
		"heat_intensity": clampf(heat, 0.0, 1.0),
		"acid_intensity": acid,
		"hypoxia_intensity": hypoxia,
		"flash_intensity": clampf(_num(data.get("flash_intensity", 0.0), 0.0), 0.0, 1.0),
	}


## Picco breve sul visore per un urto: severita' [0, 1].
func trigger_impact_flash(severity: float) -> void:
	if is_nan(severity) or is_inf(severity) or severity <= 0.0:
		return
	_impact_flash = maxf(_impact_flash, IMPACT_FLASH_MAX * clampf(0.35 + 0.65 * severity, 0.0, 1.0))
	_apply_state()


func get_impact_flash() -> float:
	return _impact_flash


func _apply_state() -> void:
	if shader_material == null:
		return
	for key in last_state.keys():
		shader_material.set_shader_parameter(key, float(last_state[key]))
	shader_material.set_shader_parameter("flash_intensity",
		clampf(maxf(float(last_state.get("flash_intensity", 0.0)), _impact_flash), 0.0, 1.0))
	shader_material.set_shader_parameter("time_s", _time)
	var active := _impact_flash > 0.0
	for key in last_state.keys():
		active = active or float(last_state[key]) > 0.0
	overlay_rect.visible = active


static func _num(v: Variant, fallback: float) -> float:
	if not (v is float or v is int):
		return fallback
	var f := float(v)
	return fallback if (is_nan(f) or is_inf(f)) else f
