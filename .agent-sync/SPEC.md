# SPEC: Sibilo Aria Legato ad Airspeed (No Sirena) e Turbina Meno Acuta

## Obiettivo
Correggere i due difetti acustici segnalati dall'utente in `ProceduralAudio`:

1. **Sibilo dell'aria legato direttamente alla velocità (`airspeed`) e senza effetto sirena ciclico:**
   - **Eliminare i due LFO sinusoidali periodici** (`_whistle_lfo1`, `_whistle_lfo2` e ogni `sin(TAU * _whistle_lfo...)`) che facevano oscillare ciclicamente la frequenza centrale dei risonatori come una sirena.
   - Sostituire l'oscillazione periodica con una **modulazione aperiodica delle raffiche** ricavata filtrando lo stesso white noise `noise` con un filtro passa-basso lentissimo a 1 polo (`_wind_gust_lp` a `~0.9..2.7 Hz`).
   - Legare frequenza e ampiezza del sibilo direttamente a **`speed_norm := clampf(airspeed / 65.0, 0.0, 1.0)`** (`0.0` quando `docked`):
     - A bassa velocità / quasi fermo (`airspeed <= 10 m/s`), il sibilo acuto è quasi assente (`whistle_amt = pow(speed_norm, 1.35) * ...`), anche se c'è vento zonale esterno.
     - Ad alta velocità il tono sale con `speed_norm` tra `1100..2400 Hz` (`WIND_WHISTLE1_Q = 7.5`) e `1850..3600 Hz` (`WIND_WHISTLE2_Q = 10.0`): risonanza chiara ma ariosa (niente picchi puri da fischietto/sirena a `Q = 18..24`).
2. **Motore a micro-turbina più caldo e meno acuto:**
   - Abbassare la fascia del compressore da `880..2900 Hz` (con armoniche fino a `5510 Hz`) a una gamma media-calda di piccola turbina:
     - **Getto d'aria filtrato (`jet`):** `240..720 Hz` (`ENGINE_JET_Q = 1.2`, peso `0.95`) come corpo principale di white noise filtrato.
     - **Sibilio compressore (`wh1`, `wh2`):** `ENGINE_FREQ_MIN = 420.0` .. `ENGINE_FREQ_MAX = 1200.0` Hz (`ENGINE_WHINE_Q = 7.5`, peso `0.90`), seconda armonica `minf(freq * 1.6, 1950.0)` (`ENGINE_WHINE2_Q = 6.0`, peso attenuato `0.25`), più un lieve nucleo tonale (`0.06`).
     - Resta completamente assente il vecchio drone `180..420 Hz` con pale `0.25x`.

---

## File coinvolti

### File applicativi
- `godot_project/src/procedural_audio.gd`

### File di test
- `godot_project/tests/test_runner.gd`
- `tests/python/test_godot_project.py`

---

## Architettura & Interfacce (`godot_project/src/procedural_audio.gd`)

### 1. Costanti aggiornate
Motore a micro-turbina (gamma medio-calda):
```gdscript
const ENGINE_FREQ_MIN: float = 420.0
const ENGINE_FREQ_MAX: float = 1200.0
const ENGINE_JET_FREQ_MIN: float = 240.0
const ENGINE_JET_FREQ_MAX: float = 720.0
const ENGINE_JET_Q: float = 1.2
const ENGINE_WHINE_Q: float = 7.5
const ENGINE_WHINE2_Q: float = 6.0
const ENGINE_WHINE2_MAX_HZ: float = 1950.0
const ENGINE_MAX_AMP: float = 0.16
const ENGINE_SMOOTH_RATE: float = 6.5
```
Vento + sibilo legato ad `airspeed`:
```gdscript
const WIND_BODY_GAIN: float = 0.34
const WIND_CUTOFF_MIN_HZ: float = 110.0
const WIND_CUTOFF_MAX_HZ: float = 340.0
const WIND_WHISTLE_SPEED_REF_MS: float = 65.0
const WIND_WHISTLE1_MIN_HZ: float = 1100.0
const WIND_WHISTLE1_MAX_HZ: float = 2400.0
const WIND_WHISTLE1_Q: float = 7.5
const WIND_WHISTLE2_MIN_HZ: float = 1850.0
const WIND_WHISTLE2_MAX_HZ: float = 3600.0
const WIND_WHISTLE2_Q: float = 10.0
const WIND_WHISTLE_GAIN: float = 0.36
```

### 2. Campi di stato
- **Rimuovere** `_whistle_lfo1` e `_whistle_lfo2`.
- **Aggiungere** `var _wind_gust_lp: float = 0.0` (passa-basso aperiodico lento sulle raffiche).

