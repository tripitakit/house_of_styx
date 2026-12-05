# SPEC: Motore a Micro-Turbina (White Noise Filtrato) e Sibilo d'Aria ad Alta Risonanza

## Obiettivo
Sostituire l'attuale timbro grave/ronzante del motore (effetto aspirapolvere a `180..420 Hz` con modulazione lenta `0.25x`) e il solo vento passa-basso (`<= 380 Hz`) in `ProceduralAudio` con una sintesi fedele ai requisiti:

1. **Piccolo motore a turbina da white noise filtrato:**
   - Eliminare la fondamentale bassa `180..420 Hz`, la quinta grave `_fifth_phase`, la modulazione a pale `_prop_phase` (`blades`) e il semplice passa-basso `_fan_lp`.
   - Sintetizzare la piccola turbina tramite **white noise filtrato** con filtri **ZDF/Cytomic State-Variable Band-Pass (`_svf_bp_coeffs`)**:
     - **Flusso d'aria/ugello** (`_engine_jet_svf`): passa-banda moderato (`ENGINE_JET_Q = 1.6`) centrato tra `ENGINE_JET_FREQ_MIN = 620.0` Hz e `ENGINE_JET_FREQ_MAX = 1750.0` Hz in funzione di `load`.
     - **Sibilio del compressore ad alta risonanza** (`_engine_wh1_svf` + armonica superiore `_engine_wh2_svf`): white noise attraverso passa-banda risonanti ad alto fattore di merito (`ENGINE_WHINE_Q = 15.0` a `freq = 880..2900 Hz`, `ENGINE_WHINE2_Q = 11.0` a `min(freq * 1.9, rate * 0.42)`), piu' una componente sinusoidale pulita e leggera (`0.10`) alla frequenza di turbina per dare definizione tonale al variare della spinta, senza suoni gravi da elettrodomestico.
2. **Sibilo dell'aria sui toni alti con molta risonanza:**
   - Mantenere un corpo d'aria ovattato piu' leggero (`_wind_lp2` tra `WIND_CUTOFF_MIN_HZ = 110.0` e `WIND_CUTOFF_MAX_HZ = 340.0` Hz con `WIND_BODY_GAIN = 0.28`), cosi' l'aria ha comunque peso fisico.
   - Aggiungere **due risonatori passa-banda ZDF ad altissima risonanza** alimentati dal white noise su **toni acuti** (`1350..3100 Hz` con `WIND_WHISTLE1_Q = 18.0`, e `2350..4500 Hz` con `WIND_WHISTLE2_Q = 24.0`), con modulazione organica lenta (`_whistle_lfo1`, `_whistle_lfo2` guidati da `turbulence` e `wind_amt`) di frequenza centrale (`±11..13%`) e ampiezza delle raffiche per produrre veri effetti di **sibili modulati dal vento e dalla velocita'**.

---

## File coinvolti

### File applicativi
- `godot_project/src/procedural_audio.gd`

### File di test
- `godot_project/tests/test_runner.gd`
- `tests/python/test_godot_project.py`

---

## Architettura & Interfacce (`godot_project/src/procedural_audio.gd`)

### 1. Costanti aggiornate/nuove
Motore a turbina:
```gdscript
const ENGINE_FREQ_MIN: float = 880.0
const ENGINE_FREQ_MAX: float = 2900.0
const ENGINE_JET_FREQ_MIN: float = 620.0
const ENGINE_JET_FREQ_MAX: float = 1750.0
const ENGINE_JET_Q: float = 1.6
const ENGINE_WHINE_Q: float = 15.0
const ENGINE_WHINE2_Q: float = 11.0
const ENGINE_MAX_AMP: float = 0.16
const ENGINE_SMOOTH_RATE: float = 6.5
```
Vento + sibilo ad alta risonanza:
```gdscript
const WIND_BODY_GAIN: float = 0.28
const WIND_CUTOFF_MIN_HZ: float = 110.0
const WIND_CUTOFF_MAX_HZ: float = 340.0
const WIND_WHISTLE1_MIN_HZ: float = 1350.0
const WIND_WHISTLE1_MAX_HZ: float = 3100.0
const WIND_WHISTLE1_Q: float = 18.0
const WIND_WHISTLE2_MIN_HZ: float = 2350.0
const WIND_WHISTLE2_MAX_HZ: float = 4500.0
const WIND_WHISTLE2_Q: float = 24.0
const WIND_WHISTLE_GAIN: float = 0.48
```
(Rimuovere le vecchie `ENGINE_AIR_CUTOFF_HZ` e `WIND_MAX_GAIN` se sostituite dalle costanti sopra, insieme agli stati obsoleti `_fifth_phase`, `_prop_phase`, `_fan_lp`.)

