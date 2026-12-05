class_name AtmosphereVisuals
extends Node3D
## Resa visiva dell'atmosfera in funzione della quota del pilota: cielo, nebbia, sole,
## banchi nuvolosi procedurali animati dal vento, pioggia acida e scie di vento.
## Due "oceani" di nuvole (sotto 46.5-50.2 km, sopra 56.8-64.5 km) con superfici 3D
## irregolari e, in mezzo, il canyon di quiete 51-56.5 km: aria molto piu' limpida, cielo
## piu' chiaro, sole piu' dorato, niente pioggia acida e cumuli illuminati che derivano col vento.

const AtmosphereModelScript := preload("res://src/atmosphere_model.gd")
const CLOUD_SHADER := preload("res://shaders/venus_cloud_layer.gdshader")
const WeatherSystemScript := preload("res://src/weather_system.gd")

## Fulmini.
const BOLT_SEGMENTS: int = 12
const BOLT_BRANCH_SEGMENTS: int = 5
const BOLT_DURATION_S: float = 0.28
const FLASH_DECAY_RATE: float = 3.2
const FLASH_SUN_BOOST: float = 3.0
const FLASH_AMBIENT_BOOST: float = 2.2
const LIGHTNING_LIGHT_ENERGY: float = 16.0
## Celle meteo: anelli per imbuto/colonna e velocita' di salita/discesa degli anelli.
const CELL_RING_COUNT: int = 7
const CELL_RING_FLOW_SPEED: float = 0.12

const CLOUD_PLANE_SIZE: float = 5600.0
## Griglia degli strati: 64 suddivisioni. PlaneMesh crea suddivisioni + 1 segmenti, quindi il
## lato della mesh e' 65 * 87.5 m: il passo dei vertici coincide con lo snap (niente
## "nuoto" del rilievo mentre gli strati seguono il pilota).
const CLOUD_SUBDIVISIONS: int = 64
const CLOUD_SNAP_STEP_M: float = 87.5
const CLOUD_MESH_SIZE_M: float = CLOUD_SNAP_STEP_M * (CLOUD_SUBDIVISIONS + 1)
const FOG_DENSITY_SCALE: float = 0.55
## Fascia di quiete tra i due oceani di nuvole.
const CALM_BAND_MIN_KM: float = 51.0
const CALM_BAND_MAX_KM: float = 56.5
## Raccordo netto: da 1.0 km fuori a 0.5 km dentro i bordi della fascia.
const CALM_RAMP_OUT_KM: float = 1.0
const CALM_RAMP_IN_KM: float = 0.5
const CALM_FOG_MULTIPLIER: float = 0.22
const CALM_SUN_BOOST: float = 0.35
const CALM_SUN_GOLD: Color = Color(1.0, 0.90, 0.68)
## Cielo del canyon: zenit piu' chiaro e orizzonte avorio-dorato.
const CALM_SKY_TOP: Color = Color(0.68, 0.78, 0.88)
const CALM_SKY_HORIZON: Color = Color(0.96, 0.88, 0.68)
const CALM_SKY_TOP_MIX: float = 0.55
const CALM_SKY_HORIZON_MIX: float = 0.5
## Cumuli volumetrici: 22 torri sul mare inferiore, 14 banchi sotto la volta superiore.
const BILLOW_CLUSTER_COUNT: int = 36
const BILLOW_LOWER_COUNT: int = 22
const BILLOW_SPAN_M: float = 1800.0
const BILLOW_LOWER_ALT_KM: Vector2 = Vector2(50.3, 50.8)
const BILLOW_UPPER_ALT_KM: Vector2 = Vector2(56.2, 56.7)
const BILLOW_LOWER_ALPHA: float = 0.78
const BILLOW_UPPER_ALPHA: float = 0.72
const BILLOW_LOWER_EMISSION: float = 0.18
const BILLOW_UPPER_EMISSION: float = 0.22
const BILLOW_ROUGHNESS: float = 0.95
const BILLOW_WIND_SCALE: float = 0.12

