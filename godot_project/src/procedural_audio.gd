class_name ProceduralAudio
extends Node
## Audio 100% sintetizzato in tempo reale (nessun file audio): vento atmosferico,
## turbina elettrica del wing-kit, allarme morbido della tuta e tuoni delle scariche elettriche.
##
## La sintesi vive in synthesize_buffer(), testabile senza scheda audio.
## In _process() il buffer viene spinto in un AudioStreamGenerator solo se il playback
## esiste e ha spazio: nessun errore con `godot --headless` o con il driver audio dummy.

const MIX_RATE: float = 22050.0
const BUFFER_LENGTH_S: float = 0.12

## Turbina/ventola elettrica: fondamentale morbida 180..420 Hz, ampiezza di picco contenuta.
const ENGINE_FREQ_MIN: float = 180.0
const ENGINE_FREQ_MAX: float = 420.0
const ENGINE_MAX_AMP: float = 0.16
## Velocita' di inseguimento della spinta (1/s): attacco e rilascio morbidi.
const ENGINE_SMOOTH_RATE: float = 5.5
## Fruscio d'aria della ventola: rumore passa-basso.
const ENGINE_AIR_CUTOFF_HZ: float = 900.0
## Allarme discreto: sinusoide calda con glissando 440..560 Hz, impulsi lenti a inviluppo sin^2.
const ALARM_FREQ_MIN: float = 440.0
const ALARM_FREQ_MAX: float = 560.0
const ALARM_PULSE_HZ: float = 1.2
const ALARM_DUTY: float = 0.28
const ALARM_MAX_AMP: float = 0.09
## Soglie di emergenza reale per l'allarme acustico.
const ALARM_HEAT_PCT: float = 65.0
const ALARM_OXYGEN_PCT: float = 18.0
## Tuoni: corpo sub-basso 24..58 Hz (piu' grave da lontano), schiocco secco solo da vicino.
const THUNDER_FREQ_MIN: float = 24.0
const THUNDER_FREQ_MAX: float = 58.0
const THUNDER_NEAR_DIST_M: float = 220.0
const THUNDER_DISTANCE_REF_M: float = 250.0
const THUNDER_NEAR_DURATION_S: float = 4.2
const THUNDER_FAR_DURATION_S: float = 6.2
const THUNDER_CRACK_DURATION_S: float = 0.24
## Passa-basso del boato: stretto e ovattato da lontano, piu' aperto da vicino.
const THUNDER_FAR_CUTOFF_HZ: float = 62.0
const THUNDER_NEAR_CUTOFF_HZ: float = 165.0
## Banda dello schiocco: rumore filtrato tra 260 e 1800 Hz.
const THUNDER_CRACK_LOW_HZ: float = 260.0
const THUNDER_CRACK_HIGH_HZ: float = 1800.0
const MAX_FRAMES_PER_FILL: int = 4096

## Urto strutturale: colpo sordo nel casco (90 -> 42 Hz + rumore passa-basso <= 300 Hz).
const IMPACT_DURATION_S: float = 0.22
const IMPACT_MAX_AMP: float = 0.28
const IMPACT_FREQ_START_HZ: float = 90.0
const IMPACT_FREQ_END_HZ: float = 42.0
const IMPACT_NOISE_CUTOFF_HZ: float = 300.0

## Vento filtrato dal casco pressurizzato: fruscio grave e morbido, non invadente.
const WIND_MAX_GAIN: float = 0.52
const WIND_CUTOFF_MIN_HZ: float = 110.0
const WIND_CUTOFF_MAX_HZ: float = 380.0

var enabled: bool = true
var master_volume: float = 0.35

var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback

## Stato corrente del suono (aggiornato dalla telemetria).
var state: Dictionary = {
	"airspeed": 0.0,
	"wind_speed_ms": 0.0,
	"turbulence": 0.0,
	"thrust": 0.0,
	"density_factor": 1.0,
	"docked": true,
	"alarm": false,
}