### 2. Stato filtri SVF (zero allocazioni nel loop audio)
Aggiungere i campi `Vector2` (`x = ic1eq`, `y = ic2eq`) e fasi LFO:
```gdscript
var _wind_wh1_svf: Vector2 = Vector2.ZERO
var _wind_wh2_svf: Vector2 = Vector2.ZERO
var _whistle_lfo1: float = 0.0
var _whistle_lfo2: float = 0.0
var _engine_jet_svf: Vector2 = Vector2.ZERO
var _engine_wh1_svf: Vector2 = Vector2.ZERO
var _engine_wh2_svf: Vector2 = Vector2.ZERO
```

### 3. Helper DSP puro `svf_bp_coeffs`
Filtro Cytomic / ZDF State-Variable Filter incondizionatamente stabile per qualsiasi `Q >= 0.5` e `fc < rate * 0.42`:
```gdscript
## Coefficienti ZDF/Cytomic bandpass (a1, a2, a3, k) normalizzati a 0 dB alla risonanza.
static func svf_bp_coeffs(fc_hz: float, q: float, rate: float) -> Vector4:
	var sr := maxf(rate, 1000.0)
	var fc := clampf(fc_hz, 20.0, sr * 0.42)
	var g := tan(PI * fc / sr)
	var k := 1.0 / maxf(q, 0.5)
	var a1 := 1.0 / (1.0 + g * (g + k))
	var a2 := g * a1
	return Vector4(a1, a2, g * a2, k)
```
Passaggio per campione su una coppia di stato `st: Vector2`:
```gdscript
var v3 := x - st.y
var v1 := c.x * st.x + c.y * v3
var v2 := st.y + c.y * st.x + c.z * v3
st.x = 2.0 * v1 - st.x
st.y = 2.0 * v2 - st.y
# Uscita bandpass normalizzata: c.w * v1
```
Nota sicurezza numerica: usare sempre una funzione o un passo inline con `Vector4` e aggiornamento diretto della variabile `Vector2` dello stato (nessun dizionario o array allocato per campione!), e mantenere invariata la protezione finale `NaN/INF` + `clampf(v, -1.0, 1.0)`.

### 4. Sintesi in `synthesize_buffer(...)`
- **Vento & Sibilo d'aria risonante:**
  - `wind_amt` uguale a prima (`clampf(airspeed / 75.0 * 0.6 + wind_ms / 108.0 * 0.25 + turbulence * 0.1, 0.0, 1.0)`, `* 0.25` se `docked`).
  - Corpo grave attenuato: `_wind_lp2 * wind_amt * WIND_BODY_GAIN`.
  - LFO raffiche: `_whistle_lfo1 = fposmod(_whistle_lfo1 + (0.37 + 0.18 * clampf(turbulence, 0.0, 3.0)) * dt, 1.0)`, `_whistle_lfo2 = fposmod(_whistle_lfo2 + (0.23 + 0.11 * clampf(turbulence, 0.0, 3.0)) * dt, 1.0)`.
  - Frequenze dei sibili:
    - `gust := 0.5 + 0.5 * sin(TAU * _whistle_lfo1)`
    - `wf1 := lerpf(WIND_WHISTLE1_MIN_HZ, WIND_WHISTLE1_MAX_HZ, wind_amt) * (0.90 + 0.13 * sin(TAU * _whistle_lfo1))`
    - `wf2 := lerpf(WIND_WHISTLE2_MIN_HZ, WIND_WHISTLE2_MAX_HZ, wind_amt) * (0.91 + 0.11 * sin(TAU * _whistle_lfo2))`
  - Passando `noise` nei due SVF (`WIND_WHISTLE1_Q = 18.0`, `WIND_WHISTLE2_Q = 24.0`):
    - `var whistle := (bp1 * (0.45 + 0.55 * gust) + bp2 * (0.35 + 0.65 * (1.0 - gust)) * 0.75) * WIND_WHISTLE_GAIN * pow(wind_amt, 1.15)`
    - `sample += _wind_lp2 * wind_amt * WIND_BODY_GAIN + whistle`