## Strati nuvolosi: quota (km), colore chiaro, colore ombra, copertura, opacita',
## rilievo 3D (m) e seme del rumore.
const CLOUD_DECKS: Array = [
	{"alt_km": 46.5, "color": Color(0.76, 0.38, 0.14), "shadow": Color(0.32, 0.11, 0.04), "coverage": 0.88, "opacity": 0.94, "relief_m": 52.0, "seed": 1.0},
	{"alt_km": 50.2, "color": Color(0.98, 0.78, 0.40), "shadow": Color(0.45, 0.22, 0.08), "coverage": 0.92, "opacity": 0.96, "relief_m": 72.0, "seed": 2.0},
	{"alt_km": 56.8, "color": Color(1.00, 0.95, 0.78), "shadow": Color(0.60, 0.44, 0.22), "coverage": 0.84, "opacity": 0.92, "relief_m": 65.0, "seed": 3.0},
	{"alt_km": 64.5, "color": Color(1.00, 0.98, 0.90), "shadow": Color(0.82, 0.78, 0.65), "coverage": 0.48, "opacity": 0.55, "relief_m": 42.0, "seed": 4.0},
]

var atmosphere: AtmosphereModelScript
var follow_target: Node3D

var world_environment: WorldEnvironment
var environment: Environment
var sky_material: ProceduralSkyMaterial
var sun: DirectionalLight3D
var cloud_layers: Array[MeshInstance3D] = []
## Cumuli 3D che derivano col vento attorno al pilota.
var cloud_billows: Array[Node3D] = []
var billow_root: Node3D
## Ultimo fattore di quiete applicato (0 fuori fascia, 1 al centro).
var last_calm_factor: float = 0.0
var acid_rain: CPUParticles3D
var wind_streaks: CPUParticles3D

## Fulmine 3D: saetta spezzata emissiva + ramo, luce puntiforme e flash del cielo.
var lightning_root: Node3D
var lightning_light: OmniLight3D
var lightning_segments: Array[MeshInstance3D] = []
var flash_level: float = 0.0
var strike_count: int = 0
## Celle meteo visualizzate (una per cella di WeatherSystem).
var weather_nodes: Array[Node3D] = []

var _bolt_material: StandardMaterial3D
var _bolt_time: float = 0.0
var _base_sun_energy: float = 1.0
var _base_ambient_energy: float = 0.7
var _base_sky_top: Color = Color(0.86, 0.72, 0.45)
var _weather_cells: Array = []
var _cell_time: float = 0.0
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
	_place_billows_altitude()
	if follow_target != null and follow_target.has_method("get_altitude_km"):
		var alt: float = follow_target.call("get_altitude_km")
		update_for_altitude(alt, atmosphere.sample(alt), follow_target.global_position)


func _process(delta: float) -> void:
	_update_lightning(delta)
	_update_weather_cells(delta)
	if follow_target == null or not is_instance_valid(follow_target):
		return
	var p := follow_target.global_position
	# Gli strati seguono il pilota in XZ a passi di una cella della griglia: i vertici
	# restano sugli stessi punti del mondo e il rilievo non "nuota".
	var snap := Vector3(snappedf(p.x, CLOUD_SNAP_STEP_M), 0.0, snappedf(p.z, CLOUD_SNAP_STEP_M))
	for layer in cloud_layers:
		layer.position.x = snap.x
		layer.position.z = snap.z
	_update_billows(delta, p)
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

	var calm := calm_band_factor(alt_km)
	last_calm_factor = calm
	environment.fog_light_color = fog_color
	# Nella fascia di quiete l'aria si apre: si vedono le creste sotto e la volta sopra.
	environment.fog_density = fog_density * FOG_DENSITY_SCALE * lerpf(1.0, CALM_FOG_MULTIPLIER, calm)

	# Nel canyon di quiete il cielo si stacca: zenit piu' chiaro, orizzonte avorio-dorato.
	sky_material.sky_top_color = Color(0.45, 0.16, 0.05).lerp(Color(0.86, 0.88, 0.95), t).lerp(
		CALM_SKY_TOP, CALM_SKY_TOP_MIX * calm)
	sky_material.sky_horizon_color = fog_color.lightened(0.1).lerp(CALM_SKY_HORIZON, CALM_SKY_HORIZON_MIX * calm)
	sky_material.ground_horizon_color = fog_color.darkened(0.15)
	sky_material.ground_bottom_color = Color(0.25, 0.06, 0.02).lerp(Color(0.85, 0.62, 0.3), t)
	environment.ambient_light_color = fog_color.lightened(0.2)
	environment.ambient_light_energy = lerpf(0.45, 1.0, t)

	_base_sun_energy = lerpf(0.25, 1.45, t) + CALM_SUN_BOOST * calm
	_base_ambient_energy = environment.ambient_light_energy
	_base_sky_top = sky_material.sky_top_color
	sun.light_energy = _base_sun_energy + flash_level * FLASH_SUN_BOOST
	environment.ambient_light_energy = _base_ambient_energy + flash_level * FLASH_AMBIENT_BOOST
	sun.light_color = Color(1.0, 0.55, 0.3).lerp(Color(1.0, 0.98, 0.92), t).lerp(CALM_SUN_GOLD, 0.35 * calm)

	# Pioggia acida: gocce di H2SO4 sotto 57.5 km, ma non nel cuore della fascia di quiete.
	var acid := float(atmo.get("acid_intensity", 0.0))
	var rain_on := acid > 0.4 and alt_km > 44.0 and alt_km < 57.5 and calm < 0.75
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
	_build_lightning()