var _seed: int = 22051
var _wind_lp: float = 0.0
var _wind_lp2: float = 0.0
var _engine_phase: float = 0.0
var _fifth_phase: float = 0.0
var _prop_phase: float = 0.0
var _engine_smooth: float = 0.0
var _fan_lp: float = 0.0
var _alarm_phase: float = 0.0
var _alarm_time: float = 0.0
var _thunder_phase: float = 0.0
var _thunder_phase2: float = 0.0
var _thunder_lp: float = 0.0
var _thunder_lp2: float = 0.0
var _crack_lp_hi: float = 0.0
var _crack_lp_lo: float = 0.0
var _thunder_level: float = 0.0
var _thunder_age: float = 0.0
var _thunder_duration: float = 0.0
var _thunder_near: float = 0.0
var _thunder_freq: float = 40.0
var _impact_level: float = 0.0
var _impact_age: float = 0.0
var _impact_phase: float = 0.0
var _impact_lp: float = 0.0


func _ready() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = MIX_RATE
	generator.buffer_length = BUFFER_LENGTH_S
	player = AudioStreamPlayer.new()
	player.name = "SynthPlayer"
	player.stream = generator
	add_child(player)
	# Con il driver audio "Dummy" (es. godot --headless) non c'e' uscita sonora:
	# niente riproduzione, cosi' nessun playback resta appeso all'uscita.
	if AudioServer.get_driver_name() == "Dummy":
		return
	player.play()
	var pb: Variant = player.get_stream_playback()
	playback = pb as AudioStreamGeneratorPlayback


func _exit_tree() -> void:
	# Rilascia il playback del generatore (evita riferimenti pendenti all'uscita).
	if player != null:
		player.stop()
	playback = null


func _process(_delta: float) -> void:
	if not enabled or playback == null:
		return
	var frames := playback.get_frames_available()
	if frames <= 0:
		return
	var buffer := synthesize_buffer(mini(frames, MAX_FRAMES_PER_FILL), state)
	var stereo := PackedVector2Array()
	stereo.resize(buffer.size())
	for i in range(buffer.size()):
		stereo[i] = Vector2(buffer[i], buffer[i])
	playback.push_buffer(stereo)


## Volume generale (0..1); NaN ignorato. Usato dal menu pausa.
func set_master_volume(volume: float) -> void:
	if is_nan(volume):
		return
	master_volume = clampf(volume, 0.0, 1.0)


## Muto: spegne la sintesi (enabled = false) senza toccare il volume.
func set_muted(muted: bool) -> void:
	enabled = not muted


## Traduce la telemetria del pilota nello stato del sintetizzatore.
func update_from_telemetry(data: Dictionary) -> void:
	var atmo: Dictionary = data.get("atmo", {})
	var flight_state := int(data.get("state", 1))
	var docked := flight_state == 0
	var dead := flight_state == 2
	var density := float(atmo.get("density_kg_m3", 1.225))
	state["airspeed"] = 0.0 if docked else float(data.get("airspeed", 0.0))
	state["wind_speed_ms"] = float(atmo.get("wind_speed_ms", 0.0))
	state["turbulence"] = float(data.get("turbulence", 0.0))
	state["thrust"] = 0.0 if (docked or dead) else float(data.get("thrust", 0.0))
	state["density_factor"] = clampf(density / 1.225, 0.04, 2.2)
	state["docked"] = docked
	# Solo emergenze vitali: calore tuta alto, stallo da rarefazione, ossigeno critico
	# (niente bip entrando ai bordi di una tempesta).
	state["alarm"] = not docked and not dead and (
		_num(data, "suit_heat", 0.0) >= ALARM_HEAT_PCT
		or bool(data.get("stalled", false))
		or _num(data, "oxygen", 100.0) < ALARM_OXYGEN_PCT)


