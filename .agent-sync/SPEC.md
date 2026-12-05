# SPEC: Usura Acido -50%, Danni alle Ali fino a Rottura Totale e Riparazione solo su Habitat

## Obiettivo
Realizzare i tre bilanciamenti e sistemi richiesti dall'utente:

1. **Usura da acido piu' lenta del 50% (`SuitSystems`):**
   - Dimezzare `ACID_WEAR_RATE` da `0.5` a **`0.25`** (`%/s` a `acid_intensity = 1.0`, quindi `400 s` invece di `200 s` per arrivare al 100%).
2. **Danni progressivi alle ali dopo le collisioni fino a rottura totale (`SuitSystems`, `FlightPhysics`, `PlayerController`, `FlightEffects`, `HudController`, `CockpitDashboard`):**
   - Introdurre `wing_integrity` (`0.0..100.0`, inizializzato e resettato a `100.0`) su `SuitSystems`.
   - Ogni collisione non lieve (`effective_speed_ms >= IMPACT_SAFE_SPEED_MS = 6.0`) riduce `wing_integrity` in proporzione alla severita' dell'urto (`WING_DAMAGE_MIN = 12.0` .. `WING_DAMAGE_MAX = 70.0`), con moltiplicatore `WING_HIT_MULTIPLIER = 1.35` quando l'urto avviene sul `WingCollider` (rilevato tramite `col.get_local_shape() == _wing_collider`); un impatto letale (`>= 38.0 m/s`) porta `wing_integrity = 0.0`.
   - **Effetto aerodinamico:** quando le ali si danneggiano, la portanza e lo smorzamento laterale calano proporzionalmente (`wing_lift_scale(wing_integrity_ratio)`); a **rottura totale (`wing_integrity <= 0.0`)** le ali non producono piu' portanza (`lift_force = 0.0`), l'autorita' di rollio/beccheggio cala al `35%`, `_wing_collider` si disattiva (niente urti fantasma larghi `5.4 m`), le scie alari (`FlightEffects`) si spengono, ma il pilota puo' comunque salvarsi aprendo il pallone `[B]` e usando il motore.
   - **Feedback visivo e HUD:** visualizzazione progressiva su entrambi i nodi ala (`WingLeft`/`WingRight` e relative sezioni/primarie): intatte `>= 75%`, remiganti perse `< 75%`, sezioni esterne/medie perse `< 40%`, ali completamente assenti (`visible = false`) a rottura totale `<= 0%`. Telemetria, allarmi HUD (`WING DAMAGE` / `WINGS BROKEN - deploy balloon [B] & dock at habitat`) e lettura compatta `WINGS %.0f%%` nel pannello strumenti `CockpitDashboard`.
3. **Riparazione delle ali solo attraccando agli habitat (`EcosystemModel` + `SuitSystems`):**
   - Aggiungere `"wing_repair"` ai profili di rifornimento:
     - `PROFILE_HABITAT`: `"wing_repair": 1.0` (ripara a `WING_REPAIR_RATE = 30.0 %/s`).
     - `PROFILE_TRAWLER`: `"wing_repair": 0.0` (nessuna riparazione ali sui trawler).
     - `PROFILE_WILD_FLOATER`: `"wing_repair": 0.0` (nessuna riparazione ali sui wild floater).
   - Quando le ali vengono riparate su un habitat, visuale, fisica di volo e `_wing_collider` tornano operativi al decollo (`launch()`).

---

## File coinvolti

### File applicativi
- `godot_project/src/suit_systems.gd`
- `godot_project/src/ecosystem_model.gd`
- `godot_project/src/flight_physics.gd`
- `godot_project/src/player_controller.gd`
- `godot_project/src/flight_effects.gd`
- `godot_project/src/hud_controller.gd`
- `godot_project/src/cockpit_dashboard.gd`

### File di test
- `godot_project/tests/test_runner.gd`
- `tests/python/test_godot_project.py`

---

## Architettura & Interfacce