# --- Fulmini ------------------------------------------------------------------------

## Mostra un fulmine da `strike_pos` (in alto) a `strike_end` con flash ambientale.
func trigger_lightning(strike_pos: Vector3, strike_end: Vector3, intensity: float = 1.0) -> void:
	if lightning_root == null:
		return
	var k := 0.0 if is_nan(intensity) else clampf(intensity, 0.0, 1.0)
	if k <= 0.0 or not _finite_vec(strike_pos) or not _finite_vec(strike_end):
		return
	strike_count += 1
	var points := bolt_points(strike_pos, strike_end, BOLT_SEGMENTS, strike_count)
	var branch_start: Vector3 = points[int(BOLT_SEGMENTS * 0.5)]
	var branch_end := branch_start + (strike_end - strike_pos) * 0.35 + Vector3(18.0, 0.0, -12.0).rotated(Vector3.UP, float(strike_count))
	var branch := bolt_points(branch_start, branch_end, BOLT_BRANCH_SEGMENTS, strike_count * 7 + 3)
	var idx := 0
	idx = _layout_bolt(points, idx, 0.9)
	idx = _layout_bolt(branch, idx, 0.45)
	for j in range(idx, lightning_segments.size()):
		lightning_segments[j].visible = false
	lightning_root.visible = true
	lightning_light.global_position = (strike_pos + strike_end) * 0.5
	lightning_light.light_energy = LIGHTNING_LIGHT_ENERGY * k
	_bolt_material.emission_energy_multiplier = 4.0 + 6.0 * k
	_bolt_time = BOLT_DURATION_S
	flash_level = maxf(flash_level, k)
	_apply_flash()


## Punti deterministici di una saetta spezzata (zig-zag laterale, estremi fissi).
static func bolt_points(from: Vector3, to: Vector3, segments: int, seed_value: int) -> Array:
	var pts: Array = [from]
	var n := maxi(segments, 1)
	var dir := to - from
	var length := dir.length()
	var side := dir.cross(Vector3.FORWARD)
	if side.length_squared() < 0.0001:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized() if side.length_squared() > 0.0 else Vector3.RIGHT
	var side2 := dir.cross(side).normalized() if length > 0.0 else Vector3.FORWARD
	for i in range(1, n):
		var t := float(i) / float(n)
		var s := float(seed_value) * 12.9898 + float(i) * 78.233
		var jitter := length * 0.08 * (1.0 - absf(t - 0.5))
		var p := from.lerp(to, t) + side * sin(s) * jitter + side2 * cos(s * 1.3) * jitter * 0.6
		pts.append(p)
	pts.append(to)
	return pts


func _layout_bolt(points: Array, start_idx: int, thickness: float) -> int:
	var idx := start_idx
	for i in range(points.size() - 1):
		if idx >= lightning_segments.size():
			break
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var seg := lightning_segments[idx]
		var length := a.distance_to(b)
		seg.visible = length > 0.01
		if seg.visible:
			seg.global_position = (a + b) * 0.5
			var dir := (b - a) / length
			var axis := Vector3.UP.cross(dir)
			var basis := Basis.IDENTITY
			if axis.length_squared() > 0.000001:
				basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))
			elif dir.y < 0.0:
				basis = Basis(Vector3.RIGHT, PI)
			seg.global_basis = basis * Basis.from_scale(Vector3(thickness, length, thickness))
		idx += 1
	return idx


func _update_lightning(delta: float) -> void:
	if lightning_root == null:
		return
	if _bolt_time > 0.0:
		_bolt_time -= delta
		# Sfarfallio della scarica.
		lightning_root.visible = _bolt_time > 0.0 and fposmod(_bolt_time * 40.0, 1.0) > 0.25
		lightning_light.light_energy *= exp(-6.0 * delta)
		if _bolt_time <= 0.0:
			lightning_root.visible = false
			lightning_light.light_energy = 0.0
	if flash_level > 0.0:
		flash_level *= exp(-FLASH_DECAY_RATE * delta)
		if flash_level < 0.002:
			flash_level = 0.0
		_apply_flash()