- **Motore a micro-turbina (white noise filtrato):**
  - Quando `_engine_smooth > 0.001`:
    - `var load := clampf(_engine_smooth * density_k, 0.0, 1.0)`
    - `var freq := lerpf(ENGINE_FREQ_MIN, ENGINE_FREQ_MAX, load)`
    - `var jfreq := lerpf(ENGINE_JET_FREQ_MIN, ENGINE_JET_FREQ_MAX, load)`
    - `jet = SVF(noise, jfreq, ENGINE_JET_Q)`
    - `wh1 = SVF(noise, freq, ENGINE_WHINE_Q)`
    - `wh2 = SVF(noise, minf(freq * 1.9, rate * 0.42), ENGINE_WHINE2_Q)`
    - `_engine_phase = fposmod(_engine_phase + freq * dt, 1.0)`
    - `var timbre := jet * 0.55 + wh1 * 1.55 + wh2 * 0.85 + sin(TAU * _engine_phase) * 0.10`
    - `sample += timbre * ENGINE_MAX_AMP * _engine_smooth * density_k`
- **Invariati:** allarme morbido (`ALARM_*`), tuoni (`THUNDER_*`), urto nel casco (`IMPACT_*`), `update_from_telemetry`, `set_master_volume`, `set_muted`.

---

## Criteri di Accettazione

1. **Motore a micro-turbina (white noise filtrato):**
   - `ENGINE_FREQ_MIN == 880.0`, `ENGINE_FREQ_MAX == 2900.0`, `ENGINE_WHINE_Q >= 12.0`, nessuna modulazione lenta `0.25x` (`blades` rimosso) ne' fondamentale bassa `180..420 Hz`.
   - Il motore rimane chiaramente udibile rispetto al silenzio (`rms_eng > rms_quiet * 2.0` e `< 0.22`), conserva attacco morbido (`rms_attack < rms_eng`), e ha contenuto spettrale significativamente piu' acuto e turbinoso (rapporto differenziale `hf_ratio` > vecchio motore grave, e cambio di spinta percepibile in frequenza tra `thrust = 0.2` e `thrust = 1.0`).
2. **Sibilo dell'aria sui toni alti con alta risonanza:**
   - `WIND_WHISTLE1_MIN_HZ >= 1200.0`, `WIND_WHISTLE1_Q >= 15.0`, `WIND_WHISTLE2_Q >= 20.0`, due risonatori SVF modulati da LFO su `noise`.
   - In volo veloce (`airspeed = 70`, `wind_speed_ms = 100`, `turbulence = 1.5`) il vento e' udibile (`w.x > q.x * 2.0`), contenuto (`w.x < 0.14`) e presenta chiaro contenuto risonante nei toni alti (`w.y > 0.35`, superando nettamente il vecchio limite passa-basso `0.16`).
3. **Suite verdi al 100%:**
   - Aggiornare i test unitari e di contratto in `godot_project/tests/test_runner.gd` (`_test_audio_engine_alarm`, `_test_audio_helmet_wind`) e `tests/python/test_godot_project.py` (`test_procedural_audio_source`, `test_soft_alarm_and_engine_source`, `test_helmet_wind_constants_and_source`, `test_helmet_wind_quieter_replica` -> aggiornato per il nuovo modello SVF con sibili risonanti, piu' test su `svf_bp_coeffs`).
   - `godot --headless --path godot_project --script res://tests/test_runner.gd` -> 0 fallimenti.
   - `pytest -v tests/python/test_godot_project.py` -> 0 fallimenti.
