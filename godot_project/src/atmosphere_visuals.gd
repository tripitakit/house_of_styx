class_name AtmosphereVisuals
extends Node3D
## Resa visiva dell'atmosfera in funzione della quota del pilota: cielo, nebbia, sole,
## banchi nuvolosi procedurali animati dal vento, pioggia acida e scie di vento.

const AtmosphereModelScript := preload("res://src/atmosphere_model.gd")
const CLOUD_SHADER := preload("res://shaders/venus_cloud_layer.gdshader")

const CLOUD_PLANE_SIZE: float = 4000.0
const FOG_DENSITY_SCALE: float = 0.55

## Strati nuvolosi: quota (km), colore chiaro, colore ombra, copertura, opacita'.
const CLOUD_DECKS: Array = [
	{"alt_km": 47.5, "color": Color(0.78, 0.42, 0.16), "shadow": Color(0.42, 0.16, 0.06), "coverage": 0.7, "opacity": 0.85},
	{"alt_km": 51.0, "color": Color(0.95, 0.72, 0.35), "shadow": Color(0.62, 0.38, 0.16), "coverage": 0.55, "opacity": 0.75},
	{"alt_km": 57.5, "color": Color(0.98, 0.9, 0.62), "shadow": Color(0.78, 0.66, 0.38), "coverage": 0.45, "opacity": 0.65},
	{"alt_km": 66.0, "color": Color(1.0, 0.98, 0.88), "shadow": Color(0.88, 0.85, 0.72), "coverage": 0.35, "opacity": 0.45},
]

var atmosphere: AtmosphereModelScript
var follow_target: Node3D

var world_environment: WorldEnvironment
var environment: Environment
var sky_material: ProceduralSkyMaterial
var sun: DirectionalLight3D
var cloud_layers: Array[MeshInstance3D] = []
var acid_rain: CPUParticles3D
var wind_streaks: CPUParticles3D

var _rain_material: StandardMaterial3D
var _streak_material: StandardMaterial3D
var _built: bool = false


func _ready() -> void:
	if not _built:
		_build()


func setup(model: AtmosphereModelScript, target: Node3D) -> void:
	atmosphere = model
	follow_target = target
	if not _built:
		_build()
	for i in range(cloud_layers.size()):
		var deck: Dictionary = CLOUD_DECKS[i]
		var layer := cloud_layers[i]
		layer.position.y = atmosphere.altitude_km_to_world_y(float(deck["alt_km"]))
		var mat := layer.material_override as ShaderMaterial
		mat.set_shader_parameter("wind_speed", float(atmosphere.sample(float(deck["alt_km"]))["wind_speed_ms"]))
	if follow_target != null and follow_target.has_method("get_altitude_km"):
		var alt: float = follow_target.call("get_altitude_km")
		update_for_altitude(alt, atmosphere.sample(alt), follow_target.global_position)


func _process(_delta: float) -> void:
	if follow_target == null or not is_instance_valid(follow_target):
		return
	var p := follow_target.global_position
	# Gli strati seguono il pilota in XZ (a passi, per non far "scivolare" il rumore).
	var snap := Vector3(snappedf(p.x, 50.0), 0.0, snappedf(p.z, 50.0))
	for layer in cloud_layers:
		layer.position.x = snap.x
		layer.position.z = snap.z
	acid_rain.global_position = p + Vector3(0.0, 18.0, 0.0)
	wind_streaks.global_position = p + Vector3(-40.0, 0.0, 0.0)


## Aggiorna cielo, nebbia, sole e particelle per la quota corrente.
func update_for_altitude(alt_km: float, atmo: Dictionary, _target_position: Vector3) -> void:
	if environment == null:
		return
	var t := clampf((alt_km - AtmosphereModelScript.ALTITUDE_MIN_KM) /
		(AtmosphereModelScript.ALTITUDE_MAX_KM - AtmosphereModelScript.ALTITUDE_MIN_KM), 0.0, 1.0)
	var fog_color: Color = atmo.get("fog_color", Color(0.8, 0.5, 0.2))
	var fog_density := float(atmo.get("fog_density", 0.005))

	environment.fog_light_color = fog_color
	environment.fog_density = fog_density * FOG_DENSITY_SCALE

	sky_material.sky_top_color = Color(0.45, 0.16, 0.05).lerp(Color(0.86, 0.88, 0.95), t)
	sky_material.sky_horizon_color = fog_color.lightened(0.1)
	sky_material.ground_horizon_color = fog_color.darkened(0.15)
	sky_material.ground_bottom_color = Color(0.25, 0.06, 0.02).lerp(Color(0.85, 0.62, 0.3), t)
	environment.ambient_light_color = fog_color.lightened(0.2)
	environment.ambient_light_energy = lerpf(0.45, 1.0, t)

	sun.light_energy = lerpf(0.25, 1.45, t)
	sun.light_color = Color(1.0, 0.55, 0.3).lerp(Color(1.0, 0.98, 0.92), t)

	# Pioggia acida: gocce di H2SO4 nella fascia 45..57 km.
	var acid := float(atmo.get("acid_intensity", 0.0))
	var rain_on := acid > 0.4 and alt_km > 44.0 and alt_km < 57.5
	acid_rain.emitting = rain_on
	_rain_material.albedo_color.a = clampf(acid * 0.7, 0.0, 0.8)

	# Scie di vento: super-rotazione forte in quota.
	var wind := float(atmo.get("wind_speed_ms", 0.0))
	wind_streaks.emitting = wind > 70.0
	wind_streaks.initial_velocity_min = wind * 0.5
	wind_streaks.initial_velocity_max = wind * 0.7
	_streak_material.albedo_color.a = clampf((wind - 70.0) / 40.0, 0.0, 1.0) * 0.5