func _apply_flash() -> void:
	if environment == null:
		return
	sun.light_energy = _base_sun_energy + flash_level * FLASH_SUN_BOOST
	environment.ambient_light_energy = _base_ambient_energy + flash_level * FLASH_AMBIENT_BOOST
	sky_material.sky_top_color = _base_sky_top.lerp(Color(0.92, 0.9, 1.0), clampf(flash_level * 0.7, 0.0, 0.7))


func _build_lightning() -> void:
	lightning_root = Node3D.new()
	lightning_root.name = "LightningBolt"
	lightning_root.visible = false
	add_child(lightning_root)
	_bolt_material = StandardMaterial3D.new()
	_bolt_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_material.albedo_color = Color(0.85, 0.88, 1.0)
	_bolt_material.emission_enabled = true
	_bolt_material.emission = Color(0.75, 0.8, 1.0)
	_bolt_material.emission_energy_multiplier = 6.0
	var seg_mesh := CylinderMesh.new()
	seg_mesh.top_radius = 0.5
	seg_mesh.bottom_radius = 0.5
	seg_mesh.height = 1.0
	seg_mesh.radial_segments = 6
	seg_mesh.rings = 1
	for i in range(BOLT_SEGMENTS + BOLT_BRANCH_SEGMENTS):
		var mi := MeshInstance3D.new()
		mi.name = "BoltSegment_%d" % i
		mi.mesh = seg_mesh
		mi.material_override = _bolt_material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lightning_root.add_child(mi)
		lightning_segments.append(mi)
	lightning_light = OmniLight3D.new()
	lightning_light.name = "LightningLight"
	lightning_light.light_color = Color(0.8, 0.85, 1.0)
	lightning_light.omni_range = 450.0
	lightning_light.light_energy = 0.0
	add_child(lightning_light)


static func _finite_vec(v: Vector3) -> bool:
	return not (is_nan(v.x) or is_nan(v.y) or is_nan(v.z) or is_inf(v.x) or is_inf(v.y) or is_inf(v.z))


# --- Vortici e correnti -------------------------------------------------------------

## Crea i volumi visivi delle celle meteo: imbuti rotanti (storm_vortex) e colonne di
## anelli che salgono (updraft) o scendono (downdraft).
func setup_weather(cells: Array) -> void:
	for n in weather_nodes:
		n.queue_free()
	weather_nodes.clear()
	_weather_cells = cells.duplicate()
	for cell in _weather_cells:
		if not (cell is Dictionary):
			continue
		var node := _build_weather_cell(cell)
		add_child(node)
		weather_nodes.append(node)


func _build_weather_cell(cell: Dictionary) -> Node3D:
	var kind := str(cell.get("kind", ""))
	var root := Node3D.new()
	root.name = "WeatherCell_%s" % str(cell.get("id", "cell")).to_pascal_case()
	root.position = WeatherSystemScript.cell_world_center(cell)
	root.set_meta("kind", kind)
	root.set_meta("swirl_ms", float(cell.get("swirl_ms", 0.0)))
	root.set_meta("vertical_ms", float(cell.get("vertical_ms", 0.0)))
	var radius := float(cell.get("radius_m", 100.0))
	var height := float(cell.get("height_km", 4.0)) * AtmosphereModelScript.WORLD_Y_PER_KM
	root.set_meta("height", height)
	var color := Color(0.35, 0.25, 0.4, 0.22)
	match kind:
		"storm_vortex":
			color = Color(0.3, 0.22, 0.32, 0.26)
		"updraft":
			color = Color(1.0, 0.95, 0.8, 0.14)
		"downdraft":
			color = Color(0.45, 0.2, 0.12, 0.2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	mat.disable_receive_shadows = true
	var spin := Node3D.new()
	spin.name = "Spin"
	root.add_child(spin)
	for i in range(CELL_RING_COUNT):
		var t := float(i) / float(CELL_RING_COUNT - 1)
		var ring_r := radius
		if kind == "storm_vortex":
			# Imbuto: stretto in basso, largo in alto.
			ring_r = radius * lerpf(0.3, 1.0, t)
		else:
			ring_r = radius * (0.75 + 0.1 * sin(t * PI * 2.0))
		var torus := TorusMesh.new()
		torus.inner_radius = ring_r * 0.9
		torus.outer_radius = ring_r
		torus.rings = 40
		torus.ring_segments = 6
		var mi := MeshInstance3D.new()
		mi.name = "Ring_%d" % i
		mi.mesh = torus
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.0, (t - 0.5) * height, 0.0)
		mi.rotation = Vector3(0.08 * sin(float(i)), 0.0, 0.08 * cos(float(i)))
		spin.add_child(mi)
	return root