## Innesca un tuono: attenuazione 1 / (1 + d / 250 m); piu' lontano = piu' grave.
func trigger_thunder(intensity: float = 1.0, distance_m: float = 120.0) -> void:
	if is_nan(intensity) or is_nan(distance_m):
		return
	var level := thunder_attenuation(clampf(intensity, 0.0, 1.0), distance_m)
	if level <= 0.0:
		return
	# Un tuono che arriva mentre il precedente rulla ancora riparte dal piu' forte dei due.
	var current := _thunder_level * float(thunder_envelope(_thunder_age, _thunder_near)["total"]) if is_thunder_active() else 0.0
	_thunder_level = maxf(current, level)
	_thunder_near = thunder_near_factor(distance_m)
	_thunder_duration = lerpf(THUNDER_FAR_DURATION_S, THUNDER_NEAR_DURATION_S, _thunder_near)
	_thunder_age = 0.0
	_thunder_freq = lerpf(THUNDER_FREQ_MIN, THUNDER_FREQ_MAX, _thunder_near)


static func thunder_attenuation(intensity: float, distance_m: float) -> float:
	return intensity / (1.0 + maxf(distance_m, 0.0) / THUNDER_DISTANCE_REF_M)


## 1 = tuono vicino (entro ~60 m), 0 = lontano (oltre ~360 m); NaN -> 0.
static func thunder_near_factor(distance_m: float) -> float:
	if is_nan(distance_m):
		return 0.0
	return clampf(1.0 - (maxf(distance_m, 0.0) - 60.0) / 300.0, 0.0, 1.0)


## Inviluppo del tuono all'eta' age_s: schiocco iniziale (solo vicini), crescita graduale fino
## al climax (1.05 s da lontano, 0.30 s da vicino) e coda rullante.
static func thunder_envelope(age_s: float, near_factor: float) -> Dictionary:
	var e := _thunder_env_pair(age_s, near_factor)
	return {"crack": e.x, "swell": e.y, "total": clampf(maxf(e.x, e.y), 0.0, 1.0)}


## (crack, swell) senza allocazioni: usato campione per campione da synthesize_buffer.
static func _thunder_env_pair(age_s: float, near_factor: float) -> Vector2:
	var nf := 0.0 if is_nan(near_factor) else clampf(near_factor, 0.0, 1.0)
	var dur := lerpf(THUNDER_FAR_DURATION_S, THUNDER_NEAR_DURATION_S, nf)
	if is_nan(age_s) or age_s < 0.0 or age_s >= dur:
		return Vector2.ZERO
	var t_peak := lerpf(1.05, 0.30, nf)
	var crack := 0.0
	if nf > 0.15 and age_s < THUNDER_CRACK_DURATION_S:
		crack = nf * sin(clampf(age_s / 0.015, 0.0, 1.0) * PI * 0.5) * exp(-age_s * 16.0)
	var swell := 0.0
	if age_s <= t_peak:
		swell = pow(age_s / t_peak, lerpf(1.65, 1.25, nf))
	else:
		var after := age_s - t_peak
		swell = exp(-after * lerpf(0.65, 0.95, nf)) * (0.80 + 0.20 * cos(after * 3.2)) * clampf((dur - age_s) / 0.5, 0.0, 1.0)
	return Vector2(crack, swell)


## Colpo d'urto nel casco: severita' clampata in [0.15, 1]; NaN o <= 0 ignorati.
func trigger_impact(severity: float) -> void:
	if is_nan(severity) or severity <= 0.0:
		return
	var level := clampf(severity, 0.15, 1.0)
	var current := _impact_level * impact_envelope(_impact_age) if is_impact_active() else 0.0
	_impact_level = maxf(current, level)
	_impact_age = 0.0


func is_impact_active() -> bool:
	return _impact_level > 0.0005 and _impact_age < IMPACT_DURATION_S


## Inviluppo del colpo: attacco di 4 ms, decadimento esponenziale, zero a IMPACT_DURATION_S.
static func impact_envelope(age_s: float) -> float:
	if is_nan(age_s) or age_s < 0.0 or age_s >= IMPACT_DURATION_S:
		return 0.0
	return clampf(age_s / 0.004, 0.0, 1.0) * exp(-age_s * 16.0) * clampf((IMPACT_DURATION_S - age_s) / 0.03, 0.0, 1.0)