func _build() -> void:
	_built = true
	_build_environment()
	_build_clouds()
	_build_particles()


func _build_environment() -> void:
	sky_material = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.86, 0.72, 0.45)
	sky_material.sky_horizon_color = Color(0.95, 0.75, 0.4)
	sky_material.ground_bottom_color = Color(0.4, 0.15, 0.05)
	sky_material.ground_horizon_color = Color(0.8, 0.45, 0.18)
	sky_material.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_material

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.9, 0.7, 0.45)
	environment.ambient_light_energy = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.8, 0.5, 0.2)
	environment.fog_density = 0.004
	environment.fog_sky_affect = 0.35

	world_environment = WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(30.0), 0.0)
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	add_child(sun)


func _build_clouds() -> void:
	for deck in CLOUD_DECKS:
		var plane := PlaneMesh.new()
		plane.size = Vector2(CLOUD_PLANE_SIZE, CLOUD_PLANE_SIZE)
		var mat := ShaderMaterial.new()
		mat.shader = CLOUD_SHADER
		mat.set_shader_parameter("cloud_color", deck["color"])
		mat.set_shader_parameter("shadow_color", deck["shadow"])
		mat.set_shader_parameter("coverage", deck["coverage"])
		mat.set_shader_parameter("opacity", deck["opacity"])
		mat.set_shader_parameter("fade_distance", CLOUD_PLANE_SIZE * 0.5)
		var mi := MeshInstance3D.new()
		mi.name = "CloudDeck_%d" % int(float(deck["alt_km"]) * 10.0)
		mi.mesh = plane
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.0, (float(deck["alt_km"]) - AtmosphereModelScript.ALTITUDE_MIN_KM) * AtmosphereModelScript.WORLD_Y_PER_KM, 0.0)
		add_child(mi)
		cloud_layers.append(mi)


func _build_particles() -> void:
	# Pioggia acida: sottili gocce giallo-verdi che cadono con deriva del vento.
	acid_rain = CPUParticles3D.new()
	acid_rain.name = "AcidRain"
	acid_rain.amount = 700
	acid_rain.lifetime = 1.4
	acid_rain.local_coords = false
	acid_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	acid_rain.emission_box_extents = Vector3(45.0, 4.0, 45.0)
	acid_rain.direction = Vector3(0.15, -1.0, 0.0)
	acid_rain.spread = 4.0
	acid_rain.gravity = Vector3(0.0, -25.0, 0.0)
	acid_rain.initial_velocity_min = 18.0
	acid_rain.initial_velocity_max = 26.0
	var drop := BoxMesh.new()
	drop.size = Vector3(0.04, 0.9, 0.04)
	_rain_material = StandardMaterial3D.new()
	_rain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rain_material.albedo_color = Color(0.85, 0.95, 0.35, 0.5)
	drop.material = _rain_material
	acid_rain.mesh = drop
	acid_rain.emitting = false
	add_child(acid_rain)

	# Scie del vento di super-rotazione lungo +X.
	wind_streaks = CPUParticles3D.new()
	wind_streaks.name = "WindStreaks"
	wind_streaks.amount = 140
	wind_streaks.lifetime = 2.0
	wind_streaks.local_coords = false
	wind_streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	wind_streaks.emission_box_extents = Vector3(10.0, 25.0, 60.0)
	wind_streaks.direction = Vector3(1.0, 0.0, 0.0)
	wind_streaks.spread = 2.0
	wind_streaks.gravity = Vector3.ZERO
	var streak := BoxMesh.new()
	streak.size = Vector3(4.0, 0.03, 0.03)
	_streak_material = StandardMaterial3D.new()
	_streak_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_streak_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_streak_material.albedo_color = Color(1.0, 1.0, 0.95, 0.3)
	streak.material = _streak_material
	wind_streaks.mesh = streak
	wind_streaks.emitting = false
	add_child(wind_streaks)