func _update_weather_cells(delta: float) -> void:
	if weather_nodes.is_empty():
		return
	_cell_time += delta
	for node in weather_nodes:
		var spin := node.get_node_or_null("Spin") as Node3D
		if spin == null:
			continue
		var swirl := float(node.get_meta("swirl_ms", 0.0))
		var vertical := float(node.get_meta("vertical_ms", 0.0))
		var height := float(node.get_meta("height", 100.0))
		spin.rotate_y(delta * (0.05 + swirl * 0.02))
		# Gli anelli scorrono verso l'alto (updraft) o verso il basso (downdraft).
		var n := spin.get_child_count()
		for i in range(n):
			var ring := spin.get_child(i) as Node3D
			var base_t := float(i) / float(maxi(n - 1, 1))
			var t := fposmod(base_t + _cell_time * CELL_RING_FLOW_SPEED * signf(vertical) * clampf(absf(vertical) / 10.0, 0.0, 1.5), 1.0)
			if str(node.get_meta("kind", "")) == "storm_vortex":
				t = base_t
			ring.position.y = (t - 0.5) * height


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
	var sun_dir := Vector3(0.45, 0.8, 0.4)
	if sun != null:
		# Direzione verso il sole (la luce viaggia lungo -Z della DirectionalLight3D).
		sun_dir = sun.transform.basis.z.normalized()
	for deck in CLOUD_DECKS:
		var plane := PlaneMesh.new()
		plane.size = Vector2(CLOUD_MESH_SIZE_M, CLOUD_MESH_SIZE_M)
		plane.subdivide_width = CLOUD_SUBDIVISIONS
		plane.subdivide_depth = CLOUD_SUBDIVISIONS
		var mat := ShaderMaterial.new()
		mat.shader = CLOUD_SHADER
		mat.set_shader_parameter("cloud_color", deck["color"])
		mat.set_shader_parameter("shadow_color", deck["shadow"])
		mat.set_shader_parameter("coverage", deck["coverage"])
		mat.set_shader_parameter("opacity", deck["opacity"])
		mat.set_shader_parameter("fade_distance", CLOUD_PLANE_SIZE * 0.5)
		mat.set_shader_parameter("relief_height", float(deck["relief_m"]))
		mat.set_shader_parameter("deck_seed", float(deck["seed"]))
		mat.set_shader_parameter("sun_dir", sun_dir)
		var mi := MeshInstance3D.new()
		mi.name = "CloudDeck_%d" % int(float(deck["alt_km"]) * 10.0)
		mi.mesh = plane
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.0, (float(deck["alt_km"]) - AtmosphereModelScript.ALTITUDE_MIN_KM) * AtmosphereModelScript.WORLD_Y_PER_KM, 0.0)
		# Il rilievo esce dal piano: AABB allargata per non far sparire lo strato al culling.
		mi.extra_cull_margin = float(deck["relief_m"]) * 2.0
		add_child(mi)
		cloud_layers.append(mi)
	_build_billows()


## Fattore di quiete [0, 1]: 1 tra 51.5 e 56.0 km, raccordo smoothstep su 50.0-51.5 e
## 56.0-57.5 km, 0 fuori (e su NaN/INF).
static func calm_band_factor(alt_km: float) -> float:
	if is_nan(alt_km) or is_inf(alt_km):
		return 0.0
	var lo0 := CALM_BAND_MIN_KM - CALM_RAMP_OUT_KM
	var lo1 := CALM_BAND_MIN_KM + CALM_RAMP_IN_KM
	var hi0 := CALM_BAND_MAX_KM - CALM_RAMP_IN_KM
	var hi1 := CALM_BAND_MAX_KM + CALM_RAMP_OUT_KM
	if alt_km <= lo0 or alt_km >= hi1:
		return 0.0
	if alt_km < lo1:
		return _smooth01((alt_km - lo0) / (lo1 - lo0))
	if alt_km > hi0:
		return _smooth01((hi1 - alt_km) / (hi1 - hi0))
	return 1.0