func is_thunder_active() -> bool:
	return _thunder_level > 0.0005 and _thunder_age < _thunder_duration


## Sintetizza `frame_count` campioni mono in [-1, 1] dallo stato dato.
func synthesize_buffer(frame_count: int, synth_state: Dictionary, mix_rate: float = MIX_RATE) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if frame_count <= 0:
		return out
	out.resize(frame_count)
	var rate := mix_rate if (not is_nan(mix_rate) and mix_rate >= 1000.0) else MIX_RATE
	var dt := 1.0 / rate

	var airspeed := _num(synth_state, "airspeed", 0.0)
	var wind_ms := _num(synth_state, "wind_speed_ms", 0.0)
	var turbulence := _num(synth_state, "turbulence", 0.0)
	var thrust := clampf(_num(synth_state, "thrust", 0.0), 0.0, 1.0)
	var density := clampf(_num(synth_state, "density_factor", 1.0), 0.04, 2.2)
	var docked := bool(synth_state.get("docked", false))
	var alarm := bool(synth_state.get("alarm", false))

	# Vento: rumore passa-basso modulato da velocita', vento zonale e turbolenza.
	var wind_amt := clampf(airspeed / 75.0 * 0.6 + wind_ms / 108.0 * 0.25 + turbulence * 0.1, 0.0, 1.0)
	if docked:
		wind_amt *= 0.25
	var wind_cutoff := lerpf(WIND_CUTOFF_MIN_HZ, WIND_CUTOFF_MAX_HZ, wind_amt)
	var wind_alpha := clampf(TAU * wind_cutoff * dt, 0.0, 1.0)

	# Turbina elettrica: la spinta viene inseguita dolcemente (niente scatti on/off).
	var engine_target := thrust if not docked else 0.0
	var engine_alpha := clampf(ENGINE_SMOOTH_RATE * dt, 0.0, 1.0)
	var density_k := 0.5 + 0.5 * minf(density, 1.0)
	var fan_alpha := clampf(TAU * ENGINE_AIR_CUTOFF_HZ * dt, 0.0, 1.0)

	var thunder_cutoff := lerpf(THUNDER_FAR_CUTOFF_HZ, THUNDER_NEAR_CUTOFF_HZ, _thunder_near)
	var thunder_alpha := clampf(TAU * thunder_cutoff * dt, 0.0, 1.0)
	var crack_alpha_hi := clampf(TAU * THUNDER_CRACK_HIGH_HZ * dt, 0.0, 1.0)
	var crack_alpha_lo := clampf(TAU * THUNDER_CRACK_LOW_HZ * dt, 0.0, 1.0)
	var impact_alpha := clampf(TAU * IMPACT_NOISE_CUTOFF_HZ * dt, 0.0, 1.0)

	for i in range(frame_count):
		var noise := _noise()
		var sample := 0.0

		_wind_lp += wind_alpha * (noise - _wind_lp)
		_wind_lp2 += wind_alpha * (_wind_lp - _wind_lp2)
		sample += _wind_lp2 * wind_amt * WIND_MAX_GAIN

		_engine_smooth += (engine_target - _engine_smooth) * engine_alpha
		if _engine_smooth > 0.001:
			var load := clampf(_engine_smooth * density_k, 0.0, 1.0)
			var freq := lerpf(ENGINE_FREQ_MIN, ENGINE_FREQ_MAX, load)
			_engine_phase = fposmod(_engine_phase + freq * dt, 1.0)
			_fifth_phase = fposmod(_fifth_phase + freq * 1.5 * dt, 1.0)
			_prop_phase = fposmod(_prop_phase + freq * 0.25 * dt, 1.0)
			_fan_lp += fan_alpha * (noise - _fan_lp)
			var blades := 0.75 + 0.25 * sin(TAU * _prop_phase)
			var timbre := sin(TAU * _engine_phase) * 0.55 + sin(TAU * 2.0 * _engine_phase) * 0.16 \
				+ sin(TAU * _fifth_phase) * 0.08 + _fan_lp * 0.12 * blades
			sample += timbre * ENGINE_MAX_AMP * _engine_smooth * density_k

		if alarm:
			sample += alarm_sample(_alarm_time, dt)
			_alarm_time += dt

		if _thunder_level > 0.0:
			var env := _thunder_env_pair(_thunder_age, _thunder_near)
			# Corpo grave: due oscillatori profondi + rumore doppiamente filtrato passa-basso.
			_thunder_phase = fposmod(_thunder_phase + _thunder_freq * dt, 1.0)
			_thunder_phase2 = fposmod(_thunder_phase2 + _thunder_freq * 0.67 * dt, 1.0)
			_thunder_lp += thunder_alpha * (noise - _thunder_lp)
			_thunder_lp2 += thunder_alpha * (_thunder_lp - _thunder_lp2)
			var body := sin(TAU * _thunder_phase) * 0.32 + sin(TAU * _thunder_phase2) * 0.26 + _thunder_lp2 * 7.0
			sample += body * env.y * _thunder_level
			# Schiocco: banda 260-1800 Hz, presente solo nei tuoni vicini.
			_crack_lp_hi += crack_alpha_hi * (noise - _crack_lp_hi)
			_crack_lp_lo += crack_alpha_lo * (noise - _crack_lp_lo)
			if env.x > 0.0:
				sample += (_crack_lp_hi - _crack_lp_lo) * 2.2 * env.x * _thunder_level
			_thunder_age += dt
			if _thunder_age >= _thunder_duration:
				_thunder_level = 0.0
				_thunder_age = 0.0

		if _impact_level > 0.0:
			# Colpo sordo: sinusoide che scende da 90 a 42 Hz + rumore scuro, decadimento rapido.
			var ik := clampf(_impact_age / IMPACT_DURATION_S, 0.0, 1.0)
			_impact_phase = fposmod(_impact_phase + lerpf(IMPACT_FREQ_START_HZ, IMPACT_FREQ_END_HZ, ik) * dt, 1.0)
			_impact_lp += impact_alpha * (noise - _impact_lp)
			var thud := clampf(sin(TAU * _impact_phase) * 0.7 + _impact_lp * 1.2, -1.0, 1.0)
			sample += thud * impact_envelope(_impact_age) * IMPACT_MAX_AMP * _impact_level
			_impact_age += dt
			if _impact_age >= IMPACT_DURATION_S:
				_impact_level = 0.0
				_impact_age = 0.0

		var v := sample * master_volume * 2.0
		if is_nan(v) or is_inf(v):
			v = 0.0
		out[i] = clampf(v, -1.0, 1.0)
	return out