### 1. `SuitSystems` (`godot_project/src/suit_systems.gd`)
Costanti aggiornate/nuove:
```gdscript
const ACID_WEAR_RATE: float = 0.25
const WING_DAMAGE_MIN: float = 12.0
const WING_DAMAGE_MAX: float = 70.0
const WING_HIT_MULTIPLIER: float = 1.35
const WING_REPAIR_RATE: float = 30.0
```
Campo e metodi:
```gdscript
var wing_integrity: float = 100.0
```
- `reset()`: imposta `wing_integrity = RESOURCE_MAX`.
- `is_wings_broken() -> bool`: `return wing_integrity <= 0.0`.
- `wing_health_ratio() -> float`: `return clampf(wing_integrity / RESOURCE_MAX, 0.0, 1.0)`.
- `refuel(dt, rate_multiplier = 1.0, profile = {})`: aggiunge `wing_integrity = clampf(wing_integrity + WING_REPAIR_RATE * k * _profile_rate(profile, "wing_repair"), 0.0, RESOURCE_MAX)`. (Con `{}` -> `_profile_rate` ritorna `1.0`, preservando la baseline habitat).
- `apply_impact(effective_speed_ms: float, wing_hit: bool = false) -> Dictionary`:
  - Sotto `IMPACT_SAFE_SPEED_MS` (`6.0 m/s`): invariato `{"damaged": false, "severity": 0.0, "lethal": false, "wing_damage": 0.0, "wings_broken": is_wings_broken()}`.
  - Da `IMPACT_LETHAL_SPEED_MS` (`38.0 m/s`): `acid_wear = RESOURCE_MAX`, `wing_integrity = 0.0`, `status = Status.IMPACT`, ritorna anche `"wing_damage"` e `"wings_broken": true`.
  - Tra `6.0` e `38.0 m/s`: calcola `sev`, danneggia `acid_wear`, `oxygen`, `energy` come prima **e** riduce `wing_integrity` di `lerpf(WING_DAMAGE_MIN, WING_DAMAGE_MAX, sev) * (WING_HIT_MULTIPLIER if wing_hit else 1.0)` (clamp a `0.0`). Ritorna `wing_damage` effettivo applicato e `wings_broken: is_wings_broken()`.

### 2. `EcosystemModel` (`godot_project/src/ecosystem_model.gd`)
Aggiornare i profili:
```gdscript
const PROFILE_WILD_FLOATER: Dictionary = {"energy": 0.0, "oxygen": 0.6, "balloon_gas": 0.45, "cooling": 0.5, "acid_repair": 0.0, "wing_repair": 0.0}
const PROFILE_TRAWLER: Dictionary = {"energy": 0.65, "oxygen": 0.85, "balloon_gas": 0.85, "cooling": 0.8, "acid_repair": 0.6, "wing_repair": 0.0}
const PROFILE_HABITAT: Dictionary = {"energy": 1.0, "oxygen": 1.0, "balloon_gas": 1.0, "cooling": 1.0, "acid_repair": 1.0, "wing_repair": 1.0}
```

### 3. `FlightPhysics` (`godot_project/src/flight_physics.gd`)
Aggiungere costante, helper puro e parametro opzionale (default `1.0` per compatibilita'):
```gdscript
const BROKEN_WING_SIDE_DRAG_FACTOR: float = 0.25

static func wing_lift_scale(wing_integrity_ratio: float) -> float:
	if is_nan(wing_integrity_ratio) or is_inf(wing_integrity_ratio):
		return 1.0
	return clampf(wing_integrity_ratio, 0.0, 1.0)
```
Aggiornare la firma di `compute_step`:
```gdscript
func compute_step(
	velocity: Vector3,
	basis: Basis,
	atmo: Dictionary,
	thrust_input: float,
	balloon_active: bool,
	dt: float,
	extra_wind: Vector3 = Vector3.ZERO,
	wing_integrity_ratio: float = 1.0
) -> Dictionary
```
- Calcolare `var wing_k := wing_lift_scale(wing_integrity_ratio)`.
- Scalare `lift *= wing_k` (a `wing_k == 0.0` -> `lift == 0.0`!).
- Scalare la resistenza laterale d'ala `side_drag *= lerpf(BROKEN_WING_SIDE_DRAG_FACTOR, 1.0, wing_k)` e lo stallo AoA attivo solo se `wing_k > 0.0` (senza ali non c'e' stallo alare, si cade solo per gravita'/balistica!).
- Includere `"wing_lift_scale": wing_k` nel dizionario ritornato.

### 4. `PlayerController` & `FlightEffects` (`player_controller.gd`, `flight_effects.gd`)
In `PlayerController`:
- Costanti visuali/controllo:
  ```gdscript
  const BROKEN_WING_CONTROL_SCALE: float = 0.35
  const WING_DAMAGE_PRIMARIES_PCT: float = 75.0
  const WING_DAMAGE_OUTER_PCT: float = 40.0
  ```
- `_sync_wing_collider()`:
  `_wing_collider.disabled = (state != FlightState.FLYING) or balloon_active or suit.is_wings_broken()`
- In `_process_flying(delta, alt)`:
  - Autorita' comandi `var ctrl_scale := BROKEN_WING_CONTROL_SCALE if suit.is_wings_broken() else 1.0` su `_pitch_input` e `_roll_input` + `auto_level_rate`.
  - Passare `suit.wing_health_ratio()` come ultimo argomento a `physics.compute_step(...)`.
- In `_resolve_collisions(pre_slide_vel)`:
  - Tracciare `best_wing_hit := (col.get_local_shape() == _wing_collider)`.
  - Passare `best_wing_hit` a `suit.apply_impact(eff, best_wing_hit)`.
  - Subito dopo chiamare `_sync_wing_collider()` (se le ali si sono appena spezzate, il collider sparisce nello stesso frame!).
  - Messaggi HUD chiari se `res["wings_broken"]` o `wing_damage > 0`.