### 3. Sintesi in `synthesize_buffer(...)`
- **Vento & Sibilo legato ad `airspeed`:**
  - `var speed_norm := 0.0 if docked else clampf(airspeed / WIND_WHISTLE_SPEED_REF_MS, 0.0, 1.0)`
  - `var gust_rate := clampf(turbulence, 0.0, 3.0)`
  - `var gust_alpha := clampf(TAU * (0.9 + 0.6 * gust_rate) * dt, 0.0, 1.0)`
  - `var whistle_amt := pow(speed_norm, 1.35) * minf(1.0, 0.85 + 0.15 * gust_rate)`
  - Per campione:
    - `_wind_lp += wind_alpha * (noise - _wind_lp)`
    - `_wind_lp2 += wind_alpha * (_wind_lp - _wind_lp2)`
    - `_wind_gust_lp += gust_alpha * (noise - _wind_gust_lp)`
    - `sample += _wind_lp2 * wind_amt * WIND_BODY_GAIN`
    - Se `whistle_amt > 0.0001`:
      - `var g_mod := clampf(_wind_gust_lp * 18.0, -1.0, 1.0)`
      - `var wf1 := lerpf(WIND_WHISTLE1_MIN_HZ, WIND_WHISTLE1_MAX_HZ, speed_norm) * (1.0 + 0.05 * g_mod)`
      - `var wf2 := lerpf(WIND_WHISTLE2_MIN_HZ, WIND_WHISTLE2_MAX_HZ, speed_norm) * (1.0 - 0.04 * g_mod)`
      - `var bp1 := _svf_step(noise, svf_bp_coeffs(wf1, WIND_WHISTLE1_Q, rate), 1)`
      - `var bp2 := _svf_step(noise, svf_bp_coeffs(wf2, WIND_WHISTLE2_Q, rate), 2)`
      - `var wgain := WIND_WHISTLE_GAIN * whistle_amt * (0.85 + 0.25 * maxf(0.0, g_mod))`
      - `sample += (bp1 * 0.65 + bp2 * 0.45) * wgain`
- **Motore a micro-turbina (meno acuto, piu' flusso d'aria filtrato):**
  - Quando `_engine_smooth > 0.001`:
    - `var load := clampf(_engine_smooth * density_k, 0.0, 1.0)`
    - `var freq := lerpf(ENGINE_FREQ_MIN, ENGINE_FREQ_MAX, load)`
    - `var jfreq := lerpf(ENGINE_JET_FREQ_MIN, ENGINE_JET_FREQ_MAX, load)`
    - `var jet := _svf_step(noise, svf_bp_coeffs(jfreq, ENGINE_JET_Q, rate), 3)`
    - `var wh1 := _svf_step(noise, svf_bp_coeffs(freq, ENGINE_WHINE_Q, rate), 4)`
    - `var wh2 := _svf_step(noise, svf_bp_coeffs(minf(freq * 1.6, minf(ENGINE_WHINE2_MAX_HZ, rate * SVF_MAX_FC_RATIO)), ENGINE_WHINE2_Q, rate), 5)`
    - `_engine_phase = fposmod(_engine_phase + freq * dt, 1.0)`
    - `var timbre := jet * 0.95 + wh1 * 0.90 + wh2 * 0.25 + sin(TAU * _engine_phase) * 0.06`
    - `sample += timbre * ENGINE_MAX_AMP * _engine_smooth * density_k`

---

## Criteri di Accettazione

1. **Nessun LFO ciclico da sirena e sibilo proporzionale ad `airspeed`:**
   - Rimosse `_whistle_lfo1` e `_whistle_lfo2`; nessun `sin(TAU * _whistle_lfo...)` in `procedural_audio.gd`.
   - Test: con `wind_speed_ms = 80.0`, a bassa `airspeed` (`5.0 m/s`) il rapporto acuto `hf` resta basso (`< 0.16`, niente fischio/sirena da fermo); ad alta `airspeed` (`70.0 m/s`) `w.x > q.x * 2.0`, `w.x < 0.14`, e `w.y > 0.35`, con `rms(70 m/s) > rms(25 m/s) * 1.8`.
2. **Motore a micro-turbina piu' caldo / meno acuto:**
   - `ENGINE_FREQ_MIN == 420.0`, `ENGINE_FREQ_MAX == 1200.0`, `ENGINE_JET_FREQ_MIN == 240.0`, `ENGINE_JET_FREQ_MAX == 720.0`, `ENGINE_WHINE2_MAX_HZ == 1950.0`.
   - Motore udibile (`rms_eng > rms_quiet * 2.0`, `rms_eng < 0.22`), attacco morbido, tono crescente con la spinta (`zc_high > zc_low * 1.25` tra `0.2` e `1.0`), ma più caldo rispetto al precedente picco stridulo (`hf_eng > 0.28` e `< 0.70`, zero ritorno al vecchio aspirapolvere).
3. **Suite verdi al 100%:**
   - Aggiornare `_test_audio_engine_alarm`, `_test_audio_helmet_wind` in `godot_project/tests/test_runner.gd` e i test audio in `tests/python/test_godot_project.py`.
   - `godot --headless --path godot_project --script res://tests/test_runner.gd` -> 0 fallimenti.
   - `pytest -v tests/python/test_godot_project.py` -> 0 fallimenti.