## Inviluppo dell'allarme: sin^2 dentro la finestra (phase < ALARM_DUTY), 0 fuori.
static func alarm_envelope(phase: float) -> float:
	if is_nan(phase) or phase < 0.0 or phase >= ALARM_DUTY:
		return 0.0
	return pow(sin(PI * phase / ALARM_DUTY), 2.0)


## Un campione dell'allarme al tempo t: sinusoide pura (nessun clipping), glissando nell'impulso.
func alarm_sample(t: float, dt: float) -> float:
	var phase := fposmod(t * ALARM_PULSE_HZ, 1.0)
	var env := alarm_envelope(phase)
	var f := lerpf(ALARM_FREQ_MIN, ALARM_FREQ_MAX, clampf(phase / ALARM_DUTY, 0.0, 1.0))
	_alarm_phase = fposmod(_alarm_phase + f * dt, 1.0)
	return sin(TAU * _alarm_phase) * ALARM_MAX_AMP * env


## Rumore bianco deterministico (LCG) in [-1, 1].
func _noise() -> float:
	_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
	return float(_seed) / 1073741823.5 - 1.0


static func _num(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	if v is float or v is int:
		var f := float(v)
		return fallback if is_nan(f) or is_inf(f) else f
	return fallback


static func rms(buffer: PackedFloat32Array) -> float:
	if buffer.is_empty():
		return 0.0
	var acc := 0.0
	for s in buffer:
		acc += s * s
	return sqrt(acc / float(buffer.size()))