- In `dock_at(station, instant)`:
  - Se `suit.wing_integrity < 100.0` e la stazione e' `trawler` o `wild_floater`, avvisare nel messaggio di attracco che le ali non si riparano li' (serve un habitat).
- Nuova helper visuale `_update_wing_damage_visuals()` richiamata in `_update_visuals()` e `respawn()`:
  - `var wi := suit.wing_integrity`
  - `var wings_visible := wi > 0.0`
  - Per entrambe `_wing_left` e `_wing_right`:
    - `wing.visible = wings_visible`
    - `WingSegment_0.visible = wings_visible`
    - `WingSegment_1.visible = wi >= WING_DAMAGE_OUTER_PCT`
    - `WingSegment_2.visible = wi >= WING_DAMAGE_OUTER_PCT`
    - `Primaries.visible = wi >= WING_DAMAGE_PRIMARIES_PCT`
- In `_emit_telemetry()`: aggiungere `"wing_integrity": suit.wing_integrity` e `"wings_broken": suit.is_wings_broken()`.

In `FlightEffects`:
- In `compute_trail_intensity(...)` / `update_effects(...)`:
  Se `bool(data.get("wings_broken", false))`: `last_trail_intensity = 0.0` e chiamare `clear_trails()` (niente scie alari senza ali!).

### 5. `HudController` & `CockpitDashboard` (`hud_controller.gd`, `cockpit_dashboard.gd`)
In `HudController._update_alarms(data)`:
- Se `bool(data.get("wings_broken", false))`: `"WINGS BROKEN - deploy balloon [B] & dock at habitat"`.
- Altrimenti se `state == STATE_FLYING` e `float(data.get("wing_integrity", 100.0)) < 60.0`: `"WING DAMAGE (%.0f%%) - repair at habitat"`.
- Se `state == STATE_DOCKED` su `wild_floater`/`trawler` con `wing_integrity < 99.5`: indicare nell'avviso che serve un habitat per riparare le ali.

In `CockpitDashboard`:
- Aggiungere `var wing_integrity: float = 100.0`, aggiornato in `update_from_telemetry(data)`.
- Disegnare in `_draw_gauges()` sotto la lettura compatta della pressione (`PRESSURE_TEXT_X = 160.0`, `FLIGHT_ROW2_Y + 20.0`) la dicitura compatta colorata `WINGS %.0f%%` (verde/ambra/rosso in base alle soglie `75%` / `40%` / `0%`, senza alterare `flight_gauge_specs()` ne' `suit_gauge_specs()`).

---

## Criteri di Accettazione

1. **Usura da acido -50%:**
   - `SuitSystems.ACID_WEAR_RATE == 0.25`.
   - Test unitario: `100 s` con `acid_intensity = 1.0` producono `25.0%` di `acid_wear` (la meta' rispetto a `0.5`).
2. **Danni e rottura totale delle ali:**
   - Urti `>= 6.0 m/s` riducono `wing_integrity` (e colpi sul `WingCollider` applicano `1.35x`); urti ripetuti o violenti portano `wing_integrity == 0.0` (`is_wings_broken() == true`).
   - A rottura totale: `FlightPhysics.compute_step(..., 0.0)` ha `lift_force == 0.0`; `_wing_left/_wing_right` sono nascoste (e degradazione visiva intermedia sotto `75%` e `40%`); `_wing_collider.disabled == true`; `FlightEffects` interrompe le scie alari; allarme `WINGS BROKEN` mostrato sull'HUD e `wing_integrity` esposta in telemetria + `CockpitDashboard`.
3. **Riparazione solo sugli habitat:**
   - Attraccando su `wild_floater` o `trawler` (`wing_repair == 0.0`), `suit.wing_integrity` resta invariata (anche mentre su trawler energia, O2 e usura acida ricaricano).
   - Attraccando su un `habitat` (`wing_repair == 1.0`), `wing_integrity` sale a `WING_REPAIR_RATE = 30.0 %/s` fino a `100.0`, ripristinando le ali visibili e riattivando `_wing_collider` al successivo `launch()`.
4. **Suite verdi al 100%:**
   - `godot --headless --path godot_project --script res://tests/test_runner.gd` -> zero fallimenti (aggiornando `suit_refuel_profiles` per la nuova chiave `"wing_repair"` e aggiungendo unit + scene test per acido -50%, danni/rottura ali e riparazione solo su habitat).
   - `pytest -v tests/python/test_godot_project.py` -> zero fallimenti (aggiornando profili & aggiungendo repliche/assert per `ACID_WEAR_RATE == 0.25`, `wing_integrity`, `wing_lift_scale`, `WING_REPAIR_RATE`).