static func _smooth01(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Cumuli volumetrici: 3-4 lobi schiacciati, illuminati per pixel, senza ombre proiettate.
## Posizioni deterministiche.
func _build_billows() -> void:
	billow_root = Node3D.new()
	billow_root.name = "CloudBillows"
	add_child(billow_root)
	var lower_deck: Dictionary = CLOUD_DECKS[1]
	var upper_deck: Dictionary = CLOUD_DECKS[2]
	var lower_mat := _billow_material(lower_deck["color"], BILLOW_LOWER_ALPHA, BILLOW_LOWER_EMISSION)
	var upper_mat := _billow_material(upper_deck["color"], BILLOW_UPPER_ALPHA, BILLOW_UPPER_EMISSION)
	for i in range(BILLOW_CLUSTER_COUNT):
		var lower := i < BILLOW_LOWER_COUNT
		var k := float(i)
		var cluster := Node3D.new()
		cluster.name = "Billow_%d" % i
		# Quota: torri sul mare inferiore 50.3-50.8 km, banchi sotto la volta 56.2-56.7 km.
		var band := BILLOW_LOWER_ALT_KM if lower else BILLOW_UPPER_ALT_KM
		var alt_km := lerpf(band.x, band.y, fposmod(k * 0.618, 1.0))
		cluster.set_meta("alt_km", alt_km)
		cluster.set_meta("lower", lower)
		# Offset di base nel riquadro di deriva (sequenza aurea).
		var base := Vector2(fposmod(k * 0.7548776662 + 0.11, 1.0), fposmod(k * 0.5698402910 + 0.37, 1.0)) * BILLOW_SPAN_M
		cluster.set_meta("base_xz", base)
		var lobes := 3 + (i % 2)
		for j in range(lobes):
			var r := lerpf(35.0, 95.0, fposmod(k * 0.381966 + float(j) * 0.2763, 1.0))
			var sphere := SphereMesh.new()
			sphere.radius = r
			sphere.height = r * 2.0
			sphere.radial_segments = 16
			sphere.rings = 8
			var lobe := MeshInstance3D.new()
			lobe.name = "Lobe_%d" % j
			lobe.mesh = sphere
			lobe.material_override = lower_mat if lower else upper_mat
			lobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ang := float(j) * 2.1 + k
			lobe.position = Vector3(cos(ang) * r * 0.9, (float(j % 2) - 0.3) * r * 0.25, sin(ang) * r * 0.6)
			lobe.scale = Vector3(1.0, 0.42, 0.8)
			cluster.add_child(lobe)
		billow_root.add_child(cluster)
		cloud_billows.append(cluster)
	_place_billows_altitude()


## Materiale opaco e ruvido, illuminato dal sole; l'emissione calda ammorbidisce le ombre.
func _billow_material(color: Color, alpha: float, emission_k: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = BILLOW_ROUGHNESS
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.emission_enabled = true
	m.emission = Color(color.r * emission_k, color.g * emission_k, color.b * emission_k)
	m.disable_receive_shadows = true
	return m


func _place_billows_altitude() -> void:
	for cluster in cloud_billows:
		var alt := float(cluster.get_meta("alt_km", 50.0))
		var y := (alt - AtmosphereModelScript.ALTITUDE_MIN_KM) * AtmosphereModelScript.WORLD_Y_PER_KM
		var wind := 65.0
		if atmosphere != null:
			y = atmosphere.altitude_km_to_world_y(alt)
			wind = float(atmosphere.sample(alt)["wind_speed_ms"])
		cluster.position.y = y
		cluster.set_meta("wind_ms", wind)


## I cumuli derivano col vento (+X) e vengono riposizionati attorno al pilota con un
## modulo spaziale: restano sempre nel riquadro BILLOW_SPAN_M centrato sul pilota.
func _update_billows(delta: float, center: Vector3) -> void:
	if cloud_billows.is_empty() or is_nan(delta):
		return
	var half := BILLOW_SPAN_M * 0.5
	for cluster in cloud_billows:
		var base: Vector2 = cluster.get_meta("base_xz", Vector2.ZERO)
		var wind := float(cluster.get_meta("wind_ms", 65.0))
		base.x += wind * BILLOW_WIND_SCALE * maxf(delta, 0.0)
		cluster.set_meta("base_xz", base)
		cluster.position.x = center.x + fposmod(base.x - center.x + half, BILLOW_SPAN_M) - half
		cluster.position.z = center.z + fposmod(base.y - center.z + half, BILLOW_SPAN_M) - half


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
